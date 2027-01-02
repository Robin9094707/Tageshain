import SwiftUI
import TageshainCore

@main
struct TageshainApp: App {
    @State private var bootstrap = Bootstrap.shared

    var body: some Scene {
        WindowGroup {
            Group {
                if let model = bootstrap.model {
                    RootView().environment(model)
                } else {
                    RecoveryView(bootstrap: bootstrap)
                }
            }
            .environment(\.locale, Locale(identifier: "de_DE"))
        }
        .backgroundTask(.appRefresh(BackgroundRefresh.identifier)) {
            BackgroundRefresh.schedule()
            await Bootstrap.shared.model?.syncNow()
        }
    }
}

/// Öffnet die Datenbank. Schlägt das fehl, wird nichts gelöscht, sondern der Wiederherstellungsbildschirm gezeigt.
@MainActor
@Observable
final class Bootstrap {
    static let shared = Bootstrap()
    private(set) var model: AppModel?
    private(set) var errorText = ""

    private init() { open() }

    func open() {
        let arguments = ProcessInfo.processInfo.arguments
        do {
            let store = try RecordStore(url: arguments.contains("-uitest") ? nil : RecordStore.fileURL)
            let model = AppModel(store: store)
            #if DEBUG
            if arguments.contains("-demo") { DemoData.fill(model) }
            #endif
            RecordStore.setExcludedFromBackup(!model.settings.includesInBackup)
            IntentBridge.handler = { [weak model] in await model?.handle($0) }
            model.router.tab = Router.Tab(rawValue: model.settings.startTab) ?? .today
            self.model = model
        } catch {
            errorText = String(describing: error)
        }
    }
}

struct RecoveryView: View {
    let bootstrap: Bootstrap

    private var files: [URL] {
        ["", "-wal", "-shm"].map { URL(filePath: RecordStore.fileURL.path() + $0) }.filter { FileManager.default.fileExists(atPath: $0.path()) }
    }

    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label("Deine Daten sind noch da", systemImage: "externaldrive.badge.exclamationmark")
            } description: {
                Text("Tageshain konnte die Datenbank nicht öffnen. Es wurde nichts gelöscht. Versuche es erneut oder sichere die Datenbankdateien, bevor du ein Update installierst.")
            } actions: {
                Button("Erneut versuchen") { bootstrap.open() }.buttonStyle(.glassProminent)
                if !files.isEmpty { ShareLink("Datenbank sichern", items: files).buttonStyle(.glass) }
                DisclosureGroup("Technische Details") { Text(verbatim: bootstrap.errorText).font(.caption.monospaced()).textSelection(.enabled) }
            }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// In Viertelstunden, damit die App nicht jede Minute neu gezeichnet wird.
    @State private var hour = RootView.quarter(.now)
    @State private var isLaunching = LaunchView.isWanted

    private static func quarter(_ date: Date) -> Double { (Sky.hour(of: date) * 4).rounded(.down) / 4 }

    var body: some View {
        @Bindable var model = model
        @Bindable var router = model.router
        let theme = Theme(appearance: model.settings.appearance, reduceMotion: reduceMotion, hour: router.previewHour ?? hour, showsNature: model.settings.easterEggs && model.settings.natureMode)
        ZStack {
            if model.settings.hasOnboarded { tabs(router).simpleSize(model.settings.simpleMode).accessibilityHidden(router.isAdding) } else { OnboardingView() }
            if router.isAdding { AddPanel().simpleSize(model.settings.simpleMode).transition(.opacity) }
            FallingLeaves(trigger: model.celebration).ignoresSafeArea()
            ToastOverlay()
            if model.settings.locksApp && !model.lock.isUnlocked { LockView() } else if phase != .active && hidesContent { PrivacyCover() }
            if isLaunching { LaunchView { isLaunching = false } }
            else if let scene = router.previewScene { LaunchView(preview: scene) { router.previewScene = nil }.id(scene) }
        }
        .animation(theme.animation, value: router.isAdding)
        .animation(theme.animation, value: model.settings.simpleMode)
        .environment(\.theme, theme)
        .tint(theme.accent)
        .preferredColorScheme(theme.colorScheme)
        .sheet(item: $router.sheet) { SheetContent(sheet: $0).simpleSize(model.settings.simpleMode).modifier(PreviewHost(isActive: true, isNested: true)).environment(\.theme, theme).tint(theme.accent).preferredColorScheme(theme.colorScheme) }
        .modifier(PreviewHost(isActive: router.sheet == nil))
        .task(id: phase) {
            while phase == .active, !Task.isCancelled {
                hour = Self.quarter(.now)
                try? await Task.sleep(for: .seconds(60))
            }
        }
        .onChange(of: model.lock.isUnlocked) { _, open in if open { model.showPendingTarget() } }
        .onChange(of: model.settings.hasOnboarded) { model.showPendingTarget() }
        .onChange(of: router.tab) { Haptics.play(.selection) }
        .fullScreenCover(isPresented: Binding(get: { router.wakeAlarmID != nil }, set: { if !$0 { router.wakeAlarmID = nil } })) {
            if let id = router.wakeAlarmID { WakeChallengeView(alarmID: id).environment(\.theme, theme).tint(theme.accent) }
        }
        .alert("Hinweis", isPresented: Binding(get: { model.alertMessage != nil }, set: { if !$0 { model.alertMessage = nil } })) {
            Button("OK") {}
        } message: { Text(verbatim: model.alertMessage ?? "") }
        .onOpenURL { model.open(url: $0) }
        .onContinueUserActivity("com.apple.corespotlightitem") { activity in
            if let id = activity.userInfo?["kCSSearchableItemActivityIdentifier"] as? String, let kind = id.split(separator: "/").first,
               let url = URL(string: "tageshain://\(kind)") { model.open(url: url) }
        }
        .onChange(of: phase, initial: true) { _, new in
            switch new {
            case .active: Task { await model.appBecameActive() }
            case .background:
                model.lock.lockAll(app: model.settings.locksApp)
                BackgroundRefresh.schedule()
            default: break
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in model.scheduleSync() }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in Task { @MainActor in model.scheduleSync() } }
    }

    private var hidesContent: Bool { model.settings.hidesInSwitcher && (model.settings.therapyEnabled || model.settings.locksApp) }

    private func tabs(_ router: Router) -> some View {
        @Bindable var router = router
        let isSimple = model.settings.simpleMode
        // Im einfachen Modus gehört die Planung zur Heute-Seite; Links in die Planung landen dort beim richtigen Tag.
        let selection = Binding(get: { isSimple && router.tab == .planner ? .today : router.tab }, set: { router.tab = $0 })
        return TabView(selection: selection) {
            Tab(Router.Tab.today.title, systemImage: Router.Tab.today.symbol, value: Router.Tab.today) { if isSimple { SimpleTodayView() } else { DashboardView() } }
            if !isSimple { Tab(Router.Tab.planner.title, systemImage: Router.Tab.planner.symbol, value: Router.Tab.planner) { PlannerView() } }
            Tab(Router.Tab.alarms.title, systemImage: Router.Tab.alarms.symbol, value: .alarms) { ClockView() }
            Tab(Router.Tab.lists.title, systemImage: Router.Tab.lists.symbol, value: .lists) { ListsView() }
            Tab(Router.Tab.more.title, systemImage: Router.Tab.more.symbol, value: .more) { MoreView() }
        }
        .tabViewStyle(.sidebarAdaptable)
        // In der endlosen Zeitleiste würde die Leiste sonst fast immer eingeklappt bleiben.
        .tabBarMinimizeBehavior(router.tab == .planner || isSimple ? .never : .onScrollDown)
    }
}

struct SheetContent: View {
    let sheet: Router.Sheet
    var body: some View {
        switch sheet {
        case .reminder(let r): ReminderEditor(reminder: r)
        case .event(let e): EventEditor(event: e)
        case .alarm(let a): AlarmEditor(alarm: a)
        case .timer: TimerEditor()
        case .shopping(let id): QuickShoppingView(listID: id)
        case .routine(let r): RoutineEditor(routine: r)
        case .therapy(let s): TherapyEditor(session: s)
        case .assistant: AssistantView()
        case .countdown(let c): CountdownEditor(item: c)
        case .breathing: BreathingView()
        case .commitment(let c): CommitmentEditor(item: c)
        case .design(let d): DesignEditor(design: d)
        case .grove: GroveView()
        case .shoppingList(let l): ShoppingListEditor(list: l)
        case .departure(let d): DepartureEditor(item: d)
        case .runDeparture(let id): DepartureView(id: id)
        case .lastTime(let t): LastTimeEditor(item: t)
        case .storedThing(let t): ThingEditor(item: t)
        case .evening: EveningView()
        case .runRoutine(let id): RoutineRunView(routineID: id)
        }
    }
}

struct PrivacyCover: View {
    @Environment(\.theme) private var theme
    var body: some View {
        ZStack {
            ThemedBackground()
            TageshainLogo(color: theme.accent).frame(width: 120)
        }
    }
}

struct LockView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    var body: some View {
        ZStack {
            ThemedBackground()
            VStack(spacing: 24) {
                TageshainLogo(color: theme.accent).frame(width: 120)
                Text("Tageshain ist geschützt").font(.title2.bold())
                Button("Entsperren", systemImage: "faceid") { unlock() }.buttonStyle(.glassProminent).controlSize(.large)
            }
        }
        .task { unlock() }
    }

    private func unlock() {
        Task { if await model.lock.authenticate(reason: "Tageshain entsperren") { model.lock.isUnlocked = true } }
    }
}

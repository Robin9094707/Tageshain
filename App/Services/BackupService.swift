import CommonCrypto
import CryptoKit
import Foundation
import TageshainCore

/// Verschlüsselte Sicherungen: AES-256-GCM mit einem per PBKDF2-HMAC-SHA256 aus dem Kennwort
/// abgeleiteten Schlüssel (zufälliges 16-Byte-Salz, 600.000 Runden). Format siehe SECURITY.md.
enum BackupService {
    struct Envelope: Codable {
        var format = "tageshain-encrypted"
        var version = 1
        var kdf = "PBKDF2-HMAC-SHA256"
        var iterations = BackupService.iterations
        var salt: Data
        var sealed: Data
    }

    enum Failure: Error { case wrongPassword, unsupported, crypto }
    static let iterations = 600_000

    static func isEncrypted(_ data: Data) -> Bool {
        (try? JSONDecoder().decode(Envelope.self, from: data))?.format == "tageshain-encrypted"
    }

    private static func key(password: String, salt: Data, iterations: Int) throws -> SymmetricKey {
        var output = [UInt8](repeating: 0, count: 32)
        let bytes = Array(password.precomposedStringWithCanonicalMapping.utf8)
        let status = salt.withUnsafeBytes { saltBytes in
            bytes.withUnsafeBufferPointer { p in
                p.withMemoryRebound(to: CChar.self) { chars in
                    CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), chars.baseAddress, bytes.count,
                                         saltBytes.bindMemory(to: UInt8.self).baseAddress, salt.count,
                                         CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(iterations), &output, output.count)
                }
            }
        }
        guard status == kCCSuccess else { throw Failure.crypto }
        defer { _ = output.withUnsafeMutableBytes { $0.initializeMemory(as: UInt8.self, repeating: 0) } }
        return SymmetricKey(data: output)
    }

    static func encrypt(_ data: Data, password: String) throws -> Data {
        var salt = Data(count: 16)
        let status = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }
        guard status == errSecSuccess else { throw Failure.crypto }
        guard let sealed = try AES.GCM.seal(data, using: key(password: password, salt: salt, iterations: iterations)).combined else { throw Failure.crypto }
        return try JSONEncoder().encode(Envelope(salt: salt, sealed: sealed))
    }

    static func decrypt(_ data: Data, password: String) throws -> Data {
        guard let e = try? JSONDecoder().decode(Envelope.self, from: data), e.version == 1, (10_000...5_000_000).contains(e.iterations) else { throw Failure.unsupported }
        do {
            return try AES.GCM.open(AES.GCM.SealedBox(combined: e.sealed), using: key(password: password, salt: e.salt, iterations: e.iterations))
        } catch { throw Failure.wrongPassword }
    }

    /// Schreibt in ein temporäres, geschütztes Verzeichnis zum Teilen.
    static func temporaryFile(name: String, data: Data) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Export", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: name)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }
}

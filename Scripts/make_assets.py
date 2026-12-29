"""Erzeugt App-Icon und Weckertöne vollständig selbst (keine Fremdinhalte)."""
import json, math, struct, sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
root = Path(__file__).resolve().parent.parent / "App/Resources"
icon = root / "Assets.xcassets/AppIcon.appiconset"
S = 2048
def bez(p0, p1, p2, p3, n=80):
    return [tuple((1-t)**3*a+3*(1-t)**2*t*b+3*(1-t)*t*t*c+t**3*d for a, b, c, d in zip(p0, p1, p2, p3)) for t in (i/n for i in range(n+1))]
def leaf(base, tip, bulge):
    (x0, y0), (x1, y1) = base, tip
    dx, dy = x1-x0, y1-y0
    nx, ny = -dy*bulge, dx*bulge
    a = bez(base, (x0+dx*.15+nx, y0+dy*.15+ny), (x0+dx*.7+nx, y0+dy*.7+ny), tip)
    b = bez(tip, (x0+dx*.7-nx, y0+dy*.7-ny), (x0+dx*.15-nx, y0+dy*.15-ny), base)
    return a+b
def gradient(top, bottom):
    img = Image.new("RGB", (1, S))
    for y in range(S):
        t = y/S
        img.putpixel((0, y), tuple(round(a+(b-a)*t) for a, b in zip(top, bottom)))
    return img.resize((S, S))
def draw(kind):
    dark = kind != "light"
    if kind == "tinted": bg = Image.new("RGB", (S, S), (0, 0, 0))
    elif dark: bg = gradient((22, 48, 37), (7, 16, 12))
    else: bg = gradient((62, 125, 90), (18, 58, 42))
    c = [(255, 255, 255), (190, 190, 190), (120, 120, 120)] if kind == "tinted" else [(205, 233, 196), (143, 200, 150), (232, 176, 92)]
    ring = (110, 110, 110) if kind == "tinted" else ((52, 92, 72) if dark else (92, 152, 116))
    fg = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(fg)
    r, w, m = 700, 74, S//2
    d.ellipse([m-r, m-r, m+r, m+r], outline=ring+(255,), width=w)
    a0, a1 = -90, 35
    d.arc([m-r, m-r, m+r, m+r], a0, a1, fill=c[2]+(255,), width=w)
    for a in (a0, a1):
        x, y = m+(r-w/2)*math.cos(math.radians(a)), m+(r-w/2)*math.sin(math.radians(a))
        d.ellipse([x-w/2, y-w/2, x+w/2, y+w/2], fill=c[2]+(255,))
    stem = bez((m, m+430), (m+8, m+240), (m-6, m+90), (m, m-40))
    for x, y in stem: d.ellipse([x-26, y-26, x+26, y+26], fill=c[1]+(255,))
    d.polygon(leaf((m, m+150), (m-390, m-130), .36), fill=c[1]+(255,))
    d.polygon(leaf((m, m+10), (m+350, m-420), .36), fill=c[0]+(255,))
    if kind != "tinted":
        sh = Image.new("RGBA", (S, S), (0, 0, 0, 0)); sh.putalpha(fg.getchannel("A").point(lambda v: v*70//255))
        sh = sh.filter(ImageFilter.GaussianBlur(26)); bg.paste(sh, (0, 22), sh)
    bg.paste(fg, (0, 0), fg)
    bg.resize((1024, 1024), Image.LANCZOS).save(icon / f"{kind}.png")
for k in ("light", "dark", "tinted"): draw(k)
def image(name, look=None):
    e = {"filename": name, "idiom": "universal", "platform": "ios", "size": "1024x1024"}
    if look: e["appearances"] = [{"appearance": "luminosity", "value": look}]
    return e
info = {"author": "xcode", "version": 1}
(icon/"Contents.json").write_text(json.dumps({"images": [image("light.png"), image("dark.png", "dark"), image("tinted.png", "tinted")], "info": info}, indent=2))
(root/"Assets.xcassets/Contents.json").write_text(json.dumps({"info": info}))
def color(name, light, dark):
    def c(h, look=None):
        e = {"idiom": "universal", "color": {"color-space": "srgb", "components": {k: "0x"+h[i:i+2] for k, i in (("red", 0), ("green", 2), ("blue", 4))} | {"alpha": "1.000"}}}
        if look: e["appearances"] = [{"appearance": "luminosity", "value": look}]
        return e
    (root/f"Assets.xcassets/{name}.colorset/Contents.json").write_text(json.dumps({"colors": [c(light), c(dark, "dark")], "info": info}, indent=2))
color("AccentColor", "3E7D5A", "63B58A"); color("LaunchBackground", "E3EEE4", "10211A")
# Töne als unkomprimiertes PCM im CAF-Container, unter 30 Sekunden (iOS-Grenze).
RATE = 22050
def caf(name, notes, length):
    n = int(RATE*length); buf = [0.0]*n
    for t, f, dur, vol in notes:
        s = int(t*RATE)
        for i in range(min(int(dur*RATE), n-s)):
            x = i/RATE; env = min(x/.01, 1)*math.exp(-3.2*x/dur)
            buf[s+i] += vol*env*(math.sin(2*math.pi*f*x)+.35*math.sin(4*math.pi*f*x)*math.exp(-3*x)+.12*math.sin(6*math.pi*f*x)*math.exp(-6*x))
    peak = max(map(abs, buf)); data = struct.pack(f">{n}h", *(int(v/peak*30000) for v in buf))
    desc = struct.pack(">d4sIIIII", RATE, b"lpcm", 0, 2, 1, 1, 16)
    (root/f"{name}.caf").write_bytes(b"caff"+struct.pack(">HH", 1, 0)+b"desc"+struct.pack(">q", len(desc))+desc+b"data"+struct.pack(">qI", len(data)+4, 0)+data)
a = []
for bar in range(6):
    v = .35+.13*bar
    for i, f in enumerate((523.25, 659.25, 783.99, 1046.5, 783.99, 659.25)): a.append((bar*4+i*.5, f, 1.8, v))
caf("Morgenlicht", a, 26)
caf("Waldglocke", [(b*2+o, f, 2.4, min(1, .5+.08*b)) for b in range(12) for o, f in ((0, 392), (.35, 587.33), (.7, 880))], 26)

#!/usr/bin/env python3
"""Renders the README's images: the hero and the two download buttons.

Uses the App capture and the FreeCAD render the store screenshots use
(../store-screenshots/source) and headless Chromium, like the store
generator. Run with `python3 -I marketing/readme/generate.py`.
"""

import base64
import os
import subprocess
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
SOURCE = os.path.join(HERE, "..", "store-screenshots", "source")
CHROME = os.environ.get("CHROME", "/Applications/Chromium.app/Contents/MacOS/Chromium")
FONT = "-apple-system,'SF Pro Display','Helvetica Neue',sans-serif"

# The App icon's blues (app/GyroGlide/AppIcon.icon).
BLUE_LIGHT = "#5b9bff"
BLUE = "#2f62e6"
BLUE_DEEP = "#1c3fae"


def data_uri(path):
    with open(path, "rb") as f:
        return "data:image/png;base64," + base64.b64encode(f.read()).decode()


def render(markup, out, w, h):
    with tempfile.TemporaryDirectory() as tmp:
        src = os.path.join(tmp, "page.html")
        with open(src, "w") as f:
            f.write(markup)
        subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars",
                        "--force-device-scale-factor=1", f"--window-size={w},{h}",
                        "--default-background-color=00000000",
                        f"--user-data-dir={os.path.join(tmp, 'profile')}",
                        f"--screenshot={out}", "file://" + src],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def hero():
    """The phone in front of a CAD window, on the icon's blue; 1280 × 640 at 2x."""
    w, h = 2560, 1280
    cad = data_uri(os.path.join(SOURCE, "cad", "iso.png"))
    app = data_uri(os.path.join(SOURCE, "app", "control.png"))
    phone_w = 430
    phone_h = phone_w * 2622 / 1206
    markup = f"""<!doctype html><html><head><meta charset="utf-8"><style>
html,body{{margin:0;width:{w}px;height:{h}px;overflow:hidden;background:transparent}}
.card{{position:absolute;inset:0;border-radius:56px;overflow:hidden;
 background:radial-gradient(120% 140% at 85% 0%,{BLUE_LIGHT} 0%,{BLUE} 45%,{BLUE_DEEP} 100%)}}
.shine{{position:absolute;left:-10%;top:-60%;width:80%;height:140%;
 background:radial-gradient(closest-side,rgba(255,255,255,.18),rgba(255,255,255,0))}}
.mac{{position:absolute;left:760px;top:140px;width:1560px;border-radius:28px;overflow:hidden;
 background:#f4f6f9;box-shadow:0 40px 120px rgba(6,20,70,.55),0 0 0 2px rgba(255,255,255,.25)}}
.bar{{height:56px;background:#e6e9ee;display:flex;align-items:center;padding-left:26px;gap:16px}}
.bar i{{width:20px;height:20px;border-radius:50%;display:block}}
.view{{height:944px;overflow:hidden}}
.view img{{display:block;width:100%;height:100%;object-fit:cover}}
.phone{{position:absolute;left:470px;top:190px;width:{phone_w}px;height:{phone_h}px;padding:16px;
 transform:rotate(-9deg);border-radius:92px;background:#0c0d10;
 box-shadow:0 0 0 5px #3a3d45,0 50px 120px rgba(6,20,70,.6)}}
.phone img{{width:100%;height:100%;border-radius:78px;display:block}}
</style></head><body><div class="card"><div class="shine"></div>
<div class="mac"><div class="bar"><i style="background:#ff5f57"></i><i style="background:#febc2e"></i><i style="background:#28c840"></i></div>
<div class="view"><img src="{cad}"></div></div>
<div class="phone"><img src="{app}"></div></div></body></html>"""
    render(markup, os.path.join(HERE, "hero.png"), w, h)


# Small line glyphs in the style of SF Symbols, drawn here so no symbol font
# or third-party logo is needed.
IPHONE = ('<svg viewBox="0 0 24 24" width="36" height="36" fill="none" stroke="currentColor" '
          'stroke-width="1.8" stroke-linecap="round"><rect x="6.5" y="2.5" width="11" height="19" rx="2.6"/>'
          '<path d="M10.5 5h3"/></svg>')
MAC = ('<svg viewBox="0 0 24 24" width="36" height="36" fill="none" stroke="currentColor" '
       'stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="4" y="4.5" width="16" height="11" rx="1.6"/>'
       '<path d="M2 19.5h20"/></svg>')


def button(name, glyph, label, sub, background, color, border):
    """A download button, 2x: a rounded rectangle with a glyph and two lines."""
    w, h = 560, 120
    markup = f"""<!doctype html><html><head><meta charset="utf-8"><style>
html,body{{margin:0;width:{w}px;height:{h}px;background:transparent;font-family:{FONT}}}
.b{{box-sizing:border-box;width:{w}px;height:{h}px;border-radius:30px;background:{background};color:{color};
 border:2px solid {border};display:flex;align-items:center;gap:22px;padding:0 40px}}
.t small{{display:block;font-size:24px;opacity:.8;letter-spacing:.01em}}
.t b{{display:block;font-size:36px;font-weight:600;letter-spacing:-.01em;margin-top:2px}}
</style></head><body><div class="b">{glyph}<div class="t"><small>{sub}</small><b>{label}</b></div></div></body></html>"""
    render(markup, os.path.join(HERE, name), w, h)


def main():
    hero()
    button("button-iphone.png", IPHONE, "iPhone App", "Join the beta on TestFlight",
           f"linear-gradient(180deg,{BLUE_LIGHT},{BLUE})", "#fff", "rgba(0,0,0,0)")
    button("button-mac.png", MAC, "Mac + CAD plugins", "Download from GitHub",
           "#1f2328", "#fff", "rgba(255,255,255,.18)")
    for name in ("hero.png", "button-iphone.png", "button-mac.png"):
        print(os.path.relpath(os.path.join(HERE, name)))


if __name__ == "__main__":
    main()

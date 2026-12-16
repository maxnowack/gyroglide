#!/usr/bin/env python3
"""Renders the App Store screenshots from copy.json, the App captures in
source/app/ and the FreeCAD renders in source/cad/ (README.md here).

Each screenshot is an HTML page rendered by headless Chromium at the store
size; images are inlined, so the render is offline and repeatable.
Usage: python3 -I marketing/store-screenshots/generate.py
"""
import base64
import html
import json
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CHROME = os.environ.get("CHROME", "/Applications/Chromium.app/Contents/MacOS/Chromium")
SIZES = [("ios-6.9", 1290, 2796), ("ios-6.5", 1242, 2688)]

# docs/DESIGN.md §"Tokens": the control page's backdrop and the accent.
BACKDROP_TOP = "rgb(28,33,48)"
BACKDROP_BOTTOM = "rgb(5,5,10)"
ACCENT = "rgb(92,158,255)"


def data_uri(path):
    with open(path, "rb") as f:
        return "data:image/png;base64," + base64.b64encode(f.read()).decode()


def headline_html(text):
    parts = re.split(r"\*([^*]+)\*", html.escape(text))
    return "".join(f'<span class="accent">{p}</span>' if i % 2 else p for i, p in enumerate(parts))


def page(shot, w, h):
    s = w / 1290  # every measure below is for 1290 wide
    app = data_uri(os.path.join(HERE, "source", "app", shot["app"] + ".png"))
    cad = data_uri(os.path.join(HERE, "source", "cad", shot["cad"] + ".png"))
    phone_w = 540 * s
    phone_h = phone_w * 2622 / 1206
    return f"""<!doctype html><html><head><meta charset="utf-8"><style>
html,body{{margin:0;width:{w}px;height:{h}px;overflow:hidden}}
body{{background:linear-gradient(180deg,{BACKDROP_TOP},{BACKDROP_BOTTOM});
 font-family:-apple-system,'SF Pro Display','Helvetica Neue',sans-serif;color:#fff;position:relative}}
.glow{{position:absolute;left:62%;top:{1900*s}px;width:{1500*s}px;height:{1500*s}px;
 transform:translate(-50%,-50%);background:radial-gradient(circle,rgba(92,158,255,.28),rgba(92,158,255,0) 62%)}}
.text{{position:absolute;left:{90*s}px;right:{90*s}px;top:{150*s}px;text-align:center}}
.eyebrow{{font-size:{34*s}px;font-weight:700;letter-spacing:.14em;color:{ACCENT}}}
h1{{margin:{26*s}px 0 0;font-size:{104*s}px;line-height:1.06;font-weight:800;letter-spacing:-.02em}}
.accent{{color:{ACCENT}}}
p{{margin:{30*s}px auto 0;max-width:{1000*s}px;font-size:{44*s}px;line-height:1.3;color:rgba(255,255,255,.72)}}
.mac{{position:absolute;left:{60*s}px;right:{60*s}px;top:{640*s}px;border-radius:{26*s}px;overflow:hidden;
 background:#f4f6f9;box-shadow:0 {30*s}px {80*s}px rgba(0,0,0,.55)}}
.bar{{height:{52*s}px;background:#e3e6eb;display:flex;align-items:center;padding-left:{24*s}px;gap:{14*s}px}}
.bar i{{width:{18*s}px;height:{18*s}px;border-radius:50%;display:block}}
.mac img{{display:block;width:100%}}
.phone{{position:absolute;left:{w - phone_w - 36*s - 110*s}px;top:{1380*s}px;
 width:{phone_w}px;height:{phone_h}px;padding:{18*s}px;transform:rotate(-7deg);transform-origin:50% 60%;border-radius:{104*s}px;background:#0c0d10;
 box-shadow:0 0 0 {4*s}px #3a3d45,0 {40*s}px {110*s}px rgba(0,0,0,.7)}}
.phone img{{width:100%;height:100%;border-radius:{88*s}px;display:block}}
</style></head><body><div class="glow"></div>
<div class="text"><div class="eyebrow">{html.escape(shot["eyebrow"])}</div>
<h1>{headline_html(shot["headline"])}</h1><p>{html.escape(shot["subline"])}</p></div>
<div class="mac"><div class="bar"><i style="background:#ff5f57"></i><i style="background:#febc2e"></i><i style="background:#28c840"></i></div>
<img src="{cad}"></div>
<div class="phone"><img src="{app}"></div></body></html>"""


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


def readme_hero(locale, shots):
    """The README's hero: the store screenshots in a row, on transparent."""
    w, gap = 2600, 40
    card = (w - gap * (len(shots) - 1)) / len(shots)
    h = round(card * 2796 / 1290)
    imgs = "".join(
        f'<img src="{data_uri(os.path.join(HERE, "out", "ios-6.9", locale, s["file"] + ".png"))}">'
        for s in shots)
    markup = f"""<!doctype html><html><head><style>
html,body{{margin:0;width:{w}px;height:{h}px;background:transparent}}
.row{{display:flex;gap:{gap}px}}
img{{width:{card}px;border-radius:{card * 0.07}px;display:block}}
</style></head><body><div class="row">{imgs}</div></body></html>"""
    out = os.path.join(HERE, "..", "readme", "screenshots.png")
    render(markup, out, w, h)
    return os.path.relpath(out, HERE)


def main():
    with open(os.path.join(HERE, "copy.json")) as f:
        copy = json.load(f)
    made = []
    for locale, shots in copy.items():
        if locale.startswith("_"):
            continue
        for size, w, h in SIZES:
            folder = os.path.join(HERE, "out", size, locale)
            os.makedirs(folder, exist_ok=True)
            for shot in shots:
                out = os.path.join(folder, shot["file"] + ".png")
                render(page(shot, w, h), out, w, h)
                made.append(os.path.relpath(out, HERE))
        made.append(readme_hero(locale, shots))
    with open(os.path.join(HERE, "out", "MANIFEST.txt"), "w") as f:
        f.write("\n".join(made) + "\n")
    print("\n".join(made))


if __name__ == "__main__":
    sys.exit(main())

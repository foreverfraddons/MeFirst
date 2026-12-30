"""Draws MeFirst/Media/*.tga: the icons (white, coloured in game) and the corner sheet."""
import pathlib, math, io
from PIL import Image
from playwright.sync_api import sync_playwright
out = pathlib.Path(__file__).resolve().parent.parent / "MeFirst/Media"
P = {  # name: (viewbox, stroke width, path)
 "auctions": (18, 1.6, "M3 4h12M3 9h12M3 14h7"),
 "alerts": (18, 1.5, "M4.5 12.5V8a4.5 4.5 0 0 1 9 0v4.5M3 12.5h12M7.5 15.5h3"),
 "mute": (18, 1.5, "M4.5 12.5V8a4.5 4.5 0 0 1 7.4-3.4M13.5 7.5v5M3 12.5h12M7.5 15.5h3M2.8 2.8l12.4 12.4"),
 "people": (18, 1.5, "M9 8.5a2.8 2.8 0 1 0 0-5.6 2.8 2.8 0 0 0 0 5.6M3.5 15.5a5.5 5.5 0 0 1 11 0"),
 "settings": (18, 1.5, "M3 5.5h6M13 5.5h2M11 3.5v4M3 12.5h2M9 12.5h6M7 10.5v4"),
 "guide": (18, 1.4, "M9 4.8C7.4 3.6 5 3.4 3 3.8v10c2-.4 4.4-.2 6 1 1.6-1.2 4-1.4 6-1v-10c-2-.4-4.4-.2-6 1zM9 4.8v10"),
 "mark": (26, 2.6, "M21.6 7.4A10.4 10.4 0 1 1 18 3.9M10.4 10l3-2.4v11"),
 "check": (18, 2.2, "M3.5 9.5l3.5 3.5 7.5-8"),
 "arrow": (12, 1.9, "M4 2l4 4-4 4"),
 "cross": (12, 1.5, "M3 3l6 6M9 3l-6 6"),
}
with sync_playwright() as p:
    pg = p.chromium.launch().new_page(viewport={"width": 64, "height": 64})
    for n, (v, w, d) in P.items():
        pg.set_content(f'<body style="margin:0"><svg width=64 height=64 viewBox="0 0 {v} {v}" fill=none stroke=#fff stroke-width={w} stroke-linecap=round stroke-linejoin=round style="display:block"><path d="{d}"/></svg>')
        im = Image.open(io.BytesIO(pg.screenshot(omit_background=True))).convert("RGBA")
        white = Image.new("RGBA", im.size, (255, 255, 255, 0)); white.putalpha(im.getchannel("A"))
        white.save(out / f"{n}.tga")
# corners: column n-1 = a top left corner of radius n pixels (1..16); row 0 filled, rows 1-3 an arc that many pixels thick
S = 8
sheet = Image.new("RGBA", (256, 64), (255, 255, 255, 0))
for n in range(1, 17):
    for row in range(4):
        for y in range(n):
            for x in range(n):
                hit = 0
                for j in range(S):
                    for i in range(S):
                        r = math.hypot(n - (x + (i + .5) / S), n - (y + (j + .5) / S))
                        hit += r <= n and (row == 0 or r >= n - row)
                sheet.putpixel(((n - 1) * 16 + x, row * 16 + y), (255, 255, 255, round(255 * hit / S / S)))
sheet.save(out / "corners.tga")
# the addon list icon and the CurseForge avatar: the tab's own mark on the tab's own dark panel
def badge(size, path, fmt=None):
    d = P["mark"][2]
    html = f'''<body style="margin:0"><svg width={size} height={size} viewBox="0 0 100 100" style="display:block">
    <rect x=2 y=2 width=96 height=96 rx=14 fill="#131210" stroke="#e0a87f" stroke-width=4 />
    <g transform="translate(17.5 17.5) scale(2.5)" fill=none stroke="#fff" stroke-width=2.6 stroke-linecap=round stroke-linejoin=round><path d="{d}"/></g></svg>'''
    with sync_playwright() as p:
        pg = p.chromium.launch().new_page(viewport={"width": size, "height": size})
        pg.set_content(html)
        im = Image.open(io.BytesIO(pg.screenshot(omit_background=True))).convert("RGBA")
    im.save(path)
badge(128, out / "icon.tga")
media = out.parent.parent / "media"; media.mkdir(exist_ok=True)
badge(400, media / "logo-400.png")

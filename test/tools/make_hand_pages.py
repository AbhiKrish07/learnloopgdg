"""Renders the evaluation pages as handwriting-style pictures (800x1100), so the Spotter can be tested on ink instead of typed text.
Not real handwriting: these are handwriting fonts with jitter, tilt, uneven baselines, ink colour and paper lines. Real pages from real
people are still needed. Usage: python3 test/tools/make_hand_pages.py OUT_DIR   (needs Pillow and macOS fonts)"""
import json, math, random, re, sys, os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

FONTS = [
    ("/System/Library/Fonts/Supplemental/Bradley Hand Bold.ttf", 0),
    ("/System/Library/Fonts/Supplemental/Chalkboard.ttc", 0),
    ("/System/Library/Fonts/Supplemental/Comic Sans MS.ttf", 0),
    ("/System/Library/Fonts/Supplemental/Apple Chancery.ttf", 0),
    ("/System/Library/Fonts/Supplemental/ChalkboardSE.ttc", 0),
]
INKS = [(20, 20, 30), (25, 40, 110), (15, 15, 15), (60, 30, 90)]

def parse(path):
    src = open(path).read()
    out = []
    for m in re.finditer(r"EvalPage\('((?:[^'\\]|\\.)*)',\s*'((?:[^'\\]|\\.)*)'(?:,\s*slip:\s*'((?:[^'\\]|\\.)*)')?\)", src):
        un = lambda s: s.replace("\\n", "\n").replace("\\'", "'").replace("\\\\", "\\")
        out.append({"concept": un(m.group(1)), "text": un(m.group(2)), "slip": un(m.group(3) or "")})
    return out

def render(text, seed):
    rnd = random.Random(seed)
    W, H = 800, 1100
    bg = rnd.choice([(255, 255, 255), (253, 251, 244), (250, 250, 250)])
    img = Image.new("RGB", (W, H), bg)
    d = ImageDraw.Draw(img)
    if rnd.random() < .6:  # ruled paper
        for y in range(120, H, 70): d.line([(0, y), (W, y)], fill=(205, 215, 235), width=2)
    fpath, idx = rnd.choice(FONTS)
    size = rnd.randint(40, 52)
    font = ImageFont.truetype(fpath, size, index=idx)
    ink = rnd.choice(INKS)
    y = rnd.randint(90, 130)
    meas = ImageDraw.Draw(Image.new("RGB", (10, 10)))
    lines = []
    for raw in text.split("\n"):  # wrap long lines at word breaks so nothing runs off the page
        cur = ""
        for w in raw.split(" "):
            t = (cur + " " + w).strip()
            if cur and meas.textlength(t, font=font) > 680:
                lines.append(cur); cur = w
            else:
                cur = t
        lines.append(cur)
    for line in lines:
        layer = Image.new("RGBA", (W, 120), (0, 0, 0, 0))
        ld = ImageDraw.Draw(layer)
        x = 0
        for ch in line:
            dy = rnd.randint(-4, 4)
            sz = size + rnd.randint(-2, 3)
            f = ImageFont.truetype(fpath, sz, index=idx)
            ld.text((40 + x, 30 + dy), ch, font=f, fill=ink + (255,))
            x += ld.textlength(ch, font=f) + rnd.uniform(-1.5, 2.5)
        layer = layer.rotate(rnd.uniform(-1.6, 1.6), resample=Image.BICUBIC, center=(0, 60))
        img.paste(layer, (rnd.randint(-6, 10), int(y) - 30), layer)
        y += 70 + rnd.randint(-4, 8)
    return img.filter(ImageFilter.GaussianBlur(.6))

if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    here = os.path.dirname(__file__)
    pages = parse(os.path.join(here, "..", "eval_pages.dart")) + parse(os.path.join(here, "..", "eval_hard_pages.dart"))
    manifest = []
    for i, p in enumerate(pages):
        name = f"p{i:02d}.png"
        render(p["text"], i + 1).save(os.path.join(out, name))
        manifest.append({"file": name, **p})
    json.dump(manifest, open(os.path.join(out, "manifest.json"), "w"), indent=1)
    print(len(pages), "pages;", sum(1 for p in pages if p["slip"]), "with a slip")

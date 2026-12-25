#!/usr/bin/env python3
"""Paya App Store images, style A (Emin, Dec 25): orange background, short headline, screen in a phone frame.
Put screenshots in screens/az and screens/en named like the keys in captions.json (e.g. 01-home.png,
watch-01.png). Output: out/az, out/en. iPhone 6.9": 1320 x 2868. Apple Watch Ultra: 422 x 514."""
import json, os, sys
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
FONT = next((p for p in ["/usr/share/fonts/opentype/inter/InterDisplay-Bold.otf",
                         "/System/Library/Fonts/SFNS.ttf", "/Library/Fonts/Arial Unicode.ttf",
                         "/System/Library/Fonts/Supplemental/Arial Bold.ttf"] if os.path.exists(p)), None)
TOP, BOTTOM = (255, 122, 69), (232, 85, 42)

def font(size):
    return ImageFont.truetype(FONT, size) if FONT else ImageFont.load_default()

def gradient(w, h):
    g = Image.new("RGB", (w, h))
    d = ImageDraw.Draw(g)
    for y in range(h):
        t = y / max(1, h - 1)
        d.line([(0, y), (w, y)], fill=tuple(int(TOP[i] + (BOTTOM[i] - TOP[i]) * t) for i in range(3)))
    return g

def wrap(d, text, f, maxw):
    words, lines, cur = text.split(), [], ""
    for wd in words:
        test = (cur + " " + wd).strip()
        if d.textlength(test, font=f) <= maxw: cur = test
        else: lines.append(cur); cur = wd
    if cur: lines.append(cur)
    return lines

def rounded(im, r):
    m = Image.new("L", im.size, 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, im.size[0] - 1, im.size[1] - 1), r, fill=255)
    out = Image.new("RGBA", im.size); out.paste(im, (0, 0), m); return out

def iphone(shot, text, path):
    W, H = 1320, 2868
    can = gradient(W, H)
    d = ImageDraw.Draw(can)
    f = font(104)
    lines = wrap(d, text, f, W - 180)[:3]
    y = 170
    for ln in lines:
        d.text(((W - d.textlength(ln, font=f)) / 2, y), ln, font=f, fill="white"); y += 124
    # phone: frame 1040 wide, screen inset 26 px, runs off the bottom edge on purpose
    fw = 1040; inset = 26
    sw = fw - 2 * inset
    s = shot.convert("RGB"); sh = int(s.height * sw / s.width)
    s = s.resize((sw, sh), Image.LANCZOS)
    top = y + 90
    fh = sh + 2 * inset
    frame = Image.new("RGBA", (fw, fh), (0, 0, 0, 0))
    ImageDraw.Draw(frame).rounded_rectangle((0, 0, fw - 1, fh - 1), 150, fill=(17, 17, 17, 255))
    frame.alpha_composite(rounded(s, 124), (inset, inset))
    can.paste(frame, ((W - fw) // 2, top), frame)
    can.save(path, "PNG")

def watch(shot, text, path):
    W, H = 422, 514
    can = gradient(W, H); d = ImageDraw.Draw(can); f = font(34)
    y = 26
    for ln in wrap(d, text, f, W - 40)[:2]:
        d.text(((W - d.textlength(ln, font=f)) / 2, y), ln, font=f, fill="white"); y += 42
    size = 300
    if shot is not None:
        s = shot.convert("RGB"); s = s.resize((size, int(s.height * size / s.width)), Image.LANCZOS)
    else:
        s = Image.new("RGB", (size, int(size * 1.22)), (16, 19, 27))
    can.paste(rounded(s, 60), ((W - size) // 2, y + 18), rounded(s, 60))
    can.save(path, "PNG")

def main():
    caps = json.load(open(os.path.join(HERE, "captions.json"), encoding="utf-8"))
    made = 0
    for lang in ("az", "en"):
        src = os.path.join(HERE, "screens", lang); dst = os.path.join(HERE, "out", lang)
        os.makedirs(dst, exist_ok=True)
        for key, c in caps.items():
            p = next((os.path.join(src, key + e) for e in (".png", ".jpg", ".jpeg") if os.path.exists(os.path.join(src, key + e))), None)
            if key.startswith("watch"):
                watch(Image.open(p) if p else None, c[lang], os.path.join(dst, key + ".png")); made += 1
            elif p:
                iphone(Image.open(p), c[lang], os.path.join(dst, "iphone69-" + key + ".png")); made += 1
            else:
                print(f"missing: screens/{lang}/{key}.png")
    print(f"made {made} images in {os.path.join(HERE, 'out')}")

if __name__ == "__main__":
    main()

"""One continuous wave across every screenshot: the set is drawn as one wide picture, then cut into 1320-wide panels."""
import math
from PIL import Image, ImageDraw, ImageFilter
from lib import W, H, B5T, B5B, grad
LIGHT = (205, 226, 255)

def smooth(points, gx):
    """Cosine blend between (x, value) control points."""
    for (x0, v0), (x1, v1) in zip(points, points[1:]):
        if x0 <= gx <= x1:
            t = (gx - x0) / (x1 - x0); t = (1 - math.cos(t * math.pi)) / 2
            return v0 + (v1 - v0) * t
    return points[0][1] if gx < points[0][0] else points[-1][1]

def wave_set(n, levels):
    """levels: the wave's resting height in each panel. Returns one 2-layer wave background n panels wide."""
    TW = W * n
    ctrl = [(W * i + W / 2, y) for i, y in enumerate(levels)]
    ctrl = [(0, levels[0])] + ctrl + [(TW, levels[-1])]
    front = [(x, smooth(ctrl, x) + 70 * math.sin(x / W * 1.3 * 2 * math.pi + 0.4)) for x in range(0, TW + 8, 8)]
    back = [(x, smooth(ctrl, x) - 95 + 55 * math.sin(x / W * 1.1 * 2 * math.pi + 2.2)) for x in range(0, TW + 8, 8)]
    big = Image.new('RGBA', (TW, H), (255, 255, 255, 255))
    for pts, fill in ((back, LIGHT), (front, None)):
        m = Image.new('L', (TW, H), 0); ImageDraw.Draw(m).polygon(pts + [(TW, H), (0, H)], fill=255)
        m = m.filter(ImageFilter.GaussianBlur(1.5))
        layer = Image.new('RGBA', (TW, H), fill + (255,)) if fill else grad(B5T, B5B).resize((TW, H))
        big.paste(layer, (0, 0), m)
    return big, front

def panel(big, i): return big.crop((W * i, 0, W * (i + 1), H))

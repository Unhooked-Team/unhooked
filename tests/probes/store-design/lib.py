import math, numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
W, H = 1320, 2868
FB = '/usr/share/fonts/opentype/inter/InterDisplay-ExtraBold.otf'
FS = '/usr/share/fonts/opentype/inter/InterDisplay-SemiBold.otf'
FM = '/usr/share/fonts/opentype/inter/InterDisplay-Medium.otf'
HAND = '/home/claude/fonts/Caveat-Bold.woff'
B5T, B5B = (63, 147, 245), (29, 76, 203)   # the icon's fade, top and bottom
BLUE = (42, 110, 236)
INK, GREY = (14, 14, 16), (70, 70, 78)


def font(p, s): return ImageFont.truetype(p, s)
def screen(name): return Image.open(name).convert('RGB')


def flat_phone(scr):
    """A front-on iPhone: dark bezel, steel rim, Dynamic Island, the screen inside."""
    scr = scr.resize((1206, round(1206 * scr.height / scr.width)), Image.LANCZOS)
    bz = 58; R = 200; w, h = scr.size
    PW, PH = w + 2 * bz, h + 2 * bz
    ph = Image.new('RGBA', (PW, PH), (0, 0, 0, 0)); d = ImageDraw.Draw(ph)
    d.rounded_rectangle((0, 0, PW - 1, PH - 1), radius=R + bz, fill=(20, 20, 22, 255))
    d.rounded_rectangle((4, 4, PW - 5, PH - 5), radius=R + bz - 4, outline=(118, 120, 128, 255), width=7)
    d.rounded_rectangle((12, 12, PW - 13, PH - 13), radius=R + bz - 12, outline=(40, 40, 44, 255), width=3)
    m = Image.new('L', (w, h), 0); ImageDraw.Draw(m).rounded_rectangle((0, 0, w - 1, h - 1), radius=R, fill=255)
    ph.paste(scr, (bz, bz), m)
    iw, ih = 360, 104; ix = (PW - iw) // 2; iy = bz + 34
    d.rounded_rectangle((ix, iy, ix + iw, iy + ih), radius=ih // 2, fill=(0, 0, 0, 255))
    # a soft glass glare across the top-left of the screen
    gl = Image.new('L', (PW, PH), 0); gd = ImageDraw.Draw(gl)
    gd.polygon([(0, 0), (PW * 0.55, 0), (0, PH * 0.42)], fill=22)
    gl = gl.filter(ImageFilter.GaussianBlur(60))
    glare = Image.new('RGBA', (PW, PH), (255, 255, 255, 0)); glare.putalpha(Image.composite(gl, Image.new('L', (PW, PH), 0), ph.getchannel('A')))
    ph.alpha_composite(glare)
    return ph, bz


def homog(src, dst):
    A = []; b = []
    for (x, y), (u, v) in zip(src, dst):
        A += [[x, y, 1, 0, 0, 0, -u * x, -u * y], [0, 0, 0, x, y, 1, -v * x, -v * y]]; b += [u, v]
    h = np.linalg.solve(np.array(A, float), np.array(b, float)); return np.append(h, 1).reshape(3, 3)


def apply(Hm, x, y):
    p = Hm @ np.array([x, y, 1.0]); return p[0] / p[2], p[1] / p[2]


def warp(img, Hm, size=(W, H)):
    Hi = np.linalg.inv(Hm); Hi /= Hi[2, 2]
    return img.transform(size, Image.PERSPECTIVE, tuple(Hi.flatten()[:8]), resample=Image.BICUBIC)


class Phone:
    def __init__(self, canvas, scr, center, height, yaw=0, roll=0, thick=26, shadow=0.4, edge=(150, 152, 158)):
        ph, bz = flat_phone(scr); PW, PH = ph.size; s = height / PH; D = 3.2 * height
        y = math.radians(yaw); r = math.radians(roll); cx, cy = center

        def proj(x, yv):
            X = (x - PW / 2) * s; Y = (yv - PH / 2) * s
            xr = X * math.cos(y); z = X * math.sin(y); f = D / (D + z); xp, yp = xr * f, Y * f
            return cx + xp * math.cos(r) - yp * math.sin(r), cy + xp * math.sin(r) + yp * math.cos(r)
        src = [(0, 0), (PW, 0), (PW, PH), (0, PH)]; dst = [proj(*p) for p in src]
        self.H = homog(src, dst); self.bz = bz
        alpha = ph.getchannel('A')
        if shadow:
            sh = warp(alpha, self.H).filter(ImageFilter.GaussianBlur(45)).point(lambda v: int(v * shadow))
            lay = Image.new('RGBA', (W, H), (0, 0, 0, 255)); lay.putalpha(sh)
            canvas.alpha_composite(lay, (14, 50), (0, 0, W - 14, H - 50))
        if thick and yaw:
            side = -1 if yaw > 0 else 1
            for i in range(thick, 0, -2):
                off = np.array([[1, 0, side * i * math.cos(r)], [0, 1, side * i * math.sin(r)], [0, 0, 1]])
                m = warp(alpha, off @ self.H); c = tuple(int(v * (0.75 + 0.25 * i / thick)) for v in edge)
                lay = Image.new('RGBA', (W, H), c + (255,)); lay.putalpha(m); canvas.alpha_composite(lay)
        canvas.alpha_composite(warp(ph, self.H))

    def pt(self, x, y): return apply(self.H, self.bz + x, self.bz + y)


def card(scr, box, scale, radius=46):
    c = scr.crop(box); c = c.resize((round(c.width * scale), round(c.height * scale)), Image.LANCZOS).convert('RGBA')
    m = Image.new('L', c.size, 0); ImageDraw.Draw(m).rounded_rectangle((0, 0, c.width - 1, c.height - 1), radius=radius, fill=255); c.putalpha(m); return c


def paste_shadow(canvas, img, xy, roll=0, blur=40, op=0.35, dy=30):
    if roll: img = img.rotate(roll, resample=Image.BICUBIC, expand=True)
    a = img.getchannel('A').filter(ImageFilter.GaussianBlur(blur)).point(lambda v: int(v * op))
    sh = Image.new('RGBA', img.size, (0, 0, 0, 255)); sh.putalpha(a)
    canvas.alpha_composite(sh, (int(xy[0]), int(xy[1] + dy))); canvas.alpha_composite(img, (int(xy[0]), int(xy[1])))


def grad(top, bot, ease=True, h=H):
    y = np.linspace(0, 1, h)[:, None, None]; t = y * y * (3 - 2 * y) if ease else y
    a = np.array(top, float) + (np.array(bot, float) - np.array(top, float)) * t
    a = np.repeat(a, W, axis=1) + np.random.default_rng(1).uniform(-.6, .6, (h, W, 1))
    return Image.fromarray(np.clip(a, 0, 255).astype('uint8')).convert('RGBA')


def radial_glow(canvas, c, r, col, op):
    lay = Image.new('RGBA', (W, H), (0, 0, 0, 0)); d = ImageDraw.Draw(lay); d.ellipse((c[0] - r, c[1] - r, c[0] + r, c[1] + r), fill=col + (int(255 * op),))
    canvas.alpha_composite(lay.filter(ImageFilter.GaussianBlur(r * 0.5)))


def wave_mask(y0, amp, periods, phase):
    m = Image.new('L', (W, H), 0); d = ImageDraw.Draw(m)
    pts = [(x, y0 + amp * math.sin(x / W * periods * 2 * math.pi + phase)) for x in range(0, W + 8, 8)]
    d.polygon(pts + [(W, H), (0, H)], fill=255)
    return m.filter(ImageFilter.GaussianBlur(1.5))


def headline(canvas, lines, y, size, color, style=None, accent=None, fontp=FB, lh=1.1):
    d = ImageDraw.Draw(canvas); f = font(fontp, size); L = round(size * lh)
    for li, segs in enumerate(lines):
        ws = [d.textlength(t, font=f) for t, _ in segs]; x = (W - sum(ws)) / 2; yy = y + li * L
        for (t, k), wd in zip(segs, ws):
            tt = t.strip(); tw = d.textlength(tt, font=f); lead = d.textlength(t[:len(t) - len(t.lstrip())], font=f)
            d.text((x, yy), t, font=f, fill=color)
            if k and style == 'underline': scribble(d, x + lead - 8, yy + size * 1.13, x + lead + tw + 8, accent, round(size * 0.075))
            x += wd
    return y + len(lines) * L


def scribble(d, x1, y, x2, col, w):
    n = 50
    d.line([(x1 + (x2 - x1) * i / n, y - 6 * math.sin(i / n * math.pi) + 2.5 * math.sin(i / n * 11) + (i / n - .5) * 8) for i in range(n + 1)], fill=col, width=w, joint='curve')
    d.line([(x1 + 40 + (x2 - x1 - 60) * i / n, y + w * 1.2 + 2 * math.sin(i / n * 7)) for i in range(n + 1)], fill=col, width=max(3, w // 2), joint='curve')


def arrow(d, p0, p1, bend, col, w):
    (x0, y0), (x1, y1) = p0, p1; mx, my = (x0 + x1) / 2 + bend[0], (y0 + y1) / 2 + bend[1]
    pts = [((1 - t) ** 2 * x0 + 2 * (1 - t) * t * mx + t * t * x1, (1 - t) ** 2 * y0 + 2 * (1 - t) * t * my + t * t * y1) for t in np.linspace(0, 1, 60)]
    d.line(pts, fill=col, width=w, joint='curve'); a = math.atan2(y1 - pts[-8][1], x1 - pts[-8][0]); L = w * 5
    for s in (-1, 1): d.line([(x1, y1), (x1 - L * math.cos(a + s * .5), y1 - L * math.sin(a + s * .5))], fill=col, width=w)


def centered(d, text, y, f, fill):
    d.text(((W - d.textlength(text, font=f)) / 2, y), text, font=f, fill=fill)


def icon(size):
    im = Image.open('/home/claude/shots/icon.png').convert('RGBA').resize((size, size), Image.LANCZOS)
    m = Image.new('L', (size * 4, size * 4), 0); ImageDraw.Draw(m).rounded_rectangle((0, 0, size * 4 - 1, size * 4 - 1), radius=int(size * 4 * .225), fill=255)
    im.putalpha(m.resize((size, size), Image.LANCZOS)); return im


def clock(d, cx, cy, r, col):
    for k in range(2): d.arc((cx - r - k * 6, cy - r + k * 4, cx + r + k * 4, cy + r - k * 3), 0, 360, fill=col, width=7)
    d.line([(cx, cy), (cx, cy - r * 0.65)], fill=col, width=9); d.line([(cx, cy), (cx + r * 0.5, cy + r * 0.2)], fill=col, width=9)


def soft_shadow(canvas, img, xy, roll=0):
    """Two shadows like a real card lifting off: a wide faint one and a tight darker one, plus a hairline edge."""
    if roll: img = img.rotate(roll, resample=Image.BICUBIC, expand=True)
    a = img.getchannel('A'); P = 220
    big = Image.new('L', (img.width + 2 * P, img.height + 2 * P), 0); big.paste(a, (P, P))
    for blur, op, dy in ((70, 0.18, 46), (22, 0.20, 12), (6, 0.10, 3)):
        s = big.filter(ImageFilter.GaussianBlur(blur)).point(lambda v, op=op: int(v * op))
        lay = Image.new('RGBA', big.size, (10, 25, 60, 255)); lay.putalpha(s)
        canvas.alpha_composite(lay, (int(xy[0]) - P, int(xy[1]) + dy - P))
    edge = a.filter(ImageFilter.MaxFilter(3)).point(lambda v: int(v * 0.12))
    e = Image.new('RGBA', img.size, (0, 0, 0, 255)); e.putalpha(edge); canvas.alpha_composite(e, (int(xy[0]), int(xy[1])))
    canvas.alpha_composite(img, (int(xy[0]), int(xy[1])))


def reels_icon(d, cx, cy, s, col, w):
    """A generic 'short video' glyph: rounded square, a bar across the top, a play triangle."""
    d.rounded_rectangle((cx - s, cy - s, cx + s, cy + s), radius=s * 0.42, outline=col, width=w)
    d.line([(cx - s, cy - s * 0.45), (cx + s, cy - s * 0.45)], fill=col, width=w)
    d.polygon([(cx - s * 0.28, cy - s * 0.12), (cx - s * 0.28, cy + s * 0.58), (cx + s * 0.38, cy + s * 0.23)], fill=col)


def tight_card(scr, box, scale, radius=None):
    """Cut only the white row(s) inside box, round it like the real row, so no grey background comes along."""
    region = scr.crop(box).convert('RGB')
    a = np.array(region).min(axis=2) >= 250
    ys, xs = np.where(a)
    x0, x1, y0, y1 = xs.min(), xs.max(), ys.min(), ys.max()
    c = region.crop((x0, y0, x1 + 1, y1 + 1))
    c = c.resize((round(c.width * scale), round(c.height * scale)), Image.LANCZOS).convert('RGBA')
    r = c.height // 2 if radius is None else round(radius * scale)
    m = Image.new('L', (c.width * 4, c.height * 4), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, c.width * 4 - 1, c.height * 4 - 1), radius=r * 4, fill=255)
    c.putalpha(m.resize(c.size, Image.LANCZOS)); return c

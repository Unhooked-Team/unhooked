"""Unhooked App Store screenshots, style L (white, 3D phones, hand-drawn notes) in four blue treatments."""
import os, sys
from lib import *

feed = screen('feed_clean.png'); s1 = screen('settings-1-feed.png'); s3 = screen('settings-3-limits.png')
OUT = '/home/claude/shots/out/'; os.makedirs(OUT, exist_ok=True)
WHITE = (255, 255, 255)
LIGHT = (205, 226, 255)


# ---------- the four blue treatments ----------
class Theme:
    def __init__(self, key, name): self.key, self.name = key, name
    ink = INK; sub = GREY; accent = BLUE; logo_ink = INK
    def bg(self, layout): return Image.new('RGBA', (W, H), WHITE + (255,))
    def note(self, y): return GREY


class Wave(Theme):
    def __init__(self): super().__init__('A', 'Wave: blue wave across the bottom half')
    def bg(self, layout):
        c = Image.new('RGBA', (W, H), WHITE + (255,))
        y0 = {'hero': 1900, 'feed': 1700, 'limits': 1950}[layout]
        back = Image.new('RGBA', (W, H), LIGHT + (255,)); c.paste(back, (0, 0), wave_mask(y0 - 90, 55, 1.1, 2.2))
        blue = grad(B5T, B5B); c.paste(blue, (0, 0), wave_mask(y0, 70, 1.3, 0.4))
        self.cut = y0 - 40
        return c
    def note(self, y): return WHITE if y > self.cut else GREY


class Sky(Theme):
    def __init__(self): super().__init__('B', 'Sky: pale blue fade, a big blue circle behind the phones')
    def bg(self, layout):
        c = grad((236, 244, 255), WHITE)
        cy = {'hero': 1700, 'feed': 1560, 'limits': 1750}[layout]
        r = 720; m = Image.new('L', (W, H), 0); ImageDraw.Draw(m).ellipse((W / 2 - r, cy - r, W / 2 + r, cy + r), fill=255)
        c.paste(grad(B5T, B5B), (0, 0), m.filter(ImageFilter.GaussianBlur(2)))
        radial_glow(c, (W / 2, cy - 300), 500, (150, 205, 255), 0.25)
        return c


class Blue(Theme):
    def __init__(self): super().__init__('C', 'Blue: the icon’s fade, white type')
    ink = WHITE; sub = (225, 236, 255); accent = (170, 215, 255); logo_ink = WHITE
    def bg(self, layout):
        c = grad(B5T, B5B); radial_glow(c, (W / 2, 1600), 700, (140, 200, 255), 0.3); return c
    def note(self, y): return WHITE


class Swoosh(Theme):
    def __init__(self): super().__init__('D', 'Swoosh: a blue ribbon sweeping behind the phones')
    def bg(self, layout):
        c = Image.new('RGBA', (W, H), WHITE + (255,))
        m = Image.new('L', (W, H), 0); d = ImageDraw.Draw(m)
        yc = {'hero': 1950, 'feed': 1900, 'limits': 2050}[layout]
        top = [(x, yc - 380 - 520 * (x / W) + 90 * math.sin(x / W * math.pi * 1.6)) for x in range(-20, W + 21, 10)]
        bot = [(x, y + 430 + 120 * math.sin(x / W * math.pi)) for x, y in top]
        d.polygon(top + bot[::-1], fill=255)
        c.paste(grad(B5T, B5B), (0, 0), m.filter(ImageFilter.GaussianBlur(2)))
        self.band = (top, bot)
        return c
    def note(self, y): return GREY


THEMES = [Wave(), Sky(), Blue(), Swoosh()]


# ---------- the three layouts ----------
def hero(t):
    c = t.bg('hero'); d = ImageDraw.Draw(c)
    ic = icon(170); f = font(FB, 150); tw = d.textlength('Unhooked', font=f); x = (W - (170 + 40 + tw)) / 2
    c.alpha_composite(ic, (int(x), 205)); d.text((x + 210, 195), 'Unhooked', font=f, fill=t.logo_ink)
    centered(d, 'Take your time back', 420, font(FS, 74), t.sub)
    Phone(c, s1, (250, 1560), 1420, yaw=-30, roll=-9, thick=22, shadow=0.3)
    Phone(c, s3, (1070, 1560), 1420, yaw=30, roll=9, thick=22, shadow=0.3)
    p = Phone(c, feed, (W / 2, 1640), 1640, shadow=0.45)
    d = ImageDraw.Draw(c); fh = font(HAND, 132)
    col = t.note(2650); txt = 'No Reels, just your people'
    tx = (W - d.textlength(txt, font=fh)) / 2; d.text((tx, 2620), txt, font=fh, fill=col)
    gx, gy = p.pt(603, 2470); arrow(d, (tx + 40, 2640), (gx - 60, gy + 50), (-150, -30), col, 9)
    return c


def feed_shot(t):
    c = t.bg('feed')
    headline(c, [[('Your feed,', 0)], [('without the ', 0), ('Reels', 1)]], 230, 140, t.ink, 'underline', t.accent)
    Phone(c, feed, (560, 1600), 1900, yaw=-20, roll=7, thick=30, shadow=0.32)
    d = ImageDraw.Draw(c); col = t.note(2500)
    clock(d, 1120, 2380, 115, col)
    ft = font(HAND, 100); s = 'more time for you'; d.text((W - 60 - d.textlength(s, font=ft), 2590), s, font=ft, fill=col)
    return c


def limits_shot(t):
    c = t.bg('limits')
    headline(c, [[('Track and ', 0), ('reduce', 1)], [('your scrolling', 0)]], 230, 132, t.ink, 'underline', t.accent)
    p = Phone(c, s3, (W / 2 + 130, 1620), 1800, yaw=12, roll=3, thick=22, shadow=0.3)
    d = ImageDraw.Draw(c); col = t.note(2650)
    k = card(s3, (40, 1690, 1280, 2010), 0.95); paste_shadow(c, k, (30, 1880), roll=-3, op=0.4)
    d = ImageDraw.Draw(c); ft = font(HAND, 104); s = 'you set the limit'
    d.text((110, 2600), s, font=ft, fill=col)
    arrow(d, (420, 2590), (330, 2260), (-90, 0), col, 9)
    return c


LAYOUTS = [('1', hero), ('2', feed_shot), ('3', limits_shot)]
if __name__ == '__main__':
    only = sys.argv[1:] or [t.key for t in THEMES]
    for t in THEMES:
        if t.key not in only: continue
        for n, fn in LAYOUTS:
            im = fn(t).convert('RGB'); assert im.size == (W, H); im.save(f'{OUT}{t.key}{n}.png'); print(t.key + n)

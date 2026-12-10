"""Unhooked App Store screenshots: caption on an icon-blue fade, the app's screen below in rounded corners.
Usage: python3 compose.py <raw dir> <out dir>   (raw files named as in SHOTS)"""
import sys, os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

W, H = 1320, 2868
TOP, BOTTOM = (62, 146, 244), (28, 76, 202)  # the icon's own fade
F = '/usr/share/fonts/opentype/inter/'
title_font = ImageFont.truetype(F + 'InterDisplay-Bold.otf', 104)
sub_font = ImageFont.truetype(F + 'Inter-Medium.otf', 48)

SHOTS = [
    ('01-no-reels', 'intro1.png', 'Your feed,\nwithout the Reels', 'Stories and messages stay. Reels are gone.'),
    ('02-choose', 'settings-1-feed.png', 'You choose\nwhat you see', 'Suggested posts, ads, stories and more.'),
    ('03-scroll-reminder', 'post-reminder-1-fifty.png', 'A nudge when\nit’s enough', 'A reminder after the number of posts you pick.'),
    ('04-daily-limit', 'focus-1-limit.png', 'Set a daily limit', 'When time is up: messages only, or 5 more minutes.'),
    ('05-settings', 'settings-0-main.png', 'Everything in\none place', 'Settings live in the middle of the bottom bar.'),
    ('06-privacy', 'safety.png', 'Nothing is collected', 'No accounts, no tracking, no ads.'),
]


def background():
    bg = Image.new('RGB', (W, H))
    d = ImageDraw.Draw(bg)
    for y in range(H):
        t = y / (H - 1)
        d.line([(0, y), (W, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(TOP, BOTTOM)))
    return bg


def centred(d, y, text, font, fill, spacing):
    for line in text.split('\n'):
        w = d.textlength(line, font=font)
        d.text(((W - w) / 2, y), line, font=font, fill=fill)
        y += font.size + spacing
    return y


def compose(raw, title, sub):
    img = background()
    d = ImageDraw.Draw(img)
    y = centred(d, 150, title, title_font, 'white', 14)
    y = centred(d, y + 26, sub, sub_font, (255, 255, 255, 220), 10)
    # The screen: 76% wide, rounded like an iPhone, a soft shadow under it, running off the bottom edge.
    sw = int(W * 0.76)
    shot = Image.open(raw).convert('RGB').resize((sw, int(sw * 2868 / 1320)), Image.LANCZOS)
    top = max(y + 80, 640)
    x = (W - sw) // 2
    r = 92
    mask = Image.new('L', shot.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, shot.width - 1, shot.height - 1], r, fill=255)
    shadow = Image.new('L', (W, H), 0)
    ImageDraw.Draw(shadow).rounded_rectangle([x, top + 24, x + sw, top + 24 + shot.height], r, fill=110)
    shadow = shadow.filter(ImageFilter.GaussianBlur(40))
    img.paste(Image.new('RGB', (W, H), (10, 30, 90)), (0, 0), shadow)
    # A thin light rim so the white screens stand off the blue.
    rim = Image.new('L', (W, H), 0)
    ImageDraw.Draw(rim).rounded_rectangle([x - 6, top - 6, x + sw + 6, top + shot.height + 6], r + 6, fill=255)
    img.paste(Image.new('RGB', (W, H), (16, 22, 40)), (0, 0), rim)
    img.paste(shot, (x, top), mask)
    return img


if __name__ == '__main__':
    src, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    for name, raw, title, sub in SHOTS:
        im = compose(os.path.join(src, raw), title, sub)
        assert im.size == (W, H)
        im.save(os.path.join(out, f'unhooked-{name}.png'))
        print('saved', name)

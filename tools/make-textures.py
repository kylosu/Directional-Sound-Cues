"""Draws the smear, floor mark and icon textures. Run from anywhere: python tools/make-textures.py

Each smear is a white arc on a ring of radius 256 whose centre sits at (256, 326), pointing up.
The Lua file repeats those numbers.
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

W, H, RADIUS, PIVOT = 512, 256, 256, (256, 326)
OUT = Path(__file__).parent.parent / "Contents/mods/DirectionalSoundCues/42/media/textures"

# name: half-width in degrees, thickness at the middle in pixels
SHAPES = {"near": (58, 32), "mid": (28, 15), "far": (12, 8)}

SS = 4
ys, xs = np.mgrid[0:H * SS, 0:W * SS]
dx = (xs + 0.5) / SS - PIVOT[0]
dy = PIVOT[1] - (ys + 0.5) / SS
offset = np.hypot(dx, dy) - RADIUS
angle = np.degrees(np.arctan2(dx, dy))

for name, (half, thick) in SHAPES.items():
    taper = np.cos(np.clip(np.abs(angle) / half, 0, 1) * np.pi / 2) ** 2
    # Crisp towards the player, trailing off outwards, thinner at the ends.
    width = thick * (0.35 + 0.65 * taper)
    profile = np.where(offset < 0, np.exp(-(offset / (width * 0.45)) ** 2), np.exp(-(offset / width) ** 2))
    alpha = (taper * profile).reshape(H, SS, W, SS).mean(axis=(1, 3))
    rgba = np.full((H, W, 4), 255, np.uint8)
    rgba[..., 3] = np.round(alpha * 255)
    Image.fromarray(rgba).save(OUT / f"DSC_{name}.png", optimize=True)
    edge = max(rgba[0, :, 3].max(), rgba[-1, :, 3].max(), rgba[:, 0, 3].max(), rgba[:, -1, 3].max())
    print(name, "edge alpha", edge)

# Floor mark: an arrowhead pointing up. The Lua flips it for sounds below.
N = 64
mark = Image.new("L", (N * SS, N * SS), 0)
points = [(x * SS, y * SS) for x, y in ((12, 42), (32, 20), (52, 42))]
ImageDraw.Draw(mark).line(points, fill=255, width=9 * SS, joint="curve")
mark = mark.filter(ImageFilter.GaussianBlur(1.5 * SS)).resize((N, N), Image.LANCZOS)
rgba = Image.new("RGBA", (N, N), (255, 255, 255, 0))
rgba.putalpha(mark)
rgba.save(OUT / "DSC_floor.png", optimize=True)

# Icons for the edge of the screen: flat white shapes, readable at about 36 pixels.
IS = 8


def icon(name, paint):
    image = Image.new("L", (N * IS, N * IS), 0)
    paint(Pen(ImageDraw.Draw(image)))
    out = Image.new("RGBA", (N, N), (255, 255, 255, 0))
    out.putalpha(image.resize((N, N), Image.LANCZOS))
    out.save(OUT / f"DSC_icon_{name}.png", optimize=True)


class Pen:
    """ImageDraw in 64-pixel icon coordinates."""

    def __init__(self, draw):
        self.draw = draw

    def shape(self, points, fill=255):
        self.draw.polygon([(x * IS, y * IS) for x, y in points], fill=fill)

    def oval(self, x, y, rx, ry, fill=255):
        self.draw.ellipse([(x - rx) * IS, (y - ry) * IS, (x + rx) * IS, (y + ry) * IS], fill=fill)

    def box(self, x0, y0, x1, y1, r=0, fill=255):
        self.draw.rounded_rectangle([x0 * IS, y0 * IS, x1 * IS, y1 * IS], r * IS, fill=fill)

    def line(self, points, width, fill=255):
        self.draw.line([(x * IS, y * IS) for x, y in points], fill=fill, width=int(width * IS), joint="curve")

    def arc(self, x, y, r, start, end, width):
        self.draw.arc([(x - r) * IS, (y - r) * IS, (x + r) * IS, (y + r) * IS], start, end, 255, int(width * IS))


def gun(p):
    p.box(8, 18, 57, 30, 2)
    p.shape([(11, 28), (27, 28), (22, 51), (8, 51)])
    p.arc(30, 31, 8, 0, 130, 3.5)


def alarm(p):
    p.oval(32, 26, 15, 16)
    p.shape([(17, 25), (47, 25), (51, 45), (13, 45)])
    p.box(9, 43, 55, 48, 2)
    p.oval(32, 52, 6, 5)
    p.box(29, 6, 35, 14, 3)


def vehicle(p):
    p.shape([(20, 16), (44, 16), (51, 32), (13, 32)])
    p.shape([(23, 20), (41, 20), (45, 30), (19, 30)], 0)
    p.box(8, 30, 56, 46, 4)
    p.oval(16, 38, 3.5, 3.5, 0)
    p.oval(48, 38, 3.5, 3.5, 0)
    p.box(11, 44, 20, 53, 2)
    p.box(44, 44, 53, 53, 2)


def helicopter(p):
    p.box(6, 13, 50, 17, 2)
    p.box(26, 15, 30, 24)
    p.oval(26, 33, 17, 12)
    p.shape([(36, 26), (60, 27), (60, 31), (38, 38)])
    p.box(55, 19, 60, 36, 2)
    p.shape([(11, 32), (20, 25), (22, 33)], 0)
    p.line([(12, 50), (42, 50)], 4)
    p.line([(20, 44), (20, 50)], 3)
    p.line([(33, 44), (33, 50)], 3)


def glass(p):
    p.box(10, 8, 54, 56, 3)
    p.box(15, 13, 49, 51, 0, 0)
    for end in ((15, 20), (28, 13), (49, 17), (49, 40), (35, 51), (15, 42)):
        p.line([(31, 31), end], 3)
    p.shape([(31, 21), (40, 28), (37, 39), (26, 40), (22, 29)])
    p.shape([(31, 26), (35, 30), (33, 35), (28, 35), (27, 30)], 0)


def speaker(p):
    p.shape([(8, 25), (18, 25), (31, 13), (31, 51), (18, 39), (8, 39)])


def loud(p):
    speaker(p)
    p.arc(31, 32, 12, -50, 50, 4.5)
    p.arc(31, 32, 21, -50, 50, 4.5)


def noise(p):
    speaker(p)
    p.arc(31, 32, 12, -50, 50, 4.5)


def person(p):
    p.oval(32, 20, 11, 11)
    p.oval(32, 54, 21, 19)
    p.box(0, 55, 64, 64, 0, 0)


def animal(p):
    p.oval(32, 43, 14, 11)
    for x, y in ((13, 30), (25, 18), (39, 18), (51, 30)):
        p.oval(x, y, 6, 8)


def machine(p):
    for step in range(8):
        turn = np.pi * step / 4
        out, side = np.array([np.cos(turn), np.sin(turn)]), np.array([-np.sin(turn), np.cos(turn)])
        p.shape([tuple(32 + out * a + side * b) for a, b in ((14, -5.5), (25, -4), (25, 4), (14, 5.5))])
    p.oval(32, 32, 18, 18)
    p.oval(32, 32, 7.5, 7.5, 0)


for paint in (gun, alarm, vehicle, helicopter, glass, loud, noise, person, animal, machine):
    icon(paint.__name__, paint)

# A soft disc, drawn dark behind an icon so it reads against snow and daylight.
d = np.hypot(*np.mgrid[-31.5:32, -31.5:32]) / 32
rgba = np.full((N, N, 4), 255, np.uint8)
rgba[..., 3] = np.round(np.clip((1 - d) / 0.45, 0, 1) ** 1.5 * 255)
Image.fromarray(rgba).save(OUT / "DSC_disc.png", optimize=True)

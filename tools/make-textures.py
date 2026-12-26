"""Draws the smear, claw mark, soundwave, floor mark, icon and zombie mark textures. Run from anywhere: python tools/make-textures.py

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

# Claw marks for hunting zombies: degrees between scratches, and the least half-width of the arc
# under them, so distant ones have room for all four.
CLAW_GAP, CLAW_HALF = 9, 20

# The same for the soundwaves of TVs, radios and ringing watches: half-width in degrees, height of
# the wave and thickness of its line in pixels. The waves are WAVE degrees long.
DEVICE_SHAPES = {"near": (50, 24, 7), "mid": (36, 19, 6), "far": (25, 15, 5.5)}
WAVE = 9

SS = 4
ys, xs = np.mgrid[0:H * SS, 0:W * SS]
dx = (xs + 0.5) / SS - PIVOT[0]
dy = PIVOT[1] - (ys + 0.5) / SS
offset = np.hypot(dx, dy) - RADIUS
angle = np.degrees(np.arctan2(dx, dy))



def save_ring(name, alpha):
    alpha = alpha.reshape(H, SS, W, SS).mean(axis=(1, 3))
    rgba = np.full((H, W, 4), 255, np.uint8)
    rgba[..., 3] = np.round(alpha * 255)
    Image.fromarray(rgba).save(OUT / f"DSC_{name}.png", optimize=True)
    edge = max(rgba[0, :, 3].max(), rgba[-1, :, 3].max(), rgba[:, 0, 3].max(), rgba[:, -1, 3].max())
    print(name, "edge alpha", edge)


for name, (half, thick) in SHAPES.items():
    taper = np.cos(np.clip(np.abs(angle) / half, 0, 1) * np.pi / 2) ** 2
    # Crisp towards the player, trailing off outwards, thinner at the ends.
    width = thick * (0.35 + 0.65 * taper)
    profile = np.where(offset < 0, np.exp(-(offset / (width * 0.45)) ** 2), np.exp(-(offset / width) ** 2))
    save_ring(name, taper * profile)

for name, (half, thick) in SHAPES.items():
    taper = np.cos(np.clip(np.abs(angle) / max(half, CLAW_HALF), 0, 1) * np.pi / 2) ** 2
    width = thick * (0.35 + 0.65 * taper)
    profile = np.where(offset < 0, np.exp(-(offset / (width * 0.45)) ** 2), np.exp(-(offset / width) ** 2))
    # A fainter smear holds the scratches together. They slant across it, longer in the middle.
    alpha = 0.55 * taper * profile
    for place in (-1.5, -0.5, 0.5, 1.5):
        length = (thick * 0.5 + 38) * (1 if abs(place) < 1 else 0.75)
        along = (offset - length * 0.3) / length
        across = np.radians(angle - place * CLAW_GAP - along * 5) * RADIUS
        ends = np.cos(np.clip(np.abs(along), 0, 1) * np.pi / 2)
        alpha = np.maximum(alpha, ends * np.exp(-(across / (1.5 + 6 * ends)) ** 2))
    save_ring(f"hunt_{name}", alpha)

for name, (half, height, thick) in DEVICE_SHAPES.items():
    taper = np.cos(np.clip(np.abs(angle) / half, 0, 1) * np.pi / 2) ** 2
    # Uneven peaks, like a recording, tallest in the middle to point at the sound.
    swell = height * taper * (0.85 + 0.15 * np.cos(np.radians(angle * 360 / (WAVE * 4))))
    turn = np.radians(angle * 360 / WAVE)
    wave = swell * np.cos(turn)
    slope = swell * np.sin(turn) * (360 / WAVE) / RADIUS
    away = np.abs(offset - wave) / np.sqrt(1 + slope ** 2)
    line = np.exp(-(away / (thick * 0.75)) ** 2)
    # The same soft smear as the zombie arcs, filling the wave and trailing off outwards.
    width = height * (0.35 + 0.65 * taper)
    smear = np.where(offset < 0, np.exp(-(offset / (width * 0.8)) ** 2), np.exp(-(offset / (width * 1.5)) ** 2))
    save_ring(f"device_{name}", np.sqrt(taper) * line + 0.6 * taper * smear * (1 - line))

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


def door(p):
    p.box(12, 5, 52, 59, 3)
    p.box(17, 10, 47, 59, 0, 0)
    # Split down the middle, with the halves knocked apart.
    p.shape([(20, 13), (35, 13), (27, 25), (34, 34), (24, 45), (28, 59), (20, 59)])
    p.shape([(40, 16), (45, 15), (45, 59), (34, 59), (30, 46), (40, 34), (33, 25)])
    p.oval(41, 42, 2.5, 2.5, 0)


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


for paint in (gun, alarm, vehicle, helicopter, glass, door, loud, noise, person, animal, machine):
    icon(paint.__name__, paint)


# Marks beside the arc of a zombie that is banging on something or carries a ringing alarm. They are
# drawn with the same soft, tapered strokes as the claw marks, in 64-pixel icon coordinates. The
# texture shows 8 more on each side, for strokes that run past the edge. The Lua file allows for that.
SPREAD = 80 / N
my, mx = (np.mgrid[0:N * SS, 0:N * SS] + 0.5) / SS * SPREAD - 8


def stroke(x0, y0, x1, y1, width, taper=0.75):
    dx, dy = x1 - x0, y1 - y0
    along = np.clip(((mx - x0) * dx + (my - y0) * dy) / (dx * dx + dy * dy), 0, 1)
    away = np.hypot(mx - x0 - along * dx, my - y0 - along * dy)
    end = np.abs(2 * along - 1)
    return np.exp(-(away / (width * (1 - taper * end ** 2.5))) ** 2) * (1 - 0.35 * end ** 3)


def curve(radius, width, middle=None):
    """A circle around the centre, or a tapered piece of one facing `middle` degrees."""
    line = np.exp(-((np.hypot(mx - 32, my - 32) - radius) / width) ** 2)
    if middle is None:
        return line
    turn = np.abs((np.degrees(np.arctan2(my - 32, mx - 32)) - middle + 180) % 360 - 180)
    return line * np.cos(np.clip(turn / 48, 0, 1) * np.pi / 2)


def merge(*strokes):
    return np.maximum.reduce(strokes)


def window():
    # The frame's strokes cross at the corners and don't quite line up, like the scratches.
    return merge(stroke(12, 4, 11, 60, 4), stroke(52, 3, 53, 61, 4), stroke(4, 10, 60, 9, 4),
                 stroke(4, 54, 61, 55, 4), 0.8 * stroke(32, 8, 32, 56, 3), 0.8 * stroke(10, 32, 54, 32, 3))


def shut_door():
    inside = np.clip((np.minimum(np.minimum(mx - 14, 51 - mx), np.minimum(my - 6, 60 - my))) / 6, 0, 1)
    return merge(stroke(16, 62, 15, 3, 4.2), stroke(49, 3, 50, 62, 4.2), stroke(9, 8, 56, 7, 4.2),
                 stroke(10, 58, 56, 59, 3.6), np.exp(-(np.hypot(mx - 41, my - 38) / 4) ** 2), 0.28 * inside)


def car():
    """Seen from the side: a face-on car at this size would pass for a window."""
    wheels = [np.hypot(mx - x, my - 47) for x in (15, 49)]
    # A cabin narrower than the long body under it, both lightly filled so it reads as one solid shape.
    cabin = np.clip(np.minimum.reduce([my - 12, 33 - my, (mx - 11) + (my - 33) * 0.45,
                                       (52 - mx) + (my - 33) * 0.6]) / 4, 0, 1)
    body = np.clip(np.minimum.reduce([my - 29, 47 - my, mx - 2, 62 - mx]) / 4, 0, 1)
    shell = merge(stroke(10, 31, 19, 12, 3.6, 0.4), stroke(17, 13, 42, 12, 3.8, 0.4), stroke(39, 11, 53, 31, 3.6, 0.4),
                  stroke(1, 32, 63, 31, 4, 0.4), stroke(3, 30, 3, 47, 3.8, 0.4), stroke(61, 30, 61, 47, 3.8, 0.4),
                  stroke(1, 45, 63, 45, 3.8, 0.4), stroke(30, 13, 31, 30, 2.6, 0.4), 0.55 * np.maximum(cabin * 0.4, body))
    # A gap around each wheel keeps them round against the body.
    shell = shell * np.clip((np.minimum(*wheels) - 10) / 3, 0, 1)
    return merge(shell, *[np.clip((9.5 - away) / 3, 0, 1) for away in wheels])


def boarded(mark, y):
    """One plank, placed to leave the panes or the doorknob showing."""
    ends = (-1, y + 7, 65, y - 7)
    return merge(mark * (1 - stroke(*ends, 11, 0.1)), stroke(*ends, 6, 0.5))


def bang():
    """A burst of impact lines, every other one longer."""
    lines = []
    for step in range(8):
        turn = np.radians(step * 45 + 12)
        x, y, reach = np.cos(turn), np.sin(turn), 30 if step % 2 else 24
        lines.append(stroke(32 + x * 9, 32 + y * 9, 32 + x * reach, 32 + y * reach, 3.6, 0.7))
    return merge(*lines)


def ring():
    return merge(curve(14, 3.2), stroke(32, 33, 32, 22, 2.6, 0.4), stroke(31, 32, 40, 37, 2.6, 0.4),
                 *[curve(radius, 2.8, middle) for radius in (22, 29) for middle in (0, 180)])


for name, alpha in {"bang": bang(), "ring": ring(), "window": window(), "door": shut_door(),
                    "vehicle": car(), "windowboarded": boarded(window(), 32), "doorboarded": boarded(shut_door(), 23)}.items():
    alpha = alpha.reshape(N, SS, N, SS).mean(axis=(1, 3))
    rgba = np.full((N, N, 4), 255, np.uint8)
    rgba[..., 3] = np.round(alpha * 255)
    Image.fromarray(rgba).save(OUT / f"DSC_mark_{name}.png", optimize=True)

# A soft disc, drawn dark behind an icon so it reads against snow and daylight.
d = np.hypot(*np.mgrid[-31.5:32, -31.5:32]) / 32
rgba = np.full((N, N, 4), 255, np.uint8)
rgba[..., 3] = np.round(np.clip((1 - d) / 0.45, 0, 1) ** 1.5 * 255)
Image.fromarray(rgba).save(OUT / "DSC_disc.png", optimize=True)

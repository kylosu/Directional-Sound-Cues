"""Make the Workshop GIFs and the road still from filmed clips (needs Pillow).

    python tools/make-workshop-clips.py <run folder>

The run folder is a DevTests run of the `page-clips` batch. The game films the cues without any labels, and
prints where each cue is on every frame. For sound-types.gif this adds the labels as callouts, so they read as
notes on the picture. The preview has none: the zombie walks in where the arc points. A run of only one of the two
remakes only its own files.
"""
import argparse
import math
import re
from collections import defaultdict
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
IMAGES = ROOT / "docs/images/workshop"
FONT = "C:/Windows/Fonts/ariblk.ttf"
PLATE, TEXT, SHADOW = (250, 240, 214), (24, 22, 20), (0, 0, 0)
FRAME_MS = 100
PREVIEW_LIMIT = 520_000  # Steam counts the preview against the 1 MB of cloud storage each player has for this game

NAMES = {"smooth": "Zombie", "claw": "Zombie\nhunting", "mark_door": "Zombie at\na door", "glass": "Window\nbreak",
         "wave": "Radio", "gun": "Gunshot", "vehicle": "Car horn", "helicopter": "Helicopter"}
# The TV plays to the right of the character and the radio to the left.
TV = "TV"
# Crops are x, y, size on a screen 720 high. The wide one also takes in the icons at the bottom.
CLOSE, WIDE = (400, 18, 604), (288, 8, 704)
# How many frames the preview takes to fade back to its start, and how long before its end the still is.
FADE_FRAMES, STILL_BEFORE_END = 2, 5


def read_run(run):
    """{clip: [(image path, [(kind, x, y, alpha)], (screen width, height))]}"""
    clips = defaultdict(list)
    for line in (run / "console.txt").read_text(encoding="utf-8", errors="replace").splitlines():
        found = re.search(r"\[film\] (\w+) (\d+) \d+ (\d+)x(\d+)(.*)", line)
        if not found:
            continue
        clip, number, width, height, rest = found.groups()
        cues = []
        for part in rest.split():
            kind, x, y, alpha = part.split(",")
            cues.append((kind, float(x), float(y), float(alpha)))
        clips[clip].append((run / "screenshots" / f"{clip}-{number}.png", cues, (int(width), int(height))))
    return clips


def draw_label(image, text, at, target, opacity, size):
    """A caption plate with a line to what it names."""
    layer = Image.new("RGBA", image.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    font = ImageFont.truetype(FONT, size)
    box = draw.multiline_textbbox((0, 0), text, font=font, align="center", spacing=0, anchor="la")
    width, height = box[2] - box[0] + size * 0.7, box[3] - box[1] + size * 0.55
    margin = size * 0.25
    x = min(max(at[0], width / 2 + margin), image.width - width / 2 - margin)
    y = min(max(at[1], height / 2 + margin), image.height - height / 2 - margin)
    plate = (x - width / 2, y - height / 2, x + width / 2, y + height / 2)
    line = max(3, round(size * 0.13))
    draw.line((x, y, *target), fill=SHADOW, width=line + 4)
    draw.line((x, y, *target), fill=PLATE, width=line)
    dot = line * 1.3
    draw.ellipse((target[0] - dot, target[1] - dot, target[0] + dot, target[1] + dot), fill=PLATE, outline=SHADOW, width=2)
    draw.rounded_rectangle(plate, radius=size * 0.25, fill=PLATE, outline=SHADOW, width=max(2, size // 12))
    draw.multiline_text((x - (box[2] + box[0]) / 2, y - (box[3] + box[1]) / 2), text, font=font, fill=TEXT, align="center",
                        spacing=0, anchor="la")
    layer.putalpha(layer.getchannel("A").point(lambda v: round(v * opacity)))
    return Image.alpha_composite(image, layer)


def compose(frame, size, crop, heading=None, has_labels=True):
    """One frame, cropped, with its labels."""
    path, cues, (width, height) = frame
    unit = height / 720
    left = width / 2 + (crop[0] - 640) * unit
    top, side = crop[1] * unit, crop[2] * unit
    image = Image.open(path).convert("RGB").crop(tuple(round(v) for v in (left, top, left + side, top + side)))
    image = image.resize((size, size), Image.LANCZOS).convert("RGBA")
    scale = size / side
    text_size = round(size * 0.062)
    for kind, x, y, alpha in cues if has_labels else ():
        x, y = (x - left) * scale, (y - top) * scale
        opacity = min(1, alpha / 0.4)
        if kind not in NAMES or opacity < 0.05:
            continue
        name = TV if kind == "wave" and x > size * 0.55 else NAMES[kind]
        outward = 1 if x > size / 2 else -1
        if kind in ("smooth", "claw", "mark_door"):
            near = (x - outward * size * 0.035, y)
            at = (x + outward * size * 0.09, y + size * 0.2)
            if y < size * 0.4:
                near, at = (x + size * 0.03, y + size * 0.02), (x + size * 0.24, y)
        elif kind == "wave":
            near, at = (x, y), (x + outward * size * 0.2, y + size * 0.1)
        else:
            near = (x, y + size * 0.045)
            at = (x + outward * size * 0.06, y + size * (0.17 if y < size / 2 else -0.17))
            if y > size / 2:
                near = (x, y - size * 0.045)
        image = draw_label(image, name, at, near, opacity, text_size)
    if heading:
        bar = round(size * 0.11)
        titled = Image.new("RGBA", (size, size + bar), (24, 22, 20, 255))
        titled.paste(image, (0, bar))
        ImageDraw.Draw(titled).text((size / 2, bar / 2), heading, font=ImageFont.truetype(FONT, round(size * 0.055)),
                                    fill=(255, 138, 60), anchor="mm")
        image = titled
    return image.convert("RGB")


def changed_mask(frame, before, least):
    """White where any colour channel differs by more than `least`."""
    red, green, blue = ImageChops.difference(frame, before).split()
    return ImageChops.lighter(ImageChops.lighter(red, green), blue).point(lambda v: 255 if v > least else 0)


def make_palette(frames):
    """Half of the colours for the scene and half for what comes and goes. The cues are small and would otherwise
    lose their colours to the scenery."""
    scene = frames[0].quantize(100, method=Image.Quantize.MEDIANCUT).getpalette()[:300]
    pixels = []
    for frame in frames[::3]:
        mask = changed_mask(frame, frames[0], 24).tobytes()
        pixels += [pixel for pixel, moved in zip(zip(*[iter(frame.tobytes())] * 3), mask) if moved][::7]
    side = max(1, int(math.sqrt(len(pixels))))
    moving = Image.new("RGB", (side, side))
    moving.putdata(pixels[:side * side])
    extra = moving.quantize(150, method=Image.Quantize.MEDIANCUT).getpalette()[:450]
    colours = scene + extra
    palette = Image.new("P", (1, 1))
    # The last index is left for "same as before".
    palette.putpalette(colours + colours[:3] * (256 - len(colours) // 3))
    return palette


def save_gif(frames, output, least=7):
    """Stores only the pixels that change by more than `least` from one frame to the next."""
    palette = make_palette(frames)
    shown, written, durations = frames[0], [frames[0].quantize(palette=palette, dither=Image.Dither.NONE)], [FRAME_MS]
    for frame in frames[1:]:
        mask = changed_mask(frame, shown, least)
        if not mask.getbbox():
            durations[-1] += FRAME_MS
            continue
        shown = Image.composite(frame, shown, mask)
        indexed = frame.quantize(palette=palette, dither=Image.Dither.NONE)
        written.append(Image.composite(indexed, Image.new("P", frame.size, 255), mask))
        written[-1].putpalette(palette.getpalette())
        durations.append(FRAME_MS)
    for image in written:
        image.info["transparency"] = 255
    written[0].save(output, save_all=True, append_images=written[1:], duration=durations, loop=0, transparency=255,
                    disposal=1, optimize=False)
    return output.stat().st_size


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("run", type=Path)
    args = parser.parse_args()
    clips = read_run(args.run)

    if clips["preview"]:
        for size in (512, 460, 400, 360):
            frames = [compose(frame, size, CLOSE, has_labels=False) for frame in clips["preview"]]
            frames += [Image.blend(frames[-1], frames[0], i / (FADE_FRAMES + 1)) for i in range(1, FADE_FRAMES + 1)]
            written = save_gif(frames, ROOT / "preview.gif", least=18)
            if written < PREVIEW_LIMIT:
                break
        print(f"preview.gif: {size} px, {written:,} bytes")
        still = clips["preview"][-1 - STILL_BEFORE_END]
        compose(still, 1024, CLOSE, has_labels=False).save(IMAGES / "road.png", optimize=True)

    if clips["zombies"]:
        frames = []
        for clip, heading in (("zombies", "Zombies only"), ("electronics", "Electronics only"), ("others", "Loud noises only")):
            frames += [compose(frame, 600, WIDE, heading) for frame in clips[clip]]
        print(f"sound-types.gif: {save_gif(frames, IMAGES / 'sound-types.gif'):,} bytes")


if __name__ == "__main__":
    main()

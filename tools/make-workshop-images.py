"""Make the Workshop images from in-game captures and the mod's own textures (needs Pillow).

    python tools/make-workshop-images.py --thumbnail-tool <Templates>/Steam/workshop-thumbnail.py

The captures in docs/images/workshop/source come from two DevTests batches: `car-attack` is `vehicle-mark-snow`
from `vehicle-mark-shots`, and the `page-` ones are from `page-shots`. The poster and preview.png are the road
scene, so run make-workshop-clips.py first.
"""
import argparse
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
MOD = ROOT / "Contents/mods/DirectionalSoundCues/42"
TEXTURES = MOD / "media/textures"
IMAGES = ROOT / "docs/images/workshop"
SOURCE = IMAGES / "source"
ROAD = IMAGES / "road-labelled.png"

BACKGROUND, TEXT = (30, 32, 30), (250, 240, 214)
# The mod's "By distance" colours, from Drawing.lua.
NEAR, MID, DEVICE = (255, 92, 66), (255, 199, 107), (92, 199, 255)
KEY = [
    ("Around your character", [
        ("near", MID, "Zombie nearby"),
        ("hunt_near", NEAR, "Zombie hunting someone"),
        ("device_near", DEVICE, "TV, radio or ringing alarm"),
    ]),
    ("Beside an arc", [
        ("mark_window", NEAR, "Banging on a window"),
        ("mark_doorboarded", NEAR, "Banging on a barricaded door"),
        ("mark_vehicle", NEAR, "Attacking a vehicle"),
        ("mark_bang", NEAR, "Banging on something else"),
        ("mark_ring", NEAR, "Carrying a ringing alarm"),
    ]),
    ("At the edge of the screen", [
        ("icon_gun", MID, "Gunshot"),
        ("icon_alarm", MID, "Alarm"),
        ("icon_vehicle", MID, "Car horn or siren"),
        ("icon_helicopter", MID, "Helicopter"),
        ("icon_glass", NEAR, "Window breaking"),
        ("icon_door", NEAR, "Door breaking"),
    ]),
]


def tinted(name, colour, box):
    """A texture in the colour the mod gives it, fitted to a box."""
    texture = Image.open(TEXTURES / f"DSC_{name}.png").convert("RGBA")
    texture = texture.crop(texture.getchannel("A").getbbox())
    bands = [band.point(lambda v, c=c: v * c // 255) for band, c in zip(texture.split()[:3], colour)]
    texture = Image.merge("RGBA", (*bands, texture.getchannel("A")))
    scale = min(box[0] / texture.width, box[1] / texture.height)
    return texture.resize((round(texture.width * scale), round(texture.height * scale)), Image.LANCZOS)


def make_key(font_path):
    columns = len(KEY)
    column, row, top = 470, 96, 90
    rows = max(len(items) for _, items in KEY)
    image = Image.new("RGBA", (columns * column + 20, top + rows * row + 20), BACKGROUND + (255,))
    draw = ImageDraw.Draw(image)
    heading, label = ImageFont.truetype(font_path, 34), ImageFont.truetype(font_path, 25)
    for i, (title, items) in enumerate(KEY):
        x = 30 + i * column
        draw.text((x, 26), title, font=heading, fill=TEXT)
        for j, (name, colour, text) in enumerate(items):
            middle = top + j * row + row // 2
            art = tinted(name, colour, (92, 60))
            image.alpha_composite(art, (x + (92 - art.width) // 2, middle - art.height // 2))
            draw.text((x + 108, middle), text, font=label, fill=TEXT, anchor="lm")
    image.convert("RGB").save(IMAGES / "picture-key.png", optimize=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--thumbnail-tool", required=True, type=Path)
    parser.add_argument("--title-font", default="C:/Windows/Fonts/impact.ttf")
    parser.add_argument("--key-font", default="C:/Windows/Fonts/seguisb.ttf")
    args = parser.parse_args()

    def compose(output, size, *pictures):
        subprocess.run([sys.executable, args.thumbnail_tool, "--title", "Directional Sound Cues", "--font",
                        args.title_font, "--accent", "#ff6a2a", "--version", "B42", "--size", size,
                        "--output", output, *pictures], check=True)

    def crop(name, box):
        """A capture without the game's interface around it."""
        Image.open(SOURCE / f"{name}.png").convert("RGB").crop(box).save(IMAGES / f"{name}.png", optimize=True)

    poster = MOD / "poster.png"
    Image.open(ROAD).convert("RGB").resize((512, 512), Image.LANCZOS).save(poster, optimize=True)
    house = "455,190,360,405"
    compose(IMAGES / "cover.png", "1280x720", "--before", SOURCE / "page-house-without.png", "--before-crop", house,
            "--after", SOURCE / "page-house-with.png", "--after-crop", house)
    # The game's uploader takes a 256 x 256 PNG. preview.gif replaces it on the Workshop page.
    Image.open(poster).convert("RGB").resize((256, 256), Image.LANCZOS).save(ROOT / "preview.png", optimize=True)
    crop("car-attack", (300, 150, 1100, 600))
    crop("page-house-with", (60, 20, 1060, 583))
    crop("page-yard-with", (60, 20, 1060, 583))
    crop("page-settings", (192, 72, 1088, 648))
    make_key(args.key_font)


if __name__ == "__main__":
    main()

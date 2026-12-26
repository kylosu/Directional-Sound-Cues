# Changelog

<!-- Agent read route: read only the newest relevant release; locate older versions by searching `^## ` headings. -->

## 0.1.0 - 2026-12-25

### Added

- Added soft arcs around the character that point at zombies you can hear. Close zombies are wide and red, and distant ones are thin and pale. Calm zombies get fainter arcs than alert ones, and walls shorten the range. An arc stays on while a zombie pauses between groans.
- Added small icons near the edge of the screen for gunshots, alarms, car horns, sirens, helicopters, windows or doors breaking, and other loud noises. Each icon pulses once, then stays while the sound lasts. At most three show at a time.
- Added optional icons for people, animals, machines and everyday noises. These are off by default.
- Added support for NPCs from Stay With Me, which count as people instead of zombies. Their gunshots show an icon unless the NPC is on your screen.
- Added distance shading based on your character's hearing. The scale runs to 40 tiles with normal hearing, farther with Keen Hearing, and less with Hard of Hearing or anything worn over the ears.
- Added an arrowhead beside a cue when the sound is on a floor above or below.
- Added mod options for strength, distance from the character, time on screen, number of zombie cues, colour, each kind of sound and a distance number.

### Internal

- Added `tools/make-textures.py`, which draws the textures and icons.

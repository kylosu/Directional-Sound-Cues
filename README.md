# Directional Sound Cues

A Project Zomboid mod that shows where sounds come from. Arcs around your character point at zombies you can hear, and small icons near the edge of the screen show gunshots, alarms and other loud noises.

It needs Build 42.20 or later.

## Cues

### Zombies

An arc points at each zombie that is close enough to hear, including zombies behind walls. Close zombies get wide arcs and distant ones get thin, fainter arcs. Calm zombies are fainter than alert ones, and walls shorten the range. Zombies in the same direction share an arc.

Claw marks replace the smooth arc when a zombie is chasing or attacking someone. In multiplayer, that can be another player.

A small picture beside an arc shows what else the zombie is doing:

| Picture | Meaning |
| --- | --- |
| Window or door | It is banging on one. A plank across means it is barricaded. |
| Car | It is attacking a vehicle with someone in it, or an empty one with its siren on. Zombies leave quiet, empty vehicles alone. |
| Burst of lines | It is banging on something else, such as a fence or wall. |
| Watch | It carries a ringing alarm. |

When zombies share an arc, one picture shows, in this order: window, door, barricaded window, barricaded door, car, burst, watch.

If you limit how many zombie cues show at once, the most urgent zombies get them. The order is:

1. Zombies banging on a window or door, and any zombie within 4 tiles
2. Hunting zombies
3. Alert zombies
4. Calm zombies

Between two equally urgent zombies, the closer one gets the cue. A zombie that already has a cue keeps it unless the other is clearly closer.

### Electronics

A blurred soundwave, inside the zombie arcs, points at TVs, radios, and ringing watches and alarm clocks. Ones you carry are left out, as is the radio in your own vehicle.

### Icons

Icons near the edge of the screen show:

- gunshots, alarms, car horns, sirens, helicopters and other loud noises
- windows, doors and built objects breaking

At most three icons show at a time. Breaking icons come first, use the colour for close sounds, pulse three times and stay for at least 5 seconds. A window can be heard breaking up to 45 tiles away and a door up to 35, less through walls or with Hard of Hearing.

You can also turn on icons for other people, animals, machines (running generators and laundry machines) and everyday noises such as doors, passing cars and thunder.

NPCs from Stay With Me count as people instead of zombies. Their gunshots show an icon unless the NPC is on your screen.

### Colours

| Colour option | Close to far | Breaking icons | Soundwaves |
| --- | --- | --- | --- |
| By distance | Red to pale | Red | Blue |
| White | White | White | White |
| Colour-blind (orange to blue) | Orange to blue | Orange | Yellow |

### Floors and hearing

An arrowhead beside a cue means the sound is on a floor above or below.

Cues shade from near to far according to your character's hearing. With normal hearing the scale runs to 40 tiles. Keen Hearing stretches it, and Hard of Hearing shortens it and cuts how far you pick up sounds. Anything worn over the ears changes the shading but doesn't hide cues.

## Options

Change these in the game under Options, then Mods.

| Option | Choices | Default |
| --- | --- | --- |
| Strength | Faint, Normal, Strong | Normal |
| Distance from character | Close, Medium, Far, Very far | Medium |
| Time on screen (how long an arc stays after the last sound) | Short (0.5 seconds), Normal (1.2 seconds), Long (2.5 seconds) | Normal |
| Most zombie cues at once (most urgent first) | 2, 3, 4, 6, 8, No limit | No limit |
| Zombie sounds | All within earshot, Alert zombies only, Off | All within earshot |
| Hide zombies you can see | On, Off | Off |
| Zombie cues only while sneaking | On, Off | Off |
| Colour | By distance, White, Colour-blind (orange to blue) | By distance |
| Electronics | On, Off | On |
| Icons: loud noises (includes breaking) | On, Off | On |
| Icons: other people | On, Off | Off |
| Icons: animals | On, Off | Off |
| Icons: machines | On, Off | Off |
| Icons: everyday noises | On, Off | Off |
| Show distance in tiles | On, Off | Off |

## Compared with other sound mods

Pick this one if you want to know what a zombie is doing as well as where it is. If you play with Project Viewpoint, use Visual Sounds KA, which supports it.

| Feature | Directional Sound Cues | [Visual Sounds KA](https://steamcommunity.com/sharedfiles/filedetails/?id=3778861193) | [Visual Sound Cues](https://steamcommunity.com/sharedfiles/filedetails/?id=3779020636) | [Sound Direction Indicator (42.20)](https://steamcommunity.com/sharedfiles/filedetails/?id=3774243294) |
| --- | --- | --- | --- | --- |
| Separate cue for hunting zombies | Yes, claw marks | Not mentioned | Not mentioned | No |
| Marks zombies that are banging | Yes, and shows what they are hitting | Yes | Yes | No |
| Separate alert for breaking windows and doors | Yes | Not mentioned | Not mentioned | No |
| Several sounds at once | Yes | Yes | Yes | No, one arrow |
| Who gets a cue when you set a limit | Most urgent zombies | Not mentioned | Nearest sounds | No limit setting |
| Colour-blind colours | Yes | Not mentioned | Not mentioned | No |
| Hides zombies you can see | Optional | Optional | Not mentioned | No |
| Shows floor above or below | Yes | Yes | Yes | No |
| Key to turn cues on and off | No | Not mentioned | Yes | No |
| Multiplayer | Not tested on a server | Yes | Yes | Not mentioned |
| Project Viewpoint support | Not tested | Yes | Not mentioned | No |

"Not mentioned" means the mod's Workshop page doesn't say. Checked in December 2026.

## Installation

1. Copy `Contents/mods/DirectionalSoundCues` into the `Zomboid/mods` folder in your user folder.
2. Enable Directional Sound Cues in the game's Mods menu.

## Incompatible mods

Don't run it with Sound Direction Indicator, Visual Sounds KA or Visual Sound Cues. Each one adds a second set of cues.

## Limits

- A zombie's cue stays on through the silent pauses in its groans.
- Deaf characters get no cues.
- Split-screen isn't supported.
- Multiplayer hasn't been tested on a server.
- The mod judges shots through windows from your aim, so some of them can still show a breaking icon.
- Jukeboxes show nothing in single-player.

## Building from source

The mod is plain Lua and needs no build step. To redraw the textures, install Python with NumPy and Pillow, then run:

```
python tools/make-textures.py
```

To remake the poster and Workshop images, run the `page-clips` test batch, then run these with that run's folder and the path to the GlobalTemplates checkout:

```
python tools/make-workshop-clips.py <run folder>
python tools/make-workshop-images.py --thumbnail-tool <GlobalTemplates>/Steam/workshop-thumbnail.py
```

## Credits

Inspired by Sound Direction Indicator by Nolan Ritchie. It shares no code or art with that mod.

## License

Released under the **GNU General Public License v3.0**. See [`LICENSE`](LICENSE) for the complete terms.

Commercial use is allowed. Distributed modified versions must remain under GPLv3 and make corresponding source available as required by the license.

## Links

Support me on Ko-fi.

[![Support me on Ko-fi](https://img.shields.io/badge/Support_me_on_Ko--fi-72a4f2?style=for-the-badge&logo=kofi&logoColor=white)](https://ko-fi.com/I7L525WMJ6)

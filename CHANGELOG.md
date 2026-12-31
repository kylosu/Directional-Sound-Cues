# Changelog

<!-- Agent read route: read only the newest relevant release; locate older versions by searching `^## ` headings. -->

## 0.4.0 - 2026-12-31

### Added

- Added an option to show zombie arcs and claw marks only while you are sneaking. Soundwaves and icons still show when you stand. It is off by default.

## 0.3.0 - 2026-12-26

Multiplayer hasn't been tested on a server in this release.

### Added

- Added a colour-blind choice to the colour option. Cues run from orange up close to blue far away, breaking windows and doors are orange, and soundwaves are yellow.
- Added a car beside the arc of a zombie that is attacking a vehicle with someone in it, or an empty one with its siren on. When zombies share an arc, the car comes after the window and door marks and before the burst.

### Changed

- Changed which zombies get arcs when you limit how many show. Zombies banging on a window or door, or within 4 tiles, come first, then hunting, alert and calm ones. It used to go by distance alone.

### Fixed

- Fixed no alert showing when your hit broke a door or built object that a zombie was banging on.
- Fixed a calm zombie's noise bringing back the claw marks or mark of an older arc that was fading out.
- Fixed your own window break staying on screen in multiplayer when another noise already had an icon in that direction.
- Fixed a window that broke beyond your gun's range being hidden as your own shot.
- Fixed a breaking glass icon showing when you smash or shoot out a car window yourself.

### Internal

- Split the code that finds, sorts and filters sounds out of the main file. Every sound now goes through the same option, hearing and distance checks.
- Split keeping track of cues from drawing them. The mod now listens and times cues on game ticks, even while the interface is hidden, and keeps them separately for each player. Only the first player gets cues, as before.

## 0.2.0 - 2026-12-26

The multiplayer fixes in this release haven't been tested on a server.

### Added

- Added claw marks in place of the smooth arc for zombies that are chasing or attacking someone. In multiplayer, that can be another player. If zombies share an arc, one hunter gives it claw marks.
- Added an option to hide arcs for zombies your character can see. Zombies behind you, behind walls or off screen keep theirs. It is off by default.
- Added a window or door beside the arc of a zombie that is banging on one, with a plank across it if it is barricaded. A burst of lines means the zombie is banging on something else, such as a fence or wall.
- Added a watch beside the arc of a zombie carrying a ringing alarm, such as a player who turned.
- Added a rule for zombies that share an arc. The most urgent mark shows, in this order: window, door, barricaded window, barricaded door, burst, watch.
- Added a broken door icon for doors that give way. They used to get the loud noise icon.
- Added a blurred blue soundwave that points at TVs, radios, and ringing watches and alarm clocks. It sits inside the zombie arcs, has its own option and is on by default.

### Changed

- Changed the icons for windows, doors and built objects breaking to stand out. They are always red unless you chose white cues, pulse three times, stay for at least 5 seconds, and take priority over gunshots and alarms.
- Changed how far away you get an icon for something breaking, to match the game's audio. It was 20 tiles. Now it is up to 45 for windows and 35 for doors, and less through walls or with Hard of Hearing.
- Changed zombies that are eating to count as calm. They get a fainter arc, and "Alert zombies only" hides them.
- Marked Visual Sounds KA as incompatible, because running both mods shows two sets of cues.
- Moved TVs and radios out of the machine icons, which now cover generators and laundry machines.
- Moved ringing watches and alarm clocks out of the everyday icons. They can now be heard from up to 60 tiles away instead of a few, to match the game's audio.

### Fixed

- Fixed old sounds appearing as new ones when you bring back a hidden interface.
- Fixed zombies breaking a window or door right beside you without showing an icon.
- Fixed an icon showing when your own hit breaks a window from a distance.
- Fixed an icon showing when you shoot through a window. The mod judges this from your aim just after you fire, so it can miss some shots.
- Fixed smashed car windows showing the loud noise icon instead of glass.
- Fixed house alarms showing as gunshots in multiplayer. The icon can start as a gun and turns into an alarm when the sound repeats.
- Fixed horns, car alarms and sirens showing as other loud noises in multiplayer. Your own vehicle's horn and siren get no icon.
- Fixed car alarms showing as other loud noises as they start. Your own vehicle's alarm gets no icon.
- Fixed no breaking icon in multiplayer when another player breaks a door or something built.
- Fixed some noises from calm zombies showing as full-strength arcs, even with "Alert zombies only" on. The option now hides them, and with all zombies shown they get the fainter arc.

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

# Directional Sound Cues 0.2.0 and 0.3.0: fixes, restructure and features

Status: ready-for-agent

Terms used here:

- **Cue**: anything the mod draws for a sound. An **arc** is a zombie's cue around the character, a **soundwave** is a cue for electronics, and an **icon** is a cue near the edge of the screen.
- **Mark**: the small picture beside an arc, such as a window or a watch.
- **Breach**: a window or door giving way.
- **Sourceless sound**: a sound the game reports without saying what made it.

## Problem Statement

Players rely on the cues to know what they can hear and where it is. Some cues are wrong or misleading:

- In multiplayer, a house alarm shows as a gunshot. Horns, car alarms and sirens show as a generic loud noise, and a jukebox probably does too.
- After the player hides the interface and brings it back, old sounds appear as if they were new.
- A window the player breaks from a distance sets off the red breach alert meant for zombies breaking in.
- A smashed car window usually shows the generic loud icon instead of glass.
- "Alert zombies only" doesn't apply to zombie noises the game reports as events.
- With a limit on zombie cues, a calm zombie can replace one that is breaking in, because only distance counts.

Some players are also poorly served. A player who is deaf or hard of hearing gets fewer cues, or none, if their character has a hearing trait. The colours run from red to pale, which is hard to read with some types of colour blindness. Nothing shows that a zombie is attacking a vehicle.

For the maintainer, one large file mixes listening, classifying, tracking and drawing. Sounds arrive by two paths that apply different filters, which caused some of these bugs. Several recent features have no tests, and the mod has no README.

## Solution

Two releases:

- **0.2.0** ships the current uncommitted batch with the bug fixes, tests for behaviour that has none, and a README.
- **0.3.0** restructures the mod in stages without changing what players see, then adds an accessibility mode, urgency-based limits, a colour-blind palette and a vehicle attack mark.

## User Stories

### 0.2.0: correct cues

1. As a multiplayer player, I want a house alarm to show the alarm icon, so that I don't mistake it for a gunfight.
2. As a multiplayer player, I want a distant gunfight to keep its gun icon, so that fixing alarms doesn't hide real shooting.
3. As a multiplayer player, I want horns, car alarms and sirens to show the vehicle icon, so that I know a vehicle is drawing zombies.
4. As a multiplayer player, I want a jukebox to count as a machine, so that it follows the machine option and isn't shown as a danger.
5. As a multiplayer player, I want no icon for my own vehicle's horn or siren, so that my own noise doesn't distract me.
6. As a player who hides the interface, I want sounds made while it was hidden to expire normally, so that old gunshots don't appear when it returns.
7. As a player who hides the interface, I want sounds that are still going when it returns to show straight away, so that I don't miss a current threat.
8. As a player, I want no cue when my own hit breaks a window or door, so that the breach alert keeps its meaning.
9. As a player, I want no cue when I shoot through a window at a zombie, so that my own shot isn't reported as a break-in.
10. As a player fighting in one room, I want the full breach alert when something breaks elsewhere, so that attacking doesn't hide a break-in.
11. As a player, I want the full breach alert when a zombie was banging on the window or door that broke, even if I hit it too, so that I know the way in is open.
12. As a multiplayer player, I want to be alerted when someone else breaks a window or door, so that I know about it.
13. As a player, I want a smashed car window to show the glass icon, so that the picture matches the sound.
14. As a player using "Alert zombies only", I want calm zombies hidden however their noise was detected, so that the option does what it says.
15. As a player, I want a calm zombie's arc to stay equally faint however its noise was detected, so that it doesn't flash brighter for no reason.
16. As a player, I want the current batch's claw marks, marks, soundwaves and breach alerts to keep working as they do now, so that the fixes don't cost me features.
17. As a Workshop visitor, I want a README that explains the cues and options, so that I can decide whether to use the mod.
18. As a multiplayer player, I want the release notes to say multiplayer hasn't been tested, so that I know what to expect.

### 0.3.0: structure and performance

19. As a player, I want the restructured version to show the same cues as 0.2.0, so that an update doesn't change what I've learned to read.
20. As a player with an existing setup, I want my saved options to survive the update, so that I don't have to set them again.
21. As a player in a large horde, I want the mod to do little work for sounds it won't show, so that it doesn't cost frame rate.
22. As a multiplayer player, I want sourceless sounds handled without searching every zombie where possible, so that busy servers stay smooth.
23. As the maintainer, I want every sound to pass through the same filters, so that a new option can't be missed on one path.
24. As the maintainer, I want one place that identifies sourceless sounds, so that a game update means checking one table.
25. As the maintainer, I want cues stored per player, so that split-screen can be added later without another restructure.
26. As the maintainer, I want listening separate from drawing, so that hiding the interface can't affect it.

### 0.3.0: accessibility mode

27. As a deaf player, I want cues even if my character is Deaf, so that I can play that character and still use the mod.
28. As a player who is hard of hearing, I want to ignore my character's Hard of Hearing trait, so that I get the same information as a hearing player.
29. As a player wearing a helmet or ear protection, I want accessibility mode to ignore it, so that cue strength reflects normal hearing.
30. As a player with Keen Hearing, I want to keep its bonus in accessibility mode, so that turning it on never makes my cues worse.
31. As a player, I want walls and distance to limit cues in accessibility mode, so that it doesn't reveal what nobody could hear.
32. As a player, I want the tooltip to say it cancels the drawback of the hearing traits, so that I can make a fair choice.
33. As a player who doesn't need it, I want accessibility mode off by default, so that hearing traits still matter.

### 0.3.0: urgency-based limits

34. As a player with a cue limit, I want zombies that are breaking in shown first, so that I can defend the way in.
35. As a player with a cue limit, I want hunting zombies shown before alert ones, and alert before calm, so that the biggest threats keep their arcs.
36. As a player with a cue limit, I want zombies within about 4 tiles to count as most urgent, so that a calm one behind me isn't dropped.
37. As a player with a cue limit, I want the closest zombie to win when urgency is equal, so that the choice makes sense.
38. As a player with a cue limit, I want arcs not to flicker between similar zombies, so that they stay readable.
39. As a player with no limit, I want nothing to change, so that every zombie I can hear still shows.

### 0.3.0: palette and vehicle mark

40. As a colour-blind player, I want near and far cues to differ in a palette I can read, so that I can judge distance.
41. As a colour-blind player, I want breaches to use the palette's strongest colour, so that they still stand out.
42. As a colour-blind player, I want soundwaves to differ from distant arcs, so that I don't confuse a radio with a zombie.
43. As a player using white cues, I want everything to stay white, so that my choice is respected.
44. As a player in a vehicle, I want a car beside the arc of a zombie attacking it, so that I know when to drive off.
45. As a player on foot, I want the same mark when a zombie attacks my parked vehicle, so that I can save it.
46. As a player, I want a window or door mark to win over the car on a shared arc, so that a break-in at home comes first.

## Implementation Decisions

### Order of work

- Commit the current uncommitted batch first, on its own, so that every later change can be compared with it.
- 0.2.0 fixes go into the current structure. The restructure starts only after 0.2.0 is complete.
- The restructure goes in stages. Each stage keeps the mod working and leaves what players see unchanged. Features come after it.

### Sourceless sounds

- On multiplayer clients, the game keeps a sound's source only when it is a character. Alarms, vehicles and jukeboxes arrive sourceless.
- Identify sourceless sounds by radius and volume together. Where the tile is loaded, use what stands on it as confirmation.
- Values read from the game's code in 42.23:

| Sound | Radius | Volume |
| --- | --- | --- |
| House alarm | 600 | 600 |
| Distant gunfight | 600 | 600 |
| Helicopter | 500 | 500 |
| Horn, car alarm | 150 | 150 |
| Siren | 100 | 60 |
| Jukebox | 70 | 70 |
| Window, door, wall or car window giving way | 10 | 20 |
| Thunder | 5000 | 5000 |

- A house alarm and a distant gunfight have identical values. The first report shows the gun icon. If another arrives from the same tile within a short time, the cue becomes an alarm. An alarm repeats constantly, so the change should happen before the icon has faded in.
- These rules aren't limited to multiplayer clients. That keeps one path and lets single-player tests imitate the sounds.
- A sourceless vehicle sound from the player's own vehicle gets no cue.

### Breaches

- When a character hits a window, door or built object, the game first reports a sound from that character on the object's tile, then the sourceless break. The mod remembers the player's latest hit and tile. A break on that tile straight afterwards is the player's own and gets no cue.
- A shot that passes through a window at a target skips the hit report. For that case only, hide a window breaking if the player fired within roughly the last half second and the window lies in their line of aim. This is a guess and should be kept narrow.
- If a zombie was banging on the object, the breach always shows. This takes priority over both rules above.
- The existing rule that ignores breaks right beside the player stays, with its exception for zombies.
- If a break isn't at a building's window or door but a vehicle is on the tile, it gets the glass icon.

### Hidden interface

- Cues expire by game time that passes whether or not the interface is drawn. Time still stops while the game is paused.
- In 0.2.0, this can be the smallest change that achieves it. In 0.3.0, listening and the clock run from the game tick, and drawing only reads cues.

### Structure in 0.3.0

- **Listening** finds sounds by polling and by game events, and produces one common record for both: position, source, group, icon, reach, urgency, mark, and whether the zombie is calm or hunting.
- **Classifying** decides the group and icon, and holds the table of sourceless sounds.
- **Filtering** applies options, hearing and distance in one place to every record.
- **Tracking** owns cues for each player: merging, limits, holding and fading.
- **Drawing** turns cues into textures and holds no sound logic.
- Keep the measured hearing ranges, artwork, drawing maths and merge angle.
- Only the first player gets cues for now, though state is kept per player.
- Option identifiers and the order of existing choices don't change, because saved settings store choices by position. New choices go at the end.

### Performance

- Reject a sound by distance and option before any work that searches zombies.
- Search zombies only for sourceless sounds that nothing cheaper can identify.
- Read options once per listening pass and once per frame.
- No speed gain is claimed, because nothing has been measured.

### Features in 0.3.0

- **Accessibility mode** is a tick box, off by default. It ignores Deaf, Hard of Hearing and worn items, for both reach and cue strength. Keen Hearing keeps its bonus. There is no server setting.
- **Urgency** applies when a zombie cue limit is set. The order is breaking in, hunting, alert, calm. Breaking in means banging on a window or door, barricaded or not. Zombies within 4 tiles rank with breaking in. Distance decides within a rank. A zombie banging on something else, or attacking a vehicle, ranks by whether it is hunting or alert. Zombies that already have a cue keep a small advantage, including when the limit is applied.
- **Colour-blind palette** is one new choice in the colour option: orange up close to blue far away. Breaches use its strongest near colour. Electronics get a colour distinct from both ends.
- **Vehicle attack mark** is a car in the existing brush style, made by the existing texture tool. It shows for zombies attacking any vehicle. Mark order becomes window, door, barricaded window, barricaded door, vehicle, burst, watch.

### Release

- 0.2.0 and 0.3.0 each update the mod version and changelog. The 0.2.0 notes say the multiplayer fixes haven't been tested on a server.
- The README describes the cues, options, supported game version, incompatible mods and limits.

## Testing Decisions

- **One seam:** the existing in-game tests, which cause a sound and check what the mod draws. They don't look at internals, so they should pass unchanged through the restructure. No new seam is needed.
- A good test makes something happen in the game and checks the kind, direction, number and strength of cues. It doesn't call the mod's own functions.
- Fix the test recorder first. It must tell arcs, claw marks, soundwaves and marks apart. It currently counts a mark as an extra arc.
- Prior art: the helicopter case imitates a sound by radius, and the window, horn, gunfight and house alarm cases use real ones.

**Cases to add for 0.2.0**

- Claw marks for a hunting zombie, and a smooth arc for a calm one.
- Window, door, barricaded and burst marks.
- "Hide zombies you can see".
- Soundwaves for electronics.
- A breach taking priority over other icons.
- Imitated sourceless sounds: alarm, gunfight, horn, siren and jukebox. These cover the rules, not the network.
- Sounds made while the interface is hidden don't appear late.
- A break by the player's own hit, by a zombie, and elsewhere while the player attacks.
- A smashed car window.
- "Alert zombies only" with a reported noise from a calm zombie.

**Cases to add for 0.3.0**

- Accessibility mode with Deaf and with Hard of Hearing, and that walls still limit it.
- Cue limits by urgency, including the 4-tile rule.
- The colour-blind palette on near, far, breach and electronics cues.
- The vehicle attack mark, and its order on a shared arc.

**When to run them**

- Run the affected cases while working. Run the whole suite before each release and after each stage of the restructure.
- Check the palette and vehicle mark by eye in screenshots before 0.3.0 ships.

## Out of Scope

- Testing on a multiplayer server.
- Split-screen support.
- A key to turn cues on and off.
- A sandbox or server setting for accessibility mode.
- Separate palettes for each type of colour blindness, and custom colours.
- Measuring performance.
- Workshop publication.

## Further Notes

- The game facts come from reading the code of Build 42.23.0. The bugs were found the same way and haven't been reproduced in-game.
- The riskiest fix is telling house alarms from distant gunfights. If alarm reports don't repeat quickly on a real server, alarms will keep the gun icon.
- Accessibility mode lets anyone take a hearing trait for its points and cancel the drawback. This is accepted.
- These details fill gaps the interview didn't cover, and can be changed: Keen Hearing keeps its bonus in accessibility mode, banging on fences or walls doesn't count as breaking in, and an alarm may start as a gun icon for a moment.

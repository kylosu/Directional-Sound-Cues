# 03: Show the right icons for multiplayer sounds

**What to build:** Multiplayer players see the right icon for alarms, gunfights, vehicles and jukeboxes. On a client, the game drops a sound's source unless it is a character, so the mod identifies these sounds by radius and volume together. The values are in the spec's table.

**Blocked by:** 01 (Commit the current batch)

**Status:** ready-for-agent

**Recommended model:** sonnet

**Spec:** `.scratch/fixes-restructure-features/spec.md`

- [ ] A sourceless house alarm shows the alarm icon once it repeats from the same tile
- [ ] A single sourceless distant gunfight keeps its gun icon
- [ ] Sourceless horns, car alarms and sirens show the vehicle icon
- [ ] A sourceless jukebox counts as a machine and follows the machine option
- [ ] A sourceless horn or siren from the player's own vehicle shows nothing
- [ ] What stands on the tile is used as confirmation when the tile is loaded
- [ ] The rules also run in single-player, so tests can imitate the sounds
- [ ] Tests imitate the alarm, gunfight, horn, siren and jukebox
- [ ] The existing real horn, gunfight and house alarm cases still pass
- [ ] The changelog lists the fix without claiming it was tested on a server

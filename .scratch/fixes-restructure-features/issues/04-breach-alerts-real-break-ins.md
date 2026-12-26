# 04: Show breach alerts only for real break-ins

**What to build:** The red breach alert means something is breaking in. Players get no alert for their own hits, still get one for breaks elsewhere, and see glass when a car window smashes.

When a character hits a window, door or built object, the game reports a sound from that character on the object's tile just before the sourceless break. That identifies the player's own breaks. A shot that passes through a window at a target has no such report, so that case needs a guess.

**Blocked by:** 01 (Commit the current batch)

**Status:** ready-for-agent

**Recommended model:** sonnet

**Spec:** `.scratch/fixes-restructure-features/spec.md`

- [x] A window or door broken by the player's own hit shows nothing, at any distance
- [x] A break elsewhere shows the full alert while the player is attacking something else
- [x] A break where a zombie was banging shows the full alert, even if the player hit it too
- [x] A window that breaks in the player's line of aim, within about half a second of firing, shows nothing. The guess applies to windows only
- [ ] Breaks caused by other players still show the alert
- [x] A smashed car window shows the glass icon
- [x] Breaks right beside the player are still ignored unless a zombie caused them
- [x] Tests cover a break by the player's hit, by a zombie, elsewhere while attacking, and a car window
- [x] The existing real window case still passes, and the changelog lists the fixes

## Notes

- Other players: a window another player breaks shows the alert. A door or built object they break reports only their own 20/20, the same as a hit that leaves it standing, so it can't be alerted. This criterion stays open.
- Any weapon hit smashes a window, unless it is invincible.
- A zombie in `attackvehicle` has no thump target, so a car window it smashes right beside a seated player is still ignored.

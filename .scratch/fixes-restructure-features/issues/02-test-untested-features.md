# 02: Test the features that have no tests

**What to build:** The in-game tests cover the cues added in the current batch, so the fixes and restructure can't break them unnoticed. Tests make something happen in the game and check what is drawn, never the mod's internals.

**Blocked by:** 01 (Commit the current batch)

**Status:** ready-for-agent

**Recommended model:** sonnet

**Spec:** `.scratch/fixes-restructure-features/spec.md`

- [ ] The test recorder tells smooth arcs, claw marks, soundwaves and marks apart, and a mark no longer counts as an extra arc
- [ ] A hunting zombie gives claw marks, and a calm one gives a smooth arc
- [ ] Zombies banging on a window, a door, a barricaded opening and something else give the matching marks
- [ ] "Hide zombies you can see" removes the arc of a visible zombie and keeps the arc of one out of sight
- [ ] An electronic device gives a soundwave, and turning the option off removes it
- [ ] A breach takes priority over other icons when there isn't room for all of them
- [ ] The new and existing cases pass
- [ ] This ticket changes tests only. A bug the tests uncover is reported, not fixed here

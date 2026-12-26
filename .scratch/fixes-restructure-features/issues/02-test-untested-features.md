# 02: Test the features that have no tests

**What to build:** The in-game tests cover the cues added in the current batch, so the fixes and restructure can't break them unnoticed. Tests make something happen in the game and check what is drawn, never the mod's internals.

**Blocked by:** 01 (Commit the current batch)

**Status:** done

**Recommended model:** sonnet

**Spec:** `.scratch/fixes-restructure-features/spec.md`

- [x] The test recorder tells smooth arcs, claw marks, soundwaves and marks apart, and a mark no longer counts as an extra arc
- [x] A hunting zombie gives claw marks, and a calm one gives a smooth arc
- [x] Zombies banging on a window, a door, a barricaded opening and something else give the matching marks
- [x] "Hide zombies you can see" removes the arc of a visible zombie and keeps the arc of one out of sight
- [x] An electronic device gives a soundwave, and turning the option off removes it
- [x] A breach takes priority over other icons when there isn't room for all of them
- [x] The new and existing cases pass
- [x] This ticket changes tests only. A bug the tests uncover is reported, not fixed here

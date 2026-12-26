# 09: Separate cue tracking from drawing

**What to build:** Listening and the clock run on game ticks, cues are stored for each player, and drawing only reads them. Players see the same cues as in 0.2.0. Hiding the interface can no longer affect listening, and split-screen can be added later without another restructure.

**Blocked by:** 08 (Send every sound through one path)

**Status:** ready-for-agent

**Recommended model:** opus

**Spec:** `.scratch/fixes-restructure-features/spec.md`

- [ ] Listening and cue timing run from the game tick, whether or not the interface is drawn
- [ ] Cues still freeze while the game is paused
- [ ] Merging, limits, holding and fading belong to tracking, which keeps separate state for each player
- [ ] Drawing holds no sound logic
- [ ] The simpler fix from ticket 05 is replaced, not kept beside the new one
- [ ] Only the first player gets cues, as before
- [ ] Artwork, drawing maths and merge angle are unchanged
- [ ] State from an earlier save doesn't carry over when another is loaded
- [ ] The full in-game test suite passes without changing what any case expects

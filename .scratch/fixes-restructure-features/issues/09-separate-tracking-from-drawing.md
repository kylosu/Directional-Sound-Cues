# 09: Separate cue tracking from drawing

**What to build:** Listening and the clock run on game ticks, cues are stored for each player, and drawing only reads them. Players see the same cues as in 0.2.0. Hiding the interface can no longer affect listening, and split-screen can be added later without another restructure.

**Blocked by:** 08 (Send every sound through one path)

**Status:** done

**Recommended model:** opus

**Spec:** `.scratch/fixes-restructure-features/spec.md`

- [x] Listening and cue timing run from the game tick, whether or not the interface is drawn
- [x] Cues still freeze while the game is paused
- [x] Merging, limits, holding and fading belong to tracking, which keeps separate state for each player
- [x] Drawing holds no sound logic
- [x] The simpler fix from ticket 05 is replaced, not kept beside the new one
- [x] Only the first player gets cues, as before
- [x] Artwork, drawing maths and merge angle are unchanged
- [x] State from an earlier save doesn't carry over when another is loaded
- [x] The full in-game test suite passes without changing what any case expects

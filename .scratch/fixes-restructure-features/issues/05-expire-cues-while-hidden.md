# 05: Expire cues while the interface is hidden

**What to build:** A player who hides the interface and brings it back sees only current sounds. The mod's clock currently stops while nothing is drawn, so old sounds appear as if they were new.

**Blocked by:** 01 (Commit the current batch)

**Status:** done

**Recommended model:** sonnet

**Spec:** `.scratch/fixes-restructure-features/spec.md`

- [x] A sound made while the interface was hidden, and since expired, doesn't show when it returns
- [x] A sound still going when the interface returns shows straight away
- [x] Cues still freeze while the game is paused
- [x] The change is as small as possible. The full move to game ticks belongs to ticket 09
- [x] A test hides the interface, makes a sound, waits, and checks that nothing old appears
- [x] The existing pause case still passes, and the changelog lists the fix

# 05: Expire cues while the interface is hidden

**What to build:** A player who hides the interface and brings it back sees only current sounds. The mod's clock currently stops while nothing is drawn, so old sounds appear as if they were new.

**Blocked by:** 01 (Commit the current batch)

**Status:** ready-for-agent

**Recommended model:** sonnet

**Spec:** `.scratch/fixes-restructure-features/spec.md`

- [ ] A sound made while the interface was hidden, and since expired, doesn't show when it returns
- [ ] A sound still going when the interface returns shows straight away
- [ ] Cues still freeze while the game is paused
- [ ] The change is as small as possible. The full move to game ticks belongs to ticket 09
- [ ] A test hides the interface, makes a sound, waits, and checks that nothing old appears
- [ ] The existing pause case still passes, and the changelog lists the fix

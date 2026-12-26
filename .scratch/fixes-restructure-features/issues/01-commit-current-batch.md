# 01: Commit the current batch

**What to build:** The uncommitted work (claw marks, marks, soundwaves, breach alerts and "Hide zombies you can see") becomes a clean baseline that every later change can be compared with.

**Blocked by:** None (can start immediately)

**Status:** done

**Recommended model:** sonnet

**Spec:** `.scratch/fixes-restructure-features/spec.md`

- [x] The existing in-game test suite has been run on the batch, and any failure is reported before committing
- [x] The batch is committed without unrelated changes, including the new textures it needs
- [x] No behaviour is changed in this ticket, except a fix the user approves for a failing test
- [x] Previews and test output stay out of the commit
- [x] Nothing is pushed

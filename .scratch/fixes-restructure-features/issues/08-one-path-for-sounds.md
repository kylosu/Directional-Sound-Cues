# 08: Send every sound through one path

**What to build:** Sounds the mod polls for and sounds the game reports become the same kind of record and pass through the same filters. Players see the same cues as in 0.2.0. New options can no longer be missed on one path, and sounds that won't show are rejected early.

**Blocked by:** 07 (Prepare 0.2.0)

**Status:** ready-for-agent

**Recommended model:** opus

**Spec:** `.scratch/fixes-restructure-features/spec.md`

- [ ] Listening, classifying and filtering are separate parts, as the spec describes
- [ ] One record carries position, source, group, icon, reach, urgency, mark, and whether a zombie is calm or hunting
- [ ] Options, hearing and distance are each applied in one place
- [ ] Sourceless sounds are identified in one table
- [ ] Distance and options reject a sound before any search through zombies
- [ ] Zombies are searched only for sourceless sounds that nothing cheaper can identify
- [ ] Options are read once per listening pass and once per frame
- [ ] Measured hearing ranges are unchanged
- [ ] Option identifiers and the order of existing choices are unchanged, so saved settings still load
- [ ] The full in-game test suite passes without changing what any case expects
- [ ] No speed gain is claimed without a measurement

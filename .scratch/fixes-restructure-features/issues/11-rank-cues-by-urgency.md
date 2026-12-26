# 11: Rank limited cues by urgency

**What to build:** A player who limits the number of zombie cues sees the zombies that matter most, not only the closest ones.

**Blocked by:** 09 (Separate cue tracking from drawing)

**Status:** done

**Recommended model:** sonnet

**Spec:** `.scratch/fixes-restructure-features/spec.md`

- [x] With a limit set, zombies rank in this order: breaking in, hunting, alert, calm
- [x] Breaking in means banging on a window or door, barricaded or not
- [x] A zombie banging on something else, or attacking a vehicle, ranks by whether it is hunting or alert
- [x] Zombies within 4 tiles rank with those breaking in
- [x] The closest zombie wins within a rank
- [x] A zombie that already has a cue keeps a small advantage, including when the limit is applied, so arcs don't flicker
- [x] With no limit, nothing changes
- [x] The option's tooltip describes the new order
- [x] Tests cover the order and the 4-tile rule
- [x] The changelog lists the change

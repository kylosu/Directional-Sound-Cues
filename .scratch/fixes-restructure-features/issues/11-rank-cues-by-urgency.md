# 11: Rank limited cues by urgency

**What to build:** A player who limits the number of zombie cues sees the zombies that matter most, not only the closest ones.

**Blocked by:** 09 (Separate cue tracking from drawing)

**Status:** ready-for-agent

**Recommended model:** sonnet

**Spec:** `.scratch/fixes-restructure-features/spec.md`

- [ ] With a limit set, zombies rank in this order: breaking in, hunting, alert, calm
- [ ] Breaking in means banging on a window or door, barricaded or not
- [ ] A zombie banging on something else, or attacking a vehicle, ranks by whether it is hunting or alert
- [ ] Zombies within 4 tiles rank with those breaking in
- [ ] The closest zombie wins within a rank
- [ ] A zombie that already has a cue keeps a small advantage, including when the limit is applied, so arcs don't flicker
- [ ] With no limit, nothing changes
- [ ] The option's tooltip describes the new order
- [ ] Tests cover the order and the 4-tile rule
- [ ] The changelog lists the change

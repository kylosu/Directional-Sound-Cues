# 12: Add the colour-blind palette

**What to build:** A colour-blind player can choose a palette where near and far cues, breaches and electronics are easy to tell apart.

**Blocked by:** 09 (Separate cue tracking from drawing)

**Status:** ready-for-agent

**Recommended model:** sonnet

**Spec:** `.scratch/fixes-restructure-features/spec.md`

- [ ] The colour option gains one choice, added at the end so saved settings keep their meaning
- [ ] Cues run from orange up close to blue far away
- [ ] Breaches use the palette's strongest near colour
- [ ] Electronics use a colour distinct from both ends of the range
- [ ] The existing "By distance" and "White" choices look the same as before
- [ ] Tests check the colours of near, far, breach and electronics cues
- [ ] Screenshots are ready for the user to judge the palette by eye
- [ ] The changelog lists the feature

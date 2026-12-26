# 12: Add the colour-blind palette

**What to build:** A colour-blind player can choose a palette where near and far cues, breaches and electronics are easy to tell apart.

**Blocked by:** 09 (Separate cue tracking from drawing)

**Status:** done

**Recommended model:** sonnet

**Spec:** `.scratch/fixes-restructure-features/spec.md`

- [x] The colour option gains one choice, added at the end so saved settings keep their meaning
- [x] Cues run from orange up close to blue far away
- [x] Breaches use the palette's strongest near colour
- [x] Electronics use a colour distinct from both ends of the range
- [x] The existing "By distance" and "White" choices look the same as before
- [x] Tests check the colours of near, far, breach and electronics cues
- [x] Screenshots are ready for the user to judge the palette by eye
- [x] The changelog lists the feature

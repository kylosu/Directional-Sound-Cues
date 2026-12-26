# 10: Add accessibility mode

**What to build:** A player who is deaf or hard of hearing can turn on an option that shows what a character with normal hearing would hear, whatever traits or headgear their character has.

**Dropped on 2026-12-26:** the user decided that cues show only what the game plays to the character. Deaf characters get none, and Hard of Hearing characters get what they hear, as in 0.2.0.

**Blocked by:** 09 (Separate cue tracking from drawing)

**Status:** wontfix

**Recommended model:** sonnet

**Spec:** `.scratch/fixes-restructure-features/spec.md`

- [ ] A tick box in the mod options turns it on. It is off by default
- [ ] When on, Deaf, Hard of Hearing and anything worn over the ears are ignored, for both reach and cue strength
- [ ] Keen Hearing keeps its bonus
- [ ] Walls and distance still limit cues
- [ ] The tooltip says it cancels the drawback of the hearing traits
- [ ] When off, hearing traits work as before
- [ ] Tests cover Deaf and Hard of Hearing with the option on, and that walls still limit cues
- [ ] The changelog lists the feature

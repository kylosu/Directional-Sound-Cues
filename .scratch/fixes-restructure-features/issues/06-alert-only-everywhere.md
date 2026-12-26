# 06: Apply "Alert zombies only" everywhere

**What to build:** Calm zombies are treated the same however the mod notices them. Zombie noises the game reports as events currently skip the "Alert zombies only" option and always draw at full strength.

**Blocked by:** 02 (Test the features that have no tests)

**Status:** done

**Recommended model:** sonnet

**Spec:** `.scratch/fixes-restructure-features/spec.md`

- [x] With "Alert zombies only" on, a reported noise from a calm zombie shows nothing
- [x] With all zombies shown, a reported noise from a calm zombie keeps the fainter arc
- [x] Alert and hunting zombies show as before
- [x] Tests cover a reported noise from a calm zombie with the option on and off
- [x] The changelog lists the fix

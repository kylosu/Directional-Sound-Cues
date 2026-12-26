# 13: Add the vehicle attack mark

**What to build:** A player sees a car beside the arc of a zombie attacking a vehicle, whether they are sitting in it or it is parked nearby.

**Blocked by:** 09 (Separate cue tracking from drawing)

**Status:** done

**Recommended model:** sonnet

**Spec:** `.scratch/fixes-restructure-features/spec.md`

- [x] A zombie attacking any vehicle gets the mark
- [x] The picture is made by the existing texture tool, in the same brush style as the other marks
- [x] On a shared arc, marks show in this order: window, door, barricaded window, barricaded door, vehicle, burst, watch
- [x] The zombie sounds tooltip explains the mark
- [x] Tests cover the mark and its place in the order
- [x] A screenshot is ready for the user to judge the picture by eye
- [x] The changelog lists the feature

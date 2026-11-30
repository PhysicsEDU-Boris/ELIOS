# 0244: Line up the base by hand before the drop (#159)

- Status: Accepted; unit tests only, not yet checked on the robot.
- Date: 2026-11-30
- Builds on: [0240](0240-sim-control-settings.md) (tag centring), [0243](0243-sort-on-done-and-manual-release.md)
  (needsRelease, RELEASE by hand).

## Problem

Take 3 (26 Nov): the Anorganik sort dropped into B3. The base gears slip (clicking) and the open-loop
stepper stops short (~25° at 270°) while its count says it arrived. Centring turned the wrong way
(`AZ_SIGN` reversed on this robot) and ended `diverged`. The DROP guard only checked that tag 2 was in
view, so it dropped at the wrong spot and the student never got the chance to line up.

## Decision

1. **DROP guard** (`arm_bridge._cmd_drop`): the bin's tag must also sit within `DROP_TOL_DEG` = 8° of the
   line the MOVE_TO_BIN state point was saved with, measured where the tag was last seen (`tag_at`; it
   flickers between searches, robot test 30 Nov: 26.6° off went through). Otherwise `error bin_not_aligned`. Bare-id tag
   searches (no position) keep the old visible-only check.
2. **App**: `bin_not_aligned` goes straight to `needsRelease` (looking again cannot move the base): the
   bubble asks the student to line up; the BASIS stick turns the base both ways (#158), RELEASE drops.
3. **Any gripper opening is the RELEASE** while `needsRelease` (`ControlScreen._armMove`): the slider
   or either layout's RELEASE key; it opens fully so the item falls. Before, only the R2 RELEASE counted.
4. **Centring**: a turn that grows the error is undone and the sign flips once (`ArmBridge.az_sign`,
   kept for later steps); a second growth ends `diverged`.

5. **Slow base in bin sequences** (owner, 30 Nov: the slip is the NEMA17 lacking torque, the 60T→92T gear
   gives only 1.53:1). `slow_base` caps Arm Base at `BASE_SEQ_VMAX` 15°/s (recorded 32) with ramps of at
   least 0.4 in every MOVE_TO_BIN / DROP step; a bin move takes ~20–24 s instead of ~10–12 (the app waits
   60 s). Manual moves keep the live profile. ESP32 (robotic_hand_sim `feat/base-slow-accel` c099e23): base
   stream accel 90 → 60°/s², driver follow accel 600 → 200°/s².

6. **Centring past the ends** (robot test 30 Nov: Anorganik tag 2 seen 26.6° off, centring `blocked` at
   270). The limit counts steps; after a slip the count says 270 while the base points ~244. Centring
   alone may take the count `ALIGN_MAX_CORR_DEG` (30°) past -90..270 (`base_range_centred`); it stops on
   the tag's recorded line, so the real angle stays at the bin's and the cable sees no more twist than at
   the recorded pose. Recorded steps, the stick, HOME and ARM_POSE keep -90..270. ESP32 `BASE_ANGLE_MIN/MAX`
   -120/300 (wire is inverted, so both ends).
7. **The stick gets the same room while lining up** (owner, robot test 30 Nov: still could not turn right at
   Anorganik). The student's eye closes the loop like the tag. App: `ArmPose.baseSlack` = 30 only in
   `needsRelease`; the stick's integrator may aim 30 past the ends. MaixCAM2 1.4.8: ARM_POSE accepts the base in
   `base_range_centred()` while `lining_up` (over a bin since MOVE_TO_BIN, manual moves only); HOME or a
   sequence ends it.
8. **B3 drops 15° further right** (owner, 1 Dec: the B3 release point was off). Left-Tank-New gets a
   "Line up" step (Pose 2 with the base 243→258 and Wrist Pitch 179.75→199.75, gripper closed) and Pose 3 opens the gripper
   there. First try 169.75 tilted the wrong way (robot test); the servo moves past 180 (ESP32 takes 216), so
   the bridge's Wrist Pitch wire cap is 200 (others stay 195);
   `release` = "Line up". The tag check and centring stay at Pose 2 (243), so `base_corr` still applies on
   top. Organik and Anorganik unchanged. Data only (MaixCAM2 1.4.9).

## Known limit

The stick, like every move but centring, stays inside the base's -90..270 (ESP32 `BASE_ANGLE_MIN/MAX`, cable). At
Mid-Tank (270) and Organik (-82) the count is at or near that end, so after a slip the student cannot turn
further in the direction of travel. Needs a re-recorded pose with margin (≤ ~255°) or a wider ESP32 range
if the cable allows; the gear slip itself is mechanical (mesh, TMC2208 Vref, acceleration).

## Tests

`test_arm_bridge.py`: wrong sign now centres; off both ways ends `diverged`; DROP refused 9° off, allowed
7° off; bin sequences never turn the base faster than 15°/s (all break-checked against the old bridge). `bin_run_test.dart`: `bin_not_aligned` → needsRelease.

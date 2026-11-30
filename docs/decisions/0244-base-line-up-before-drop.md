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
   line the MOVE_TO_BIN state point was saved with. Otherwise `error bin_not_aligned`. Bare-id tag
   searches (no position) keep the old visible-only check.
2. **App**: `bin_not_aligned` goes straight to `needsRelease` (looking again cannot move the base): the
   bubble asks the student to line up; the BASIS stick turns the base both ways (#158), RELEASE drops.
3. **Any gripper opening is the RELEASE** while `needsRelease` (`ControlScreen._armMove`): the slider
   or either layout's RELEASE key; it opens fully so the item falls. Before, only the R2 RELEASE counted.
4. **Centring**: a turn that grows the error is undone and the sign flips once (`ArmBridge.az_sign`,
   kept for later steps); a second growth ends `diverged`.

## Known limit

The stick, like every move, stays inside the base's -90..270 (ESP32 `BASE_ANGLE_MIN/MAX`, cable). At
Mid-Tank (270) and Organik (-82) the count is at or near that end, so after a slip the student cannot turn
further in the direction of travel. Needs a re-recorded pose with margin (≤ ~255°) or a wider ESP32 range
if the cable allows; the gear slip itself is mechanical (mesh, TMC2208 Vref, acceleration).

## Tests

`test_arm_bridge.py`: wrong sign now centres; off both ways ends `diverged`; DROP refused 9° off, allowed
7° off (both break-checked against the old bridge). `bin_run_test.dart`: `bin_not_aligned` → needsRelease.

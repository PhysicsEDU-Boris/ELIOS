# 0248: HOME keeps the base's slip correction

Date: 15 Dec 2026. Status: accepted (owner). Changes 0240 section 5 ("reset it on HOME").

## Why

The base is an open-loop stepper whose gears can slip. At a bin the MaixCAM2 lines the base up with the
AprilTag and keeps the difference as `base_corr`. The way back used it, but the app then sends HOME after
every sort, and HOME cleared it and went to a plain 90. After a 5 degree slip, the last move turned the base
5 degrees away from the real home.

## Decision

1. **HOME goes to 90 + `base_corr`** and keeps the correction. `at_home` uses the same position.
2. **Cleared only** by a restart of the ESP32 or the bridge, or by STOP (arm released).
3. **The tank check for sorts and HOME uses the real angle**, the count without the correction. With the count,
   a correction of 14 degrees or more refused the next sort.
4. **The app reads `base_corr`** from STATUS and motion_done (`ArmPose.baseCorr`). Its HOME button and its idea
   of home use it, so the next gripper press does not turn the base back.

## Limits

- A slip after the last tag check is not seen until the next bin tag. Only a home sensor could see it.
- Base moves made by hand before RELEASE do not change the correction.
- The tank check of manual moves still uses the count, as before.
- Not run on the robot yet.

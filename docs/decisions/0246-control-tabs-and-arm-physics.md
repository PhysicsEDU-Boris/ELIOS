# 0246: Control screen tabs (Wheels | Arm) and full-screen arm physics

- Status: Accepted; unit and widget tests, layout checked on the Android emulator. Not yet run on the robot.
- Date: 2026-12-15
- Design: Figma ELIOS 3, section 1076:65932 (approved by the owner).
- Replaces the phone layout of [0229](0229-control-v2-layout.md); tablets keep R2.

## Problem

The phone Control screen had every wheel and arm control on one page with a small video, and nothing showed
the physics of the arm, which the thesis teaches.

## Decision

1. **Two tabs** in the top bar. Wheels: joystick or direction buttons, two Spin keys, speed, SCAN / LOCK /
   power. Arm: HEIGHT + PITCH upright on the left, REACH / YAW / GRIPPER flat + BASE on the right. SETTINGS
   (was the Advanced button) and STOP sit under the video in the same place on both tabs. The Guide and a
   sort that needs the student (`waitGrip`, `needsRelease`) switch the tab themselves.
2. **Spin and direction buttons** send the joystick's own full push while held, so the ramps, STOP and the
   drive lock are the same. No new robot command: the Arduino turns on `L` / `R`.
3. **APPROACH** (`AutoApproach`): drives to the LOCKed item in 400 ms pulses and waits for a newer tracked box
   between them. Ends when the box is half the frame high or reaches its bottom (then the Arm tab opens),
   after 2.5 s without the box, or after 20 s. STOP, link loss, unlock, a tab change, a quiz, leaving the app or
   any push of the sticks cancels it.
4. **Arm physics** (green tab on the Arm tab): the arm from the side in its commanded pose beside one
   scrolling explanation: weight, torque, inverse kinematics, work, PWM, each with the numbers of that pose
   (`ArmPhysics`, link lengths and servo zero points from `arm_kinematics.dart`). The waste mass is set by
   hand (default 20 g): the robot has no scale. The arm card hides behind a tab on the left; STOP shows on
   the simulator whenever the arm moves or its pose is unknown.
5. **Offline** the sliders move a separate `ArmPose` with the same limits ("Simulation only"); nothing is sent
   and the robot's sliders keep their values.

## Limits

- The drawing is the **commanded** pose; the MG996R servos report no position.
- Torque is for the waste only, without the arm's own weight.
- APPROACH has no distance sensor: "close" is a guess from the box and is not tuned on the robot. It does not
  see obstacles.
- Whether the robot turns on the spot with Spin depends on the Arduino sketch, which is not in this repo.
- Left out (need new parts): distance radar, headlight, camera tilt, horn.

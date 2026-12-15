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
   (`ArmPhysics`, link lengths and servo zero points from `arm_kinematics.dart`). The waste mass starts at
   Gemini's estimate (see 6) and can be set by hand. The arm card hides behind a tab on the left; STOP shows on
   the simulator whenever the arm moves or its pose is unknown.
5. **Offline** the sliders move a separate `ArmPose` with the same limits ("Simulation only"); nothing is sent
   and the robot's sliders keep their values.

6. **Waste mass from Gemini**: the robot identify prompt also asks for `mass_g`. Only 1 to 2000 g is accepted;
   otherwise 20 g is used. The card says "Gemini's guess" until − / + is pressed. App prompt only, no backend change.
7. **Shoulder torque** = waste + the arm's moving parts, each mass × g × its horizontal distance from the shoulder:

   | Part | Mass | Moves with |
   |---|---|---|
   | Upper arm (print) | 134 g | upper arm |
   | MaixCAM2 | 100 g | upper arm |
   | Elbow servo | 55 g | upper arm |
   | Forearm (print) | 47 g | forearm |
   | Wrist pitch servo | 55 g | forearm |
   | Wrist yaw + gripper servos | 110 g | gripper |
   | Gripper (print) | 72 g | gripper |

   Total 573 g. The base (about 55 g of the 236 g plate) and the two shoulder servos (on the axis) do not count.
   Masses: owner, 15 Dec 2026. Positions: `robotic_hand_sim` parts (`hil/scene.py`, `gripper_kinematics.py`).
   The waste sits 150 mm past the wrist (138 mm jaws open, 164 mm closed).
8. **Servo limit**: MG996R stall torque 9.4 kgf·cm at 4.8 V (Handson Technology datasheet; 11 at 6 V) = 0.922 N·m
   each, 1.84 N·m for the two shoulder servos. At Pose 2 with 20 g: 0.352 N·m, 19 %. Worst pose: about 71 %.

## Limits

- The drawing is the **commanded** pose; the MG996R servos report no position.
- Torque is for holding still. Acceleration, friction and screws / cables are not included.
- The 236 g print is split by 3D volume (545 cm³); weigh the parts to replace the estimate.
- The servo supply voltage was never measured, so the lower datasheet value is used.
- Gemini's mass is a guess from a photo and was not compared with a scale.
- APPROACH has no distance sensor: "close" is a guess from the box and is not tuned on the robot. It does not
  see obstacles.
- Whether the robot turns on the spot with Spin depends on the Arduino sketch, which is not in this repo.
- Left out (need new parts): distance radar, headlight, camera tilt, horn.

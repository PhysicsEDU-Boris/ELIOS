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
   (`ArmPhysics`, link lengths and servo zero points from `arm_kinematics.dart`). The waste mass comes
   from Gemini (see 6) and can be set by hand. The arm card hides behind a tab on the left; STOP shows on
   the simulator whenever the arm moves or its pose is unknown.
5. **Offline** the sliders move a separate `ArmPose` with the same limits ("Simulation only"); nothing is sent
   and the robot's sliders keep their values.

6. **Waste mass from Gemini**: the robot identify prompt also asks for `mass_g`, the average mass of an item of
   that kind and size. The app uses it as the item's mass and names Gemini as the source (owner's decision).
   Only 1 to 2000 g is accepted; otherwise 20 g. − / + overrides it. App prompt only, no backend change.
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
8. **Servo limit**: the servos run on 6 V (owner, 15 Dec 2026), so MG996R stall torque is 11 kgf·cm (Handson
   Technology datasheet) = 1.079 N·m each, 2.158 N·m for the two shoulder servos. At Pose 2 with 20 g:
   0.352 N·m, 16 %. Worst pose: about 61 %.
9. **Torque of every motor** (advice of a friend of the owner): shoulder, elbow and wrist each get a dial with a
   needle on the Torque and Kinematics drawings (full scale = that joint's stall torque) and a row with the
   waste's part to 0.0001 N·m, because light waste barely moves a needle. A joint holds every part beyond it.
   Base and yaw are left out: gravity does not turn the arm about an upright axis or the gripper's own axis.
10. **PWM** follows the firmware (500 to 2500 µs for 0 to 180°), not the datasheet's 1 to 2 ms (owner).

11. **The drawing is robotic_hand_sim's 3D arm**: its STL parts, colours, joint chain and gripper linkage.
    `tools/arm_model/make_arm_model.py` (run with the sim's `.venv`) reduces the parts to `assets/models/arm/arm.bin`
    (196 KB, 14,661 triangles) and writes positions posed by the sim's own code; `arm_model_test.dart` holds the Dart
    port to them within 0.01 mm. It is drawn with `Canvas.drawVertices`, sorted back to front, so it needs no new
    package or web view and the vectors use the same camera. It opens from the side, where the vectors read best;
    a drag turns it and the button switches to a corner view with the sim's floor grid and tank box.

12. **PWM shows every servo's pulse** (shoulder, elbow, pitch, yaw, gripper), also beside the sliders when the arm card
    is open. The angle is the one the ESP32 gets: `RobotSettings.wire` repeats the MaixCAM2's `to_wire` (trim, invert,
    clamp) and is tested against its output. Display only: the app still sends the untrimmed pose. The base is a
    stepper and has no pulse.

## Limits

- The pulses are worked out from the last pose sent, not measured. STOP releases the servos (no pulse at all), so the
  section says so until HOME. The trim is the one saved on this phone; robotic_hand_sim keeps its own.
- The drawing is the **commanded** pose; the MG996R servos report no position.
- Torque is for holding still. Acceleration, friction and screws / cables are not included.
- The 236 g print is split by 3D volume (545 cm³); weigh the parts to replace the estimate.
- Gemini's mass was not compared with a scale.
- Torque is calculated from the commanded pose, not measured: the servos report neither torque nor position.
- The sim draws Arm B 10° lower than its own maths (`ARM_B_DRAW_OFFSET`, drawing only). The app leaves that out, so
  the 3D arm, the angles and the torque agree with each other; Arm B therefore looks 10° different from the sim window.
- Turning the base turns the floor and the tank box, not the arm, so the side view always shows the arm's plane.
- Triangles are sorted, not depth tested: where parts nearly touch, a small one may show through.
- APPROACH has no distance sensor: "close" is a guess from the box and is not tuned on the robot. It does not
  see obstacles.
- Whether the robot turns on the spot with Spin depends on the Arduino sketch, which is not in this repo.
- Left out (need new parts): distance radar, headlight, camera tilt, horn.

## Update, 15 Dec: LOCK and SCAN on both tabs

The owner could not start a sort from the Arm tab: LOCK and SCAN were only in the right card of Wheels. Both keys are
now in the bar under the camera on both tabs, and that card is gone (Connect is in the bar on Wheels). On phones under
860 dp wide the bar uses smaller gaps so the keys stay at least 34 dp wide.

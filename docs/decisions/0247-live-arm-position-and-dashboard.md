# 0247: live arm position, physics Dashboard and replay

Date: 15 Dec 2026. Status: accepted (owner). Builds on 0235, 0240 and 0246. Design: Figma 1101:66848.

## Why

The owner wants every physics value of a sort on one screen for the thesis defence: weight, torque,
kinematics, potential and kinetic energy, and PWM as graphs, with a replay. The drawn arm also has to move
with the real one. Before this, the MaixCAM2 only told the app where a move ended.

## Decision

1. **Position report.** While a motion plays, the bridge sends
   `{"event": "arm_pose", "t": 123.4, "servo": [six degrees]}` to the app that started it, 10 times a second.
   `t` is the board's clock. There is no `seq`, so it is never taken for a reply. Nothing about how the arm
   moves changed. A report is skipped while the link is behind, and during HOME from an unknown pose.
2. **It is the commanded pose, not a measurement.** The servos return no angle. A blocked or sagging arm and
   a slipped base look normal on screen. The Dashboard says so under every explanation.
3. **The drawn arm follows the reports** once the first one arrives. With older firmware it shows the goal of
   the move, as before.
4. **Recording** (`arm_run.dart`). A sort is recorded from MOVE_TO_BIN to HOME, only the last one, in memory.
   The item counts as released once the gripper is 15 degrees past its closed angle. From then on the weight
   and both energies are zero.
5. **Energy.** `E_p = m g h`, with h from the foot of the base. `E_k = 1/2 m v^2`, with v from two reports,
   the base's turn included. Both are for the waste alone. In the B3 run E_k is about 0.02 mJ and E_p about
   20 mJ, because the arm moves at about 5 cm/s.
6. **Dashboard** (`arm_dashboard.dart`). Six graphs; a tap opens one in the same panel with its equations.
   The six servos share one graph with five lines, because the two shoulder servos get the same pulse.
7. **Replay** moves the drawing only and sends nothing. It ends when a new sort begins or the arm card opens.
   STOP stays on screen while the robot's arm may move.
8. **LaTeX** with `flutter_math_fork` 0.7.4 (new dependency). Each equation has a plain-text label for screen
   readers.

## Tests

`test/fixtures/arm_run_b3.json` holds the reports the bridge really produces for a B3 sort, played off the
board by `tools/record_arm_run.py`.

## Not done

- Not run on the robot or a phone yet. The delay between the real and the drawn arm is not measured.
- The recording is lost when the Control screen closes. `tools/fake_maixcam` sends no reports.

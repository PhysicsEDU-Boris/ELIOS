# 0256: The base turns once to the bin and once back

Date: 17 Dec 2026. Status: firmware 1.5.7 installed (owner's yes; 74 tests OK on the board), runs after ELIOS restarts on
the robot; first sorts: see 0257. Backup: `/root/backup/elios_clean_m2c_v1_2026-12-17_1.5.5`. Replaces
1.5.6 (0255), which was never installed; its bin angles stay.

## Why

Owner's observation: a base that turns, stops and turns again slips more often. A stepper needs the most torque to
start. 1.5.6 stopped the base 60 degrees out on both ways, and B3 stopped again before its last 15 degrees.

## Decision

1. A sequence step with `hold` 0 is passed without stopping the base (`through` in `arm_bridge.py`). The arm rises
   first and the base joins, so that it is 60 degrees out as the arm is up. On the way back the base turns home and
   the arm folds from 60 degrees on. Behind that the arm is up, as in 0255.
2. B3 turns straight to its release angle (238) and reads tag 4 there; "Line up" only tilts the wrist, at half speed.
   The wrist stays tilted until the arm folds.
3. The base keeps HOME's ramps (0252): up to 29 deg/s, at most 10 deg/s2.

In the simulation a sort has two base starts instead of four (B3: five). Fingertips stay 26 mm (Anorganik, Organik) and
13 mm (B3) over the tank edge. Base and arm overlap for about 6 s of a 44 to 48 s sort.

## Limits

- Not run on the robot. That fewer starts mean fewer slips is the owner's observation, not measured.
- Centring on the tag still needs extra small turns, up to 10 degrees each, when the base is off.
- A long Wi-Fi pause still stops the base in the middle (0240).

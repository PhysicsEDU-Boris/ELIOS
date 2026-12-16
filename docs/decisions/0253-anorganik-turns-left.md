# 0253: Anorganik is reached by turning left

Date: 16 Dec 2026. Status: firmware 1.5.4 installed 16 Dec (owner's yes; 66 tests OK on the board). It runs
after ELIOS restarts on the robot; no sort with it yet. Backup: `/root/backup/elios_clean_m2c_v1_2026-12-16_1.5.3`.

## Why

Two Anorganik sorts on video (1.5.2 at 15 degrees/s, 1.5.3 at 32): the base turned right and stuck at the same
place both times, roughly a quarter turn out, with loud clicking until the commanded turn ended. On HOME it
turned left, well past the front, without that clicking. So the cause is that place or that direction, not the
speed. The owner proposed turning left.

## Decision

1. `bin_sequences.json`, Mid-Tank: base 297 becomes -63, the same place 360 degrees round. The turn is 153 degrees
   instead of 207. Poses, gripper and tag lines are unchanged.
2. Pose 5 (a stop at 228 on the way back over B3) is removed; the arm returns straight to home, still raised.
3. Side effect: 30 degrees of room for tag centring on both sides, where 297 had 3 to the right.

The joints stay 69 mm above the bins, as before. The turn passes over Organik instead of B3.

## Robot test, 16 Dec 23:53

Turning left got further but slipped too: the base stopped roughly 110 to 125 degrees out of 153 (video, and tag 3
at the edge of the robot's picture), so tag 2 was not seen and DROP was refused. HOME then slipped at its start, with
clicking for about 4 seconds. So "HOME does not slip" (0252) was wrong as a rule.

The base has now slipped in both directions, at 15 and about 30 degrees/s, at several angles. The motor turns only
about 8 rpm, and swinging the arm needs roughly 0.01 N m at the motor (estimate, without friction). The cause is in
the hardware: gear mesh, set screw, motor mount, friction, cable, or too little motor current. No more tuning of
speed or direction until that is found.

## Open

- B3 (243 and 258) still turns right, past the place where the base sticks. From the left it would be -117 and -102,
  next to the -120 end, so it has almost no room. What blocks the right turn has to be found (gear, motor mount, cable).
- The app's example sort and guide (0251) still show the right turn. Run `tools/record_arm_run.py` once this works.

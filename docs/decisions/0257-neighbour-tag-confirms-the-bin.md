# 0257: A neighbouring tag can confirm the bin for DROP

Date: 17 Dec 2026. Status: firmware 1.5.8 installed 18 Dec (owner's yes; 75 tests OK on the board), runs after ELIOS restarts on
the robot; no sort with it yet. Backup: `/root/backup/elios_clean_m2c_v1_2026-12-18_1.5.7`.
Changes 0254, where a neighbour's tag only steered the base and DROP always needed the bin's own tag.

## Robot test of 1.5.7 (17 Dec, robot clock)

| Sort | Turn | Result |
|---|---|---|
| Anorganik 11:54 | left | centred after -4.4 deg, DROP accepted |
| Organik 11:56 | left | gripper over Organik, about 3 deg off; DROP refused twice, tag 3 not read |
| B3 11:57 | right | far short (about 45 deg, estimated from the tank edge in the picture), no tag in view, DROP refused |

Between Organik and B3 the arm's power was not reset, so the B3 error may include a slip on the way home (also a
right turn).

Tag 3 was read only now and then while the arm stood still; tag 2 was read all the time. In the picture tag 3's bottom
right corner looks bent or cut. Both tags gave the same error (+3 deg).

## Decision

DROP is also accepted when the own tag was not read in the last 2 s, but the nearest other bin's tag was, and it puts
the base within 4 degrees (`NEIGHBOUR_TOL_DEG`) of this bin. The own tag, when read, still decides alone. No tag in view: refused.

## Limits

- The opening step still looks for the own tag for 4 s before it opens.
- It does not stop the base from slipping. One turn (0256) did not cure the right turn.
- Tag 3 should be pressed flat or reprinted.

## Robot result (1.5.8, 18 and 19 Dec)

Seven sorts, all accepted DROP over the right bin:

| # | Item | Bin | Base error at the bin | Gripper over the bin |
|---|---|---|---|---|
| 1 | banana peel | Organik | 0.6 deg | no, opened late near home |
| 2 | crumpled paper | Organik | 0.7 deg | yes |
| 3 | plastic bag | Anorganik | -4.3 deg, corrected | no, opened late near home |
| 4 | plastic wrapper | Anorganik | on target | yes |
| 5 | electronic module | B3 | +1.9 deg | yes, landed in B3 (owner) |
| 6 | paper | Organik | +8.6 deg, corrected | yes |
| 7 | plastic bag | Anorganik | +6.6 deg, corrected | yes |

- The gripper opened over the bin in 5 of 7 sorts. The commands were the same every time, so the cause is probably the
  gripper's cable, plug or fingers. Not found yet.
- After sort 7 the base slipped badly on the way home (a right turn) and ended far from the front. Open, probably hardware.

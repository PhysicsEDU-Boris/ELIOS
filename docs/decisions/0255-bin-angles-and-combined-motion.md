# 0255: New bin angles, and the arm moves while the base turns

Date: 17 Dec 2026. Status: firmware 1.5.6 built and tested on the Mac; **not installed** (owner decides).
Changes the angles of 0250 and 0253 and the raise-first order of 0250.

## Why

- Robot sorts of 17 Dec on 1.5.5 (arm power-cycled with the base at the front before all but the first): corrections of
  -21, -42 and -15 (Anorganik, turning left), -26 (B3, turning **right**) and -20 (Organik, left). A base that stops
  short would need the other sign at B3. After B3 and Organik HOME ended left of the owner's front mark by about the
  correction, so the count was right and the saved angles are about 20 degrees off. The -42 stays unexplained.
- Organik's saved pose hangs over Anorganik (owner, by eye; tag 3 about 38 degrees right of the gripper's line).
- B3's release step kept the tag line of the step before its 15 degree turn, so centring turned it back.
- Owner: likes the recorded motion, where base and arm move together; keep the gentle base turn.

## Decision

1. Bins 20 degrees further left: Anorganik -63 to -83, B3 243 to 223 and its release 258 to 238.
2. Organik -82 to -63 (20 left, then 39 right), tag 3 on the gripper's line (0.3573, as Anorganik), and
   Anorganik's arm pose: the recorded one had the fingertips about 9 mm below the tank edge.
3. B3's release tag line moves with its 15 degree turn.
4. All bins: the arm rises during the first 60 degrees of the turn and folds during the last 60, in front of the tank.
   Behind that it stays up. The base still speeds up and brakes as in 0252.

| Bin | Fingertips over the edge, old / new | Base peak, old / new |
|---|---|---|
| B3 | 1 / 13 mm | 28 / 21 deg/s |
| Anorganik | 26 / 26 mm | 28 / 24 deg/s |
| Organik | -9 / 26 mm | 28 / 22 deg/s |

Gaps are from the model (gripper 122 mm from the pitch joint, tank 167 mm high) and hold with the base 30 degrees too
far out. The owner's recording passed about 90 mm below the edge at B3 and Anorganik.

## Not proven

Not run on the robot. Organik's 39 degrees come from one picture. A real slip can still happen.
The app's example sorts still show the old movement (`tools/record_arm_run.py`).

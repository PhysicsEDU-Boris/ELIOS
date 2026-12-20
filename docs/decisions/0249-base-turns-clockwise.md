# 0249: The robot's base turns clockwise; the 3D arm and the tag centring follow

Date: 15 Dec 2026. Status: app part accepted (owner report); firmware part (1.5.1) installed 16 Dec
(owner); robot test below.
Changes 0240 section 5, 0245 and 0246.

## Why

The owner saw the drawn arm turn the other way than the robot. A screen recording of an Anorganik sort shows
it: the base goes from 90 up to 249 and the room slides left in the hand camera, so the base turns clockwise
from above. robotic_hand_sim, and so the app, draw it counter-clockwise.

The tag lines in `bin_sequences.json` are in the sim's sense too. Read as they are, left and right swap. In that
sort the same slip was "found" as -20.1 (tag 4), +18.7 (tag 2) and +30 degrees (tag 4, the limit). Mirrored
back, the three agree on a slip of about -16, -8 and -7. A model of the sort with a -10 degree slip gives
-13.9, +16.1 and +28.1 with the old code. It also explains the "diverged -29.7" of 30 Nov (0245), which was
read as the base stopping short: the mirror alone gives -32.6.

## Decision

1. App: `floorFromArm` turns the floor the robot's way. The arm still faces the same way on screen.
2. Firmware 1.5.1: `saved_offset_deg` swaps left and right, and `AZ_SIGN` is +1. The live flip of #159 stays.
   `bin_sequences.json` is unchanged, so it still matches robotic_hand_sim.

## Risk to test first

The old code turned the base about 27 degrees too far clockwise at Anorganik, and the item landed in the bin.
The new code goes to the pose that was taught. From the saved tags, that pose is about 13 degrees to the B3
side of tag 2, and on 30 Nov, with almost no correction, an item fell into B3 there. Test with an empty
gripper first; the Anorganik drop may have to be taught again, nearer its tag.

## Not checked

- Why the sim's sense differs: motor direction, or the camera used while teaching.
- Wrist Yaw's direction in the drawing: no recording shows it moving.

## Robot test, 16 Dec 2026 (1.5.1, Anorganik)

- Sorts 1-3: the base slipped and stopped roughly 50° short; neither tag was centred, DROP was refused each time.
- Sort 4, after the owner tightened the base bolts: tag 4 +24.4°, tag 2 +20.2°, tag 4 on the way back +16.5°, each tag
  within 0.3° of its line. 1.5.0 gave -20 / +19 / +30. The sign fix holds on the arm.
- The item still fell into B3. The taught drop (base 270, the end of the range) has tag 2 about 16° right of centre, so
  the DROP check passes there. 1.5.0 landed in Anorganik because its wrong sign overshot by about 30°.
- The base still slips (owner heard clicking; the NEMA17 mount may have moved).
- To do: fix the mount, move B3 and Anorganik about 30° towards home, record both again with the gripper over the
  opening and the tag well in view, check the new tag signs, then install. Not tested: B3 and Organik with 1.5.1.
- STOP (limp) keeps the ESP32's step count. After turning the base by hand, power-cycle with the marks lined up.

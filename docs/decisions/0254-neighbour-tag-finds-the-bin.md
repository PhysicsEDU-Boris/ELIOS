# 0254: A neighbouring bin's tag helps to find the right one

Date: 17 Dec 2026 (robot clock). Status: firmware 1.5.5 installed (owner's yes; 70 tests OK on the board). First
sort below. Backup: `/root/backup/elios_clean_m2c_v1_2026-12-17_1.5.4`.

## Why

Anorganik sort on 1.5.4, 00:06: the base slipped and stopped about 15 to 20 degrees short. The robot read tag 3
(Organik); tag 2 was cut off at the edge of the picture. Tag centring can correct 30 degrees, but only with the
bin's own tag in view, so it did nothing and DROP was refused.

## Decision

- On MOVE_TO_BIN, while the bin's own tag has not been seen, `_neighbour_err` reads the error off another bin's tag:
  its saved line, moved by the base angle between the two bins (1 degree in the picture per base degree; the robot's
  pictures of 16 and 17 Dec fit within about 3 degrees).
- It turns the base with the same steps and the same 30 degree limit. Once the own tag is seen, only that one counts.
- It never counts as "centred", and the DROP guard is unchanged: no drop without the bin's own tag within 8 degrees.

The 00:06 picture run through the real detector and the bridge gives "tag 3 says -21.9" and a first turn of
10 degrees to the left. With no tag at all in view (23:53 sort) nothing changes: DROP is refused.

## Robot test, 17 Dec 00:17

First Anorganik sort of the evening that got through: after the left turn the base was about 21 degrees short, tag 2
was centred (-0.3, and -0.2 with the gripper open; correction -20.8) and DROP and HOME were accepted. Tag 2 was in
view by itself, so this was the normal centring at base -63 (0253); the neighbour step did not run.

## Not proven

The neighbour step has not run on the robot yet. It does not stop the base from slipping (0253), and the correcting turn can slip too.

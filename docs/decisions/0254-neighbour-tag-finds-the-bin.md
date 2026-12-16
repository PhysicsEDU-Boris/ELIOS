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

The owner's video of this sort has no clicking on either turn, yet the base was 21 degrees short going out and ended
roughly 20 to 35 degrees off the front after HOME, although HOME kept the correction. A quiet shortfall both ways looks like a
wrong turn scale (ESP32 `BASE_GEAR_RATIO` 92/60 = 1.533; this sort alone would need about 1.74) or a gear creeping on
its shaft, next to the loud stalls of 0253. To settle: count the teeth, and mark shaft and gear. Not changed.

Second sort, 00:39, after a power reset of the arm (ESP32 `BOOT reason=POWERON`, base at the front): about 42 degrees
short. The neighbour step did not run. Centring stopped at its 30 degree limit (err -12.5), DROP was refused (`bin_not_aligned`),
the owner moved the arm by hand from the app, then HOME. 21 and 42 degrees on the same sort rule out a wrong scale as
the only cause: something slips by a varying amount.

Third sort, after another power reset: 14.9 degrees short, centred (-0.5), DROP and HOME accepted. So 21, 42 and 15.

Open bug: a limp STOP sets `base_corr` to 0 while the ESP32 keeps its step count, so HOME after a corrected sort turns
the base away from the front by that correction. Not fixed; switching the arm's power off and on with the base at the
front resets the count.

## Not proven

The neighbour step has not run on the robot yet. It does not stop the base from slipping (0253), and the correcting turn can slip too.

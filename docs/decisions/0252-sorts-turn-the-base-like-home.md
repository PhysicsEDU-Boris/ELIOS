# 0252: Sorts turn the base like HOME

Date: 16 Dec 2026. Status: firmware 1.5.3 installed 16 Dec (owner's yes; 64 tests OK on the board). Robot
test 23:43: the base stuck at the same place at this speed too, so speed is not the cause (0253). Backup: `/root/backup/elios_clean_m2c_v1_2026-12-16_1.5.2`.
Replaces the 15 degrees/s cap of 0245 point 5.

## Why

Owner's video of an Anorganik sort on 1.5.2, 16 Dec 22:21, compared with the commanded path:

| | Sort turn (90 to 297) | HOME (297 to 90) |
|---|---|---|
| Commanded top speed | 15 degrees/s | 32 degrees/s |
| Commanded start / brake | 0.8 / 1.5 degrees/s2 | 10 / 10 degrees/s2 |
| What happened | stalled at about 10 degrees/s, 52 degrees out, with clicking; did not move on | turned back past the front, no clicking |

The base ended about 130 degrees short, so the camera faced the wall, no tag was seen and DROP was refused.
The owner noticed that HOME's speed does not slip. A cap below 15 would have repeated the 0245 idea that did
not work here, so it was dropped.

## Decision

`home_turn` gives every base turn in a sort HOME's motion: up to 32 degrees/s, one third speeding up, one third
braking, at most 10 degrees/s2. Shorter turns peak lower instead of braking harder. Tag centring turns use it too.
The old recorded turn also reached 32, but braked at 15 to 45 degrees/s2. HOME and manual moves are unchanged.

## Not proven

- HOME went the other way and never passed the place where the base stalled. Something may bind there (gear, loose
  motor mount, cable). If it stalls there again, speed is not the cause.
- The app's example sorts (0251) still show the 1.5.2 timing. Run `tools/record_arm_run.py` and update the guide's
  numbers once the robot proves this speed.

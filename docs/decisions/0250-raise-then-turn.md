# 0250: Raise the arm first, then turn; the Anorganik tag goes under the gripper

Date: 16 Dec 2026. Status: firmware 1.5.2 built and tested off the robot; **not installed** (owner decides).
Changes 0240 section 5, 0245 and 0249.

## Why

- Robot sort, 16 Dec 01:14 (1.5.1): tag 2 was centred on its recorded line (within 0.7 degrees) and the gripper
  opened over B3's side. The phone screenshot shows tag 4 about 19 degrees left, the gripper about 17 left and
  tag 2 about 16 right. The recorded aim is wrong, not the centring.
- The owner saw the base slip on the second base move. In the tank model, the arm was still rising there: 0.2 mm
  over the tank edge at Anorganik, 1.8 mm at B3. The gripper fingers and the item are not in the model, so it may
  touch. Not proven; the motor mount was loose too.
- The arm's power was cycled and no BOOT line was logged, so the old +16.5 degree correction stayed.

## Decision

1. `bin_sequences.json`, Anorganik and B3: raise the arm at home, then turn. Anorganik turns straight to the bin,
   and comes back to home with the arm up. The smallest gap is now 69 mm. Organik already had that and is unchanged.
2. Anorganik's two drop poses put tag 2 17 degrees left of centre, in line with the gripper, at base 297.
3. Centring near an end of the base's range turns as far as it can, instead of not at all.
4. The ESP32's `rx` count going down means it restarted: pose unknown, correction cleared, HOME first. An arm at
   rest gets no frames while its ESP32 is silent, so it does not jump to the old pose on power-up.

The file no longer equals robotic_hand_sim's. Exporting it again would undo 1 and 2.

## Limits

- 17 degrees and base 297 come from one screenshot. Check the first drop with a light item and adjust.
- The base ends at 300. With more than about 11 degrees of slip, Anorganik is out of reach: DROP is refused and the
  app asks for BASIS + LEPAS. So the slip must be fixed first.
- The arm turns stretched out, which is not easier for the motor. Anorganik takes about 36 s to the bin.
- The tank height (167 mm) is the model's, not measured again.

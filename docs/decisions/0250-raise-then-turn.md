# 0250: Raise the arm first, then turn; the Anorganik tag goes under the gripper

Date: 16 Dec 2026. Status: firmware 1.5.2 installed 16 Dec (owner's yes). First Anorganik sort: the arm rose at
home as planned, then the base stalled a quarter turn out (0252); the new drop poses are still unproven.
Changes 0240 section 5, 0245 and 0249.

## Why

- Robot sort, 16 Dec 01:14 (1.5.1): tag 2 was centred on its recorded line (within 0.7 degrees) and the gripper
  opened over B3's side. The phone screenshot shows tag 4 about 19 degrees left, the gripper about 17 left and
  tag 2 about 16 right. The recorded aim is wrong, not the centring.
- The owner saw the base slip on the second base move. The arm was still rising there. The firmware's tank check
  counts the joints only (0.2 mm over the edge at Anorganik, 1.8 at B3). With robotic_hand_sim's gripper model the
  fingertips pass about 95 mm **below** the edge at base 181 (B3: 93), so the gripper may hit the tank and make the
  base slip. Not proven on the robot; the motor mount was loose too.
- The arm's power was cycled and no BOOT line was logged, so the old +16.5 degree correction stayed.

## Decision

1. `bin_sequences.json`, Anorganik and B3: raise the arm at home, then turn. Anorganik turns straight to the bin,
   and comes back to home with the arm up. The smallest gap is now 69 mm for the
   joints and 29 mm for the fingertips. Organik is unchanged.
2. Anorganik's two drop poses put tag 2 17 degrees left of centre, in line with the gripper, at base 297.
3. The raise and the lowering at home run at half the wrist speed (18 instead of 36 degrees/s), about 15 s each
   (owner). The old first step was slow only because the arm waited for the base: wrist about 20, Arm B about 7.
4. Centring near an end of the base's range turns as far as it can, instead of not at all.
5. The ESP32's `rx` count going down means it restarted: pose unknown, correction cleared, HOME first. An arm at
   rest gets no frames while its ESP32 is silent, so it does not jump to the old pose on power-up.

The file no longer equals robotic_hand_sim's. Exporting it again would undo 1 and 2.

## Limits

- 17 degrees and base 297 come from one screenshot. Check the first drop with a light item and adjust.
- The base ends at 300. With more than about 11 degrees of slip, Anorganik is out of reach: DROP is refused and the
  app asks for BASIS + LEPAS. So the slip must be fixed first.
- The arm turns stretched out, which is not easier for the motor. Anorganik takes about 44 s to the bin and 48 s
  for the drop and the way home. The app gives up on a reply after 60 s; the slowest case simulated (no tag seen)
  took 54.8 s, so several Wi-Fi pauses in one move could pass that.
- The item hangs below the fingertips, so more than about 29 mm of it can still touch the edge.
- Organik's fingertips are 9 mm below the edge at its drop pose (recorded that way). Not changed, check it.
- The firmware's tank check still ignores the gripper.
- The tank height (167 mm) is the model's, not measured again.

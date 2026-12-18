# 0259: The box of a gripped item stands still until the sort is over

Date: 18 Dec 2026. Status: accepted (owner's request); not tried on the robot yet. Changes 0182 and the 26 Nov rule that the
lock ends with the quiz.

## Why

Owner's video (18 Dec): the gripper held the paper, yet the green box kept changing place and size while the robot drove. The
camera rides on the arm, so a gripped item does not move in the picture. Only the tracker wandered, with the background.

## Decision

1. The box follows the tracker until the gripper is closed at least 25% and has arrived. Then it freezes (`HeldBox`). It
   follows again when the gripper is opened or moved.
2. The lock no longer ends when the quiz ends. After Done it stays through the whole sort, and clears when the arm is home or
   the sort fails or is stopped. A quiz closed without a sort still unlocks.
3. The tracker is switched off as the sort starts, as before, so the board has time to find the bin's tag.

## Limits

- The gripper has no sensor: closed on nothing also freezes the box. If the box is wrong at that moment, it stays wrong;
  opening the gripper or UNLOCK clears it.
- The box stays until the arm is home, so also for the trip back after the drop.
- The freezing rule has unit tests. How long the lock lasts in the Control screen has no connected test.

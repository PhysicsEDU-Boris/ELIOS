# 0251: Five example sorts without the robot, a step card, and a physics guide PDF

Date: 16 Dec 2026. Status: done in the app. Design: Figma section 25 (1118:66917). Builds on 0244, 0246, 0247.

## Why

The owner wants to show the arm's physics to supervisors without bringing the robot, with explanations tied to
what the robot is doing. The Dashboard (0247) was empty until a real sort was recorded, and forgot it on leaving.

## Decision

- **Five saved sorts** (`example_sorts.dart`): dry leaf 3 g, glass bottle 120 g, AA battery 23 g, banana peel 40 g,
  plastic bottle 15 g. Each opens on the graph that answers its question. Three movements, one per bin
  (`assets/control/sorts/`, `tools/record_arm_run.py`: the real firmware code, 1.5.2, against the fake arm); the
  masses are example values. The screen says "Simulated example, not a robot recording" the whole time.
- The Dashboard shows the five when there is no recording; "Examples" beside Replay shows them otherwise. A real
  sort always takes over, and changing an example's mass never touches the recorded one.
- **A way in without the robot:** Control only opens after a connection, so ELIOS setup has "Arm physics without the
  robot" while it is not connected (phones only). It does not try to connect; Back returns to the setup.
- **Step card** over the graphs in every replay, real sorts too: which of the six steps the arm is in and why the
  open graph looks as it does, with keys to the step before and after. Steps are read from the joints
  (`ArmRun.steps`), not saved: raised = elbow and shoulder at their release angles, lining up = the last 16 degrees
  of the base. The Organik path turns the base while it lifts, and B3 tilts the wrist above the bin.
- **Guide "Physics of the Sorting Arm"** (12 pages, EN/ID, light/dark): made by `tools/guide_pdf` from
  `guides_6.json`; its pictures, graphs and numbers come from the same saved sorts. Module id `robot`: listed with all
  guides, in no waste module.
- The guide's PDFs ship in the app (4.2 MB) instead of Cloudinary: they open without internet.

## Limits

Commanded positions, not sensor readings; no friction or acceleration in the torque; printed parts' masses are
estimates. After a change to the recorded paths: rerun `tools/record_arm_run.py`, check the numbers in
`guides_6.json`, and rerun the generator.

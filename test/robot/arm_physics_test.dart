// Arm physics (0246): the numbers on screen, against values worked out by hand from the recorded
// pose Left-Tank-New / Pose 2 (bin_sequences.json) and the thesis formulas.
import 'package:elio/services/robot/arm_physics.dart';
import 'package:elio/services/robot/arm_pose.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Gripper, Wrist Yaw, Wrist Pitch, Arm B, Arm A, Arm Base
  final p = ArmPhysics([75, 90, 179.75, 75.93, 76.4, 243], massGrams: 20);

  test('weight F = m g', () => expect(p.weightN, closeTo(0.1962, 1e-6)));

  test('links are the arm\'s measured lengths', () {
    expect(ArmPhysics.upperMm, closeTo(200.2, 0.05));
    expect(ArmPhysics.foreMm, closeTo(140.0, 0.01));
  });

  test('inverse kinematics: target, distance, elbow and shoulder', () {
    expect(p.rx, closeTo(124.4, 0.1));
    expect(p.rz, closeTo(265.3, 0.1));
    expect(p.r, closeTo(293.0, 0.1));
    expect(p.gamma, closeTo(62.2, 0.1));
    expect(p.direction, closeTo(64.9, 0.1));
    expect(p.correction, closeTo(25.0, 0.1));
    expect(p.alpha, closeTo(89.9, 0.1));
  });

  test('torque is the horizontal distance times the weight; turning the base changes nothing', () {
    expect(p.torqueNm, closeTo(0.0244, 5e-5));
    expect(p.torqueAt(0.30), closeTo(0.0589, 5e-5));
    expect(ArmPhysics([75, 90, 179.75, 75.93, 76.4, 0], massGrams: 20).torqueNm, closeTo(p.torqueNm, 1e-9));
  });

  test('work since HOME, and none at HOME', () {
    expect(p.liftM, closeTo(0.2108, 2e-4));
    expect(p.workJ, closeTo(0.0413, 1e-4));
    expect(p.workJ, closeTo(p.energyJ - p.energyHomeJ, 1e-9));
    expect(ArmPhysics(armHome, massGrams: 20).workJ, 0);
  });

  test('PWM: 500 us at 0, 2500 us at 180', () {
    expect(servoPulseUs(0), 500);
    expect(servoPulseUs(180), 2500);
    expect(p.pulseUs, closeTo(1349, 0.5));
    expect(p.duty, closeTo(0.0674, 1e-4));
  });

  test('the formulas shown to students give the same angles in every pose the arm can take', () {
    for (var a = 40.0; a <= 140; a += 10) {
      for (var b = 0.0; b <= 180; b += 10) {
        final q = ArmPhysics([75, 90, 0, b, a, 90], massGrams: 20);
        final why = 'Arm A $a, Arm B $b';
        expect(90 - (q.alpha - ArmPhysics.homeAlpha), closeTo(q.shoulderServo, 1e-6), reason: why);
        expect(180 - (ArmPhysics.homeGamma - q.gamma), closeTo(q.elbowServo, 1e-6), reason: why);
        expect(q.cosGamma.clamp(-1, 1), closeTo(q.cosGamma, 1e-9), reason: why);
      }
    }
  });
}

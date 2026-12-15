// Arm physics (0246): the numbers on screen, against values worked out by hand from the recorded
// pose Left-Tank-New / Pose 2 (bin_sequences.json) and the thesis formulas.
import 'dart:math' as math;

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

  // Worked out separately with the law of the lever on each part (decision 0246).
  test('shoulder torque: the waste at the fingertips plus every moving part of the arm', () {
    expect(p.leverM, closeTo(0.1946, 1e-4));
    expect(p.wasteTorqueNm, closeTo(0.0382, 5e-5));
    expect(p.armTorqueNm, closeTo(0.3130, 5e-4));
    expect(p.torqueNm, closeTo(p.wasteTorqueNm + p.armTorqueNm, 1e-9));
    expect(ArmPhysics.armGrams, 573); // 738 g less the two shoulder servos and the 55 g base
    expect(p.torqueAt(0.30), closeTo(0.0589, 5e-5));
    final stretched = ArmPhysics([75, 90, 90, 13.71, 140, 90], massGrams: 20);
    expect(stretched.torqueNm, closeTo(1.2609, 1e-3));
    final turned = ArmPhysics([75, 90, 179.75, 75.93, 76.4, 0], massGrams: 20);
    expect(turned.torqueNm, closeTo(p.torqueNm, 1e-9), reason: 'the base does not matter');
  });

  test('the centre of mass gives the same torque as the parts', () {
    expect(ArmPhysics.armGrams / 1000 * gravity * (p.armCentre.x - p.points[1].x) / 1000, closeTo(p.armTorqueNm, 1e-9));
  });

  test('servo limit: 11 kgf cm each at 6 V, and the arm never needs all of it', () {
    expect(servoStallNm, closeTo(1.079, 5e-4));
    expect(p.servoShare, closeTo(0.163, 2e-3));
    var most = 0.0;
    for (var a = 40.0; a <= 140; a += 5) {
      for (var b = 0.0; b <= 180; b += 5) {
        for (var w = 0.0; w <= 180; w += 10) {
          most = math.max(most, ArmPhysics([75, 90, w, b, a, 90], massGrams: 20).servoShare);
        }
      }
    }
    expect(most, closeTo(0.61, 0.02));
  });

  // Virtual work: turning only one joint by dθ changes the energy of the arm and waste by τ dθ.
  test('every motor: its torque is the energy change per radian of that joint alone', () {
    double energy(List<double> servo) {
      final q = ArmPhysics(servo, massGrams: 20);
      return (ArmPhysics.armGrams / 1000 * q.armCentre.z / 1000 + q.massKg * q.load.z / 1000) * gravity;
    }

    const step = 0.01, pose = <double>[75, 90, 120, 75.93, 76.4, 243];
    final q = ArmPhysics(pose, massGrams: 20);
    for (final (joint, servo) in [(ArmJoint.shoulder, 4), (ArmJoint.elbow, 3), (ArmJoint.wrist, 2)]) {
      final up = [...pose]..[servo] += step, down = [...pose]..[servo] -= step;
      final slope = (energy(up) - energy(down)) / (2 * step * math.pi / 180);
      expect(q.jointTorqueNm(joint), closeTo(slope.abs(), 1e-5), reason: joint.name);
      expect(q.jointTorqueNm(joint), greaterThan(0.05), reason: joint.name);
    }
    expect(q.jointTorqueNm(ArmJoint.shoulder), closeTo((q.wasteTorqueNm + q.armTorqueNm).abs(), 1e-12));
  });

  test('a level gripper: wrist motor holds the gripper, its servos and the waste', () {
    final home = ArmPhysics(armHome, massGrams: 20);
    // 55 g x 41 mm + 55 g x 81 mm + 72 g x 65 mm + 20 g x 150 mm
    expect(home.jointTorqueNm(ArmJoint.wrist), closeTo((2255 + 4455 + 4680 + 3000) * 9.81e-6, 1e-6));
    expect(home.jointWasteNm(ArmJoint.wrist), closeTo(0.02943, 1e-6));
  });

  test('work since HOME, and none at HOME', () {
    expect(p.liftM, closeTo(0.0782, 2e-4));
    expect(p.workJ, closeTo(0.0153, 1e-4));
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

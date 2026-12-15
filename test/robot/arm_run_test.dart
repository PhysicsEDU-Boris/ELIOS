// The live arm position and the recorded sort (0247), from the reports the MaixCAM2 bridge really sends
// (tools/record_arm_run.py).
import 'dart:convert';
import 'dart:io';

import 'package:elio/services/robot/arm_physics.dart';
import 'package:elio/services/robot/arm_pose.dart';
import 'package:elio/services/robot/arm_run.dart';
import 'package:elio/services/robot/robot_controller.dart';
import 'package:flutter_test/flutter_test.dart';

List<Map<String, dynamic>> b3Reports() =>
    (jsonDecode(File('test/fixtures/arm_run_b3.json').readAsStringSync()) as List).cast();

ArmTrack sorted({double mass = 23}) {
  final track = ArmTrack()..begin(bin: Bin.b3, massGrams: mass, item: 'Battery');
  b3Reports().forEach(track.onMessage);
  return track..end();
}

void main() {
  test('a whole sort is recorded on the robot clock, with its three phases in order', () {
    final run = sorted().run!;
    expect(run.points.first.t, 0);
    expect(run.seconds, closeTo(57, 1));
    final phases = [for (final p in run.points) p.phase.index];
    expect(phases, [...phases]..sort());
    expect(phases.toSet(), {0, 1, 2});
    expect(run.points.last.servo, armHome);
  });

  test('energies: mgh and half m v squared, and nothing once the item is released', () {
    final run = sorted().run!;
    final at = run.points[run.indexAt(17)];
    expect(at.potentialMj, closeTo(0.023 * gravity * at.f.heightM * 1000, 1e-9));
    expect(at.kineticMj, closeTo(0.5 * 0.023 * at.speed * at.speed * 1000, 1e-9));
    expect(at.speed, inInclusiveRange(0.02, 0.1), reason: 'a slow arm, the base turning');
    expect(run.releasedAt, isNotNull);
    for (final p in run.points.where((p) => p.t >= run.releasedAt!)) {
      expect([p.f.weightN, p.potentialMj, p.kineticMj], [0, 0, 0], reason: 't=${p.t}');
      expect(p.torqueNm.first, closeTo(p.f.armTorqueNm.abs(), 1e-9), reason: 'the arm still holds itself');
    }
  });

  test('turning only the base moves the item: speed is radius times angular speed', () {
    final track = ArmTrack();
    const pose = [75.0, 90.0, 90.0, 120.0, 90.0];
    track
      ..onMessage({'event': 'arm_pose', 't': 5.0, 'servo': [...pose, 90.0]})
      ..onMessage({'event': 'arm_pose', 't': 5.1, 'servo': [...pose, 91.0]});
    final out = ArmPhysics([...pose, 90.0], massGrams: 0).load.x / 1000;
    expect(track.speed, closeTo(out.abs() * 10 * 3.14159265 / 180, 1e-4));
    track.onServo([...pose, 91.0], arrived: true);
    expect(track.speed, 0);
  });

  test('another mass changes the waste only, not the movement', () {
    final track = sorted(), before = track.run!;
    track.setMass(46);
    final after = track.run!, i = before.indexAt(17);
    expect(after.points[i].potentialMj, closeTo(before.points[i].potentialMj * 2, 1e-9));
    expect(after.points[i].servo, before.points[i].servo);
    expect(after.releasedAt, before.releasedAt);
    expect(after.item, isNull, reason: 'no longer the mass Gemini gave');
  });

  test('the replay glides between two reports', () {
    final run = sorted().run!, a = run.points[100], b = run.points[101];
    final mid = run.servoAt((a.t + b.t) / 2);
    for (var k = 0; k < 6; k++) {
      expect(mid[k], closeTo((a.servo[k] + b.servo[k]) / 2, 1e-6));
    }
    expect(run.servoAt(999), armHome);
  });

  test('a sort without positions (older firmware) keeps the recording before it', () {
    final track = sorted(), first = track.run;
    track
      ..begin(bin: Bin.organik, massGrams: 5)
      ..end();
    expect(track.run, same(first));
    expect(ArmTrack()..onServo(armHome, arrived: true), isA<ArmTrack>().having((t) => t.live, 'live', isNull),
        reason: 'without reports the commanded goal is shown, as before');
  });

  test('broken reports are ignored, and a lost link leaves nothing live', () {
    final track = ArmTrack();
    for (final bad in [
      {'event': 'arm_pose', 't': 1.0, 'servo': [1, 2, 3]},
      {'event': 'arm_pose', 't': null, 'servo': armHome},
      {'event': 'arm_pose', 't': 1.0},
      {'event': 'ack', 'seq': 3, 't': 1.0, 'servo': armHome},
    ]) {
      track.onMessage(bad);
      expect(track.live, isNull, reason: '$bad');
    }
    final run = sorted()..unlink();
    expect(run.live, isNull);
    expect(run.run, isNotNull, reason: 'the recording stays');
  });
}

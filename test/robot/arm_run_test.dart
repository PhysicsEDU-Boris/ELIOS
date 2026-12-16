// The live arm position and the recorded sort (0247), from the reports the MaixCAM2 bridge really sends
// (tools/record_arm_run.py).
import 'dart:convert';
import 'dart:io';

import 'package:elio/services/robot/arm_physics.dart';
import 'package:elio/services/robot/arm_pose.dart';
import 'package:elio/services/robot/arm_run.dart';
import 'package:elio/services/robot/example_sorts.dart';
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
    expect(run.seconds, closeTo(79, 1));
    final phases = [for (final p in run.points) p.phase.index];
    expect(phases, [...phases]..sort());
    expect(phases.toSet(), {0, 1, 2});
    expect(run.points.last.servo, armHome);
  });

  test('every saved example has the six steps in order, and each is what its name says', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final sort in ExampleSort.values) {
      final run = await sort.load(), why = sort.name;
      expect(run.massGrams, sort.grams);
      expect([for (final s in run.steps) s.step], RunStep.values, reason: why);
      expect(run.steps.first.from, 0);
      RunPoint at(double t) => run.points[run.indexAt(t)];
      double from(RunStep s) => run.steps[s.index].from;
      double moved(int servo, double a, double b) => (at(b).servo[servo] - at(a).servo[servo]).abs();
      final turn = from(RunStep.turn), aim = from(RunStep.aim), open = from(RunStep.release);
      final back = from(RunStep.turnBack), lower = from(RunStep.lower);
      expect(moved(3, 0, turn), greaterThan(20), reason: '$why: the elbow raises');
      // The recorded Organik path already swings the base while it lifts.
      if (sort.bin != Bin.organik) expect(moved(5, 0, turn), lessThan(5), reason: '$why: the base waits');
      expect(moved(5, turn, aim), greaterThan(20), reason: '$why: the base turns');
      expect([for (final k in [3, 4]) moved(k, turn, aim)], everyElement(lessThan(2)), reason: '$why: only the base');
      expect(moved(5, aim, open), lessThan(16.5), reason: why);
      expect(at(open).f.massGrams, sort.grams, reason: '$why: still held as the gripper starts');
      expect(at(back).f.massGrams, 0, reason: why);
      expect(moved(5, back, lower), greaterThan(20), reason: '$why: the base turns back');
      expect(moved(3, lower, run.seconds), greaterThan(20), reason: '$why: the elbow lowers');
      expect(run.steps[run.stepAt(open + 0.01)].step, RunStep.release);
      expect(run.steps[run.stepAt(run.seconds)].step, RunStep.lower);
    }
  });

  test('a sort that was stopped before the release has no steps', () {
    final track = ArmTrack()..begin(bin: Bin.b3, massGrams: 23);
    b3Reports().take(200).forEach(track.onMessage);
    expect((track..end()).run!.steps, isEmpty);
  });

  test('energies: mgh and half m v squared, and nothing once the item is released', () {
    final run = sorted().run!;
    final at = run.points[run.indexAt(25)];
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

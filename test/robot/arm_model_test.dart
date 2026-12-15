// The 3D arm against robotic_hand_sim's own code (tools/arm_model/make_arm_model.py).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:elio/services/robot/arm_model.dart';
import 'package:elio/services/robot/arm_physics.dart';
import 'package:elio/services/robot/arm_pose.dart';
import 'package:elio/widgets/control/phone/arm_sim_painter.dart';
import 'package:flutter_test/flutter_test.dart';

// The order make_arm_model.py writes the parts in.
const _names = ['arm1', 'arm2', 'cam', 'arm3', 'wrist', 'body', 'body2', 'servo', 'rod_geared', 'rod', 'finger'];

void main() {
  final golden = jsonDecode(File('test/fixtures/arm_model_golden.json').readAsStringSync()) as Map<String, dynamic>;
  final parts = readArmModel(ByteData.sublistView(File('assets/models/arm/arm.bin').readAsBytesSync()));
  List<double> vec(Object? v) => [for (final n in v! as List) (n as num).toDouble()];

  test('0249: base up turns the arm clockwise, so what was ahead is then on its left', () {
    // Robot video 15 Dec: base 90 -> 249, the room slides to the left in the hand camera.
    final (x, y) = floorFromArm([75, 90, 90, 180, 90, 120], 0, -100);
    expect(x, closeTo(50, .1)); // left is +x
    expect(y, closeTo(-86.6, .1));
  });

  test('every part of the sim, with both jaws', () {
    expect(parts, hasLength(_names.length));
    expect([for (final p in parts) p.link], [1, 2, 2, 3, 4, 5, 5, 5, 5, 5, 5]);
    for (final p in parts) {
      expect(p.triangles.every((i) => i < p.points.length ~/ 3), isTrue);
    }
  });

  test('every part stands where the sim draws it', () {
    expect(jawClosed, closeTo(golden['closed'] as double, 1e-5));
    expect(jawOpen, closeTo(golden['open'] as double, 1e-9));
    final stored = golden['stored'] as Map<String, dynamic>;
    for (final c in golden['cases'] as List) {
      final links = linkPoses(vec(c['angles'])), jaws = jawPoses((c['jaw'] as num).toDouble());
      for (final (i, name) in _names.indexed) {
        final at = vec(stored[name]);
        for (final (k, m) in parts[i].poses(links, jaws).indexed) {
          final key = parts[i].jaw == 0 ? name : '$name${'LR'[k]}';
          final want = vec(c['points'][key]), got = applyPose(m, at[0], at[1], at[2]);
          for (var axis = 0; axis < 3; axis++) {
            expect(got[axis], closeTo(want[axis], 0.01), reason: '$key at ${c['angles']}, jaw ${c['percent']} %');
          }
        }
      }
    }
  });

  test('gripper servo 75 is closed and 180 is fully open, as in the sim', () {
    expect(jawAngle(75), closeTo(jawClosed, 1e-9));
    expect(jawAngle(180), closeTo(jawOpen, 1e-9));
  });

  test('the physics puts the waste in the 3D gripper', () {
    const servo = [127.0, 90.0, 120.0, 75.93, 76.4, 90.0];
    final links = linkPoses([0, ...armToSim(servo).skip(1)]);
    final load = ArmPhysics(servo, massGrams: 20).load;
    // 150 mm past the wrist pivot (0, -42.5, 90), along the gripper (-y at home).
    final want = applyPose(links[4], 0, -42.5 - gripMm, 90);
    expect(load.x, closeTo(-want[1], 1e-6));
    expect(load.z, closeTo(want[2], 1e-6));
  });
}

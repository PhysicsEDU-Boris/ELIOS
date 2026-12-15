/// The arm's 3D parts and how they move, the same as robotic_hand_sim's 3D view (decision 0246):
/// the parts are its STL files (tools/arm_model/make_arm_model.py), the joints are
/// arm-sim-end.py's `link_transforms`, the jaws gripper_kinematics.py's four-bar linkage.
/// Pinned to the sim by test/fixtures/arm_model_golden.json.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'arm_kinematics.dart';

/// A 3x4 matrix, row by row: rotation and translation.
typedef Pose3 = List<double>;

const _identity = <double>[1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0];

Pose3 _mul(Pose3 a, Pose3 b) => [
      for (var r = 0; r < 3; r++)
        for (var c = 0; c < 4; c++)
          a[r * 4] * b[c] + a[r * 4 + 1] * b[4 + c] + a[r * 4 + 2] * b[8 + c] + (c == 3 ? a[r * 4 + 3] : 0),
    ];

Vec3 applyPose(Pose3 m, double x, double y, double z) =>
    [for (var r = 0; r < 3; r++) m[r * 4] * x + m[r * 4 + 1] * y + m[r * 4 + 2] * z + m[r * 4 + 3]];

/// Turns [deg] about [axis] (0 x, 1 y, 2 z) through [pivot].
Pose3 _turn(int axis, double deg, Vec3 pivot) {
  final c = math.cos(deg * math.pi / 180), s = math.sin(deg * math.pi / 180);
  final r = switch (axis) {
    0 => [1.0, 0.0, 0.0, 0.0, c, -s, 0.0, s, c],
    1 => [c, 0.0, s, 0.0, 1.0, 0.0, -s, 0.0, c],
    _ => [c, -s, 0.0, s, c, 0.0, 0.0, 0.0, 1.0],
  };
  return [
    for (var i = 0; i < 3; i++) ...[
      r[i * 3],
      r[i * 3 + 1],
      r[i * 3 + 2],
      pivot[i] - r[i * 3] * pivot[0] - r[i * 3 + 1] * pivot[1] - r[i * 3 + 2] * pivot[2],
    ],
  ];
}

/// Pose of links 0..5 from home, for sim joint angles.
List<Pose3> linkPoses(Joints a) {
  final pivots = jointPoints(const [0, 0, 0, 0, 0]), out = <Pose3>[_identity];
  for (final (i, axis) in const [2, 0, 0, 0, 1].indexed) {
    out.add(_mul(out.last, _turn(axis, a[i], pivots[i])));
  }
  return out;
}

/// Servo angle of the jaws when they touch and at their widest (gripper_kinematics.Gripper).
const jawClosed = 83.935623, jawOpen = 9.75;

/// The gripper servo, 75 closed to 180 open, as the linkage's servo angle.
double jawAngle(double gripperServo) => jawClosed + (jawOpen - jawClosed) * ((gripperServo - 75) / 105).clamp(0.0, 1.0);

/// The gripper's frame (y along the jaws) in the arm's, at home.
const _gripper = <double>[1, 0, 0, 0, 0, -1, 0, -20.5, 0, 0, -1, 90];
const _mirror = <double>[-1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0];

/// Left jaw's moving parts at a servo angle, in the gripper's frame: servo gear, geared rod, rod, finger.
List<Pose3> jawPoses(double servo) {
  const a = (-25.0, 103.0), b = (-7.4, 118.0), rod = 30.0;
  const holeC = (-20.2, 22.2), holeD = (-5.1, 5.9);
  final dx = holeD.$1 - holeC.$1, dy = holeD.$2 - holeC.$2, span = math.sqrt(dx * dx + dy * dy);
  final crank = (180 - servo) * math.pi / 180;
  final c = (a.$1 + rod * math.cos(crank), a.$2 + rod * math.sin(crank));
  // D is rod from B and span from C; of the two crossings the one that keeps the finger upright.
  final ux = b.$1 - c.$1, uy = b.$2 - c.$2, d = math.sqrt(ux * ux + uy * uy);
  final along = (span * span - rod * rod + d * d) / (2 * d), off = math.sqrt(math.max(span * span - along * along, 0));
  ((double, double), double)? best;
  for (final side in const [1.0, -1.0]) {
    final p = (c.$1 + (along * ux - side * off * uy) / d, c.$2 + (along * uy + side * off * ux) / d);
    final tilt = (math.atan2(p.$2 - c.$2, p.$1 - c.$1) - math.atan2(dy, dx)) * 180 / math.pi;
    final t = (tilt + 180) % 360 - 180;
    if (best == null || (t - 90).abs() < (best.$2 - 90).abs()) best = (p, t);
  }
  final (p, tilt) = best!;
  final rocker = math.atan2(p.$2 - b.$2, p.$1 - b.$1) * 180 / math.pi;
  final finger = _turn(2, tilt, const [0, 0, 0]), hole = applyPose(finger, holeC.$1, holeC.$2, 0);
  finger[3] = c.$1 - hole[0];
  finger[7] = c.$2 - hole[1];
  finger[11] = -9;
  return [
    _turn(2, servo, const [-10, 103, 0]),
    _turn(2, -servo, [a.$1, a.$2, 0]),
    _turn(2, rocker - 180, [b.$1, b.$2, 0]),
    finger,
  ];
}

class ArmPart3 {
  ArmPart3(this.link, this.jaw, this.rgb, this.points, this.normals, this.triangles);

  /// The link it is fixed to, 1..5.
  final int link;

  /// 0 for a rigid part, else 1 + its place in [jawPoses]; jaw parts are drawn twice, mirrored.
  final int jaw;
  final int rgb;
  final Float32List points, normals;
  final Uint16List triangles;

  /// Where its points are for links posed by [linkPoses] and jaws posed by [jawPoses].
  List<Pose3> poses(List<Pose3> links, List<Pose3> jaws) {
    if (jaw == 0) return [links[link]];
    final g = _mul(links[link], _gripper);
    return [_mul(g, jaws[jaw - 1]), _mul(_mul(g, _mirror), jaws[jaw - 1])];
  }
}

List<ArmPart3> readArmModel(ByteData d) {
  var at = 0;
  int u8() => d.getUint8(at++);
  int u16() => d.getUint16((at += 2) - 2, Endian.little);
  if (String.fromCharCodes([u8(), u8(), u8(), u8()]) != 'ELA1') throw const FormatException('arm.bin');
  return List.generate(u16(), (_) {
    final link = u8(), jaw = u8(), rgb = u8() << 16 | u8() << 8 | u8();
    u8();
    final n = u16(), t = u16(), points = Float32List(n * 3), normals = Float32List(n * 3), triangles = Uint16List(t * 3);
    for (var i = 0; i < n * 3; i++) {
      points[i] = d.getInt16((at += 2) - 2, Endian.little) / 100;
    }
    for (var i = 0; i < n * 3; i++) {
      normals[i] = d.getInt8(at++) / 127;
    }
    for (var i = 0; i < t * 3; i++) {
      triangles[i] = u16();
    }
    return ArmPart3(link, jaw, rgb, points, normals, triangles);
  });
}

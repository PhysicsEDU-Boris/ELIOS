// Draws robotic_hand_sim's 3D arm (arm_model.dart) on a canvas, without a GPU package: every triangle
// that faces the viewer, back to front.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/services.dart' show rootBundle;

import '../../../services/robot/arm_kinematics.dart';
import '../../../services/robot/arm_model.dart';

/// Where the arm is seen from. At [turn] 0 and [tilt] 0 from its side, with forward to the right.
typedef ArmView = ({double turn, double tilt});
const ArmView armSideView = (turn: 0, tilt: 0), armCornerView = (turn: 40, tilt: 22);

/// A point (arm's frame, mm) without perspective: right, up, and how near it is.
class ArmCamera {
  ArmCamera(ArmView v, this.scale, this.origin, this.focus)
      : _ct = math.cos(v.turn * math.pi / 180),
        _st = math.sin(v.turn * math.pi / 180),
        _cp = math.cos(v.tilt * math.pi / 180),
        _sp = math.sin(v.tilt * math.pi / 180);
  final double _ct, _st, _cp, _sp;

  /// Pixels per mm, and the pixel where the point [focus] is.
  final double scale;
  final Offset origin;
  final Vec3 focus;

  (double, double, double) see(double x, double y, double z) {
    final flat = -x * _ct - y * _st;
    return (x * _st - y * _ct, z * _cp - flat * _sp, flat * _cp + z * _sp);
  }

  Offset at(double x, double y, double z) {
    final (r, u, _) = see(x - focus[0], y - focus[1], z - focus[2]);
    return Offset(origin.dx + r * scale, origin.dy - u * scale);
  }
}

class ArmModel {
  ArmModel(this.parts);
  final List<ArmPart3> parts;

  static ArmModel? loaded;
  static Future<ArmModel> load() async =>
      loaded ??= ArmModel(readArmModel(await rootBundle.load('assets/models/arm/arm.bin')));

  static const _depths = 4096;

  /// [joints] are sim angles; the base's turn is left to the floor, so the arm stays in view.
  void paint(Canvas canvas, ArmCamera cam, Joints joints, double gripperServo) {
    final links = linkPoses([0, ...joints.skip(1)]), jaws = jawPoses(jawAngle(gripperServo));
    final copies = [for (final part in parts) for (final m in part.poses(links, jaws)) (part, m)];
    final points = copies.fold(0, (n, c) => n + c.$1.points.length ~/ 3);
    final triangles = copies.fold(0, (n, c) => n + c.$1.triangles.length ~/ 3);
    final xy = Float32List(points * 2), near = Float32List(points), colors = Int32List(points);
    final corners = Int32List(triangles * 3), depth = Float32List(triangles);
    var base = 0, kept = 0, low = double.infinity, high = double.negativeInfinity;
    for (final (part, m) in copies) {
      final p = part.points, n = part.normals, count = p.length ~/ 3;
      final r = part.rgb >> 16, g = part.rgb >> 8 & 255, b = part.rgb & 255;
      for (var i = 0; i < count; i++) {
        final x = p[i * 3], y = p[i * 3 + 1], z = p[i * 3 + 2];
        final (sx, sy, sz) = cam.see(
            m[0] * x + m[1] * y + m[2] * z + m[3] - cam.focus[0],
            m[4] * x + m[5] * y + m[6] * z + m[7] - cam.focus[1],
            m[8] * x + m[9] * y + m[10] * z + m[11] - cam.focus[2]);
        xy[(base + i) * 2] = cam.origin.dx + sx * cam.scale;
        xy[(base + i) * 2 + 1] = cam.origin.dy - sy * cam.scale;
        near[base + i] = sz;
        final nx = n[i * 3], ny = n[i * 3 + 1], nz = n[i * 3 + 2];
        final (rx, ry, rz) = cam.see(m[0] * nx + m[1] * ny + m[2] * nz, m[4] * nx + m[5] * ny + m[6] * nz,
            m[8] * nx + m[9] * ny + m[10] * nz);
        // A light over the viewer's left shoulder, with a soft highlight.
        final light = math.max(0.0, -0.35 * rx + 0.55 * ry + 0.76 * rz);
        final shine = 70 * math.pow(light, 20), k = 0.42 + 0.62 * light;
        int tone(int c) => math.min(255, (c * k + shine).round());
        colors[base + i] = 0xff000000 | tone(r) << 16 | tone(g) << 8 | tone(b);
      }
      final t = part.triangles;
      for (var i = 0; i < t.length; i += 3) {
        final a = base + t[i], b = base + t[i + 1], c = base + t[i + 2];
        final turn = (xy[b * 2] - xy[a * 2]) * (xy[c * 2 + 1] - xy[a * 2 + 1]) -
            (xy[c * 2] - xy[a * 2]) * (xy[b * 2 + 1] - xy[a * 2 + 1]);
        // The base's mesh is open, so its inside may show; the mirrored jaw turns the other way.
        final mirrored = m[0] * (m[5] * m[10] - m[6] * m[9]) - m[1] * (m[4] * m[10] - m[6] * m[8]) + m[2] * (m[4] * m[9] - m[5] * m[8]) < 0;
        if (part.link != 1 && (mirrored ? turn <= 0 : turn >= 0)) continue;
        corners[kept * 3] = a;
        corners[kept * 3 + 1] = b;
        corners[kept * 3 + 2] = c;
        final d = near[a] + near[b] + near[c];
        depth[kept++] = d;
        low = math.min(low, d);
        high = math.max(high, d);
      }
      base += count;
    }
    if (kept == 0) return;
    // Counting sort by depth: linear, so it stays quick on a phone.
    final step = (_depths - 1) / math.max(high - low, 1e-6), start = Int32List(_depths + 1);
    int bin(int i) => ((depth[i] - low) * step).toInt();
    for (var i = 0; i < kept; i++) {
      start[bin(i) + 1]++;
    }
    for (var i = 0; i < _depths; i++) {
      start[i + 1] += start[i];
    }
    final order = Uint16List(kept * 3);
    for (var i = 0; i < kept; i++) {
      final to = start[bin(i)]++ * 3;
      order[to] = corners[i * 3];
      order[to + 1] = corners[i * 3 + 1];
      order[to + 2] = corners[i * 3 + 2];
    }
    final mesh = Vertices.raw(VertexMode.triangles, xy, colors: colors, indices: order);
    canvas.drawVertices(mesh, BlendMode.dst, Paint());
    mesh.dispose();
  }
}

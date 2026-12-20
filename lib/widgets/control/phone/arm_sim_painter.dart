// The drawings of "Arm physics" (Figma 1076:65932, decision 0246): the arm from the side with the
// vectors of the chosen concept, and the PWM illustration.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../l10n/l10n.dart';
import '../../../services/robot/arm_kinematics.dart' show tankZMm;
import '../../../services/robot/arm_physics.dart';
import '../../../services/robot/arm_pose.dart';
import '../../../services/robot/waste_picture.dart';
import '../../../theme/elio_tokens.dart';
import 'arm_model_painter.dart';

enum PhysicsTopic { weight, torque, kinematics, work, pwm }

String armJointName(ArmJoint j) => switch (j) {
      ArmJoint.shoulder => l10n.armPhysShoulder,
      ArmJoint.elbow => l10n.armPhysElbow,
      ArmJoint.wrist => l10n.armPhysWrist,
    };

double _rad(double deg) => deg * math.pi / 180;

/// A floor point (forward is -y, the arm's left +x) as the arm sees it. The robot's base turns clockwise
/// from above as its angle goes up, the other way than in robotic_hand_sim (0249).
(double, double) floorFromArm(List<double> servo, double x, double y) {
  final turn = _rad(armToSim(servo)[0]), c = math.cos(turn), s = math.sin(turn);
  return (c * x - s * y, s * x + c * y);
}

/// The waste drawings, read once from the app's files.
abstract final class WastePictures {
  static final loaded = <WastePicture, ui.Picture>{};
  static Future<void> load() async {
    for (final w in WastePicture.values) {
      loaded[w] ??= (await vg.loadPicture(SvgAssetLoader(w.asset), null)).picture;
    }
  }
}

class ArmSimPainter extends CustomPainter {
  ArmSimPainter({required this.physics, required this.home, required this.topic, required this.p, this.model, this.view = armSideView, this.overBar = false, this.item});
  final ArmPhysics physics;

  /// The gripped waste; a plain block when null (unknown kind, or its drawing is not read yet).
  final ui.Picture? item;

  /// The 3D parts; null until they are read from the app's files.
  final ArmModel? model;
  final ArmView view;

  /// Above the Dashboard's bar: a narrow picture whose floor is covered, beside graphs that already
  /// give every joint's torque. No dials, and the weight ends above the floor.
  final bool overBar;

  /// The arm at HOME, drawn faintly behind it for the work topic.
  final ArmPhysics home;
  final PhysicsTopic topic;
  final ElioPalette p;

  static const floor = 58.0, _base = 34.0;

  /// Where the last paint put the dials, and what they had to keep clear of.
  @visibleForTesting
  List<Rect> dials = const [], dialsAvoid = const [];

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = p.borderSubtle
      ..strokeWidth = 1;
    final floorY = size.height - floor, flat = view.tilt < 1;
    if (flat) {
      for (var x = 48.0; x < size.width; x += 48) {
        canvas.drawLine(Offset(x, 0), Offset(x, floorY), line);
      }
      for (var y = floorY - 48; y > 0; y -= 48) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
      }
      canvas.drawRect(Rect.fromLTRB(0, floorY, size.width, size.height), Paint()..color = p.borderSubtle);
      canvas.drawLine(Offset(0, floorY), Offset(size.width, floorY), line..color = p.borderStrong);
    }

    // ~340 mm up from the shoulder and forward fits; further out (the gripper adds 150 mm) zooms out.
    // The size stays while the view turns.
    final shoulderY = floorY - _base, left = size.width * 0.27;
    final s = physics.points[1], load = physics.load;
    final scale = [
      (shoulderY - 16) / math.max(340, load.z - s.z + 30),
      (size.width - left - 20) / math.max(340, load.x - s.x + 30),
      (left - 20) / math.max(100, s.x - load.x + 30),
    ].reduce(math.min);
    final origin = Offset(
        size.width * (0.5 - 0.23 * math.cos(_rad(view.turn))), shoulderY - math.sin(_rad(view.tilt)) * size.height * 0.22);
    final cam = ArmCamera(view, scale, origin, [0, -s.x, s.z]);
    Offset at(PlanePoint q) => cam.at(0, -q.x, q.z);

    /// [px] pixels (in the side view) from [c], at [deg] in the arm's plane.
    Offset around(PlanePoint c, double deg, double px) =>
        at((x: c.x + math.cos(_rad(deg)) * px / scale, z: c.z + math.sin(_rad(deg)) * px / scale));

    if (!flat) _ground(canvas, cam);
    if (topic == PhysicsTopic.work) _ghost(canvas, [for (final q in home.points.take(4)) at(q), at(home.load)]);
    final pts = [for (final q in physics.points) at(q)];
    final shoulder = pts[1], elbow = pts[2], wrist = pts[3];
    final hand = at(load);
    final centre = at(physics.armCentre);
    if (model case final model?) {
      model.paint(canvas, cam, armToSim(physics.servo), physics.servo[0]);
    } else {
      _ghost(canvas, [...pts.take(4), hand]);
    }
    final ring = Paint()..color = p.surface, joint = Paint()..color = ElioTokens.answerYellow;
    for (final (c, paint) in [(elbow, joint), (wrist, joint), (shoulder, Paint()..color = p.primary)]) {
      canvas
        ..drawCircle(c, 7, ring)
        ..drawCircle(c, 5, paint);
    }

    final labels = _Labels(canvas, size, p);
    final held = physics.massGrams > 0; // 0: released
    // Every motor's torque on its own dial, next to the joint (advice of a friend of the owner).
    if (!overBar && (topic == PhysicsTopic.torque || topic == PhysicsTopic.kinematics)) {
      final taken = [
        Rect.fromLTWH(size.width - 122, 0, 122, 74), // camera picture
        for (final c in [shoulder, elbow, wrist]) Rect.fromCircle(center: c, radius: 11),
        // The waste with its arrow and label.
        if (topic == PhysicsTopic.torque) Rect.fromLTWH(hand.dx - 28, hand.dy - 14, 114, 114),
      ];
      // The arm's weight and the lever: kept clear where there is room.
      final better = [
        if (topic == PhysicsTopic.torque) ...[
          Rect.fromLTWH(centre.dx - 6, centre.dy - 6, 110, 70),
          Rect.fromPoints(shoulder, at((x: load.x, z: s.z))).inflate(3),
        ],
      ];
      for (final (j, spots) in [
        (ArmJoint.shoulder, [shoulder + const Offset(-104, -62)]),
        (ArmJoint.elbow, [elbow + const Offset(-108, -44), elbow + const Offset(-42, -76)]),
        (
          ArmJoint.wrist,
          [for (final o in const [Offset(28, -72), Offset(34, 9), Offset(-96, -56), Offset(-42, -80), Offset(28, 56)]) wrist + o]
        ),
      ]) {
        labels.dial(armJointName(j), '${fmtNum(physics.jointTorqueNm(j), 3)} N·m', physics.jointShare(j), spots, taken, better);
      }
      dials = labels.dials;
      dialsAvoid = taken;
    }
    switch (topic) {
      case PhysicsTopic.weight when !held:
        break;
      case PhysicsTopic.weight:
        final tip = _force(canvas, hand, floorY);
        _item(canvas, hand); // over the arrow's start
        labels
          ..add('m = ${fmtNum(physics.massGrams)} g', hand + const Offset(22, 8), p.tertiaryText)
          ..add('F = ${fmtNum(physics.weightN, 3)} N', tip + const Offset(14, -16), p.errorText);
      case PhysicsTopic.torque:
        final foot = at((x: load.x, z: s.z));
        // The arm's own weight, drawn at its centre of mass.
        _arrow(canvas, centre, centre + const Offset(0, 62), p.secondaryText);
        canvas.drawCircle(centre, 5, Paint()..color = p.secondaryText);
        _arc(canvas, [for (var d = -10.0; d <= 50; d += 5) around(s, d, 30)], p.secondaryText);
        labels
          ..add(l10n.armPhysArmForce(fmtNum(ArmPhysics.armGrams / 1000 * gravity, 2)), centre + const Offset(10, 30), p.secondaryText)
          ..add('τ', shoulder + const Offset(34, -34), p.secondaryText);
        if (!held) break;
        _dash(canvas, hand, foot, p.textSecondary);
        final tip = _force(canvas, hand, floorY);
        _item(canvas, hand);
        _line(canvas, shoulder, hand, p.tertiaryText, 3);
        _line(canvas, shoulder, foot, p.primaryText, 4);
        if (!overBar) labels.add('r', (shoulder + hand) / 2 - const Offset(8, 8), p.tertiaryText);
        labels
          ..add('r⊥ = ${fmtNum(physics.leverM * 100, 1)} cm', shoulder + const Offset(14, 12), p.primaryText)
          ..add('F = ${fmtNum(physics.weightN, 3)} N', tip + const Offset(14, -16), p.errorText);
      case PhysicsTopic.kinematics:
        _dash(canvas, shoulder, wrist, p.tertiaryText);
        final e = physics.points[2], a = physics.alpha, g = physics.gamma;
        _dash(canvas, shoulder, around(s, 0, 130), p.textSecondary);
        _dash(canvas, elbow, around(e, a, 52), p.textSecondary);
        _arc(canvas, [for (var i = 0; i <= 24; i++) around(s, a * i / 24, 38)], p.primaryText);
        _arc(canvas, [for (var i = 0; i <= 24; i++) around(e, a - g * i / 24, 34)], p.errorText);
        final ring = Paint()
          ..color = p.tertiaryText
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5;
        canvas.drawCircle(wrist, 16, ring);
        for (final d in const [Offset(1, 0), Offset(-1, 0), Offset(0, 1), Offset(0, -1)]) {
          canvas.drawLine(wrist + d * 12, wrist + d * 22, ring);
        }
        labels
          ..add('α', around(s, a / 2, 56) - const Offset(8, 9), p.primaryText)
          ..add('γ', around(e, a - g / 2, 54) - const Offset(8, 9), p.errorText)
          ..add('L₁ ${fmtNum(ArmPhysics.upperMm, 1)}', (shoulder + elbow) / 2 - const Offset(84, 8), p.textSecondary)
          ..add('L₂ ${fmtNum(ArmPhysics.foreMm, 1)}', (elbow + wrist) / 2 + const Offset(10, 14), p.textSecondary)
          ..add('r ${fmtNum(physics.r, 1)}', (shoulder + wrist) / 2 + const Offset(16, 6), p.tertiaryText);
      case PhysicsTopic.work:
        final from = at(home.load);
        if (held) _item(canvas, hand);
        final x = math.min(math.max(hand.dx, from.dx) + 34, size.width - 110);
        _dash(canvas, from, Offset(x + 8, from.dy), p.textSecondary);
        _dash(canvas, hand, Offset(x + 8, hand.dy), p.textSecondary);
        if ((from.dy - hand.dy).abs() > 6) _arrow(canvas, Offset(x, from.dy), Offset(x, hand.dy), p.primaryText);
        labels
          ..add('HOME', from + const Offset(-20, 14), p.textSecondary)
          ..add('Δh = ${fmtNum(physics.liftM * 100, 1)} cm', Offset(x + 10, (from.dy + hand.dy) / 2 - 9), p.primaryText);
      case PhysicsTopic.pwm:
        labels.add(l10n.armPhysServoAngle(fmtNum(physics.shoulderServo, 1)), shoulder + const Offset(44, -38), p.primaryText);
    }
  }

  void _item(Canvas canvas, Offset hand) {
    if (item case final item?) {
      canvas
        ..save()
        ..translate(hand.dx - 28, hand.dy - 10)
        ..scale(56 / 64) // the drawings are 64 x 64
        ..drawPicture(item)
        ..restore();
      return;
    }
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(hand.dx - 12, hand.dy - 8, 24, 48), const Radius.circular(8)),
        Paint()..color = ElioTokens.answerBlue.withValues(alpha: 0.75));
  }

  /// The weight, from the item: longer for a heavier item. Returns the arrow's tip.
  Offset _force(Canvas canvas, Offset from, double floorY) {
    final lowest = overBar ? math.max(floorY - 8, from.dy + 62) : floorY + 30;
    final tip = Offset(from.dx, math.min(from.dy + (70 + physics.massGrams * 0.5).clamp(70, 190), lowest));
    _arrow(canvas, from, tip, p.error);
    return tip;
  }

  void _ghost(Canvas canvas, List<Offset> q) {
    final paint = Paint()
      ..color = p.borderStrong.withValues(alpha: 0.5)
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
    for (var i = 1; i < 4; i++) {
      canvas.drawLine(q[i], q[i + 1], paint);
    }
  }

  void _line(Canvas canvas, Offset a, Offset b, Color c, double w) => canvas.drawLine(
      a,
      b,
      Paint()
        ..color = c
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round);

  void _arrow(Canvas canvas, Offset a, Offset b, Color c) {
    final u = (b - a) / math.max((b - a).distance, 1e-6), n = Offset(-u.dy, u.dx);
    _line(canvas, a, b - u * 8, c, 4);
    canvas.drawPath(
        Path()..addPolygon([b, b - u * 12 + n * 7, b - u * 12 - n * 7], true), Paint()..color = c);
  }

  void _dash(Canvas canvas, Offset a, Offset b, Color c) {
    final length = (b - a).distance;
    if (length < 1) return;
    final u = (b - a) / length;
    for (var d = 0.0; d < length; d += 9) {
      _line(canvas, a + u * d, a + u * math.min(d + 4, length), c, 1.8);
    }
  }

  void _arc(Canvas canvas, List<Offset> along, Color color) => canvas.drawPath(
      Path()..addPolygon(along, false),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round);

  /// The sim's floor grid and the box over the tank the arm must not enter. The arm always faces the
  /// same way on screen, so turning the base turns these.
  void _ground(Canvas canvas, ArmCamera cam) {
    Offset on(double x, double y, [double z = 0]) {
      final (ax, ay) = floorFromArm(physics.servo, x, y);
      return cam.at(ax, ay, z);
    }

    final line = Paint()
      ..color = p.borderMedium
      ..strokeWidth = 1;
    for (var i = -350.0; i <= 350; i += 50) {
      canvas
        ..drawLine(on(i, -500), on(i, 200), line)
        ..drawLine(on(-350, i - 150), on(350, i - 150), line);
    }
    const corners = [(-350.0, 0.0), (350.0, 0.0), (350.0, 350.0), (-350.0, 350.0)];
    final low = [for (final (x, y) in corners) on(x, y)], high = [for (final (x, y) in corners) on(x, y, tankZMm)];
    final edge = Paint()..color = p.error.withValues(alpha: 0.4);
    for (final side in [low, high]) {
      canvas.drawPath(Path()..addPolygon(side, true), Paint()..color = p.error.withValues(alpha: 0.06));
    }
    for (var i = 0; i < 4; i++) {
      canvas
        ..drawLine(low[i], low[(i + 1) % 4], edge)
        ..drawLine(high[i], high[(i + 1) % 4], edge)
        ..drawLine(low[i], high[i], edge);
    }
  }

  @override
  bool shouldRepaint(ArmSimPainter old) =>
      !listEquals(old.physics.servo, physics.servo) ||
      old.physics.massGrams != physics.massGrams ||
      old.topic != topic ||
      old.p != p ||
      old.model != model ||
      old.view != view ||
      old.item != item ||
      old.overBar != overBar;
}

/// Small pills with a value, kept inside the picture and off the pills drawn before them.
class _Labels {
  _Labels(this.canvas, this.size, this.p);
  final Canvas canvas;
  final Size size;
  final ElioPalette p;
  final _used = <Rect>[];
  final dials = <Rect>[];

  /// A half-round gauge with a needle: empty on the left, the servo's most on the right. Drawn at the
  /// first of [spots] that is clear of [taken], [better] and the dials before it, else at the nearest
  /// free place; without one, [better] may be covered.
  void dial(String name, String value, double share, List<Offset> spots, List<Rect> taken, List<Rect> better) {
    const w = 84.0, h = 58.0, r = 20.0;
    final right = size.width - w - 4, bottom = math.max(44.0, size.height - ArmSimPainter.floor - h);
    Rect place(Offset at) => Rect.fromLTWH(at.dx.clamp(4.0, right), at.dy.clamp(44.0, bottom), w, h);
    final places = [
      for (var y = 44.0; y <= bottom; y += 8)
        for (var x = 4.0; x <= right; x += 8) place(Offset(x, y)),
    ]..sort((a, b) => (a.topLeft - spots.first).distance.compareTo((b.topLeft - spots.first).distance));
    final tries = [...spots.map(place), ...places];
    Rect? clearOf(List<Rect> no) => tries.where((r) => !no.any(r.overlaps)).firstOrNull;
    final rect = clearOf([...taken, ...dials, ...better]) ?? clearOf([...taken, ...dials]) ?? tries.first;
    dials.add(rect);
    _used.add(rect);
    canvas
      ..drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(12)), Paint()..color = p.surface)
      ..drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(12)),
          Paint()
            ..color = p.borderMedium
            ..style = PaintingStyle.stroke);
    final c = Offset(rect.center.dx, rect.top + 26), turn = math.pi * share.clamp(0.0, 1.0);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5;
    final full = Rect.fromCircle(center: c, radius: r);
    final color = share < 0.5 ? p.primary : (share < 0.8 ? ElioTokens.answerYellow : p.error);
    canvas
      ..drawArc(full, math.pi, math.pi, false, arc..color = p.borderMedium)
      ..drawArc(full, math.pi, turn, false, arc..color = color)
      ..drawLine(
          c,
          c - Offset(math.cos(turn), math.sin(turn)) * (r - 1),
          Paint()
            ..color = p.textPrimary
            ..strokeWidth = 2.5
            ..strokeCap = StrokeCap.round)
      ..drawCircle(c, 3, Paint()..color = p.textPrimary);
    for (final (text, y, size, ink) in [(name, 29.0, 10.0, p.textSecondary), (value, 40.0, 12.5, p.textPrimary)]) {
      final t = TextPainter(
        text: TextSpan(text: text, style: ElioTokens.bodySmall.copyWith(color: ink, fontSize: size, fontWeight: FontWeight.w700, height: 1.2)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: w - 6);
      t.paint(canvas, Offset(rect.center.dx - t.width / 2, rect.top + y));
      t.dispose();
    }
  }

  void add(String text, Offset at, Color color) {
    final t = TextPainter(
      text: TextSpan(text: text, style: ElioTokens.bodySmall.copyWith(color: color, fontSize: 13, fontWeight: FontWeight.w700, height: 1.2)),
      textDirection: TextDirection.ltr,
    )..layout();
    final w = t.width + 14, h = t.height + 5;
    // 44 dp at the top and the floor strip belong to the chips and the mass buttons.
    Rect place(double y) => Rect.fromLTWH(at.dx.clamp(4.0, math.max(4.0, size.width - w - 4)),
        y.clamp(44.0, math.max(44.0, size.height - ArmSimPainter.floor - h)), w, h);
    var rect = place(at.dy);
    for (final u in _used) {
      if (rect.overlaps(u)) rect = place(u.top - h - 3);
    }
    _used.add(rect);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(h / 2)), Paint()..color = p.surface);
    t.paint(canvas, rect.topLeft + const Offset(7, 2.5));
    t.dispose();
  }
}

/// One servo horn and the start of its pulse, for the PWM illustration. [scaleUs] is the time the
/// width shows, the same for every row.
class ServoPulsePainter extends CustomPainter {
  ServoPulsePainter({required this.deg, required this.color, required this.p});
  final double deg;
  final Color color;
  final ElioPalette p;
  static const scaleUs = 3000.0;

  @override
  void paint(Canvas canvas, Size size) {
    const c = Offset(28, 26);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(c.dx - 20, c.dy, 40, size.height - c.dy - 1), const Radius.circular(5)),
        Paint()..color = p.borderStrong);
    for (var a = 0; a <= 180; a += 12) {
      canvas.drawCircle(c + Offset(math.cos(_rad(a.toDouble())), -math.sin(_rad(a.toDouble()))) * 24, 1, Paint()..color = p.borderStrong);
    }
    canvas
      ..drawLine(
          c,
          c + Offset(math.cos(_rad(deg)), -math.sin(_rad(deg))) * 21,
          Paint()
            ..color = color
            ..strokeWidth = 4.5
            ..strokeCap = StrokeCap.round)
      ..drawCircle(c, 5, Paint()..color = color);

    const left = 148.0;
    final low = size.height - 7, high = 8.0, w = size.width - left - 4;
    final width = servoPulseUs(deg) / scaleUs * (w - 10);
    canvas.drawPath(
        Path()
          ..moveTo(left, low)
          ..lineTo(left + 10, low)
          ..lineTo(left + 10, high)
          ..lineTo(left + 10 + width, high)
          ..lineTo(left + 10 + width, low)
          ..lineTo(left + w, low),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 2.5);
  }

  @override
  bool shouldRepaint(ServoPulsePainter old) => old.deg != deg || old.color != color || old.p != p;
}

/// The real signal at its true scale: a pulse every 20 ms.
class PulseTrainPainter extends CustomPainter {
  PulseTrainPainter({required this.duty, required this.color}) : periods = 2.15;

  /// Only the start of one pulse, at [ServoPulsePainter]'s scale: the widths can be told apart.
  PulseTrainPainter.zoomed({required double us, required this.color})
      : duty = us / ServoPulsePainter.scaleUs,
        periods = 1;
  final double duty, periods;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final period = size.width / periods, low = size.height - 2, path = Path()..moveTo(0, low);
    for (var i = 0; i < 3; i++) {
      final x = 4 + i * period;
      if (x + period * duty > size.width) break;
      path
        ..lineTo(x, low)
        ..lineTo(x, 2)
        ..lineTo(x + period * duty, 2)
        ..lineTo(x + period * duty, low);
    }
    canvas.drawPath(
        path..lineTo(size.width, low),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(PulseTrainPainter old) => old.duty != duty || old.periods != periods || old.color != color;
}

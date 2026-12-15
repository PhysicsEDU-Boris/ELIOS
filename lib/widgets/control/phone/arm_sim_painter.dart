// The drawings of "Arm physics" (Figma 1076:65932, decision 0246): the arm from the side with the
// vectors of the chosen concept, and the PWM illustration.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../l10n/l10n.dart';
import '../../../services/robot/arm_physics.dart';
import '../../../theme/elio_tokens.dart';

enum PhysicsTopic { weight, torque, kinematics, work, pwm }

String armJointName(ArmJoint j) => switch (j) {
      ArmJoint.shoulder => l10n.armPhysShoulder,
      ArmJoint.elbow => l10n.armPhysElbow,
      ArmJoint.wrist => l10n.armPhysWrist,
    };

double _rad(double deg) => deg * math.pi / 180;

class ArmSimPainter extends CustomPainter {
  ArmSimPainter({required this.physics, required this.home, required this.topic, required this.p});
  final ArmPhysics physics;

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
    final floorY = size.height - floor;
    for (var x = 48.0; x < size.width; x += 48) {
      canvas.drawLine(Offset(x, 0), Offset(x, floorY), line);
    }
    for (var y = floorY - 48; y > 0; y -= 48) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
    canvas.drawRect(Rect.fromLTRB(0, floorY, size.width, size.height), Paint()..color = p.borderSubtle);
    canvas.drawLine(Offset(0, floorY), Offset(size.width, floorY), line..color = p.borderStrong);

    // ~340 mm up from the shoulder and forward fits; further out (the gripper adds 150 mm) zooms out.
    final shoulderY = floorY - _base;
    final originX = size.width * 0.27;
    final s = physics.points[1], load = physics.load;
    final scale = [
      (shoulderY - 16) / math.max(340, load.z - s.z + 30),
      (size.width - originX - 20) / math.max(340, load.x - s.x + 30),
      (originX - 20) / math.max(100, s.x - load.x + 30),
    ].reduce(math.min);
    Offset at(PlanePoint q) => Offset(originX + (q.x - s.x) * scale, shoulderY - (q.z - s.z) * scale);

    if (topic == PhysicsTopic.work) _ghost(canvas, [for (final q in home.points.take(4)) at(q), at(home.load)]);
    final pts = [for (final q in physics.points) at(q)];
    final shoulder = pts[1], elbow = pts[2], wrist = pts[3];
    // The gripper points on past J5, away from the wrist.
    final aim = (pts[4] - pts[3]) / math.max((pts[4] - pts[3]).distance, 1e-6);
    final hand = at(load);
    final jaw = (hand - wrist).distance;
    final centre = at(physics.armCentre);

    final ink = Paint()
      ..color = p.textSecondary
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(shoulder.dx, floorY - _base / 2), width: 54, height: _base),
            const Radius.circular(8)),
        Paint()..color = ink.color);
    for (final (a, b) in [(shoulder, elbow), (elbow, wrist)]) {
      canvas.drawLine(a, b, ink..strokeWidth = 24);
      canvas.drawLine(
          a,
          b,
          Paint()
            ..color = p.surface
            ..strokeWidth = 17
            ..strokeCap = StrokeCap.round);
    }
    // Wrist and the two fingers, closer together the more the gripper is closed.
    canvas.drawLine(wrist, wrist + aim * jaw * 0.55, ink..strokeWidth = 11);
    final side = Offset(-aim.dy, aim.dx);
    final gap = 5 + 9 * ((physics.servo[0] - 60) / 120).clamp(0.0, 1.0);
    final palm = wrist + aim * jaw * 0.55;
    ink.strokeWidth = 4.5;
    for (final d in [-1.0, 1.0]) {
      final knuckle = palm + side * (gap * d);
      canvas
        ..drawLine(palm, knuckle, ink)
        ..drawLine(knuckle, knuckle + aim * jaw * 0.5, ink);
    }
    final joint = Paint()..color = ElioTokens.answerYellow;
    for (final (c, paint) in [(elbow, joint), (wrist, joint), (shoulder, Paint()..color = p.primary)]) {
      canvas
        ..drawCircle(c, 10.5, Paint()..color = ink.color)
        ..drawCircle(c, 7.5, paint);
    }

    final labels = _Labels(canvas, size, p);
    // Every motor's torque on its own dial, next to the joint (advice of a friend of the owner).
    if (topic == PhysicsTopic.torque || topic == PhysicsTopic.kinematics) {
      final taken = [
        Rect.fromLTWH(size.width - 122, 0, 122, 74), // camera picture
        for (final c in [shoulder, elbow, wrist]) Rect.fromCircle(center: c, radius: 11),
        // The waste with its arrow and label.
        if (topic == PhysicsTopic.torque) Rect.fromLTWH(hand.dx - 14, hand.dy - 12, 100, 112),
      ];
      // The arm's weight and the lever: kept clear where there is room.
      final better = [
        if (topic == PhysicsTopic.torque) ...[
          Rect.fromLTWH(centre.dx - 6, centre.dy - 6, 110, 70),
          Rect.fromLTWH(math.min(shoulder.dx, hand.dx), shoulder.dy - 3, (hand.dx - shoulder.dx).abs(), 6),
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
      case PhysicsTopic.weight:
        _item(canvas, hand);
        final tip = _force(canvas, hand, floorY);
        labels
          ..add('m = ${fmtNum(physics.massGrams)} g', hand + const Offset(22, 8), p.tertiaryText)
          ..add('F = ${fmtNum(physics.weightN, 3)} N', tip + const Offset(14, -16), p.errorText);
      case PhysicsTopic.torque:
        _item(canvas, hand);
        final foot = Offset(hand.dx, shoulder.dy);
        _dash(canvas, hand, foot, p.textSecondary);
        // The arm's own weight, drawn at its centre of mass.
        _arrow(canvas, centre, centre + const Offset(0, 62), p.secondaryText);
        canvas.drawCircle(centre, 5, Paint()..color = p.secondaryText);
        final tip = _force(canvas, hand, floorY);
        _line(canvas, shoulder, hand, p.tertiaryText, 3);
        _line(canvas, shoulder, foot, p.primaryText, 4);
        _arc(canvas, shoulder, 30, -50, 60, p.secondaryText);
        labels
          ..add('r', (shoulder + hand) / 2 - const Offset(8, 8), p.tertiaryText)
          ..add(l10n.armPhysArmForce(fmtNum(ArmPhysics.armGrams / 1000 * gravity, 2)), centre + const Offset(10, 30), p.secondaryText)
          ..add('τ', shoulder + const Offset(34, -34), p.secondaryText)
          ..add('r⊥ = ${fmtNum(physics.leverM * 100, 1)} cm', shoulder + const Offset(14, 12), p.primaryText)
          ..add('F = ${fmtNum(physics.weightN, 3)} N', tip + const Offset(14, -16), p.errorText);
      case PhysicsTopic.kinematics:
        _dash(canvas, shoulder, wrist, p.tertiaryText);
        _dash(canvas, shoulder, shoulder + const Offset(130, 0), p.textSecondary);
        final along = (elbow - shoulder) / math.max((elbow - shoulder).distance, 1e-6);
        _dash(canvas, elbow, elbow + along * 52, p.textSecondary);
        _arc(canvas, shoulder, 38, 0, -physics.alpha, p.primaryText);
        _arc(canvas, elbow, 34, -physics.alpha, physics.gamma, p.errorText);
        final ring = Paint()
          ..color = p.tertiaryText
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5;
        canvas.drawCircle(wrist, 16, ring);
        for (final d in const [Offset(1, 0), Offset(-1, 0), Offset(0, 1), Offset(0, -1)]) {
          canvas.drawLine(wrist + d * 12, wrist + d * 22, ring);
        }
        Offset polar(double deg, double r) => Offset(math.cos(_rad(deg)) * r, -math.sin(_rad(deg)) * r);
        labels
          ..add('α', shoulder + polar(physics.alpha / 2, 56) - const Offset(8, 9), p.primaryText)
          ..add('γ', elbow + polar(physics.alpha - physics.gamma / 2, 54) - const Offset(8, 9), p.errorText)
          ..add('L₁ ${fmtNum(ArmPhysics.upperMm, 1)}', (shoulder + elbow) / 2 - const Offset(84, 8), p.textSecondary)
          ..add('L₂ ${fmtNum(ArmPhysics.foreMm, 1)}', (elbow + wrist) / 2 + const Offset(10, 14), p.textSecondary)
          ..add('r ${fmtNum(physics.r, 1)}', (shoulder + wrist) / 2 + const Offset(16, 6), p.tertiaryText);
      case PhysicsTopic.work:
        final from = at(home.load);
        _item(canvas, hand);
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

  void _item(Canvas canvas, Offset hand) => canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(hand.dx - 12, hand.dy - 8, 24, 48), const Radius.circular(8)),
      Paint()..color = ElioTokens.answerBlue.withValues(alpha: 0.75));

  /// The weight, from the item: longer for a heavier item. Returns the arrow's tip.
  Offset _force(Canvas canvas, Offset from, double floorY) {
    final tip = Offset(from.dx, math.min(from.dy + (70 + physics.massGrams * 0.5).clamp(70, 190), floorY + 30));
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

  /// [startDeg] and [sweepDeg] as the canvas turns: clockwise from the right.
  void _arc(Canvas canvas, Offset c, double r, double startDeg, double sweepDeg, Color color) => canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      _rad(startDeg),
      _rad(sweepDeg),
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round);

  @override
  bool shouldRepaint(ArmSimPainter old) =>
      old.physics != physics || old.topic != topic || old.p != p;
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
  PulseTrainPainter({required this.duty, required this.color});
  final double duty;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const periods = 2.15;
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
  bool shouldRepaint(PulseTrainPainter old) => old.duty != duty || old.color != color;
}

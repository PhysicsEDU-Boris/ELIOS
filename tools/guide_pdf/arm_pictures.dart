// The arm at one moment of an example sort (0251), drawn by the app's own painter, for the guide PDF.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:elio/l10n/l10n.dart';
import 'package:elio/services/robot/arm_model.dart';
import 'package:elio/services/robot/arm_physics.dart';
import 'package:elio/services/robot/arm_pose.dart';
import 'package:elio/services/robot/arm_run.dart';
import 'package:elio/services/robot/robot_controller.dart' show Bin;
import 'package:elio/theme/elio_tokens.dart';
import 'package:elio/widgets/control/phone/arm_model_painter.dart';
import 'package:elio/widgets/control/phone/arm_sim_painter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader;

final _model = ArmModel(readArmModel(ByteData.sublistView(File('assets/models/arm/arm.bin').readAsBytesSync())));

/// From the flutter_math_fork package.
Uint8List katexFont(String name) {
  final packages = jsonDecode(File('.dart_tool/package_config.json').readAsStringSync())['packages'] as List;
  final root = packages.firstWhere((p) => p['name'] == 'flutter_math_fork')['rootUri'] as String;
  return File.fromUri(Uri.parse('$root/lib/katex_fonts/fonts/KaTeX_$name.ttf')).readAsBytesSync();
}

Future<void> loadPictureFonts() async {
  final font = FontLoader('Google Sans Flex')
    ..addFont(Future.value(ByteData.sublistView(File('assets/fonts/GoogleSansFlex-Variable.ttf').readAsBytesSync())));
  await font.load();
  // Neither app font has Greek letters; the equations' fonts do.
  await (FontLoader('Guide Symbols')..addFont(Future.value(ByteData.sublistView(katexFont('Main-Bold'))))).load();
  await (FontLoader('Guide Greek')..addFont(Future.value(ByteData.sublistView(katexFont('Math-BoldItalic'))))).load();
}

/// An example sort with the waste's mass.
ArmRun exampleRun(String bin, double grams) => ArmRun.fromReports(
    jsonDecode(File('assets/control/sorts/$bin.json').readAsStringSync()) as List,
    bin: Bin.values.byName(bin),
    massGrams: grams);

/// What the figure shows; [step] is the arm in the room, for the timeline.
enum Figure { weight, torque, angles, work, pwm, step }

/// One idea a picture, with fewer labels than the app's simulator.
Future<Uint8List> armPicture(ArmRun run, double t, Figure figure, {required String lang, required bool dark, Size size = const Size(340, 290)}) async {
  debugSetL10n(Locale(lang)); // ignore: invalid_use_of_visible_for_testing_member
  final p = dark ? ElioTokens.dark : ElioTokens.light;
  final now = run.points[run.indexAt(t)], f = now.f, recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(3);
  canvas.drawRect(Offset.zero & size, Paint()..color = p.surfaceRaised);
  if (figure == Figure.step) {
    ArmSimPainter(physics: f, home: f, topic: PhysicsTopic.weight, p: p, model: _model, view: armCornerView).paint(canvas, size);
  } else {
    _side(canvas, size, p, f, now.servo, figure);
  }
  final image = await recorder.endRecording().toImage((size.width * 3).round(), (size.height * 3).round());
  return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

void _side(Canvas canvas, Size size, ElioPalette p, ArmPhysics f, ServoPose servo, Figure figure) {
  final floorY = size.height - 34, grid = Paint()..color = p.borderSubtle;
  for (var x = 34.0; x < size.width; x += 34) {
    canvas.drawLine(Offset(x, 0), Offset(x, floorY), grid);
  }
  for (var y = floorY - 34; y > 0; y -= 34) {
    canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
  }
  canvas.drawRect(Rect.fromLTRB(0, floorY, size.width, size.height), Paint()..color = p.borderMedium);
  final s = f.points[1], scale = size.height / 400;
  final origin = Offset(size.width * .24, floorY - s.z * scale);
  final cam = ArmCamera(armSideView, scale, origin, [0, -s.x, s.z]);
  Offset at(PlanePoint q) => cam.at(0, -q.x, q.z);
  final shoulder = at(s), elbow = at(f.points[2]), wrist = at(f.points[3]), hand = at(f.load);
  final green = p.primaryText, red = p.errorText, blue = p.tertiaryText;

  void line(Offset a, Offset b, Color c, {double width = 2.5, bool dashed = false}) {
    final paint = Paint()
      ..color = c
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    if (!dashed) return canvas.drawLine(a, b, paint);
    final d = b - a;
    for (var k = 0.0; k < d.distance; k += 8) {
      canvas.drawLine(a + d / d.distance * k, a + d / d.distance * math.min(k + 4, d.distance), paint);
    }
  }

  void arrow(Offset a, Offset b, Color c) {
    line(a, b, c, width: 3.5);
    final u = (b - a) / (b - a).distance, n = Offset(-u.dy, u.dx);
    canvas.drawPath(Path()..addPolygon([b + u * 7, b - u * 4 + n * 6, b - u * 4 - n * 6], true), Paint()..color = c);
  }

  /// [left], [top]: the pill's corner.
  void label(String text, double left, double top, Color c) {
    final painter = TextPainter(
      text: TextSpan(
          text: text,
          style: TextStyle(fontFamily: 'Google Sans Flex', fontFamilyFallback: const ['Guide Symbols', 'Guide Greek'], fontSize: 13, fontWeight: FontWeight.w700, color: c)),
      textDirection: TextDirection.ltr,
    )..layout();
    final box = RRect.fromRectAndRadius(
        Rect.fromLTWH(left.clamp(4, size.width - painter.width - 20), top, painter.width + 16, painter.height + 6), const Radius.circular(12));
    canvas
      ..drawRRect(box, Paint()..color = p.surface)
      ..drawRRect(
          box,
          Paint()
            ..color = p.borderMedium
            ..style = PaintingStyle.stroke);
    painter.paint(canvas, box.outerRect.topLeft + const Offset(8, 3));
  }

  _model.paint(canvas, cam, armToSim(servo), servo[0]);
  if (f.massGrams > 0) {
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: hand + const Offset(0, 8), width: 14, height: 26), const Radius.circular(4)),
        Paint()..color = blue);
  }
  for (final c in [shoulder, elbow, wrist]) {
    canvas
      ..drawCircle(c, 6, Paint()..color = p.surface)
      ..drawCircle(c, 4, Paint()..color = c == shoulder ? p.primary : ElioTokens.answerYellow);
  }
  String cm(double m) => '${fmtNum(m * 100, 1)} cm';
  void weight() {
    arrow(hand + const Offset(0, 8), hand + const Offset(0, 54), red);
    final room = size.width - hand.dx > 116;
    label('F = ${fmtNum(f.weightN, 3)} N', room ? hand.dx + 12 : hand.dx - 34, hand.dy + (room ? 30 : -46), red);
  }

  switch (figure) {
    case Figure.weight:
      weight();
    case Figure.torque:
      final foot = Offset(hand.dx, shoulder.dy);
      line(foot, hand, p.textSecondary, width: 1.5, dashed: true);
      line(shoulder, foot, green, width: 4.5);
      weight();
      label('r = ${cm(f.leverM)}', (shoulder.dx + foot.dx) / 2 - 40, shoulder.dy + 8, green);
    case Figure.angles:
      final far = shoulder + const Offset(80, 0), on = elbow + (elbow - shoulder) / (elbow - shoulder).distance * 44;
      line(shoulder, far, p.textSecondary, width: 1.5, dashed: true);
      line(elbow, on, p.textSecondary, width: 1.5, dashed: true);
      line(shoulder, wrist, blue, width: 2, dashed: true);
      line(shoulder, elbow, green, width: 3);
      line(elbow, wrist, ElioTokens.answerYellow, width: 3);
      void arc(Offset c, Offset a, Offset b, double r, Color col) {
        final from = (a - c).direction, by = (b - c).direction - from;
        canvas.drawArc(
            Rect.fromCircle(center: c, radius: r),
            from,
            by,
            false,
            Paint()
              ..color = col
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3);
      }
      arc(shoulder, far, elbow, 34, green);
      arc(elbow, on, wrist, 26, red);
      label('α = ${fmtNum(f.alpha, 1)}°', shoulder.dx + 40, shoulder.dy - 34, green);
      label('γ = ${fmtNum(f.gamma, 1)}°', elbow.dx + 24, elbow.dy - 44, red);
      label('L₁', shoulder.dx - 42, (shoulder.dy + elbow.dy) / 2 - 40, green);
      label('r', (shoulder.dx + wrist.dx) / 2 + 12, (shoulder.dy + wrist.dy) / 2 - 2, blue);
    case Figure.work:
      final from = at((x: f.load.x, z: ArmPhysics.homeHeightM * 1000)), right = hand.dx + 46;
      line(Offset(hand.dx - 60, from.dy), Offset(right + 14, from.dy), p.textSecondary, width: 1.5, dashed: true);
      line(hand, Offset(right + 14, hand.dy), p.textSecondary, width: 1.5, dashed: true);
      arrow(Offset(right, from.dy), Offset(right, hand.dy + (f.liftM > 0 ? 7 : -7)), f.liftM > 0 ? green : red);
      label('Δh = ${f.liftM > 0 ? '+' : '−'}${cm(f.liftM.abs())}', right + 12, (from.dy + hand.dy) / 2 - 11, f.liftM > 0 ? green : red);
      label('HOME', hand.dx - 112, from.dy - 11, p.textSecondary);
    case Figure.pwm:
      String us(int i) => '${fmtNum(servoPulseUs(servo[i]))} µs';
      label(us(4), shoulder.dx + 12, shoulder.dy - 12, green);
      label(us(3), elbow.dx - 34, elbow.dy - 34, blue);
      label(us(2), wrist.dx + 2, wrist.dy - 36, p.textPrimary);
      label(us(0), hand.dx + 10, hand.dy + 4, red);
    case Figure.step:
  }
}

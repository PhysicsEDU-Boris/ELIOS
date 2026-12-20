// Arm physics (0246): the full-screen view over the phone Control screen.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show PictureRecorder;

import 'package:elio/theme/elio_tokens.dart';
import 'package:elio/services/robot/arm_pose.dart';
import 'package:elio/services/robot/arm_model.dart';
import 'package:elio/widgets/control/phone/arm_model_painter.dart';
import 'package:elio/services/robot/arm_physics.dart';
import 'package:elio/services/robot/arm_run.dart';
import 'package:elio/services/robot/example_sorts.dart';
import 'package:elio/services/robot/robot_controller.dart' show Bin;
import 'package:elio/services/robot/robot_settings.dart';
import 'package:elio/services/robot/waste_picture.dart';
import 'package:elio/l10n/l10n.dart';
import 'package:elio/models/control_session.dart';
import 'package:elio/services/elio_feedback.dart';
import 'package:elio/widgets/control/phone/arm_physics_view.dart';
import 'package:elio/widgets/control/phone/arm_sim_painter.dart';
import 'package:elio/widgets/control/phone/phone_control.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import '../robot/arm_run_test.dart' show b3Reports, sorted;
import 'phone_harness.dart';

const _pngDir = String.fromEnvironment('R3_PNG');
const _size = Size(964, 434), _cutout = EdgeInsets.only(left: 46);

/// Equations are boxes without their fonts, and their sizes are wrong.
Future<void> _loadKatex() async {
  for (final f in jsonDecode(await rootBundle.loadString('FontManifest.json')) as List) {
    if (!(f['family'] as String).contains('KaTeX')) continue;
    final loader = FontLoader(f['family']);
    for (final a in f['fonts'] as List) {
      loader.addFont(rootBundle.load(a['asset']));
    }
    await loader.load();
  }
}

List<String> _pulseRow(WidgetTester t, String id) =>
    [for (final w in t.widgetList<Text>(find.descendant(of: find.byKey(ValueKey('pulse_$id')), matching: find.byType(Text)))) w.data!];

void main() {
  group('dashboard', dashboardTests);
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadFonts();
    await _loadKatex();
    await WastePictures.load();
    ArmModel.loaded = ArmModel(readArmModel(ByteData.sublistView(File('assets/models/arm/arm.bin').readAsBytesSync())));
  });
  setUp(() {
    stubGemma();
    ElioSound.instance.sink = (_, _) {};
  });
  tearDown(() {
    ElioSound.instance.sink = null;
    debugSetL10n(const Locale('en'));
  });

  Finder key(String k) => find.byKey(ValueKey(k));
  Finder inside(String k, String text) => find.descendant(of: key(k), matching: find.text(text));
  Future<void> shot(WidgetTester t, String name) async {
    if (_pngDir.isNotEmpty) await savePng(t, _pngDir, name);
  }

  for (final size in [...phoneSizes, _size]) {
    for (final dark in [false, true]) {
      for (final id in [false, true]) {
        testWidgets('every topic and the arm card fit $size dark=$dark id=$id', (t) async {
          debugSetL10n(Locale(id ? 'id' : 'en'));
          await pumpPhone(t, size,
              tab: ControlTab.arm, physicsOpen: true, dark: dark, padding: size == _size ? _cutout : EdgeInsets.zero, esp32Linked: true);
          final tag = '${size.width.toInt()}_${dark ? 'dark' : 'light'}_${id ? 'id' : 'en'}';
          for (final topic in PhysicsTopic.values) {
            await t.tap(key('physics_tab_${topic.name}'));
            await t.pumpAndSettle();
            expect(t.takeException(), isNull);
            await shot(t, 'phys_${topic.name}_$tag');
          }
          await t.tap(key('physics_arm_tab'));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          for (final k in ['physics_stop', 'physics_status', 'physics_values']) {
            expectOnScreen(t, key(k), size, k);
          }
          await shot(t, 'phys_card_$tag');
        });
      }
    }
  }

  testWidgets('the green tab opens it, the arrow and Back close it', (t) async {
    await pumpPhone(t, _size, tab: ControlTab.arm, padding: _cutout);
    expect(key('arm_physics'), findsNothing);
    await t.tap(key('physics_tab'));
    await t.pumpAndSettle();
    expect(key('arm_physics'), findsOneWidget);
    await t.tap(key('physics_close'));
    await t.pumpAndSettle();
    expect(key('arm_physics'), findsNothing);

    await t.tap(key('physics_tab'));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(key('arm_physics'), findsNothing);
    expect(find.byType(PhoneControlLayout), findsOneWidget, reason: 'Back leaves the physics, not the screen');
  });

  testWidgets('changing the mass changes every result that depends on it', (t) async {
    await pumpPhone(t, _size, tab: ControlTab.arm, physicsOpen: true);
    expect(inside('result_weight', 'F = 0.196 N'), findsOneWidget);
    expect(inside('result_torque', 'τ = 0.352 N·m'), findsOneWidget);
    expect(inside('result_work', 'W = 0.0153 J'), findsOneWidget);
    expect(inside('result_pwm', 't = 1,349 µs'), findsOneWidget);
    String motor(String j) => t
        .widgetList<Text>(find.descendant(of: key('motor_$j'), matching: find.byType(Text)))
        .last
        .data!;
    final before = {for (final j in ['shoulder', 'elbow', 'wrist']) j: motor(j)};
    expect(before['shoulder'], startsWith('0.352 N·m'));
    for (var i = 0; i < 4; i++) {
      await t.tap(key('mass_more'));
      await t.pump();
    }
    expect(inside('result_weight', 'F = 0.392 N'), findsOneWidget);
    expect(inside('result_torque', 'τ = 0.390 N·m'), findsOneWidget);
    for (final j in before.keys) {
      expect(motor(j), isNot(before[j]), reason: j);
    }
    expect(inside('result_pwm', 't = 1,349 µs'), findsOneWidget, reason: 'the angle does not depend on the mass');
  });

  testWidgets('PWM shows all five servos, with the calibration in the pulse', (t) async {
    List<String> row(String id) => _pulseRow(t, id);
    await pumpPhone(t, _size, tab: ControlTab.arm, physicsOpen: true);
    expect(row('shoulder'), ['Shoulder', '76.4°', '1,349 µs']);
    expect(row('elbow'), ['Elbow', '75.9°', '1,344 µs']);
    expect(row('pitch'), ['Wrist pitch', '179.8°', '2,497 µs']);
    expect(row('yaw'), ['Wrist yaw', '90.0°', '1,500 µs']);
    expect(row('gripper'), ['Gripper', '75.0°', '1,333 µs']);

    await t.tap(key('physics_tab_pwm'));
    await t.pumpAndSettle();
    await t.ensureVisible(key('pulse_gripper'));
    await t.pumpAndSettle();
    await shot(t, 'pwm_rows');
    await t.tap(key('physics_arm_tab'));
    await t.pumpAndSettle();
    expect(inside('physics_values', '1,344 µs'), findsOneWidget, reason: 'the pulses stay beside the sliders');
    await shot(t, 'pwm_card');
  });

  testWidgets('the pulses follow the trim, and after STOP say they may be off', (t) async {
    List<String> row(String id) => _pulseRow(t, id);
    await pumpPhone(t, const Size(800, 360),
        tab: ControlTab.arm, physicsOpen: true, armSource: ArmSimSource.unknown, settings: const RobotSettings(trims: [0, 0, 15, 0, 0]));
    expect(row('elbow'), ['Elbow', '90.9°', '1,510 µs'], reason: 'Arm B +15');
    expect(row('shoulder'), ['Shoulder', '76.4°', '1,349 µs']);
    expect(find.text(l10n.armPhysPwmUnknown), findsOneWidget, reason: 'after STOP there may be no pulse');
    expect(t.takeException(), isNull);
  });

  testWidgets("the mass starts at Gemini's value and says so until it is changed by hand", (t) async {
    await pumpPhone(t, _size, tab: ControlTab.arm, physicsOpen: true, weighed: ('Plastic bottle', 23));
    expect(find.text('23 g'), findsOneWidget);
    expect(find.text(l10n.armPhysMassAi), findsOneWidget);
    expect(inside('result_weight', 'Gemini recognised Plastic bottle and gave its mass: 23 g.'), findsOneWidget);
    await t.tap(key('mass_more'));
    await t.pump();
    expect(find.text('28 g'), findsOneWidget);
    expect(find.text(l10n.armPhysMassAi), findsNothing);
  });

  testWidgets('the gripper holds a drawing of the scanned kind of waste', (t) async {
    ArmSimPainter painter() => t.widget<CustomPaint>(key('arm_sim')).painter! as ArmSimPainter;
    for (final (item, picture) in [
      ('Botol plastik PET', WastePicture.plasticBottle),
      ('Kaleng minuman', WastePicture.can),
      ('Kulit pisang', WastePicture.bananaPeel),
      ('Spons cuci', null),
    ]) {
      await pumpPhone(t, _size, tab: ControlTab.arm, physicsOpen: true, weighed: (item, 23));
      expect(painter().item, picture == null ? isNull : same(WastePictures.loaded[picture]), reason: item);
      await shot(t, 'held_${picture?.name ?? 'other'}');
      await t.pumpWidget(const SizedBox());
    }
  });

  test('the scan names find their drawing, Indonesian and English', () {
    for (final (name, picture) in [
      ('Botol kaca', WastePicture.glassBottle),
      ('glass bottle', WastePicture.glassBottle),
      ('Plastic bottle with cap', WastePicture.plasticBottle),
      ('Baterai ponsel', WastePicture.battery),
      ('Daun pisang', WastePicture.dryLeaf),
      ('Paper cup', WastePicture.cup),
      ('Kardus', WastePicture.cardboard),
      ('Kertas', WastePicture.paper),
      ('smartphone', WastePicture.phone),
      ('Tutup botol', null),
      ('phone charger', null),
      ('Kantong kertas', null),
      ('Karton minuman berlapis', null),
      ('Plastik', null),
      (null, null),
    ]) {
      expect(WastePicture.of(name), picture, reason: name);
    }
  });

  test('the torque dials never cover each other, a joint, the waste or the camera, in any pose', () {
    for (final size in const [Size(371, 338), Size(470, 412)]) {
      for (final topic in [PhysicsTopic.torque, PhysicsTopic.kinematics]) {
        for (var a = 40.0; a <= 140; a += 20) {
          for (var b = 0.0; b <= 180; b += 20) {
            for (var w = 0.0; w <= 180; w += 45) {
              final painter = ArmSimPainter(
                  physics: ArmPhysics([75, 90, w, b, a, 90], massGrams: 20),
                  home: ArmPhysics(armHome, massGrams: 0),
                  topic: topic,
                  p: ElioTokens.light);
              painter.paint(Canvas(PictureRecorder()), size);
              expect(painter.dials, hasLength(3));
              for (final (i, d) in painter.dials.indexed) {
                final others = [...painter.dialsAvoid, ...painter.dials.skip(i + 1)];
                expect(others.where(d.overlaps), isEmpty, reason: '$size $topic Arm A $a, Arm B $b, pitch $w, dial $i');
                expect((Offset.zero & size).contains(d.bottomRight), isTrue);
              }
            }
          }
        }
      }
    }
  });

  testWidgets('a drag turns the arm, the button goes to the corner and back to the side', (t) async {
    await pumpPhone(t, _size, tab: ControlTab.arm, physicsOpen: true, padding: _cutout);
    ArmSimPainter painter() => t.widget<CustomPaint>(key('arm_sim')).painter! as ArmSimPainter;
    expect(painter().model, isNotNull);
    expect(painter().view, armSideView);
    await t.drag(key('arm_sim'), const Offset(-80, 40));
    await t.pump();
    expect(painter().view.turn, greaterThan(20));
    expect(painter().view.tilt, greaterThan(5));
    await t.tap(key('physics_view'));
    await t.pump();
    expect(painter().view, armSideView);
    await t.tap(key('physics_view'));
    await t.pump();
    expect(painter().view, armCornerView);
    for (final topic in PhysicsTopic.values) {
      await t.tap(key('physics_tab_${topic.name}'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await shot(t, 'phys3d_${topic.name}');
    }
    await t.drag(key('arm_sim'), const Offset(0, -900));
    await t.pump();
    expect(painter().view.tilt, 0, reason: 'never from below the floor');
  });

  test('the 3D arm loads from the app bundle', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final kept = ArmModel.loaded;
    ArmModel.loaded = null;
    addTearDown(() => ArmModel.loaded = kept);
    expect((await ArmModel.load()).parts, hasLength(11));
  });

  testWidgets('STOP and the view button do not cover each other', (t) async {
    await pumpPhone(t, const Size(800, 360), tab: ControlTab.arm, physicsOpen: true, armSource: ArmSimSource.moving);
    final view = t.getRect(key('physics_view'));
    expect(view.overlaps(t.getRect(key('physics_sim_stop'))), isFalse);
    expect(view.overlaps(t.getRect(key('mass_source'))), isFalse);
  });

  testWidgets('scrolling the explanation moves the tab and the drawing along', (t) async {
    await pumpPhone(t, _size, tab: ControlTab.arm, physicsOpen: true);
    PhysicsTopic topic() => (t.widget<CustomPaint>(key('arm_sim')).painter! as ArmSimPainter).topic;
    expect(topic(), PhysicsTopic.weight);
    await t.drag(key('physics_scroll'), const Offset(0, -330));
    await t.pumpAndSettle();
    expect(topic(), PhysicsTopic.torque);
    await t.drag(key('physics_scroll'), const Offset(0, -5000));
    await t.pumpAndSettle();
    expect(topic(), PhysicsTopic.pwm);
  });

  testWidgets('the arm card is hidden until its tab is tapped, then its keys work', (t) async {
    await pumpPhone(t, _size, tab: ControlTab.arm, physicsOpen: true, padding: _cutout);
    Rect card() => t.getRect(key('physics_arm_card'));
    expect(card().right, lessThanOrEqualTo(0));
    await t.tap(key('physics_arm_tab'));
    await t.pumpAndSettle();
    expect(card().left, 0);
    Finder inCard(Finder f) => find.descendant(of: key('physics_arm_card'), matching: f);
    await t.tap(inCard(find.text(l10n.ctlPickUp)));
    await t.tap(inCard(find.text(l10n.ctlRelease)));
    await t.tap(inCard(find.text(l10n.ctlSettings)));
    expect(taps.keys, containsAll(['pick up', 'release', 'advanced']));
    expect(inCard(key('base_knob')), findsOneWidget);
    await t.tap(key('physics_arm_tab'));
    await t.pumpAndSettle();
    expect(card().right, lessThanOrEqualTo(0));
  });

  group('STOP', () {
    testWidgets('shows on the simulator while the arm moves, and stops the robot', (t) async {
      final rig = await pumpPhone(t, _size, tab: ControlTab.arm, physicsOpen: true, armSource: ArmSimSource.moving);
      expectOnScreen(t, key('physics_sim_stop'), _size, 'STOP');
      await t.tap(key('physics_sim_stop'));
      await t.pump();
      expect(rig.gate.stopped, isTrue);
      expect(key('physics_sim_go'), findsOneWidget);
      await t.pump(const Duration(seconds: 1));
    });

    testWidgets('shows when the arm position is unknown', (t) async {
      await pumpPhone(t, _size, tab: ControlTab.arm, physicsOpen: true, armSource: ArmSimSource.unknown);
      expect(key('physics_sim_stop'), findsOneWidget);
      expect(find.text(l10n.armPhysUnknown), findsOneWidget);
    });

    testWidgets('does not show while the arm rests', (t) async {
      await pumpPhone(t, _size, tab: ControlTab.arm, physicsOpen: true);
      expect(key('physics_sim_stop'), findsNothing);
    });
  });

  testWidgets('offline says it is a simulation', (t) async {
    await pumpPhone(t, _size, tab: ControlTab.arm, physicsOpen: true, link: ControlLink.disconnected);
    expect(find.text(l10n.armPhysSimOnly), findsOneWidget);
    expect(find.text(l10n.armPhysCameraOff), findsOneWidget);
    await shot(t, 'phys_offline');
  });
}

/// The Dashboard (0247).
void dashboardTests() {
  Finder key(String k) => find.byKey(ValueKey(k));
  Future<void> shot(WidgetTester t, String name) async {
    if (_pngDir.isNotEmpty) await savePng(t, _pngDir, name);
  }

  ArmSimPainter painter(WidgetTester t) => t.widget<CustomPaint>(key('arm_sim')).painter! as ArmSimPainter;
  String value(WidgetTester t, String m) => t.widget<Text>(key('dash_value_$m')).data!;
  Future<void> tap(WidgetTester t, String k) async {
    await t.tap(key(k));
    await t.pump(const Duration(milliseconds: 50));
  }

  for (final size in [...phoneSizes, _size]) {
    for (final dark in [false, true]) {
      for (final id in [false, true]) {
        testWidgets('dashboard, every graph and the replay fit $size dark=$dark id=$id', (t) async {
          debugSetL10n(Locale(id ? 'id' : 'en'));
          await pumpPhone(t, size,
              tab: ControlTab.arm, physicsOpen: true, dark: dark, padding: size == _size ? _cutout : EdgeInsets.zero, track: sorted());
          final tag = '${size.width.toInt()}_${dark ? 'dark' : 'light'}_${id ? 'id' : 'en'}';
          await tap(t, 'physics_dashboard');
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          await shot(t, 'dash_$tag');
          await tap(t, 'dash_replay');
          await tap(t, 'replay_play'); // pause
          for (var i = 0; i < 3; i++) {
            await tap(t, 'replay_next');
          }
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          for (final k in ['replay_start', 'replay_play', 'replay_close', 'dash_pwm']) {
            expectOnScreen(t, key(k), size, k);
          }
          await shot(t, 'dash_replay_$tag');
          for (final topic in PhysicsTopic.values) {
            await tap(t, 'physics_tab_${topic.name}');
            await t.pumpAndSettle();
            expect(t.takeException(), isNull, reason: topic.name);
            expect(key('dash_detail_${topic.name}'), findsOneWidget);
            await shot(t, 'dash_${topic.name}_$tag');
          }
        });
      }
    }
  }

  testWidgets('the replay moves the arm and every number together, then ends at the end', (t) async {
    final track = sorted();
    await pumpPhone(t, _size, tab: ControlTab.arm, physicsOpen: true, track: track);
    await tap(t, 'physics_dashboard');
    await t.tap(key('dash_replay'));
    await t.pump();
    for (var i = 0; i < 100; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(l10n.dashReplaying), findsOneWidget);
    final run = track.run!, at = run.points[run.indexAt(10)];
    expect(painter(t).physics.servo[3], closeTo(at.servo[3], 1.5), reason: 'the drawn arm is where it was at 10 s');
    // the arm is rising here: the replay may be one report (0.1 s) away from 10 s
    double shown(String m) => double.parse(value(t, m).split(' ').first);
    expect(shown('potential'), closeTo(at.potentialMj, 0.6));
    expect(shown('torque'), closeTo(at.torqueNm[0], 0.01));
    expect(painter(t).physics.massGrams, 23);

    for (var i = 0; i < 7; i++) {
      await tap(t, 'replay_next');
    }
    expect(value(t, 'weight'), '0.000 N');
    expect(painter(t).physics.massGrams, 0, reason: 'nothing hangs on the gripper after the release');
    expect(key('step_text_turnBack_null'), findsOneWidget);
    for (var i = 0; i < 400; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget, reason: 'stopped at the end');
    await tap(t, 'replay_close');
    expect(find.text(l10n.dashReplaying), findsNothing);
  });

  testWidgets('a graph opens in the same panel; a servo is picked in it; Explanation goes to its topic', (t) async {
    final track = sorted();
    await pumpPhone(t, _size, tab: ControlTab.arm, physicsOpen: true, track: track);
    await tap(t, 'physics_dashboard');
    await tap(t, 'dash_pwm');
    expect(key('dash_detail_pwm'), findsOneWidget);
    await t.tapAt(t.getRect(key('dash_chart_pwm')).center);
    await t.pump();
    expect(find.text(l10n.dashReplaying), findsOneWidget, reason: 'a tap on the graph shows that moment');
    await tap(t, 'dash_line_2');
    expect(find.text(l10n.dashServoTitle(l10n.armPhysPitch)), findsOneWidget);
    await tap(t, 'dash_mini_weight');
    expect(key('dash_detail_weight'), findsOneWidget);
    expect(find.text('23 g'), findsWidgets);
    await t.ensureVisible(key('dash_mass_more'));
    await tap(t, 'dash_mass_more');
    expect(track.run!.massGrams, 28);
    await tap(t, 'physics_explain');
    await t.pumpAndSettle();
    expect(painter(t).topic, PhysicsTopic.weight);
    expect(key('physics_scroll'), findsOneWidget);
  });

  testWidgets('the drawn arm follows the robot reports, not the goal of the move', (t) async {
    final track = ArmTrack();
    await pumpPhone(t, _size, tab: ControlTab.arm, physicsOpen: true, armSource: ArmSimSource.moving, track: track);
    const here = [75.0, 90.0, 60.0, 140.0, 80.0, 100.0];
    track.onMessage({'event': 'arm_pose', 't': 1.0, 'servo': here});
    await t.pump();
    await t.pump(const Duration(milliseconds: 150));
    expect(painter(t).physics.servo, here);
  });

  testWidgets('a new sort ends the replay and keeps STOP on the dashboard', (t) async {
    final track = sorted();
    await pumpPhone(t, _size, tab: ControlTab.arm, physicsOpen: true, armSource: ArmSimSource.moving, track: track);
    await tap(t, 'physics_dashboard');
    expect(key('physics_sim_stop'), findsOneWidget);
    await tap(t, 'dash_replay');
    expectOnScreen(t, key('physics_sim_stop'), _size, 'STOP beside the replay');
    track.begin(bin: Bin.b3, massGrams: 10);
    await t.pump();
    expect(find.text(l10n.dashReplaying), findsNothing);
    expect(find.text(l10n.dashWaiting), findsOneWidget);
    b3Reports().take(150).forEach(track.onMessage);
    await t.pump();
    expect(find.text(l10n.dashPhaseBin), findsOneWidget);
    expect(value(t, 'weight'), '0.098 N');
    await t.pumpAndSettle();
    await shot(t, 'dash_live');
    final rig = key('physics_sim_stop');
    await t.tap(rig);
    await t.pump(const Duration(seconds: 1));
    expect(key('physics_sim_go'), findsOneWidget);
  });

  /// The file is read for real, outside the test's fake clock.
  Future<void> pick(WidgetTester t, String example) async {
    await t.ensureVisible(key('example_$example'));
    await t.runAsync(() async {
      await t.tap(key('example_$example'));
      await Future<void>.delayed(const Duration(milliseconds: 60));
    });
    await t.pump();
  }

  for (final size in [...phoneSizes, _size]) {
    for (final dark in [false, true]) {
      for (final id in [false, true]) {
        testWidgets('the examples and their step card fit $size dark=$dark id=$id', (t) async {
          debugSetL10n(Locale(id ? 'id' : 'en'));
          await pumpPhone(t, size,
              tab: ControlTab.arm, physicsOpen: true, dark: dark, link: ControlLink.disconnected, padding: size == _size ? _cutout : EdgeInsets.zero);
          final tag = '${size.width.toInt()}_${dark ? 'dark' : 'light'}_${id ? 'id' : 'en'}';
          await tap(t, 'physics_dashboard');
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          await shot(t, 'ex_choose_$tag');
          for (final e in ExampleSort.values) {
            await pick(t, e.name);
            await tap(t, 'replay_play');
            await tap(t, 'step_next');
            await t.pumpAndSettle();
            expect(t.takeException(), isNull, reason: e.name);
            for (final k in ['step_next', 'replay_play', 'replay_close']) {
              expectOnScreen(t, key(k), size, k);
            }
            await shot(t, 'ex_${e.name}_$tag');
            if (e == ExampleSort.values.last) {
              await tap(t, 'physics_dashboard');
              await t.pumpAndSettle();
              expect(t.takeException(), isNull);
              await shot(t, 'ex_all_$tag');
            }
            await tap(t, 'replay_close');
          }
        });
      }
    }
  }

  for (final (size, id) in [for (final s in phoneSizes.where((s) => s.width >= 900)) for (final id in [false, true]) (s, id)]) {
    testWidgets('no step text is cut off on $size id=$id', (t) async {
      debugSetL10n(Locale(id ? 'id' : 'en'));
      await pumpPhone(t, size, tab: ControlTab.arm, physicsOpen: true, link: ControlLink.disconnected);
      await tap(t, 'physics_dashboard');
      await pick(t, 'leaf');
      await tap(t, 'replay_play');
      for (final step in RunStep.values) {
        if (step != RunStep.raise) await tap(t, 'step_next');
        for (final tab in ['dashboard', for (final p in PhysicsTopic.values) 'tab_${p.name}']) {
          await tap(t, 'physics_$tab');
          final text = t.state<ScrollableState>(find.descendant(of: key('step_card'), matching: find.byType(Scrollable)));
          expect(text.position.maxScrollExtent, 0, reason: '${step.name} $tab');
        }
      }
    });
  }

  testWidgets('an example plays without a robot, opens its own graph and goes back to the five', (t) async {
    await pumpPhone(t, _size, tab: ControlTab.arm, physicsOpen: true, link: ControlLink.disconnected);
    await tap(t, 'physics_dashboard');
    await pick(t, 'glass');
    expect(find.text(l10n.exPlaying), findsOneWidget, reason: 'never passed off as the robot');
    expect(key('dash_detail_torque'), findsOneWidget);
    expect(painter(t).physics.massGrams, 120);
    expect(key('step_text_raise_torque'), findsOneWidget);
    await tap(t, 'step_next');
    expect(key('step_text_turn_torque'), findsOneWidget);
    await tap(t, 'physics_tab_pwm');
    expect(key('step_text_turn_pwm'), findsOneWidget, reason: 'the card explains the open graph');
    for (var i = 0; i < 3; i++) {
      await tap(t, 'step_next');
    }
    expect(key('step_text_turnBack_pwm'), findsOneWidget);
    expect(painter(t).physics.massGrams, 0);
    await tap(t, 'step_prev');
    expect(key('step_text_release_pwm'), findsOneWidget);
    await tap(t, 'replay_close');
    expect(key('dash_examples_list'), findsOneWidget);
    expect(find.text(l10n.exPlaying), findsNothing);
  });

  testWidgets('a mass changed in an example leaves the robot sort alone; a new sort ends the example', (t) async {
    final track = sorted();
    await pumpPhone(t, _size, tab: ControlTab.arm, physicsOpen: true, track: track);
    await tap(t, 'physics_dashboard');
    expect(key('dash_all'), findsOneWidget, reason: 'a real sort comes first');
    await tap(t, 'dash_examples');
    await pick(t, 'leaf');
    await t.ensureVisible(key('dash_mass_more'));
    await tap(t, 'dash_mass_more');
    expect(painter(t).physics.massGrams, 8);
    expect(track.run!.massGrams, 23);
    track.begin(bin: Bin.b3, massGrams: 10);
    await t.pump();
    b3Reports().take(150).forEach(track.onMessage);
    await t.pump();
    expect(find.text(l10n.exPlaying), findsNothing);
    expect(find.text(l10n.dashPhaseBin), findsOneWidget);
  });

  testWidgets('without a recording the dashboard offers the examples, and each graph shows the arm now', (t) async {
    await pumpPhone(t, _size, tab: ControlTab.arm, physicsOpen: true);
    await tap(t, 'physics_dashboard');
    expect(key('dash_examples_list'), findsOneWidget);
    for (final topic in PhysicsTopic.values) {
      await tap(t, 'physics_tab_${topic.name}');
      expect(t.takeException(), isNull);
      expect(find.text(l10n.dashNoRun), findsWidgets);
      if (topic == PhysicsTopic.weight) expect(value(t, 'weight'), '0.196 N', reason: 'the arm as it stands now');
    }
  });
}

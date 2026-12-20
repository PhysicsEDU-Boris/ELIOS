// R3 phone Control: layout states at 3 phone sizes in light and dark, and the
// gate rules (GO sends nothing, offline sends nothing). Decision 0174.
import 'dart:typed_data';

import 'package:elio/models/control_session.dart';
import 'package:elio/l10n/l10n.dart';
import 'package:elio/providers/waste_quiz_provider.dart';
import 'package:elio/widgets/waste_quiz_popup.dart' show EliosAiBadge;
import 'package:elio/widgets/control/phone/phone_control.dart';
import 'package:elio/widgets/control/r2_controls.dart' show ControlFader;
import 'package:elio/widgets/control/sort_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image/image.dart' as img;

import 'phone_harness.dart';

const _pngDir = String.fromEnvironment('R3_PNG');

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadFonts(); // real glyph widths, not the test font's boxes
  });
  setUp(stubGemma);

  Future<void> shot(WidgetTester t, String name, Size s, bool dark) async {
    if (_pngDir.isEmpty) return;
    await savePng(
      t,
      _pngDir,
      '${name}_${s.width.toInt()}x${s.height.toInt()}_${dark ? 'dark' : 'light'}',
    );
  }

  /// STOP (or GO in its place) is on screen and not dimmed.
  void expectStopReachable(WidgetTester t, Size s) {
    expect(find.byKey(const ValueKey('phone_stop')), findsOneWidget);
    expectOnScreen(t, find.byKey(const ValueKey('phone_stop')), s, 'STOP');
  }

  for (final size in phoneSizes) {
    for (final linked in [null, true, false]) {
      testWidgets('ARM card ESP32 chip (0240) linked=$linked $size', (t) async {
        final chip = find.byKey(const ValueKey('esp32_chip'));
        await pumpPhone(t, size, esp32Linked: linked, tab: ControlTab.arm);
        expect(t.takeException(), isNull);
        if (linked == null) {
          expect(chip, findsNothing, reason: 'unknown (older firmware): no chip');
          return;
        }
        final text = linked ? l10n.ctlEsp32On : l10n.ctlEsp32Off;
        expect(find.descendant(of: chip, matching: find.text(text)), findsOneWidget);
        expectOnScreen(t, chip, size, 'ESP32 chip');
      });
    }
  }

  for (final size in phoneSizes) {
    for (final dark in [false, true]) {
      testWidgets('Indonesian arm captions fit $size dark=$dark', (t) async {
        debugSetL10n(const Locale('id'));
        addTearDown(() => debugSetL10n(const Locale('en')));
        await pumpPhone(t, size, dark: dark, tab: ControlTab.arm);
        expect(t.takeException(), isNull);
        for (final label in [l10n.ctlHeight, l10n.ctlReach, l10n.ctlYaw, l10n.ctlPitch]) {
          final paragraph = t.renderObject<RenderParagraph>(find.text(label));
          expect(paragraph.didExceedMaxLines, isFalse, reason: label);
        }
        expectStopReachable(t, size);
      });
    }
  }

  for (final size in phoneSizes) {
    for (final tab in ControlTab.values) {
      for (final lang in ['id', 'en']) {
        testWidgets('LOCK and SCAN sit under the video and start a sort: ${tab.name} $lang $size', (t) async {
          debugSetL10n(Locale(lang));
          addTearDown(() => debugSetL10n(const Locale('en')));
          Offset? free;
          for (final state in ['free', 'locking', 'locked']) {
            await t.pumpWidget(const SizedBox()); // a fresh screen per state
            await pumpPhone(t, size, tab: tab, locking: state == 'locking', locked: state == 'locked');
            expect(t.takeException(), isNull);
            final video = t.getRect(find.byKey(const ValueKey('phone_video')));
            for (final k in ['phone_lock', 'phone_scan']) {
              final f = find.byKey(ValueKey(k));
              expectOnScreen(t, f, size, k);
              expectTappable(t, f, k);
              final r = t.getRect(f);
              expect(r.top, greaterThan(video.bottom));
              expect(r.left >= video.left && r.right <= video.right, isTrue, reason: '$k is under the video');
              expect(r.width, greaterThan(34), reason: '$k is big enough for a thumb');
            }
            // the keys stay under the thumb while LOCK works
            free ??= t.getCenter(find.byKey(const ValueKey('phone_scan')));
            expect(t.getCenter(find.byKey(const ValueKey('phone_scan'))), free);
            if (_pngDir.isNotEmpty) {
              await savePng(t, _pngDir, 'bar_${tab.name}_${state}_${lang}_${size.width.toInt()}');
            }
          }
          await t.tap(find.byKey(const ValueKey('phone_lock')));
          await t.tap(find.byKey(const ValueKey('phone_scan')));
          expect((taps['lock'], taps['scan']), (1, 1));
        });
      }
    }
  }

  for (final size in phoneSizes) {
    for (final dark in [false, true]) {
      final tag =
          '${size.width.toInt()}x${size.height.toInt()} ${dark ? 'dark' : 'light'}';

      testWidgets('driving $tag', (t) async {
        await pumpPhone(t, size, dark: dark);
        expect(t.takeException(), isNull);
        expectStopReachable(t, size);
        expect(find.text('Resume driving'), findsNothing);
        expect(find.text('Continue'), findsNothing);
        await shot(t, 'driving', size, dark);
      });

      testWidgets('arm tab $tag', (t) async {
        await pumpPhone(t, size, dark: dark, tab: ControlTab.arm, esp32Linked: true);
        expect(t.takeException(), isNull);
        expectStopReachable(t, size);
        expectOnScreen(t, find.byKey(const ValueKey('physics_tab')), size, 'physics tab');
        await shot(t, 'arm', size, dark);
      });

      testWidgets('direction buttons $tag', (t) async {
        await pumpPhone(t, size, dark: dark, dpad: true, approaching: true);
        expect(t.takeException(), isNull);
        await shot(t, 'dpad', size, dark);
      });

      testWidgets('offline $tag', (t) async {
        await pumpPhone(
          t,
          size,
          dark: dark,
          link: ControlLink.disconnected,
          stopped: true,
        );
        expect(t.takeException(), isNull);
        expectStopReachable(t, size); // STOP, never GO, with no link
        expect(find.text('Robot offline'), findsOneWidget);
        expect(find.byKey(const ValueKey('phone_connect')), findsOneWidget);
        await shot(t, 'offline', size, dark);
      });

      testWidgets('waiting $tag', (t) async {
        await pumpPhone(t, size, dark: dark, link: ControlLink.waiting);
        expect(t.takeException(), isNull);
        expectStopReachable(t, size);
        await shot(t, 'waiting', size, dark);
      });

      testWidgets('stopped shows GO $tag', (t) async {
        await pumpPhone(t, size, dark: dark, stopped: true);
        expect(t.takeException(), isNull);
        expect(find.byKey(const ValueKey('phone_go')), findsOneWidget);
        expect(find.byKey(const ValueKey('phone_stop')), findsNothing);
        expect(find.text('Robot stopped'), findsOneWidget);
        expectOnScreen(t, find.byKey(const ValueKey('phone_go')), size, 'GO');
        await shot(t, 'stopped', size, dark);
      });

      testWidgets('skeleton $tag', (t) async {
        await pumpPhone(t, size, dark: dark, skeleton: true);
        expect(t.takeException(), isNull);
        expectStopReachable(t, size);
        await shot(t, 'skeleton', size, dark);
      });

      // Every quiz popup state: no overflow, and the compact STOP is in the header (or the skeleton).
      final popups = <String, WasteQuizUiState>{
        'quiz_question': openQuiz,
        'quiz_loading': loading(),
        'quiz_identifying': loading(identifying: true),
        'quiz_skeleton': skeletonQuiz,
        'quiz_essay_input': essayInput(),
        'quiz_right': explaining(right: true),
        'quiz_wrong': explaining(right: false),
        'quiz_wrong_no_why': explaining(right: false, why: false),
        'quiz_essay': explainingEssay(),
        'quiz_essay_pending': explainingEssay(pending: true),
        'quiz_long_text': explaining(right: true, long: true),
      };
      for (final e in popups.entries) {
        testWidgets('${e.key} $tag', (t) async {
          await pumpPhone(t, size, dark: dark, quiz: e.value);
          await t.pump(const Duration(milliseconds: 50));
          expect(t.takeException(), isNull);
          expectTappable(t, find.byKey(const ValueKey('quiz_stop')), 'compact STOP');
          await shot(t, e.key, size, dark);
        });
      }

      for (final step in [0, 2, 4]) {
        testWidgets('guide step ${step + 1} $tag', (t) async {
          await pumpPhone(t, size, dark: dark, guideStep: step);
          await t.pump(const Duration(milliseconds: 100));
          expect(t.takeException(), isNull);
          expect(
            find.byKey(ValueKey('guide_step_${step + 1}')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('guide_stop')),
            findsOneWidget,
          );
          if (step < 4) {
            await t.tap(find.byKey(const ValueKey('guide_stop')));
            expect(taps['stop'], 1, reason: 'the card must not cover STOP');
            await t.pump();
            final card = t.getRect(find.byKey(ValueKey('guide_step_${step + 1}')));
            expect(card.bottom, lessThanOrEqualTo(size.height));
          }
          await shot(t, 'guide${step + 1}', size, dark);
          await t.pump(const Duration(seconds: 1)); // STOP's repeats
        });
      }
    }
  }

  group('gate rules', () {
    const size = Size(915, 412);

    testWidgets('GO clears STOPPED and sends no motion command', (t) async {
      final rig = await pumpPhone(t, size, stopped: true);
      await t.tap(find.byKey(const ValueKey('phone_go')));
      await t.pump();
      expect(rig.gate.stopped, isFalse);
      expect(taps['go'], 1);
      expect(
        rig.robot.commands.where(
          (c) => c.startsWith('motor') || c.startsWith('servo') || c == 'DRIVE',
        ),
        isEmpty,
      );
      expect(
        find.byKey(const ValueKey('phone_stop')),
        findsOneWidget,
      ); // back to STOP
    });

    testWidgets('STOP then GO then STOP', (t) async {
      final rig = await pumpPhone(t, size);
      await t.tap(find.byKey(const ValueKey('phone_stop')));
      await t.pump();
      expect(rig.gate.stopped, isTrue);
      await t.tap(find.byKey(const ValueKey('phone_go')));
      await t.pump();
      expect(rig.gate.stopped, isFalse);
      await t.tap(find.byKey(const ValueKey('phone_stop')));
      await t.pump();
      expect(rig.gate.stopped, isTrue);
      await t.pump(const Duration(seconds: 1)); // the stop repeats
    });

    testWidgets('offline: controls press and send zero commands', (t) async {
      final rig = await pumpPhone(t, size, link: ControlLink.disconnected);
      await t.tap(find.byKey(const ValueKey('toggle_Voice')));
      await t.drag(
        find.byKey(const ValueKey('joystick_knob')),
        const Offset(0, -60),
      );
      await t.tap(find.byKey(const ValueKey('spin_left')));
      await t.tap(find.byKey(const ValueKey('tab_arm')));
      await t.pump();
      await t.tap(find.text('PICK UP'));
      await t.tap(find.text('RELEASE'));
      await t.drag(find.byKey(const ValueKey('base_knob')), const Offset(60, 0));
      await t.pump();
      expect(rig.robot.sent, isEmpty);
    });

    testWidgets(
      'joystick still works while STOPPED, and the gate drops the command',
      (t) async {
        final rig = await pumpPhone(t, size, stopped: true);
        final before = rig.gate.blocked;
        final g = await t.startGesture(
          t.getCenter(find.byKey(const ValueKey('joystick_knob'))),
        );
        await g.moveBy(const Offset(0, -50));
        await t.pump(const Duration(milliseconds: 500));
        expect(taps['drive'], 1); // the joystick took the touch
        expect(rig.gate.blocked, before); // the joystick's own lock (0231): nothing reached the gate
        await g.up();
        await t.pump(const Duration(milliseconds: 300));
        expect(
          rig.robot.commands.where(
            (c) => c.startsWith('motor') && c != 'motor 0,0',
          ),
          isEmpty,
        );
      },
    );

    testWidgets(
      'top bar: no Resume button and no ELIOS badge',
      (t) async {
        await pumpPhone(t, size, stopped: true);
        expect(find.textContaining('Resume'), findsNothing);
        expect(find.textContaining('Continue'), findsNothing);
        expect(
          find.byType(EliosAiBadge),
          findsNothing,
        ); // only the Quiz button carries it
      },
    );

    testWidgets('quiz button shows the badge only with a quiz', (t) async {
      await pumpPhone(t, size, quiz: openQuiz);
      expect(find.byKey(const ValueKey('phone_quiz')), findsOneWidget);
      expect(find.byType(EliosAiBadge), findsWidgets);
    });

    testWidgets('quiz hidden when there is no quiz', (t) async {
      await pumpPhone(t, size, quiz: const WasteQuizUiState());
      expect(find.byKey(const ValueKey('phone_quiz')), findsNothing);
    });

    testWidgets('0229: BASIS joystick turns the base while held, stops on release', (t) async {
      final rig = await pumpPhone(t, size, tab: ControlTab.arm);
      final g = await t.startGesture(t.getCenter(find.byKey(const ValueKey('base_knob'))));
      await g.moveBy(const Offset(40, 0));
      await t.pump(const Duration(milliseconds: 500));
      expect(taps['base'], greaterThanOrEqualTo(1)); // every move reports the knob
      List<int> base() => [
        for (final c in rig.robot.commands)
          if (c.startsWith('servo base=')) int.parse(c.substring(11)),
      ];
      final held = base();
      expect(held, isNotEmpty);
      expect(held.last, greaterThan(90), reason: 'right turns towards servo 180');
      for (var i = 1; i < held.length; i++) {
        expect(held[i], greaterThanOrEqualTo(held[i - 1]), reason: 'eases on, never jumps back');
      }
      await g.up();
      await t.pump(const Duration(milliseconds: 500));
      expect(taps['base stop'], greaterThanOrEqualTo(1)); // the press at the centre reports 0 too
      final after = base().skip(held.length).toList();
      expect(after.length, lessThanOrEqualTo(4), reason: 'slows to a stop, then one hold and silence');
      await t.pump(const Duration(milliseconds: 500));
      expect(base().length, held.length + after.length, reason: 'nothing more once stopped');
      expectOnScreen(t, find.byKey(const ValueKey('base_knob')), size, 'BASIS knob');
    });

    testWidgets('0241, 0246: every arm fader is on screen and reports drags; the gripper is on the right', (t) async {
      await pumpPhone(t, size, tab: ControlTab.arm);
      expect(t.takeException(), isNull);
      for (final (label, drag, key) in [
        (l10n.ctlHeight, const Offset(0, -30), 'height'),
        (l10n.ctlPitch, const Offset(0, -30), 'pitch'),
        (l10n.ctlReach, const Offset(30, 0), 'reach'),
        (l10n.ctlYaw, const Offset(30, 0), 'yaw'),
        (l10n.ctlGripper, const Offset(30, 0), 'gripper'),
      ]) {
        final fader = find.byWidgetPredicate((w) => w is ControlFader && w.semanticLabel == label);
        expectOnScreen(t, fader, size, label);
        await t.drag(fader, drag);
        await t.pump();
        expect(taps[key], greaterThanOrEqualTo(1), reason: key);
      }
      final video = t.getRect(find.byKey(const ValueKey('phone_video')));
      expect(t.getTopLeft(find.text(l10n.ctlGripperCaps)).dx, greaterThan(video.right));
      expect(t.getTopRight(find.text(l10n.ctlHeight)).dx, lessThan(video.left));
    });

    testWidgets('0246: settings and STOP sit under the video, in the same place on both tabs', (t) async {
      await pumpPhone(t, size);
      final video = t.getRect(find.byKey(const ValueKey('phone_video')));
      final places = <Offset>[];
      for (final tab in ['tab_wheels', 'tab_arm']) {
        await t.tap(find.byKey(ValueKey(tab)));
        await t.pump();
        for (final k in ['phone_advanced', 'phone_stop']) {
          expectOnScreen(t, find.byKey(ValueKey(k)), size, '$k on $tab');
          places.add(t.getCenter(find.byKey(ValueKey(k))));
          expect(places.last.dy, greaterThan(video.bottom));
        }
      }
      expect(places[2].dy, places[0].dy);
      expect(places[3].dy, places[1].dy);
      await t.tap(find.byKey(const ValueKey('phone_advanced')));
      expect(taps['advanced'], 1);
    });

    testWidgets('0246: the switcher swaps wheel and arm controls', (t) async {
      await pumpPhone(t, size);
      expect(find.byKey(const ValueKey('joystick_knob')), findsOneWidget);
      expect(find.byKey(const ValueKey('base_knob')), findsNothing);
      for (final k in ['phone_lock', 'phone_scan', 'robot_power']) {
        expectOnScreen(t, find.byKey(ValueKey(k)), size, k);
      }
      await t.tap(find.byKey(const ValueKey('robot_power')));
      expect(taps['power'], 1);
      await t.tap(find.byKey(const ValueKey('tab_arm')));
      await t.pump();
      expect(find.byKey(const ValueKey('joystick_knob')), findsNothing);
      expect(find.byKey(const ValueKey('base_knob')), findsOneWidget);
    });

    List<String> wheels(Rig rig) => [for (final c in rig.robot.commands) if (c.startsWith('motor')) c];

    for (final (key, dpad, left, right) in [
      ('spin_left', false, -1, 1),
      ('spin_right', false, 1, -1),
      ('dpad_forward', true, 1, 1),
      ('dpad_back', true, -1, -1),
      ('dpad_left', true, -1, 1),
      ('dpad_right', true, 1, -1),
    ]) {
      testWidgets('0246: $key drives while held and stops on let go', (t) async {
        final rig = await pumpPhone(t, size, dpad: dpad);
        expectOnScreen(t, find.byKey(ValueKey(key)), size, key);
        final g = await t.startGesture(t.getCenter(find.byKey(ValueKey(key))));
        await t.pump(const Duration(milliseconds: 600));
        final v = wheels(rig).last.substring(6).split(',').map(int.parse).toList();
        expect([v[0].sign, v[1].sign], [left, right]);
        await g.up();
        await t.pump(const Duration(milliseconds: 600));
        expect(wheels(rig).last, 'motor 0,0');
      });
    }

    testWidgets('0246: switching to the arm while a direction button is held stops the wheels', (t) async {
      final rig = await pumpPhone(t, size, dpad: true);
      final g = await t.startGesture(t.getCenter(find.byKey(const ValueKey('dpad_forward'))));
      await t.pump(const Duration(milliseconds: 600));
      await t.tap(find.byKey(const ValueKey('tab_arm')), pointer: 7);
      await t.pump(); // the button leaves the screen
      await t.pump(const Duration(milliseconds: 600));
      expect(wheels(rig).last, 'motor 0,0');
      await g.up();
    });

    testWidgets('0246: APPROACH is grey without a locked item', (t) async {
      await pumpPhone(t, size, canApproach: false);
      await t.tap(find.byKey(const ValueKey('phone_approach')));
      expect(taps['approach'], isNull);
    });

    testWidgets('0246: APPROACH works with a locked item', (t) async {
      await pumpPhone(t, size);
      await t.tap(find.byKey(const ValueKey('phone_approach')));
      expect(taps['approach'], 1);
    });

    testWidgets('0181: LOCK and SCAN tap through; locked reads UNLOCK', (t) async {
      await pumpPhone(t, size);
      await t.tap(find.byKey(const ValueKey('phone_lock')));
      await t.tap(find.byKey(const ValueKey('phone_scan')));
      expect(taps.keys, containsAll(['lock', 'scan']));
      expect(find.text('LOCK'), findsOneWidget);
    });

    testWidgets('0243: the sort bubble sits over the bottom of the video, on screen', (t) async {
      final frame = Uint8List.fromList(img.encodePng(img.Image(width: 64, height: 48)));
      await pumpPhone(t, size,
          frame: frame,
          sortBubble: const SortBubble(
              text: 'Check the hand is over the Organik bin. Adjust it, then press RELEASE.', kind: SortBubbleKind.help));
      expectOnScreen(t, find.byKey(const ValueKey('sort_bubble')), size, 'sort bubble');
      expect(find.byIcon(Icons.front_hand_outlined), findsWidgets);
    });

    testWidgets('owner 26 Nov: after LOCK the key spins and reads LOCKING until the AI answers', (t) async {
      await pumpPhone(t, size, locking: true);
      expect(find.text('LOCKING…'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('phone_lock')), matching: find.byType(CircularProgressIndicator)),
          findsOneWidget);
    });

    testWidgets('0181: a locked item reads UNLOCK and its box is drawn over the video', (t) async {
      final frame = Uint8List.fromList(img.encodePng(img.Image(width: 64, height: 64)));
      await pumpPhone(t, size, frame: frame, locked: true, lockBox: const Rect.fromLTRB(.25, .25, .75, .75), frameAspect: 1);
      expect(find.text('UNLOCK'), findsOneWidget);
      final box = t.getRect(find.byKey(const ValueKey('phone_lock_box')));
      final video = t.getRect(find.byKey(const ValueKey('phone_video')));
      // a square frame with BoxFit.cover: the box is half the video width, centred
      expect(box.width, closeTo(video.width / 2, 2));
      expect(box.center.dx, closeTo(video.center.dx, 2));
      expect(find.text('Kardus'), findsOneWidget);
    });

    testWidgets('0182: a 640x480 frame places the box by its own aspect, and the box glides', (t) async {
      final frame = Uint8List.fromList(img.encodePng(img.Image(width: 64, height: 48)));
      await pumpPhone(t, size, frame: frame, locked: true, lockBox: const Rect.fromLTRB(.25, .25, .75, .75));
      final video = t.getRect(find.byKey(const ValueKey('phone_video')));
      final shown = video.width / video.height > 4 / 3 ? video.width : video.height * 4 / 3;
      var box = t.getRect(find.byKey(const ValueKey('phone_lock_box')));
      expect(box.width, closeTo(shown / 2, 2));
      expect(box.height, closeTo(shown * 3 / 4 / 2, 2)); // not shown / 2: the frame is 4:3, not square
      expect(box.center.dy, closeTo(video.center.dy, 2));

      // The name sits outside, on the box's top edge (owner, 4 Nov); inside when the box
      // touches the top of the video (the camera row is taller since 0229).
      final label = t.getRect(find.byKey(const ValueKey('phone_lock_label')));
      final outside = box.top - video.top >= 17;
      expect(outside ? label.bottom : label.top, closeTo(box.top, 0.5));
      expect(label.left, closeTo(box.left, 0.5));
      // Each new tracked box glides over ~the time between two (the camera tracks ~5 times a second).
      expect(t.widget<AnimatedPositioned>(find.byKey(const ValueKey('phone_lock_box'))).duration,
          const Duration(milliseconds: 200));
    });

    testWidgets('nothing on top of the video', (t) async {
      await pumpPhone(t, size);
      final video = find.byKey(const ValueKey('phone_video'));
      expect(
        find.descendant(of: video, matching: find.byType(CustomPaint)),
        findsNothing,
      );
    });
  });

  group('q3 popups (decision 0175)', () {
    const size = Size(915, 412);

    testWidgets('wrong answer with a reviewed wrongWhy shows both headings; struck-through pick; options table', (t) async {
      await pumpPhone(t, size, quiz: explaining(right: false));
      expect(find.text('Not quite'), findsOneWidget);
      expect(find.text('Why your answer is not right'), findsOneWidget);
      expect(find.text('Why the correct answer is right'), findsOneWidget);
      expect(find.text('Table 1. The answer options'), findsOneWidget);
      expect(find.text('Your answer'), findsOneWidget);
      expect(find.text('Correct answer'), findsOneWidget);
      final picked = t.widget<Text>(find.text('Organik bin').first);
      expect(picked.style?.decoration, TextDecoration.lineThrough);
    });

    testWidgets('wrong answer without wrongWhy hides that heading (no generic sentence)', (t) async {
      await pumpPhone(t, size, quiz: explaining(right: false, why: false));
      expect(find.text('Why your answer is not right'), findsNothing);
      expect(find.text('Why the correct answer is right'), findsOneWidget);
    });

    testWidgets('right answer: bin reference table, quote with section and page, bank source', (t) async {
      await pumpPhone(t, size, quiz: explaining(right: true));
      expect(find.text('Correct!'), findsOneWidget);
      expect(find.textContaining('Table 1. Where'), findsOneWidget);
      expect(find.text('ELIOS module · section 4.2 · page 21'), findsOneWidget);
      expect(find.text('Reviewed question bank'), findsOneWidget);
      expect(find.text('plastic-mc-04'), findsOneWidget);
      expect(find.text('ELIOS'), findsNothing); // no logo in the review header
    });

    testWidgets('essay: score banner, scoring table, AI graded source; pending is grey +0', (t) async {
      await pumpPhone(t, size, quiz: explainingEssay());
      expect(find.text('Score 8 / 10'), findsOneWidget);
      expect(find.text('Table 1. Scoring breakdown'), findsOneWidget);
      expect(find.text('AI graded · check with your teacher'), findsOneWidget);
    });

    testWidgets('essay pending: grey Waiting for grading, +0', (t) async {
      await pumpPhone(t, size, quiz: explainingEssay(pending: true));
      expect(find.byKey(const ValueKey('banner_pending')), findsOneWidget);
      expect(find.text('Waiting for grading'), findsOneWidget);
      expect(find.text('+0'), findsOneWidget);
    });

    testWidgets('long text scrolls inside the document, not the popup', (t) async {
      await pumpPhone(t, size, quiz: explaining(right: true, long: true));
      final doc = find.byKey(const ValueKey('quiz_document'));
      final popupBefore = t.getRect(find.byKey(const ValueKey('quiz_popup')));
      final scroll = t.widget<SingleChildScrollView>(find.descendant(of: doc, matching: find.byType(SingleChildScrollView)));
      expect(scroll.controller!.position.maxScrollExtent, greaterThan(0));
      await t.drag(doc, const Offset(0, -400));
      await t.pump();
      expect(scroll.controller!.offset, greaterThan(0));
      expect(t.getRect(find.byKey(const ValueKey('quiz_popup'))), popupBefore);
    });

    testWidgets('question popup keeps its ELIOS header', (t) async {
      await pumpPhone(t, size, quiz: openQuiz);
      expect(find.text('ELIOS'), findsOneWidget);
    });

    testWidgets('loading: real timer, steps, Minimise puts the Quiz button into Waiting', (t) async {
      await pumpPhone(t, size, quiz: loading());
      expect(find.byKey(const ValueKey('quiz_loading_timer')), findsOneWidget);
      expect(find.text('Read the scan'), findsOneWidget);
      expect(find.text('Writing the question'), findsOneWidget);
      expect(find.text('Checking the answer'), findsNothing); // no such event in the code
      await t.tap(find.byKey(const ValueKey('quiz_loading_minimise')));
      await t.pump();
      expect(find.byKey(const ValueKey('quiz_loading')), findsNothing);
      expect(find.byKey(const ValueKey('quiz_button_waiting')), findsOneWidget);
    });

    for (final (name, q) in [('loading', loading()), ('skeleton', skeletonQuiz), ('review', explaining(right: true))]) {
      testWidgets('STOP works from the $name popup', (t) async {
        final rig = await pumpPhone(t, size, quiz: q);
        await t.tap(find.byKey(const ValueKey('quiz_stop')));
        await t.pump();
        expect(rig.gate.stopped, isTrue);
        await t.pump(const Duration(seconds: 1));
      });
    }
  });
}

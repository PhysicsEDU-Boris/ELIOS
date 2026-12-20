// APPROACH (0246): short steps towards the locked item, and every way it must stop.
import 'dart:ui';

import 'package:elio/services/robot/auto_approach.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final t0 = DateTime(2026, 12, 15, 10);
  DateTime at(int ms) => t0.add(Duration(milliseconds: ms));
  Rect box(double cx, double h) => Rect.fromCenter(center: Offset(cx, 0.5), width: 0.2, height: h);

  test('idle holds the stick at zero', () {
    expect(AutoApproach().step(box: box(.5, .2), seenAt: t0, now: t0), Offset.zero);
  });

  test('drives forward to a centred item, then waits for a box seen after the wheels stopped', () {
    final a = AutoApproach()..start(t0);
    expect(a.step(box: box(.5, .2), seenAt: at(100), now: at(100)), const Offset(0, -1));
    expect(a.step(box: box(.5, .2), seenAt: at(300), now: at(400)), const Offset(0, -1));
    expect(a.step(box: box(.5, .2), seenAt: at(450), now: at(550)), Offset.zero, reason: 'box from mid-pulse');
    expect(a.step(box: box(.5, .2), seenAt: at(800), now: at(850)), const Offset(0, -1));
  });

  test('turns towards an item at the side', () {
    expect((AutoApproach()..start(t0)).step(box: box(.9, .2), seenAt: at(50), now: at(50)), const Offset(1, 0));
    expect((AutoApproach()..start(t0)).step(box: box(.1, .2), seenAt: at(50), now: at(50)), const Offset(-1, 0));
  });

  test('stops at once when the box is big, even in the middle of a pulse', () {
    final a = AutoApproach()..start(t0);
    a.step(box: box(.5, .2), seenAt: at(100), now: at(100));
    expect(a.step(box: box(.5, .6), seenAt: at(200), now: at(200)), Offset.zero);
    expect(a.state, ApproachState.reached);
  });

  test('a box from before the start moves nothing, and no new box means lost', () {
    final a = AutoApproach()..start(t0);
    expect(a.step(box: box(.5, .2), seenAt: at(-500), now: at(100)), Offset.zero);
    expect(a.step(box: box(.5, .2), seenAt: at(-500), now: at(2600)), Offset.zero);
    expect(a.state, ApproachState.lost);
  });

  test('gives up after the time limit, and cancel stops it', () {
    final a = AutoApproach()..start(t0);
    for (var ms = 0; ms <= 20000; ms += 100) {
      a.step(box: box(.5, .2), seenAt: at(ms), now: at(ms));
    }
    expect(a.active, isTrue);
    expect(a.step(box: box(.5, .2), seenAt: at(20100), now: at(20100)), Offset.zero);
    expect(a.state, ApproachState.timeout);

    final b = AutoApproach()..start(t0);
    b.step(box: box(.5, .2), seenAt: at(100), now: at(100));
    b.cancel();
    expect(b.step(box: box(.5, .2), seenAt: at(150), now: at(150)), Offset.zero);
  });
}

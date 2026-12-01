// The arm's part after the bin check (owner, 24 Nov 2026; decision 0240 "bin run").
import 'package:elio/services/robot/bin_run.dart';
import 'package:elio/services/robot/robot_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DateTime now;
  late List<String> sent;
  late BinRun run;
  var seq = 0;

  setUp(() {
    now = DateTime(2026, 11, 24, 10);
    sent = [];
    run = BinRun(
      clock: () => now,
      delay: Duration.zero, // the 3 s wait has its own tests below
      moveToBin: (b) {
        sent.add('MOVE_TO_BIN ${b.wire}');
        return ++seq;
      },
      drop: () {
        sent.add('DROP');
        return ++seq;
      },
    );
  });

  RobotReply done() => RobotReply(ReplyKind.motionDone, seq);

  group('lag guard and home (0240)', () {
    late BinRun r;
    int? Function()? homeSend;
    setUp(() {
      homeSend = () {
        sent.add('HOME');
        return ++seq;
      };
      r = BinRun(
        clock: () => now,
        delay: Duration.zero,
        moveToBin: (b) {
          sent.add('MOVE_TO_BIN ${b.wire}');
          return ++seq;
        },
        drop: () {
          sent.add('DROP');
          return ++seq;
        },
        home: () => homeSend!(),
      );
    });

    void toDropped() {
      r.start(Bin.organik, holding: true);
      r.onReply(RobotReply(ReplyKind.motionDone, seq));
      now = now.add(const Duration(seconds: 1));
      r.tick();
      r.onReply(RobotReply(ReplyKind.motionDone, seq));
    }

    test('after the drop the arm goes HOME; the run ends there', () {
      toDropped();
      expect(sent, ['MOVE_TO_BIN organik', 'DROP', 'HOME']);
      expect((r.state, r.busy, r.pending), (BinRunState.homing, true, true));
      r.onReply(RobotReply(ReplyKind.motionDone, seq));
      expect(r.state, BinRunState.done);
    });

    test('a reply that never comes ends the run (timeout), at any step', () {
      r.start(Bin.b3, holding: true);
      now = now.add(const Duration(seconds: 59));
      r.tick();
      expect(r.state, BinRunState.moving, reason: 'a slow sequence is still fine');
      now = now.add(const Duration(seconds: 2));
      r.tick();
      expect((r.state, r.failure), (BinRunState.failed, 'timeout'));

      r.reset();
      toDropped();
      now = now.add(const Duration(seconds: 61));
      r.tick();
      expect((r.state, r.failure), (BinRunState.failed, 'timeout'), reason: 'the HOME after the drop too');
    });

    test('HOME refused by the gate: failed, not stuck', () {
      homeSend = () => null;
      toDropped();
      expect((r.state, r.failure), (BinRunState.failed, 'not_sent'));
    });
  });

  group('3 s after the quiz (owner, 25 Nov)', () {
    late BinRun slow;
    setUp(() => slow = BinRun(
          clock: () => now,
          moveToBin: (b) {
            sent.add('MOVE_TO_BIN ${b.wire}');
            return ++seq;
          },
          drop: () => ++seq,
        ));

    test('holding on Got it: nothing moves for 3 s, manual keys wait, then MOVE_TO_BIN', () {
      slow.start(Bin.organik, holding: true);
      expect(slow.state, BinRunState.countdown);
      expect(slow.busy, isTrue);
      now = now.add(const Duration(milliseconds: 2900));
      slow.tick();
      expect(sent, isEmpty);
      now = now.add(const Duration(milliseconds: 100));
      slow.tick();
      expect(sent, ['MOVE_TO_BIN organik']);
      expect(slow.state, BinRunState.moving);
    });

    test('gripper open: the 3 s start when it closes', () {
      slow.start(Bin.b3, holding: false);
      now = now.add(const Duration(seconds: 10));
      slow.onGripClosed();
      slow.tick();
      expect(sent, isEmpty);
      now = now.add(const Duration(seconds: 3));
      slow.tick();
      expect(sent, ['MOVE_TO_BIN b3']);
    });

    test('STOP during the countdown: the arm never moves', () {
      slow.start(Bin.anorganik, holding: true);
      slow.cancel('stopped');
      now = now.add(const Duration(seconds: 5));
      slow.tick();
      expect(sent, isEmpty);
      expect(slow.failure, 'stopped');
    });
  });

  test('holding on Got it: MOVE_TO_BIN to the right bin, a look, then DROP', () {
    run.start(Bin.organik, holding: true);
    expect(sent, ['MOVE_TO_BIN organik']);
    expect((run.state, run.busy, run.wantsTags), (BinRunState.moving, true, false));
    run.onReply(RobotReply(ReplyKind.ack, seq));
    expect(run.state, BinRunState.moving, reason: 'ack is not arrival');
    run.onReply(done());
    expect((run.state, run.wantsTags), (BinRunState.looking, true));
    run.tick();
    expect(sent, hasLength(1), reason: 'the camera gets a moment to see the bin tag');
    now = now.add(const Duration(seconds: 1));
    run.tick();
    expect(sent.last, 'DROP');
    run.onReply(done());
    expect((run.state, run.busy, run.pending), (BinRunState.done, false, false));
  });

  test('gripper open on Got it: nothing moves until AMBIL closes it', () {
    run.start(Bin.b3, holding: false);
    expect((run.state, run.pending, run.busy), (BinRunState.waitGrip, true, false));
    expect(sent, isEmpty);
    run.onGripClosed();
    expect(sent, ['MOVE_TO_BIN b3']);
  });

  test('a missed bin tag gets one more look, then asks the student to RELEASE (0243)', () {
    run.start(Bin.anorganik, holding: true);
    run.onReply(done());
    now = now.add(const Duration(seconds: 1));
    run.tick();
    run.onReply(RobotReply(ReplyKind.error, seq, reason: 'bin_not_confirmed'));
    expect(run.state, BinRunState.looking);
    now = now.add(const Duration(seconds: 1));
    run.tick();
    run.onReply(RobotReply(ReplyKind.error, seq, reason: 'bin_not_confirmed'));
    expect((run.state, run.failure), (BinRunState.needsRelease, 'bin_not_confirmed'));
    expect((run.busy, run.pending), (false, true), reason: 'arm keys work to line up the hand; no new scan');
    expect(sent.where((s) => s == 'DROP'), hasLength(2));
  });

  test('a bin tag off its saved line asks the student to line up at once (#159)', () {
    run.start(Bin.anorganik, holding: true);
    run.onReply(done());
    now = now.add(const Duration(seconds: 1));
    run.tick();
    run.onReply(RobotReply(ReplyKind.error, seq, reason: 'bin_not_aligned'));
    expect((run.state, run.failure, run.busy), (BinRunState.needsRelease, 'bin_not_aligned', false));
    expect(sent.where((s) => s == 'DROP'), hasLength(1), reason: 'looking again would not move the base');
  });

  group('the student releases by hand (owner, 26 Nov; 0243)', () {
    late BinRun r;
    setUp(() {
      r = BinRun(
        clock: () => now,
        delay: Duration.zero,
        moveToBin: (b) {
          sent.add('MOVE_TO_BIN ${b.wire}');
          return ++seq;
        },
        drop: () {
          sent.add('DROP');
          return ++seq;
        },
        home: () {
          sent.add('HOME');
          return ++seq;
        },
      );
    });

    /// One sort whose DROP is refused at the bin (twice: the extra look too).
    void refusedSort() {
      r
        ..reset()
        ..start(Bin.organik, holding: true)
        ..onReply(RobotReply(ReplyKind.motionDone, seq));
      for (var i = 0; i < 2; i++) {
        now = now.add(const Duration(seconds: 1));
        r
          ..tick()
          ..onReply(RobotReply(ReplyKind.error, seq, reason: 'bin_not_confirmed'));
      }
    }

    test('RELEASE opens the gripper, then HOME, then done (Sorting successful)', () {
      refusedSort();
      expect(r.state, BinRunState.needsRelease);
      r.released(null);
      expect(r.state, BinRunState.needsRelease, reason: 'the gate refused the open: keep asking');
      r.released(++seq); // the gripper-open ARM_POSE
      expect((r.state, r.busy, r.helped), (BinRunState.releasing, true, true));
      r.onReply(RobotReply(ReplyKind.motionDone, seq));
      expect(sent.last, 'HOME');
      r.onReply(RobotReply(ReplyKind.motionDone, seq));
      expect(r.state, BinRunState.done);
    });

    test('a DROP with no reply asks too (not released)', () {
      r
        ..start(Bin.b3, holding: true)
        ..onReply(RobotReply(ReplyKind.motionDone, seq));
      now = now.add(const Duration(seconds: 1));
      r.tick();
      now = now.add(const Duration(seconds: 61));
      r.tick();
      expect((r.state, r.failure), (BinRunState.needsRelease, 'timeout'));
    });

    test('at most 2 sorts in a row ask; a sort that drops by itself resets the count', () {
      for (var i = 0; i < 2; i++) {
        refusedSort();
        expect(r.state, BinRunState.needsRelease);
      }
      refusedSort();
      expect((r.state, r.failure), (BinRunState.failed, 'bin_not_confirmed'), reason: 'third in a row: not asked');

      r
        ..reset()
        ..start(Bin.organik, holding: true)
        ..onReply(RobotReply(ReplyKind.motionDone, seq));
      now = now.add(const Duration(seconds: 1));
      r
        ..tick()
        ..onReply(RobotReply(ReplyKind.motionDone, seq)) // dropped by itself
        ..onReply(RobotReply(ReplyKind.motionDone, seq)); // home
      expect(r.state, BinRunState.done);
      refusedSort();
      expect(r.state, BinRunState.needsRelease, reason: 'the count starts again');
    });

    test('a failure on the way to the bin still ends as failed (the item is not over a bin)', () {
      r
        ..start(Bin.organik, holding: true)
        ..onReply(RobotReply(ReplyKind.error, seq, reason: 'tank'));
      expect((r.state, r.failure), (BinRunState.failed, 'tank'));
    });
  });

  test('a refused command, an error or STOP ends the run; old replies are ignored', () {
    final refused = BinRun(moveToBin: (_) => null, drop: () => null, delay: Duration.zero);
    refused.start(Bin.organik, holding: true);
    expect((refused.state, refused.failure), (BinRunState.failed, 'not_sent'));

    run.start(Bin.organik, holding: true);
    run.onReply(RobotReply(ReplyKind.motionDone, seq - 1));
    expect(run.state, BinRunState.moving, reason: 'another command\'s reply');
    run.onReply(RobotReply(ReplyKind.error, seq, reason: 'tank'));
    expect((run.state, run.failure), (BinRunState.failed, 'tank'));

    run.reset();
    run.start(Bin.organik, holding: true);
    run.cancel('stopped');
    expect((run.state, run.failure), (BinRunState.failed, 'stopped'));
  });
}

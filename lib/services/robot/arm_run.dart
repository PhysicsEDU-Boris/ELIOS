/// The arm's live position and the recording of the last sort (decision 0247): the MaixCAM2 reports the
/// pose it commands 10 times a second, and every graph, number and the replay come from those reports.
/// Commanded, not measured: the servos send no angle back. Pure Dart.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ChangeNotifier;

import 'arm_physics.dart';
import 'arm_pose.dart';
import 'robot_controller.dart' show Bin;

/// Until Gemini or the student gives one.
const defaultMassGrams = 20.0;

/// Told from the gripper: the robot's DROP opens it and then also plays the way home.
enum RunPhase { toBin, release, home }

/// The arm at one moment with everything the dashboard shows, worked out once: graphs read it every frame.
class RunPoint {
  RunPoint(this.t, ServoPose servo, {required double massGrams, this.speed = 0, this.phase = RunPhase.toBin})
      : f = ArmPhysics(servo, massGrams: massGrams) {
    torqueNm = [for (final j in ArmJoint.values) f.jointTorqueNm(j)];
    potentialMj = f.energyJ * 1000;
    kineticMj = f.kineticJ(speed) * 1000;
    alpha = f.alpha;
    gamma = f.gamma;
  }

  /// Seconds since the run began.
  final double t;
  final ArmPhysics f;

  /// The gripped item's speed, m/s, the base's turning included.
  final double speed;
  final RunPhase phase;

  /// By [ArmJoint].
  late final List<double> torqueNm;
  late final double potentialMj, kineticMj, alpha, gamma;
  ServoPose get servo => f.servo;
}

/// One sort, from the first move to HOME.
class ArmRun {
  ArmRun({required this.bin, required this.massGrams, this.item, this.gripClosed = 75});
  final Bin bin;
  final double massGrams;

  /// The item Gemini weighed; null when [massGrams] was set by hand.
  final String? item;

  /// The gripper's closed angle. 15 degrees further open, the item counts as released.
  final double gripClosed;
  final points = <RunPoint>[];
  double? releasedAt;

  double get seconds => points.isEmpty ? 0 : points.last.t;

  void add(double t, ServoPose servo, double speed) {
    if (points.isNotEmpty && t <= points.last.t) return;
    if (releasedAt == null && servo[0] > gripClosed + 15) releasedAt = t;
    final phase = releasedAt == null
        ? RunPhase.toBin
        : points.isNotEmpty && (points.last.phase == RunPhase.home || points.last.servo[0] == servo[0])
            ? RunPhase.home
            : RunPhase.release;
    points.add(RunPoint(t, servo, massGrams: releasedAt == null ? massGrams : 0, speed: speed, phase: phase));
  }

  /// The same movement with another mass.
  ArmRun withMass(double grams) {
    final run = ArmRun(bin: bin, massGrams: grams, gripClosed: gripClosed);
    for (final p in points) {
      run.add(p.t, p.servo, p.speed);
    }
    return run;
  }

  /// The last point at or before [t].
  int indexAt(double t) {
    var lo = 0, hi = points.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) ~/ 2;
      points[mid].t <= t ? lo = mid : hi = mid - 1;
    }
    return lo;
  }

  /// The pose at [t], between two reports.
  ServoPose servoAt(double t) {
    final i = indexAt(t), a = points[i];
    if (i + 1 >= points.length) return a.servo;
    final b = points[i + 1], u = ((t - a.t) / (b.t - a.t)).clamp(0.0, 1.0);
    return [for (var k = 0; k < a.servo.length; k++) a.servo[k] + (b.servo[k] - a.servo[k]) * u];
  }
}

class ArmTrack extends ChangeNotifier {
  /// Where the robot last said the arm is; null before the first report (older firmware never sends one).
  ServoPose? live;

  /// The gripped point's speed now, m/s.
  double speed = 0;

  /// The sort being recorded or the last one; kept until the Control screen closes.
  ArmRun? run;
  bool recording = false;
  double? _start, _lastT;

  void begin({required Bin bin, required double massGrams, String? item, double gripClosed = 75}) {
    _before = run;
    run = ArmRun(bin: bin, massGrams: massGrams, item: item, gripClosed: gripClosed);
    recording = true;
    _start = null;
    notifyListeners();
  }

  ArmRun? _before;

  /// The sort is over. A run without positions (older firmware) does not replace the one before it.
  void end() {
    if (!recording) return;
    recording = false;
    if (run!.points.length < 2) run = _before;
    _before = null;
    notifyListeners();
  }

  void setMass(double grams) {
    if (recording || run == null) return;
    run = run!.withMass(grams);
    notifyListeners();
  }

  /// An `arm_pose` report; anything else is left alone.
  void onMessage(Map<String, dynamic> msg) {
    if (msg['event'] != 'arm_pose') return;
    final servo = ArmPose.servoFrom(msg['servo']), t = msg['t'];
    if (servo == null || t is! num || !t.isFinite || servo.any((v) => !v.isFinite)) return;
    final at = t.toDouble(), before = live, last = _lastT;
    // Over 1 s apart the arm stood still in between (or the robot restarted): no speed from that.
    speed = before == null || last == null || at <= last || at - last > 1 ? 0 : _apart(before, servo) / (at - last);
    live = servo;
    _lastT = at;
    if (recording) run!.add(at - (_start ??= at), servo, speed);
    notifyListeners();
  }

  /// A reply said where the arm stands (motion_done, STATUS). [arrived]: the motion is over.
  void onServo(ServoPose servo, {required bool arrived}) {
    if (live == null) return;
    live = servo;
    if (arrived) speed = 0;
    notifyListeners();
  }

  /// STOP: the arm holds where it is.
  void halt() {
    speed = 0;
    end();
    notifyListeners();
  }

  /// The link is gone: nothing is live any more. The recording stays.
  void unlink() {
    if (live == null && !recording) return;
    live = _lastT = null;
    halt();
  }

  /// Metres the gripped point moved between two poses.
  static double _apart(ServoPose a, ServoPose b) {
    final p = ArmPhysics(a, massGrams: 0).loadAt, q = ArmPhysics(b, massGrams: 0).loadAt;
    return math.sqrt(math.pow(q.x - p.x, 2) + math.pow(q.y - p.y, 2) + math.pow(q.z - p.z, 2));
  }
}

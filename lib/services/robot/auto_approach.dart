/// APPROACH (decision 0246): drives to the locked item in short steps until its box is big enough
/// to reach with the arm. Pure: [step] returns the drive stick to hold; the caller still goes
/// through JoystickController and MotionGate, so STOP and the drive lock always win.
library;

import 'dart:ui';

enum ApproachState { idle, driving, reached, lost, timeout }

class AutoApproach {
  /// Pulses, because the wheels are only on or off (0237) and the box is ~200 ms old: drive, then
  /// wait for a box seen after the wheels stopped.
  static const pulse = Duration(milliseconds: 400);
  static const settle = Duration(milliseconds: 250);
  static const lostAfter = Duration(milliseconds: 2500);
  static const maxTime = Duration(seconds: 20);

  // ponytail: there is no distance sensor, so "close" is a guess from the box. Tune on the robot;
  // replace with a real distance if one is fitted.
  static const closeHeight = 0.5;
  static const closeBottom = 0.95;
  static const centreBand = 0.18;

  ApproachState _state = ApproachState.idle;
  ApproachState get state => _state;
  bool get active => _state == ApproachState.driving;

  late DateTime _startedAt, _lastSeen;
  DateTime? _pulseEnd;
  Offset _stick = Offset.zero;

  void start(DateTime now) {
    _state = ApproachState.driving;
    _startedAt = _lastSeen = now;
    _pulseEnd = null;
    _stick = Offset.zero;
  }

  void cancel() {
    _state = ApproachState.idle;
    _stick = Offset.zero;
  }

  /// [box] is the tracked item as fractions of the frame, seen at [seenAt]. Returns the stick
  /// (x right, y down, like the joystick); zero whenever it is not [active].
  Offset step({required Rect? box, required DateTime? seenAt, required DateTime now}) {
    if (!active) return Offset.zero;
    if (seenAt != null && seenAt.isAfter(_lastSeen)) _lastSeen = seenAt;
    if (now.difference(_startedAt) > maxTime) return _end(ApproachState.timeout);
    if (now.difference(_lastSeen) > lostAfter) return _end(ApproachState.lost);
    if (box != null && seenAt != null && !seenAt.isBefore(_startedAt) && _isClose(box)) return _end(ApproachState.reached);

    final end = _pulseEnd;
    if (end != null && now.isBefore(end)) return _stick;
    final fresh = box != null && seenAt != null && !seenAt.isBefore(end?.add(settle) ?? _startedAt);
    if (!fresh) return _stick = Offset.zero;
    final off = box.center.dx - 0.5;
    _stick = off.abs() > centreBand ? Offset(off.sign, 0) : const Offset(0, -1);
    _pulseEnd = now.add(pulse);
    return _stick;
  }

  static bool _isClose(Rect b) => b.height >= closeHeight || b.bottom >= closeBottom;

  Offset _end(ApproachState s) {
    _state = s;
    return _stick = Offset.zero;
  }
}

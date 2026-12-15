/// The physics shown in "Arm physics" (decision 0246), worked out from the arm's commanded pose:
/// weight, shoulder torque, inverse kinematics, work and servo PWM. Pure Dart.
///
/// Angles are in the arm's own plane: 0 is straight forward, 90 straight up. The load acts at the
/// wrist (J4, the point the kinematics solve for); the arm's own weight is not included.
library;

import 'dart:math' as math;

import 'arm_kinematics.dart';
import 'arm_pose.dart';

const gravity = 9.81;

/// Servo PWM (robotic_hand_sim firmware): 500 us at 0 deg, 2500 us at 180 deg, one pulse every 20 ms.
const pulseMinUs = 500.0, pulseMaxUs = 2500.0, pulsePeriodUs = 20000.0;

/// Pulse width for a servo angle, microseconds.
double servoPulseUs(double deg) => pulseMinUs + deg / 180 * (pulseMaxUs - pulseMinUs);

/// A point in the arm's plane, mm: [x] forward from the base's centre, [z] up from its foot.
typedef PlanePoint = ({double x, double z});

class ArmPhysics {
  ArmPhysics(this.servo, {required this.massGrams}) : points = _plane(servo);

  final ServoPose servo;
  final double massGrams;

  /// J1 (base), J2 (shoulder), J3 (elbow), J4 (wrist), J5 (gripper).
  final List<PlanePoint> points;

  static final _home = _plane(armHome);

  static List<PlanePoint> _plane(ServoPose s) {
    final joints = armToSim(s)..[0] = 0; // the base only turns the plane
    return [for (final p in jointPoints(joints)) (x: -p[1], z: p[2])];
  }

  static double _angle(PlanePoint a, PlanePoint b) => math.atan2(b.z - a.z, b.x - a.x) * 180 / math.pi;
  static double _length(PlanePoint a, PlanePoint b) => math.sqrt(math.pow(b.x - a.x, 2) + math.pow(b.z - a.z, 2));
  static double _bend(List<PlanePoint> p) {
    final d = _angle(p[1], p[2]) - _angle(p[2], p[3]);
    return (d + 180) % 360 - 180;
  }

  // Weight
  double get massKg => massGrams / 1000;
  double get weightN => massKg * gravity;

  // Kinematics: shoulder (J2) to wrist (J4), mm
  double get rx => points[3].x - points[1].x;
  double get rz => points[3].z - points[1].z;
  double get r => _length(points[1], points[3]);
  static final double upperMm = _length(_home[1], _home[2]);
  static final double foreMm = _length(_home[2], _home[3]);

  /// Elbow bend between the two links, and its cosine from the law of cosines.
  double get gamma => _bend(points);
  double get cosGamma => (r * r - upperMm * upperMm - foreMm * foreMm) / (2 * upperMm * foreMm);

  /// The upper link's angle above the horizontal = [direction] to the target + elbow [correction].
  double get alpha => _angle(points[1], points[2]);
  double get direction => _angle(points[1], points[3]);
  double get correction => alpha - direction;

  static final double homeAlpha = _angle(_home[1], _home[2]);
  static final double homeGamma = _bend(_home);
  double get shoulderServo => servo[4];
  double get elbowServo => servo[3];

  // Torque about the shoulder
  double get leverM => rx.abs() / 1000;
  double get torqueNm => leverM * weightN;
  double torqueAt(double metres) => metres * weightN;

  // Work against gravity since HOME
  static double get homeHeightM => _home[3].z / 1000;
  double get heightM => points[3].z / 1000;
  double get liftM => heightM - homeHeightM;
  double get workJ => weightN * liftM;
  double get energyHomeJ => weightN * homeHeightM;
  double get energyJ => weightN * heightM;

  // PWM
  double get pulseUs => servoPulseUs(shoulderServo);
  double get duty => pulseUs / pulsePeriodUs;
}

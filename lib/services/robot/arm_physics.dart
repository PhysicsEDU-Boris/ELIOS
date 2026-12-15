/// The physics shown in "Arm physics" (decision 0246), worked out from the arm's commanded pose:
/// weight, shoulder torque, inverse kinematics, work and servo PWM. Pure Dart.
///
/// Angles are in the arm's own plane: 0 is straight forward, 90 straight up. The kinematics solve
/// for the wrist (J4); the waste hangs further out, between the fingertips ([load]).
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

/// One MG996R at stall on the robot's 6 V: 11 kgf·cm (Handson Technology datasheet).
const servoStallNm = 11 * gravity / 100;

/// The joints gravity loads. Each holds up every part from its [link] outwards. The base turns about
/// an upright axis and the yaw axis runs through the gripper's middle, so gravity turns neither.
enum ArmJoint {
  shoulder(link: 2, servos: 2),
  elbow(link: 3, servos: 1),
  wrist(link: 4, servos: 1);

  const ArmJoint({required this.link, required this.servos});
  final int link, servos;
  double get stallNm => servos * servoStallNm;
}

/// What the shoulder has to hold besides the waste. The shoulder servos sit on the axis and the base
/// (about 55 g of the 236 g plate) does not move, so neither counts.
enum ArmPart { upper, camera, fore, servos, gripper }

/// Grams and place of the moving parts (owner, 15 Dec 2026). The place is at HOME in [PlanePoint]
/// terms, from robotic_hand_sim's parts. [link]: 2 upper arm, 3 forearm, 4 gripper.
/// ponytail: the 236 g print is split by 3D volume (base 55 / upper 134 / fore 47); weigh the parts
/// to replace it.
const _parts = <({ArmPart part, double grams, double x, double z, int link})>[
  (part: ArmPart.upper, grams: 134, x: 1.4, z: 134.7, link: 2),
  (part: ArmPart.camera, grams: 100, x: -14.8, z: 120.3, link: 2),
  (part: ArmPart.servos, grams: 55, x: 42.5, z: 230, link: 2), // elbow
  (part: ArmPart.fore, grams: 47, x: 42.5, z: 174.4, link: 3),
  (part: ArmPart.servos, grams: 55, x: 42.5, z: 90, link: 3), // wrist pitch
  (part: ArmPart.servos, grams: 55, x: 83.5, z: 90, link: 4), // wrist yaw
  (part: ArmPart.servos, grams: 55, x: 123.5, z: 90, link: 4), // gripper
  (part: ArmPart.gripper, grams: 72, x: 107.5, z: 90, link: 4),
];

/// Wrist to the middle of the gripped item: 138 mm with the jaws open, 164 mm closed.
const gripMm = 150.0;

class ArmPhysics {
  ArmPhysics(this.servo, {required this.massGrams}) : points = _plane(servo);

  final ServoPose servo;
  final double massGrams;

  /// J1 (base), J2 (shoulder), J3 (elbow), J4 (wrist), J5 (gripper).
  final List<PlanePoint> points;

  static final _home = _plane(armHome);
  static final _homeSim = armToSim(armHome);

  /// Where a point fixed to [link] at HOME (x, z) is now.
  PlanePoint _at(int link, double x, double z) {
    final sim = armToSim(servo);
    var tilt = 0.0;
    for (var j = 1; j < link; j++) {
      tilt += sim[j] - _homeSim[j];
    }
    final a = tilt * math.pi / 180, from = _home[link - 1], to = points[link - 1];
    final dx = x - from.x, dz = z - from.z;
    return (x: to.x + dx * math.cos(a) + dz * math.sin(a), z: to.z - dx * math.sin(a) + dz * math.cos(a));
  }

  /// The middle of the gripped item.
  late final PlanePoint load = _at(4, _home[3].x + gripMm, _home[3].z);
  static final _homeLoad = ArmPhysics(armHome, massGrams: 0).load;

  /// [load] in the room, metres: the base turns the plane about its upright axis.
  ({double x, double y, double z}) get loadAt {
    final base = servo[5] * math.pi / 180, out = load.x / 1000;
    return (x: out * math.cos(base), y: out * math.sin(base), z: load.z / 1000);
  }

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
  double _lever(PlanePoint p, [ArmJoint about = ArmJoint.shoulder]) => (p.x - points[about.link - 1].x) / 1000;
  double get leverM => _lever(load).abs();

  /// From the waste and from the arm itself; positive turns the arm down towards the front.
  double get wasteTorqueNm => _lever(load) * weightN;
  late final armTorqueNm = ArmPart.values.fold(0.0, (sum, p) => sum + partTorqueNm(p));
  double partTorqueNm(ArmPart part) => _parts
      .where((p) => p.part == part)
      .fold(0.0, (sum, p) => sum + p.grams / 1000 * gravity * _lever(_at(p.link, p.x, p.z)));
  static double partGrams(ArmPart part) =>
      _parts.where((p) => p.part == part).fold(0.0, (sum, p) => sum + p.grams);
  static final double armGrams = _parts.fold(0.0, (sum, p) => sum + p.grams);

  /// The point all of the arm's weight can be drawn at.
  PlanePoint get armCentre {
    var x = 0.0, z = 0.0;
    for (final p in _parts) {
      final at = _at(p.link, p.x, p.z);
      x += at.x * p.grams;
      z += at.z * p.grams;
    }
    return (x: x / armGrams, z: z / armGrams);
  }

  /// What the shoulder servos must hold, and its share of what they can at most.
  double get torqueNm => jointTorqueNm(ArmJoint.shoulder);
  double get servoShare => jointShare(ArmJoint.shoulder);

  /// The same for any joint, from the waste and the parts beyond it.
  double jointTorqueNm(ArmJoint j) => _parts
      .where((p) => p.link >= j.link)
      .fold(_lever(load, j) * weightN, (sum, p) => sum + p.grams / 1000 * gravity * _lever(_at(p.link, p.x, p.z), j))
      .abs();
  double jointWasteNm(ArmJoint j) => _lever(load, j).abs() * weightN;
  double jointShare(ArmJoint j) => jointTorqueNm(j) / j.stallNm;
  double torqueAt(double metres) => metres * weightN;

  // Work against gravity since HOME
  static double get homeHeightM => _homeLoad.z / 1000;
  double get heightM => load.z / 1000;
  double get liftM => heightM - homeHeightM;
  double get workJ => weightN * liftM;
  double get energyHomeJ => weightN * homeHeightM;
  double get energyJ => weightN * heightM;

  /// Of the waste alone, moving at [speed] m/s.
  double kineticJ(double speed) => massKg * speed * speed / 2;
}

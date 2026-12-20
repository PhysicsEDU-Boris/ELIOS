import 'dart:ui' show Offset, Rect;

import 'websocket_service.dart' show Detection;

/// LOCK's box for the camera tracker (0182): [box] as fractions of the [width] x [height] frame
/// the AI saw, sent as top-left pixels. Firmware without tracking ignores it.
Map<String, Object?> trackStartCommand(Rect box, int width, int height, String label) => {
  'cmd': 'track_start',
  'box': [
    (box.left * width).round(),
    (box.top * height).round(),
    (box.width * width).round(),
    (box.height * height).round(),
  ],
  'label': label,
};

const trackStopCommand = <String, Object?>{'cmd': 'track_stop'};

/// The tracked box (the one detection with a `track_id`) as fractions of the frame, or null.
Rect? trackedBox(List<Detection> detections, double width, double height) {
  if (width <= 0 || height <= 0) return null;
  for (final d in detections) {
    if (d.trackId == null) continue;
    return Rect.fromCenter(center: Offset(d.x / width, d.y / height), width: d.w / width, height: d.h / height);
  }
  return null;
}

/// The live scan's own lock and quiz skip the tracked box: LOCK opens no quiz (0181).
List<Detection> untracked(List<Detection> detections) => [
  for (final d in detections)
    if (d.trackId == null) d,
];

/// How long the green box outlives the last tracked box: after that the camera has lost the item.
const trackLostAfter = Duration(milliseconds: 1500);

/// The box drawn for a LOCK: the AI's box until the camera tracks it, then the tracked box, and
/// none once the camera has lost it (robot test 4 Nov: a stale box stayed on screen for 20 s).
Rect? lockOverlayBox({Rect? aiBox, Rect? trackBox, DateTime? trackSeenAt, required DateTime now}) {
  if (trackSeenAt == null) return aiBox;
  return now.difference(trackSeenAt) < trackLostAfter ? trackBox : null;
}

/// The box of an item in the gripper (0259). The camera rides on the arm, so a gripped item stays at one
/// place in the picture, while the tracker wanders with the background. So the box freezes once the
/// gripper has closed, and stays until the gripper changes or, during a sort, until the sort is over.
class HeldBox {
  /// ponytail: closed this far (0 open .. 100) counts as holding; there is no sensor in the gripper.
  static const closedFrom = 25.0;

  Rect? box;
  double _width = 0;
  bool _closing = false;

  void clear() => box = null;

  /// Each frame. [live]: the box shown without a grip; [last]: the last known one, also when the camera
  /// has lost the item. [width]: the gripper, null while its pose is unknown. [moving]: not arrived yet.
  void update({required bool sorting, required double? width, required bool moving, Rect? live, Rect? last}) {
    if (!sorting) {
      if (width == null) return;
      if ((width - _width).abs() > 1) {
        _width = width;
        _closing = true;
        box = null;
      }
      if (width < closedFrom || (_closing && moving)) return clear();
      _closing = false;
    }
    box ??= live ?? last;
  }
}

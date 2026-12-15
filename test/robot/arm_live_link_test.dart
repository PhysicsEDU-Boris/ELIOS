// 0247: the arm's live position really crosses the app's socket, and is not taken for a command's reply.
import 'dart:convert';
import 'dart:io';

import 'package:elio/services/robot/arm_run.dart';
import 'package:elio/services/robot/robot_controller.dart';
import 'package:elio/services/websocket_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reports from the robot reach the recorder', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.transform(WebSocketTransformer()).listen((s) {
      for (final t in [10.0, 10.1, 10.2]) {
        s.add(jsonEncode({'event': 'arm_pose', 't': t, 'servo': [75, 90, 60, 140, 80, 90 + (t - 10) * 10]}));
      }
      s.add(jsonEncode({'event': 'motion_done', 'seq': 4, 'servo': [75, 90, 60, 140, 80, 92]}));
    });
    final ws = WebSocketService()..configure('127.0.0.1', server.port), track = ArmTrack()..begin(bin: Bin.b3, massGrams: 23);
    addTearDown(ws.disconnect);
    final done = ws.robotReplies.map((m) {
      track.onMessage(m);
      return RobotReply.fromJson(m);
    }).firstWhere((r) => r != null);
    expect(await ws.connect(), isTrue);
    expect((await done.timeout(const Duration(seconds: 5)))!.seq, 4, reason: 'the first reply is the motion_done');
    expect(track.run!.points, hasLength(3));
    expect(track.run!.seconds, closeTo(0.2, 1e-9));
    expect(track.speed, greaterThan(0));
  });
}

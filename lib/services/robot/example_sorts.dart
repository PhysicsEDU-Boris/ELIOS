/// Five saved sorts for showing the physics without the robot (decision 0251). The movements were
/// recorded from the real robot code in the simulator (tools/record_arm_run.py), one for each bin;
/// the masses are example values.
library;

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'arm_run.dart';
import 'robot_controller.dart' show Bin;
import 'waste_picture.dart';

enum ExampleSort {
  leaf(Bin.organik, 3, WastePicture.dryLeaf),
  glass(Bin.anorganik, 120, WastePicture.glassBottle),
  battery(Bin.b3, 23, WastePicture.battery),
  peel(Bin.organik, 40, WastePicture.bananaPeel),
  plastic(Bin.anorganik, 15, WastePicture.plasticBottle);

  const ExampleSort(this.bin, this.grams, this.picture);
  final Bin bin;
  final double grams;
  final WastePicture picture;

  Future<ArmRun> load() async => ArmRun.fromReports(
      jsonDecode(await rootBundle.loadString('assets/control/sorts/${bin.name}.json')) as List,
      bin: bin,
      massGrams: grams);
}

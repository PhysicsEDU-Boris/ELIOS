/// Five saved sorts for showing the physics without the robot (decision 0251). The movements were
/// recorded from the real robot code in the simulator (tools/record_arm_run.py), one for each bin;
/// the masses are example values.
library;

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'arm_run.dart';
import 'robot_controller.dart' show Bin;

enum ExampleSort {
  leaf(Bin.organik, 3, 'dry_leaf'),
  glass(Bin.anorganik, 120, 'glass_bottle'),
  battery(Bin.b3, 23, 'battery'),
  peel(Bin.organik, 40, 'banana_peel'),
  plastic(Bin.anorganik, 15, 'plastic_bottle');

  const ExampleSort(this.bin, this.grams, this._art);
  final Bin bin;
  final double grams;
  final String _art;

  String get art => 'assets/illustrations/waste/$_art.svg';

  Future<ArmRun> load() async => ArmRun.fromReports(
      jsonDecode(await rootBundle.loadString('assets/control/sorts/${bin.name}.json')) as List,
      bin: bin,
      massGrams: grams);
}

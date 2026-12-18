// The five saved sorts to pick from without a robot, and the card that says what the arm is doing
// while a sort plays back (Figma 1118:66917, decision 0251). UI only.
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../l10n/l10n.dart';
import '../../../services/robot/arm_run.dart';
import '../../../services/robot/example_sorts.dart';
import '../../../theme/elio_tokens.dart';
import '../../learn/learn_ui.dart' show LearnTheme;
import '../r2_controls.dart' show withFeedback;
import 'arm_dashboard.dart' show RunMetric;
import 'arm_sim_painter.dart' show PhysicsTopic;

String exampleName(ExampleSort s) => switch (s) {
      ExampleSort.leaf => l10n.exLeaf,
      ExampleSort.glass => l10n.exGlass,
      ExampleSort.battery => l10n.exBattery,
      ExampleSort.peel => l10n.exPeel,
      ExampleSort.plastic => l10n.exPlastic,
    };

/// The graph an example opens on: the one that answers its question.
RunMetric exampleMetric(ExampleSort s) => switch (s) {
      ExampleSort.leaf => RunMetric.weight,
      ExampleSort.glass => RunMetric.torque,
      ExampleSort.battery => RunMetric.angles,
      ExampleSort.peel => RunMetric.potential,
      ExampleSort.plastic => RunMetric.pwm,
    };

Color _tint(ElioPalette p) => Color.alphaBlend(p.primary.withValues(alpha: 0.1), p.surface);

BoxDecoration _leaf(Color fill, Color edge, double big) => BoxDecoration(
      color: fill,
      border: Border.all(color: edge, width: 1.25),
      borderRadius: BorderRadius.only(
          topLeft: Radius.circular(big),
          bottomRight: Radius.circular(big),
          topRight: const Radius.circular(8),
          bottomLeft: const Radius.circular(8)),
    );

class ExampleChooser extends StatelessWidget {
  const ExampleChooser({super.key, required this.onPick});
  final ValueChanged<ExampleSort> onPick;

  static (String, String) _ask(ExampleSort s) => switch (s) {
        ExampleSort.leaf => (l10n.armPhysTabWeight, l10n.exLeafAsk),
        ExampleSort.glass => (l10n.armPhysTabTorque, l10n.exGlassAsk),
        ExampleSort.battery => (l10n.armPhysTabIk, l10n.exBatteryAsk),
        ExampleSort.peel => (l10n.dashTabEnergy, l10n.exPeelAsk),
        ExampleSort.plastic => (l10n.armPhysTabPwm, l10n.exPlasticAsk),
      };

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    Widget card(ExampleSort s) {
      final (topic, ask) = _ask(s);
      final name = exampleName(s), info = '${fmtNum(s.grams)} g → ${s.bin.label}';
      return Expanded(
        child: Semantics(
          button: true,
          label: '$name, $info. $topic. $ask',
          excludeSemantics: true,
          onTap: () => onPick(s),
          child: GestureDetector(
            key: ValueKey('example_${s.name}'),
            behavior: HitTestBehavior.opaque,
            onTap: withFeedback(() => onPick(s)),
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
              decoration: _leaf(p.surface, p.borderMedium, 26),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  SvgPicture.asset(s.picture.asset, width: 38, height: 38),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(name, style: TextStyle(color: p.textPrimary, fontSize: 13.5, height: 1.2, fontWeight: FontWeight.w700)),
                      Text(info, style: TextStyle(color: p.textSecondary, fontSize: 11.5, height: 1.3, fontWeight: FontWeight.w500)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 4),
                Text(ask, style: TextStyle(color: p.textPrimary, fontSize: 12, height: 1.3, fontWeight: FontWeight.w500)),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(color: _tint(p), borderRadius: BorderRadius.circular(11)),
                  child: Text(topic, style: TextStyle(color: p.primaryText, fontSize: 11, height: 1.2, fontWeight: FontWeight.w700)),
                ),
              ]),
            ),
          ),
        ),
      );
    }

    Widget row(List<ExampleSort> of) => IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [for (final s in of) card(s)]));
    return SingleChildScrollView(
      key: const ValueKey('dash_examples_list'),
      padding: const EdgeInsets.fromLTRB(0, 0, 5, 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
        Padding(
          padding: const EdgeInsets.only(left: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l10n.exTitle, style: TextStyle(color: p.textPrimary, fontSize: 15, height: 1.25, fontWeight: FontWeight.w700)),
            Text(l10n.exSub, style: TextStyle(color: p.textSecondary, fontSize: 12, height: 1.3)),
          ]),
        ),
        row(const [ExampleSort.leaf, ExampleSort.glass, ExampleSort.battery]),
        row(const [ExampleSort.peel, ExampleSort.plastic]),
      ]),
    );
  }
}

class StepCard extends StatelessWidget {
  const StepCard({super.key, required this.run, required this.at, required this.topic, required this.onSeek});
  final ArmRun run;
  final double at;

  /// The open graph's topic: the card says why that graph looks as it does. Null: what the arm does.
  final PhysicsTopic? topic;
  final ValueChanged<double> onSeek;

  static (String, String) _text(RunStep s, PhysicsTopic? t) => switch (s) {
        RunStep.raise => (l10n.stepRaise, switch (t) {
            null => l10n.stepRaiseWhat,
            PhysicsTopic.weight => l10n.stepRaiseWeight,
            PhysicsTopic.torque => l10n.stepRaiseTorque,
            PhysicsTopic.kinematics => l10n.stepRaiseAngles,
            PhysicsTopic.work => l10n.stepRaiseWork,
            PhysicsTopic.pwm => l10n.stepRaisePwm,
          }),
        RunStep.turn => (l10n.stepTurn, switch (t) {
            null => l10n.stepTurnWhat,
            PhysicsTopic.weight => l10n.stepTurnWeight,
            PhysicsTopic.torque => l10n.stepTurnTorque,
            PhysicsTopic.kinematics => l10n.stepTurnAngles,
            PhysicsTopic.work => l10n.stepTurnWork,
            PhysicsTopic.pwm => l10n.stepTurnPwm,
          }),
        RunStep.aim => (l10n.stepAim, switch (t) {
            null => l10n.stepAimWhat,
            PhysicsTopic.weight => l10n.stepAimWeight,
            PhysicsTopic.torque => l10n.stepAimTorque,
            PhysicsTopic.kinematics => l10n.stepAimAngles,
            PhysicsTopic.work => l10n.stepAimWork,
            PhysicsTopic.pwm => l10n.stepAimPwm,
          }),
        RunStep.release => (l10n.stepRelease, switch (t) {
            null => l10n.stepReleaseWhat,
            PhysicsTopic.weight => l10n.stepReleaseWeight,
            PhysicsTopic.torque => l10n.stepReleaseTorque,
            PhysicsTopic.kinematics => l10n.stepReleaseAngles,
            PhysicsTopic.work => l10n.stepReleaseWork,
            PhysicsTopic.pwm => l10n.stepReleasePwm,
          }),
        RunStep.turnBack => (l10n.stepTurnBack, switch (t) {
            null => l10n.stepTurnBackWhat,
            PhysicsTopic.weight => l10n.stepTurnBackWeight,
            PhysicsTopic.torque => l10n.stepTurnBackTorque,
            PhysicsTopic.kinematics => l10n.stepTurnBackAngles,
            PhysicsTopic.work => l10n.stepTurnBackWork,
            PhysicsTopic.pwm => l10n.stepTurnBackPwm,
          }),
        RunStep.lower => (l10n.stepLower, switch (t) {
            null => l10n.stepLowerWhat,
            PhysicsTopic.weight => l10n.stepLowerWeight,
            PhysicsTopic.torque => l10n.stepLowerTorque,
            PhysicsTopic.kinematics => l10n.stepLowerAngles,
            PhysicsTopic.work => l10n.stepLowerWork,
            PhysicsTopic.pwm => l10n.stepLowerPwm,
          }),
      };

  @override
  Widget build(BuildContext context) {
    final p = context.elio, steps = run.steps, i = run.stepAt(at), step = steps[i].step;
    final (title, text) = _text(step, topic);
    Widget jump(String key, IconData icon, String tip, int to) => IconButton.outlined(
          key: ValueKey(key),
          tooltip: tip,
          constraints: const BoxConstraints.tightFor(width: 36, height: 40),
          padding: EdgeInsets.zero,
          iconSize: 22,
          style: IconButton.styleFrom(backgroundColor: p.surface, side: BorderSide(color: p.borderMedium)),
          onPressed: to < 0 || to >= steps.length ? null : withFeedback(() => onSeek(steps[to].from)),
          icon: Icon(icon),
        );
    return Container(
      key: const ValueKey('step_card'),
      // Fixed, so the graphs below stay put from step to step; a small phone scrolls the text.
      height: 64,
      padding: const EdgeInsets.only(left: 10, right: 8),
      decoration: _leaf(_tint(p), p.primary.withValues(alpha: 0.45), 22),
      child: Row(children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: p.primary, shape: BoxShape.circle),
          child: Text('${step.index + 1}', style: TextStyle(color: p.onPrimary, fontSize: 14, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: SingleChildScrollView(
            key: ValueKey('step_text_${step.name}_${topic?.name}'),
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(
                TextSpan(text: title, children: [
                  TextSpan(
                      text: '   ${l10n.stepOf(step.index + 1)}',
                      style: TextStyle(color: p.textSecondary, fontSize: 11.5, fontWeight: FontWeight.w500)),
                ]),
                style: TextStyle(color: p.textPrimary, fontSize: 13, height: 1.25, fontWeight: FontWeight.w700),
              ),
              Text(text, style: TextStyle(color: p.textPrimary, fontSize: 12, height: 1.28)),
            ]),
          ),
        ),
        const SizedBox(width: 6),
        jump('step_prev', Icons.chevron_left_rounded, l10n.stepPrev, i - 1),
        const SizedBox(width: 4),
        jump('step_next', Icons.chevron_right_rounded, l10n.stepNext, i + 1),
      ]),
    );
  }
}

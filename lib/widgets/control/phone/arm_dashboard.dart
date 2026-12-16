// The arm physics Dashboard (Figma 1101:66848, decision 0247): every number of a sort as a graph, the
// details of the one that was tapped, and the bar that plays the sort back. UI only.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';

import '../../../l10n/l10n.dart';
import '../../../services/robot/arm_physics.dart';
import '../../../services/robot/arm_pose.dart' show ServoPose;
import '../../../services/robot/arm_run.dart';
import '../../../services/robot/robot_settings.dart';
import '../../../theme/elio_tokens.dart';
import '../../learn/learn_ui.dart' show LearnTheme;
import '../r2_controls.dart' show withFeedback;
import 'arm_examples.dart' show StepCard;
import 'arm_sim_painter.dart' show PhysicsTopic;

enum RunMetric {
  weight(PhysicsTopic.weight),
  torque(PhysicsTopic.torque),
  angles(PhysicsTopic.kinematics),
  potential(PhysicsTopic.work),
  kinetic(PhysicsTopic.work),
  pwm(PhysicsTopic.pwm);

  const RunMetric(this.topic);
  final PhysicsTopic topic;

  static RunMetric of(PhysicsTopic t) => values.firstWhere((m) => m.topic == t);
}

/// An equation in LaTeX, shrunk to fit; [label] is the same in plain text for screen readers.
class Equation extends StatelessWidget {
  const Equation(this.tex, {super.key, required this.label, this.size = 16, this.center = false});
  final String tex, label;
  final double size;
  final bool center;

  @override
  Widget build(BuildContext context) {
    final ink = context.elio.textPrimary;
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: center ? Alignment.center : Alignment.centerLeft,
        child: Math.tex(tex,
            textStyle: TextStyle(color: ink, fontSize: size),
            onErrorFallback: (_) => Text(label, style: TextStyle(color: ink, fontSize: size))),
      ),
    );
  }
}

/// [tex] in a colour.
String texIn(Color c, String tex) =>
    '\\textcolor{#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}}{$tex}';

/// A number for LaTeX: a bare decimal comma would get a space after it.
String texNum(num v, [int digits = 0]) => fmtNum(v, digits).replaceAll(',', '{,}');

typedef _Line = ({String name, Color color, double Function(RunPoint) y, double alpha});

/// The servo pulses the ESP32 sends, shoulder first. The base is a stepper: no pulse.
List<double> runPulses(ServoPose servo, RobotSettings settings) {
  final w = settings.wire(servo);
  return [for (final i in const [4, 3, 2, 1, 0]) servoPulseUs(w[i])];
}

class ArmDashboard extends StatefulWidget {
  const ArmDashboard({
    super.key,
    required this.run,
    required this.recording,
    required this.now,
    required this.cursor,
    required this.settings,
    required this.metric,
    required this.onOpen,
    required this.onSeek,
    required this.onMass,
  });

  /// The sort being recorded or the last one; null before the first.
  final ArmRun? run;
  final bool recording;

  /// What the numbers show: the replay's moment, the newest report, or the arm as it stands.
  final RunPoint now;

  /// Seconds into [run], while it is recorded or played back.
  final double? cursor;
  final RobotSettings settings;

  /// The opened graph; null: all of them.
  final RunMetric? metric;
  final ValueChanged<RunMetric> onOpen;

  /// A moment was picked on the open graph; null while there is nothing to play back.
  final ValueChanged<double>? onSeek;

  /// Changes the waste's mass; null while it cannot change.
  final ValueChanged<double>? onMass;

  @override
  State<ArmDashboard> createState() => _ArmDashboardState();
}

class _ArmDashboardState extends State<ArmDashboard> {
  /// Elbow first: it works hardest.
  int _servo = 1;

  static List<String> get _servoNames =>
      [l10n.armPhysShoulder, l10n.armPhysElbow, l10n.armPhysPitch, l10n.armPhysYaw, l10n.ctlGripper];

  static String _title(RunMetric m) => switch (m) {
        RunMetric.weight => l10n.dashWeight,
        RunMetric.torque => l10n.armPhysTabTorque,
        RunMetric.angles => l10n.dashAngles,
        RunMetric.potential => l10n.dashPotential,
        RunMetric.kinetic => l10n.dashKinetic,
        RunMetric.pwm => l10n.dashPwm,
      };

  (String, String, Color) _value(ElioPalette p, RunMetric m) {
    final now = widget.now;
    return switch (m) {
      RunMetric.weight => ('${fmtNum(now.f.weightN, 3)} N', '', p.errorText),
      RunMetric.torque => ('${fmtNum(now.torqueNm[0], 3)} N·m', l10n.armPhysShoulder, p.primaryText),
      RunMetric.angles => ('${fmtNum(now.alpha, 1)}°', 'α', p.primaryText),
      RunMetric.potential => ('${fmtNum(now.potentialMj, 1)} mJ', '', p.primaryText),
      RunMetric.kinetic => ('${fmtNum(now.kineticMj, 3)} mJ', '', p.errorText),
      RunMetric.pwm => ('${fmtNum(runPulses(now.servo, widget.settings)[_servo])} µs', _servoNames[_servo], p.tertiaryText),
    };
  }

  List<_Line> _lines(ElioPalette p, RunMetric m) {
    _Line line(String name, Color c, double Function(RunPoint) y, [double alpha = 1]) => (name: name, color: c, y: y, alpha: alpha);
    return switch (m) {
      RunMetric.weight => [line('F', p.errorText, (q) => q.f.weightN)],
      RunMetric.torque => [
          for (final (i, (name, c)) in [
            (l10n.armPhysShoulder, p.primaryText),
            (l10n.armPhysElbow, p.tertiaryText),
            (l10n.dashWrist, ElioTokens.answerYellow),
          ].indexed)
            line(name, c, (q) => q.torqueNm[i]),
        ],
      RunMetric.angles => [
          line('${l10n.armPhysShoulder} α', p.primaryText, (q) => q.alpha),
          line('${l10n.armPhysElbow} γ', p.errorText, (q) => q.gamma),
        ],
      RunMetric.potential => [line('Eₚ', p.primaryText, (q) => q.potentialMj)],
      RunMetric.kinetic => [line('Eₖ', p.errorText, (q) => q.kineticMj)],
      RunMetric.pwm => [
          for (final (i, c) in [p.primaryText, p.tertiaryText, ElioTokens.answerYellow, p.errorText, p.textSecondary].indexed)
            line(_servoNames[i], c, (q) => runPulses(q.servo, widget.settings)[i], i == _servo ? 1 : 0.38),
        ],
    };
  }

  static String _unit(RunMetric m) => switch (m) {
        RunMetric.weight => 'N',
        RunMetric.torque => 'N·m',
        RunMetric.angles => '°',
        RunMetric.potential || RunMetric.kinetic => 'mJ',
        RunMetric.pwm => 'µs',
      };

  Widget _chart(ElioPalette p, RunMetric m, {bool axis = false}) {
    final run = widget.run;
    if (run == null || run.points.length < 2) {
      return Center(
        child: Text(axis ? (widget.recording ? l10n.dashWaiting : l10n.dashNoRun) : '–',
            textAlign: TextAlign.center, style: TextStyle(color: p.textSecondary, fontSize: 12.5, height: 1.35)),
      );
    }
    final chart = _RunChart(
      run: run,
      recording: widget.recording,
      cursor: widget.cursor,
      lines: _lines(p, m),
      range: switch (m) { RunMetric.angles => (0, 180), RunMetric.pwm => (pulseMinUs, pulseMaxUs), _ => null },
      unit: axis ? _unit(m) : null,
      tag: (m, _servo, widget.settings),
      p: p,
    );
    final seek = widget.onSeek;
    if (!axis || seek == null) return chart;
    return LayoutBuilder(builder: (context, c) {
      void at(Offset o) => seek((o.dx / (c.maxWidth - _RunChart.axisWidth)).clamp(0.0, 1.0) * run.seconds);
      return GestureDetector(
        key: ValueKey('dash_chart_${m.name}'),
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => at(d.localPosition),
        onHorizontalDragUpdate: (d) => at(d.localPosition),
        child: chart,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    final m = widget.metric, run = widget.run, at = widget.cursor, seek = widget.onSeek;
    final graphs = m == null ? _all(p) : _detail(p, m);
    // While a sort plays back: what the robot is doing, and why, in the open graph's terms (0251).
    if (run == null || at == null || seek == null || run.steps.isEmpty) return graphs;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 7, children: [
      StepCard(run: run, at: at, topic: m?.topic, onSeek: seek),
      Expanded(child: graphs),
    ]);
  }

  BoxDecoration _box(ElioPalette p, {Color? color}) => BoxDecoration(
      color: color ?? p.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.borderMedium));

  Widget _tap(ElioPalette p, RunMetric m, {required String key, required Widget child}) {
    final (value, of, _) = _value(p, m);
    return Semantics(
      button: true,
      label: '${_title(m)}, $value $of',
      excludeSemantics: true,
      onTap: () => widget.onOpen(m),
      child: GestureDetector(
        key: ValueKey(key),
        behavior: HitTestBehavior.opaque,
        onTap: withFeedback(() => widget.onOpen(m)),
        child: child,
      ),
    );
  }

  Widget _head(ElioPalette p, RunMetric m, {double size = 16, bool named = true}) {
    final (value, of, color) = _value(p, m);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Text(value,
            key: ValueKey('dash_value_${m.name}'),
            style: TextStyle(color: color, fontSize: size, height: 1.2, fontWeight: FontWeight.w700)),
        if (named && of.isNotEmpty) Text('  $of', style: TextStyle(color: p.textSecondary, fontSize: 11.5)),
      ]),
    );
  }

  Widget _all(ElioPalette p) {
    final now = widget.now, released = now.f.massGrams == 0;
    Widget foot(RunMetric m) {
      final small = TextStyle(color: p.textSecondary, fontSize: 11.5);
      Widget text(String s) => Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: small);
      return switch (m) {
        RunMetric.torque || RunMetric.angles => FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(children: [
              for (final l in _lines(p, m)) ...[
                Container(width: 7, height: 7, decoration: BoxDecoration(color: l.color, shape: BoxShape.circle)),
                Text(' ${l.name}   ', style: small),
              ],
            ]),
          ),
        RunMetric.pwm => text(l10n.dashPickServo),
        _ when released => text(l10n.dashReleased),
        RunMetric.weight => text(l10n.dashHeld(fmtNum(now.f.massGrams))),
        RunMetric.potential => text('h = ${fmtNum(now.f.heightM * 100, 1)} cm'),
        RunMetric.kinetic => text('v = ${fmtNum(now.speed * 100, 1)} cm/s'),
      };
    }

    Widget card(RunMetric m) => Expanded(
          child: _tap(
            p,
            m,
            key: 'dash_${m.name}',
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
              decoration: _box(p),
              child: LayoutBuilder(
                builder: (context, c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(
                        child: Text(_title(m),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: p.textPrimary, fontSize: 12.5, fontWeight: FontWeight.w600))),
                    Icon(Icons.open_in_full_rounded, size: 12, color: p.textSecondary),
                  ]),
                  _head(p, m),
                  const SizedBox(height: 4),
                  Expanded(child: _chart(p, m)),
                  if (c.maxHeight > 95) ...[const SizedBox(height: 4), foot(m)],
                ]),
              ),
            ),
          ),
        );
    Widget row(List<RunMetric> of) => Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 7, children: [for (final m in of) card(m)]),
        );
    return Column(key: const ValueKey('dash_all'), spacing: 7, children: [
      row(const [RunMetric.weight, RunMetric.torque, RunMetric.angles]),
      row(const [RunMetric.potential, RunMetric.kinetic, RunMetric.pwm]),
    ]);
  }

  Widget _detail(ElioPalette p, RunMetric m) => LayoutBuilder(builder: (context, c) => _open(p, m, low: c.maxHeight < 260, tiny: c.maxHeight < 190));

  /// [low]: a small phone; the other graphs keep only their numbers. [tiny]: the step card is open on
  /// one; the tabs above still lead to the other graphs.
  Widget _open(ElioPalette p, RunMetric m, {required bool low, required bool tiny}) {
    final energy = m.topic == PhysicsTopic.work;
    final rest = [for (final o in RunMetric.values) if (o.topic != m.topic) o];
    return Column(key: ValueKey('dash_detail_${m.topic.name}'), crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 7, children: [
      Expanded(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 7, children: [
          Expanded(
            flex: 54,
            child: energy
                ? Column(spacing: 7, children: [for (final e in const [RunMetric.potential, RunMetric.kinetic]) Expanded(child: _big(p, e))])
                : _big(p, m),
          ),
          Expanded(
            flex: 46,
            child: Container(
              decoration: BoxDecoration(color: p.surfaceRaised, borderRadius: BorderRadius.circular(16)),
              clipBehavior: Clip.antiAlias,
              child: SingleChildScrollView(
                key: ValueKey('dash_text_${m.topic.name}'),
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: _text(p, m),
              ),
            ),
          ),
        ]),
      ),
      if (!tiny) SizedBox(
        height: low ? 42 : 64,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 7, children: [
          for (final o in rest)
            Expanded(
              child: _tap(
                p,
                o,
                key: 'dash_mini_${o.name}',
                child: Container(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                  decoration: _box(p),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(_title(o),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.textPrimary, fontSize: 11, height: 1.2)),
                    _head(p, o, size: 12, named: false),
                    if (!low) Expanded(child: _chart(p, o)),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    ]);
  }

  /// The open graph, with a chip for each of its lines.
  Widget _big(ElioPalette p, RunMetric m) {
    final lines = _lines(p, m), one = m.topic == PhysicsTopic.work;
    return Container(
      padding: const EdgeInsets.fromLTRB(11, 8, 8, 8),
      decoration: _box(p),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
              child: Text(_title(m),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.textPrimary, fontSize: 13, fontWeight: FontWeight.w700))),
          if (one || m == RunMetric.weight) _head(p, m, size: 14),
        ]),
        const SizedBox(height: 4),
        Expanded(child: _chart(p, m, axis: true)),
        if (!one && m != RunMetric.weight) ...[
          const SizedBox(height: 6),
          Row(spacing: 4, children: [
            for (final (i, l) in lines.indexed)
              Expanded(
                child: Semantics(
                  button: m == RunMetric.pwm,
                  selected: m == RunMetric.pwm && i == _servo,
                  child: GestureDetector(
                    key: ValueKey('dash_line_$i'),
                    behavior: HitTestBehavior.opaque,
                    onTap: m == RunMetric.pwm ? withFeedback(() => setState(() => _servo = i)) : null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
                      decoration: BoxDecoration(
                        color: m == RunMetric.pwm && i == _servo ? l.color.withValues(alpha: 0.14) : null,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: m == RunMetric.pwm && i == _servo ? l.color : p.borderMedium,
                            width: m == RunMetric.pwm && i == _servo ? 2 : 1),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(children: [
                            Container(width: 6, height: 6, decoration: BoxDecoration(color: l.color, shape: BoxShape.circle)),
                            Text(' ${l.name}', style: TextStyle(color: p.textSecondary, fontSize: 11, height: 1.2)),
                          ]),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(fmtNum(l.y(widget.now), switch (m) { RunMetric.torque => 3, RunMetric.angles => 1, _ => 0 }),
                              style: TextStyle(color: p.textPrimary, fontSize: 13, height: 1.25, fontWeight: FontWeight.w700)),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
          ]),
        ],
      ]),
    );
  }

  Widget _text(ElioPalette p, RunMetric m) {
    final now = widget.now, f = now.f;
    final red = p.errorText, green = p.primaryText, blue = p.tertiaryText;
    Widget title(String t) => Text(t, style: TextStyle(color: p.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w700));
    Widget note(String t) => Padding(
        padding: const EdgeInsets.only(top: 6), child: Text(t, style: TextStyle(color: p.textSecondary, fontSize: 12, height: 1.35)));
    Widget eq(String tex, String label, [double size = 14.5]) =>
        Padding(padding: const EdgeInsets.only(top: 6), child: Equation(tex, label: label, size: size));
    Widget row(String label, String value, [Color? c]) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(label, style: TextStyle(color: p.textSecondary, fontSize: 12))),
            const SizedBox(width: 6),
            Text(value, style: TextStyle(color: c ?? p.textPrimary, fontSize: 12, fontWeight: FontWeight.w700)),
          ]),
        );
    String n(num v, [int d = 0]) => fmtNum(v, d);
    String x(num v, int d) => texNum(v, d);
    String plus(double v) => v < 0 ? '- ${x(-v, 4)}' : '+ ${x(v, 4)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: switch (m.topic) {
        PhysicsTopic.weight => [
            title(l10n.dashForceTitle),
            eq('${texIn(red, 'F')} = ${texIn(blue, 'm')}\\,g', 'F = m × g', 18),
            eq('${texIn(red, 'F')} = ${texIn(blue, x(f.massKg, 3))} \\times ${x(gravity, 2)} = ${texIn(red, '${x(f.weightN, 3)}\\,\\mathrm{N}')}',
                'F = ${n(f.massKg, 3)} × ${n(gravity, 2)} = ${n(f.weightN, 3)} N'),
            if (widget.run?.item case final item?) row(l10n.dashItem, item),
            row(widget.run?.item == null ? l10n.dashMass : l10n.dashMassAi, '${n(f.massGrams, 0)} g', blue),
            if (widget.run != null && f.massGrams == 0) note(l10n.dashAfterRelease),
            if (widget.onMass case final onMass?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(children: [
                  Expanded(child: Text(l10n.dashChangeMass, style: TextStyle(color: p.textSecondary, fontSize: 12))),
                  for (final (key, icon, tip, by) in [
                    ('dash_mass_less', Icons.remove_rounded, l10n.armPhysMassLess, -5.0),
                    ('dash_mass_more', Icons.add_rounded, l10n.armPhysMassMore, 5.0),
                  ]) ...[
                    if (by > 0)
                      Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text('${n(widget.run!.massGrams, 0)} g',
                              key: const ValueKey('dash_mass'),
                              style: TextStyle(color: p.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w700))),
                    IconButton.outlined(
                      key: ValueKey(key),
                      tooltip: tip,
                      iconSize: 18,
                      constraints: const BoxConstraints.tightFor(width: 40, height: 40),
                      padding: EdgeInsets.zero,
                      onPressed: withFeedback(() => onMass((widget.run!.massGrams + by).clamp(1.0, 2000.0))),
                      icon: Icon(icon, color: p.textPrimary),
                    ),
                  ],
                ]),
              ),
          ],
        PhysicsTopic.torque => [
            title(l10n.dashTorqueTitle),
            eq('${texIn(green, '\\tau')} = \\left|\\textstyle\\sum_i ${texIn(blue, 'm_i')}\\,g\\,${texIn(green, 'x_i')}\\right|', 'τ = |Σ mᵢ × g × xᵢ|', 16),
            eq(
                '${texIn(green, '\\tau_{\\text{${l10n.armPhysShoulder.toLowerCase()}}}')} = \\left|${x(f.armTorqueNm, 4)} ${plus(f.wasteTorqueNm)}\\right|'
                    ' = ${texIn(green, '${x(now.torqueNm[0], 4)}\\,\\mathrm{N\\,m}')}',
                'τ = ${n(now.torqueNm[0], 4)} N·m'),
            eq('F\\,x = ${x(f.weightN, 4)} \\times ${x(f.leverM, 4)} = ${x(f.leverM * f.weightN, 4)}\\,\\mathrm{N\\,m}',
                'F × x = ${n(f.leverM * f.weightN, 4)} N·m'),
            for (final (i, j) in ArmJoint.values.indexed)
              row('${_lines(p, m)[i].name} (${j.servos} servo)', l10n.dashOfMost(n(f.jointShare(j) * 100, 0))),
            note(l10n.dashTorqueNote(n(servoStallNm, 3))),
          ],
        PhysicsTopic.kinematics => [
            title(l10n.dashIkTitle),
            eq('\\cos ${texIn(red, '\\gamma')} = \\dfrac{r^2 - L_1^2 - L_2^2}{2\\,L_1 L_2}', 'cos γ = (r² − L₁² − L₂²) ÷ (2·L₁·L₂)'),
            eq(texIn(red, '\\gamma = ${x(now.gamma, 1)}^\\circ'), 'γ = ${n(now.gamma, 1)}°'),
            eq(
                '${texIn(green, '\\alpha')} = \\mathrm{atan2}(z, x) + \\mathrm{atan2}(L_2 \\sin\\gamma,\\; L_1 + L_2 \\cos\\gamma)',
                'α = atan2(z ; x) + atan2(L₂·sin γ ; L₁ + L₂·cos γ)'),
            eq(texIn(green, '\\alpha = ${x(now.alpha, 1)}^\\circ'), 'α = ${n(now.alpha, 1)}°'),
            row('(x ; z)', '${n(f.rx, 1)} ; ${n(f.rz, 1)} mm'),
            row('L₁ ; L₂', '${n(ArmPhysics.upperMm, 1)} ; ${n(ArmPhysics.foreMm, 1)} mm'),
          ],
        PhysicsTopic.work => [
            title(l10n.dashEnergyTitle),
            eq('${texIn(green, 'E_p')} = ${texIn(blue, 'm')}\\,g\\,h', 'Eₚ = m × g × h', 16),
            eq('${texIn(green, 'E_p')} = ${x(f.weightN, 4)} \\times ${x(f.heightM, 4)} = ${texIn(green, '${x(now.potentialMj, 1)}\\,\\mathrm{mJ}')}',
                'Eₚ = ${n(f.weightN, 4)} × ${n(f.heightM, 4)} = ${n(now.potentialMj, 1)} mJ'),
            eq('${texIn(red, 'E_k')} = \\tfrac{1}{2}\\,${texIn(blue, 'm')}\\,v^2', 'Eₖ = ½ × m × v²', 16),
            eq('${texIn(red, 'E_k')} = \\tfrac{1}{2}(${x(f.massKg, 3)})(${x(now.speed, 3)})^2 = ${texIn(red, '${x(now.kineticMj, 3)}\\,\\mathrm{mJ}')}',
                'Eₖ = ½ × ${n(f.massKg, 3)} × ${n(now.speed, 3)}² = ${n(now.kineticMj, 3)} mJ'),
            eq('W = \\Delta E_p = m\\,g\\,(h - h_0)', 'W = ΔEₚ = m × g × (h − h₀)'),
            row(l10n.dashHeightRow, '${n(f.heightM * 100, 1)} cm'),
            row(l10n.dashSpeedRow, '${n(now.speed * 100, 1)} cm/s'),
            note(f.massGrams == 0
                ? l10n.dashEnergyReleased
                : now.kineticMj < 1e-4
                    ? l10n.dashEnergyStill
                    : l10n.dashEnergyRatio(n((now.potentialMj / now.kineticMj / 10).round() * 10))),
          ],
        PhysicsTopic.pwm => () {
            final us = runPulses(now.servo, widget.settings)[_servo], deg = (us - pulseMinUs) / (pulseMaxUs - pulseMinUs) * 180;
            return [
              title(l10n.dashServoTitle(_servoNames[_servo])),
              eq('${texIn(green, 't')} = 500 + \\dfrac{${texIn(blue, '\\theta')}}{180^\\circ} \\times 2000\\,\\mu\\mathrm{s}', 't = 500 + θ ÷ 180° × 2000 µs'),
              eq(
                  '${texIn(green, 't')} = 500 + \\dfrac{${texIn(blue, '${x(deg, 1)}^\\circ')}}{180^\\circ} \\times 2000 = ${texIn(green, '${x(us, 0)}\\,\\mu\\mathrm{s}')}',
                  't = 500 + ${n(deg, 1)}° ÷ 180° × 2000 = ${n(us, 0)} µs'),
              eq('D = \\dfrac{${texIn(green, 't')}}{${x(pulsePeriodUs, 0)}\\,\\mu\\mathrm{s}} = ${x(us / pulsePeriodUs * 100, 1)}\\,\\%',
                  'D = t ÷ ${n(pulsePeriodUs)} µs = ${n(us / pulsePeriodUs * 100, 1)}%'),
              row(l10n.dashServoAngle, '${n(deg, 1)}°', blue),
              if (_servo < 3) row(l10n.dashServoHolds, '${n(now.torqueNm[_servo], 3)} N·m'),
              note(l10n.dashServoTwo),
            ];
          }(),
      }..add(note(l10n.dashCommanded)),
    );
  }
}

/// One graph of a run. Its curves are built once and kept: playing the run back only moves the cursor.
class _RunChart extends StatefulWidget {
  const _RunChart({
    required this.run,
    required this.recording,
    required this.cursor,
    required this.lines,
    required this.range,
    required this.unit,
    required this.tag,
    required this.p,
  });
  final ArmRun run;
  final bool recording;
  final double? cursor;
  final List<_Line> lines;

  /// Null: from 0 to a round number above the highest point.
  final (double, double)? range;

  /// With numbers on the axes; null: the lines only.
  final String? unit;

  /// Changes when [lines] give other values for the same run.
  final Object tag;
  final ElioPalette p;

  static const axisWidth = 52.0;

  @override
  State<_RunChart> createState() => _RunChartState();
}

typedef _Curves = ({List<Path> paths, double lo, double hi, double seconds});

class _RunChartState extends State<_RunChart> {
  Object? _key;
  late _Curves _curves;

  static double _round(double v) {
    if (v <= 0) return 1;
    final unit = math.pow(10, (math.log(v) / math.ln10).floor());
    return const [1, 1.5, 2, 3, 4, 5, 6, 8, 10].map((k) => k * unit.toDouble()).firstWhere((k) => k >= v * 0.999);
  }

  _Curves _build(Size plot) {
    final points = widget.run.points;
    final key = (widget.run, points.length, plot, widget.recording, widget.tag);
    if (key == _key) return _curves;
    _key = key;
    final values = [for (final l in widget.lines) [for (final q in points) l.y(q)]];
    final (lo, hi) = widget.range ?? (0.0, _round(values.fold(0.0, (m, v) => v.fold(m, math.max))));
    final seconds = widget.recording ? math.max(60.0, widget.run.seconds) : widget.run.seconds;
    return _curves = (
      paths: [
        for (final v in values)
          Path()
            ..addPolygon([
              for (final (i, y) in v.indexed)
                Offset(points[i].t / seconds * plot.width, plot.height * (1 - ((y - lo) / (hi - lo)).clamp(0.0, 1.0))),
            ], false),
      ],
      lo: lo,
      hi: hi,
      seconds: seconds,
    );
  }

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _RunChartPainter(widget, _build, widget.run.points.length)));
}

class _RunChartPainter extends CustomPainter {
  _RunChartPainter(this.w, this.build, this.count);
  final _RunChart w;
  final _Curves Function(Size plot) build;
  final int count;

  @override
  void paint(Canvas canvas, Size size) {
    final axis = w.unit != null, p = w.p;
    final plot = Size(size.width - (axis ? _RunChart.axisWidth : 0), size.height - 6 - (axis ? 15 : 0));
    if (plot.width <= 4 || plot.height <= 4) return;
    final c = build(plot);
    canvas.translate(0, 3);
    final grid = Paint()..color = p.borderMedium;
    for (final share in plot.height < 34 ? const [0.0, 1.0] : const [0.0, 0.5, 1.0]) {
      final y = plot.height * (1 - share);
      canvas.drawLine(Offset(0, y), Offset(plot.width, y), grid);
      if (axis) {
        final v = c.lo + (c.hi - c.lo) * share, digits = c.hi < 0.1 ? 3 : (c.hi < 1 ? 2 : (c.hi < 10 ? 1 : 0));
        _say(canvas, '${fmtNum(v, digits)}${share == 1 ? ' ${w.unit}' : ''}', Offset(plot.width + 4, y), _RunChart.axisWidth - 4, middle: true);
      }
    }
    final released = w.run.releasedAt;
    if (axis) {
      _say(canvas, '0', Offset(0, plot.height + 2), 20);
      _say(canvas, '${fmtNum(c.seconds)} s', Offset(plot.width - 24, plot.height + 2), 40);
      if (released != null) {
        final x = released / c.seconds * plot.width;
        for (var y = 0.0; y < plot.height; y += 6) {
          canvas.drawLine(Offset(x, y), Offset(x, y + 3), Paint()..color = p.textSecondary);
        }
        _say(canvas, l10n.dashReleaseMark, Offset((x - 18).clamp(12, plot.width - 70), plot.height + 2), 60);
      }
    }
    final at = w.cursor;
    final split = at != null && !w.recording;
    void curves(double alpha) {
      for (final (i, path) in c.paths.indexed) {
        canvas.drawPath(
            path,
            Paint()
              ..color = w.lines[i].color.withValues(alpha: w.lines[i].alpha * alpha)
              ..style = PaintingStyle.stroke
              ..strokeWidth = axis ? 2.4 : 2
              ..strokeJoin = StrokeJoin.round);
      }
    }

    if (split) curves(0.3);
    final x = at == null ? plot.width : at / c.seconds * plot.width;
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(-3, -3, split ? x : plot.width + 3, plot.height + 3));
    curves(1);
    canvas.restore();
    if (at == null) return;
    canvas.drawLine(
        Offset(x, -2),
        Offset(x, plot.height + 2),
        Paint()
          ..color = p.textPrimary
          ..strokeWidth = 1.6);
    final q = w.run.points[w.run.indexAt(at)];
    for (final l in w.lines) {
      final y = plot.height * (1 - ((l.y(q) - c.lo) / (c.hi - c.lo)).clamp(0.0, 1.0));
      canvas
        ..drawCircle(Offset(x, y), 5, Paint()..color = p.surface)
        ..drawCircle(Offset(x, y), 3.5, Paint()..color = l.color);
    }
  }

  void _say(Canvas canvas, String text, Offset at, double width, {bool middle = false}) {
    final t = TextPainter(
      text: TextSpan(text: text, style: ElioTokens.bodySmall.copyWith(color: w.p.textSecondary, fontSize: 10, height: 1.2)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(maxWidth: width);
    t
      ..paint(canvas, middle ? at - Offset(0, t.height / 2) : at)
      ..dispose();
  }

  @override
  bool shouldRepaint(_RunChartPainter old) =>
      old.count != count ||
      old.w.run != w.run ||
      old.w.recording != w.recording ||
      old.w.cursor != w.cursor ||
      old.w.tag != w.tag ||
      old.w.unit != w.unit ||
      old.w.p != w.p;
}

String runPhaseName(RunPhase phase) => switch (phase) {
      RunPhase.toBin => l10n.dashPhaseBin,
      RunPhase.release => l10n.dashPhaseRelease,
      RunPhase.home => l10n.dashPhaseHome,
    };

/// Plays a recorded sort back.
class ReplayBar extends StatelessWidget {
  const ReplayBar({
    super.key,
    required this.run,
    required this.title,
    required this.at,
    required this.playing,
    required this.speed,
    required this.onSeek,
    required this.onPlay,
    required this.onSpeed,
    required this.onClose,
  });
  final ArmRun run;

  /// The waste and its bin; the step card beside it says what the arm is doing.
  final String title;
  final double at, speed;
  final bool playing;
  final ValueChanged<double> onSeek;
  final VoidCallback onPlay, onSpeed, onClose;

  static String clock(double s) => '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60 ~/ 1).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    final cuts = [for (final s in run.steps.skip(1)) s.from / run.seconds];
    Widget key(String k, IconData icon, String tip, VoidCallback onTap, {bool main = false}) => IconButton(
          key: ValueKey(k),
          tooltip: tip,
          constraints: const BoxConstraints.tightFor(width: 40, height: 40),
          padding: EdgeInsets.zero,
          iconSize: 22,
          style: IconButton.styleFrom(
            backgroundColor: main ? p.primary : p.surface,
            side: main ? null : BorderSide(color: p.borderMedium),
          ),
          onPressed: withFeedback(onTap),
          icon: Icon(icon, color: main ? p.onPrimary : p.textPrimary),
        );
    Widget chip(String k, String text, String tip, VoidCallback onTap) => Semantics(
          button: true,
          label: tip,
          excludeSemantics: true,
          onTap: onTap,
          child: GestureDetector(
            key: ValueKey(k),
            behavior: HitTestBehavior.opaque,
            onTap: withFeedback(onTap),
            child: Container(
              height: 40,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: p.borderMedium)),
              child: Text(text, style: TextStyle(color: p.textPrimary, fontSize: 13, fontWeight: FontWeight.w700)),
            ),
          ),
        );
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Expanded(
          child: Text(title,
              key: const ValueKey('replay_title'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: p.textPrimary, fontSize: 13, fontWeight: FontWeight.w700)),
        ),
        Text('${clock(at)} / ${clock(run.seconds)}',
            key: const ValueKey('replay_time'), style: TextStyle(color: p.textSecondary, fontSize: 12, fontWeight: FontWeight.w600)),
      ]),
      SizedBox(
        height: 24,
        child: SliderTheme(
          data: SliderThemeData(
            trackHeight: 6,
            trackShape: _PhaseTrack(cuts, p.primary, p.borderMedium),
            thumbColor: p.primary,
            overlayShape: SliderComponentShape.noOverlay,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
          ),
          child: Slider(
            key: const ValueKey('replay_slider'),
            value: at.clamp(0, run.seconds),
            max: run.seconds,
            semanticFormatterCallback: (v) => '${l10n.dashTime} ${clock(v)}',
            onChanged: onSeek,
          ),
        ),
      ),
      const SizedBox(height: 2),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(spacing: 7, children: [
          key('replay_start', Icons.skip_previous_rounded, l10n.dashToStart, () => onSeek(0)),
          key('replay_back', Icons.replay_5_rounded, l10n.dashBack5, () => onSeek(math.max(0, at - 5))),
          key('replay_play', playing ? Icons.pause_rounded : Icons.play_arrow_rounded, playing ? l10n.dashPause : l10n.dashPlay, onPlay, main: true),
          key('replay_next', Icons.forward_5_rounded, l10n.dashNext5, () => onSeek(math.min(run.seconds, at + 5))),
          chip('replay_speed', '${speed == 0.5 ? fmtNum(0.5, 1) : fmtNum(speed)}×', l10n.dashSpeed(speed == 0.5 ? fmtNum(0.5, 1) : fmtNum(speed)), onSpeed),
          chip('replay_close', l10n.dashCloseReplay, l10n.dashCloseReplay, onClose),
        ]),
      ),
    ]);
  }
}

/// The slider's track, cut where the sort's next step begins.
class _PhaseTrack extends SliderTrackShape with BaseSliderTrackShape {
  const _PhaseTrack(this.cuts, this.done, this.rest);
  final List<double> cuts;
  final Color done, rest;

  @override
  void paint(PaintingContext context, Offset offset,
      {required RenderBox parentBox,
      required SliderThemeData sliderTheme,
      required Animation<double> enableAnimation,
      required Offset thumbCenter,
      Offset? secondaryOffset,
      bool isEnabled = false,
      bool isDiscrete = false,
      required TextDirection textDirection}) {
    final r = getPreferredRect(parentBox: parentBox, offset: offset, sliderTheme: sliderTheme);
    final ends = [0.0, ...cuts, 1.0];
    for (var i = 0; i + 1 < ends.length; i++) {
      final part = Rect.fromLTRB(r.left + r.width * ends[i] + (i == 0 ? 0 : 1.5), r.top, r.left + r.width * ends[i + 1] - 1.5, r.bottom);
      if (part.width <= 0) continue;
      final shape = RRect.fromRectAndRadius(part, const Radius.circular(3));
      context.canvas
        ..drawRRect(shape, Paint()..color = rest)
        ..save()
        ..clipRect(Rect.fromLTRB(r.left, r.top, thumbCenter.dx, r.bottom))
        ..drawRRect(shape, Paint()..color = done)
        ..restore();
    }
  }
}

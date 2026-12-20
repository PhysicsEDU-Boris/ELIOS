// "Arm physics" (Figma 1076:65932, decision 0246): full screen over the Control screen. The arm from
// the side, following the commanded pose, beside a scrolling explanation with the live numbers. The
// arm controls wait behind the green tab on the left edge. UI only: it sends nothing itself.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;

import '../../../l10n/l10n.dart';
import '../../../services/robot/arm_physics.dart';
import '../../../services/robot/arm_pose.dart';
import '../../../services/robot/arm_run.dart';
import '../../../services/robot/example_sorts.dart';
import '../../../services/robot/robot_settings.dart';
import '../../../services/robot/waste_picture.dart';
import '../../../theme/elio_tokens.dart';
import '../../learn/learn_ui.dart' show LearnTheme;
import '../r2_controls.dart' show controlFeedback, withFeedback;
import 'arm_dashboard.dart';
import 'arm_examples.dart';
import 'arm_model_painter.dart';
import 'arm_sim_painter.dart';

/// What the simulator is showing.
enum ArmSimSource { robot, moving, unknown, simulation }

/// The green tab on a screen edge that opens or closes a panel ("Arm physics", "Arm").
class EdgeTab extends StatelessWidget {
  const EdgeTab({super.key, required this.label, required this.semantic, required this.right, required this.pointsRight, required this.onTap});
  final String label, semantic;

  /// On the right screen edge; else on the left.
  final bool right;

  /// Where the chevron points.
  final bool pointsRight;
  final VoidCallback onTap;

  static const size = Size(40, 158);

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    const r = Radius.circular(20);
    final shape = right ? const BorderRadius.horizontal(left: r) : const BorderRadius.horizontal(right: r);
    return Semantics(
      button: true,
      label: semantic,
      excludeSemantics: true,
      onTap: onTap,
      child: Container(
        width: size.width,
        height: size.height,
        decoration: BoxDecoration(
          color: p.primary,
          borderRadius: shape,
          boxShadow: [BoxShadow(color: p.primaryActive, offset: const Offset(0, 4))],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: shape,
            onTap: withFeedback(onTap),
            enableFeedback: false,
            child: Column(children: [
              const SizedBox(height: 8),
              Icon(pointsRight ? Icons.chevron_right_rounded : Icons.chevron_left_rounded, color: p.onPrimary, size: 26),
              Expanded(
                child: RotatedBox(
                  quarterTurns: 3,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(label, style: TextStyle(color: p.onPrimary, fontSize: 14, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class ArmPhysicsView extends StatefulWidget {
  const ArmPhysicsView({
    super.key,
    required this.servo,
    required this.track,
    required this.source,
    required this.frame,
    required this.controls,
    this.itemName,
    this.itemMassGrams,
    this.settings = const RobotSettings(),
    required this.stop,
    required this.onClose,
  });

  /// The arm's pose, servo degrees (ArmPose.goal).
  final ServoPose servo;

  /// The robot's live position and the last sort's recording (0247).
  final ArmTrack track;
  final ArmSimSource source;
  final Uint8List? frame;

  /// The locked item with its mass from Gemini; null without one.
  final String? itemName;
  final double? itemMassGrams;

  /// The servos' trim and invert: the pulses follow the angle the ESP32 really gets.
  final RobotSettings settings;

  /// The arm card's content: status, sliders, base, STOP and keys.
  final Widget controls;

  /// STOP (GO after a stop), shown on the simulator while the arm card is closed; null hides it.
  final Widget? stop;
  final VoidCallback onClose;

  @override
  State<ArmPhysicsView> createState() => _ArmPhysicsViewState();
}

class _ArmPhysicsViewState extends State<ArmPhysicsView> with SingleTickerProviderStateMixin {
  static const _slide = Duration(milliseconds: 280);
  static final _home = ArmPhysics(armHome, massGrams: 0);

  /// Kept while the pose is the same: a new list would restart the arm's animation on every video frame.
  late ServoPose _servo = _pose;
  late double _mass = widget.itemMassGrams ?? defaultMassGrams;

  /// [_mass] comes from Gemini, not set by hand.
  late bool _fromAi = widget.itemMassGrams != null;
  bool _card = false;

  /// The Dashboard in place of the explanation, and the graph opened in it.
  bool _dash = false;
  RunMetric? _metric;

  /// Seconds into the recorded sort while it is played back. The arm follows every frame; the graphs
  /// and numbers follow the reports, 10 a second ([_shown]).
  final _at = ValueNotifier<double>(0);
  bool _replay = false;
  int _shown = 0;
  double _speed = 1;

  /// The saved example being played, with its mass as changed by hand (0251).
  ({ExampleSort sort, ArmRun run})? _example;

  /// "Examples" was tapped: the five examples in place of the last sort's graphs.
  bool _choosing = false;

  /// What the graphs and the replay show: the example, else the robot's sort.
  ArmRun? get _run => _example?.run ?? widget.track.run;
  bool get _chooser => !_replay && !widget.track.recording && _metric == null && (_choosing || widget.track.run == null);
  Duration _last = Duration.zero;
  late final Ticker _ticker;

  /// The robot's own report while there is one: the commanded goal is only where the arm will end.
  bool get _live => widget.source != ArmSimSource.simulation && widget.track.live != null;
  ServoPose get _pose => _live ? widget.track.live! : widget.servo;

  /// What the gripper holds: the example, the recorded sort's item, else the scanned one.
  WastePicture? get _picture =>
      _example?.sort.picture ?? WastePicture.of(_replay || widget.track.recording ? _run?.item : widget.itemName);

  /// What every number shows.
  RunPoint get _now {
    final run = _run;
    if (_replay) return run!.points[_shown];
    if (widget.track.recording && run!.points.isNotEmpty) return run.points.last;
    // On the Dashboard a finished sort has left the gripper empty.
    return RunPoint(0, _servo, massGrams: _dash && run != null && !widget.track.recording ? 0 : _mass, speed: widget.track.speed);
  }

  void _tick(Duration now) {
    final run = _run!, step = (now - _last).inMicroseconds / 1e6 * _speed;
    _last = now;
    _seek(math.min(run.seconds, _at.value + step));
    if (_at.value >= run.seconds) setState(_ticker.stop);
  }

  void _seek(double t) {
    _at.value = t;
    final i = _run!.indexAt(t);
    if (i != _shown || !_replay) {
      setState(() {
        _shown = i;
        _replay = true;
      });
    }
  }

  void _play() {
    if (_ticker.isActive) return setState(_ticker.stop);
    _last = Duration.zero;
    if (_at.value >= _run!.seconds) _seek(0);
    _ticker.start();
    setState(() {});
  }

  /// An example ends back at the five.
  void _endReplay() {
    _ticker.stop();
    _replay = false;
    if (_example != null) {
      _example = null;
      _choosing = true;
      _metric = null;
    }
  }

  Future<void> _playExample(ExampleSort sort) async {
    final run = await sort.load();
    if (!mounted || !_dash || _card || !_chooser) return;
    _example = (sort: sort, run: run);
    _metric = exampleMetric(sort);
    _seek(0);
    _play();
  }

  void _setMass(double grams) {
    final e = _example;
    if (e == null) return widget.track.setMass(grams);
    setState(() => _example = (sort: e.sort, run: e.run.withMass(grams)));
  }

  void _onTrack() {
    if (widget.track.recording) {
      _endReplay(); // the robot is sorting: show that
      _choosing = false;
    }
    setState(_follow);
  }

  void _follow() {
    if (!listEquals(_servo, _pose)) _servo = _pose;
  }

  ArmView _view = armSideView;
  PhysicsTopic _topic = PhysicsTopic.weight;
  final _scroll = ScrollController();
  final _sections = {for (final t in PhysicsTopic.values) t: GlobalKey()};
  final _panel = GlobalKey();

  /// A tab was tapped: its scroll must not pick the sections it passes.
  bool _jumping = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    widget.track.addListener(_onTrack);
    if (WastePictures.loaded.length < WastePicture.values.length) {
      WastePictures.load().then((_) {
        if (mounted) setState(() {});
      });
    }
    if (ArmModel.loaded == null) {
      ArmModel.load().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  /// Half a degree a pixel: what is near the viewer follows the finger.
  void _orbit(DragUpdateDetails d) => setState(() => _view = (
        turn: (_view.turn - d.delta.dx * 0.5 + 180) % 360 - 180,
        tilt: (_view.tilt + d.delta.dy * 0.5).clamp(0.0, 85.0),
      ));

  @override
  void didUpdateWidget(ArmPhysicsView old) {
    super.didUpdateWidget(old);
    if (old.track != widget.track) {
      old.track.removeListener(_onTrack);
      widget.track.addListener(_onTrack);
      _endReplay();
    }
    _follow();
    if (widget.itemMassGrams != null && (widget.itemMassGrams != old.itemMassGrams || widget.itemName != old.itemName)) {
      _mass = widget.itemMassGrams!;
      _fromAi = true;
    }
  }

  @override
  void dispose() {
    widget.track.removeListener(_onTrack);
    _ticker.dispose();
    _at.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Duration _time(Duration d) => MediaQuery.disableAnimationsOf(context) ? Duration.zero : d;

  Future<void> _open(PhysicsTopic t) async {
    controlFeedback();
    if (_dash) return setState(() => _metric = RunMetric.of(t));
    setState(() => _topic = t);
    final section = _sections[t]!.currentContext;
    if (section == null) return;
    _jumping = true;
    await Scrollable.ensureVisible(section, duration: _time(const Duration(milliseconds: 260)), curve: Curves.easeOut);
    _jumping = false;
  }

  bool _onScroll(ScrollNotification n) {
    if (_jumping || n.metrics.axis != Axis.vertical || n is! ScrollUpdateNotification) return false;
    final panel = _panel.currentContext?.findRenderObject() as RenderBox?;
    if (panel == null) return false;
    final top = panel.localToGlobal(Offset.zero).dy;
    var now = PhysicsTopic.weight;
    for (final t in PhysicsTopic.values) {
      final box = _sections[t]!.currentContext?.findRenderObject() as RenderBox?;
      if (box != null && box.localToGlobal(Offset.zero).dy - top <= panel.size.height * 0.35) now = t;
    }
    if (now != _topic) setState(() => _topic = now);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    final inset = MediaQuery.paddingOf(context);
    final now = _now, dash = _dash && !_card;
    return Material(
      key: const ValueKey('arm_physics'),
      color: p.background,
      child: LayoutBuilder(builder: (context, c) {
        final edge = math.max(inset.left, 14.0);
        final cardWidth = math.min(edge + 302, c.maxWidth * 0.46);
        final closedLeft = math.max(inset.left + 8, EdgeTab.size.width + 8);
        return Stack(children: [
          AnimatedPadding(
            duration: _time(_slide),
            curve: Curves.easeOut,
            padding: EdgeInsets.fromLTRB(_card ? cardWidth + EdgeTab.size.width + 8 : closedLeft, 10, math.max(inset.right, 12), 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(flex: dash ? 38 : 51, child: _simulator(p)),
              const SizedBox(width: 8),
              if (_card) SizedBox(width: math.min(144, c.maxWidth * 0.15), child: _values(p, now.f)) else Expanded(flex: dash ? 62 : 49, child: _explanation(p, now)),
            ]),
          ),
          AnimatedPositioned(
            duration: _time(_slide),
            curve: Curves.easeOut,
            left: _card ? 0 : -cardWidth,
            top: 0,
            bottom: 0,
            width: cardWidth + EdgeTab.size.width,
            child: Row(children: [
              // Off screen while closed: out of reach for touches and screen readers too.
              ExcludeSemantics(
                excluding: !_card,
                child: Container(
                  key: const ValueKey('physics_arm_card'),
                  width: cardWidth,
                  height: double.infinity,
                  padding: EdgeInsets.fromLTRB(edge, 8, 12, 10),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: const BorderRadius.horizontal(right: Radius.circular(28)),
                    border: Border.all(color: p.borderSubtle),
                  ),
                  child: widget.controls,
                ),
              ),
              Align(
                alignment: const Alignment(0, 0.72),
                child: EdgeTab(
                  key: const ValueKey('physics_arm_tab'),
                  label: l10n.ctlArmTab,
                  semantic: _card ? l10n.armPhysHideArm : l10n.armPhysShowArm,
                  right: false,
                  pointsRight: !_card,
                  // The arm card moves the real arm: no playback beside it.
                  onTap: () => setState(() {
                    _card = !_card;
                    if (_card) _endReplay();
                  }),
                ),
              ),
            ]),
          ),
        ]);
      }),
    );
  }

  Widget _pill(ElioPalette p, Widget child, {EdgeInsets padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 5)}) => DecoratedBox(
        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(9999), border: Border.all(color: p.borderSubtle)),
        child: Padding(padding: padding, child: child),
      );

  Widget _simulator(ElioPalette p) {
    final dash = _dash && !_card, now = _now;
    final topic = dash ? _metric?.topic ?? PhysicsTopic.weight : _topic;
    final (dot, text) = _replay ? (ElioTokens.answerYellow, _example == null ? l10n.dashReplaying : l10n.exPlaying) : switch (widget.source) {
      ArmSimSource.robot => (p.primary, l10n.armPhysFollowing),
      ArmSimSource.moving => (p.primary, l10n.armPhysMoving),
      ArmSimSource.unknown => (p.error, l10n.armPhysUnknown),
      ArmSimSource.simulation => (ElioTokens.answerYellow, l10n.armPhysSimOnly),
    };
    Widget step(String key, IconData icon, String label, double by) {
      final next = (_mass + by).clamp(1.0, 2000.0);
      return IconButton.outlined(
        key: ValueKey(key),
        tooltip: label,
        iconSize: 18,
        constraints: const BoxConstraints.tightFor(width: 40, height: 40),
        padding: EdgeInsets.zero,
        onPressed: next == _mass ? null : withFeedback(() => setState(() {
                  _mass = next;
                  _fromAi = false;
                })),
        icon: Icon(icon, color: p.textPrimary),
      );
    }

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: p.surfaceRaised, borderRadius: BorderRadius.circular(24), border: Border.all(color: p.borderSubtle)),
      child: Stack(children: [
        Positioned.fill(
          bottom: dash ? 62 : 0, // the bar below covers the rest
          child: _replay
              ? ValueListenableBuilder<double>(
                  valueListenable: _at, builder: (context, t, _) => _arm(p, _run!.servoAt(t), now.f.massGrams, topic))
              : TweenAnimationBuilder<ServoPose>(
                  tween: _PoseTween(end: _servo),
                  // Reports come every 100 ms: glide from one to the next.
                  duration: _time(Duration(milliseconds: _live ? 120 : 250)),
                  builder: (context, servo, _) => _arm(p, servo, now.f.massGrams, topic),
                ),
        ),
        Positioned(
          left: 10,
          top: 9,
          right: _replay ? 10 : 128,
          child: Align(
            alignment: Alignment.topLeft,
            child: _pill(
              p,
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(text,
                      key: const ValueKey('physics_source'),
                      maxLines: 2,
                      style: TextStyle(color: p.textPrimary, fontSize: 12.5, height: 1.2, fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
          ),
        ),
        if (!_replay) Positioned(
          right: 10,
          top: 9,
          width: 112,
          height: 63,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
                color: p.borderMedium, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.surface, width: 2.5)),
            child: widget.frame == null
                ? Center(
                    child: Text(l10n.armPhysCameraOff,
                        textAlign: TextAlign.center, style: TextStyle(color: p.textSecondary, fontSize: 11, fontWeight: FontWeight.w600)))
                : Image.memory(widget.frame!, fit: BoxFit.cover, gaplessPlayback: true),
          ),
        ),
        // The open arm card leaves no room for it; the values beside it hold the pulse.
        if (_topic == PhysicsTopic.pwm && !_card && !dash) Positioned(right: 10, top: 82, child: _signal(p)),
        if (widget.stop != null && !_card && !dash) Positioned(left: 12, bottom: 12, child: widget.stop!),
        if (dash) Positioned(left: 8, right: 8, bottom: 8, child: _dashBar(p)),
        Positioned(
          left: widget.stop != null && !_card && !dash ? 74 : 12,
          bottom: dash ? 122 : 9,
          child: IconButton.filled(
            key: const ValueKey('physics_view'),
            tooltip: _view == armSideView ? l10n.armPhysView3d : l10n.armPhysViewSide,
            iconSize: 20,
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            padding: EdgeInsets.zero,
            style: IconButton.styleFrom(backgroundColor: p.surface, side: BorderSide(color: p.borderSubtle)),
            onPressed: withFeedback(() => setState(() => _view = _view == armSideView ? armCornerView : armSideView)),
            icon: Icon(_view == armSideView ? Icons.view_in_ar_rounded : Icons.straighten_rounded, color: p.textPrimary),
          ),
        ),
        if (!dash) Positioned(
          right: 8,
          bottom: 7,
          child: _pill(
            p,
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text(_fromAi ? l10n.armPhysMassAi : l10n.armPhysMass,
                  key: const ValueKey('mass_source'), style: TextStyle(color: p.textSecondary, fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(width: 6),
              step('mass_less', Icons.remove_rounded, l10n.armPhysMassLess, -5),
              SizedBox(
                width: 50,
                child: Text('${fmtNum(_mass)} g',
                    key: const ValueKey('mass_value'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w700)),
              ),
              step('mass_more', Icons.add_rounded, l10n.armPhysMassMore, 5),
            ]),
            padding: const EdgeInsets.fromLTRB(12, 2, 2, 2),
          ),
        ),
      ]),
    );
  }

  Widget _arm(ElioPalette p, ServoPose servo, double grams, PhysicsTopic topic) {
    final at = ArmPhysics(servo, massGrams: grams);
    return Semantics(
      label: l10n.armPhysSimLabel(fmtNum(at.rx / 10, 1), fmtNum(at.heightM * 100, 1)),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanUpdate: _orbit,
        child: RepaintBoundary(
          child: CustomPaint(
              key: const ValueKey('arm_sim'),
              size: Size.infinite,
              painter: ArmSimPainter(physics: at, home: _home, topic: topic, p: p, model: ArmModel.loaded, view: _view, overBar: _dash && !_card, item: WastePictures.loaded[_picture])),
        ),
      ),
    );
  }

  /// Under the Dashboard's arm: the sort going on, the last one with Replay, or the playback keys.
  /// STOP is always in it while the robot's arm may move.
  Widget _dashBar(ElioPalette p) {
    final track = widget.track, run = _run;
    Widget lines(String title, String sub) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              key: const ValueKey('dash_bar'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: p.textPrimary, fontSize: 13, height: 1.25, fontWeight: FontWeight.w700)),
          if (sub.isNotEmpty) Text(sub, style: TextStyle(color: p.textSecondary, fontSize: 12, height: 1.35)),
        ]);
    final stop = widget.stop;
    final Widget body;
    if (_replay) {
      body = ReplayBar(
        run: run!,
        title: '${_example == null ? run.item ?? l10n.dashItem : exampleName(_example!.sort)} → ${run.bin.label}',
        at: run.points[_shown].t,
        playing: _ticker.isActive,
        speed: _speed,
        onSeek: _seek,
        onPlay: _play,
        onSpeed: () => setState(() => _speed = _speed == 1 ? 2 : (_speed == 2 ? 0.5 : 1)),
        onClose: () => setState(_endReplay),
      );
    } else if (track.recording) {
      body = run!.points.isEmpty
          ? lines(l10n.dashWaiting, '')
          : lines(runPhaseName(run.points.last.phase), l10n.dashSorting(fmtNum(run.seconds)));
    } else if (run == null) {
      body = lines(l10n.exNoRun, l10n.exNoRunSub);
    } else {
      body = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 6, children: [
        lines(l10n.dashLastRun(run.item ?? l10n.dashItem, run.bin.label),
            l10n.dashRunInfo(fmtNum(run.seconds, 1), fmtNum(run.massGrams))),
        Row(spacing: 6, children: [
          Expanded(child: FilledButton.icon(
          key: const ValueKey('dash_replay'),
          style: FilledButton.styleFrom(
              backgroundColor: p.primary, foregroundColor: p.onPrimary, minimumSize: const Size(0, 40), shape: const StadiumBorder(), padding: EdgeInsets.zero),
          onPressed: withFeedback(() {
            _choosing = false;
            _seek(0);
            _play();
          }),
          icon: const Icon(Icons.replay_rounded, size: 20),
          label: FittedBox(child: Text(l10n.dashReplay, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700))),
        )),
          OutlinedButton(
            key: const ValueKey('dash_examples'),
            style: OutlinedButton.styleFrom(
                foregroundColor: p.textPrimary,
                side: BorderSide(color: p.borderMedium),
                minimumSize: const Size(0, 40),
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 12)),
            onPressed: withFeedback(() => setState(() {
                  _choosing = true;
                  _metric = null;
                })),
            child: Text(l10n.exButton, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          ),
        ]),
      ]);
    }
    return Container(
      constraints: const BoxConstraints(minHeight: 72),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(20)),
      child: Row(children: [Expanded(child: body), if (stop != null) ...[const SizedBox(width: 8), stop]]),
    );
  }

  /// The five servos, shoulder first, with the angle the ESP32 gets. The base is a stepper: no pulse.
  List<(String, String, double)> get _pulses {
    final w = widget.settings.wire(_now.servo);
    return [
      ('shoulder', l10n.armPhysShoulder, w[4]),
      ('elbow', l10n.armPhysElbow, w[3]),
      ('pitch', l10n.armPhysPitch, w[2]),
      ('yaw', l10n.armPhysYaw, w[1]),
      ('gripper', l10n.ctlGripper, w[0]),
    ];
  }

  Widget _signal(ElioPalette p) {
    final us = servoPulseUs(_pulses.first.$3);
    return Container(
      width: 150,
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
      decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.borderSubtle)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(l10n.armPhysSignal, style: TextStyle(color: p.textSecondary, fontSize: 11.5)),
        const SizedBox(height: 6),
        SizedBox(width: double.infinity, height: 24, child: CustomPaint(painter: PulseTrainPainter(duty: us / pulsePeriodUs, color: p.primary))),
        const SizedBox(height: 5),
        Text(l10n.armPhysEvery(fmtNum(us / 1000, 2)),
            style: TextStyle(color: p.primaryText, fontSize: 12, fontWeight: FontWeight.w700)),
      ]),
    );
  }

  /// The live numbers, in place of the explanation while the arm card is open.
  Widget _values(ElioPalette p, ArmPhysics f) => _panelCard(
        p,
        LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight),
              child: Column(
                key: const ValueKey('physics_values'),
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (label, value, color) in _topic == PhysicsTopic.pwm ? [
                    for (final (_, name, deg) in _pulses) ('$name ${fmtNum(deg, 1)}°', '${fmtNum(servoPulseUs(deg))} µs', p.primaryText),
                  ] : [
                    (l10n.armPhysForceRow, '${fmtNum(f.weightN, 3)} N', p.errorText),
                    (l10n.armPhysLever, '${fmtNum(f.leverM * 100, 1)} cm', p.primaryText),
                    ('${l10n.armPhysTabTorque} τ', '${fmtNum(f.torqueNm, 3)} N·m', p.primaryText),
                    (l10n.armPhysShoulder, '${fmtNum(f.shoulderServo, 1)}°', p.tertiaryText),
                    (l10n.armPhysElbow, '${fmtNum(f.elbowServo, 1)}°', p.tertiaryText),
                    ('${l10n.armPhysTabWork} W', '${fmtNum(f.workJ, 4)} J', p.textPrimary),
                    (l10n.armPhysPulse, '${fmtNum(servoPulseUs(_pulses.first.$3))} µs', p.textPrimary),
                  ])
                    MergeSemantics(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(label, style: TextStyle(color: p.textSecondary, fontSize: 11.5)),
                          FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(value, style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w700))),
                        ]),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const EdgeInsets.fromLTRB(14, 12, 6, 12),
      );

  Widget _panelCard(ElioPalette p, Widget child, EdgeInsets padding) => Container(
        clipBehavior: Clip.antiAlias,
        padding: padding,
        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(24), border: Border.all(color: p.borderSubtle)),
        child: child,
      );

  Widget _explanation(ElioPalette p, RunPoint now) {
    final shown = _dash ? _metric?.topic : _topic;
    final names = {
      PhysicsTopic.weight: l10n.armPhysTabWeight,
      PhysicsTopic.torque: l10n.armPhysTabTorque,
      PhysicsTopic.kinematics: l10n.armPhysTabIk,
      PhysicsTopic.work: l10n.dashTabEnergy,
      PhysicsTopic.pwm: l10n.armPhysTabPwm,
    };
    return _panelCard(
      p,
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          FilledButton.icon(
            key: const ValueKey('physics_dashboard'),
            style: FilledButton.styleFrom(
              backgroundColor: _dash && _metric == null ? p.textPrimary : p.surface,
              foregroundColor: _dash && _metric == null ? p.surface : p.textPrimary,
              side: BorderSide(color: _dash && _metric == null ? p.textPrimary : p.borderStrong),
              minimumSize: const Size(0, 40),
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
            onPressed: withFeedback(() => setState(() {
                  if (_dash) _choosing = false; // a second tap: back to the last sort
                  _dash = true;
                  _metric = null;
                })),
            icon: const Icon(Icons.dashboard_rounded, size: 18),
            label: Text(l10n.dashTitle, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(_dash ? (_chooser ? l10n.exHint : _metric == null ? l10n.dashHintTap : l10n.dashHintBack) : l10n.dashHintAll,
                maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.textSecondary, fontSize: 12, height: 1.2)),
          ),
          if (_dash)
            OutlinedButton(
              key: const ValueKey('physics_explain'),
              style: OutlinedButton.styleFrom(
                foregroundColor: p.textPrimary,
                side: BorderSide(color: p.borderMedium),
                minimumSize: const Size(0, 40),
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              onPressed: withFeedback(() {
                final topic = _metric?.topic;
                setState(() => _dash = false);
                if (topic != null) WidgetsBinding.instance.addPostFrameCallback((_) => _open(topic));
              }),
              child: Text(l10n.dashExplain, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            ),
          const SizedBox(width: 6),
          IconButton.outlined(
            key: const ValueKey('physics_close'),
            tooltip: l10n.armPhysClose,
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            padding: EdgeInsets.zero,
            onPressed: withFeedback(widget.onClose),
            icon: Icon(Icons.chevron_right_rounded, color: p.textPrimary),
          ),
        ]),
        const SizedBox(height: 6),
        FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Container(
                decoration: BoxDecoration(color: p.surfaceRaised, borderRadius: BorderRadius.circular(20)),
                child: Row(children: [
                  for (final t in PhysicsTopic.values)
                    Semantics(
                      button: true,
                      selected: t == shown,
                      child: GestureDetector(
                        key: ValueKey('physics_tab_${t.name}'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _open(t),
                        child: Container(
                          height: 38,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 13),
                          decoration: BoxDecoration(
                              color: t == shown ? p.textPrimary : null, borderRadius: BorderRadius.circular(19)),
                          child: Text(names[t]!,
                              style: TextStyle(
                                  color: t == shown ? p.surface : p.textSecondary, fontSize: 13.5, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ),
                ]),
              ),
        ),
        const SizedBox(height: 6),
        if (_dash) Expanded(
          child: _chooser ? ExampleChooser(onPick: _playExample) : ArmDashboard(
            run: _run,
            recording: widget.track.recording,
            now: now,
            cursor: _replay || widget.track.recording ? now.t : null,
            settings: widget.settings,
            metric: _metric,
            onOpen: (m) => setState(() => _metric = m),
            onSeek: _run == null || widget.track.recording ? null : _seek,
            onMass: _run == null || widget.track.recording ? null : _setMass,
          ),
        ) else Expanded(
          key: _panel,
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: Scrollbar(
              controller: _scroll,
              thumbVisibility: true,
              trackVisibility: true,
              interactive: true,
              thickness: 5,
              radius: const Radius.circular(3),
              child: SingleChildScrollView(
                key: const ValueKey('physics_scroll'),
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(6, 4, 18, 16),
                child: _Explanation(f: now.f, speed: now.speed, sections: _sections, aiItem: _fromAi ? widget.itemName ?? '' : null, pulses: _pulses, known: widget.source != ArmSimSource.unknown),
              ),
            ),
          ),
        ),
      ]),
      const EdgeInsets.fromLTRB(9, 9, 4, 4),
    );
  }
}

class _PoseTween extends Tween<ServoPose> {
  _PoseTween({required ServoPose end}) : super(begin: end, end: end);
  @override
  ServoPose lerp(double t) => [for (var i = 0; i < end!.length; i++) begin![i] + (end![i] - begin![i]) * t];
}

/// The five topics, one long page.
class _Explanation extends StatelessWidget {
  const _Explanation({required this.f, required this.speed, required this.sections, required this.aiItem, required this.pulses, required this.known});
  final ArmPhysics f;

  /// The waste's speed, m/s.
  final double speed;

  /// The item Gemini gave the mass of; null when it was set by hand.
  final String? aiItem;

  /// Key, name and angle of each servo, shoulder first.
  final List<(String, String, double)> pulses;

  /// False after STOP until HOME: the servos may be released, with no pulse at all.
  final bool known;
  final Map<PhysicsTopic, GlobalKey> sections;

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    final force = p.errorText, lever = p.primaryText, target = p.tertiaryText, plain = p.textPrimary;
    const gap = SizedBox(height: 8);
    Text body(String t) => Text(t, style: TextStyle(color: plain, fontSize: 13.5, height: 1.4));
    Widget small(String t) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 4),
        child: Text(t, style: TextStyle(color: plain, fontSize: 14, fontWeight: FontWeight.w700)));
    Widget formula(String tex, String label) => Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: p.surfaceRaised, borderRadius: BorderRadius.circular(14)),
        child: Equation(tex, label: label, size: 20, center: true));
    Widget row(String label, String value, [Color? c]) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2.5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(label, style: TextStyle(color: p.textSecondary, fontSize: 13))),
            const SizedBox(width: 8),
            Text(value, style: TextStyle(color: c ?? plain, fontSize: 13, fontWeight: FontWeight.w700)),
          ]),
        );
    Widget result(String key, String value, String note) => Container(
          key: ValueKey(key),
          width: double.infinity,
          margin: const EdgeInsets.only(top: 6),
          padding: const EdgeInsets.fromLTRB(16, 9, 16, 10),
          decoration: BoxDecoration(
            color: p.primary.withValues(alpha: p.isDark ? 0.14 : 0.08),
            border: Border.all(color: p.primary.withValues(alpha: 0.5)),
            borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(24), bottomRight: Radius.circular(24), topRight: Radius.circular(8), bottomLeft: Radius.circular(8)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, style: TextStyle(color: p.primaryText, fontSize: 19, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(note, style: TextStyle(color: p.textSecondary, fontSize: 12.5, height: 1.35)),
          ]),
        );
    Widget bars(List<(String, double, String)> rows, Color color) {
      final most = rows.fold(1e-9, (m, r) => math.max(m, r.$2));
      return Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: p.surfaceRaised, borderRadius: BorderRadius.circular(14)),
        child: Column(children: [
          for (final (label, value, text) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                SizedBox(width: 66, child: Text(label, style: TextStyle(color: p.textSecondary, fontSize: 12.5))),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: (value / most).clamp(0.02, 1.0),
                      child: Container(height: 12, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6))),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(width: 92, child: Text(text, style: TextStyle(color: plain, fontSize: 12.5, fontWeight: FontWeight.w700))),
              ]),
            ),
        ]),
      );
    }

    Widget step(int n, String title, [List<(String, String, Color, bool)> lines = const []]) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: p.primary, shape: BoxShape.circle),
              child: Text('$n', style: TextStyle(color: p.onPrimary, fontSize: 12.5, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(color: plain, fontSize: 13.5, height: 1.4, fontWeight: FontWeight.w600)),
                for (final (tex, label, color, main) in lines)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Equation(texIn(color, tex), label: label, size: main ? 16 : 14),
                  ),
              ]),
            ),
          ]),
        );
    Widget section(PhysicsTopic t, String title, List<Widget> children) => Padding(
          key: sections[t],
          padding: const EdgeInsets.only(bottom: 26),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Semantics(header: true, child: Text(title, style: TextStyle(color: plain, fontSize: 18, fontWeight: FontWeight.w700))),
            gap,
            ...children,
          ]),
        );

    final mass = fmtNum(f.massGrams), forceN = fmtNum(f.weightN, 4);
    final rx = fmtNum(f.rx, 1), rz = fmtNum(f.rz, 1), dim = p.textSecondary;
    final homeA = fmtNum(ArmPhysics.homeAlpha, 1), homeG = fmtNum(ArmPhysics.homeGamma, 1);
    final alpha = fmtNum(f.alpha, 1), gamma = fmtNum(f.gamma, 1);
    final lift = f.liftM.abs() < 0.0005 ? 0 : f.liftM.sign;
    final shoulder = pulses.first.$3, us = servoPulseUs(shoulder);
    Widget pulse(double deg, Color c) => SizedBox(
          height: 48,
          child: Stack(children: [
            Positioned.fill(child: CustomPaint(painter: ServoPulsePainter(deg: deg, color: c, p: p))),
            Positioned(
              left: 70,
              top: 6,
              width: 76,
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: '${fmtNum(deg, deg % 180 == 0 ? 0 : 1)}°\n', style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 13.5)),
                  TextSpan(text: '${fmtNum(servoPulseUs(deg))} µs', style: TextStyle(color: dim, fontSize: 12)),
                ]),
              ),
            ),
          ]),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      section(PhysicsTopic.weight, l10n.armPhysWeightTitle, [
        body(l10n.armPhysWeightBody),
        formula('${texIn(force, 'F')} = ${texIn(target, 'm')}\\,g', 'F = m × g'),
        row(l10n.armPhysMassRow, '$mass g = ${fmtNum(f.massKg, 3)} kg', target),
        row(l10n.armPhysGravityRow, '${fmtNum(gravity, 2)} m/s²'),
        result('result_weight', 'F = ${fmtNum(f.weightN, 3)} N', aiItem == null ? l10n.armPhysWeightNote(mass) : l10n.armPhysWeightAi(mass, aiItem!)),
      ]),
      section(PhysicsTopic.torque, l10n.armPhysTorqueTitle, [
        body(l10n.armPhysTorqueBody),
        formula('${texIn(lever, '\\tau')} = ${texIn(lever, 'r_\\perp')} \\times ${texIn(force, 'F')}', 'τ = r⊥ × F'),
        row(l10n.armPhysLeverRow, '${fmtNum(f.leverM * 100, 2)} cm = ${fmtNum(f.leverM, 4)} m', lever),
        row(l10n.armPhysForceRow, '$forceN N', force),
        row(l10n.armPhysTorqueWaste, '${fmtNum(f.wasteTorqueNm, 4)} N·m', lever),
        small(l10n.armPhysArmTitle),
        body(l10n.armPhysArmBody(fmtNum(ArmPhysics.armGrams))),
        gap,
        for (final (part, name) in [
          (ArmPart.upper, l10n.armPhysPartUpper),
          (ArmPart.camera, 'MaixCAM2'),
          (ArmPart.fore, l10n.armPhysPartFore),
          (ArmPart.servos, l10n.armPhysPartServos),
          (ArmPart.gripper, l10n.armPhysPartGripper),
        ])
          row('$name  ${fmtNum(ArmPhysics.partGrams(part))} g', '${fmtNum(f.partTorqueNm(part), 3)} N·m'),
        row(l10n.armPhysTorqueArm, '${fmtNum(f.armTorqueNm, 3)} N·m', target),
        result('result_torque', 'τ = ${fmtNum(f.torqueNm, 3)} N·m', l10n.armPhysTorqueNote),
        small(l10n.armPhysTorqueWhy),
        body(l10n.armPhysTorqueWhyBody(fmtNum(f.torqueNm / 2, 3))),
        small(l10n.armPhysServoTitle),
        bars([
          (l10n.armPhysNow, f.torqueNm, '${fmtNum(f.torqueNm, 2)} N·m'),
          (l10n.armPhysServoMax, ArmJoint.shoulder.stallNm, '${fmtNum(ArmJoint.shoulder.stallNm, 2)} N·m'),
        ], ElioTokens.answerYellow),
        Text(
          l10n.armPhysServoBody(fmtNum(servoStallNm, 2), fmtNum(ArmJoint.shoulder.stallNm, 2), fmtNum(f.servoShare * 100)),
          key: const ValueKey('servo_share'),
          style: TextStyle(color: plain, fontSize: 13.5, height: 1.4),
        ),
        small(l10n.armPhysMotorsTitle),
        body(l10n.armPhysMotorsBody),
        gap,
        for (final j in ArmJoint.values) ...[
          KeyedSubtree(
            key: ValueKey('motor_${j.name}'),
            child: row('${armJointName(j)}  (${j.servos} servo)',
                '${fmtNum(f.jointTorqueNm(j), 3)} N·m  ·  ${fmtNum(f.jointShare(j) * 100, 1)}%'),
          ),
          row('    ${l10n.armPhysMotorWaste}', '${fmtNum(f.jointWasteNm(j), 4)} N·m', lever),
        ],
        gap,
        body(l10n.armPhysMotorsNote),
        small(l10n.armPhysTorqueFar),
        bars([for (final cm in const [10, 20, 30]) ('$cm cm', f.torqueAt(cm / 100), '${fmtNum(f.torqueAt(cm / 100), 4)} N·m')], p.primary),
        body(l10n.armPhysTorqueFarBody),
      ]),
      section(PhysicsTopic.kinematics, l10n.armPhysIkTitle, [
        body(l10n.armPhysIkBody),
        gap,
        row(l10n.armPhysIkTarget, '($rx ; $rz) mm', target),
        row(l10n.armPhysIkLinks, '${fmtNum(ArmPhysics.upperMm, 1)} ; ${fmtNum(ArmPhysics.foreMm, 1)} mm'),
        gap,
        step(1, l10n.armPhysIk1, [
          ('r = \\sqrt{(${texNum(f.rx, 1)})^2 + (${texNum(f.rz, 1)})^2}', 'r = √($rx² + $rz²)', plain, false),
          ('r = ${texNum(f.r, 1)}\\,\\mathrm{mm}', 'r = ${fmtNum(f.r, 1)} mm', target, true),
        ]),
        step(2, l10n.armPhysIk2, [
          (
            '\\cos\\gamma = \\dfrac{r^2 - L_1^2 - L_2^2}{2\\,L_1 L_2} = ${texNum(f.cosGamma, 3)}',
            'cos γ = (r² − L₁² − L₂²) ÷ (2·L₁·L₂) = ${fmtNum(f.cosGamma, 3)}',
            plain,
            false
          ),
          ('\\gamma = ${texNum(f.gamma, 1)}^\\circ', 'γ = $gamma°', force, true),
        ]),
        step(3, l10n.armPhysIk3, [
          (
            '\\alpha = \\mathrm{atan2}(z, x) + \\mathrm{atan2}(L_2 \\sin\\gamma,\\; L_1 + L_2 \\cos\\gamma)',
            'α = atan2($rz ; $rx) + atan2(L₂·sin γ ; L₁ + L₂·cos γ)',
            plain,
            false
          ),
          (
            '\\alpha = ${texNum(f.direction, 1)}^\\circ + (${texNum(f.correction, 1)}^\\circ) = ${texNum(f.alpha, 1)}^\\circ',
            'α = ${fmtNum(f.direction, 1)}° + ${fmtNum(f.correction, 1)}° = $alpha°',
            lever,
            true
          ),
        ]),
        step(4, l10n.armPhysIk4, [
          (
            '\\text{${l10n.armPhysShoulder}} = 90^\\circ - (${texNum(f.alpha, 1)}^\\circ - ${texNum(ArmPhysics.homeAlpha, 1)}^\\circ)',
            '${l10n.armPhysShoulder} = 90 − ($alpha − $homeA)',
            plain,
            false
          ),
          (
            '\\text{${l10n.armPhysElbow}} = 180^\\circ - (${texNum(ArmPhysics.homeGamma, 1)}^\\circ - ${texNum(f.gamma, 1)}^\\circ)',
            '${l10n.armPhysElbow} = 180 − ($homeG − $gamma)',
            plain,
            false
          ),
          (
            '\\text{${l10n.armPhysShoulder}} = ${texNum(f.shoulderServo, 1)}^\\circ,\\;\\; \\text{${l10n.armPhysElbow}} = ${texNum(f.elbowServo, 1)}^\\circ',
            '${l10n.armPhysShoulder} ${fmtNum(f.shoulderServo, 1)}°  ·  ${l10n.armPhysElbow} ${fmtNum(f.elbowServo, 1)}°',
            plain,
            true
          ),
        ]),
        body(l10n.armPhysIkNote(homeA, homeG)),
      ]),
      section(PhysicsTopic.work, l10n.armPhysWorkTitle, [
        body(l10n.armPhysWorkBody),
        formula('${texIn(lever, 'W')} = ${texIn(force, 'F')} \\times ${texIn(lever, '\\Delta h')}', 'W = F × Δh'),
        row(l10n.armPhysWorkHome, '${fmtNum(ArmPhysics.homeHeightM * 100, 2)} cm'),
        row(l10n.armPhysWorkNow, '${fmtNum(f.heightM * 100, 2)} cm'),
        row(l10n.armPhysWorkLift, '${fmtNum(f.liftM * 100, 2)} cm = ${fmtNum(f.liftM, 4)} m', lever),
        result('result_work', 'W = ${fmtNum(f.workJ, 4)} J',
            lift == 0 ? l10n.armPhysWorkZero : (lift > 0 ? l10n.armPhysWorkNote : l10n.armPhysWorkDown)),
        small(l10n.armPhysWorkWhere),
        body(l10n.armPhysWorkWhereBody),
        bars([
          ('HOME', f.energyHomeJ, '${fmtNum(f.energyHomeJ, 4)} J'),
          (l10n.armPhysNow, f.energyJ, '${fmtNum(f.energyJ, 4)} J'),
        ], ElioTokens.answerYellow),
        small(l10n.dashKinetic),
        body(l10n.dashKineticBody),
        formula('${texIn(force, 'E_k')} = \\tfrac{1}{2}\\,${texIn(target, 'm')}\\,v^2', 'Eₖ = ½ × m × v²'),
        row(l10n.dashSpeedRow, '${fmtNum(speed, 3)} m/s'),
        row('Eₖ', '${fmtNum(f.kineticJ(speed) * 1000, 3)} mJ', force),
      ]),
      section(PhysicsTopic.pwm, l10n.armPhysPwmTitle, [
        body(l10n.armPhysPwmBody),
        Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: p.surfaceRaised, borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            pulse(0, plain),
            pulse(shoulder, p.primaryText),
            pulse(180, plain),
            const SizedBox(height: 4),
            Text(l10n.armPhysPwmScale, style: TextStyle(color: dim, fontSize: 12)),
          ]),
        ),
        formula('${texIn(lever, 't')} = 500 + \\dfrac{${texIn(target, '\\theta')}}{180^\\circ} \\times 2000\\,\\mu\\mathrm{s}', 't = 500 + θ ÷ 180° × 2000 µs'),
        row(l10n.armPhysPwmAngle, '${fmtNum(shoulder, 1)}°', target),
        row(l10n.armPhysPwmWidth, '500 + ${fmtNum(shoulder / 180, 4)} × 2000'),
        row('Duty cycle', '${fmtNum(us / 1000, 3)} ÷ 20 = ${fmtNum(us / pulsePeriodUs * 100, 1)}%'),
        result('result_pwm', 't = ${fmtNum(us)} µs', l10n.armPhysPwmNote),
        small(l10n.armPhysPwmAll),
        body(known ? l10n.armPhysPwmAllBody : l10n.armPhysPwmUnknown),
        for (final (id, name, deg) in pulses)
          MergeSemantics(
            child: Padding(
              key: ValueKey('pulse_$id'),
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                Expanded(flex: 3, child: Text(name, style: TextStyle(color: dim, fontSize: 13))),
                Expanded(
                  flex: 3,
                  child: SizedBox(height: 20, child: CustomPaint(painter: PulseTrainPainter.zoomed(us: servoPulseUs(deg), color: p.primary))),
                ),
                SizedBox(
                  width: 62,
                  child: Text('${fmtNum(deg, 1)}°', textAlign: TextAlign.right, style: TextStyle(color: target, fontSize: 13)),
                ),
                SizedBox(
                  width: 74,
                  child: Text('${fmtNum(servoPulseUs(deg))} µs',
                      textAlign: TextAlign.right, style: TextStyle(color: plain, fontSize: 13, fontWeight: FontWeight.w700)),
                ),
              ]),
            ),
          ),
        small(l10n.armPhysPwmSteps),
        step(1, l10n.armPhysPwm1),
        step(2, l10n.armPhysPwm2),
        step(3, l10n.armPhysPwm3),
      ]),
    ]);
  }
}

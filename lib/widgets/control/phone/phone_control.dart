// Control layout for phones in landscape (Figma 1076:65932, decision 0246): a Wheels and an Arm tab
// around the camera, and the full-screen arm physics over them.
// UI only: every handler comes from ControlScreen and still goes through
// MotionGate (0026). Colours come from the active ElioPalette.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../models/control_session.dart';
import '../../../services/robot/arm_pose.dart' show ServoPose;
import '../../../services/robot/arm_run.dart';
import '../../../services/robot/robot_settings.dart';
import '../../../theme/elio_tokens.dart';
import '../../control_layout.dart' show HomeButton;
import '../../elio_top_bar.dart' show ElioAvatar;
import '../../waste_quiz_popup.dart' show QuizButton;
import '../r2_controls.dart';
import '../../learn/learn_ui.dart' show LearnTheme;
import 'package:elio/l10n/l10n.dart';
import '../../xp_icon.dart';
import 'arm_physics_view.dart';

/// Phones in landscape: the shortest side is under 600 dp. Tablets and the Mac keep R2.
bool isPhoneLandscape(BuildContext context) {
  final s = MediaQuery.sizeOf(context);
  return s.shortestSide < 600 && s.width > s.height;
}

enum ControlTab { wheels, arm }

/// Everything the phone layout shows and calls. Nothing here talks to the robot.
class PhoneControlLayout extends StatelessWidget {
  const PhoneControlLayout({
    super.key,
    required this.link,
    required this.tab,
    required this.onTab,
    this.dpad = false,
    required this.onDpad,
    this.onApproach,
    this.approaching = false,
    this.physicsOpen = false,
    required this.onPhysics,
    required this.armPose,
    required this.track,
    this.itemName,
    this.itemMassGrams,
    this.settings = const RobotSettings(),
    this.armSource = ArmSimSource.robot,
    required this.stopped,
    required this.stopReason,
    required this.skeleton,
    required this.speed,
    required this.onSpeed,
    required this.onDirection,
    required this.onRelease,
    this.onStick,
    required this.frame,
    required this.fps,
    required this.scanQuizOn,
    required this.onScanQuiz,
    required this.voiceOn,
    required this.onVoice,
    required this.onHome,
    required this.onPickUp,
    required this.onReleaseGripper,
    required this.gripper,
    required this.onGripper,
    required this.height,
    required this.onHeight,
    required this.reach,
    required this.onReach,
    this.yaw = 0.5,
    this.onYaw,
    this.pitch = 0,
    this.onPitch,
    required this.onBaseStick,
    required this.onPower,
    required this.onConnect,
    required this.onStop,
    required this.onGo,
    required this.missionDone,
    required this.trophies,
    required this.quizBadge,
    this.quizWaiting = false,
    required this.onQuiz,
    required this.onHistory,
    required this.onAvatar,
    required this.onBack,
    required this.onGuide,
    this.onAdvanced,
    this.esp32Linked,
    this.photoUrl,
    this.overlays = const [],
    this.onLock,
    this.locked = false,
    this.locking = false,
    this.onScan,
    this.lockBox,
    this.lockLabel,
    this.tagText,
    this.sortBubble,
    this.frameAspect = 4 / 3,
    this.driveKey,
    this.stopKey,
    this.actionKey,
    this.quizKey,
  });

  final ControlLink link;

  /// Wheels or arm (0246); the caller keeps it, so the Guide and a sort can switch it.
  final ControlTab tab;
  final ValueChanged<ControlTab> onTab;

  /// Direction buttons instead of the drive joystick.
  final bool dpad;
  final ValueChanged<bool> onDpad;

  /// APPROACH: drives to the locked item, or stops doing so; null greys the key out.
  final VoidCallback? onApproach;
  final bool approaching;

  /// The full-screen arm physics and the pose it draws.
  final bool physicsOpen;
  final ValueChanged<bool> onPhysics;
  final ServoPose armPose;

  /// The arm's live position and the last sort's recording (0247).
  final ArmTrack track;

  /// The locked item and its mass from Gemini.
  final String? itemName;
  final double? itemMassGrams;

  /// The servos' trim and invert, for the pulses in "Arm physics".
  final RobotSettings settings;
  final ArmSimSource armSource;
  final bool stopped;
  final String? stopReason;
  final bool skeleton;
  final double speed;
  final ValueChanged<double> onSpeed;
  final ValueChanged<DriveDir> onDirection;
  final VoidCallback onRelease;

  /// The drive knob's position (see [DriveJoystick.onStick]).
  final ValueChanged<Offset>? onStick;
  final Uint8List? frame;
  final double fps;
  final bool scanQuizOn, voiceOn;
  final ValueChanged<bool> onScanQuiz, onVoice;
  final VoidCallback onHome, onPickUp, onReleaseGripper;
  final double gripper, height, reach;
  final ValueChanged<double> onGripper, onHeight, onReach;

  /// Wrist yaw and pitch faders, 0..1 of each servo's range (0241); hidden without a callback.
  final double yaw, pitch;
  final ValueChanged<double>? onYaw, onPitch;

  /// BASIS joystick (0229, 0231): the knob's x in [-1, 1] on every move; 0 on let go.
  final ValueChanged<double> onBaseStick;
  final VoidCallback onPower, onConnect, onStop, onGo;
  final int missionDone, trophies;

  /// Null hides the Quiz button (no quiz).
  final int? quizBadge;

  /// The question is still being prepared: the Quiz button shows Waiting.
  final bool quizWaiting;
  final VoidCallback onQuiz, onHistory, onAvatar, onBack, onGuide;

  /// Advanced settings (0232), beside Guide; hidden when null.
  final VoidCallback? onAdvanced;

  /// The arm's ESP32 as the MaixCAM2 hears it (0240): true heard in the last 3 s, false silent,
  /// null unknown (offline, or firmware older than m2c-arm-v3): no chip.
  final bool? esp32Linked;
  final String? photoUrl;

  /// Where the Guide's spotlight points (steps 1-4).
  final GlobalKey? driveKey, stopKey, actionKey, quizKey;

  /// The quiz popup and the guide, over everything. They keep STOP reachable themselves.
  final List<Widget> overlays;

  /// LOCK (0181): the AI boxes and names the item in the current frame; null greys the key out.
  /// With [locked] the same key reads UNLOCK and clears the box.
  final VoidCallback? onLock;
  final bool locked;

  /// LOCK was pressed and the AI is still looking: the key spins and reads LOCKING.
  final bool locking;

  /// SCAN (0181): opens the quiz popup for the locked item; null greys the key out.
  final VoidCallback? onScan;

  /// The locked item's box, as fractions (0..1) of the frame, and its name.
  final Rect? lockBox;
  final String? lockLabel;

  /// Debug builds: the arm-tag search's reading while it is on, shown at the top of the video.
  final String? tagText;

  /// The arm's sort over the bottom of the video (0243): in progress, check the hand, done.
  final Widget? sortBubble;

  /// The camera frame's width / height, for placing [lockBox] (MaixCAM2 streams 640x480).
  final double frameAspect;

  /// GO replaces STOP only with a live link: offline always shows STOP (Figma 397:2604).
  bool get _showGo => stopped && link == ControlLink.connected;

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    final still = MediaQuery.disableAnimationsOf(context);
    return PopScope(
      canPop: !physicsOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onPhysics(false); // Back closes the physics first
      },
      child: ColoredBox(
        color: p.background,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ExcludeSemantics(
              excluding: physicsOpen,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Column(
                    children: [
                      SizedBox(height: 44, child: _topBar(context)),
                      const SizedBox(height: 8),
                      Expanded(
                        child: Padding(
                          // Room for the "Arm physics" tab on the screen's right edge.
                          padding: EdgeInsets.only(
                            right: tab == ControlTab.arm
                                ? math.max(0, 32 - MediaQuery.paddingOf(context).right)
                                : 0,
                          ),
                          child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: skeleton
                              ? _skeletonCards(context)
                              : tab == ControlTab.wheels
                              ? [
                                  SizedBox(width: 232, child: _driveCard(context)),
                                  const SizedBox(width: 10),
                                  Expanded(child: _centre(context)),
                                ]
                              : [
                                  SizedBox(width: 150, child: _liftCard(context)),
                                  const SizedBox(width: 10),
                                  Expanded(child: _centre(context)),
                                  const SizedBox(width: 10),
                                  SizedBox(width: 196, child: _reachCard(context)),
                                ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (tab == ControlTab.arm && !skeleton)
              Align(
                alignment: const Alignment(1, 0.15),
                child: EdgeTab(
                  key: const ValueKey('physics_tab'),
                  label: l10n.armPhysOpen,
                  semantic: l10n.armPhysOpen,
                  right: true,
                  pointsRight: false,
                  onTap: () => onPhysics(true),
                ),
              ),
            AnimatedSwitcher(
              duration: Duration(milliseconds: still ? 0 : 320),
              reverseDuration: Duration(milliseconds: still ? 0 : 240),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, a) =>
                  SlideTransition(position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(a), child: child),
              layoutBuilder: (child, old) => Stack(fit: StackFit.expand, children: [...old, ?child]),
              child: physicsOpen ? _physics(context) : const SizedBox.shrink(),
            ),
            if (overlays.isNotEmpty) SafeArea(child: Stack(children: overlays)),
          ],
        ),
      ),
    );
  }

  /// STOP while the arm can move with its card closed; GO after a stop.
  Widget _physics(BuildContext context) => ArmPhysicsView(
    servo: armPose,
    track: track,
    itemName: itemName,
    itemMassGrams: itemMassGrams,
    settings: settings,
    source: armSource,
    frame: link == ControlLink.connected ? frame : null,
    stop: link == ControlLink.connected && (stopped || armSource != ArmSimSource.robot)
        ? _stopOrGo('physics_sim', 56)
        : null,
    onClose: () => onPhysics(false),
    controls: _physicsControls(context),
  );

  /// The arm card of the physics screen: everything of the Arm tab but the camera.
  Widget _physicsControls(BuildContext context) {
    final p = context.elio;
    final (text, dot) = _linkState(p);
    return LayoutBuilder(
      builder: (context, c) {
        final low = c.maxHeight < 380;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              key: const ValueKey('physics_status'),
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: p.surfaceRaised,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: link == ControlLink.connected ? p.primary : p.borderMedium),
              ),
              child: Row(
                children: [
                  _dot(dot),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                  ),
                  if (esp32Linked != null) ...[
                    _dot(esp32Linked! ? p.primary : p.error),
                    const SizedBox(width: 6),
                    Text(
                      esp32Linked! ? l10n.ctlEsp32On : l10n.ctlEsp32Off,
                      style: TextStyle(color: p.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: _fade(
                Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(width: 44, child: _upFader(context, l10n.ctlHeight, height / 180, onHeight)),
                    if (onPitch != null) ...[
                      const SizedBox(width: 4),
                      SizedBox(width: 44, child: _upFader(context, l10n.ctlPitch, pitch, onPitch!)),
                    ],
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: _sideFaders(context, low ? 26 : 36),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            ControlCaps(l10n.controlBase.toUpperCase()),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: SizedBox(height: low ? 46 : 54, child: _fade(BaseJoystick(onStick: onBaseStick))),
                ),
                const SizedBox(width: 22),
                _stopOrGo('physics', low ? 50 : 60),
                const SizedBox(width: 6),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final key in [_settingsKey(low ? 36 : 44), ..._armKeys(low ? 36 : 44)])
                  Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: key)),
              ],
            ),
          ],
        );
      },
    );
  }

  /// Loading: the new grid as flat placeholders; the real STOP stays live.
  List<Widget> _skeletonCards(BuildContext context) => [
    const SizedBox(width: 232, child: PhoneCard(child: _SkeletonBlocks())),
    const SizedBox(width: 10),
    Expanded(
      child: Column(
        children: [
          Expanded(child: _video(context)),
          const SizedBox(height: 8),
          PhoneCard(
            padding: _barPadding,
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [_mainStop()]),
          ),
        ],
      ),
    ),
  ];

  static const _barPadding = EdgeInsets.symmetric(horizontal: 14, vertical: 7);

  (String, Color) _linkState(ElioPalette p) => switch (link) {
    ControlLink.connected => (l10n.cfgConnected, p.primary),
    ControlLink.waiting => (l10n.ctlConnecting, p.secondaryText),
    ControlLink.disconnected => (l10n.ctlOffline, p.borderStrong),
  };

  static Widget _dot(Color c) =>
      Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle));

  Widget _topBar(BuildContext context) {
    final p = context.elio;
    // Narrow phones (800 dp and under) with a quiz open: the Quiz button needs the mission's room.
    final narrow = MediaQuery.sizeOf(context).width < 860;
    final (text, dot) = _linkState(p);
    return NavigationToolbar(
      middleSpacing: 8,
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PhonePill(
            key: const ValueKey('phone_back'),
            semantic: l10n.ctlExit,
            onTap: onBack,
            padding: const EdgeInsets.all(10),
            child: Icon(Icons.arrow_back_rounded, size: 20, color: p.textPrimary),
          ),
          const SizedBox(width: 8),
          _GuideButton(onTap: onGuide),
        ],
      ),
      middle: FittedBox(
        fit: BoxFit.scaleDown,
        child: _TabSwitcher(tab: tab, onTab: onTab),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_showGo && !skeleton)
            const _StoppedPill(key: ValueKey('phone_stopped_pill'))
          else ...[
            _InfoChip(key: const ValueKey('phone_link'), dot: dot, text: text),
            if (!(narrow && quizBadge != null)) ...[
              const SizedBox(width: 6),
              _MissionChip(done: missionDone),
            ],
          ],
          const SizedBox(width: 6),
          if (quizBadge != null) ...[
            KeyedSubtree(
              key: quizKey,
              child: QuizButton(key: const ValueKey('phone_quiz'), waiting: quizWaiting, count: quizBadge!, onTap: onQuiz),
            ),
            const SizedBox(width: 6),
          ],
          PhonePill(
            key: const ValueKey('phone_history'),
            semantic: l10n.navHistory,
            onTap: onHistory,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.history_rounded, size: 18, color: p.textPrimary),
                const SizedBox(width: 6),
                TrophyCount(count: trophies),
              ],
            ),
          ),
          const SizedBox(width: 4),
          ElioAvatar(photoUrl: photoUrl, onTap: onAvatar),
        ],
      ),
    );
  }

  /// Faded (not blocked) while STOPPED: touches still reach the gate, which drops them.
  Widget _fade(Widget child) => Opacity(
    opacity: stopped && link == ControlLink.connected ? 0.45 : 1,
    child: child,
  );

  Widget _driveCard(BuildContext context) {
    final p = context.elio;
    return PhoneCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardHeader(
            icon: Icons.speed_rounded,
            title: l10n.ctlDrive,
            trailing: _DriveModeToggle(dpad: dpad, onDpad: onDpad),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: KeyedSubtree(
              key: driveKey,
              child: _fade(
                dpad
                    ? _DPad(onDirection: onDirection, onStick: onStick, onRelease: onRelease)
                    : DriveJoystick(
                        enabled: true,
                        onDirection: onDirection,
                        onRelease: onRelease,
                        onStick: onStick,
                      ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _fade(
            Row(
              children: [
                for (final (dir, x, icon, label) in [
                  (DriveDir.left, -1.0, Icons.rotate_left_rounded, l10n.ctlSpinLeft),
                  (DriveDir.right, 1.0, Icons.rotate_right_rounded, l10n.ctlSpinRight),
                ]) ...[
                  if (x > 0) const SizedBox(width: 8),
                  Expanded(
                    child: HoldKey(
                      key: ValueKey('spin_${dir.name}'),
                      label: label,
                      radius: 20,
                      dir: dir,
                      stick: Offset(x, 0),
                      onDirection: onDirection,
                      onStick: onStick,
                      onRelease: onRelease,
                      child: SizedBox(
                        height: 36,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            children: [
                              Icon(icon, size: 20, color: p.primaryText),
                              const SizedBox(width: 6),
                              Text(
                                l10n.ctlSpin,
                                style: TextStyle(color: p.textPrimary, fontSize: 13, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          _fade(
            _sideFader(context, l10n.ctlSpeedPwm, speed / 100, (v) => onSpeed(v * 100), semantic: l10n.ctlSpeed),
          ),
        ],
      ),
    );
  }

  Widget _powerKey(double size) {
    final on = link == ControlLink.connected;
    return Tooltip(
      message: on || link == ControlLink.waiting ? l10n.ctlDisconnectRobot : l10n.ctlConnectRobot,
      child: TransportKey(
        key: const ValueKey('robot_power'),
        icon: Icons.power_settings_new_rounded,
        label: on ? l10n.cfgOnline : (link == ControlLink.waiting ? l10n.ctlConnecting : l10n.ctlOffline),
        primary: on,
        size: size,
        onTap: onPower,
      ),
    );
  }

  /// LOCK then SCAN: what starts a sort, on both tabs. A fixed width, so the other keys keep their
  /// place when LOCK reads LOCKING or UNLOCK.
  List<Widget> _scanKeys(double size) => [
    SizedBox(
      width: size + 8,
      child: TransportKey(
        key: const ValueKey('phone_lock'),
        icon: locked ? Icons.center_focus_weak : Icons.center_focus_strong,
        label: locking ? l10n.ctlLocking : (locked ? l10n.ctlUnlock : l10n.ctlLock),
        busy: locking,
        size: size,
        onTap: onLock,
      ),
    ),
    TransportKey(
      key: const ValueKey('phone_scan'),
      icon: Icons.quiz_outlined,
      label: l10n.ctlScan,
      primary: true,
      size: size,
      onTap: onScan,
    ),
  ];

  /// The camera with its switches on top, and the tab's keys with STOP below it.
  Widget _centre(BuildContext context) {
    final p = context.elio;
    final live = link == ControlLink.connected && frame != null;
    final narrow = MediaQuery.sizeOf(context).width < 860; // seven keys on the Arm tab
    return Column(
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              _video(context),
              Positioned(
                left: 8,
                top: 8,
                right: 8,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    children: [
                      // Offline the "Robot offline" picture needs this room.
                      if (link != ControlLink.disconnected) ...[
                        _InfoChip(
                          dot: live ? p.error : p.borderStrong,
                          text: live ? l10n.ctlLiveFps(fps.round()) : l10n.ctlNoVideo,
                        ),
                        const SizedBox(width: 6),
                        _IconToggle(
                          icon: Icons.center_focus_strong_outlined,
                          label: l10n.ctlScanQuiz,
                          value: scanQuizOn,
                          onChanged: onScanQuiz,
                        ),
                        const SizedBox(width: 6),
                      ],
                      _IconToggle(
                        icon: Icons.volume_up_outlined,
                        label: l10n.ctlVoice,
                        value: voiceOn,
                        onChanged: onVoice,
                      ),
                      if (tab == ControlTab.arm && esp32Linked != null) ...[
                        const SizedBox(width: 6),
                        _InfoChip(
                          key: const ValueKey('esp32_chip'),
                          dot: esp32Linked! ? p.primary : p.error,
                          text: esp32Linked! ? l10n.ctlEsp32On : l10n.ctlEsp32Off,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        PhoneCard(
          padding: _barPadding.copyWith(left: narrow ? 8 : null, right: narrow ? 8 : null),
          child: _bottomBar(context),
        ),
      ],
    );
  }

  /// SETTINGS first and STOP last, in the same place on both tabs.
  Widget _bottomBar(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final size = screen.height < 400 ? 38.0 : 46.0;
    final gap = SizedBox(width: screen.width < 860 ? 4 : 12);
    return Row(
      children: [
        _settingsKey(size),
        gap,
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              children: [
                if (tab == ControlTab.wheels) ...[
                  _powerKey(size),
                  gap,
                  TransportKey(
                    key: const ValueKey('phone_approach'),
                    icon: approaching ? Icons.close_rounded : Icons.vertical_align_top_rounded,
                    label: l10n.ctlApproach,
                    primary: onApproach != null,
                    busy: approaching,
                    size: size,
                    onTap: onApproach,
                  ),
                ] else
                  KeyedSubtree(
                    key: actionKey,
                    child: _fade(
                      Row(children: [for (final (i, k) in _armKeys(size).indexed) ...[if (i > 0) gap, k]]),
                    ),
                  ),
                for (final k in _scanKeys(size)) ...[gap, k],
              ],
            ),
          ),
        ),
        gap,
        _mainStop(),
      ],
    );
  }

  Widget _settingsKey(double size) => TransportKey(
    key: const ValueKey('phone_advanced'),
    icon: Icons.tune_rounded,
    label: l10n.ctlSettings,
    size: size,
    onTap: onAdvanced,
  );

  List<Widget> _armKeys(double size) => [
    HomeButton(onConfirmed: onHome, size: size),
    TransportKey(
      icon: Icons.back_hand_outlined,
      label: l10n.ctlPickUp,
      primary: true,
      size: size,
      onTap: onPickUp,
    ),
    TransportKey(
      icon: Icons.front_hand_outlined,
      label: l10n.ctlRelease,
      size: size,
      onTap: onReleaseGripper,
    ),
  ];

  /// The live frame and nothing on top of it (R3): no bands, tag, reticle or quiz button.
  Widget _video(BuildContext context) {
    final p = context.elio;
    Widget body;
    if (skeleton) {
      body = const SizedBox.expand();
    } else if (link == ControlLink.disconnected) {
      body = _OfflinePanel(onConnect: onConnect);
    } else if (link == ControlLink.waiting) {
      body = Center(
        child: Text(
          l10n.ctlConnecting,
          style: TextStyle(color: p.textSecondary, fontSize: 14),
        ),
      );
    } else if (frame != null) {
      body = SizedBox.expand(
        child: Image.memory(frame!, fit: BoxFit.cover, gaplessPlayback: true),
      );
      if (lockBox != null) body = Stack(children: [body, Positioned.fill(child: _lockOverlay())]);
      if (tagText != null) {
        body = Stack(children: [
          body,
          Positioned(
            key: const ValueKey('phone_tag_text'),
            left: 8,
            top: 44, // under the camera switches
            child: ColoredBox(
              color: Colors.black54,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text(tagText!, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ]);
      }
    } else {
      body = Center(
        child: Text(
          l10n.ctlWaitingFrames,
          style: TextStyle(color: p.textSecondary, fontSize: 13),
        ),
      );
    }
    if (sortBubble != null) {
      body = Stack(fit: StackFit.expand, children: [
        body,
        Positioned(left: 8, right: 8, bottom: 10, child: Center(child: sortBubble!)),
      ]);
    }
    return Container(
      key: const ValueKey('phone_video'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: p.surfaceRaised,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.borderSubtle),
        boxShadow: [
          BoxShadow(color: p.borderMedium, offset: const Offset(0, 3)),
        ],
      ),
      child: body,
    );
  }

  /// The locked item's box over the video. The frame is shown with BoxFit.cover, so the box is
  /// scaled like the frame and shifted by the cropped margin. It glides to each new tracked box
  /// over about the time between two (the camera tracks every 2nd frame, ~5 times a second).
  Widget _lockOverlay() => LayoutBuilder(builder: (context, c) {
    final fw = c.maxWidth / c.maxHeight > frameAspect ? c.maxWidth : c.maxHeight * frameAspect;
    final fh = fw / frameAspect;
    final dx = (c.maxWidth - fw) / 2, dy = (c.maxHeight - fh) / 2;
    final b = lockBox!;
    final left = dx + b.left * fw, top = dy + b.top * fh;
    const green = Color(0xFF22C55E);
    return Stack(children: [
      AnimatedPositioned(
        key: const ValueKey('phone_lock_box'),
        duration: const Duration(milliseconds: 200),
        left: left,
        top: top,
        width: b.width * fw,
        height: b.height * fh,
        child: const DecoratedBox(
          decoration: BoxDecoration(border: Border.fromBorderSide(BorderSide(color: green, width: 3))),
        ),
      ),
      // The name sits on the box's top edge, outside it (owner, 4 Nov); inside only when the box
      // touches the top of the video, so it is never cut off.
      if (lockLabel != null)
        AnimatedPositioned(
          key: const ValueKey('phone_lock_label'),
          duration: const Duration(milliseconds: 200),
          left: left,
          top: top >= _lockLabelHeight ? top - _lockLabelHeight : top,
          height: _lockLabelHeight,
          child: ColoredBox(
            color: green,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              child: Text(lockLabel!, style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.2, fontWeight: FontWeight.w700)),
            ),
          ),
        ),
    ]);
  });

  static const _lockLabelHeight = 17.0;

  static Text _percent(ElioPalette p, double value) => Text(
    '${(value * 100).round()}%',
    style: TextStyle(color: p.primaryText, fontWeight: FontWeight.w700, fontSize: 14),
  );

  /// An upright fader, for what moves up and down. [value] and the callback are 0..1.
  Widget _upFader(BuildContext context, String label, double value, ValueChanged<double> onChanged) {
    final v = value.clamp(0.0, 1.0);
    return Column(
      children: [
        _percent(context.elio, v),
        const SizedBox(height: 4),
        Expanded(
          child: SizedBox(
            width: 48,
            child: ControlFader(vertical: true, value: v, semanticLabel: label, onChanged: onChanged),
          ),
        ),
        const SizedBox(height: 4),
        // A long caption shrinks a little instead of cutting off.
        FittedBox(fit: BoxFit.scaleDown, child: ControlCaps(label)),
      ],
    );
  }

  Widget _sideFader(
    BuildContext context,
    String label,
    double value,
    ValueChanged<double> onChanged, {
    double height = 36,
    String? semantic,
  }) {
    final v = value.clamp(0.0, 1.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(child: ControlCaps(label)),
            _percent(context.elio, v),
          ],
        ),
        SizedBox(
          height: height,
          child: ControlFader(value: v, semanticLabel: semantic ?? label, onChanged: onChanged),
        ),
      ],
    );
  }

  /// REACH, YAW and the gripper lie flat: they move forward, sideways and together.
  List<Widget> _sideFaders(BuildContext context, double h) => [
    _sideFader(context, l10n.ctlReach, reach / 180, onReach, height: h),
    if (onYaw != null)
      KeyedSubtree(
        key: const ValueKey('arm_yaw'),
        child: _sideFader(context, l10n.ctlYaw, yaw, onYaw!, height: h),
      ),
    _sideFader(
      context,
      l10n.ctlGripperCaps,
      gripper / 100,
      (v) => onGripper(v * 100),
      height: h,
      semantic: l10n.ctlGripper,
    ),
  ];

  Widget _liftCard(BuildContext context) => PhoneCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CardHeader(icon: Icons.precision_manufacturing_outlined, title: l10n.ctlArm),
        const SizedBox(height: 8),
        Expanded(
          child: _fade(
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _upFader(context, l10n.ctlHeight, height / 180, onHeight)),
                if (onPitch != null)
                  Expanded(
                    child: KeyedSubtree(
                      key: const ValueKey('arm_pitch'),
                      child: _upFader(context, l10n.ctlPitch, pitch, onPitch!),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _reachCard(BuildContext context) {
    final short = MediaQuery.sizeOf(context).height < 400;
    return PhoneCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _fade(
              Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: _sideFaders(context, short ? 34 : 36),
              ),
            ),
          ),
          SizedBox(height: short ? 4 : 10),
          ControlCaps(l10n.controlBase.toUpperCase()),
          const SizedBox(height: 4),
          SizedBox(
            height: short ? 46 : 56,
            child: _fade(BaseJoystick(onStick: onBaseStick)),
          ),
        ],
      ),
    );
  }

  /// The Guide's STOP: one on screen at a time, at the end of the bottom bar.
  Widget _mainStop() => KeyedSubtree(key: stopKey, child: _stopOrGo('phone', 58));

  /// STOP, or GO after a stop with a live link.
  Widget _stopOrGo(String key, double size) => PhoneGlowButton(
    key: ValueKey('${key}_${_showGo ? 'go' : 'stop'}'),
    kind: _showGo ? GlowKind.go : GlowKind.stop,
    size: size,
    onTap: _showGo ? onGo : onStop,
  );
}

/// Wheels | Arm, centred in the top bar.
class _TabSwitcher extends StatelessWidget {
  const _TabSwitcher({required this.tab, required this.onTab});
  final ControlTab tab;
  final ValueChanged<ControlTab> onTab;

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: p.surfaceRaised,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: p.borderSubtle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (t, icon, label) in [
            (ControlTab.wheels, Icons.sports_esports_outlined, l10n.ctlWheelsTab),
            (ControlTab.arm, Icons.precision_manufacturing_outlined, l10n.ctlArmTab),
          ])
            Semantics(
              button: true,
              selected: t == tab,
              child: GestureDetector(
                key: ValueKey('tab_${t.name}'),
                behavior: HitTestBehavior.opaque,
                onTap: withFeedback(() => onTab(t)),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 15),
                  decoration: BoxDecoration(
                    color: t == tab ? p.primary : p.primary.withValues(alpha: 0),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    children: [
                      Icon(icon, size: 18, color: t == tab ? p.onPrimary : p.textSecondary),
                      const SizedBox(width: 7),
                      Text(
                        label,
                        style: TextStyle(
                          color: t == tab ? p.onPrimary : p.textSecondary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Joystick or direction buttons, in the drive card's header.
class _DriveModeToggle extends StatelessWidget {
  const _DriveModeToggle({required this.dpad, required this.onDpad});
  final bool dpad;
  final ValueChanged<bool> onDpad;

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    return DecoratedBox(
      decoration: BoxDecoration(color: p.surfaceRaised, borderRadius: BorderRadius.circular(17)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (on, icon, label) in [
            (false, Icons.radio_button_checked_rounded, l10n.ctlJoystick),
            (true, Icons.gamepad_outlined, l10n.ctlDpad),
          ])
            Semantics(
              button: true,
              selected: on == dpad,
              label: label,
              child: GestureDetector(
                key: ValueKey(on ? 'drive_dpad' : 'drive_joystick'),
                behavior: HitTestBehavior.opaque,
                onTap: withFeedback(() => onDpad(on)),
                child: Container(
                  width: 46,
                  height: 34,
                  margin: const EdgeInsets.all(1),
                  decoration: BoxDecoration(
                    color: on == dpad ? p.primary : null,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(icon, size: 19, color: on == dpad ? p.onPrimary : p.textSecondary),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Drives while it is held: the same [stick] push the joystick would send, and zero on release, on a
/// cancelled touch and when it leaves the screen while held.
class HoldKey extends StatefulWidget {
  const HoldKey({
    super.key,
    required this.label,
    required this.dir,
    required this.stick,
    required this.onDirection,
    required this.onStick,
    required this.onRelease,
    required this.child,
    this.radius = 18,
  });
  final String label;
  final DriveDir dir;
  final Offset stick;
  final ValueChanged<DriveDir> onDirection;
  final ValueChanged<Offset>? onStick;
  final VoidCallback onRelease;
  final Widget child;
  final double radius;

  @override
  State<HoldKey> createState() => _HoldKeyState();
}

class _HoldKeyState extends State<HoldKey> {
  int? _pointer;

  void _end(PointerEvent e) {
    // A finger lifted after the key left the screen still lands here.
    if (!mounted || e.pointer != _pointer) return;
    setState(() => _pointer = null);
    widget.onStick?.call(Offset.zero);
    widget.onRelease();
  }

  @override
  void dispose() {
    if (_pointer != null) widget.onStick?.call(Offset.zero); // not onRelease: the caller may rebuild in it
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    final held = _pointer != null;
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (_pointer != null) return;
          setState(() => _pointer = e.pointer);
          controlFeedback();
          widget.onDirection(widget.dir);
          widget.onStick?.call(widget.stick);
        },
        onPointerUp: _end,
        onPointerCancel: _end,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: held ? Color.alphaBlend(p.primary.withValues(alpha: 0.3), p.surface) : p.surface,
            borderRadius: BorderRadius.circular(widget.radius),
            border: Border.all(color: held ? p.primary : p.borderMedium, width: 1.5),
            boxShadow: [BoxShadow(color: held ? p.primaryActive : p.borderMedium, offset: Offset(0, held ? 1 : 3))],
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Four direction buttons: a full push of the joystick while held, let go to stop.
class _DPad extends StatelessWidget {
  const _DPad({required this.onDirection, required this.onStick, required this.onRelease});
  final ValueChanged<DriveDir> onDirection;
  final ValueChanged<Offset>? onStick;
  final VoidCallback onRelease;

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    return Center(
      child: AspectRatio(
        aspectRatio: 1,
        child: Stack(
          children: [
            for (final (dir, at, stick, icon, label) in [
              (DriveDir.forward, Alignment.topCenter, const Offset(0, -1), Icons.keyboard_arrow_up_rounded, l10n.ctlForward),
              (DriveDir.back, Alignment.bottomCenter, const Offset(0, 1), Icons.keyboard_arrow_down_rounded, l10n.ctlBack),
              (DriveDir.left, Alignment.centerLeft, const Offset(-1, 0), Icons.keyboard_arrow_left_rounded, l10n.ctlLeft),
              (DriveDir.right, Alignment.centerRight, const Offset(1, 0), Icons.keyboard_arrow_right_rounded, l10n.ctlRight),
            ])
              Align(
                alignment: at,
                child: FractionallySizedBox(
                  widthFactor: 0.325,
                  heightFactor: 0.325,
                  child: HoldKey(
                    key: ValueKey('dpad_${dir.name}'),
                    label: label,
                    dir: dir,
                    stick: stick,
                    onDirection: onDirection,
                    onStick: onStick,
                    onRelease: onRelease,
                    child: FittedBox(child: Icon(icon, size: 32, color: p.textPrimary)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A card with the R2 shape: 20 dp radius, 4 dp bottom lip.
class PhoneCard extends StatelessWidget {
  const PhoneCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(12, 10, 12, 12),
  });
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    return Container(
      clipBehavior: Clip.antiAlias,
      padding: padding,
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.borderSubtle),
        boxShadow: [
          BoxShadow(color: p.borderMedium, offset: const Offset(0, 4)),
        ],
      ),
      child: child,
    );
  }
}

/// A rounded white pill button with the 3 dp lip.
class PhonePill extends StatelessWidget {
  const PhonePill({
    super.key,
    required this.child,
    required this.onTap,
    required this.padding,
    this.semantic,
    this.green = false,
  });
  final Widget child;
  final VoidCallback onTap;
  final EdgeInsets padding;
  final String? semantic;
  final bool green;

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    return Semantics(
      button: true,
      label: semantic,
      excludeSemantics: semantic != null,
      child: Container(
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(9999),
          border: Border.all(
            color: green ? p.primary : p.borderSubtle,
            width: green ? 2 : 1,
          ),
          boxShadow: [
            BoxShadow(color: p.borderMedium, offset: const Offset(0, 3)),
          ],
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: withFeedback(onTap),
          enableFeedback: false,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class _GuideButton extends StatelessWidget {
  const _GuideButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    return PhonePill(
      key: const ValueKey('phone_guide'),
      green: true,
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(4, 4, 14, 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 28,
            height: 28,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: p.primary, shape: BoxShape.circle),
            child: ExcludeSemantics(
              child: SvgPicture.asset(
                'assets/illustrations/control/elio_robot.svg',
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            l10n.ctlGuide,
            style: TextStyle(
              color: p.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}

class _MissionChip extends StatelessWidget {
  const _MissionChip({required this.done});
  final int done;

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(9999),
        border: Border.all(color: p.borderSubtle),
        boxShadow: [
          BoxShadow(color: p.borderMedium, offset: const Offset(0, 3)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.flag_rounded, size: 16, color: p.primaryText),
            const SizedBox(width: 6),
            Text(
              '${done.clamp(0, missionTarget)}/$missionTarget',
              style: TextStyle(
                color: p.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StoppedPill extends StatelessWidget {
  const _StoppedPill({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.isDark
            ? p.error.withValues(alpha: 0.18)
            : const Color(0xFFFEE2E2),
        borderRadius: BorderRadius.circular(9999),
        border: Border.all(color: p.error),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: p.error, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                l10n.ctlStoppedPaused,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.errorText,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TrophyCount extends StatelessWidget {
  const TrophyCount({super.key, required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.surfaceRaised,
        borderRadius: BorderRadius.circular(9999),
        border: Border.all(color: ElioTokens.answerYellow, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const XpIcon(14),
            const SizedBox(width: 3),
            Text(
              '$count',
              style: TextStyle(
                color: p.secondaryText,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Card title only: the link status lives in the camera row (0229).
class _CardHeader extends StatelessWidget {
  const _CardHeader({required this.icon, required this.title, this.trailing});
  final IconData icon;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 16, color: context.elio.primaryText),
      const SizedBox(width: 6),
      ControlCaps(title),
      if (trailing != null) ...[const Spacer(), trailing!],
    ],
  );
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({super.key, required this.dot, required this.text});
  final Color dot;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(9999),
        border: Border.all(color: p.borderSubtle),
        boxShadow: [
          BoxShadow(color: p.borderMedium, offset: const Offset(0, 2)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact switch with an icon (Figma Phone/Icon toggle). The label is the semantics label.
class _IconToggle extends StatelessWidget {
  const _IconToggle({
    required this.icon,
    required this.label,
    required this.value,
    required this.onChanged,
  });
  final IconData icon;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    return Semantics(
      toggled: value,
      label: label,
      excludeSemantics: true,
      onTap: () => onChanged(!value),
      child: GestureDetector(
        key: ValueKey('toggle_$label'),
        behavior: HitTestBehavior.opaque,
        onTap: withFeedback(() => onChanged(!value)),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(9999),
            border: Border.all(color: p.borderSubtle),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: p.textPrimary),
                const SizedBox(width: 6),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: 34,
                  height: 20,
                  padding: const EdgeInsets.all(2),
                  alignment: value
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  decoration: BoxDecoration(
                    color: value ? p.primary : p.borderMedium,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      color: p.surface,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OfflinePanel extends StatelessWidget {
  const _OfflinePanel({required this.onConnect});
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            controlArt('elio_disconnected', height: 84),
            const SizedBox(height: 6),
            Text(
              l10n.ctlRobotOffline,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              l10n.ctlTurnOnRobot,
              style: TextStyle(color: p.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 8),
            PhonePill(
              key: const ValueKey('phone_connect'),
              semantic: l10n.ctlConnect,
              green: true,
              onTap: onConnect,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.power_settings_new_rounded,
                    size: 16,
                    color: p.primaryText,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    l10n.ctlConnect,
                    style: TextStyle(
                      color: p.primaryText,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The loading skeleton (Figma 397:3314): flat raised blocks. STOP is never part of it.
class _SkeletonBlocks extends StatelessWidget {
  const _SkeletonBlocks();

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    Widget bar(double h, [double? w]) => Container(
      height: h,
      width: w,
      decoration: BoxDecoration(
        color: p.surfaceRaised,
        borderRadius: BorderRadius.circular(8),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        bar(14, 80),
        const SizedBox(height: 12),
        Expanded(child: bar(0)),
        const SizedBox(height: 12),
        bar(28),
      ],
    );
  }
}

enum GlowKind { powerOn, powerOff, stop, go }

/// Glow button (Figma 393:2479): power 44 dp, STOP and GO 76 dp.
class PhoneGlowButton extends StatelessWidget {
  const PhoneGlowButton({
    super.key,
    required this.kind,
    required this.size,
    required this.onTap,
  });
  final GlowKind kind;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    final (fill, rim, ring, glow) = switch (kind) {
      GlowKind.stop => (
        p.error,
        p.destructiveActive,
        p.onError,
        ElioGlow.destructiveHover,
      ),
      GlowKind.go => (p.primary, p.primaryActive, Colors.white, ElioGlow.large),
      GlowKind.powerOn => (
        p.primary,
        p.primaryActive,
        Colors.white,
        ElioGlow.medium,
      ),
      GlowKind.powerOff => (
        p.surface,
        p.borderMedium,
        p.surface,
        const <BoxShadow>[],
      ),
    };
    final power = kind == GlowKind.powerOn || kind == GlowKind.powerOff;
    final label = switch (kind) {
      GlowKind.stop => l10n.ctlEmergencyStop,
      GlowKind.go => 'GO',
      _ => l10n.ctlPower,
    };
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(color: rim, offset: Offset(0, size * 0.05)),
            ...glow,
          ],
        ),
        child: Material(
          color: fill,
          shape: CircleBorder(
            side: BorderSide(color: ring, width: power ? 3 : size * 0.07),
          ),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: withFeedback(onTap),
            enableFeedback: false,
            child: Center(
              child: power
                  ? Icon(
                      Icons.power_settings_new_rounded,
                      size: size * 0.45,
                      color: kind == GlowKind.powerOn
                          ? p.onPrimary
                          : p.textSecondary,
                    )
                  : FittedBox(
                      child: Padding(
                        padding: EdgeInsets.all(size * 0.16),
                        child: Text(
                          kind == GlowKind.stop ? 'STOP' : 'GO',
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            color: kind == GlowKind.stop
                                ? p.onError
                                : p.onPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// BASIS joystick (Figma 885:31003, 0229): the drive joystick's style as a left-right capsule.
/// How far the knob is held left or right sets how fast the base turns (0231); the centre line
/// is forward.
class BaseJoystick extends StatefulWidget {
  const BaseJoystick({super.key, required this.onStick});

  /// The knob's x in [-1, 1] on every move (positive right, towards servo 180); 0 on let go.
  final ValueChanged<double> onStick;

  @override
  State<BaseJoystick> createState() => _BaseJoystickState();
}

class _BaseJoystickState extends State<BaseJoystick> {
  double _dx = 0;
  int _dir = 0;
  int? _pointer;

  void _move(double x, double width, double knob) {
    final half = (width - knob) / 2;
    final dx = (x - width / 2).clamp(-half, half);
    final dir = baseJoystickDir(dx, half);
    setState(() => _dx = dx);
    widget.onStick(half > 0 ? dx / half : 0);
    if (dir == _dir) return;
    _dir = dir;
    if (dir != 0) controlFeedback();
  }

  void _end(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    setState(() => _dx = 0);
    _dir = 0;
    widget.onStick(0);
  }

  @override
  void dispose() {
    if (_pointer != null) widget.onStick(0); // removed while held: let go
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth, h = c.maxHeight;
        final knob = h * 0.72;
        Widget chevron(IconData icon, Alignment a) => Align(
          alignment: a,
          child: Icon(icon, size: 18, color: p.textSecondary),
        );
        return Semantics(
          label: '${l10n.ctlBaseLeft} / ${l10n.ctlBaseRight}',
          child: GestureDetector(
            onHorizontalDragStart: (_) {}, // claims the drag, like the drive joystick
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) {
                if (_pointer != null) return;
                _pointer = e.pointer;
                _move(e.localPosition.dx, w, knob);
              },
              onPointerMove: (e) {
                if (e.pointer == _pointer) _move(e.localPosition.dx, w, knob);
              },
              onPointerUp: _end,
              onPointerCancel: _end,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: p.surfaceRaised,
                        borderRadius: BorderRadius.circular(h / 2),
                        border: Border.all(color: p.borderMedium, width: 2),
                        boxShadow: [BoxShadow(color: p.borderMedium, offset: const Offset(0, 4))],
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: h * 0.3, vertical: h * 0.14),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: p.surface,
                          borderRadius: BorderRadius.circular(h),
                        ),
                      ),
                    ),
                  ),
                  Center(child: Container(width: 2, height: h * 0.5, color: p.primary.withValues(alpha: 0.5))),
                  chevron(Icons.keyboard_arrow_left_rounded, Alignment.centerLeft),
                  chevron(Icons.keyboard_arrow_right_rounded, Alignment.centerRight),
                  Positioned(
                    left: (w - knob) / 2 + _dx,
                    top: (h - knob) / 2,
                    child: Container(
                      key: const ValueKey('base_knob'),
                      width: knob,
                      height: knob,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: p.primary,
                        border: Border.all(color: p.primaryActive, width: 2),
                        boxShadow: [
                          BoxShadow(color: p.primaryActive, offset: const Offset(0, 3)),
                          if (_dir != 0) ...ElioGlow.medium,
                        ],
                      ),
                      child: Icon(
                        switch (_dir) {
                          -1 => Icons.keyboard_arrow_left_rounded,
                          1 => Icons.keyboard_arrow_right_rounded,
                          _ => Icons.code_rounded,
                        },
                        color: p.onPrimary,
                        size: knob * 0.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

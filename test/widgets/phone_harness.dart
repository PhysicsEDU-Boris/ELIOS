import 'dart:typed_data';
// The R3 phone layout wired like ControlScreen._phoneLayout: every motion goes
// through a real MotionGate into the recording fake robot (reuses the R2 rig).
import 'package:elio/models/chat_message.dart';
import 'package:elio/models/control_session.dart';
import 'package:elio/models/quiz_explanation.dart';
import 'package:elio/services/ai_quiz_service.dart';
import 'package:elio/models/scanned_waste.dart';
import 'package:elio/providers/robot_provider.dart';
import 'package:elio/providers/waste_quiz_provider.dart';
import 'package:elio/services/robot/joystick_controller.dart';
import 'package:elio/services/robot/motion_gate.dart';
import 'package:elio/services/robot/robot_settings.dart';
import 'package:elio/theme/elio_dark_theme.dart';
import 'package:elio/theme/elio_light_theme.dart';
import 'package:elio/widgets/control/phone/arm_physics_view.dart';
import 'package:elio/widgets/control/phone/phone_control.dart';
import 'package:elio/widgets/control/phone/phone_guide.dart';
import 'package:elio/widgets/waste_quiz_popup.dart';
import 'package:elio/services/robot/arm_run.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'r2_control_harness.dart';

export 'r2_control_harness.dart'
    show
        openQuiz,
        Rig,
        RecordingRobot,
        expectOnScreen,
        expectTappable,
        loadFonts,
        savePng,
        shotKey,
        stubGemma,
        taps,
        tap;

const phoneSizes = [Size(915, 412), Size(800, 360), Size(932, 430)];

/// Left-Tank-New / Pose 2 (bin_sequences.json), servo degrees.
const pose2 = [75.0, 90.0, 179.75, 75.93, 76.4, 243.0];

final _mcq = const GeneratedQuestion(
  type: QuizQuestionType.multipleChoice,
  question: 'Where should this plastic bottle go so it can be recycled?',
  options: [
    'Organik bin',
    'Anorganik bin',
    'B3 (hazardous) bin',
    'Throw it on the ground',
  ],
  correctIndex: 1,
  explanation:
      'A clean plastic bottle is PET. Recycling plants melt it and make new bottles or fibres.',
);

QuizExplanation _explanation({required bool right, bool why = true, bool long = false}) => QuizExplanation(
  summary: 'Modul menyebut botol plastik minuman sebagai PET; HDPE dan PVC dipakai untuk produk lain.' * (long ? 12 : 1),
  correctAnswerReason: 'Botol minuman umumnya PET, yang didaur ulang menjadi botol atau serat baru.',
  selectedAnswerFeedback: !right && why ? 'Sisa organik terurai; botol PET tidak.' : '',
  comparisonRows: right
      ? const [
          ComparisonRow(bin: 'Sampah Organik', material: 'Sisa makanan, daun', accepted: 'Bahan yang terurai secara alami'),
          ComparisonRow(bin: 'Daur Ulang (Anorganik)', material: 'Plastik, kertas, logam', accepted: 'Bahan yang dapat diproses ulang', isCorrect: true),
          ComparisonRow(bin: 'Limbah B3', material: 'Baterai, HP', accepted: 'Bahan berbahaya'),
        ]
      : const [],
  learningTakeaway: 'Ingat: Botol plastik masuk ke Daur Ulang (Anorganik).',
  sourceTitle: 'Bank Soal ELIO',
  sourceSection: '4.2',
  sourcePage: '21',
  quote: 'Botol minuman umumnya terbuat dari PET.',
  bankId: 'plastic-mc-04',
  groundingStatus: GroundingStatus.bankGrounded,
);

WasteQuizUiState explaining({required bool right, bool why = true, bool long = false}) => WasteQuizUiState(
  phase: WasteQuizPhase.explaining,
  scan: ScannedWaste.fromLabel('botol-plastik'),
  questionIndex: 0,
  question: _mcq,
  selectedOption: right ? 1 : 0,
  currentExplanation: _explanation(right: right, why: why, long: long),
  correctCount: right ? 1 : 0,
  messages: [
    ChatMessage(isUser: false, text: 'Pilih satu jawaban dulu. Setelah itu kamu bisa bertanya apa saja tentang soal ini.'),
    ChatMessage(isUser: true, text: 'Kenapa bukan organik?'),
    ChatMessage(isUser: false, text: 'Botol PET tidak terurai oleh mikroorganisme.'),
  ],
);

const _essayQ = GeneratedQuestion(
  type: QuizQuestionType.essay,
  question: 'Jelaskan mengapa botol plastik perlu dibilas sebelum didaur ulang.',
  explanation: 'Sisa makanan merusak satu batch plastik daur ulang.',
  bankId: 'plastic-essay-01',
);

WasteQuizUiState explainingEssay({bool pending = false}) => WasteQuizUiState(
  phase: WasteQuizPhase.explaining,
  scan: ScannedWaste.fromLabel('botol-plastik'),
  questionIndex: 2,
  question: _essayQ,
  essaySubmitted: true,
  essayAnswer: 'Karena sisa makanan bisa merusak plastik.',
  currentExplanation: pending
      ? const QuizExplanation(summary: 'Jawaban tersimpan.', correctAnswerReason: '', essayFeedback: 'Menunggu penilaian', groundingStatus: GroundingStatus.gemmaUngrounded)
      : const QuizExplanation(
          summary: 'Jawaban bagus.',
          correctAnswerReason: '',
          essayScore: 8,
          essayFeedback: 'Jawaban bagus. Sebutkan bahwa plastik kotor ditolak.',
          rubricRows: [
            RubricRow(criterion: 'Menyebut masalahnya', maxScore: 5, awardedScore: 5, comment: 'Sisa makanan'),
            RubricRow(criterion: 'Menyebut akibatnya', maxScore: 5, awardedScore: 3, comment: 'Batch rusak'),
          ],
          quote: 'Plastik harus bersih dan kering sebelum didaur ulang.',
          sourceSection: '4.3',
          sourcePage: '22',
          groundingStatus: GroundingStatus.gemmaUngrounded,
        ),
  messages: const [],
);

/// The loading popup: identifying (no scan yet) or writing the question.
WasteQuizUiState loading({bool identifying = false}) => WasteQuizUiState(
  phase: identifying ? WasteQuizPhase.identifying : WasteQuizPhase.loadingQuestion,
  scan: identifying ? null : ScannedWaste.fromLabel('botol-plastik'),
  questionIndex: 0,
);

/// The popup with no question yet: the skeleton.
const skeletonQuiz = WasteQuizUiState(phase: WasteQuizPhase.active);

WasteQuizUiState essayInput() => WasteQuizUiState(
  phase: WasteQuizPhase.active,
  scan: ScannedWaste.fromLabel('botol-plastik'),
  questionIndex: 1,
  question: _essayQ,
);

class _Disposes extends StatefulWidget {
  const _Disposes(this.gate, this.joystick, this.child);
  final MotionGate gate;
  final JoystickController joystick;
  final Widget child;
  @override
  State<_Disposes> createState() => _DisposesState();
}

class _DisposesState extends State<_Disposes> {
  @override
  void dispose() {
    widget.joystick.stop();
    widget.gate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// [guideStep] 0..4 opens the Guide on that step. [quiz] seeds the quiz provider.
Future<Rig> pumpPhone(
  WidgetTester tester,
  Size size, {
  ControlLink link = ControlLink.connected,
  bool dark = false,
  bool stopped = false,
  bool skeleton = false,
  WasteQuizUiState quiz = const WasteQuizUiState(),
  int? guideStep,
  Uint8List? frame,
  Rect? lockBox,
  double frameAspect = 4 / 3,
  bool locked = false,
  bool locking = false,
  Widget? sortBubble,
  bool? esp32Linked,
  ControlTab tab = ControlTab.wheels,
  bool dpad = false,
  bool physicsOpen = false,
  ArmSimSource armSource = ArmSimSource.robot,
  (String, double)? weighed,
  ArmTrack? track,
  RobotSettings settings = const RobotSettings(),
  bool canApproach = true,
  bool approaching = false,
  EdgeInsets padding = EdgeInsets.zero,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.padding = FakeViewPadding(left: padding.left, right: padding.right);
  addTearDown(tester.view.reset);
  taps.clear();
  final robot = RecordingRobot();
  final shownTrack = track ?? ArmTrack();
  final gate = MotionGate(
    robot: robot,
    sendServo: (part, v) => robot.sent.add('servo $part=$v'),
  );
  if (link == ControlLink.connected) {
    gate.linkRestored();
    if (stopped) gate.emergencyStop('button');
  } else if (stopped) {
    gate
      ..linkRestored()
      ..linkLost();
  }
  var pwm = 75.0;
  final joystick = harnessJoystick(gate, () => pwm);
  final keys = List.generate(4, (_) => GlobalKey());
  var guideOpen = guideStep != null;
  var shownTab = guideStep == 2 ? ControlTab.arm : tab;
  var dpadOn = dpad, physics = physicsOpen;
  final wrap = dark ? ElioDarkTheme.wrap : ElioLightTheme.wrap;
  await tester.pumpWidget(
    _Disposes(
      gate,
      joystick,
      RepaintBoundary(
        key: shotKey,
        child: ProviderScope(
          overrides: [
            wasteQuizProvider.overrideWith(() => SeededQuizNotifier(quiz)),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: wrap(
              Consumer(
                builder: (context, ref, _) {
                  final state = ref.watch(robotControlProvider);
                  pwm = state.pwmSpeed;
                  final notifier = ref.read(robotControlProvider.notifier);
                  final q = ref.watch(wasteQuizProvider);
                  void stop() {
                    tap('stop');
                    gate.emergencyStop('button');
                  }

                  return StatefulBuilder(
                    builder: (context, setState) => ListenableBuilder(
                      listenable: gate,
                      builder: (context, _) => Scaffold(
                        body: PhoneControlLayout(
                          link: link,
                          tab: shownTab,
                          onTab: (t) => setState(() => shownTab = t),
                          dpad: dpadOn,
                          onDpad: (on) => setState(() => dpadOn = on),
                          onApproach: canApproach ? () => tap('approach') : null,
                          approaching: approaching,
                          physicsOpen: physics,
                          onPhysics: (on) => setState(() => physics = on),
                          armPose: pose2,
                          track: shownTrack,
                          itemName: weighed?.$1,
                          itemMassGrams: weighed?.$2,
                          settings: settings,
                          armSource: link == ControlLink.connected ? armSource : ArmSimSource.simulation,
                          esp32Linked: esp32Linked,
                          stopped: gate.stopped,
                          stopReason: gate.stopReason,
                          skeleton: skeleton,
                          speed: state.pwmSpeed,
                          onSpeed: (v) {
                            tap('speed');
                            notifier.setPwmSpeed(v);
                          },
                          onStick: (v) => joystick.setDriveStick(v.dx, v.dy),
                          onDirection: (_) => tap('drive'),
                          onRelease: () => tap('wheels stop'),
                          frame: frame,
                          fps: 10,
                          scanQuizOn: true,
                          onScanQuiz: (_) => tap('scan quiz'),
                          voiceOn: true,
                          onVoice: (_) => tap('voice'),
                          onHome: () {
                            tap('home');
                            gate.home();
                          },
                          onPickUp: () {
                            tap('pick up');
                            gate.servo('gripper', 100);
                          },
                          onReleaseGripper: () {
                            tap('release');
                            gate.servo('gripper', 0);
                          },
                          gripper: 40,
                          onGripper: (v) {
                            tap('gripper');
                            gate.servo('gripper', v.round());
                          },
                          height: 112,
                          onHeight: (v) {
                            tap('height');
                            gate.servo('height', (v * 180).toInt());
                          },
                          reach: 72,
                          onReach: (v) {
                            tap('reach');
                            gate.servo('reach', (v * 180).toInt());
                          },
                          yaw: 0.5,
                          onYaw: (_) => tap('yaw'),
                          pitch: 0,
                          onPitch: (_) => tap('pitch'),
                          onBaseStick: (x) {
                            tap(x == 0 ? 'base stop' : 'base');
                            joystick.setArmStick(x);
                          },
                          onPower: () => tap('power'),
                          onConnect: () => tap('connect'),
                          onStop: stop,
                          onGo: () {
                            tap('go');
                            gate.resume();
                          },
                          missionDone: 2,
                          trophies: 222,
                          quizBadge: q.phase == WasteQuizPhase.idle ? null : 1,
                          quizWaiting: q.phase == WasteQuizPhase.identifying || q.phase == WasteQuizPhase.loadingQuestion,
                          onQuiz: () => tap('quiz'),
                          onHistory: () => tap('history'),
                          onAvatar: () => tap('avatar'),
                          onBack: () => tap('exit'),
                          onGuide: () => setState(() => guideOpen = true),
                          onAdvanced: () => tap('advanced'),
                          driveKey: keys[0],
                          stopKey: keys[1],
                          actionKey: keys[2],
                          quizKey: keys[3],
                          onLock: () => tap('lock'),
                          locked: locked,
                          locking: locking,
                          sortBubble: sortBubble,
                          onScan: () => tap('scan'),
                          lockBox: lockBox,
                          lockLabel: lockBox == null ? null : 'Kardus',
                          frameAspect: frameAspect,
                          overlays: [
                            Positioned.fill(
                              child: WasteQuizPopup(onStop: stop, showLauncher: false),
                            ),
                            if (guideOpen)
                              Positioned.fill(
                                child: PhoneGuide(
                                  driveKey: keys[0],
                                  stopKey: keys[1],
                                  actionKey: keys[2],
                                  quizKey: keys[3],
                                  initialStep: guideStep ?? 0,
                                  onStep: (s) => setState(() => shownTab = s == 2 ? ControlTab.arm : ControlTab.wheels),
                                  onStop: stop,
                                  onClose: () =>
                                      setState(() => guideOpen = false),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
  robot.sent.clear();
  taps.clear();
  return Rig(robot, gate, joystick);
}

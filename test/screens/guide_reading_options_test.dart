// Module guide PDFs per language and page style (decision 0244).
import 'package:elio/Screens/tabs/elearning/learn_content.dart';
import 'package:elio/Screens/tabs/elearning/lesson_page.dart';
import 'package:elio/models/guide_lesson.dart';
import 'package:elio/models/guide_pdfs.dart';
import 'package:elio/models/learning_progress.dart';
import 'package:elio/models/video_lesson.dart';
import 'package:elio/providers/learning_progress_provider.dart';
import 'package:elio/services/elearning_content_service.dart';
import 'package:elio/services/guide_progress.dart';
import 'package:elio/services/quiz_pdf_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../guides/g4_fixture.dart' as g4;
import '../guides/g4_test_app.dart';

const _reg = {
  'g': {
    'en': {GuidePdfStyle.light: 'en-l', GuidePdfStyle.dark: 'en-d'},
    'id': {GuidePdfStyle.light: 'id-l', GuidePdfStyle.dark: 'id-d'},
  },
};

GuideLesson _guide(String id, {String pdf = 'old.pdf'}) => GuideLesson(
  id: id,
  moduleId: 'hazardous',
  moduleTitle: 'M',
  title: 'T $id',
  description: '',
  pdfUrl: pdf,
  coverUrl: '',
  order: 1,
  isPublished: true,
);

Future<FakeFirebaseFirestore> _db({bool withB3Doc = false}) async {
  final db = FakeFirebaseFirestore();
  await db.collection('guide_lessons').doc('h1').set({
    'moduleId': 'hazardous',
    'title': 'Other',
    'pdfUrl': 'h1.pdf',
    'order': 2,
    'isPublished': true,
  });
  if (withB3Doc) {
    await db.collection('guide_lessons').doc('module5_hazardous_b3').set({
      'moduleId': 'hazardous',
      'title': 'From Firestore',
      'pdfUrl': 'fs.pdf',
      'order': 3,
      'isPublished': true,
    });
  }
  return db;
}

void main() {
  group('pdfUrlFor', () {
    test('registry hit for every language and page style', () {
      final g = _guide('g');
      for (final (lang, style, want) in [
        ('en', GuidePdfStyle.light, 'en-l'),
        ('en', GuidePdfStyle.dark, 'en-d'),
        ('id', GuidePdfStyle.light, 'id-l'),
        ('id', GuidePdfStyle.dark, 'id-d'),
      ]) {
        expect(g.pdfUrlFor(lang, style, registry: _reg), want);
      }
    });

    test('falls back to the lesson pdfUrl when the registry has none', () {
      expect(
        _guide('other').pdfUrlFor('id', GuidePdfStyle.dark, registry: _reg),
        'old.pdf',
      );
      expect(
        _guide('g').pdfUrlFor('fr', GuidePdfStyle.dark, registry: _reg),
        'old.pdf',
      );
      expect(_guide('g').pdfUrlFor('en', GuidePdfStyle.light), 'old.pdf');
    });
  });

  group('bundled B3 guide', () {
    test('is in the hazardous list when Firestore lacks it', () async {
      final s = ElearningContentService(firestore: await _db());
      final hazardous = await s.watchGuideLessons(moduleId: 'hazardous').first;
      expect(hazardous.map((g) => g.id), ['h1', 'module5_hazardous_b3']);
      final organic = await s.watchGuideLessons(moduleId: 'organic').first;
      expect(organic, isEmpty);
      final all = await s.watchGuideLessons().first;
      expect(all.map((g) => g.id), [
        'h1',
        'module5_hazardous_b3',
        'robot_arm_physics',
      ]);
    });

    test('a Firestore doc with the same id replaces it', () async {
      final s = ElearningContentService(firestore: await _db(withB3Doc: true));
      final list = await s.watchGuideLessons(moduleId: 'hazardous').first;
      expect(list.map((g) => g.id), ['h1', 'module5_hazardous_b3']);
      expect(list.last.title, 'From Firestore');
    });
  });

  group('robot arm guide (0251)', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    test('its four PDFs ship with the app', () async {
      for (final lang in ['en', 'id']) {
        for (final style in GuidePdfStyle.values) {
          final url = GuideLesson.bundledRobotArm.pdfUrlFor(lang, style);
          final pdf = await rootBundle.load(url);
          expect(
            String.fromCharCodes(pdf.buffer.asUint8List(0, 5)),
            '%PDF-',
            reason: url,
          );
        }
      }
    });

    test('belongs to no waste module', () async {
      final s = ElearningContentService(firestore: await _db());
      for (final (id, has) in [
        ('robot', true),
        ('organic', false),
        ('inorganic', false),
        ('hazardous', false),
      ]) {
        final ids = (await s.watchGuideLessons(
          moduleId: id,
        ).first).map((g) => g.id);
        expect(ids.contains('robot_arm_physics'), has, reason: id);
      }
    });
  });

  group('lesson page', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Future<ProviderContainer> pump(WidgetTester t, LearnLesson lesson) async {
      t.view
        ..physicalSize = const Size(390, 2400)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final db = await _db();
      late ProviderContainer c;
      await t.pumpWidget(
        G4TestApp(
          locale: ValueNotifier(const Locale('en')),
          overrides: [
            ...g4.guideOverrides(server: g4.FakeGuidesServer()),
            elearningContentServiceProvider.overrideWithValue(
              ElearningContentService(firestore: db),
            ),
            learningProgressProvider.overrideWith(_Progress.new),
          ],
          home: Builder(
            builder: (context) {
              c = ProviderScope.containerOf(context);
              return LessonPage(lesson: lesson);
            },
          ),
        ),
      );
      for (var i = 0; i < 8; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await t.pump(const Duration(milliseconds: 100));
      }
      return c;
    }

    testWidgets(
      'a guide shows Reading options; tapping Bahasa Indonesia saves the language',
      (t) async {
        final c = await pump(t, LearnLesson.guide(_guide('h1')));
        expect(
          find.textContaining('Reading options', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('Page style'), findsOneWidget);
        expect(c.read(guideProgressProvider).guideLang, isNull);
        await t.ensureVisible(find.text('Bahasa Indonesia'));
        await t.tap(find.text('Bahasa Indonesia'));
        await t.pump();
        expect(c.read(guideProgressProvider).guideLang, 'id');
        await t.tap(find.text('Dark'));
        await t.pump();
        expect(QuizPdfService.darkTheme.value, isTrue);
        QuizPdfService.darkTheme.value = false;
      },
    );

    testWidgets('a saved dark page style is shown on the guide screen', (
      t,
    ) async {
      SharedPreferences.setMockInitialValues({'pdf_theme_dark': true});
      QuizPdfService.darkTheme.value = false;
      await pump(t, LearnLesson.guide(_guide('h1')));
      expect(QuizPdfService.darkTheme.value, isTrue);
      QuizPdfService.darkTheme.value = false;
    });

    testWidgets('the robot arm guide opens like any guide', (t) async {
      await pump(
        t,
        const LearnLesson.guide(GuideLesson.bundledRobotArm),
      );
      expect(t.takeException(), isNull);
      expect(find.text('Page style'), findsOneWidget);
      expect(find.textContaining('Physics of the Sorting Arm'), findsWidgets);
    });

    testWidgets('a video has no Reading options', (t) async {
      await pump(t, LearnLesson.video(_video()));
      expect(
        find.textContaining('Reading options', findRichText: true),
        findsNothing,
      );
    });
  });
}

VideoLesson _video() => const VideoLesson(
  id: 'v1',
  moduleId: 'hazardous',
  sectionTitle: '',
  title: 'A video',
  description: '',
  durationMinutes: 5,
  durationSeconds: 300,
  durationLabel: '',
  videoUrl: '',
  thumbnailUrl: '',
  youtubeId: '',
  level: '',
  moduleLabel: '',
  status: 'ready',
  isFeatured: false,
  order: 1,
  isPublished: true,
);

class _Progress extends LearningProgressNotifier {
  @override
  Future<LearningProgress> build() async => LearningProgress(userId: 'guest');
}

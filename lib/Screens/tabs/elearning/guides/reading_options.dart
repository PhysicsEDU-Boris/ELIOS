import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../l10n/l10n.dart';
import '../../../../models/guide_pdfs.dart';
import '../../../../services/elio_feedback.dart';
import '../../../../services/guide_progress.dart';
import '../../../../services/quiz_pdf_service.dart';
import '../../../../widgets/learn/learn_ui.dart';
import 'guide_widgets.dart';

/// The student's page style as a registry key (the saved PDF theme, decision 0228).
GuidePdfStyle guidePdfStyleNow() =>
    QuizPdfService.darkTheme.value ? GuidePdfStyle.dark : GuidePdfStyle.light;

/// The guide language without watching (for the moment a guide opens).
String guideLangNow(WidgetRef ref) =>
    ref.read(guideProgressProvider).guideLang ??
    (ref.context.l10n.localeName == 'id' ? 'id' : 'en');

void _setLang(WidgetRef ref, int i) {
  elioFeedback(ElioSfx.tick, ElioHaptics.select);
  ref.read(guideProgressProvider.notifier).setGuideLang(i == 1 ? 'id' : 'en');
}

void _setDark(int i) {
  elioFeedback(ElioSfx.tick, ElioHaptics.select);
  QuizPdfService.setDarkTheme(i == 1);
}

/// "Reading options" on a guide's lesson page (Figma 994:60695): language and page style of its PDF.
class GuideReadingOptions extends ConsumerStatefulWidget {
  const GuideReadingOptions({super.key});

  @override
  ConsumerState<GuideReadingOptions> createState() =>
      _GuideReadingOptionsState();
}

class _GuideReadingOptionsState extends ConsumerState<GuideReadingOptions> {
  @override
  void initState() {
    super.initState();
    // The saved page style is otherwise read only by the quiz export sheets.
    unawaited(QuizPdfService.loadTheme());
  }

  @override
  Widget build(BuildContext context) {
    final p = context.elio;
    final lang = guideLangOf(ref);
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 6),
      child: Text(
        t,
        style: context.text.labelLarge?.copyWith(color: p.textSecondary),
      ),
    );
    return LearnCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.language_rounded, size: 20, color: p.primaryText),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: '${l10n.guideReadingOptions} ',
                    style: context.text.titleMedium,
                    children: [
                      TextSpan(
                        text: l10n.guideReadingSaved,
                        style: context.text.bodySmall?.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          label(l10n.guideLanguageLabel),
          LearnSegmented(
            labels: [l10n.g4LangEn, l10n.g4LangId],
            selected: lang == 'id' ? 1 : 0,
            fill: p.primary,
            onSelected: (i) => _setLang(ref, i),
          ),
          label(l10n.guidePageStyle),
          ValueListenableBuilder<bool>(
            valueListenable: QuizPdfService.darkTheme,
            builder: (_, dark, _) => LearnSegmented(
              labels: [l10n.pdfThemeLight, l10n.pdfThemeDark],
              icons: const [
                Icons.light_mode_outlined,
                Icons.dark_mode_outlined,
              ],
              selected: dark ? 1 : 0,
              fill: p.primary,
              onSelected: _setDark,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            l10n.guideReadingHint,
            style: context.text.bodySmall?.copyWith(color: p.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// Reader toolbar: language [EN | ID] on the left, page style on the right (Figma 995:61008).
class GuideReaderBar extends ConsumerWidget {
  const GuideReaderBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.elio;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Row(
        children: [
          Icon(Icons.language_rounded, size: 20, color: p.primaryText),
          const SizedBox(width: 8),
          SizedBox(
            width: 112,
            child: LearnSegmented(
              labels: const ['EN', 'ID'],
              selected: guideLangOf(ref) == 'id' ? 1 : 0,
              fill: p.primary,
              minHeight: 36,
              onSelected: (i) => _setLang(ref, i),
            ),
          ),
          const Spacer(),
          SizedBox(
            width: 176,
            child: ValueListenableBuilder<bool>(
              valueListenable: QuizPdfService.darkTheme,
              builder: (_, dark, _) => LearnSegmented(
                labels: [l10n.pdfThemeLight, l10n.pdfThemeDark],
                selected: dark ? 1 : 0,
                fill: p.primary,
                minHeight: 36,
                onSelected: _setDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

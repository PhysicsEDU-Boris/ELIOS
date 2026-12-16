import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

import '../../../models/guide_lesson.dart';
import '../../../services/quiz_pdf_service.dart';
import '../../../providers/learning_progress_provider.dart';
import '../../../services/guide_progress.dart';
import '../../../widgets/learn/learn_ui.dart';
import 'guides/reading_options.dart';
import 'learn_content.dart';
import 'package:elio/l10n/l10n.dart';

Future<void> openGuideLesson({
  required BuildContext context,
  required WidgetRef ref,
  required GuideLesson lesson,

  /// Daily guides keep their page in the guide progress store (0194): start page and page callback.
  int? dailyInitialPage,
  ValueChanged<int>? onDailyPage,
}) async {
  debugPrint('[StartupDiag] opening WebView/PDF only after user action');

  if (onDailyPage == null) await QuizPdfService.loadTheme();
  if (!context.mounted) return;
  final pdfUrl = _resolvePdfUrl(ref, lesson, daily: onDailyPage != null);
  if (pdfUrl.isEmpty) {
    _showGuideUnavailableMessage(context);
    return;
  }

  if (!context.mounted) return;
  final initialPage = onDailyPage == null
      ? ref
                .read(learningProgressProvider)
                .valueOrNull
                ?.guideReadProgress[lesson.id] ??
            0
      : dailyInitialPage ?? 0;
  await Navigator.of(context).push(
    learnRoute<void>(
      _GuidePdfPage(
        title: lesson.title,
        lesson: lesson,
        pdfUrl: pdfUrl,
        guideId: lesson.id,
        moduleId: lesson.moduleId,
        pageCount: lesson.pageCount,
        readTimeMinutes: lesson.readTimeMinutes,
        initialPage: initialPage,
        onPage: onDailyPage,
      ),
    ),
  );
}

/// Daily guides keep their own PDF; module guides use the student's language and page style.
String _resolvePdfUrl(
  WidgetRef ref,
  GuideLesson lesson, {
  required bool daily,
}) =>
    (daily
            ? lesson.pdfUrl
            : lesson.pdfUrlFor(guideLangNow(ref), guidePdfStyleNow()))
        .trim();

void _showGuideUnavailableMessage(BuildContext context) {
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(context.l10n.guidePdfUnavailable)));
}

class _GuidePdfPage extends ConsumerStatefulWidget {
  final String title;
  final GuideLesson lesson;
  final String pdfUrl;
  final String guideId;
  final String moduleId;
  final int pageCount;
  final int readTimeMinutes;
  final int initialPage;
  final ValueChanged<int>? onPage;

  const _GuidePdfPage({
    required this.title,
    required this.lesson,
    required this.pdfUrl,
    required this.guideId,
    required this.moduleId,
    required this.pageCount,
    required this.readTimeMinutes,
    required this.initialPage,
    this.onPage,
  });

  @override
  ConsumerState<_GuidePdfPage> createState() => _GuidePdfPageState();
}

class _GuidePdfPageState extends ConsumerState<_GuidePdfPage> {
  late final PdfViewerController _controller;
  LearningProgressNotifier? _progressNotifier;
  late String _url = widget.pdfUrl;
  late int _startPage = widget.initialPage;
  File? _cachedFile;
  var _isDownloading = true;
  var _loadFailed = false;
  var _effectivePageCount = 0;
  var _latestPageReached = 0;
  var _loggedPdfBuild = false;

  @override
  void initState() {
    super.initState();
    if (widget.onPage == null) {
      _progressNotifier = ref.read(learningProgressProvider.notifier);
    }
    _controller = PdfViewerController();
    _effectivePageCount = widget.pageCount < 0 ? 0 : widget.pageCount;
    _latestPageReached = _initialPageNumber();
    if (_hasOptions) QuizPdfService.darkTheme.addListener(_restyle);
    _loadPdf();
  }

  /// Module guides have the language / page style toolbar; daily guides do not.
  bool get _hasOptions => widget.onPage == null;

  /// A language or page style change loads that PDF and keeps the page.
  void _restyle() {
    final url = _resolvePdfUrl(ref, widget.lesson, daily: false);
    if (!mounted || url.isEmpty || url == _url) return;
    setState(() {
      _url = url;
      _startPage = _latestPageReached;
      _cachedFile = null;
      _isDownloading = true;
      _loadFailed = false;
    });
    _loadPdf();
  }

  Future<void> _loadPdf() async {
    final url = _url;
    try {
      final file = url.startsWith('assets/')
          ? await DefaultCacheManager().putFile(
              url,
              (await rootBundle.load(url)).buffer.asUint8List(),
              fileExtension: 'pdf',
            )
          : await DefaultCacheManager().getSingleFile(url);
      if (!mounted || url != _url) return;
      setState(() {
        _cachedFile = file;
        _isDownloading = false;
      });
    } catch (_) {
      if (!mounted || url != _url) return;
      setState(() {
        _loadFailed = true;
        _isDownloading = false;
      });
    }
  }

  @override
  void dispose() {
    if (_hasOptions) QuizPdfService.darkTheme.removeListener(_restyle);
    if (_latestPageReached > 0) {
      _saveProgressAfterDispose(
        _latestPageReached,
        pageCount: _effectivePageCount,
      );
    }
    super.dispose();
  }

  int _initialPageNumber() {
    final initial = _startPage <= 0 ? 1 : _startPage;
    if (_effectivePageCount <= 0) return initial;
    return initial.clamp(1, _effectivePageCount).toInt();
  }

  void _saveProgressAfterDispose(int pageReached, {required int pageCount}) {
    if (widget.onPage != null) {
      _saveLocalProgress(pageReached);
      return;
    }
    final notifier = _progressNotifier!;
    final guideId = widget.guideId;
    final moduleId = widget.moduleId;
    final readTimeMinutes = widget.readTimeMinutes;

    Future<void>(() {
      unawaited(
        notifier.updateGuideReadProgress(
          guideId,
          moduleId: moduleId,
          pageReached: pageReached,
          pageCount: pageCount,
          readMinutes: readTimeMinutes,
        ),
      );
    });
  }

  void _saveLocalProgress(int pageReached) => widget.onPage!(pageReached);

  void _saveProgress(int pageReached, {required int pageCount}) {
    if (widget.onPage != null) {
      _saveLocalProgress(pageReached);
      return;
    }
    unawaited(
      _progressNotifier!.updateGuideReadProgress(
        widget.guideId,
        moduleId: widget.moduleId,
        pageReached: pageReached,
        pageCount: pageCount,
        readMinutes: widget.readTimeMinutes,
      ),
    );
  }

  void _handleDocumentLoaded(PdfDocumentLoadedDetails details) {
    _effectivePageCount = details.document.pages.count;
    _latestPageReached = _initialPageNumber();
    _saveProgress(_latestPageReached, pageCount: _effectivePageCount);
  }

  void _handlePageChanged(PdfPageChangedDetails details) {
    final pageCount = _effectivePageCount > 0
        ? _effectivePageCount
        : details.isLastPage
        ? details.newPageNumber
        : widget.pageCount;
    _effectivePageCount = pageCount;
    _latestPageReached = details.newPageNumber;
    _saveProgress(_latestPageReached, pageCount: pageCount);
  }

  @override
  Widget build(BuildContext context) {
    if (!_loggedPdfBuild) {
      _loggedPdfBuild = true;
      debugPrint('[StartupDiag] building WebView/PDF screen');
    }

    if (_hasOptions) {
      ref.listen(
        guideProgressProvider.select((s) => s.guideLang),
        (_, _) => _restyle(),
      );
    }
    final p = context.elio;
    final ready = !_isDownloading && !_loadFailed && _cachedFile != null;
    final Widget body;
    if (_isDownloading) {
      body = Center(child: LearnSpinner(label: l10n.lnLoadingGuide));
    } else if (!ready) {
      body = SingleChildScrollView(
        child: LearnStateView(
          asset: LearnArt.stateOffline,
          title: l10n.guidePdfUnavailable,
          message: l10n.lnCheckOpenAgain,
        ),
      );
    } else {
      body = SfPdfViewer.file(
        _cachedFile!,
        key: ValueKey(_cachedFile!.path),
        controller: _controller,
        initialPageNumber: _initialPageNumber(),
        onDocumentLoaded: (details) {
          _handleDocumentLoaded(details);
          if (mounted) setState(() {});
        },
        onPageChanged: (details) {
          _handlePageChanged(details);
          if (mounted) setState(() {});
        },
        onDocumentLoadFailed: (_) {
          if (mounted) {
            setState(() => _loadFailed = true);
          }
        },
      );
    }

    return Scaffold(
      backgroundColor: p.background,
      appBar: AppBar(
        backgroundColor: p.background,
        surfaceTintColor: Colors.transparent,
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        bottom: _hasOptions
            ? const PreferredSize(
                preferredSize: Size.fromHeight(48),
                child: GuideReaderBar(),
              )
            : null,
      ),
      body: body,
      bottomNavigationBar: !ready
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                color: p.surface,
                border: Border(top: BorderSide(color: p.borderSubtle)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: l10n.lnPrevPage,
                        onPressed: _latestPageReached > 1
                            ? _controller.previousPage
                            : null,
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      Expanded(
                        child: Text(
                          _effectivePageCount > 0
                              ? l10n.lnPageOf(
                                  _latestPageReached,
                                  _effectivePageCount,
                                )
                              : l10n.lnPage(_latestPageReached),
                          textAlign: TextAlign.center,
                          style: context.text.labelLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.lnNextPage,
                        onPressed:
                            _effectivePageCount == 0 ||
                                _latestPageReached < _effectivePageCount
                            ? _controller.nextPage
                            : null,
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

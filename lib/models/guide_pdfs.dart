/// Page style of a module guide PDF; follows the saved PDF page style
/// (`QuizPdfService.darkTheme`, decision 0228).
enum GuidePdfStyle { light, dark }

/// The 4 PDFs of each module guide: guide id -> language -> page style -> URL.
/// Empty until the upload fills it; a missing entry falls back to the lesson's own pdfUrl.
const guidePdfs = <String, Map<String, Map<GuidePdfStyle, String>>>{};

String? guidePdfUrl(
  String guideId,
  String lang,
  GuidePdfStyle style, {
  Map<String, Map<String, Map<GuidePdfStyle, String>>> registry = guidePdfs,
}) => registry[guideId]?[lang]?[style];

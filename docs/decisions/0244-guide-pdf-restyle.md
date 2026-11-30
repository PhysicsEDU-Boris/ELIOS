# 0244: Module guide PDFs restyled: 4 PDFs per guide, chosen by guide language and PDF page style

- Status: Accepted; unit and widget tests only. The registry is empty until the PDFs are uploaded.
- Date: 2026-12-01
- Replaces: `_indonesianGuides` / `guideMediaUrl` in `content_media.dart`.

## Decision

- Every module guide (Learn tab, Firestore `guide_lessons`; not the Daily Guides) exists as 4 PDFs on
  Cloudinary: English / Indonesian x light / dark page style.
- `lib/models/guide_pdfs.dart` holds the const registry `guidePdfs` (guide id -> language -> `GuidePdfStyle` -> URL).
  `GuideLesson.pdfUrlFor(lang, style)` returns the registry URL, else the lesson's own `pdfUrl`, so a
  guide that is not uploaded yet (or a daily guide) still opens.
- Language is the existing guide-language preference (`guideProgressProvider.guideLang`, null = app language).
  Page style is the saved PDF page style (`QuizPdfService.darkTheme`, 0228); no second preference.
- The guide screen has a "Reading options" card (language + page style); the reader has a toolbar with
  the same two controls. Changing either loads the matching PDF and keeps the page. Daily guides open the
  reader without the toolbar and keep their own PDF.
- New guide "Module 5 · Hazardous & Toxic Waste (B3)" (`module5_hazardous_b3`, module `hazardous`) is bundled in
  the app (`GuideLesson.bundledB3`, empty `pdfUrl`, the registry supplies the PDFs). It is added to the guide
  lists only when Firestore has no doc with that id, so a later Firestore doc wins.
- `openGuideLesson` resolves the URL first and shows "unavailable" only when the resolved URL is empty.

## Consequence

The 4 old Indonesian PDF swaps are removed with `_indonesianGuides`. Until the registry is filled, Indonesian
students get the original (English) module PDFs, and B3 shows "unavailable".

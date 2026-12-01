# 0244: Module guide PDFs restyled: 4 PDFs per guide, chosen by guide language and PDF page style

- Status: Accepted. Figma: file J2jSbARJSyJCStNFeWkWDj, page "ELIOS 3", section 19 (982:57640).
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

## The PDFs

- Drawn by `tools/guide_pdf/generate_guides_test.dart` (`flutter test tools/guide_pdf/generate_guides_test.dart`
  writes `build/guide_pdfs/<id>_<lang>_<light|dark>.pdf`) from `tools/guide_pdf/guides_*.json`, in the quiz-export
  style (0228): curved green header, tilted photo, module stamp, guide map with page numbers, leaf cards,
  "In plain words" cards with the robot, key-idea tickets, ELIOS tips, step paths, notes lines. Larger type than
  the old PDFs (body 11.5 pt). Tables repeat their header row when they cross a page; other cards never split.
- Content: the 4 original guide texts (EN) with an Indonesian translation, plus added explanations and worked
  examples; Module 5 is written from Chapter 2 of the course module (`docs/module/...B3...pdf`).
- Photos (`assets/guides/photos/`, 512 px JPEG) are AI-generated illustrations (Figma AI); each footer says
  "illustrative photos". Replace with real photos when available, then regenerate and re-upload.
- Font: Google Sans Flex has no arrow glyph; the generator falls back to Google Sans Code for it. Δ and ∝ were
  rewritten out of the text.
- Hosted on Cloudinary `mrmo3iye`, folder `elios/guides`, public id `<id>_<lang>_<style>`. "Allow delivery of PDF
  and ZIP files" was switched on for that cloud (off by default; without it every PDF returns 401). Uploaded with
  a temporary unsigned preset that was deleted afterwards. To update a PDF, upload a new version from the Media
  Library (or a new public id) and update the URL in `guidePdfs`.

## Consequence

The 4 old Indonesian PDF swaps (`_indonesianGuides`) are removed: the registry covers all module guides.
A guide id missing from the registry still opens its Firestore `pdfUrl` in every language and style.

## Firestore (1 Dec 2026)

`guide_lessons` now points at the new PDFs, so app versions without this change also open them:
the 4 module guides have `pdfUrl` = English light, `i18n.id.pdfUrl` = Indonesian light, and the new
`pageCount` / `readTimeMinutes`; `module5_hazardous_b3` was added (published, with `i18n.id` title,
module title, description and PDF). The bundled B3 lesson stays as a fallback; the Firestore doc wins.
The old PDFs (`ks5c3ln4`, `zkebg27g`) were not deleted; nothing references them any more.

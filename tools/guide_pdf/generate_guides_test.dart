// Draws the module guide PDFs (Figma "19 · Guide PDFs restyle", 982:57640;
// decision 0241) from tools/guide_pdf/guides_*.json: every guide in English and
// Indonesian, light and dark, in the quiz-export style (decision 0228).
//
//   flutter test tools/guide_pdf/generate_guides_test.dart
//
// Writes build/guide_pdfs/<guideId>_<lang>_<light|dark>.pdf for upload. A guide marked "bundled"
// (guides_6.json, 0251) goes to assets/guides/pdf/ instead: it ships with the app and opens offline.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data' show ByteData;
import 'dart:ui' show Size;

import 'package:elio/services/robot/arm_physics.dart';
import 'package:elio/services/robot/arm_run.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'arm_pictures.dart';

const _w = 595.0, _pad = 40.0, _body = _w - 2 * _pad;

PdfColor _hex(String h) => PdfColor.fromHex(h);
PdfColor _mix(PdfColor a, PdfColor b, double t) => PdfColor(
  a.red + (b.red - a.red) * t,
  a.green + (b.green - a.green) * t,
  a.blue + (b.blue - a.blue) * t,
);
double _deg(double d) => d * math.pi / 180;

/// One mode of the guide palette (Figma section 19 tokens; the green header,
/// stickers and polaroids stay the same in both).
class _Palette {
  _Palette(this.dark)
    : bg = _hex(dark ? '#0f172a' : '#ffffff'),
      card = _hex(dark ? '#1e293b' : '#ffffff'),
      text = _hex(dark ? '#f8fafc' : '#0f172a'),
      text2 = _hex(dark ? '#cbd5e1' : '#334155'),
      text3 = _hex(dark ? '#b6c2d2' : '#475569'),
      border = _hex(dark ? '#334155' : '#e2e8f0'),
      ok = _hex(dark ? '#4ade80' : '#15803d'),
      info = _hex(dark ? '#22d3ee' : '#0e7490'),
      err = _hex(dark ? '#fca5a5' : '#b91c1c'),
      warn = _hex(dark ? '#fbbf24' : '#b45309'),
      g = _hex(dark ? '#4ade80' : '#16a34a'),
      c = _hex(dark ? '#22d3ee' : '#0e7490'),
      r = _hex(dark ? '#f87171' : '#dc2626'),
      a = _hex(dark ? '#fbbf24' : '#b45309');
  final bool dark;
  final PdfColor bg, card, text, text2, text3, border, ok, info, err, warn;
  final PdfColor g, c, r, a;
  PdfColor tint(PdfColor tone, double light) =>
      _mix(card, tone, dark ? .12 : light);
  PdfColor edge(PdfColor tone) => _mix(card, tone, dark ? .45 : .4);
}

final _green = _hex('#4ade80'),
    _greenDeep = _hex('#16a34a'),
    _greenMid = _hex('#22c55e'),
    _ink = _hex('#0f172a'),
    _leafInk = _hex('#15803d');

class _Labels {
  const _Labels(this.m);
  final Map<String, String> m;
  String operator [](String k) => m[k]!;
}

const _en = _Labels({
  'mod': 'Module',
  'guide': 'Guide',
  'PAGE': 'PAGE',
  'OF': 'OF',
  'of': 'of',
  'ps': 'P.',
  'inThis': 'In this guide',
  'inSub': '· every section, with its page',
  'out': 'Learning outcomes',
  'notes': 'My notes',
  'notesSub': '· write it in your own words',
  'min': 'min read',
  'pages': 'pages',
  'SEC': 'SECTION',
  'brand': 'ELIOS · Environmental Physics guide',
  'tag': 'EN · ENGLISH',
  's1': 'Environmental Physics · Fisika Lingkungan',
  's2': 'Physics Education Study Programme · Semester 2025/2026',
  'plain': 'In plain words',
  'tip': 'Tip from ELIOS',
  'idea': 'Key idea',
  'photos': 'illustrative photos',
  'robot': 'What the robot is doing',
  'eq': 'Formula',
  'try': 'Try it in the app',
  'shoulder': 'Shoulder',
  'elbow': 'Elbow',
  'gripper': 'Gripper',
  'released': 'released',
});
const _id = _Labels({
  'mod': 'Modul',
  'guide': 'Panduan',
  'PAGE': 'HALAMAN',
  'OF': 'DARI',
  'of': 'dari',
  'ps': 'Hal.',
  'inThis': 'Isi panduan',
  'inSub': '· setiap bagian beserta halamannya',
  'out': 'Tujuan belajar',
  'notes': 'Catatanku',
  'notesSub': '· tulis dengan kata-katamu sendiri',
  'min': 'mnt baca',
  'pages': 'halaman',
  'SEC': 'BAGIAN',
  'brand': 'ELIOS · Panduan Fisika Lingkungan',
  'tag': 'ID · BAHASA INDONESIA',
  's1': 'Fisika Lingkungan · Environmental Physics',
  's2': 'Program Studi Pendidikan Fisika · Semester 2025/2026',
  'plain': 'Penjelasan sederhana',
  'tip': 'Tips dari ELIOS',
  'idea': 'Ide utama',
  'photos': 'foto ilustrasi',
  'robot': 'Yang terjadi di robot',
  'eq': 'Rumus',
  'try': 'Coba di aplikasi',
  'shoulder': 'Bahu',
  'elbow': 'Siku',
  'gripper': 'Penjepit',
  'released': 'dilepas',
});

/// Fonts, art and photos, read from the repo once.
class _Assets {
  _Assets()
    : regular = _font('Regular'),
      medium = _font('Medium'),
      semi = _font('SemiBold'),
      bold = _font('Bold'),
      // Google Sans Flex has no arrow glyph; the code font's default outlines do.
      symbols = pw.Font.ttf(
        File(
          'assets/fonts/GoogleSansCode-Variable.ttf',
        ).readAsBytesSync().buffer.asByteData(),
      ),
      // Neither app font has Greek letters; the equations' fonts do.
      maths = [
        for (final f in ['Main-Regular', 'Math-Italic'])
          pw.Font.ttf(ByteData.sublistView(katexFont(f))),
      ];
  final pw.Font regular, medium, semi, bold, symbols;
  final List<pw.Font> maths;
  static pw.Font _font(String w) => pw.Font.ttf(
    File(
      'assets/fonts/pdf/GoogleSansFlex-$w.ttf',
    ).readAsBytesSync().buffer.asByteData(),
  );
  final _svg = <String, String>{};
  String svg(String path) =>
      _svg[path] ??= File('assets/illustrations/$path.svg').readAsStringSync();
  final _photo = <String, pw.MemoryImage>{};
  pw.MemoryImage photo(String key) => _photo[key] ??= pw.MemoryImage(
    File('assets/guides/photos/$key.jpg').readAsBytesSync(),
  );
}

String _markSvg(PdfColor c) {
  final h = c.toHex().substring(0, 7);
  return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 150 150">'
      '<path fill="$h" d="M17.6954 122.7C12.7454 66 59.9954 18 128.6954 14.7L17.6954 '
      '122.7ZM135.2954 21.3C137.9954 90 92.9954 135 24.2954 129.3L135.2954 21.3Z"/>'
      '<rect fill="$h" x="92.9954" y="126" width="39" height="12" rx="2.25"/></svg>';
}

const _checkSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 12 12"><circle cx="6" cy="6" r="6" fill="#4ade80"/>'
    '<path d="M3.5 6.2l1.7 1.7 3.3-3.6" stroke="#0f172a" stroke-width="1.4" fill="none" stroke-linecap="round" stroke-linejoin="round"/></svg>';

class _Guide {
  _Guide(this.a, this.g, this.lang, bool dark)
    : p = _Palette(dark),
      l = lang == 'id' ? _id : _en,
      t = (g[lang] as Map).cast<String, dynamic>();
  final _Assets a;
  final Map<String, dynamic> g, t;
  final String lang;
  final _Palette p;
  final _Labels l;

  List<Map<String, dynamic>> get secs => [
    for (final s in t['secs'] as List) (s as Map).cast<String, dynamic>(),
  ];

  PdfColor get tone => switch (g['module']) {
    'inorganic' => _hex('#0e7490'),
    'hazardous' => _hex('#dc2626'),
    _ => _leafInk, // organic and robot
  };
  String get bin => switch (g['module']) {
    'inorganic' => 'home/bin_anorganik',
    'hazardous' => 'home/bin_b3',
    _ => 'home/bin_organik',
  };

  // ── Text and small parts ────────────────────────────────────────────────

  pw.TextStyle s(
    double size,
    int w,
    PdfColor color, {
    double sp = 0,
    double lead = 0,
  }) => pw.TextStyle(
    font: w >= 700
        ? a.bold
        : w >= 600
        ? a.semi
        : w >= 500
        ? a.medium
        : a.regular,
    fontFallback: [a.symbols, ...a.maths],
    fontSize: size,
    color: color,
    letterSpacing: sp,
    lineSpacing: lead,
  );
  pw.Widget tx(String text, pw.TextStyle st, {pw.TextAlign? align}) =>
      pw.Text(text, style: st, textAlign: align);
  pw.Widget over(String text, PdfColor color) =>
      tx(text.toUpperCase(), s(8.5, 600, color, sp: .85));
  pw.Widget svg(String path, double w, double h) =>
      pw.SvgImage(svg: a.svg(path), width: w, height: h);
  pw.Widget mark(double size, PdfColor c) =>
      pw.SvgImage(svg: _markSvg(c), width: size, height: size);
  pw.Widget squiggle(double w) => pw.SvgImage(
    svg: a
        .svg('scan/squiggle')
        .replaceAll(RegExp(r'stroke="[^"]*"'), 'stroke="#22c55e"'),
    width: w,
    height: 7,
    fit: pw.BoxFit.fill,
  );
  pw.Widget dot(double d, PdfColor c) => pw.Container(
    width: d,
    height: d,
    decoration: pw.BoxDecoration(color: c, shape: pw.BoxShape.circle),
  );
  pw.Widget circleText(
    String txt,
    double d,
    PdfColor fill,
    PdfColor fg, {
    PdfColor? edge,
  }) => pw.Container(
    width: d,
    height: d,
    alignment: pw.Alignment.center,
    decoration: pw.BoxDecoration(
      color: fill,
      shape: pw.BoxShape.circle,
      border: edge == null ? null : pw.Border.all(color: edge, width: 1.5),
    ),
    child: tx(txt, s(txt.length > 3 ? 7 : 9.5, 700, fg)),
  );
  pw.Widget rot(double figmaDeg, pw.Widget child) =>
      pw.Transform.rotateBox(angle: _deg(figmaDeg), child: child);
  static const _leaf = pw.BorderRadius.only(
    topLeft: pw.Radius.circular(18),
    bottomRight: pw.Radius.circular(18),
    topRight: pw.Radius.circular(4),
    bottomLeft: pw.Radius.circular(4),
  );
  pw.BoxDecoration card(
    PdfColor fill,
    PdfColor edge, {
    pw.BorderRadius? shape,
    double radius = 14,
    double width = 1.25,
  }) => pw.BoxDecoration(
    color: fill,
    borderRadius: shape ?? pw.BorderRadius.circular(radius),
    border: pw.Border.all(color: edge, width: width),
  );
  pw.Widget whitePill(
    String txt, {
    double size = 8.5,
    PdfColor? color,
    double r = 9,
  }) => pw.Container(
    padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
    decoration: pw.BoxDecoration(
      color: PdfColors.white,
      borderRadius: pw.BorderRadius.circular(r),
    ),
    child: tx(txt, s(size, 700, color ?? _leafInk, sp: .4)),
  );

  /// A white print photo with a caption, tilted like the export's scan photo.
  pw.Widget polaroid(String key, String cap, double tilt, double size) => rot(
    tilt,
    pw.Container(
      width: size + 16,
      padding: const pw.EdgeInsets.fromLTRB(8, 8, 8, 9),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: _hex('#e2e8f0')),
      ),
      child: pw.Column(
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          pw.ClipRRect(
            horizontalRadius: 3,
            verticalRadius: 3,
            child: pw.Image(
              a.photo(key),
              width: size,
              height: size * .82,
              fit: pw.BoxFit.cover,
            ),
          ),
          pw.SizedBox(height: 7),
          tx(
            cap,
            s(8.5, 500, _hex('#334155'), lead: 1.5),
            align: pw.TextAlign.center,
          ),
        ],
      ),
    ),
  );

  // ── Blocks ──────────────────────────────────────────────────────────────

  pw.Widget head(String n, String title) => pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.center,
    children: [
      pw.Container(
        width: 34,
        height: 34,
        alignment: pw.Alignment.center,
        decoration: pw.BoxDecoration(
          color: _green,
          borderRadius: const pw.BorderRadius.only(
            topLeft: pw.Radius.circular(17),
            bottomRight: pw.Radius.circular(17),
            topRight: pw.Radius.circular(5),
            bottomLeft: pw.Radius.circular(5),
          ),
        ),
        child: tx(n, s(n.length > 3 ? 9.5 : 11.5, 700, _ink)),
      ),
      pw.SizedBox(width: 11),
      pw.Expanded(child: tx(title, s(17, 700, p.text, lead: 2))),
    ],
  );
  pw.Widget para(String v) => tx(v, s(11.5, 400, p.text, lead: 4.5));
  pw.Widget subh(String v) => tx(v, s(13, 600, p.ok));
  pw.Widget ul(List items) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      for (final it in items)
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 6),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 5, right: 9),
                child: dot(6, _greenMid),
              ),
              pw.Expanded(child: tx('$it', s(11.5, 400, p.text, lead: 4))),
            ],
          ),
        ),
    ],
  );
  pw.Widget defs(List rows) => pw.Container(
    padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    decoration: card(p.card, p.edge(p.g), shape: _leaf),
    child: pw.Column(
      children: [
        for (var i = 0; i < rows.length; i++)
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 10),
            decoration: i == rows.length - 1
                ? null
                : pw.BoxDecoration(
                    border: pw.Border(bottom: pw.BorderSide(color: p.border)),
                  ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.SizedBox(
                  width: 124,
                  child: tx('${rows[i][0]}', s(10.5, 600, p.ok, lead: 3)),
                ),
                pw.SizedBox(width: 14),
                pw.Expanded(
                  child: tx('${rows[i][1]}', s(10.5, 400, p.text, lead: 3.5)),
                ),
              ],
            ),
          ),
      ],
    ),
  );
  pw.Widget table(Map spec) {
    final h = (spec['h'] as List).cast<String>();
    final w = (spec['w'] as List).map((e) => (e as num).toDouble()).toList();
    final rows = (spec['r'] as List)
        .map((r) => (r as List).cast<String>())
        .toList();
    pw.Widget cell(String v, pw.TextStyle st) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      child: tx(v, st),
    );
    return pw.Container(
      decoration: card(p.card, p.edge(p.g)),
      child: pw.ClipRRect(
        horizontalRadius: 14,
        verticalRadius: 14,
        child: pw.Table(
          columnWidths: {
            for (var i = 0; i < w.length; i++) i: pw.FlexColumnWidth(w[i]),
          },
          border: pw.TableBorder(
            horizontalInside: pw.BorderSide(color: p.border),
          ),
          children: [
            pw.TableRow(
              repeat: true,
              decoration: pw.BoxDecoration(color: p.tint(p.g, .08)),
              children: [
                for (var i = 0; i < h.length; i++)
                  pw.Padding(
                    padding: pw.EdgeInsets.fromLTRB(
                      i == 0 ? 12 : 6,
                      9,
                      i == h.length - 1 ? 12 : 6,
                      9,
                    ),
                    child: tx(h[i].toUpperCase(), s(8.5, 700, p.ok, sp: .7)),
                  ),
              ],
            ),
            for (var j = 0; j < rows.length; j++)
              pw.TableRow(
                decoration: j.isOdd
                    ? pw.BoxDecoration(color: p.tint(p.g, .025))
                    : null,
                children: [
                  for (var i = 0; i < rows[j].length; i++)
                    pw.Padding(
                      padding: pw.EdgeInsets.only(
                        left: i == 0 ? 6 : 0,
                        right: i == rows[j].length - 1 ? 6 : 0,
                      ),
                      child: cell(
                        rows[j][i],
                        s(10.5, i == 0 ? 600 : 400, p.text, lead: 2.5),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  pw.Widget pics(List list) {
    final size = list.length == 1
        ? 200.0
        : list.length == 2
        ? 172.0
        : 132.0;
    const tilts = [-3.0, 2.5, -2.0];
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.center,
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < list.length; i++) ...[
            if (i > 0) pw.SizedBox(width: 22),
            polaroid('${list[i][0]}', '${list[i][1]}', tilts[i], size),
          ],
        ],
      ),
    );
  }

  pw.Widget picnote(List b) => pw.Container(
    padding: const pw.EdgeInsets.fromLTRB(12, 12, 16, 12),
    decoration: card(p.tint(p.g, .04), p.edge(p.g), shape: _leaf),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        polaroid('${b[1]}', '${b[2]}', -3, 138),
        pw.SizedBox(width: 16),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              over('${b[3]}', p.ok),
              pw.SizedBox(height: 5),
              tx('${b[4]}', s(13.5, 700, p.text, lead: 2)),
              pw.SizedBox(height: 5),
              tx('${b[5]}', s(11, 400, p.text, lead: 4)),
            ],
          ),
        ),
      ],
    ),
  );

  pw.Widget explain(String title, String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 18),
    child: pw.Stack(
      overflow: pw.Overflow.visible,
      children: [
        pw.Container(
          width: _body,
          padding: const pw.EdgeInsets.fromLTRB(20, 16, 20, 16),
          decoration: card(p.card, p.g, shape: _leaf, width: 1.5),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              over(l['plain'], p.ok),
              pw.SizedBox(height: 6),
              pw.Padding(
                padding: const pw.EdgeInsets.only(right: 58),
                child: tx(title, s(13.5, 700, p.text, lead: 2)),
              ),
              pw.SizedBox(height: 6),
              tx(text, s(11, 400, p.text, lead: 4.5)),
            ],
          ),
        ),
        pw.Positioned(
          right: 16,
          top: -24,
          child: svg('robot/robot_talking', 44, 50),
        ),
      ],
    ),
  );

  pw.Widget ticket(PdfColor tone, double light, pw.Widget child) => pw.Stack(
    overflow: pw.Overflow.visible,
    children: [
      pw.Container(
        width: _body,
        padding: const pw.EdgeInsets.fromLTRB(22, 14, 22, 14),
        decoration: card(p.tint(tone, light), p.edge(tone)),
        child: child,
      ),
      for (final left in [true, false])
        pw.Positioned(
          left: left ? -8 : null,
          right: left ? null : -8,
          top: 0,
          bottom: 0,
          child: pw.Center(
            child: pw.Container(
              width: 16,
              height: 16,
              decoration: pw.BoxDecoration(
                color: p.bg,
                shape: pw.BoxShape.circle,
                border: pw.Border.all(color: p.edge(tone), width: 1.25),
              ),
            ),
          ),
        ),
    ],
  );

  pw.Widget idea(String? title, String text) => ticket(
    p.c,
    .07,
    pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        svg('home/quest_target', 38, 38),
        pw.SizedBox(width: 14),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              over(title ?? l['idea'], p.info),
              pw.SizedBox(height: 4),
              tx(text, s(12, 600, p.text, lead: 4)),
            ],
          ),
        ),
      ],
    ),
  );

  pw.Widget tip(String text) => pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.center,
    children: [
      svg('home/bulb_buddy', 44, 44),
      pw.SizedBox(width: 14),
      pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: card(p.tint(p.a, .06), p.edge(p.a)),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              over(l['tip'], p.warn),
              pw.SizedBox(height: 4),
              tx(text, s(11.5, 600, p.text, lead: 4)),
            ],
          ),
        ),
      ),
    ],
  );

  pw.Widget warn(String title, String text) => pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Padding(
        padding: const pw.EdgeInsets.only(top: 4),
        child: svg('robot/robot_thinking', 38, 44),
      ),
      pw.SizedBox(width: 12),
      pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: pw.BoxDecoration(
            color: p.tint(p.r, .08),
            border: pw.Border.all(color: p.edge(p.r), width: 1.25),
            borderRadius: const pw.BorderRadius.only(
              topLeft: pw.Radius.circular(4),
              topRight: pw.Radius.circular(14),
              bottomRight: pw.Radius.circular(14),
              bottomLeft: pw.Radius.circular(14),
            ),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              over(title, p.err),
              pw.SizedBox(height: 5),
              tx(text, s(11, 400, p.text, lead: 4)),
            ],
          ),
        ),
      ),
    ],
  );

  pw.Widget steps(String title, List items) => pw.Container(
    padding: const pw.EdgeInsets.fromLTRB(18, 14, 18, 14),
    decoration: card(p.card, p.edge(p.g)),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        over(title, p.ok),
        for (var i = 0; i < items.length; i++)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 8),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                circleText('${i + 1}', 24, _green, _ink),
                pw.SizedBox(width: 10),
                pw.Expanded(
                  child: pw.Padding(
                    padding: const pw.EdgeInsets.only(top: 3),
                    child: tx('${items[i]}', s(11, 400, p.text, lead: 4)),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  // ── The robot's blocks (0251) ───────────────────────────────────────────

  final _pictures = <String, pw.MemoryImage>{};

  /// Every picture of the arm the guide shows; the PDF widgets cannot wait for them.
  Future<void> drawPictures() async {
    Future<void> draw(String bin, num grams, num at, Figure f) async {
      final size = f == Figure.step ? const Size(300, 240) : const Size(340, 240);
      final png = await armPicture(exampleRun(bin, grams.toDouble()), at.toDouble(), f, lang: lang, dark: p.dark, size: size);
      _pictures['$bin $grams $at ${f.name}'] = pw.MemoryImage(img.encodeJpg(img.decodePng(png)!, quality: 88));
    }

    for (final sc in secs) {
      for (final b in (sc['b'] as List).cast<List>()) {
        if (b[0] == 'robot') await draw(b[2], b[3], b[4], Figure.values.byName(b[1]));
        if (b[0] == 'armsteps') {
          for (final st in b[3] as List) {
            await draw(b[1], b[2], st[0], Figure.step);
          }
        }
      }
    }
  }

  pw.Widget picture(String key, double w, double h) => pw.ClipRRect(
    horizontalRadius: 9,
    verticalRadius: 9,
    child: pw.Image(_pictures[key]!, width: w, height: h, fit: pw.BoxFit.cover),
  );

  /// ['robot', figure, bin, grams, second, caption, title, text]
  pw.Widget robot(List b) => pw.Container(
    padding: const pw.EdgeInsets.fromLTRB(12, 12, 16, 12),
    decoration: card(p.tint(p.g, .04), p.edge(p.g), shape: _leaf),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            picture('${b[2]} ${b[3]} ${b[4]} ${b[1]}', 204, 144),
            pw.SizedBox(height: 5),
            tx('${b[5]}', s(9.5, 500, p.text2)),
          ],
        ),
        pw.SizedBox(width: 16),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              over(l['robot'], p.ok),
              pw.SizedBox(height: 5),
              tx('${b[6]}', s(13.5, 700, p.text, lead: 2)),
              pw.SizedBox(height: 5),
              tx('${b[7]}', s(11, 400, p.text, lead: 4)),
            ],
          ),
        ),
      ],
    ),
  );

  /// ['armsteps', bin, grams, [[second, title, what happens, physics]]]
  pw.Widget armSteps(List b) {
    final st = b[3] as List;
    pw.Widget one(int i) => pw.Container(
      width: 163,
      height: 210,
      padding: const pw.EdgeInsets.all(10),
      decoration: card(p.card, p.edge(p.g), shape: _leaf),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          picture('${b[1]} ${b[2]} ${st[i][0]} step', 143, 92),
          pw.SizedBox(height: 7),
          pw.Row(children: [
            circleText('${i + 1}', 19, _green, _ink),
            pw.SizedBox(width: 6),
            pw.Expanded(child: tx('${st[i][1]}', s(11.5, 700, p.text))),
          ]),
          pw.SizedBox(height: 5),
          tx('${st[i][2]}', s(10, 400, p.text, lead: 2)),
          pw.SizedBox(height: 4),
          tx('${st[i][3]}', s(10, 600, p.ok, lead: 2)),
        ],
      ),
    );
    pw.Widget row(int from) => pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [for (var i = from; i < from + 3; i++) one(i)],
    );
    return pw.Column(children: [row(0), pw.SizedBox(height: 12), row(3)]);
  }

  /// ['eq', formula, what the letters mean, with the robot's numbers, note]
  pw.Widget equation(List b) => pw.Container(
    width: _body,
    padding: const pw.EdgeInsets.fromLTRB(18, 13, 18, 13),
    decoration: card(p.tint(p.c, .07), p.edge(p.c)),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        over(l['eq'], p.info),
        pw.SizedBox(height: 6),
        tx('${b[1]}', s(21, 700, p.text)),
        pw.SizedBox(height: 7),
        tx('${b[2]}', s(10, 500, p.text2, lead: 3)),
        pw.SizedBox(height: 7),
        tx('${b[3]}', s(11.5, 600, p.text, lead: 3)),
        pw.SizedBox(height: 5),
        tx('${b[4]}', s(11, 400, p.text, lead: 4)),
      ],
    ),
  );

  pw.Widget tryIt(String text) => pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.center,
    children: [
      svg('robot/robot_excited', 42, 48),
      pw.SizedBox(width: 14),
      pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: card(p.tint(p.a, .06), p.edge(p.a)),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [over(l['try'], p.warn), pw.SizedBox(height: 4), tx(text, s(11, 500, p.text, lead: 4))],
          ),
        ),
      ),
    ],
  );

  /// ['chart', title, bin, grams, kind]: the app's own numbers over the whole sort.
  pw.Widget chart(List b) {
    final run = exampleRun('${b[2]}', (b[3] as num).toDouble());
    final (lines, low, high, unit) = switch (b[4]) {
      'torque' => (
        [(l['shoulder'], p.g, (RunPoint q) => q.torqueNm[0]), (l['elbow'], p.c, (RunPoint q) => q.torqueNm[1])],
        0.0, .8, 'N·m',
      ),
      'energy' => ([('Ep', p.g, (RunPoint q) => q.potentialMj)], 0.0, 60.0, 'mJ'),
      _ => (
        [(l['elbow'], p.c, (RunPoint q) => servoPulseUs(q.servo[3])), (l['gripper'], p.r, (RunPoint q) => servoPulseUs(q.servo[0]))],
        500.0, 2500.0, 'µs',
      ),
    };
    const w = 412.0, h = 96.0;
    double x(double t) => t / run.seconds * w;
    double y(double v) => 4 + (h - 8) * (1 - (v - low) / (high - low));
    String n(double v) => v < 1 && v > 0 ? v.toStringAsFixed(1).replaceAll('.', lang == 'id' ? ',' : '.') : v.toStringAsFixed(0);
    String c(PdfColor v) => v.toHex().substring(0, 7);
    final svg = StringBuffer('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 $w $h">');
    for (final v in [low, (low + high) / 2, high]) {
      svg.write('<path d="M0 ${y(v)}H$w" stroke="${c(p.border)}" stroke-width="1" fill="none"/>');
    }
    final off = x(run.releasedAt!);
    svg.write('<path d="M$off 0V$h" stroke="${c(p.text3)}" stroke-width="1" stroke-dasharray="3 3" fill="none"/>');
    for (final (_, color, value) in lines) {
      final d = [for (final (i, q) in run.points.indexed) '${i == 0 ? 'M' : 'L'}${x(q.t).toStringAsFixed(1)} ${y(value(q)).toStringAsFixed(1)}'];
      svg.write('<path d="${d.join()}" stroke="${c(color)}" stroke-width="2" stroke-linejoin="round" fill="none"/>');
    }
    svg.write('</svg>');
    final small = s(8.5, 500, p.text3);
    return pw.Container(
      padding: const pw.EdgeInsets.fromLTRB(16, 12, 12, 11),
      decoration: card(p.card, p.edge(p.g), shape: _leaf),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          tx('${b[1]}', s(12, 700, p.text)),
          pw.SizedBox(height: 5),
          pw.Row(children: [
            for (final (name, color, _) in lines) ...[
              dot(7, color),
              pw.SizedBox(width: 4),
              tx(name, s(9.5, 600, p.text2)),
              pw.SizedBox(width: 12),
            ],
          ]),
          pw.SizedBox(height: 6),
          pw.SizedBox(
            width: w + 60,
            height: h + 14,
            child: pw.Stack(children: [
              pw.Positioned(left: 0, top: 0, child: pw.SvgImage(svg: '$svg', width: w, height: h)),
              for (final v in [low, (low + high) / 2, high])
                pw.Positioned(left: w + 7, top: y(v) - 5, child: tx(v == high ? '${n(v)} $unit' : n(v), small)),
              pw.Positioned(left: 0, top: h + 3, child: tx('0', small)),
              pw.Positioned(left: off - 14, top: h + 3, child: tx(l['released'], small)),
              pw.Positioned(left: w - 22, top: h + 3, child: tx('${run.seconds.round()} s', small)),
            ]),
          ),
        ],
      ),
    );
  }

  /// [[picture, name, mass and bin, topic, what to look for]]
  pw.Widget wastes(List rows) => col([
    for (final r in rows)
      pw.Container(
        padding: const pw.EdgeInsets.fromLTRB(14, 9, 16, 9),
        decoration: card(p.card, p.edge(p.g), shape: _leaf),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            svg('waste/${r[0]}', 42, 42),
            pw.SizedBox(width: 14),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Row(children: [
                    tx('${r[1]}', s(12.5, 700, p.text)),
                    pw.SizedBox(width: 8),
                    tx('${r[2]}', s(10, 500, p.text2)),
                    pw.SizedBox(width: 8),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                      decoration: pw.BoxDecoration(color: p.tint(p.g, .1), borderRadius: pw.BorderRadius.circular(8)),
                      child: tx('${r[3]}', s(9, 700, p.ok)),
                    ),
                  ]),
                  pw.SizedBox(height: 3),
                  tx('${r[4]}', s(10.5, 400, p.text, lead: 3)),
                ],
              ),
            ),
          ],
        ),
      ),
  ]);

  pw.Widget block(List b) => switch (b[0]) {
    'p' => para('${b[1]}'),
    'h' => subh('${b[1]}'),
    'ul' => ul(b[1] as List),
    'defs' => defs(b[1] as List),
    'table' => table(b[1] as Map),
    'pics' => pics(b[1] as List),
    'picnote' => picnote(b),
    'explain' => explain('${b[1]}', '${b[2]}'),
    'idea' => idea(b[1] as String?, '${b[2]}'),
    'tip' => tip('${b[1]}'),
    'warn' => warn('${b[1]}', '${b[2]}'),
    'steps' => steps('${b[1]}', b[2] as List),
    'try' => tryIt('${b[1]}'),
    'eq' => equation(b),
    'robot' => robot(b),
    'armsteps' => armSteps(b),
    'chart' => chart(b),
    'wastes' => wastes(b[1] as List),
    _ => throw ArgumentError('unknown block ${b[0]}'),
  };

  pw.Widget col(List<pw.Widget> kids, [double gap = 10]) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      for (var i = 0; i < kids.length; i++) ...[
        if (i > 0) pw.SizedBox(height: gap),
        kids[i],
      ],
    ],
  );

  // ── Cover parts ─────────────────────────────────────────────────────────

  pw.Widget outcomes() => ticket(
    p.g,
    .06,
    pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        over(l['out'], p.ok),
        pw.SizedBox(height: 6),
        tx('${t['outLead']}', s(10.5, 400, p.text2)),
        for (final o in t['outcomes'] as List)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 5),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 1, right: 8),
                  child: pw.SvgImage(svg: _checkSvg, width: 14, height: 14),
                ),
                pw.Expanded(child: tx('$o', s(11, 500, p.text, lead: 2))),
              ],
            ),
          ),
      ],
    ),
  );

  pw.Widget map(Map<String, int> secPage) {
    pw.Widget row(Map<String, dynamic> sc) => pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        circleText('${sc['n']}', 26, p.card, p.ok, edge: p.ok),
        pw.SizedBox(width: 10),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              tx(
                '${l['SEC']} ${sc['n']} · ${l['ps']} ${secPage[sc['n']] ?? 0}',
                s(8, 600, p.text3, sp: .8),
              ),
              pw.SizedBox(height: 1),
              tx('${sc['t']}', s(11.5, 600, p.text, lead: 1.5)),
            ],
          ),
        ),
      ],
    );
    final ss = secs;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            tx(l['inThis'], s(16, 700, p.text)),
            pw.SizedBox(width: 6),
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 2),
              child: tx(l['inSub'], s(9.5, 400, p.text3)),
            ),
          ],
        ),
        pw.SizedBox(height: 3),
        squiggle(44),
        for (var q = 0; q < ss.length; q += 2)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 9),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(child: row(ss[q])),
                pw.SizedBox(width: 11),
                pw.Expanded(
                  child: q + 1 < ss.length ? row(ss[q + 1]) : pw.SizedBox(),
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// The curved green band [h] tall (as the export's `band`) with the darker
  /// bubbles, each `[x, y, d]` in top-left page coordinates as in Figma.
  pw.Widget band(double h, double wave, List<List<double>> bubbles) =>
      pw.CustomPaint(
        size: PdfPoint(_w, h),
        painter: (gr, box) {
          gr
            ..setFillColor(_green)
            ..moveTo(0, box.y)
            ..lineTo(box.x, box.y)
            ..lineTo(box.x, wave * 1.4)
            ..curveTo(
              box.x * .7,
              -wave * .6,
              box.x * .35,
              wave * 2,
              0,
              wave * .7,
            )
            ..closePath()
            ..fillPath()
            ..setFillColor(_greenDeep);
          for (final [x, y, d] in bubbles) {
            gr
              ..drawEllipse(x + d / 2, box.y - y - d / 2, d / 2, d / 2)
              ..fillPath();
          }
        },
      );

  pw.Widget sparkle(double x, double y, double d) => pw.Positioned(
    left: x,
    top: y,
    child: pw.CustomPaint(
      size: PdfPoint(d, d),
      painter: (gr, box) {
        final m = box.x / 2, k = box.x * .14;
        gr
          ..setFillColor(_ink)
          ..moveTo(m, box.y)
          ..lineTo(m + k, m + k)
          ..lineTo(box.x, m)
          ..lineTo(m + k, m - k)
          ..lineTo(m, 0)
          ..lineTo(m - k, m - k)
          ..lineTo(0, m)
          ..lineTo(m - k, m + k)
          ..closePath()
          ..fillPath();
      },
    ),
  );

  pw.Widget brand(String trail) => pw.Row(
    mainAxisSize: pw.MainAxisSize.min,
    crossAxisAlignment: pw.CrossAxisAlignment.center,
    children: [
      mark(19, _leafInk),
      pw.SizedBox(width: 7),
      tx('ELIOS', s(13, 700, _ink, sp: .5)),
      pw.SizedBox(width: 8),
      tx('·  $trail', s(10.5, 600, _ink)),
    ],
  );

  pw.Widget cover(int pages) => pw.SizedBox(
    width: _w,
    height: 334,
    child: pw.Stack(
      overflow: pw.Overflow.visible,
      children: [
        band(300, 26, const [
          [470, -60, 190],
          [540, 120, 90],
          [-40, 180, 110],
          [262, 52, 22],
        ]),
        sparkle(330, 62, 10),
        sparkle(320, 186, 12),
        sparkle(258, 226, 9),
        pw.Positioned(
          left: _pad,
          top: 30,
          child: brand('${l['guide']} · ${l['mod']} ${g['num']}'),
        ),
        pw.Positioned(right: _pad, top: 30, child: whitePill(l['tag'])),
        pw.Positioned(
          left: _pad,
          top: 70,
          child: pw.Container(
            padding: const pw.EdgeInsets.fromLTRB(9, 5, 11, 5),
            decoration: pw.BoxDecoration(
              color: PdfColors.white,
              borderRadius: pw.BorderRadius.circular(9),
            ),
            child: pw.Row(
              mainAxisSize: pw.MainAxisSize.min,
              children: [
                dot(8, _greenDeep),
                pw.SizedBox(width: 6),
                tx('${t['chip']}', s(9.5, 600, _ink)),
              ],
            ),
          ),
        ),
        pw.Positioned(
          left: _pad,
          top: 98,
          child: pw.SizedBox(
            width: 345,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                tx('${t['title']}', s(29, 700, _ink, lead: 1)),
                pw.SizedBox(height: 6),
                tx('${t['s1'] ?? l['s1']}', s(11, 600, _ink)),
                pw.SizedBox(height: 4),
                tx(l['s2'], s(9.5, 500, _ink)),
                pw.SizedBox(height: 8),
                pw.Row(
                  children: [
                    for (final m in [
                      '$pages ${l['pages']}',
                      '${g['read']} ${l['min']}',
                      '${l['guide']} ${g['k']} ${l['of']} ${g['kN']}',
                    ]) ...[
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: pw.BoxDecoration(
                          color: PdfColors.white,
                          borderRadius: pw.BorderRadius.circular(8),
                        ),
                        child: tx(m, s(9.5, 600, _ink)),
                      ),
                      pw.SizedBox(width: 6),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
        pw.Positioned(
          left: 392,
          top: 92,
          child: rot(
            -4,
            pw.Container(
              width: 152,
              padding: const pw.EdgeInsets.fromLTRB(9, 9, 9, 8),
              decoration: pw.BoxDecoration(
                color: PdfColors.white,
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Column(
                mainAxisSize: pw.MainAxisSize.min,
                children: [
                  pw.ClipRRect(
                    horizontalRadius: 4,
                    verticalRadius: 4,
                    child: pw.Image(
                      a.photo('${g['cover']}'),
                      width: 134,
                      height: 122,
                      fit: pw.BoxFit.cover,
                    ),
                  ),
                  pw.SizedBox(height: 6),
                  tx(
                    '${t['modName']}',
                    s(8, 600, _hex('#334155')),
                    align: pw.TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
        pw.Positioned(left: 512, top: 166, child: rot(8, svg(g['module'] == 'robot' ? 'robot/robot_happy' : bin, 52, 62))),
        pw.Positioned(
          left: 462,
          top: 262,
          child: rot(
            6,
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 4,
              ),
              decoration: pw.BoxDecoration(
                color: PdfColors.white,
                borderRadius: pw.BorderRadius.circular(5),
                border: pw.Border.all(color: tone, width: 1.5),
              ),
              child: tx('${t['stamp']}', s(8.5, 700, tone, sp: 1)),
            ),
          ),
        ),
      ],
    ),
  );

  pw.Widget slim(int page, int pages) => pw.SizedBox(
    width: _w,
    height: 126,
    child: pw.Stack(
      overflow: pw.Overflow.visible,
      children: [
        band(112, 10, const [
          [500, -50, 130],
          [-30, 60, 60],
        ]),
        pw.Positioned(left: _pad, top: 24, child: brand('${t['short']}')),
        pw.Positioned(
          left: _pad,
          top: 50,
          child: pw.Row(
            mainAxisSize: pw.MainAxisSize.min,
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              tx(
                '${l['PAGE']} $page ${l['OF']} $pages',
                s(8.5, 700, _ink, sp: .85),
              ),
              for (var k = 1; k <= pages; k++) ...[
                pw.SizedBox(width: 4),
                pw.Container(
                  width: k == page ? 18 : 6,
                  height: 6,
                  decoration: pw.BoxDecoration(
                    color: k == page ? _ink : PdfColors.white,
                    borderRadius: pw.BorderRadius.circular(3),
                  ),
                ),
              ],
            ],
          ),
        ),
        pw.Positioned(
          right: _pad,
          top: 32,
          child: whitePill(
            '${t['modShort']} · ${l['guide']} ${g['k']}/${g['kN']}',
          ),
        ),
      ],
    ),
  );

  pw.Widget footer(pw.Context ctx) => pw.Padding(
    padding: const pw.EdgeInsets.fromLTRB(_pad, 8, _pad, 20),
    child: pw.Column(
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        pw.Container(height: .8, color: p.border),
        pw.SizedBox(height: 9),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            mark(11, p.dark ? _green : _leafInk),
            pw.SizedBox(width: 5),
            tx('${t['brand'] ?? l['brand']}', s(9, 500, p.text2)),
            pw.Spacer(),
            tx(
              '${l['mod']} ${g['num']} · ${t['modShort']} · ${t['pics'] ?? l['photos']}',
              s(8.5, 400, p.text3),
            ),
            pw.SizedBox(width: 10),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 3.5,
              ),
              decoration: pw.BoxDecoration(
                color: p.tint(p.g, .08),
                borderRadius: pw.BorderRadius.circular(7),
              ),
              child: tx(
                '${l['ps']} ${ctx.pageNumber} / ${ctx.pagesCount}',
                s(8.5, 600, p.ok),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  pw.Widget notes() => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          tx(l['notes'], s(13, 700, p.text)),
          pw.SizedBox(width: 6),
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 1.5),
            child: tx(l['notesSub'], s(9.5, 400, p.text3)),
          ),
        ],
      ),
      for (var i = 0; i < 5; i++)
        pw.Container(
          height: 26,
          decoration: pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: p.border, width: .8),
            ),
          ),
        ),
    ],
  );

  // ── Document ────────────────────────────────────────────────────────────

  /// Body units: a section head travels with its first paragraph, a
  /// sub-heading with the block after it. [upTo] cuts after that section's head.
  List<pw.Widget> body(Map<String, int> secPage, {String? upTo}) {
    final out = <pw.Widget>[
      if (t['outcomes'] != null) outcomes(),
      map(secPage),
    ];
    for (final sc in secs) {
      final bs = (sc['b'] as List).cast<List>();
      var i = 0;
      final hd = head('${sc['n']}', '${sc['t']}');
      final grouped = bs.isNotEmpty && bs.first[0] == 'p';
      // Every topic of the robot guide starts on its own page: it is taught one at a time.
      if (g['module'] == 'robot') out.add(pw.NewPage());
      out.add(grouped ? col([hd, block(bs.first)]) : hd);
      if (upTo == sc['n']) return out;
      if (grouped) i = 1;
      for (; i < bs.length; i++) {
        if (bs[i][0] == 'h' && i + 1 < bs.length) {
          out.add(col([block(bs[i]), block(bs[i + 1])]));
          i++;
        } else {
          out.add(block(bs[i]));
        }
      }
    }
    return [...out, notes()];
  }

  pw.Document doc(Map<String, int> secPage, {String? upTo, int pages = 0}) {
    final d = pw.Document(
      title: '${t['title']}',
      author: 'ELIOS',
      subject: '${l['mod']} ${g['num']} · ${l['brand']}',
    );
    final units = body(secPage, upTo: upTo);
    d.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: pw.EdgeInsets.zero,
          theme: pw.ThemeData.withFont(
            base: a.regular,
            bold: a.bold,
            fontFallback: [a.symbols, ...a.maths],
          ),
          buildBackground: (_) => pw.FullPage(
            ignoreMargins: true,
            child: pw.Container(color: p.bg),
          ),
        ),
        maxPages: 40,
        header: (ctx) => ctx.pageNumber == 1
            ? cover(pages)
            : slim(ctx.pageNumber, ctx.pagesCount),
        footer: footer,
        build: (_) => [
          for (final u in units)
            if (u is pw.NewPage)
              u
            else
              pw.Padding(
                padding: const pw.EdgeInsets.fromLTRB(_pad, 0, _pad, 16),
                // A picture or graph card cut in two cannot be read.
                child: g['module'] == 'robot' ? pw.Inseparable(child: u) : u,
              ),
        ],
      ),
    );
    return d;
  }

  Future<int> pageCount(pw.Document d) async {
    await d.save();
    return d.document.pdfPageList.pages.length;
  }

  Future<List<int>> render() async {
    await drawPictures();
    final secPage = <String, int>{};
    for (final sc in secs) {
      secPage['${sc['n']}'] = await pageCount(
        doc(const {}, upTo: '${sc['n']}'),
      );
    }
    final total = await pageCount(doc(secPage));
    return doc(secPage, pages: total).save();
  }
}

void main() {
  test('render the guide PDFs', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadPictureFonts();
    final a = _Assets();
    final out = Directory('build/guide_pdfs')..createSync(recursive: true);
    final files =
        Directory('tools/guide_pdf')
            .listSync()
            .whereType<File>()
            .where((f) => RegExp(r'guides_.*\.json$').hasMatch(f.path))
            .toList()
          ..sort((x, y) => x.path.compareTo(y.path));
    var n = 0;
    for (final f in files) {
      for (final g
          in (jsonDecode(f.readAsStringSync()) as List)
              .cast<Map<String, dynamic>>()) {
        for (final lang in ['en', 'id']) {
          for (final dark in [false, true]) {
            final bytes = await _Guide(a, g, lang, dark).render();
            final dir = g['bundled'] == true ? (Directory('assets/guides/pdf')..createSync(recursive: true)) : out;
            File(
              '${dir.path}/${g['guideId']}_${lang}_${dark ? 'dark' : 'light'}.pdf',
            ).writeAsBytesSync(bytes);
            n++;
          }
        }
      }
    }
    expect(n, 24);
  }, timeout: const Timeout(Duration(minutes: 10)));
}

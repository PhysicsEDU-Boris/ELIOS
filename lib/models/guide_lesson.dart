import 'package:cloud_firestore/cloud_firestore.dart';

import 'content_i18n.dart';
import 'content_media.dart';
import 'guide_pdfs.dart';

class GuideLesson {
  /// Translated fields by language (decision 0185); empty when none.
  final Map<String, dynamic> i18n;
  final String id;
  final String moduleId;
  final String _moduleTitle;
  String get moduleTitle =>
      guideContentText(contentText(i18n, 'moduleTitle', _moduleTitle));
  final String _title;
  String get title => guideContentText(contentText(i18n, 'title', _title));
  final String _description;
  String get description =>
      guideContentText(contentText(i18n, 'description', _description));
  final String _pdfUrl;
  String get pdfUrl => contentMediaUrl(contentText(i18n, 'pdfUrl', _pdfUrl));

  /// The PDF for the student's language and page style; the lesson's own pdfUrl
  /// when the registry has none (daily guides, guides not yet uploaded).
  String pdfUrlFor(
    String lang,
    GuidePdfStyle style, {
    Map<String, Map<String, Map<GuidePdfStyle, String>>> registry = guidePdfs,
  }) => guidePdfUrl(id, lang, style, registry: registry) ?? pdfUrl;
  final String _coverUrl;
  String get coverUrl => contentMediaUrl(_coverUrl);
  final int pageCount;
  final int readTimeMinutes;
  final int order;
  final bool isPublished;

  const GuideLesson({
    required this.id,
    required this.moduleId,
    required String moduleTitle,
    required String title,
    required String description,
    required String pdfUrl,
    required String coverUrl,
    this.pageCount = 0,
    this.readTimeMinutes = 0,
    required this.order,
    required this.isPublished,
    this.i18n = const {},
  }) : _coverUrl = coverUrl,
       _pdfUrl = pdfUrl,
       _moduleTitle = moduleTitle,
       _title = title,
       _description = description;

  factory GuideLesson.fromMap(Map<String, dynamic> map, String documentId) {
    final rawId = map['id'];
    final parsedId = rawId is String && rawId.trim().isNotEmpty
        ? rawId
        : documentId;

    final pdfUrl = _readString(map, 'pdfUrl') ?? '';
    final coverUrl = _readString(map, 'coverUrl') ?? '';

    return GuideLesson(
      i18n: contentI18n(map),
      id: parsedId,
      moduleId: map['moduleId'] is String ? map['moduleId'] as String : '',
      moduleTitle: map['moduleTitle'] is String
          ? map['moduleTitle'] as String
          : '',
      title: map['title'] is String ? map['title'] as String : '',
      description: map['description'] is String
          ? map['description'] as String
          : '',
      pdfUrl: pdfUrl,
      coverUrl: coverUrl,
      pageCount: map['pageCount'] is num
          ? (map['pageCount'] as num).toInt()
          : 0,
      readTimeMinutes: map['readTimeMinutes'] is num
          ? (map['readTimeMinutes'] as num).toInt()
          : 0,
      order: map['order'] is num ? (map['order'] as num).toInt() : 0,
      isPublished: map['isPublished'] is bool
          ? map['isPublished'] as bool
          : false,
    );
  }

  factory GuideLesson.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? <String, dynamic>{};
    return GuideLesson.fromMap(data, doc.id);
  }

  Map<String, dynamic> toMap() {
    return {
      if (i18n.isNotEmpty) 'i18n': i18n,
      'id': id,
      'moduleId': moduleId,
      'moduleTitle': _moduleTitle,
      'title': _title,
      'description': _description,
      'pdfUrl': _pdfUrl,
      'coverUrl': _coverUrl,
      'pageCount': pageCount,
      'readTimeMinutes': readTimeMinutes,
      'order': order,
      'isPublished': isPublished,
    };
  }

  /// Module 5, bundled until Firestore has its own doc (the doc wins).
  static const bundledB3 = GuideLesson(
    id: 'module5_hazardous_b3',
    moduleId: 'hazardous',
    moduleTitle: 'Hazardous Waste (B3) Management',
    title: 'Hazardous & Toxic Waste (B3)',
    description:
        'What makes waste B3, the six hazard characteristics, household B3 and how to store and hand it over safely.',
    pdfUrl: '',
    coverUrl: '',
    pageCount: 9,
    readTimeMinutes: 9,
    order: 1,
    isPublished: true,
    i18n: {
      'id': {
        'moduleTitle': 'Pengelolaan Sampah Berbahaya (B3)',
        'title': 'Sampah Bahan Berbahaya dan Beracun (B3)',
        'description':
            'Apa yang membuat sampah termasuk B3, enam karakteristik bahayanya, B3 rumah tangga, serta cara menyimpan dan menyerahkannya dengan aman.',
      },
    },
  );

  /// The robot arm's physics (decision 0251); belongs to no bin, so no waste module lists it.
  static const bundledRobotArm = GuideLesson(
    id: 'robot_arm_physics',
    moduleId: 'robot',
    moduleTitle: 'ELIOS Robot',
    title: 'Physics of the Sorting Arm',
    description:
        'Weight, torque, kinematics, energy and PWM, explained with what the robot arm does while it sorts.',
    pdfUrl: '',
    coverUrl: '',
    pageCount: 12,
    readTimeMinutes: 12,
    order: 1,
    isPublished: true,
    i18n: {
      'id': {
        'moduleTitle': 'Robot ELIOS',
        'title': 'Fisika Lengan Robot Pemilah',
        'description':
            'Berat, torsi, kinematika, energi, dan PWM, dijelaskan lewat gerakan lengan robot saat memilah.',
      },
    },
  );

  /// Returns a non-empty String value for [key], or `null`.
  static String? _readString(Map<String, dynamic> map, String key) {
    final v = map[key];
    if (v is String && v.isNotEmpty) return v;
    return null;
  }
}

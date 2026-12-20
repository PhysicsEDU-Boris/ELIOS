/// Page style of a module guide PDF; follows the saved PDF page style
/// (`QuizPdfService.darkTheme`, decision 0228).
enum GuidePdfStyle { light, dark }

/// The 4 PDFs of each module guide: guide id -> language -> page style -> URL.
/// Made by tools/guide_pdf (decision 0244), on Cloudinary mrmo3iye; a missing
/// entry falls back to the lesson's own pdfUrl.
const guidePdfs = <String, Map<String, Map<GuidePdfStyle, String>>>{
  'module1_intro_definition': {
    'en': {
      GuidePdfStyle.light:
          'https://res.cloudinary.com/mrmo3iye/image/upload/v1796062231/elios/guides/module1_intro_definition_en_light.pdf',
      GuidePdfStyle.dark:
          'https://res.cloudinary.com/mrmo3iye/image/upload/v1796062241/elios/guides/module1_intro_definition_en_dark.pdf',
    },
    'id': {
      GuidePdfStyle.light:
          'https://res.cloudinary.com/mrmo3iye/image/upload/v1796062246/elios/guides/module1_intro_definition_id_light.pdf',
      GuidePdfStyle.dark:
          'https://res.cloudinary.com/mrmo3iye/image/upload/v1796062244/elios/guides/module1_intro_definition_id_dark.pdf',
    },
  },
  'module2_organic_categories': {
    'en': {
      GuidePdfStyle.light:
          'https://res.cloudinary.com/mrmo3iye/image/upload/v1796062251/elios/guides/module2_organic_categories_en_light.pdf',
      GuidePdfStyle.dark:
          'https://res.cloudinary.com/mrmo3iye/image/upload/v1796062249/elios/guides/module2_organic_categories_en_dark.pdf',
    },
    'id': {
      GuidePdfStyle.light:
          'https://res.cloudinary.com/mrmo3iye/image/upload/v1796062256/elios/guides/module2_organic_categories_id_light.pdf',
      GuidePdfStyle.dark:
          'https://res.cloudinary.com/mrmo3iye/image/upload/v1796062253/elios/guides/module2_organic_categories_id_dark.pdf',
    },
  },
  'module3_inorganic_categories': {
    'en': {
      GuidePdfStyle.light:
          'https://res.cloudinary.com/mrmo3iye/image/upload/v1796062261/elios/guides/module3_inorganic_categories_en_light.pdf',
      GuidePdfStyle.dark:
          'https://res.cloudinary.com/mrmo3iye/image/upload/v1796062258/elios/guides/module3_inorganic_categories_en_dark.pdf',
    },
    'id': {
      GuidePdfStyle.light:
          'https://res.cloudinary.com/mrmo3iye/image/upload/v1796062266/elios/guides/module3_inorganic_categories_id_light.pdf',
      GuidePdfStyle.dark:
          'https://res.cloudinary.com/mrmo3iye/image/upload/v1796062263/elios/guides/module3_inorganic_categories_id_dark.pdf',
    },
  },
  'module4_biodegradable': {
    'en': {
      GuidePdfStyle.light:
          'https://res.cloudinary.com/mrmo3iye/image/upload/v1796062272/elios/guides/module4_biodegradable_en_light.pdf',
      GuidePdfStyle.dark:
          'https://res.cloudinary.com/mrmo3iye/image/upload/v1796062269/elios/guides/module4_biodegradable_en_dark.pdf',
    },
    'id': {
      GuidePdfStyle.light:
          'https://res.cloudinary.com/mrmo3iye/image/upload/v1796062276/elios/guides/module4_biodegradable_id_light.pdf',
      GuidePdfStyle.dark:
          'https://res.cloudinary.com/mrmo3iye/image/upload/v1796062274/elios/guides/module4_biodegradable_id_dark.pdf',
    },
  },
  'module5_hazardous_b3': {
    'en': {
      GuidePdfStyle.light:
          'https://res.cloudinary.com/mrmo3iye/image/upload/v1796062281/elios/guides/module5_hazardous_b3_en_light.pdf',
      GuidePdfStyle.dark:
          'https://res.cloudinary.com/mrmo3iye/image/upload/v1796062279/elios/guides/module5_hazardous_b3_en_dark.pdf',
    },
    'id': {
      GuidePdfStyle.light:
          'https://res.cloudinary.com/mrmo3iye/image/upload/v1796062286/elios/guides/module5_hazardous_b3_id_light.pdf',
      GuidePdfStyle.dark:
          'https://res.cloudinary.com/mrmo3iye/image/upload/v1796062283/elios/guides/module5_hazardous_b3_id_dark.pdf',
    },
  },
  // Bundled with the app (decision 0251): opens without internet.
  'robot_arm_physics': {
    'en': {
      GuidePdfStyle.light: 'assets/guides/pdf/robot_arm_physics_en_light.pdf',
      GuidePdfStyle.dark: 'assets/guides/pdf/robot_arm_physics_en_dark.pdf',
    },
    'id': {
      GuidePdfStyle.light: 'assets/guides/pdf/robot_arm_physics_id_light.pdf',
      GuidePdfStyle.dark: 'assets/guides/pdf/robot_arm_physics_id_dark.pdf',
    },
  },
};

String? guidePdfUrl(
  String guideId,
  String lang,
  GuidePdfStyle style, {
  Map<String, Map<String, Map<GuidePdfStyle, String>>> registry = guidePdfs,
}) => registry[guideId]?[lang]?[style];

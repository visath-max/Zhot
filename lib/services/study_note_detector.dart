import 'package:zhot/data/models/screenshot_category.dart';

/// Deterministic on-device filter that distinguishes lecture whiteboards,
/// blackboards, projector slides, and notebook pages from selfies, food,
/// or random camera photos — 100% offline, zero cloud APIs.
class StudyNoteDetector {
  const StudyNoteDetector();

  static const Set<String> _studyVisualLabels = {
    'whiteboard',
    'blackboard',
    'chalkboard',
    'paper',
    'document',
    'text',
    'handwriting',
    'writing',
    'notebook',
    'book',
    'publication',
    'font',
    'presentation',
    'projector',
    'diagram',
    'chart',
    'plot',
    'graph',
    'screen',
    'monitor',
    'display device',
    'screenshot',
    'page',
    'office supplies',
    'stationery',
    'pen',
    'pencil',
    'classroom',
    'lecture',
  };

  static const Set<String> _nonStudyVisualLabels = {
    'selfie',
    'smile',
    'portrait',
    'food',
    'dish',
    'meal',
    'cuisine',
    'pet',
    'dog',
    'cat',
    'animal',
    'flower',
    'plant',
    'sky',
    'cloud',
    'beach',
    'sunset',
    'vehicle',
    'car',
    'bicycle',
  };

  static final RegExp _wordRegex = RegExp(r'[A-Za-z0-9]{2,}');

  /// Returns `true` if a Camera photo is likely a whiteboard, lecture slide,
  /// or study notebook page worth adding to Study Packs.
  bool isStudyBoardOrNote({
    required String ocrText,
    required List<String> visualLabels,
    ScreenshotCategory? detectedCategory,
  }) {
    // Reject payment slips and OTPs even if captured via camera
    if (detectedCategory == ScreenshotCategory.payments ||
        detectedCategory == ScreenshotCategory.otps) {
      return false;
    }

    final lowerLabels =
        visualLabels.map((l) => l.trim().toLowerCase()).toSet();
    final wordCount = _wordRegex.allMatches(ocrText).length;
    final lineCount = ocrText
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.length >= 3)
        .length;

    final hasStudyLabel = lowerLabels.any(
      (label) => _studyVisualLabels.any((cue) => label.contains(cue)),
    );
    final hasStrongNonStudyLabel = lowerLabels.any(
      (label) => _nonStudyVisualLabels.any((cue) => label.contains(cue)),
    );

    // Case 1: Clear dense text (lecture slide / notebook page / full whiteboard)
    if (wordCount >= 18 && lineCount >= 3 && !hasStrongNonStudyLabel) {
      return true;
    }

    // Case 2: Strong study visual cue (Whiteboard / Paper / Document / Handwriting)
    // paired with at least a few readable words
    if (hasStudyLabel && wordCount >= 6) {
      return true;
    }

    // Case 3: Explicit whiteboard / blackboard / chalkboard / presentation board
    // even if handwriting OCR is sparse (e.g. math diagrams or flowcharts)
    final isExplicitBoard = lowerLabels.any(
      (l) =>
          l.contains('whiteboard') ||
          l.contains('blackboard') ||
          l.contains('chalkboard') ||
          l.contains('presentation'),
    );
    if (isExplicitBoard && !hasStrongNonStudyLabel) {
      return true;
    }

    return false;
  }
}

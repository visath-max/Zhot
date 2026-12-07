import 'package:flutter/foundation.dart';

/// Identifies where an indexed visual record originated.
class MediaSource {
  const MediaSource._();

  static const String screenshots = 'screenshots';
  static const String cameraStudy = 'camera_study';
}

/// A grouped collection of lecture / whiteboard / notebook / slide photos
/// (auto-clustered by 60-minute lecture session or manually organized by subject).
@immutable
class StudyPack {
  const StudyPack({
    required this.packId,
    required this.title,
    required this.subject,
    required this.createdAtMs,
    required this.updatedAtMs,
    this.customNotes = '',
    this.isUserEdited = false,
    this.pageCount = 0,
    this.coverAssetIds = const [],
  });

  final String packId;
  final String title;
  final String subject;
  final int createdAtMs;
  final int updatedAtMs;
  final String customNotes;
  final bool isUserEdited;
  final int pageCount;
  final List<String> coverAssetIds;

  DateTime get createdAt => DateTime.fromMillisecondsSinceEpoch(createdAtMs);
  DateTime get updatedAt => DateTime.fromMillisecondsSinceEpoch(updatedAtMs);

  StudyPack copyWith({
    String? title,
    String? subject,
    int? updatedAtMs,
    String? customNotes,
    bool? isUserEdited,
    int? pageCount,
    List<String>? coverAssetIds,
  }) {
    return StudyPack(
      packId: packId,
      title: title ?? this.title,
      subject: subject ?? this.subject,
      createdAtMs: createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      customNotes: customNotes ?? this.customNotes,
      isUserEdited: isUserEdited ?? this.isUserEdited,
      pageCount: pageCount ?? this.pageCount,
      coverAssetIds: coverAssetIds ?? this.coverAssetIds,
    );
  }

  factory StudyPack.fromRow(
    Map<String, Object?> row, {
    int pageCount = 0,
    List<String> coverAssetIds = const [],
  }) {
    return StudyPack(
      packId: row['pack_id'] as String,
      title: row['title'] as String? ?? 'Lecture Pack',
      subject: row['subject'] as String? ?? 'General',
      createdAtMs: (row['created_at'] as num?)?.toInt() ?? 0,
      updatedAtMs: (row['updated_at'] as num?)?.toInt() ?? 0,
      customNotes: row['custom_notes'] as String? ?? '',
      isUserEdited: ((row['is_user_edited'] as num?)?.toInt() ?? 0) == 1,
      pageCount: pageCount,
      coverAssetIds: coverAssetIds,
    );
  }
}

/// Structured offline short notes generated deterministically from a StudyPack's
/// combined OCR text across all board / slide / notebook pages.
@immutable
class ShortNotesSummary {
  const ShortNotesSummary({
    required this.definitions,
    required this.bulletPoints,
    required this.keyTerms,
    required this.mergedWordCount,
  });

  final List<String> definitions;
  final List<String> bulletPoints;
  final List<String> keyTerms;
  final int mergedWordCount;

  static const empty = ShortNotesSummary(
    definitions: [],
    bulletPoints: [],
    keyTerms: [],
    mergedWordCount: 0,
  );

  bool get isEmpty =>
      definitions.isEmpty && bulletPoints.isEmpty && keyTerms.isEmpty;

  String toPlainText({required String title, required String subject}) {
    final buffer = StringBuffer();
    buffer.writeln('$title ($subject)');
    buffer.writeln('=' * 36);
    if (definitions.isNotEmpty) {
      buffer.writeln('\nKEY DEFINITIONS & FORMULAS');
      for (final item in definitions) {
        buffer.writeln('- $item');
      }
    }
    if (bulletPoints.isNotEmpty) {
      buffer.writeln('\nREVISION POINTS');
      for (final item in bulletPoints) {
        buffer.writeln('- $item');
      }
    }
    if (keyTerms.isNotEmpty) {
      buffer.writeln('\nKEY TERMS');
      buffer.writeln(keyTerms.join(', '));
    }
    return buffer.toString().trim();
  }
}

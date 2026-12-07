import 'package:flutter/foundation.dart';
import 'package:zhot/data/models/extracted_entity.dart';
import 'package:zhot/data/models/screenshot_category.dart';
import 'package:zhot/data/models/study_pack.dart';

@immutable
class ScreenshotRecord {
  const ScreenshotRecord({
    required this.assetId,
    required this.fileName,
    required this.createdAtMs,
    required this.modifiedAtMs,
    required this.fileSizeBytes,
    required this.width,
    required this.height,
    required this.ocrText,
    required this.visualLabels,
    required this.category,
    required this.sha256Hash,
    required this.isOtp,
    required this.entities,
    required this.indexedAtMs,
    this.source = MediaSource.screenshots,
    this.packId,
    this.isLocked = false,
  });

  final String assetId;
  final String fileName;
  final int createdAtMs;
  final int modifiedAtMs;
  final int fileSizeBytes;
  final int width;
  final int height;
  final String ocrText;
  final List<String> visualLabels;
  final ScreenshotCategory category;
  final String sha256Hash;
  final bool isOtp;
  final List<ExtractedEntity> entities;
  final int indexedAtMs;
  final String source;
  final String? packId;
  final bool isLocked;

  bool get isCameraStudy => source == MediaSource.cameraStudy;

  DateTime get createdAt => DateTime.fromMillisecondsSinceEpoch(createdAtMs);
  DateTime get modifiedAt => DateTime.fromMillisecondsSinceEpoch(modifiedAtMs);

  String get visualLabelsCsv => visualLabels.join(', ');

  String get previewSnippet {
    final cleaned = ocrText.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.isNotEmpty) {
      return cleaned.length > 110 ? '${cleaned.substring(0, 110)}...' : cleaned;
    }
    if (visualLabels.isNotEmpty) {
      return visualLabels.take(4).join(' • ');
    }
    return fileName;
  }

  factory ScreenshotRecord.fromRow(Map<String, Object?> row) {
    final rawLabels = (row['visual_labels'] as String? ?? '').trim();
    final labels = rawLabels.isEmpty
        ? const <String>[]
        : rawLabels
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList(growable: false);

    return ScreenshotRecord(
      assetId: row['asset_id'] as String,
      fileName: row['file_name'] as String? ?? '',
      createdAtMs: (row['created_at'] as num?)?.toInt() ?? 0,
      modifiedAtMs: (row['modified_at'] as num?)?.toInt() ?? 0,
      fileSizeBytes: (row['file_size'] as num?)?.toInt() ?? 0,
      width: (row['width'] as num?)?.toInt() ?? 0,
      height: (row['height'] as num?)?.toInt() ?? 0,
      ocrText: row['ocr_text'] as String? ?? '',
      visualLabels: labels,
      category: ScreenshotCategory.fromId(
        row['category'] as String? ?? ScreenshotCategory.visual.id,
      ),
      sha256Hash: row['sha256_hash'] as String? ?? '',
      isOtp: ((row['is_otp'] as num?)?.toInt() ?? 0) == 1,
      entities: ExtractedEntity.decodeList(
        row['entities_json'] as String? ?? '',
      ),
      indexedAtMs: (row['indexed_at'] as num?)?.toInt() ?? 0,
      source: row['source'] as String? ?? MediaSource.screenshots,
      packId: row['pack_id'] as String?,
      isLocked: ((row['is_locked'] as num?)?.toInt() ?? 0) == 1,
    );
  }
}

enum JunkReason {
  expiredOtp('Expired OTP'),
  exactDuplicate('Exact Duplicate');

  const JunkReason(this.label);
  final String label;
}

@immutable
class JunkCandidate {
  const JunkCandidate({
    required this.record,
    required this.reason,
  });

  final ScreenshotRecord record;
  final JunkReason reason;
}

@immutable
class JunkSummary {
  const JunkSummary({
    required this.expiredOtps,
    required this.duplicates,
  });

  final List<JunkCandidate> expiredOtps;
  final List<JunkCandidate> duplicates;

  static const empty = JunkSummary(expiredOtps: [], duplicates: []);

  List<JunkCandidate> get allCandidates {
    final seen = <String>{};
    final combined = <JunkCandidate>[];
    for (final item in [...expiredOtps, ...duplicates]) {
      if (seen.add(item.record.assetId)) {
        combined.add(item);
      }
    }
    return combined;
  }

  int get totalCount => allCandidates.length;

  int get totalReclaimableBytes => allCandidates.fold<int>(
        0,
        (sum, item) => sum + item.record.fileSizeBytes,
      );

  bool get hasJunk => totalCount > 0;
}

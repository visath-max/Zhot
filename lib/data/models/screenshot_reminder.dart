import 'package:flutter/foundation.dart';

@immutable
class ScreenshotReminder {
  const ScreenshotReminder({
    required this.id,
    required this.assetId,
    required this.scheduledAtMs,
    required this.note,
    required this.createdAtMs,
  });

  final int id;
  final String assetId;
  final int scheduledAtMs;
  final String note;
  final int createdAtMs;

  DateTime get scheduledAt =>
      DateTime.fromMillisecondsSinceEpoch(scheduledAtMs);

  bool get isUpcoming =>
      scheduledAtMs > DateTime.now().millisecondsSinceEpoch;

  factory ScreenshotReminder.fromRow(Map<String, Object?> row) {
    return ScreenshotReminder(
      id: (row['id'] as num).toInt(),
      assetId: row['asset_id'] as String,
      scheduledAtMs: (row['scheduled_at'] as num).toInt(),
      note: row['note'] as String? ?? '',
      createdAtMs: (row['created_at'] as num?)?.toInt() ?? 0,
    );
  }
}

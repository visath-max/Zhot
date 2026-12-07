import 'package:flutter_test/flutter_test.dart';
import 'package:zhot/data/db/zhot_database.dart';
import 'package:zhot/data/models/screenshot_category.dart';
import 'package:zhot/data/models/screenshot_record.dart';

void main() {
  late ZhotDatabase db;

  setUp(() {
    db = ZhotDatabase.openInMemory();
  });

  tearDown(() {
    db.close();
  });

  ScreenshotRecord makeRecord({
    required String id,
    required DateTime createdAt,
    String ocrText = '',
    List<String> visualLabels = const [],
    ScreenshotCategory category = ScreenshotCategory.visual,
    String sha256Hash = '',
    bool isOtp = false,
    int fileSizeBytes = 102400,
  }) {
    final ms = createdAt.millisecondsSinceEpoch;
    return ScreenshotRecord(
      assetId: id,
      fileName: 'Screenshot_$id.png',
      createdAtMs: ms,
      modifiedAtMs: ms,
      fileSizeBytes: fileSizeBytes,
      width: 1080,
      height: 2400,
      ocrText: ocrText,
      visualLabels: visualLabels,
      category: category,
      sha256Hash: sha256Hash,
      isOtp: isOtp,
      entities: const [],
      indexedAtMs: ms,
    );
  }

  group('ZhotDatabase FTS5, Junk Cleaner & Reminders', () {
    test('indexes screenshots and searches OCR text and visual labels via FTS5',
        () {
      final now = DateTime(2026, 12, 7);
      db.upsertBatch([
        makeRecord(
          id: 'pay-1',
          createdAt: now,
          ocrText: 'Transfer LKR 25000 Commercial Bank Reference REF88210',
          category: ScreenshotCategory.payments,
          sha256Hash: 'hash_pay_1',
        ),
        makeRecord(
          id: 'vis-1',
          createdAt: now.subtract(const Duration(hours: 2)),
          ocrText: '',
          visualLabels: const ['Sneaker', 'Footwear', 'White'],
          category: ScreenshotCategory.visual,
          sha256Hash: 'hash_vis_1',
        ),
      ]);

      final paymentHits = db.search('Commercial');
      expect(paymentHits.map((e) => e.assetId), ['pay-1']);

      final visualHits = db.search('sneak');
      expect(visualHits.map((e) => e.assetId), ['vis-1']);

      final filteredHits = db.search(
        'Commercial',
        category: ScreenshotCategory.visual,
      );
      expect(filteredHits, isEmpty);

      final counts = db.getCategoryCounts();
      expect(counts[ScreenshotCategory.all], 2);
      expect(counts[ScreenshotCategory.payments], 1);
      expect(counts[ScreenshotCategory.visual], 1);
    });

    test(
        'detects expired 7+ day OTPs and exact duplicates while keeping original safe',
        () {
      final now = DateTime(2026, 12, 7);
      db.upsertBatch([
        makeRecord(
          id: 'otp-old',
          createdAt: now.subtract(const Duration(days: 10)),
          ocrText: 'OTP 553210',
          category: ScreenshotCategory.otps,
          isOtp: true,
          sha256Hash: 'hash_otp_old',
          fileSizeBytes: 500000,
        ),
        makeRecord(
          id: 'otp-fresh',
          createdAt: now.subtract(const Duration(days: 2)),
          ocrText: 'OTP 991234',
          category: ScreenshotCategory.otps,
          isOtp: true,
          sha256Hash: 'hash_otp_fresh',
          fileSizeBytes: 500000,
        ),
        makeRecord(
          id: 'dup-original',
          createdAt: now.subtract(const Duration(days: 5)),
          ocrText: 'Receipt A',
          category: ScreenshotCategory.payments,
          sha256Hash: 'same_sha256_hash',
          fileSizeBytes: 1000000,
        ),
        makeRecord(
          id: 'dup-copy',
          createdAt: now.subtract(const Duration(days: 1)),
          ocrText: 'Receipt A',
          category: ScreenshotCategory.payments,
          sha256Hash: 'same_sha256_hash',
          fileSizeBytes: 1000000,
        ),
      ]);

      final junk = db.getJunkSummary(now: now);
      expect(junk.expiredOtps.map((e) => e.record.assetId), ['otp-old']);
      expect(junk.duplicates.map((e) => e.record.assetId), ['dup-copy']);
      expect(junk.totalCount, 2);
      expect(junk.totalReclaimableBytes, 1500000);

      db.deleteByIds(['otp-old', 'dup-copy']);
      expect(db.getCategoryCounts()[ScreenshotCategory.all], 2);
      expect(db.search('553210'), isEmpty);
      expect(db.getById('dup-original'), isNotNull);
    });

    test('stores, lists, and deletes upcoming screenshot reminders', () {
      final futureMs =
          DateTime.now().add(const Duration(hours: 4)).millisecondsSinceEpoch;
      final remId = db.insertReminder(
        assetId: 'bill-42',
        scheduledAtMs: futureMs,
        note: 'Pay electricity bill',
      );
      expect(db.getRemindersForAsset('bill-42').length, 1);
      expect(
        db.getRemindersForAsset('bill-42').first.note,
        'Pay electricity bill',
      );
      db.deleteReminder(remId);
      expect(db.getRemindersForAsset('bill-42'), isEmpty);
    });
  });
}

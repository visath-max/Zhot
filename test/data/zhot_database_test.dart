import 'package:flutter_test/flutter_test.dart';
import 'package:zhot/data/db/zhot_database.dart';
import 'package:zhot/data/models/screenshot_category.dart';
import 'package:zhot/data/models/screenshot_record.dart';
import 'package:zhot/data/models/study_pack.dart';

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

  group('ZhotDatabase FTS5 & Junk Cleaner', () {
    test('indexes screenshots and searches OCR text and visual labels via FTS5',
        () {
      final now = DateTime(2026, 12, 6);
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
      final now = DateTime(2026, 12, 6);
      db.upsertBatch([
        // Old OTP (10 days old -> expired junk)
        makeRecord(
          id: 'otp-old',
          createdAt: now.subtract(const Duration(days: 10)),
          ocrText: 'OTP 553210',
          category: ScreenshotCategory.otps,
          isOtp: true,
          sha256Hash: 'hash_otp_old',
          fileSizeBytes: 500000,
        ),
        // Fresh OTP (2 days old -> NOT junk)
        makeRecord(
          id: 'otp-fresh',
          createdAt: now.subtract(const Duration(days: 2)),
          ocrText: 'OTP 991234',
          category: ScreenshotCategory.otps,
          isOtp: true,
          sha256Hash: 'hash_otp_fresh',
          fileSizeBytes: 500000,
        ),
        // Duplicate pair: original (older) kept safe, duplicate (newer) flagged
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

      // Verify deleting removes from both primary and FTS5 index
      db.deleteByIds(['otp-old', 'dup-copy']);
      expect(db.getCategoryCounts()[ScreenshotCategory.all], 2);
      expect(db.search('553210'), isEmpty);
      expect(db.getById('dup-original'), isNotNull);
    });

    test('clusters Study Packs, stores skip-cache, and searches across Vault and Study Boards',
        () {
      final lectureStart = DateTime(2026, 12, 7, 10, 0);
      final pack = StudyPack(
        packId: 'pack-dbms-1',
        title: 'DBMS Normalization',
        subject: 'DBMS',
        createdAtMs: lectureStart.millisecondsSinceEpoch,
        updatedAtMs: lectureStart.millisecondsSinceEpoch,
      );
      db.upsertStudyPack(pack);

      // 25 minutes later -> finds the same nearby lecture pack
      final nearby = db.findNearbyStudyPack(
        lectureStart.add(const Duration(minutes: 25)).millisecondsSinceEpoch,
      );
      expect(nearby?.packId, 'pack-dbms-1');

      // 3 hours later -> outside 60-minute window
      final far = db.findNearbyStudyPack(
        lectureStart.add(const Duration(hours: 3)).millisecondsSinceEpoch,
      );
      expect(far, isNull);

      db.upsertBatch([
        ScreenshotRecord(
          assetId: 'cam-board-1',
          fileName: 'IMG_BOARD_1.jpg',
          createdAtMs: lectureStart.millisecondsSinceEpoch,
          modifiedAtMs: lectureStart.millisecondsSinceEpoch,
          fileSizeBytes: 820000,
          width: 4000,
          height: 3000,
          ocrText: 'Third Normal Form removes transitive dependency',
          visualLabels: const ['Whiteboard', 'Text'],
          category: ScreenshotCategory.notes,
          sha256Hash: 'hash_board_1',
          isOtp: false,
          entities: const [],
          indexedAtMs: lectureStart.millisecondsSinceEpoch,
          source: MediaSource.cameraStudy,
          packId: 'pack-dbms-1',
        ),
      ]);

      // Camera board stays out of Screenshots Vault list, but appears in Study Packs & global FTS5 search
      expect(db.listScreenshots(), isEmpty);
      expect(db.listStudyPacks().length, 1);
      expect(db.listStudyPacks().first.pageCount, 1);
      expect(db.search('transitive').map((e) => e.assetId), ['cam-board-1']);

      // Verify skip-cache persists skipped selfie IDs
      db.markCameraAssetsScanned([
        (assetId: 'cam-selfie-1', modifiedAtMs: 12345, isStudyNote: false),
      ]);
      expect(db.getScannedCameraTimestamps()['cam-selfie-1'], 12345);
    });

    test('hides locked screenshots from Vault/Search and stores reminders', () {
      final now = DateTime(2026, 12, 7);
      db.upsertBatch([
        makeRecord(
          id: 'secret-1',
          createdAt: now,
          ocrText: 'Bank PIN and Salary Slip LKR 250000',
          category: ScreenshotCategory.payments,
          sha256Hash: 'hash_secret_1',
        ),
      ]);

      expect(db.listScreenshots().length, 1);
      expect(db.search('Salary').length, 1);

      db.setRecordLocked('secret-1', true);
      expect(db.listScreenshots(), isEmpty);
      expect(db.search('Salary'), isEmpty);
      expect(db.getLockedCount(), 1);
      expect(db.listLockedScreenshots().map((e) => e.assetId), ['secret-1']);

      // Reminders CRUD
      final futureMs =
          DateTime.now().add(const Duration(hours: 3)).millisecondsSinceEpoch;
      final remId = db.insertReminder(
        assetId: 'secret-1',
        scheduledAtMs: futureMs,
        note: 'Pay credit card bill',
      );
      expect(db.getRemindersForAsset('secret-1').length, 1);
      expect(db.getRemindersForAsset('secret-1').first.note,
          'Pay credit card bill');
      db.deleteReminder(remId);
      expect(db.getRemindersForAsset('secret-1'), isEmpty);
    });
  });
}

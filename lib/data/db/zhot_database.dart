import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:zhot/data/models/extracted_entity.dart';
import 'package:zhot/data/models/screenshot_category.dart';
import 'package:zhot/data/models/screenshot_record.dart';
import 'package:zhot/data/models/screenshot_reminder.dart';
import 'package:zhot/data/models/study_pack.dart';

/// 100% local SQLite + FTS5 database engine for Zhot.
/// Schema v2 supports both the Screenshots Vault and Study Packs (whiteboards,
/// projector slides, notebook pages) with zero-data-loss migration from v1.
class ZhotDatabase {
  ZhotDatabase._(this._db);

  final Database _db;

  static const int _schemaVersion = 3;

  /// Opens the persistent on-device database file.
  static Future<ZhotDatabase> openPersistent() async {
    final dir = await getApplicationDocumentsDirectory();
    final dbPath = p.join(dir.path, 'zhot_index.db');
    final db = sqlite3.open(dbPath);
    final instance = ZhotDatabase._(db);
    instance._configureAndMigrate();
    return instance;
  }

  /// Opens an in-memory database (ideal for automated unit tests).
  factory ZhotDatabase.openInMemory() {
    final db = sqlite3.openInMemory();
    final instance = ZhotDatabase._(db);
    instance._configureAndMigrate();
    return instance;
  }

  void _configureAndMigrate() {
    _db.execute('PRAGMA journal_mode = WAL;');
    _db.execute('PRAGMA synchronous = NORMAL;');
    _db.execute('PRAGMA temp_store = MEMORY;');

    final version = _db.select('PRAGMA user_version;').first.values.first as int;

    if (version < 1) {
      _db.execute('''
        CREATE TABLE IF NOT EXISTS screenshots (
          asset_id TEXT PRIMARY KEY NOT NULL,
          file_name TEXT NOT NULL,
          created_at INTEGER NOT NULL,
          modified_at INTEGER NOT NULL,
          file_size INTEGER NOT NULL DEFAULT 0,
          width INTEGER NOT NULL DEFAULT 0,
          height INTEGER NOT NULL DEFAULT 0,
          ocr_text TEXT NOT NULL DEFAULT '',
          visual_labels TEXT NOT NULL DEFAULT '',
          category TEXT NOT NULL DEFAULT 'visual',
          sha256_hash TEXT NOT NULL DEFAULT '',
          is_otp INTEGER NOT NULL DEFAULT 0,
          entities_json TEXT NOT NULL DEFAULT '[]',
          indexed_at INTEGER NOT NULL,
          source TEXT NOT NULL DEFAULT 'screenshots',
          pack_id TEXT
        );
      ''');

      _db.execute('''
        CREATE INDEX IF NOT EXISTS idx_screenshots_created_at
        ON screenshots(created_at DESC);
      ''');

      _db.execute('''
        CREATE INDEX IF NOT EXISTS idx_screenshots_category
        ON screenshots(category, created_at DESC);
      ''');

      _db.execute('''
        CREATE INDEX IF NOT EXISTS idx_screenshots_hash
        ON screenshots(sha256_hash);
      ''');

      _db.execute('''
        CREATE INDEX IF NOT EXISTS idx_screenshots_otp
        ON screenshots(is_otp, created_at);
      ''');

      _db.execute('''
        CREATE VIRTUAL TABLE IF NOT EXISTS screenshots_fts USING fts5(
          asset_id UNINDEXED,
          ocr_text,
          visual_labels,
          category,
          file_name,
          tokenize = 'unicode61 remove_diacritics 2'
        );
      ''');
    }

    if (version < 2) {
      // Safe non-destructive migration for existing v1.0 / v1.1 users
      _ensureColumnExists(
        'screenshots',
        'source',
        "TEXT NOT NULL DEFAULT 'screenshots'",
      );
      _ensureColumnExists('screenshots', 'pack_id', 'TEXT');

      _db.execute('''
        CREATE INDEX IF NOT EXISTS idx_screenshots_source
        ON screenshots(source, created_at DESC);
      ''');

      _db.execute('''
        CREATE INDEX IF NOT EXISTS idx_screenshots_pack_id
        ON screenshots(pack_id, created_at ASC);
      ''');

      _db.execute('''
        CREATE TABLE IF NOT EXISTS study_packs (
          pack_id TEXT PRIMARY KEY NOT NULL,
          title TEXT NOT NULL,
          subject TEXT NOT NULL DEFAULT 'General',
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL,
          custom_notes TEXT NOT NULL DEFAULT '',
          is_user_edited INTEGER NOT NULL DEFAULT 0
        );
      ''');

      _db.execute('''
        CREATE INDEX IF NOT EXISTS idx_study_packs_updated
        ON study_packs(updated_at DESC);
      ''');

      _db.execute('''
        CREATE TABLE IF NOT EXISTS scanned_camera_assets (
          asset_id TEXT PRIMARY KEY NOT NULL,
          modified_at INTEGER NOT NULL,
          is_study_note INTEGER NOT NULL DEFAULT 0
        );
      ''');
    }

    if (version < 3) {
      _ensureColumnExists(
        'screenshots',
        'is_locked',
        'INTEGER NOT NULL DEFAULT 0',
      );
      _db.execute('''
        CREATE INDEX IF NOT EXISTS idx_screenshots_locked
        ON screenshots(is_locked, created_at DESC);
      ''');
      _db.execute('''
        CREATE TABLE IF NOT EXISTS reminders (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          asset_id TEXT NOT NULL,
          scheduled_at INTEGER NOT NULL,
          note TEXT NOT NULL DEFAULT '',
          created_at INTEGER NOT NULL
        );
      ''');
      _db.execute('''
        CREATE INDEX IF NOT EXISTS idx_reminders_asset
        ON reminders(asset_id, scheduled_at ASC);
      ''');

      _db.execute('PRAGMA user_version = $_schemaVersion;');
    }
  }

  void _ensureColumnExists(String table, String column, String definition) {
    final cols = _db.select('PRAGMA table_info($table);');
    final exists = cols.any((row) => row['name'] == column);
    if (!exists) {
      _db.execute('ALTER TABLE $table ADD COLUMN $column $definition;');
    }
  }

  /// Upserts a batch of indexed screenshots or study board photos in one transaction.
  void upsertBatch(List<ScreenshotRecord> records) {
    if (records.isEmpty) return;

    _db.execute('BEGIN TRANSACTION;');
    try {
      final upsertStmt = _db.prepare('''
        INSERT INTO screenshots (
          asset_id, file_name, created_at, modified_at, file_size,
          width, height, ocr_text, visual_labels, category,
          sha256_hash, is_otp, entities_json, indexed_at, source, pack_id
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(asset_id) DO UPDATE SET
          file_name = excluded.file_name,
          created_at = excluded.created_at,
          modified_at = excluded.modified_at,
          file_size = excluded.file_size,
          width = excluded.width,
          height = excluded.height,
          ocr_text = excluded.ocr_text,
          visual_labels = excluded.visual_labels,
          category = excluded.category,
          sha256_hash = excluded.sha256_hash,
          is_otp = excluded.is_otp,
          entities_json = excluded.entities_json,
          indexed_at = excluded.indexed_at,
          source = excluded.source,
          pack_id = COALESCE(excluded.pack_id, screenshots.pack_id);
      ''');

      final deleteFtsStmt = _db.prepare(
        'DELETE FROM screenshots_fts WHERE asset_id = ?;',
      );

      final insertFtsStmt = _db.prepare('''
        INSERT INTO screenshots_fts (
          asset_id, ocr_text, visual_labels, category, file_name
        ) VALUES (?, ?, ?, ?, ?);
      ''');

      try {
        for (final r in records) {
          final labelsCsv = r.visualLabelsCsv;
          upsertStmt.execute([
            r.assetId,
            r.fileName,
            r.createdAtMs,
            r.modifiedAtMs,
            r.fileSizeBytes,
            r.width,
            r.height,
            r.ocrText,
            labelsCsv,
            r.category.id,
            r.sha256Hash,
            r.isOtp ? 1 : 0,
            ExtractedEntity.encodeList(r.entities),
            r.indexedAtMs,
            r.source,
            r.packId,
          ]);

          deleteFtsStmt.execute([r.assetId]);
          insertFtsStmt.execute([
            r.assetId,
            r.ocrText,
            labelsCsv,
            r.category.label,
            r.fileName,
          ]);
        }
      } finally {
        upsertStmt.close();
        deleteFtsStmt.close();
        insertFtsStmt.close();
      }

      _db.execute('COMMIT;');
    } catch (e) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  /// Removes deleted or trashed records from primary, FTS5, and camera skip tables.
  void deleteByIds(Iterable<String> assetIds) {
    final ids = assetIds.toList(growable: false);
    if (ids.isEmpty) return;

    _db.execute('BEGIN TRANSACTION;');
    try {
      final delMain = _db.prepare('DELETE FROM screenshots WHERE asset_id = ?;');
      final delFts =
          _db.prepare('DELETE FROM screenshots_fts WHERE asset_id = ?;');
      final delCam = _db.prepare(
        'DELETE FROM scanned_camera_assets WHERE asset_id = ?;',
      );
      try {
        for (final id in ids) {
          delMain.execute([id]);
          delFts.execute([id]);
          delCam.execute([id]);
        }
      } finally {
        delMain.close();
        delFts.close();
        delCam.close();
      }
      _db.execute('COMMIT;');
    } catch (e) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  /// Returns `asset_id -> modified_at` for delta scanning a specific source.
  Map<String, int> getIndexedAssetTimestamps({
    String? source = MediaSource.screenshots,
  }) {
    final ResultSet result;
    if (source == null) {
      result = _db.select('SELECT asset_id, modified_at FROM screenshots;');
    } else {
      result = _db.select(
        'SELECT asset_id, modified_at FROM screenshots WHERE source = ?;',
        [source],
      );
    }
    final map = <String, int>{};
    for (final row in result) {
      map[row['asset_id'] as String] = (row['modified_at'] as num).toInt();
    }
    return map;
  }

  /// Returns `asset_id -> modified_at` for all previously inspected camera photos
  /// (including skipped selfies/food so they are never re-processed).
  Map<String, int> getScannedCameraTimestamps() {
    final result = _db.select(
      'SELECT asset_id, modified_at FROM scanned_camera_assets;',
    );
    final map = <String, int>{};
    for (final row in result) {
      map[row['asset_id'] as String] = (row['modified_at'] as num).toInt();
    }
    return map;
  }

  /// Marks camera photos as inspected so non-study shots are skipped on future scans.
  void markCameraAssetsScanned(
    List<({String assetId, int modifiedAtMs, bool isStudyNote})> items,
  ) {
    if (items.isEmpty) return;
    _db.execute('BEGIN TRANSACTION;');
    try {
      final stmt = _db.prepare('''
        INSERT INTO scanned_camera_assets (asset_id, modified_at, is_study_note)
        VALUES (?, ?, ?)
        ON CONFLICT(asset_id) DO UPDATE SET
          modified_at = excluded.modified_at,
          is_study_note = excluded.is_study_note;
      ''');
      try {
        for (final item in items) {
          stmt.execute([
            item.assetId,
            item.modifiedAtMs,
            item.isStudyNote ? 1 : 0,
          ]);
        }
      } finally {
        stmt.close();
      }
      _db.execute('COMMIT;');
    } catch (e) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  void clearCameraScanCache() {
    _db.execute('DELETE FROM scanned_camera_assets;');
  }

  /// Fetches vault screenshots ordered newest first, excluding locked Private Vault items.
  List<ScreenshotRecord> listScreenshots({
    ScreenshotCategory category = ScreenshotCategory.all,
    String source = MediaSource.screenshots,
    int limit = 20000,
    int offset = 0,
  }) {
    final ResultSet rows;
    if (category == ScreenshotCategory.all) {
      rows = _db.select(
        '''
        SELECT * FROM screenshots
        WHERE source = ? AND is_locked = 0
        ORDER BY created_at DESC
        LIMIT ? OFFSET ?;
        ''',
        [source, limit, offset],
      );
    } else {
      rows = _db.select(
        '''
        SELECT * FROM screenshots
        WHERE source = ? AND category = ? AND is_locked = 0
        ORDER BY created_at DESC
        LIMIT ? OFFSET ?;
        ''',
        [source, category.id, limit, offset],
      );
    }
    return rows.map(_rowToRecord).toList(growable: false);
  }

  /// Instant millisecond FTS5 search across BOTH Screenshots and Study Board Notes.
  List<ScreenshotRecord> search(
    String rawQuery, {
    ScreenshotCategory category = ScreenshotCategory.all,
    int limit = 200,
  }) {
    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty) {
      return listScreenshots(category: category, limit: limit);
    }

    final tokens = trimmed
        .split(RegExp(r'\s+'))
        .map((t) => t.replaceAll(RegExp(r'[^a-zA-Z0-9._@+\-]'), ''))
        .where((t) => t.isNotEmpty)
        .toList(growable: false);

    final matched = <ScreenshotRecord>[];
    final seenIds = <String>{};

    // Stage 1: FTS5 prefix match ranked by BM25
    if (tokens.isNotEmpty) {
      final ftsExpr = tokens.map((t) => '"$t"*').join(' AND ');
      try {
        final ResultSet ftsRows;
        if (category == ScreenshotCategory.all) {
          ftsRows = _db.select(
            '''
            SELECT s.*
            FROM screenshots_fts f
            INNER JOIN screenshots s ON s.asset_id = f.asset_id
            WHERE screenshots_fts MATCH ? AND s.is_locked = 0
            ORDER BY bm25(screenshots_fts), s.created_at DESC
            LIMIT ?;
            ''',
            [ftsExpr, limit],
          );
        } else {
          ftsRows = _db.select(
            '''
            SELECT s.*
            FROM screenshots_fts f
            INNER JOIN screenshots s ON s.asset_id = f.asset_id
            WHERE screenshots_fts MATCH ? AND s.category = ? AND s.is_locked = 0
            ORDER BY bm25(screenshots_fts), s.created_at DESC
            LIMIT ?;
            ''',
            [ftsExpr, category.id, limit],
          );
        }

        for (final row in ftsRows) {
          final record = _rowToRecord(row);
          if (seenIds.add(record.assetId)) {
            matched.add(record);
          }
        }
      } catch (_) {
        // Fall through cleanly to substring matching if query syntax is exotic.
      }
    }

    // Stage 2: Substring fallback
    if (matched.length < limit) {
      final likePattern = '%${trimmed.toLowerCase()}%';
      final ResultSet fallbackRows;
      if (category == ScreenshotCategory.all) {
        fallbackRows = _db.select(
          '''
          SELECT * FROM screenshots
          WHERE is_locked = 0
            AND (
              LOWER(ocr_text) LIKE ?
              OR LOWER(visual_labels) LIKE ?
              OR LOWER(file_name) LIKE ?
            )
          ORDER BY created_at DESC
          LIMIT ?;
          ''',
          [likePattern, likePattern, likePattern, limit],
        );
      } else {
        fallbackRows = _db.select(
          '''
          SELECT * FROM screenshots
          WHERE is_locked = 0
            AND category = ?
            AND (
              LOWER(ocr_text) LIKE ?
              OR LOWER(visual_labels) LIKE ?
              OR LOWER(file_name) LIKE ?
            )
          ORDER BY created_at DESC
          LIMIT ?;
          ''',
          [category.id, likePattern, likePattern, likePattern, limit],
        );
      }

      for (final row in fallbackRows) {
        final record = _rowToRecord(row);
        if (seenIds.add(record.assetId)) {
          matched.add(record);
          if (matched.length >= limit) break;
        }
      }
    }

    return matched;
  }

  /// Counts per smart category for Vault screenshots.
  Map<ScreenshotCategory, int> getCategoryCounts({
    String source = MediaSource.screenshots,
  }) {
    final counts = <ScreenshotCategory, int>{
      for (final cat in ScreenshotCategory.values) cat: 0,
    };

    final rows = _db.select(
      '''
      SELECT category, COUNT(*) AS cnt
      FROM screenshots
      WHERE source = ? AND is_locked = 0
      GROUP BY category;
      ''',
      [source],
    );

    int total = 0;
    for (final row in rows) {
      final cat = ScreenshotCategory.fromId(row['category'] as String);
      final count = (row['cnt'] as num).toInt();
      counts[cat] = count;
      total += count;
    }
    counts[ScreenshotCategory.all] = total;
    return counts;
  }

  int getTotalStorageBytes({String source = MediaSource.screenshots}) {
    final row = _db.select(
      'SELECT COALESCE(SUM(file_size), 0) AS total FROM screenshots WHERE source = ?;',
      [source],
    ).first;
    return (row['total'] as num).toInt();
  }

  /// Detects reclaimable junk in the Screenshots Vault (never touches Study Packs):
  /// 1. Expired OTP screenshots older than [otpMaxAgeDays].
  /// 2. Exact byte-for-byte duplicate screenshots (keeping oldest original safe).
  JunkSummary getJunkSummary({
    int otpMaxAgeDays = 7,
    DateTime? now,
  }) {
    final referenceNow = now ?? DateTime.now();
    final cutoffMs = referenceNow
        .subtract(Duration(days: otpMaxAgeDays))
        .millisecondsSinceEpoch;

    final otpRows = _db.select(
      '''
      SELECT * FROM screenshots
      WHERE source = ?
        AND is_locked = 0
        AND (is_otp = 1 OR category = 'otps')
        AND created_at <= ?
      ORDER BY created_at ASC;
      ''',
      [MediaSource.screenshots, cutoffMs],
    );
    final expiredOtps = otpRows
        .map(
          (r) => JunkCandidate(
            record: _rowToRecord(r),
            reason: JunkReason.expiredOtp,
          ),
        )
        .toList(growable: false);

    final dupHashRows = _db.select(
      '''
      SELECT sha256_hash
      FROM screenshots
      WHERE source = ? AND is_locked = 0 AND sha256_hash != ''
      GROUP BY sha256_hash
      HAVING COUNT(*) > 1;
      ''',
      [MediaSource.screenshots],
    );

    final duplicates = <JunkCandidate>[];
    for (final hashRow in dupHashRows) {
      final hash = hashRow['sha256_hash'] as String;
      final copies = _db.select(
        '''
        SELECT * FROM screenshots
        WHERE source = ? AND is_locked = 0 AND sha256_hash = ?
        ORDER BY created_at ASC, asset_id ASC;
        ''',
        [MediaSource.screenshots, hash],
      );
      for (int i = 1; i < copies.length; i++) {
        duplicates.add(
          JunkCandidate(
            record: _rowToRecord(copies[i]),
            reason: JunkReason.exactDuplicate,
          ),
        );
      }
    }

    return JunkSummary(
      expiredOtps: expiredOtps,
      duplicates: duplicates,
    );
  }

  // ===========================================================================
  // Study Packs (Whiteboards, Lecture Slides & Notebook Pages)
  // ===========================================================================

  void upsertStudyPack(StudyPack pack) {
    _db.execute(
      '''
      INSERT INTO study_packs (
        pack_id, title, subject, created_at, updated_at, custom_notes, is_user_edited
      ) VALUES (?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(pack_id) DO UPDATE SET
        title = CASE WHEN study_packs.is_user_edited = 1 AND excluded.is_user_edited = 0
                     THEN study_packs.title ELSE excluded.title END,
        subject = CASE WHEN study_packs.is_user_edited = 1 AND excluded.is_user_edited = 0
                       THEN study_packs.subject ELSE excluded.subject END,
        updated_at = excluded.updated_at,
        custom_notes = CASE WHEN excluded.is_user_edited = 1
                            THEN excluded.custom_notes ELSE study_packs.custom_notes END,
        is_user_edited = MAX(study_packs.is_user_edited, excluded.is_user_edited);
      ''',
      [
        pack.packId,
        pack.title,
        pack.subject,
        pack.createdAtMs,
        pack.updatedAtMs,
        pack.customNotes,
        pack.isUserEdited ? 1 : 0,
      ],
    );
  }

  /// Finds an existing Study Pack whose timestamp is within [windowMinutes]
  /// (default 60 min) of [timestampMs], enabling automatic Lecture Session clustering.
  StudyPack? findNearbyStudyPack(
    int timestampMs, {
    int windowMinutes = 60,
  }) {
    final windowMs = windowMinutes * 60 * 1000;
    final rows = _db.select(
      '''
      SELECT * FROM study_packs
      WHERE ABS(created_at - ?) <= ? OR ABS(updated_at - ?) <= ?
      ORDER BY ABS(created_at - ?) ASC
      LIMIT 1;
      ''',
      [timestampMs, windowMs, timestampMs, windowMs, timestampMs],
    );
    if (rows.isEmpty) return null;
    return _rowToStudyPack(rows.first);
  }

  List<StudyPack> listStudyPacks({String? subject}) {
    final ResultSet rows;
    if (subject == null || subject == 'All') {
      rows = _db.select('''
        SELECT * FROM study_packs
        ORDER BY updated_at DESC;
      ''');
    } else {
      rows = _db.select(
        '''
        SELECT * FROM study_packs
        WHERE subject = ?
        ORDER BY updated_at DESC;
        ''',
        [subject],
      );
    }

    final packs = <StudyPack>[];
    for (final row in rows) {
      final packId = row['pack_id'] as String;
      final pageRows = _db.select(
        '''
        SELECT asset_id FROM screenshots
        WHERE pack_id = ?
        ORDER BY created_at ASC;
        ''',
        [packId],
      );
      if (pageRows.isEmpty) continue;
      final assetIds =
          pageRows.map((r) => r['asset_id'] as String).toList(growable: false);
      packs.add(
        _rowToStudyPack(
          row,
          pageCount: assetIds.length,
          coverAssetIds: assetIds.take(3).toList(growable: false),
        ),
      );
    }
    return packs;
  }

  List<String> listStudySubjects() {
    final rows = _db.select('''
      SELECT DISTINCT sp.subject
      FROM study_packs sp
      INNER JOIN screenshots s ON s.pack_id = sp.pack_id
      ORDER BY sp.subject ASC;
    ''');
    return rows.map((r) => r['subject'] as String).toList(growable: false);
  }

  StudyPack? getStudyPackById(String packId) {
    final rows = _db.select(
      'SELECT * FROM study_packs WHERE pack_id = ? LIMIT 1;',
      [packId],
    );
    if (rows.isEmpty) return null;
    final pages = getPackRecords(packId);
    return _rowToStudyPack(
      rows.first,
      pageCount: pages.length,
      coverAssetIds: pages.take(3).map((e) => e.assetId).toList(growable: false),
    );
  }

  List<ScreenshotRecord> getPackRecords(String packId) {
    final rows = _db.select(
      '''
      SELECT * FROM screenshots
      WHERE pack_id = ?
      ORDER BY created_at ASC;
      ''',
      [packId],
    );
    return rows.map(_rowToRecord).toList(growable: false);
  }

  void updateStudyPackMeta({
    required String packId,
    required String title,
    required String subject,
  }) {
    _db.execute(
      '''
      UPDATE study_packs
      SET title = ?, subject = ?, is_user_edited = 1
      WHERE pack_id = ?;
      ''',
      [title.trim(), subject.trim().isEmpty ? 'General' : subject.trim(), packId],
    );
  }

  void updateStudyPackNotes({
    required String packId,
    required String customNotes,
  }) {
    _db.execute(
      '''
      UPDATE study_packs
      SET custom_notes = ?, is_user_edited = 1
      WHERE pack_id = ?;
      ''',
      [customNotes, packId],
    );
  }

  void assignRecordToPack(String assetId, String? packId) {
    _db.execute(
      'UPDATE screenshots SET pack_id = ? WHERE asset_id = ?;',
      [packId, assetId],
    );
  }

  /// Removes a pack grouping (never deletes the user's actual photos).
  void deleteStudyPack(String packId) {
    _db.execute('BEGIN TRANSACTION;');
    try {
      _db.execute(
        'UPDATE screenshots SET pack_id = NULL WHERE pack_id = ?;',
        [packId],
      );
      _db.execute('DELETE FROM study_packs WHERE pack_id = ?;', [packId]);
      _db.execute('COMMIT;');
    } catch (e) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  int getTotalStudyPagesCount() {
    final row = _db.select(
      'SELECT COUNT(*) AS cnt FROM screenshots WHERE pack_id IS NOT NULL;',
    ).first;
    return (row['cnt'] as num).toInt();
  }

  // ===========================================================================
  // Biometric Private Vault & Screenshot Reminders
  // ===========================================================================

  void setRecordLocked(String assetId, bool locked) {
    _db.execute(
      'UPDATE screenshots SET is_locked = ? WHERE asset_id = ?;',
      [locked ? 1 : 0, assetId],
    );
  }

  List<ScreenshotRecord> listLockedScreenshots() {
    final rows = _db.select('''
      SELECT * FROM screenshots
      WHERE is_locked = 1
      ORDER BY created_at DESC;
    ''');
    return rows.map(_rowToRecord).toList(growable: false);
  }

  int getLockedCount() {
    final row = _db.select(
      'SELECT COUNT(*) AS cnt FROM screenshots WHERE is_locked = 1;',
    ).first;
    return (row['cnt'] as num).toInt();
  }

  int insertReminder({
    required String assetId,
    required int scheduledAtMs,
    required String note,
  }) {
    _db.execute(
      '''
      INSERT INTO reminders (asset_id, scheduled_at, note, created_at)
      VALUES (?, ?, ?, ?);
      ''',
      [
        assetId,
        scheduledAtMs,
        note.trim(),
        DateTime.now().millisecondsSinceEpoch,
      ],
    );
    return _db.lastInsertRowId;
  }

  List<ScreenshotReminder> getRemindersForAsset(String assetId) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final rows = _db.select(
      '''
      SELECT * FROM reminders
      WHERE asset_id = ? AND scheduled_at > ?
      ORDER BY scheduled_at ASC;
      ''',
      [assetId, nowMs],
    );
    return rows.map(_rowToReminder).toList(growable: false);
  }

  List<ScreenshotReminder> listUpcomingReminders() {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final rows = _db.select(
      '''
      SELECT * FROM reminders
      WHERE scheduled_at > ?
      ORDER BY scheduled_at ASC;
      ''',
      [nowMs],
    );
    return rows.map(_rowToReminder).toList(growable: false);
  }

  void deleteReminder(int id) {
    _db.execute('DELETE FROM reminders WHERE id = ?;', [id]);
  }

  ScreenshotReminder _rowToReminder(Row row) {
    final map = <String, Object?>{};
    for (final col in row.keys) {
      map[col] = row[col];
    }
    return ScreenshotReminder.fromRow(map);
  }

  ScreenshotRecord? getById(String assetId) {
    final rows = _db.select(
      'SELECT * FROM screenshots WHERE asset_id = ? LIMIT 1;',
      [assetId],
    );
    if (rows.isEmpty) return null;
    return _rowToRecord(rows.first);
  }

  ScreenshotRecord _rowToRecord(Row row) {
    final map = <String, Object?>{};
    for (final col in row.keys) {
      map[col] = row[col];
    }
    return ScreenshotRecord.fromRow(map);
  }

  StudyPack _rowToStudyPack(
    Row row, {
    int pageCount = 0,
    List<String> coverAssetIds = const [],
  }) {
    final map = <String, Object?>{};
    for (final col in row.keys) {
      map[col] = row[col];
    }
    return StudyPack.fromRow(
      map,
      pageCount: pageCount,
      coverAssetIds: coverAssetIds,
    );
  }

  void close() {
    _db.close();
  }
}

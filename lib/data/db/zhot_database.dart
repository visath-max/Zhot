import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:zhot/data/models/extracted_entity.dart';
import 'package:zhot/data/models/screenshot_category.dart';
import 'package:zhot/data/models/screenshot_record.dart';
import 'package:zhot/data/models/screenshot_reminder.dart';

/// 100% local SQLite + FTS5 database engine for Zhot (schema v4).
/// Stores Screenshots, FTS5 full-text search index, and Screenshot Reminders.
class ZhotDatabase {
  ZhotDatabase._(this._db);

  final Database _db;

  static const int _schemaVersion = 4;

  static Future<ZhotDatabase> openPersistent() async {
    final dir = await getApplicationDocumentsDirectory();
    final dbPath = p.join(dir.path, 'zhot_index.db');
    final db = sqlite3.open(dbPath);
    final instance = ZhotDatabase._(db);
    instance._configureAndMigrate();
    return instance;
  }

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
          indexed_at INTEGER NOT NULL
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

    if (version < 3) {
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
    }

    if (version < 4) {
      // Safe cleanup from v1.2/v1.3:
      // 1. Remove any camera_study rows from screenshots + FTS5 if source column exists
      final cols = _db.select('PRAGMA table_info(screenshots);');
      final hasSource = cols.any((r) => r['name'] == 'source');
      if (hasSource) {
        final studyRows = _db.select(
          "SELECT asset_id FROM screenshots WHERE source = 'camera_study';",
        );
        for (final row in studyRows) {
          final id = row['asset_id'] as String;
          _db.execute('DELETE FROM screenshots_fts WHERE asset_id = ?;', [id]);
        }
        _db.execute("DELETE FROM screenshots WHERE source = 'camera_study';");
      }

      // 2. Restore any previously locked items so zero screenshots are hidden
      final hasLocked = cols.any((r) => r['name'] == 'is_locked');
      if (hasLocked) {
        _db.execute('UPDATE screenshots SET is_locked = 0;');
      }

      // 3. Remap removed 'notes' category to 'visual' cleanly
      _db.execute(
        "UPDATE screenshots SET category = 'visual' WHERE category = 'notes';",
      );

      // 4. Drop obsolete Study Packs tables
      _db.execute('DROP TABLE IF EXISTS study_packs;');
      _db.execute('DROP TABLE IF EXISTS scanned_camera_assets;');

      _db.execute('PRAGMA user_version = $_schemaVersion;');
    }
  }

  void upsertBatch(List<ScreenshotRecord> records) {
    if (records.isEmpty) return;

    _db.execute('BEGIN TRANSACTION;');
    try {
      final upsertStmt = _db.prepare('''
        INSERT INTO screenshots (
          asset_id, file_name, created_at, modified_at, file_size,
          width, height, ocr_text, visual_labels, category,
          sha256_hash, is_otp, entities_json, indexed_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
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
          indexed_at = excluded.indexed_at;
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

  void deleteByIds(Iterable<String> assetIds) {
    final ids = assetIds.toList(growable: false);
    if (ids.isEmpty) return;

    _db.execute('BEGIN TRANSACTION;');
    try {
      final delMain = _db.prepare('DELETE FROM screenshots WHERE asset_id = ?;');
      final delFts =
          _db.prepare('DELETE FROM screenshots_fts WHERE asset_id = ?;');
      final delRem = _db.prepare('DELETE FROM reminders WHERE asset_id = ?;');
      try {
        for (final id in ids) {
          delMain.execute([id]);
          delFts.execute([id]);
          delRem.execute([id]);
        }
      } finally {
        delMain.close();
        delFts.close();
        delRem.close();
      }
      _db.execute('COMMIT;');
    } catch (e) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  Map<String, int> getIndexedAssetTimestamps() {
    final result = _db.select('SELECT asset_id, modified_at FROM screenshots;');
    final map = <String, int>{};
    for (final row in result) {
      map[row['asset_id'] as String] = (row['modified_at'] as num).toInt();
    }
    return map;
  }

  List<ScreenshotRecord> listScreenshots({
    ScreenshotCategory category = ScreenshotCategory.all,
    int limit = 20000,
    int offset = 0,
  }) {
    final ResultSet rows;
    if (category == ScreenshotCategory.all) {
      rows = _db.select(
        '''
        SELECT * FROM screenshots
        ORDER BY created_at DESC
        LIMIT ? OFFSET ?;
        ''',
        [limit, offset],
      );
    } else {
      rows = _db.select(
        '''
        SELECT * FROM screenshots
        WHERE category = ?
        ORDER BY created_at DESC
        LIMIT ? OFFSET ?;
        ''',
        [category.id, limit, offset],
      );
    }
    return rows.map(_rowToRecord).toList(growable: false);
  }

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
            WHERE screenshots_fts MATCH ?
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
            WHERE screenshots_fts MATCH ? AND s.category = ?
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
      } catch (_) {}
    }

    if (matched.length < limit) {
      final likePattern = '%${trimmed.toLowerCase()}%';
      final ResultSet fallbackRows;
      if (category == ScreenshotCategory.all) {
        fallbackRows = _db.select(
          '''
          SELECT * FROM screenshots
          WHERE LOWER(ocr_text) LIKE ?
             OR LOWER(visual_labels) LIKE ?
             OR LOWER(file_name) LIKE ?
          ORDER BY created_at DESC
          LIMIT ?;
          ''',
          [likePattern, likePattern, likePattern, limit],
        );
      } else {
        fallbackRows = _db.select(
          '''
          SELECT * FROM screenshots
          WHERE category = ?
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

  Map<ScreenshotCategory, int> getCategoryCounts() {
    final counts = <ScreenshotCategory, int>{
      for (final cat in ScreenshotCategory.values) cat: 0,
    };

    final rows = _db.select(
      'SELECT category, COUNT(*) AS cnt FROM screenshots GROUP BY category;',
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

  int getTotalStorageBytes() {
    final row = _db
        .select('SELECT COALESCE(SUM(file_size), 0) AS total FROM screenshots;')
        .first;
    return (row['total'] as num).toInt();
  }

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
      WHERE (is_otp = 1 OR category = 'otps')
        AND created_at <= ?
      ORDER BY created_at ASC;
      ''',
      [cutoffMs],
    );
    final expiredOtps = otpRows
        .map(
          (r) => JunkCandidate(
            record: _rowToRecord(r),
            reason: JunkReason.expiredOtp,
          ),
        )
        .toList(growable: false);

    final dupHashRows = _db.select('''
      SELECT sha256_hash
      FROM screenshots
      WHERE sha256_hash != ''
      GROUP BY sha256_hash
      HAVING COUNT(*) > 1;
    ''');

    final duplicates = <JunkCandidate>[];
    for (final hashRow in dupHashRows) {
      final hash = hashRow['sha256_hash'] as String;
      final copies = _db.select(
        '''
        SELECT * FROM screenshots
        WHERE sha256_hash = ?
        ORDER BY created_at ASC, asset_id ASC;
        ''',
        [hash],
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
  // Screenshot Reminders
  // ===========================================================================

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

  void close() {
    _db.close();
  }
}

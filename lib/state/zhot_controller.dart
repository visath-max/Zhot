import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zhot/data/db/zhot_database.dart';
import 'package:zhot/data/models/screenshot_category.dart';
import 'package:zhot/data/models/screenshot_record.dart';
import 'package:zhot/services/ai_indexer_service.dart';
import 'package:zhot/services/app_update_service.dart';
import 'package:zhot/services/background_sync_service.dart';
import 'package:zhot/services/gallery_service.dart';

class ZhotController extends ChangeNotifier {
  ZhotController({
    this.galleryService = const GalleryService(),
  });

  static const String _themePrefKey = 'zhot_theme_mode';
  static const String _otpAgePrefKey = 'zhot_otp_max_age_days';

  final GalleryService galleryService;
  ZhotDatabase? _database;
  AiIndexerService? _indexer;

  bool _isBooting = true;
  bool _hasPermission = false;
  bool _permissionPermanentlyDenied = false;
  ThemeMode _themeMode = ThemeMode.light;
  int _otpMaxAgeDays = 7;

  String _appVersion = '1.1.0';
  int _appBuildNumber = 2;

  ScreenshotCategory _activeCategory = ScreenshotCategory.all;
  List<ScreenshotRecord> _screenshots = const [];
  Map<ScreenshotCategory, int> _categoryCounts = {
    for (final c in ScreenshotCategory.values) c: 0,
  };
  int _totalStorageBytes = 0;
  JunkSummary _junkSummary = JunkSummary.empty;
  IndexingProgress _indexingProgress = IndexingProgress.idle;
  String? _statusMessage;

  DateTime _lastProgressNotify = DateTime.fromMillisecondsSinceEpoch(0);

  bool get isBooting => _isBooting;
  bool get hasPermission => _hasPermission;
  bool get permissionPermanentlyDenied => _permissionPermanentlyDenied;
  ThemeMode get themeMode => _themeMode;
  int get otpMaxAgeDays => _otpMaxAgeDays;
  String get appVersion => _appVersion;
  int get appBuildNumber => _appBuildNumber;
  String get formattedVersion => 'v$_appVersion (Build $_appBuildNumber)';

  ScreenshotCategory get activeCategory => _activeCategory;
  List<ScreenshotRecord> get screenshots => _screenshots;
  Map<ScreenshotCategory, int> get categoryCounts => _categoryCounts;
  int get totalCount => _categoryCounts[ScreenshotCategory.all] ?? 0;
  int get totalStorageBytes => _totalStorageBytes;
  JunkSummary get junkSummary => _junkSummary;
  IndexingProgress get indexingProgress => _indexingProgress;
  String? get statusMessage => _statusMessage;

  Future<void> initialize() async {
    _isBooting = true;
    notifyListeners();

    final bootStart = DateTime.now();

    try {
      final prefs = await SharedPreferences.getInstance();
      final savedTheme = prefs.getString(_themePrefKey);
      _themeMode = savedTheme == 'dark' ? ThemeMode.dark : ThemeMode.light;
      _otpMaxAgeDays = prefs.getInt(_otpAgePrefKey) ?? 7;

      try {
        final info = await PackageInfo.fromPlatform();
        _appVersion = info.version;
        final rawBuild = int.tryParse(info.buildNumber) ?? _appBuildNumber;
        _appBuildNumber = AppUpdateService.normalizeBuildNumber(rawBuild);
      } catch (e) {
        debugPrint('PackageInfo fallback: $e');
      }

      _database = await ZhotDatabase.openPersistent();
      _indexer = AiIndexerService(
        database: _database!,
        galleryService: galleryService,
      );

      _hasPermission = await galleryService.hasPermission();
      if (_hasPermission) {
        _reloadFromDatabase();
        await BackgroundSyncService.initializeAndSchedule();
      }
    } catch (e) {
      debugPrint('Zhot initialize error: $e');
      _statusMessage = 'Could not initialize local storage.';
    }

    // Keep the WhatsApp-style "from ThePhylax" splash visible briefly so it
    // feels intentional rather than flickering for a single frame.
    final elapsed = DateTime.now().difference(bootStart);
    const minSplashDuration = Duration(milliseconds: 850);
    if (elapsed < minSplashDuration) {
      await Future<void>.delayed(minSplashDuration - elapsed);
    }

    _isBooting = false;
    notifyListeners();

    if (_hasPermission) {
      Future<void>.microtask(runDeltaScan);
    }
  }

  Future<void> requestGalleryPermission() async {
    final granted = await galleryService.requestPermission();
    _hasPermission = granted;
    _permissionPermanentlyDenied = !granted;
    notifyListeners();

    if (_hasPermission) {
      _reloadFromDatabase();
      await BackgroundSyncService.initializeAndSchedule();
      await runDeltaScan();
    }
  }

  Future<void> openSettings() async {
    await galleryService.openAppSettings();
  }

  Future<void> recheckPermissionAfterResume() async {
    if (_hasPermission) return;
    final granted = await galleryService.hasPermission();
    if (granted) {
      _hasPermission = true;
      _permissionPermanentlyDenied = false;
      notifyListeners();
      _reloadFromDatabase();
      await BackgroundSyncService.initializeAndSchedule();
      await runDeltaScan();
    }
  }

  Future<void> toggleTheme() async {
    _themeMode =
        _themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _themePrefKey,
      _themeMode == ThemeMode.dark ? 'dark' : 'light',
    );
  }

  Future<void> setOtpMaxAgeDays(int days) async {
    if (_otpMaxAgeDays == days) return;
    _otpMaxAgeDays = days;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_otpAgePrefKey, days);
    _reloadFromDatabase();
    notifyListeners();
  }

  void selectCategory(ScreenshotCategory category) {
    if (_activeCategory == category) return;
    _activeCategory = category;
    _reloadFromDatabase();
    notifyListeners();
  }

  Future<void> runDeltaScan() async {
    if (!_hasPermission || _indexer == null || _indexingProgress.isRunning) {
      return;
    }

    _statusMessage = null;
    notifyListeners();

    try {
      final result = await _indexer!.runDeltaScan(
        onProgress: (progress) {
          _indexingProgress = progress;
          final now = DateTime.now();
          final isBatchMilestone =
              progress.processed > 0 &&
              progress.processed % AiIndexerService.batchSize == 0;
          final shouldNotify =
              !progress.isRunning ||
              isBatchMilestone ||
              now.difference(_lastProgressNotify).inMilliseconds >= 280;

          if (isBatchMilestone || !progress.isRunning) {
            _reloadFromDatabase();
          }

          if (shouldNotify) {
            _lastProgressNotify = now;
            notifyListeners();
          }
        },
      );

      _indexingProgress = result;
      _reloadFromDatabase();
      notifyListeners();
    } catch (e) {
      debugPrint('Delta scan error: $e');
      _indexingProgress = IndexingProgress.idle;
      _statusMessage = 'Scan interrupted. Pull down or tap Scan to retry.';
      notifyListeners();
    }
  }

  /// Clears all indexed metadata (never deletes actual gallery photos) and re-scans.
  Future<void> rebuildLocalIndex() async {
    final db = _database;
    if (db == null || _indexingProgress.isRunning) return;
    final allIds = db.getIndexedAssetTimestamps().keys.toList(growable: false);
    if (allIds.isNotEmpty) {
      db.deleteByIds(allIds);
    }
    _reloadFromDatabase();
    notifyListeners();
    await runDeltaScan();
  }

  List<ScreenshotRecord> searchLocal(
    String query, {
    ScreenshotCategory category = ScreenshotCategory.all,
  }) {
    final db = _database;
    if (db == null) return const [];
    return db.search(query, category: category);
  }

  ScreenshotRecord? getRecordById(String assetId) {
    return _database?.getById(assetId);
  }

  Future<List<String>> moveToTrash(List<String> assetIds) async {
    if (assetIds.isEmpty) return const [];
    final trashed = await galleryService.moveToTrash(assetIds);
    if (trashed.isNotEmpty) {
      _database?.deleteByIds(trashed);
      _reloadFromDatabase();
      notifyListeners();
    }
    return trashed;
  }

  void _reloadFromDatabase() {
    final db = _database;
    if (db == null) return;
    _categoryCounts = db.getCategoryCounts();
    _totalStorageBytes = db.getTotalStorageBytes();
    _junkSummary = db.getJunkSummary(otpMaxAgeDays: _otpMaxAgeDays);
    _screenshots = db.listScreenshots(category: _activeCategory);
  }

  @override
  void dispose() {
    _indexer?.cancel();
    _database?.close();
    super.dispose();
  }
}

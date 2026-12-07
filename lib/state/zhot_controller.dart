import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zhot/data/db/zhot_database.dart';
import 'package:zhot/data/models/screenshot_category.dart';
import 'package:zhot/data/models/screenshot_record.dart';
import 'package:zhot/data/models/screenshot_reminder.dart';
import 'package:zhot/data/models/study_pack.dart';
import 'package:zhot/services/ai_indexer_service.dart';
import 'package:zhot/services/app_update_service.dart';
import 'package:zhot/services/background_sync_service.dart';
import 'package:zhot/services/biometric_vault_service.dart';
import 'package:zhot/services/gallery_service.dart';
import 'package:zhot/services/notification_service.dart';
import 'package:zhot/services/payment_summary_service.dart';
import 'package:zhot/services/short_notes_service.dart';
import 'package:zhot/services/study_pdf_service.dart';

enum ZhotHomeMode { vault, study }

class ZhotController extends ChangeNotifier {
  ZhotController({
    this.galleryService = const GalleryService(),
    this.shortNotesService = const ShortNotesService(),
    this.studyPdfService = const StudyPdfService(),
    this.paymentSummaryService = const PaymentSummaryService(),
    BiometricVaultService? biometricService,
  }) : biometricService = biometricService ?? BiometricVaultService();

  static const String _themePrefKey = 'zhot_theme_mode';
  static const String _otpAgePrefKey = 'zhot_otp_max_age_days';
  static const String _cameraStudyEnabledKey = 'zhot_camera_study_enabled';
  static const String _cameraScanDaysKey = 'zhot_camera_scan_days';

  final GalleryService galleryService;
  final ShortNotesService shortNotesService;
  final StudyPdfService studyPdfService;
  final PaymentSummaryService paymentSummaryService;
  final BiometricVaultService biometricService;

  ZhotDatabase? _database;
  AiIndexerService? _indexer;

  bool _isBooting = true;
  bool _hasPermission = false;
  bool _permissionPermanentlyDenied = false;
  ThemeMode _themeMode = ThemeMode.light;
  ZhotHomeMode _homeMode = ZhotHomeMode.vault;

  int _otpMaxAgeDays = 7;
  bool _cameraStudyScanEnabled = true;
  int _cameraScanMaxAgeDays = 90; // 30, 90, or 0 (All)

  String _appVersion = '1.3.0';
  int _appBuildNumber = 4;

  // Vault state
  ScreenshotCategory _activeCategory = ScreenshotCategory.all;
  List<ScreenshotRecord> _screenshots = const [];
  Map<ScreenshotCategory, int> _categoryCounts = {
    for (final c in ScreenshotCategory.values) c: 0,
  };
  int _totalStorageBytes = 0;
  JunkSummary _junkSummary = JunkSummary.empty;
  MonthlyPaymentSummary _monthlyPaymentSummary = MonthlyPaymentSummary.empty;
  int _lockedCount = 0;
  IndexingProgress _indexingProgress = IndexingProgress.idle;
  String? _statusMessage;

  // Study Packs state
  String _activeStudySubject = 'All';
  List<StudyPack> _studyPacks = const [];
  List<String> _studySubjects = const [];
  int _totalStudyPages = 0;
  IndexingProgress _studyScanProgress = IndexingProgress.idle;
  String? _studyStatusMessage;

  DateTime _lastProgressNotify = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastStudyProgressNotify = DateTime.fromMillisecondsSinceEpoch(0);

  bool get isBooting => _isBooting;
  bool get hasPermission => _hasPermission;
  bool get permissionPermanentlyDenied => _permissionPermanentlyDenied;
  ThemeMode get themeMode => _themeMode;
  ZhotHomeMode get homeMode => _homeMode;

  int get otpMaxAgeDays => _otpMaxAgeDays;
  bool get cameraStudyScanEnabled => _cameraStudyScanEnabled;
  int get cameraScanMaxAgeDays => _cameraScanMaxAgeDays;

  String get appVersion => _appVersion;
  int get appBuildNumber => _appBuildNumber;
  String get formattedVersion => 'v$_appVersion (Build $_appBuildNumber)';

  ScreenshotCategory get activeCategory => _activeCategory;
  List<ScreenshotRecord> get screenshots => _screenshots;
  Map<ScreenshotCategory, int> get categoryCounts => _categoryCounts;
  int get totalCount => _categoryCounts[ScreenshotCategory.all] ?? 0;
  int get totalStorageBytes => _totalStorageBytes;
  JunkSummary get junkSummary => _junkSummary;
  MonthlyPaymentSummary get monthlyPaymentSummary => _monthlyPaymentSummary;
  int get lockedCount => _lockedCount;
  IndexingProgress get indexingProgress => _indexingProgress;
  String? get statusMessage => _statusMessage;

  String get activeStudySubject => _activeStudySubject;
  List<StudyPack> get studyPacks => _studyPacks;
  List<String> get studySubjects => _studySubjects;
  int get totalStudyPages => _totalStudyPages;
  IndexingProgress get studyScanProgress => _studyScanProgress;
  String? get studyStatusMessage => _studyStatusMessage;

  Future<void> initialize() async {
    _isBooting = true;
    notifyListeners();

    final bootStart = DateTime.now();

    try {
      final prefs = await SharedPreferences.getInstance();
      final savedTheme = prefs.getString(_themePrefKey);
      _themeMode = savedTheme == 'dark' ? ThemeMode.dark : ThemeMode.light;
      _otpMaxAgeDays = prefs.getInt(_otpAgePrefKey) ?? 7;
      _cameraStudyScanEnabled = prefs.getBool(_cameraStudyEnabledKey) ?? true;
      _cameraScanMaxAgeDays = prefs.getInt(_cameraScanDaysKey) ?? 90;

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

    final elapsed = DateTime.now().difference(bootStart);
    const minSplashDuration = Duration(milliseconds: 1050);
    if (elapsed < minSplashDuration) {
      await Future<void>.delayed(minSplashDuration - elapsed);
    }

    _isBooting = false;
    notifyListeners();

    if (_hasPermission) {
      Future<void>.microtask(() async {
        await NotificationService.instance.requestPermission();
        await runDeltaScan();
      });
    }
  }

  /// Called when the app goes to background: if a scan is currently running,
  /// hand off continuation to Android WorkManager so indexing finishes cleanly.
  void onAppPaused() {
    if (_hasPermission && _indexingProgress.isRunning) {
      BackgroundSyncService.enqueueImmediateBackgroundScan();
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

  void setHomeMode(ZhotHomeMode mode) {
    if (_homeMode == mode) return;
    _homeMode = mode;
    notifyListeners();
    if (mode == ZhotHomeMode.study &&
        _cameraStudyScanEnabled &&
        _studyPacks.isEmpty &&
        !_studyScanProgress.isRunning) {
      Future<void>.microtask(runCameraStudyScan);
    }
  }

  Future<void> setOtpMaxAgeDays(int days) async {
    if (_otpMaxAgeDays == days) return;
    _otpMaxAgeDays = days;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_otpAgePrefKey, days);
    _reloadFromDatabase();
    notifyListeners();
  }

  Future<void> setCameraStudyScanEnabled(bool enabled) async {
    if (_cameraStudyScanEnabled == enabled) return;
    _cameraStudyScanEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_cameraStudyEnabledKey, enabled);
    notifyListeners();
  }

  Future<void> setCameraScanMaxAgeDays(int days) async {
    if (_cameraScanMaxAgeDays == days) return;
    _cameraScanMaxAgeDays = days;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_cameraScanDaysKey, days);
    notifyListeners();
  }

  void selectCategory(ScreenshotCategory category) {
    if (_activeCategory == category) return;
    _activeCategory = category;
    _reloadFromDatabase();
    notifyListeners();
  }

  void selectStudySubject(String subject) {
    if (_activeStudySubject == subject) return;
    _activeStudySubject = subject;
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
          final isBatchMilestone = progress.processed > 0 &&
              progress.processed % AiIndexerService.batchSize == 0;
          final shouldNotify = !progress.isRunning ||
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

  /// Scans Camera photos for whiteboards, lecture slides, and notebook pages.
  Future<void> runCameraStudyScan({bool clearSkipCache = false}) async {
    if (!_hasPermission ||
        _indexer == null ||
        _studyScanProgress.isRunning) {
      return;
    }

    if (clearSkipCache) {
      _database?.clearCameraScanCache();
    }

    _studyStatusMessage = null;
    notifyListeners();

    try {
      final result = await _indexer!.runCameraStudyScan(
        maxAgeDays: _cameraScanMaxAgeDays,
        onProgress: (progress) {
          _studyScanProgress = progress;
          final now = DateTime.now();
          final isBatchMilestone =
              progress.processed > 0 && progress.processed % 15 == 0;
          final shouldNotify = !progress.isRunning ||
              isBatchMilestone ||
              now.difference(_lastStudyProgressNotify).inMilliseconds >= 280;

          if (isBatchMilestone || !progress.isRunning) {
            _reloadFromDatabase();
          }

          if (shouldNotify) {
            _lastStudyProgressNotify = now;
            notifyListeners();
          }
        },
      );

      _studyScanProgress = result;
      _reloadFromDatabase();
      notifyListeners();
    } catch (e) {
      debugPrint('Camera study scan error: $e');
      _studyScanProgress = IndexingProgress.idle;
      _studyStatusMessage = 'Board scan interrupted. Tap Scan Boards to retry.';
      notifyListeners();
    }
  }

  /// Clears all indexed metadata (never deletes actual gallery photos) and re-scans.
  Future<void> rebuildLocalIndex() async {
    final db = _database;
    if (db == null || _indexingProgress.isRunning) return;
    final allIds = db
        .getIndexedAssetTimestamps(source: MediaSource.screenshots)
        .keys
        .toList(growable: false);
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

  StudyPack? getStudyPackById(String packId) {
    return _database?.getStudyPackById(packId);
  }

  List<ScreenshotRecord> getStudyPackPages(String packId) {
    return _database?.getPackRecords(packId) ?? const [];
  }

  ShortNotesSummary generateShortNotes(String packId) {
    final pages = getStudyPackPages(packId);
    return shortNotesService.generateFromRecords(pages);
  }

  void updateStudyPackMeta({
    required String packId,
    required String title,
    required String subject,
  }) {
    _database?.updateStudyPackMeta(
      packId: packId,
      title: title,
      subject: subject,
    );
    _reloadFromDatabase();
    notifyListeners();
  }

  void updateStudyPackNotes({
    required String packId,
    required String customNotes,
  }) {
    _database?.updateStudyPackNotes(
      packId: packId,
      customNotes: customNotes,
    );
    _reloadFromDatabase();
    notifyListeners();
  }

  void deleteStudyPack(String packId) {
    _database?.deleteStudyPack(packId);
    _reloadFromDatabase();
    notifyListeners();
  }

  Future<void> exportStudyPackPdf(String packId) async {
    final pack = getStudyPackById(packId);
    if (pack == null) return;
    final pages = getStudyPackPages(packId);
    final summary = shortNotesService.generateFromRecords(pages);
    await studyPdfService.exportAndShare(
      pack: pack,
      summary: summary,
      pages: pages,
    );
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

  // --- Biometric Private Vault ---

  Future<bool> authenticatePrivateVault() {
    return biometricService.authenticate();
  }

  List<ScreenshotRecord> listLockedScreenshots() {
    return _database?.listLockedScreenshots() ?? const [];
  }

  void setRecordLocked(String assetId, bool locked) {
    _database?.setRecordLocked(assetId, locked);
    _reloadFromDatabase();
    notifyListeners();
  }

  // --- Screenshot Reminders ---

  List<ScreenshotReminder> getRemindersForAsset(String assetId) {
    return _database?.getRemindersForAsset(assetId) ?? const [];
  }

  Future<ScreenshotReminder?> scheduleReminder({
    required String assetId,
    required DateTime scheduledAt,
    required String note,
  }) async {
    final db = _database;
    if (db == null) return null;
    final reminderId = db.insertReminder(
      assetId: assetId,
      scheduledAtMs: scheduledAt.millisecondsSinceEpoch,
      note: note,
    );
    await NotificationService.instance.scheduleScreenshotReminder(
      reminderId: reminderId,
      assetId: assetId,
      scheduledAt: scheduledAt,
      note: note,
    );
    notifyListeners();
    return ScreenshotReminder(
      id: reminderId,
      assetId: assetId,
      scheduledAtMs: scheduledAt.millisecondsSinceEpoch,
      note: note.trim(),
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );
  }

  Future<void> cancelReminder(int reminderId) async {
    _database?.deleteReminder(reminderId);
    await NotificationService.instance.cancelReminder(reminderId);
    notifyListeners();
  }

  void _reloadFromDatabase() {
    final db = _database;
    if (db == null) return;
    _categoryCounts = db.getCategoryCounts(source: MediaSource.screenshots);
    _totalStorageBytes =
        db.getTotalStorageBytes(source: MediaSource.screenshots);
    _junkSummary = db.getJunkSummary(otpMaxAgeDays: _otpMaxAgeDays);
    _lockedCount = db.getLockedCount();

    final paymentRecords = db.listScreenshots(
      category: ScreenshotCategory.payments,
      source: MediaSource.screenshots,
    );
    _monthlyPaymentSummary =
        paymentSummaryService.summarizeCurrentMonth(paymentRecords);

    _screenshots = db.listScreenshots(
      category: _activeCategory,
      source: MediaSource.screenshots,
    );

    _studySubjects = db.listStudySubjects();
    if (_activeStudySubject != 'All' &&
        !_studySubjects.contains(_activeStudySubject)) {
      _activeStudySubject = 'All';
    }
    _studyPacks = db.listStudyPacks(subject: _activeStudySubject);
    _totalStudyPages = db.getTotalStudyPagesCount();
  }

  @override
  void dispose() {
    _indexer?.cancel();
    _database?.close();
    super.dispose();
  }
}

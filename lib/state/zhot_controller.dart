import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zhot/data/db/zhot_database.dart';
import 'package:zhot/data/models/screenshot_category.dart';
import 'package:zhot/data/models/screenshot_record.dart';
import 'package:zhot/data/models/screenshot_reminder.dart';
import 'package:zhot/services/ai_indexer_service.dart';
import 'package:zhot/services/app_lock_service.dart';
import 'package:zhot/services/app_update_service.dart';
import 'package:zhot/services/background_sync_service.dart';
import 'package:zhot/services/gallery_service.dart';
import 'package:zhot/services/notification_service.dart';
import 'package:zhot/services/payment_summary_service.dart';

class ZhotController extends ChangeNotifier {
  ZhotController({
    this.galleryService = const GalleryService(),
    this.paymentSummaryService = const PaymentSummaryService(),
    AppLockService? appLockService,
  }) : appLockService = appLockService ?? AppLockService();

  static const String _themePrefKey = 'zhot_theme_mode';
  static const String _otpAgePrefKey = 'zhot_otp_max_age_days';

  final GalleryService galleryService;
  final PaymentSummaryService paymentSummaryService;
  final AppLockService appLockService;

  ZhotDatabase? _database;
  AiIndexerService? _indexer;

  bool _isBooting = true;
  bool _hasPermission = false;
  bool _permissionPermanentlyDenied = false;
  ThemeMode _themeMode = ThemeMode.light;
  int _otpMaxAgeDays = 7;

  // App Lock state (Settings-controlled 4-digit PIN + Fingerprint/Face)
  bool _isAppLockEnabled = false;
  bool _appLockBiometricEnabled = true;
  bool _biometricAvailable = false;
  int _appLockTimeoutSeconds = 0;
  bool _isAppLocked = false;
  DateTime? _pausedAt;

  String _appVersion = '1.4.0';
  int _appBuildNumber = 5;

  ScreenshotCategory _activeCategory = ScreenshotCategory.all;
  List<ScreenshotRecord> _screenshots = const [];
  Map<ScreenshotCategory, int> _categoryCounts = {
    for (final c in ScreenshotCategory.values) c: 0,
  };
  int _totalStorageBytes = 0;
  JunkSummary _junkSummary = JunkSummary.empty;
  MonthlyPaymentSummary _monthlyPaymentSummary = MonthlyPaymentSummary.empty;
  IndexingProgress _indexingProgress = IndexingProgress.idle;
  String? _statusMessage;

  DateTime _lastProgressNotify = DateTime.fromMillisecondsSinceEpoch(0);

  bool get isBooting => _isBooting;
  bool get hasPermission => _hasPermission;
  bool get permissionPermanentlyDenied => _permissionPermanentlyDenied;
  ThemeMode get themeMode => _themeMode;
  int get otpMaxAgeDays => _otpMaxAgeDays;

  bool get isAppLockEnabled => _isAppLockEnabled;
  bool get appLockBiometricEnabled =>
      _appLockBiometricEnabled && _biometricAvailable;
  bool get biometricAvailable => _biometricAvailable;
  int get appLockTimeoutSeconds => _appLockTimeoutSeconds;
  bool get isAppLocked => _isAppLockEnabled && _isAppLocked;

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

      final lockSettings = await appLockService.loadSettings();
      _isAppLockEnabled = lockSettings.enabled;
      _appLockBiometricEnabled = lockSettings.biometricEnabled;
      _appLockTimeoutSeconds = lockSettings.timeoutSeconds;
      _biometricAvailable = await appLockService.isBiometricAvailable();
      _isAppLocked = _isAppLockEnabled;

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

  void onAppPaused() {
    _pausedAt = DateTime.now();
    if (_hasPermission && _indexingProgress.isRunning) {
      BackgroundSyncService.enqueueImmediateBackgroundScan();
    }
  }

  Future<void> onAppResumed() async {
    if (_isAppLockEnabled && !_isAppLocked && _pausedAt != null) {
      final elapsedSeconds = DateTime.now().difference(_pausedAt!).inSeconds;
      if (elapsedSeconds >= _appLockTimeoutSeconds) {
        _isAppLocked = true;
        notifyListeners();
      }
    }
    _pausedAt = null;

    if (!_hasPermission) {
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
  }

  // --- App Lock Actions ---

  Future<void> enableAppLockWithPin(String pin) async {
    await appLockService.enableWithPin(pin);
    _isAppLockEnabled = true;
    _isAppLocked = false; // already authenticated during setup
    notifyListeners();
  }

  Future<void> changeAppLockPin(String newPin) async {
    await appLockService.updatePin(newPin);
    notifyListeners();
  }

  Future<void> disableAppLock() async {
    await appLockService.disableAppLock();
    _isAppLockEnabled = false;
    _isAppLocked = false;
    notifyListeners();
  }

  Future<void> setAppLockBiometricEnabled(bool enabled) async {
    _appLockBiometricEnabled = enabled;
    await appLockService.setBiometricEnabled(enabled);
    notifyListeners();
  }

  Future<void> setAppLockTimeoutSeconds(int seconds) async {
    _appLockTimeoutSeconds = seconds;
    await appLockService.setTimeoutSeconds(seconds);
    notifyListeners();
  }

  Future<bool> unlockWithPin(String pin) async {
    final ok = await appLockService.verifyPin(pin);
    if (ok) {
      _isAppLocked = false;
      notifyListeners();
    }
    return ok;
  }

  Future<bool> unlockWithBiometric() async {
    final ok = await appLockService.authenticateBiometric();
    if (ok) {
      _isAppLocked = false;
      notifyListeners();
    }
    return ok;
  }

  // --- Theme & Vault Actions ---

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
    _categoryCounts = db.getCategoryCounts();
    _totalStorageBytes = db.getTotalStorageBytes();
    _junkSummary = db.getJunkSummary(otpMaxAgeDays: _otpMaxAgeDays);

    final paymentRecords = db.listScreenshots(
      category: ScreenshotCategory.payments,
    );
    _monthlyPaymentSummary =
        paymentSummaryService.summarizeCurrentMonth(paymentRecords);

    _screenshots = db.listScreenshots(category: _activeCategory);
  }

  @override
  void dispose() {
    _indexer?.cancel();
    _database?.close();
    super.dispose();
  }
}

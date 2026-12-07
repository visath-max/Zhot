import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';
import 'package:zhot/data/db/zhot_database.dart';
import 'package:zhot/services/ai_indexer_service.dart';
import 'package:zhot/services/app_update_service.dart';
import 'package:zhot/services/gallery_service.dart';
import 'package:zhot/services/notification_service.dart';

const String zhotBackgroundSyncTask = 'com.zhot.app.backgroundDeltaIndex';
const String zhotImmediateScanTask = 'com.zhot.app.immediateDeltaIndex';
const String zhotBackgroundUpdateTask = 'com.zhot.app.backgroundUpdateCheck';
const String _lastNotifiedBuildKey = 'zhot_last_notified_build';

@pragma('vm:entry-point')
void zhotBackgroundDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();

    if (taskName == zhotBackgroundUpdateTask) {
      return _runBackgroundUpdateCheck();
    }

    if (taskName == zhotBackgroundSyncTask ||
        taskName == zhotImmediateScanTask) {
      final showProgress = taskName == zhotImmediateScanTask;
      return _runBackgroundDeltaScan(showProgress: showProgress);
    }

    return true;
  });
}

Future<bool> _runBackgroundDeltaScan({required bool showProgress}) async {
  ZhotDatabase? db;
  try {
    const gallery = GalleryService();
    if (!await gallery.hasPermission()) {
      return true;
    }
    db = await ZhotDatabase.openPersistent();
    final indexer = AiIndexerService(database: db, galleryService: gallery);
    await indexer.runDeltaScan(
      maxItemsToScan: showProgress ? 120 : 40,
      onProgress: showProgress
          ? (p) {
              if (p.isRunning && (p.processed % 5 == 0 || p.processed == 1)) {
                NotificationService.instance.showBackgroundScanProgress(
                  processed: p.processed,
                  total: p.total,
                );
              }
            }
          : null,
    );
    return true;
  } catch (e) {
    debugPrint('Zhot background sync error: $e');
    return false;
  } finally {
    if (showProgress) {
      await NotificationService.instance.dismissBackgroundScanProgress();
    }
    db?.close();
  }
}

Future<bool> _runBackgroundUpdateCheck() async {
  try {
    final info = await PackageInfo.fromPlatform();
    final rawBuild = int.tryParse(info.buildNumber) ?? 0;
    final currentBuild = AppUpdateService.normalizeBuildNumber(rawBuild);

    const updateService = AppUpdateService();
    final result = await updateService.checkForUpdate(
      currentBuildNumber: currentBuild,
      currentVersion: info.version,
    );

    if (result.status == UpdateCheckStatus.updateAvailable &&
        result.release != null) {
      final prefs = await SharedPreferences.getInstance();
      final lastNotified = prefs.getInt(_lastNotifiedBuildKey) ?? 0;
      if (result.release!.buildNumber > lastNotified) {
        await NotificationService.instance
            .showUpdateAvailableNotification(result.release!);
        await prefs.setInt(_lastNotifiedBuildKey, result.release!.buildNumber);
      }
    }
    return true;
  } catch (e) {
    debugPrint('Zhot background update check error: $e');
    return true; // Never retry aggressively when offline
  }
}

/// Schedules periodic battery-safe background indexing, immediate background
/// scan continuation, and 12-hour silent update notifications on Android.
class BackgroundSyncService {
  const BackgroundSyncService._();

  static bool _initialized = false;

  static Future<void> initializeAndSchedule() async {
    if (!Platform.isAndroid) return;
    try {
      if (!_initialized) {
        await Workmanager().initialize(zhotBackgroundDispatcher);
        _initialized = true;
      }

      // 1. Periodic 6-hour delta screenshot scan
      await Workmanager().registerPeriodicTask(
        'zhot_periodic_delta_sync',
        zhotBackgroundSyncTask,
        frequency: const Duration(hours: 6),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
        constraints: Constraints(
          requiresBatteryNotLow: true,
          requiresStorageNotLow: true,
        ),
      );

      // 2. Periodic 12-hour silent update check (notifies even when app is closed)
      await Workmanager().registerPeriodicTask(
        'zhot_periodic_update_check',
        zhotBackgroundUpdateTask,
        frequency: const Duration(hours: 12),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
        constraints: Constraints(
          networkType: NetworkType.connected,
          requiresBatteryNotLow: true,
        ),
      );
    } catch (e) {
      debugPrint('Failed to schedule background sync: $e');
    }
  }

  /// Enqueues an immediate one-off background worker when the user closes or
  /// minimizes Zhot mid-scan so indexing finishes cleanly in the background.
  static Future<void> enqueueImmediateBackgroundScan() async {
    if (!Platform.isAndroid) return;
    try {
      if (!_initialized) {
        await Workmanager().initialize(zhotBackgroundDispatcher);
        _initialized = true;
      }
      await Workmanager().registerOneOffTask(
        'zhot_continue_scan_once',
        zhotImmediateScanTask,
        existingWorkPolicy: ExistingWorkPolicy.replace,
        constraints: Constraints(requiresBatteryNotLow: true),
      );
    } catch (e) {
      debugPrint('Failed to enqueue immediate background scan: $e');
    }
  }
}

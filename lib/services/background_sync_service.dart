import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';
import 'package:zhot/data/db/zhot_database.dart';
import 'package:zhot/services/ai_indexer_service.dart';
import 'package:zhot/services/gallery_service.dart';

const String zhotBackgroundSyncTask = 'com.zhot.app.backgroundDeltaIndex';

@pragma('vm:entry-point')
void zhotBackgroundDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    if (taskName != zhotBackgroundSyncTask) {
      return true;
    }

    ZhotDatabase? db;
    try {
      const gallery = GalleryService();
      if (!await gallery.hasPermission()) {
        return true;
      }
      db = await ZhotDatabase.openPersistent();
      final indexer = AiIndexerService(database: db, galleryService: gallery);
      // Cap each background run to 40 items to guarantee battery safety
      await indexer.runDeltaScan(maxItemsToScan: 40);
      return true;
    } catch (e) {
      debugPrint('Zhot background sync error: $e');
      return false;
    } finally {
      db?.close();
    }
  });
}

/// Schedules periodic battery-safe background indexing on Android so newly
/// captured screenshots are silently indexed while the phone is idle.
class BackgroundSyncService {
  const BackgroundSyncService._();

  static Future<void> initializeAndSchedule() async {
    if (!Platform.isAndroid) return;
    try {
      await Workmanager().initialize(zhotBackgroundDispatcher);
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
    } catch (e) {
      debugPrint('Failed to schedule background sync: $e');
    }
  }
}

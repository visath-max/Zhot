import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:zhot/services/app_update_service.dart';

/// Manages 100% local Android notifications for Zhot:
/// 1. Scheduled Screenshot Reminders (bills, flight tickets, exam timetables)
/// 2. Background App Update alerts (from https://thephylax.com/zhot/version.json)
/// 3. Silent Background Indexing progress indicator
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  static const String reminderChannelId = 'zhot_reminders';
  static const String updateChannelId = 'zhot_updates';
  static const String syncChannelId = 'zhot_sync';

  static const int _updateNotificationId = 90001;
  static const int _scanProgressNotificationId = 90002;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  void Function(String payload)? _onTapCallback;
  String? _pendingLaunchPayload;

  String? consumePendingLaunchPayload() {
    final p = _pendingLaunchPayload;
    _pendingLaunchPayload = null;
    return p;
  }

  Future<void> initialize({
    void Function(String payload)? onNotificationTap,
  }) async {
    if (onNotificationTap != null) {
      _onTapCallback = onNotificationTap;
    }
    if (_initialized) return;

    tz_data.initializeTimeZones();

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: androidSettings);

    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload != null && payload.isNotEmpty) {
          _onTapCallback?.call(payload);
        }
      },
    );

    final launchDetails = await _plugin.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp == true) {
      final payload = launchDetails?.notificationResponse?.payload;
      if (payload != null && payload.isNotEmpty) {
        _pendingLaunchPayload = payload;
      }
    }

    _initialized = true;
  }

  /// Requests Android 13+ notification permission gracefully.
  Future<bool> requestPermission() async {
    if (!Platform.isAndroid) return true;
    await initialize();
    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final granted = await androidImpl?.requestNotificationsPermission();
    return granted ?? true;
  }

  /// Schedules a local reminder for a specific screenshot.
  Future<void> scheduleScreenshotReminder({
    required int reminderId,
    required String assetId,
    required DateTime scheduledAt,
    required String note,
  }) async {
    await initialize();
    await requestPermission();

    final title = note.trim().isNotEmpty ? note.trim() : 'Screenshot Reminder';
    const body = 'Tap to open this saved screenshot in Zhot.';

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        reminderChannelId,
        'Screenshot Reminders',
        channelDescription: 'Reminders you set on saved screenshots',
        importance: Importance.high,
        priority: Priority.high,
      ),
    );

    final scheduledTz = tz.TZDateTime.from(scheduledAt, tz.local);

    try {
      await _plugin.zonedSchedule(
        id: reminderId,
        title: title,
        body: body,
        scheduledDate: scheduledTz,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: 'reminder:$assetId',
      );
    } catch (e) {
      debugPrint('Failed to schedule reminder notification: $e');
    }
  }

  Future<void> cancelReminder(int reminderId) async {
    await initialize();
    await _plugin.cancel(id: reminderId);
  }

  /// Displays a clean notification when a newer Zhot release is detected in background.
  Future<void> showUpdateAvailableNotification(AppUpdateRelease release) async {
    await initialize();

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        updateChannelId,
        'Zhot App Updates',
        channelDescription: 'Notifies when a new Zhot release is available',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
    );

    await _plugin.show(
      id: _updateNotificationId,
      title: 'Zhot v${release.version} is available',
      body: 'Tap to download and install the latest update from ThePhylax.',
      notificationDetails: details,
      payload: 'update',
    );
  }

  /// Displays a low-priority silent progress notification during background indexing.
  Future<void> showBackgroundScanProgress({
    required int processed,
    required int total,
  }) async {
    await initialize();

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        syncChannelId,
        'Background Indexing',
        channelDescription: 'Silent progress while indexing screenshots offline',
        importance: Importance.low,
        priority: Priority.low,
        onlyAlertOnce: true,
        ongoing: true,
        showProgress: total > 0,
        maxProgress: total,
        progress: processed,
      ),
    );

    await _plugin.show(
      id: _scanProgressNotificationId,
      title: 'Zhot • Indexing offline',
      body: total > 0
          ? 'Processed $processed of $total screenshots'
          : 'Scanning for new screenshots...',
      notificationDetails: details,
    );
  }

  Future<void> dismissBackgroundScanProgress() async {
    await initialize();
    await _plugin.cancel(id: _scanProgressNotificationId);
  }
}

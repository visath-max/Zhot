import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

@immutable
class AppUpdateRelease {
  const AppUpdateRelease({
    required this.version,
    required this.buildNumber,
    required this.apkUrl,
    required this.changelog,
    this.forceUpdate = false,
  });

  final String version;
  final int buildNumber;
  final String apkUrl;
  final String changelog;
  final bool forceUpdate;

  factory AppUpdateRelease.fromJson(Map<String, dynamic> json) {
    return AppUpdateRelease(
      version: (json['version'] as String? ?? '').trim(),
      buildNumber: (json['buildNumber'] as num?)?.toInt() ?? 0,
      apkUrl: (json['apkUrl'] as String? ?? '').trim(),
      changelog: (json['changelog'] as String? ?? '').trim(),
      forceUpdate: json['forceUpdate'] as bool? ?? false,
    );
  }
}

enum UpdateCheckStatus {
  upToDate,
  updateAvailable,
  offlineOrUnavailable,
}

@immutable
class UpdateCheckResult {
  const UpdateCheckResult({
    required this.status,
    this.release,
    this.message,
  });

  final UpdateCheckStatus status;
  final AppUpdateRelease? release;
  final String? message;
}

/// Zero-server-cost in-app updater backed by a static JSON manifest hosted on
/// https://thephylax.com/zhot/version.json.
/// Strictly opt-in / user-facing: never sends device data or screenshots.
class AppUpdateService {
  const AppUpdateService({
    this.manifestUrl = defaultManifestUrl,
  });

  static const String defaultManifestUrl =
      'https://thephylax.com/zhot/version.json';

  final String manifestUrl;

  /// Normalizes Flutter's `--split-per-abi` versionCode offset
  /// (e.g. 1002 / 2002 / 4002 -> 2) while leaving standard build numbers intact.
  static int normalizeBuildNumber(int rawBuildNumber) {
    if (rawBuildNumber >= 1000) {
      final normalized = rawBuildNumber % 1000;
      if (normalized > 0) return normalized;
    }
    return rawBuildNumber;
  }

  /// Compares two semantic version strings like "1.2.0" vs "1.1.0".
  static int compareSemanticVersions(String a, String b) {
    final partsA = a.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    final partsB = b.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    final maxLen = partsA.length > partsB.length ? partsA.length : partsB.length;
    for (int i = 0; i < maxLen; i++) {
      final va = i < partsA.length ? partsA[i] : 0;
      final vb = i < partsB.length ? partsB[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }

  /// Pure helper for unit testing version comparison.
  static bool isNewerRelease({
    required int currentBuildNumber,
    required AppUpdateRelease remote,
    String? currentVersion,
  }) {
    if (remote.version.isEmpty || !remote.apkUrl.startsWith('https://')) {
      return false;
    }
    final localBuild = normalizeBuildNumber(currentBuildNumber);
    final remoteBuild = normalizeBuildNumber(remote.buildNumber);
    if (remoteBuild > localBuild) return true;
    if (currentVersion != null && currentVersion.trim().isNotEmpty) {
      return compareSemanticVersions(remote.version, currentVersion) > 0;
    }
    return false;
  }

  /// Parses manifest JSON safely into an [AppUpdateRelease].
  static AppUpdateRelease? parseManifest(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) return null;
      final release = AppUpdateRelease.fromJson(decoded);
      if (release.version.isEmpty || release.buildNumber <= 0) return null;
      return release;
    } catch (_) {
      return null;
    }
  }

  Future<UpdateCheckResult> checkForUpdate({
    required int currentBuildNumber,
    String? currentVersion,
    http.Client? client,
  }) async {
    final httpClient = client ?? http.Client();
    try {
      final response = await httpClient
          .get(Uri.parse(manifestUrl))
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        return const UpdateCheckResult(
          status: UpdateCheckStatus.offlineOrUnavailable,
          message: 'No published update manifest found yet on thephylax.com.',
        );
      }

      final release = parseManifest(response.body);
      if (release == null) {
        return const UpdateCheckResult(
          status: UpdateCheckStatus.offlineOrUnavailable,
          message: 'Update manifest format is invalid.',
        );
      }

      if (isNewerRelease(
        currentBuildNumber: currentBuildNumber,
        currentVersion: currentVersion,
        remote: release,
      )) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.updateAvailable,
          release: release,
        );
      }

      return UpdateCheckResult(
        status: UpdateCheckStatus.upToDate,
        release: release,
        message: 'You are on the latest version of Zhot.',
      );
    } catch (e) {
      debugPrint('Update check failed: $e');
      return const UpdateCheckResult(
        status: UpdateCheckStatus.offlineOrUnavailable,
        message: 'Could not reach thephylax.com. Check your internet connection.',
      );
    } finally {
      if (client == null) {
        httpClient.close();
      }
    }
  }

  /// Streams the new APK to temporary cache with progress [0.0..1.0] and opens
  /// Android's native package installer.
  Future<String?> downloadAndInstall({
    required AppUpdateRelease release,
    required void Function(double progress) onProgress,
  }) async {
    final client = http.Client();
    try {
      final request = http.Request('GET', Uri.parse(release.apkUrl));
      final response = await client.send(request);
      if (response.statusCode != 200) {
        return 'Download failed (HTTP ${response.statusCode}).';
      }

      final tempDir = await getTemporaryDirectory();
      final apkPath = p.join(
        tempDir.path,
        'zhot_update_${release.version}_${release.buildNumber}.apk',
      );
      final file = File(apkPath);
      final sink = file.openWrite();

      final totalBytes = response.contentLength ?? 0;
      int received = 0;

      try {
        await for (final chunk in response.stream) {
          sink.add(chunk);
          received += chunk.length;
          if (totalBytes > 0) {
            onProgress((received / totalBytes).clamp(0.0, 1.0));
          }
        }
      } finally {
        await sink.flush();
        await sink.close();
      }

      onProgress(1.0);
      final openResult = await OpenFilex.open(
        apkPath,
        type: 'application/vnd.android.package-archive',
      );
      if (openResult.type != ResultType.done) {
        return openResult.message.isNotEmpty
            ? openResult.message
            : 'Could not launch Android installer.';
      }
      return null;
    } catch (e) {
      debugPrint('APK update download error: $e');
      return 'Download interrupted. Please try again.';
    } finally {
      client.close();
    }
  }
}

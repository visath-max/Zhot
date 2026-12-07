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

/// Zero-server-cost in-app updater backed by https://thephylax.com/zhot/version.json.
///
/// Smart download & install resilience:
/// - Persists completed APKs in app support storage so if the user cancels the
///   Android installer (or grants "Install unknown apps" permission), tapping
///   Install opens the already-downloaded APK instantly (0s, zero re-download).
/// - Uses `.part` temp files + HTTP `Range` headers so interrupted downloads
///   resume cleanly instead of restarting from 0%.
/// - Automatically cleans up older cached APKs once a newer version is installed.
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

  Future<Directory> _updatesDir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'zhot_updates'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> _apkFileFor(AppUpdateRelease release) async {
    final dir = await _updatesDir();
    final safeVer = release.version.replaceAll(RegExp(r'[^0-9A-Za-z._\-]'), '_');
    return File(p.join(dir.path, 'zhot_${safeVer}_b${release.buildNumber}.apk'));
  }

  Future<File> _partFileFor(AppUpdateRelease release) async {
    final apk = await _apkFileFor(release);
    return File('${apk.path}.part');
  }

  /// Returns the cached completed APK file if already downloaded on device.
  Future<File?> getDownloadedApk(AppUpdateRelease release) async {
    try {
      final file = await _apkFileFor(release);
      if (await file.exists() && await file.length() > 1024 * 1024) {
        return file;
      }
    } catch (_) {}
    return null;
  }

  /// Deletes stale cached update APKs once the current build is equal/newer.
  Future<void> cleanupObsoleteCachedApks({
    required int currentBuildNumber,
  }) async {
    try {
      final dir = await _updatesDir();
      final localBuild = normalizeBuildNumber(currentBuildNumber);
      final buildRegex = RegExp(r'_b(\d+)\.apk(?:\.part)?$');
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final match = buildRegex.firstMatch(p.basename(entity.path));
        if (match != null) {
          final fileBuild = int.tryParse(match.group(1)!) ?? 0;
          if (fileBuild <= localBuild) {
            await entity.delete().catchError((_) => entity);
          }
        }
      }
    } catch (_) {}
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

      // Already up to date -> clean up any leftover cached update APKs
      await cleanupObsoleteCachedApks(currentBuildNumber: currentBuildNumber);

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

  /// Launches Android's native installer on an already-downloaded APK immediately.
  Future<String?> installApkFile(File apkFile) async {
    if (!await apkFile.exists()) {
      return 'Downloaded installer file not found. Please retry.';
    }
    final openResult = await OpenFilex.open(
      apkFile.path,
      type: 'application/vnd.android.package-archive',
    );
    if (openResult.type != ResultType.done) {
      return openResult.message.isNotEmpty
          ? openResult.message
          : 'Could not launch Android installer.';
    }
    return null;
  }

  /// Downloads the APK (reusing any already-completed file, or resuming partial
  /// `.part` bytes via HTTP Range) and opens Android's native installer.
  Future<String?> downloadAndInstall({
    required AppUpdateRelease release,
    required void Function(double progress) onProgress,
    bool forceFreshDownload = false,
  }) async {
    // 1. Instant install if already downloaded completely!
    if (!forceFreshDownload) {
      final cached = await getDownloadedApk(release);
      if (cached != null) {
        onProgress(1.0);
        return installApkFile(cached);
      }
    } else {
      final existingApk = await _apkFileFor(release);
      if (await existingApk.exists()) await existingApk.delete();
      final existingPart = await _partFileFor(release);
      if (await existingPart.exists()) await existingPart.delete();
    }

    final client = http.Client();
    try {
      final finalApkFile = await _apkFileFor(release);
      final partFile = await _partFileFor(release);

      int existingBytes = 0;
      if (await partFile.exists()) {
        existingBytes = await partFile.length();
      }

      final request = http.Request('GET', Uri.parse(release.apkUrl));
      if (existingBytes > 0) {
        request.headers['Range'] = 'bytes=$existingBytes-';
      }

      final response = await client.send(request);
      final isPartialResume = response.statusCode == 206 && existingBytes > 0;

      if (response.statusCode != 200 && !isPartialResume) {
        if (response.statusCode == 416 && await partFile.exists()) {
          await partFile.delete();
        }
        return 'Download failed (HTTP ${response.statusCode}).';
      }

      final int remainingLength = response.contentLength ?? 0;
      final int totalBytes =
          isPartialResume ? existingBytes + remainingLength : remainingLength;

      int received = isPartialResume ? existingBytes : 0;
      if (totalBytes > 0 && received > 0) {
        onProgress((received / totalBytes).clamp(0.0, 0.99));
      }

      final sink = partFile.openWrite(
        mode: isPartialResume ? FileMode.append : FileMode.write,
      );

      try {
        await for (final chunk in response.stream) {
          sink.add(chunk);
          received += chunk.length;
          if (totalBytes > 0) {
            onProgress((received / totalBytes).clamp(0.0, 0.99));
          }
        }
      } finally {
        await sink.flush();
        await sink.close();
      }

      // Atomically promote completed .part file to final .apk
      if (await finalApkFile.exists()) {
        await finalApkFile.delete();
      }
      await partFile.rename(finalApkFile.path);

      onProgress(1.0);
      return await installApkFile(finalApkFile);
    } catch (e) {
      debugPrint('APK update download error: $e');
      return 'Download paused. Tap Resume Update to continue from where it stopped.';
    } finally {
      client.close();
    }
  }
}

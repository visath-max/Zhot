import 'package:flutter_test/flutter_test.dart';
import 'package:zhot/services/app_update_service.dart';

void main() {
  group('AppUpdateService', () {
    test('parses valid ThePhylax version.json manifest', () {
      const jsonStr = '''
      {
        "version": "1.2.0",
        "buildNumber": 3,
        "apkUrl": "https://thephylax.com/zhot/Zhot-v1.2.0.apk",
        "changelog": "Faster OCR and refined parallax scroll.",
        "forceUpdate": false
      }
      ''';

      final release = AppUpdateService.parseManifest(jsonStr);
      expect(release, isNotNull);
      expect(release!.version, '1.2.0');
      expect(release.buildNumber, 3);
      expect(release.apkUrl, 'https://thephylax.com/zhot/Zhot-v1.2.0.apk');
      expect(release.forceUpdate, isFalse);
    });

    test('detects newer build and rejects same/older or non-HTTPS APK URL', () {
      const newer = AppUpdateRelease(
        version: '1.2.0',
        buildNumber: 3,
        apkUrl: 'https://thephylax.com/zhot/Zhot-v1.2.0.apk',
        changelog: 'New release',
      );
      const same = AppUpdateRelease(
        version: '1.1.0',
        buildNumber: 2,
        apkUrl: 'https://thephylax.com/zhot/Zhot-v1.1.0.apk',
        changelog: 'Current release',
      );
      const insecure = AppUpdateRelease(
        version: '1.3.0',
        buildNumber: 4,
        apkUrl: 'http://thephylax.com/zhot/Zhot-v1.3.0.apk',
        changelog: 'Insecure URL',
      );

      expect(
        AppUpdateService.isNewerRelease(currentBuildNumber: 2, remote: newer),
        isTrue,
      );
      expect(
        AppUpdateService.isNewerRelease(currentBuildNumber: 2, remote: same),
        isFalse,
      );
      expect(
        AppUpdateService.isNewerRelease(
          currentBuildNumber: 2,
          remote: insecure,
        ),
        isFalse,
      );
    });

    test('normalizes Flutter split-per-abi build numbers (e.g. 2002 -> 2)', () {
      expect(AppUpdateService.normalizeBuildNumber(2), 2);
      expect(AppUpdateService.normalizeBuildNumber(1002), 2);
      expect(AppUpdateService.normalizeBuildNumber(2002), 2);
      expect(AppUpdateService.normalizeBuildNumber(4002), 2);

      const nextRelease = AppUpdateRelease(
        version: '1.2.0',
        buildNumber: 3,
        apkUrl: 'https://thephylax.com/zhot/Zhot-v1.2.0.apk',
        changelog: 'Next version',
      );
      expect(
        AppUpdateService.isNewerRelease(
          currentBuildNumber: 2002,
          currentVersion: '1.1.0',
          remote: nextRelease,
        ),
        isTrue,
      );
    });

    test('returns null for malformed manifest JSON', () {
      expect(AppUpdateService.parseManifest('not json'), isNull);
      expect(AppUpdateService.parseManifest('{}'), isNull);
    });
  });
}

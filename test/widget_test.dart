import 'package:flutter_test/flutter_test.dart';
import 'package:zhot/core/utils/responsive.dart';

void main() {
  group('ZhotResponsive & formatBytes', () {
    test('computes responsive screenshot grid columns across breakpoints', () {
      expect(ZhotResponsive.screenshotGridColumns(360), 2);
      expect(ZhotResponsive.screenshotGridColumns(450), 3);
      expect(ZhotResponsive.screenshotGridColumns(760), 4);
      expect(ZhotResponsive.screenshotGridColumns(1100), 5);
    });

    test('formats byte sizes cleanly', () {
      expect(formatBytes(0), '0 B');
      expect(formatBytes(512), '512 B');
      expect(formatBytes(1024 * 88), '88.0 KB');
      expect(formatBytes(1024 * 1024 * 12), '12.0 MB');
    });
  });
}

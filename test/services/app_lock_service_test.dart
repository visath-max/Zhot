import 'package:flutter_test/flutter_test.dart';
import 'package:zhot/services/app_lock_service.dart';

void main() {
  group('AppLockService', () {
    test('validates 4-digit PIN format strictly', () {
      expect(AppLockService.isValidPinFormat('1234'), isTrue);
      expect(AppLockService.isValidPinFormat('0000'), isTrue);
      expect(AppLockService.isValidPinFormat('123'), isFalse);
      expect(AppLockService.isValidPinFormat('12345'), isFalse);
      expect(AppLockService.isValidPinFormat('12ab'), isFalse);
    });

    test('produces deterministic salted SHA-256 hash and differs per PIN', () {
      final h1 = AppLockService.hashPin('2580');
      final h2 = AppLockService.hashPin('2580');
      final h3 = AppLockService.hashPin('2581');

      expect(h1, h2);
      expect(h1, isNot(h3));
      expect(h1.length, 64);
      expect(h1.contains('2580'), isFalse);
    });
  });
}

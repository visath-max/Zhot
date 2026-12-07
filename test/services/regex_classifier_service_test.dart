import 'package:flutter_test/flutter_test.dart';
import 'package:zhot/data/models/extracted_entity.dart';
import 'package:zhot/data/models/screenshot_category.dart';
import 'package:zhot/services/regex_classifier_service.dart';

void main() {
  const classifier = RegexClassifierService();

  group('RegexClassifierService', () {
    test('classifies OTP screenshot and extracts 6-digit code', () {
      final result = classifier.classify(
        ocrText:
            'Your verification code is 482910. Do not share this OTP with anyone.',
      );

      expect(result.category, ScreenshotCategory.otps);
      expect(result.isOtp, isTrue);
      expect(
        result.entities.any(
          (e) => e.type == ActionEntityType.otp && e.value == '482910',
        ),
        isTrue,
      );
    });

    test('classifies payment receipt with LKR/Reference No and extracts ref',
        () {
      final result = classifier.classify(
        ocrText:
            'Transfer Successful\nAmount: LKR 14,500.00\nPaid to Sampath Bank\nReference No: CEFT99204188',
      );

      expect(result.category, ScreenshotCategory.payments);
      expect(result.isOtp, isFalse);
      expect(
        result.entities.any(
          (e) =>
              e.type == ActionEntityType.accountRef &&
              e.value == 'CEFT99204188',
        ),
        isTrue,
      );
    });

    test('classifies shopping/link screenshot and normalizes URL', () {
      final result = classifier.classify(
        ocrText:
            'Running Sneaker White\nPrice: Rs. 8,900 (20% OFF)\nAdd to Cart at shop.example.com/sneakers',
      );

      expect(result.category, ScreenshotCategory.links);
      expect(
        result.entities.any(
          (e) =>
              e.type == ActionEntityType.url &&
              e.value == 'https://shop.example.com/sneakers',
        ),
        isTrue,
      );
    });

    test('classifies Wi-Fi credentials and extracts password', () {
      final result = classifier.classify(
        ocrText: 'Office Wi-Fi\nSSID: Studio_5G\nPassword: ZhotSecure2026',
      );

      expect(result.category, ScreenshotCategory.contacts);
      expect(
        result.entities.any(
          (e) =>
              e.type == ActionEntityType.wifiPassword &&
              e.value == 'ZhotSecure2026',
        ),
        isTrue,
      );
    });

    test('classifies contact card and extracts phone + email without fake URL',
        () {
      final result = classifier.classify(
        ocrText: 'Nimal Perera\n+94 77 123 4567\nnimal@studio.lk',
      );

      expect(result.category, ScreenshotCategory.contacts);
      expect(
        result.entities.any((e) => e.type == ActionEntityType.phone),
        isTrue,
      );
      expect(
        result.entities.any(
          (e) =>
              e.type == ActionEntityType.email &&
              e.value == 'nimal@studio.lk',
        ),
        isTrue,
      );
      expect(
        result.entities.any((e) => e.type == ActionEntityType.url),
        isFalse,
      );
    });

    test('classifies high word-count study/notes screenshot', () {
      final result = classifier.classify(
        ocrText:
            'Chapter Four Binary Trees and Graph Traversal Algorithms Overview '
            'Depth first search explores each branch completely before backtracking '
            'while breadth first search visits every neighbor level by level using '
            'a queue structure for shortest unweighted path computation in memory.',
      );

      expect(result.category, ScreenshotCategory.notes);
    });

    test('classifies textless screenshot as visual', () {
      final result = classifier.classify(
        ocrText: '',
        visualLabels: const ['Sneaker', 'Footwear', 'Product'],
      );

      expect(result.category, ScreenshotCategory.visual);
      expect(result.entities, isEmpty);
    });
  });
}

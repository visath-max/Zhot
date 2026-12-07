import 'package:flutter_test/flutter_test.dart';
import 'package:zhot/data/models/screenshot_category.dart';
import 'package:zhot/services/study_note_detector.dart';

void main() {
  const detector = StudyNoteDetector();

  group('StudyNoteDetector', () {
    test('accepts whiteboard lecture photo with study label and text', () {
      expect(
        detector.isStudyBoardOrNote(
          ocrText: 'Normalization 1NF 2NF 3NF Primary Key Foreign Key',
          visualLabels: const ['Whiteboard', 'Text', 'Classroom'],
        ),
        isTrue,
      );
    });

    test('accepts dense projector slide / notebook page even without board label',
        () {
      expect(
        detector.isStudyBoardOrNote(
          ocrText:
              'TCP Three Way Handshake\n'
              'Client sends SYN packet to server port\n'
              'Server responds with SYN ACK segment\n'
              'Client replies with ACK to establish reliable connection',
          visualLabels: const ['Monitor', 'Font'],
        ),
        isTrue,
      );
    });

    test('rejects selfie and food photos', () {
      expect(
        detector.isStudyBoardOrNote(
          ocrText: '',
          visualLabels: const ['Selfie', 'Smile', 'Portrait'],
        ),
        isFalse,
      );

      expect(
        detector.isStudyBoardOrNote(
          ocrText: 'Menu',
          visualLabels: const ['Food', 'Dish', 'Meal'],
        ),
        isFalse,
      );
    });

    test('rejects camera photo of payment slip or OTP', () {
      expect(
        detector.isStudyBoardOrNote(
          ocrText: 'Transfer Successful LKR 5000 Reference No 9920182',
          visualLabels: const ['Paper', 'Document', 'Text'],
          detectedCategory: ScreenshotCategory.payments,
        ),
        isFalse,
      );

      expect(
        detector.isStudyBoardOrNote(
          ocrText: 'Your verification code is 448291',
          visualLabels: const ['Text', 'Screen'],
          detectedCategory: ScreenshotCategory.otps,
        ),
        isFalse,
      );
    });
  });
}

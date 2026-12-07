import 'package:flutter_test/flutter_test.dart';
import 'package:zhot/data/models/screenshot_category.dart';
import 'package:zhot/data/models/screenshot_record.dart';
import 'package:zhot/services/payment_summary_service.dart';

void main() {
  const service = PaymentSummaryService();

  ScreenshotRecord makePayment({
    required String id,
    required DateTime createdAt,
    required String ocrText,
  }) {
    final ms = createdAt.millisecondsSinceEpoch;
    return ScreenshotRecord(
      assetId: id,
      fileName: 'Slip_$id.png',
      createdAtMs: ms,
      modifiedAtMs: ms,
      fileSizeBytes: 100000,
      width: 1080,
      height: 2400,
      ocrText: ocrText,
      visualLabels: const ['Document'],
      category: ScreenshotCategory.payments,
      sha256Hash: 'hash_$id',
      isOtp: false,
      entities: const [],
      indexedAtMs: ms,
    );
  }

  group('PaymentSummaryService', () {
    test('extracts LKR, Rs., USD, and INR amounts accurately', () {
      expect(
        service.extractPrimaryAmount('Paid LKR 14,500.00 Ref 9920188'),
        (currency: 'LKR', amount: 14500.0),
      );
      expect(
        service.extractPrimaryAmount('Total: Rs. 2,350.50'),
        (currency: 'Rs.', amount: 2350.5),
      );
      expect(
        service.extractPrimaryAmount(r'Charged $49.99 USD'),
        (currency: 'USD', amount: 49.99),
      );
      expect(
        service.extractPrimaryAmount('UPI Paid ₹1,200 to Merchant'),
        (currency: 'INR', amount: 1200.0),
      );
    });

    test('sums only current-month payment slips grouped by currency', () {
      final dec = DateTime(2026, 12, 7);
      final nov = DateTime(2026, 11, 28);

      final summary = service.summarizeCurrentMonth(
        [
          makePayment(
            id: '1',
            createdAt: dec,
            ocrText: 'Transfer LKR 12,000.00 to Sampath Bank',
          ),
          makePayment(
            id: '2',
            createdAt: dec.subtract(const Duration(days: 2)),
            ocrText: 'Paid LKR 3,500.00 Electricity Bill',
          ),
          // Previous month -> excluded from December total
          makePayment(
            id: '3',
            createdAt: nov,
            ocrText: 'Transfer LKR 50,000.00 Rent',
          ),
        ],
        now: dec,
      );

      expect(summary.totalSlipsInMonth, 2);
      expect(summary.totals.length, 1);
      expect(summary.totals.first.currency, 'LKR');
      expect(summary.totals.first.totalAmount, 15500.0);
      expect(summary.totals.first.formattedTotal, 'LKR 15,500');
    });
  });
}

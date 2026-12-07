import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:zhot/data/models/screenshot_category.dart';
import 'package:zhot/data/models/screenshot_record.dart';

@immutable
class CurrencyMonthTotal {
  const CurrencyMonthTotal({
    required this.currency,
    required this.totalAmount,
    required this.slipCount,
  });

  final String currency;
  final double totalAmount;
  final int slipCount;

  String get formattedTotal {
    final hasDecimals = (totalAmount - totalAmount.truncateToDouble()).abs() > 0.005;
    final fmt = hasDecimals
        ? NumberFormat('#,##0.00')
        : NumberFormat('#,##0');
    return '$currency ${fmt.format(totalAmount)}';
  }
}

@immutable
class MonthlyPaymentSummary {
  const MonthlyPaymentSummary({
    required this.monthLabel,
    required this.totals,
    required this.totalSlipsInMonth,
  });

  final String monthLabel;
  final List<CurrencyMonthTotal> totals;
  final int totalSlipsInMonth;

  static const empty = MonthlyPaymentSummary(
    monthLabel: '',
    totals: [],
    totalSlipsInMonth: 0,
  );

  bool get hasTotals => totals.isNotEmpty;
}

/// Deterministic offline parser that extracts monetary amounts (LKR, Rs., INR,
/// USD, EUR) from Payments bucket OCR text and computes current-month totals.
class PaymentSummaryService {
  const PaymentSummaryService();

  static final RegExp _currencyBeforeAmount = RegExp(
    r'\b(LKR|Rs\.?|INR|USD|EUR|GBP)\s*[:\-]?\s*([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)\b',
    caseSensitive: false,
  );

  static final RegExp _symbolBeforeAmount = RegExp(
    r'([₹$€£])\s*([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)',
  );

  static final RegExp _amountBeforeCurrency = RegExp(
    r'\b([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)\s*(LKR|Rs\.?|INR|USD|EUR|GBP)\b',
    caseSensitive: false,
  );

  /// Extracts the primary transaction `(currency, amount)` from a payment slip's OCR text.
  /// When multiple amounts exist (e.g. fee + total), picks the largest valid transaction amount.
  ({String currency, double amount})? extractPrimaryAmount(String ocrText) {
    if (ocrText.trim().isEmpty) return null;

    ({String currency, double amount})? best;

    void consider(String rawCurrency, String rawNumber) {
      final parsed = double.tryParse(rawNumber.replaceAll(',', ''));
      if (parsed == null || parsed <= 0 || parsed > 100000000) return;
      final currency = _normalizeCurrency(rawCurrency);
      if (best == null || parsed > best!.amount) {
        best = (currency: currency, amount: parsed);
      }
    }

    for (final m in _currencyBeforeAmount.allMatches(ocrText)) {
      consider(m.group(1)!, m.group(2)!);
    }
    for (final m in _symbolBeforeAmount.allMatches(ocrText)) {
      consider(m.group(1)!, m.group(2)!);
    }
    for (final m in _amountBeforeCurrency.allMatches(ocrText)) {
      consider(m.group(2)!, m.group(1)!);
    }

    return best;
  }

  /// Summarizes all Payments screenshots taken during the current calendar month.
  MonthlyPaymentSummary summarizeCurrentMonth(
    List<ScreenshotRecord> records, {
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    final monthLabel = DateFormat('MMMM yyyy').format(ref);

    final totalsByCurrency = <String, double>{};
    final countsByCurrency = <String, int>{};
    int monthSlipCount = 0;

    for (final r in records) {
      if (r.category != ScreenshotCategory.payments) continue;
      final created = r.createdAt;
      if (created.year != ref.year || created.month != ref.month) continue;

      monthSlipCount++;
      final extracted = extractPrimaryAmount(r.ocrText);
      if (extracted != null) {
        totalsByCurrency[extracted.currency] =
            (totalsByCurrency[extracted.currency] ?? 0) + extracted.amount;
        countsByCurrency[extracted.currency] =
            (countsByCurrency[extracted.currency] ?? 0) + 1;
      }
    }

    final totals = totalsByCurrency.entries
        .map(
          (e) => CurrencyMonthTotal(
            currency: e.key,
            totalAmount: e.value,
            slipCount: countsByCurrency[e.key] ?? 0,
          ),
        )
        .toList()
      ..sort((a, b) => b.slipCount.compareTo(a.slipCount));

    return MonthlyPaymentSummary(
      monthLabel: monthLabel,
      totals: totals,
      totalSlipsInMonth: monthSlipCount,
    );
  }

  String _normalizeCurrency(String raw) {
    final upper = raw.trim().toUpperCase().replaceAll('.', '');
    switch (upper) {
      case 'RS':
        return 'Rs.';
      case '₹':
        return 'INR';
      case r'$':
        return 'USD';
      case '€':
        return 'EUR';
      case '£':
        return 'GBP';
      default:
        return upper;
    }
  }
}

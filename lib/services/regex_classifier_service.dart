import 'package:flutter/foundation.dart';
import 'package:zhot/data/models/extracted_entity.dart';
import 'package:zhot/data/models/screenshot_category.dart';

@immutable
class ClassificationResult {
  const ClassificationResult({
    required this.category,
    required this.isOtp,
    required this.entities,
  });

  final ScreenshotCategory category;
  final bool isOtp;
  final List<ExtractedEntity> entities;
}

/// Zero-AI deterministic Regex engine that classifies screenshots into
/// clean buckets and extracts one-tap actionable entities (OTP, URL, Phone,
/// Email, Bank Reference/Account, Wi-Fi Password).
class RegexClassifierService {
  const RegexClassifierService();

  // --- Keyword patterns ---
  static final RegExp _otpKeywordRegex = RegExp(
    r'\b(otp|one[\s-]?time\s*password|verification\s*code|security\s*code|passcode|auth\s*code|login\s*code|2fa|do\s*not\s*share\s*this\s*code|verify\s*your|confirmation\s*code)\b',
    caseSensitive: false,
  );

  static final RegExp _otpCodeNearKeywordRegex = RegExp(
    r'(?:otp|code|pin|passcode|token)[\s:\-#is]*([0-9]{4,8})\b|\b([0-9]{4,8})\s*(?:is\s*your|as\s*your)?\s*(?:otp|verification|security|login)\b',
    caseSensitive: false,
  );

  static final RegExp _standaloneCodeRegex = RegExp(
    r'(?<!\d)(\d{4,6})(?!\d)',
  );

  static final RegExp _paymentKeywordRegex = RegExp(
    r'\b(lkr|rs\.?|inr|usd|eur|gbp|paid|payment|transfer|transferred|receipt|transaction|reference\s*no\.?|ref\s*no\.?|ref\s*#|utr|upi|bank|account\s*no\.?|invoice|total\s*amount|debited|credited|ceft|slip|beneficiary)\b|[₹$€£]\s*\d',
    caseSensitive: false,
  );

  static final RegExp _shoppingLinkKeywordRegex = RegExp(
    r'\b(add\s*to\s*cart|buy\s*now|checkout|wishlist|free\s*shipping|in\s*stock|price|discount|promo\s*code|coupon|%\s*off|order\s*summary|shop\s*now)\b',
    caseSensitive: false,
  );

  static final RegExp _wifiKeywordRegex = RegExp(
    r'\b(wi[\s-]?fi|ssid|network\s*name|wpa2|wpa3|router\s*password|hotspot\s*password)\b',
    caseSensitive: false,
  );

  static final RegExp _wifiPasswordExtractRegex = RegExp(
    r'(?:password|pass|pwd|key)\s*[:=\-]\s*([^\s\n]{6,32})',
    caseSensitive: false,
  );

  static final RegExp _urlRegex = RegExp(
    r'(?:https?:\/\/|www\.)[^\s<>"{}|\\^`\[\]]+|\b[a-zA-Z0-9-]+(?:\.[a-zA-Z0-9-]+)*\.(?:com|org|net|io|app|dev|co|lk|in|edu|gov|ai|shop|store)(?:\/[^\s<>"{}|\\^`\[\]]*)?\b',
    caseSensitive: false,
  );

  static final RegExp _emailRegex = RegExp(
    r'\b[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}\b',
  );

  static final RegExp _phoneRegex = RegExp(
    r'(?:\+\d{1,3}[\s\-]?)?(?:\(?\d{2,4}\)?[\s\-]?)\d{3,4}[\s\-]?\d{3,4}',
  );

  static final RegExp _accountOrRefRegex = RegExp(
    r'(?:ref(?:erence)?\s*(?:no\.?|id|#)?|utr|txn\s*id|transaction\s*id|a\/c\s*(?:no\.?)?|account\s*(?:no\.?|number)?)\s*[:=\-#]?\s*([A-Z0-9\-]{6,24})',
    caseSensitive: false,
  );

  static final RegExp _wordCountRegex = RegExp(r'[A-Za-z0-9]{2,}');

  ClassificationResult classify({
    required String ocrText,
    List<String> visualLabels = const [],
  }) {
    final text = ocrText.trim();
    final entities = extractEntities(text);

    if (text.isEmpty) {
      return const ClassificationResult(
        category: ScreenshotCategory.visual,
        isOtp: false,
        entities: [],
      );
    }

    final hasOtpKeyword = _otpKeywordRegex.hasMatch(text);
    final hasOtpEntity = entities.any((e) => e.type == ActionEntityType.otp);
    final isOtp = hasOtpKeyword && hasOtpEntity;

    final paymentMatches = _paymentKeywordRegex.allMatches(text).length;
    final hasAccountRef =
        entities.any((e) => e.type == ActionEntityType.accountRef);
    final hasUrl = entities.any((e) => e.type == ActionEntityType.url);
    final hasShoppingCue = _shoppingLinkKeywordRegex.hasMatch(text);
    final hasWifiCue = _wifiKeywordRegex.hasMatch(text);
    final hasPhone = entities.any((e) => e.type == ActionEntityType.phone);
    final hasEmail = entities.any((e) => e.type == ActionEntityType.email);
    final wordCount = _wordCountRegex.allMatches(text).length;

    // 1. OTPs & Verification Codes (highest priority so auto-cleaner catches them)
    if (isOtp && paymentMatches < 2) {
      return ClassificationResult(
        category: ScreenshotCategory.otps,
        isOtp: true,
        entities: entities,
      );
    }

    // 2. Payments & Slips
    if (paymentMatches >= 2 || (paymentMatches >= 1 && hasAccountRef)) {
      return ClassificationResult(
        category: ScreenshotCategory.payments,
        isOtp: isOtp,
        entities: entities,
      );
    }

    // Fallback OTP when paired with payment mention (e.g. bank 3DS OTP)
    if (isOtp) {
      return ClassificationResult(
        category: ScreenshotCategory.otps,
        isOtp: true,
        entities: entities,
      );
    }

    // 3. Contacts & Wi-Fi
    if (hasWifiCue ||
        ((hasPhone || hasEmail) && wordCount <= 45 && !hasShoppingCue)) {
      return ClassificationResult(
        category: ScreenshotCategory.contacts,
        isOtp: false,
        entities: entities,
      );
    }

    // 4. Links & Shopping
    if (hasUrl || hasShoppingCue) {
      return ClassificationResult(
        category: ScreenshotCategory.links,
        isOtp: false,
        entities: entities,
      );
    }

    // 5. Study / Notes (dense text content: slides, articles, code, PDFs)
    if (wordCount >= 30 || text.split('\n').length >= 7) {
      return ClassificationResult(
        category: ScreenshotCategory.notes,
        isOtp: false,
        entities: entities,
      );
    }

    // 6. Visual / General fallback
    return ClassificationResult(
      category: ScreenshotCategory.visual,
      isOtp: false,
      entities: entities,
    );
  }

  List<ExtractedEntity> extractEntities(String text) {
    if (text.trim().isEmpty) return const [];

    final results = <ExtractedEntity>[];
    final seen = <String>{};

    void addUnique(ExtractedEntity entity) {
      final key = '${entity.type.id}:${entity.value.toLowerCase()}';
      if (seen.add(key)) {
        results.add(entity);
      }
    }

    // 1. OTP codes (only extract if OTP context exists to avoid random numbers)
    if (_otpKeywordRegex.hasMatch(text)) {
      final nearMatch = _otpCodeNearKeywordRegex.firstMatch(text);
      final code = nearMatch?.group(1) ?? nearMatch?.group(2);
      if (code != null && code.isNotEmpty) {
        addUnique(
          ExtractedEntity(
            type: ActionEntityType.otp,
            value: code,
            displayLabel: 'Copy OTP $code',
          ),
        );
      } else {
        // Look for standalone 4-6 digit code when OTP keywords are clearly present
        for (final match in _standaloneCodeRegex.allMatches(text)) {
          final candidate = match.group(1)!;
          final asYear = int.tryParse(candidate);
          if (asYear != null && asYear >= 1990 && asYear <= 2035) continue;
          addUnique(
            ExtractedEntity(
              type: ActionEntityType.otp,
              value: candidate,
              displayLabel: 'Copy OTP $candidate',
            ),
          );
          break;
        }
      }
    }

    // 2. Wi-Fi password
    if (_wifiKeywordRegex.hasMatch(text)) {
      final wifiPass = _wifiPasswordExtractRegex.firstMatch(text)?.group(1);
      if (wifiPass != null && wifiPass.isNotEmpty) {
        addUnique(
          ExtractedEntity(
            type: ActionEntityType.wifiPassword,
            value: wifiPass,
            displayLabel: 'Copy Wi-Fi Pass',
          ),
        );
      }
    }

    // 3. Bank Account / Reference Numbers
    for (final match in _accountOrRefRegex.allMatches(text)) {
      final value = match.group(1)?.trim();
      if (value != null && value.length >= 6 && RegExp(r'\d').hasMatch(value)) {
        addUnique(
          ExtractedEntity(
            type: ActionEntityType.accountRef,
            value: value,
            displayLabel: 'Copy Ref $value',
          ),
        );
        if (results.where((e) => e.type == ActionEntityType.accountRef).length >=
            2) {
          break;
        }
      }
    }

    // 4. Emails (extract before URLs so email domains aren't misread as URLs)
    final emailValues = <String>{};
    for (final match in _emailRegex.allMatches(text)) {
      final email = match.group(0)!.trim();
      emailValues.add(email.toLowerCase());
      addUnique(
        ExtractedEntity(
          type: ActionEntityType.email,
          value: email,
          displayLabel: 'Copy Email',
        ),
      );
      if (emailValues.length >= 2) break;
    }

    // 5. URLs
    int urlCount = 0;
    for (final match in _urlRegex.allMatches(text)) {
      var rawUrl = match.group(0)!.trim();
      // Trim trailing punctuation commonly attached in screenshots
      rawUrl = rawUrl.replaceAll(RegExp(r'[.,;:!?)]+$'), '');
      if (rawUrl.isEmpty) continue;
      // Skip if this token is actually part of an already-extracted email
      final isPartOfEmail = emailValues.any((email) => email.contains(rawUrl.toLowerCase()));
      if (isPartOfEmail) continue;

      final normalized = rawUrl.startsWith(RegExp(r'https?:\/\/', caseSensitive: false))
          ? rawUrl
          : 'https://$rawUrl';
      final host = Uri.tryParse(normalized)?.host ?? rawUrl;
      addUnique(
        ExtractedEntity(
          type: ActionEntityType.url,
          value: normalized,
          displayLabel: 'Open $host',
        ),
      );
      urlCount++;
      if (urlCount >= 2) break;
    }

    // 6. Phone Numbers (strict digit-length guard: 9–14 digits)
    int phoneCount = 0;
    for (final match in _phoneRegex.allMatches(text)) {
      final raw = match.group(0)!.trim();
      final digits = raw.replaceAll(RegExp(r'\D'), '');
      if (digits.length < 9 || digits.length > 14) continue;
      // Avoid mistaking bank references already extracted for phone numbers
      final matchesRef = results.any(
        (e) =>
            e.type == ActionEntityType.accountRef &&
            e.value.replaceAll(RegExp(r'\D'), '') == digits,
      );
      if (matchesRef) continue;
      addUnique(
        ExtractedEntity(
          type: ActionEntityType.phone,
          value: raw,
          displayLabel: raw,
        ),
      );
      phoneCount++;
      if (phoneCount >= 2) break;
    }

    return results;
  }
}

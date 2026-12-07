import 'dart:math' as math;

import 'package:zhot/data/models/screenshot_record.dart';
import 'package:zhot/data/models/study_pack.dart';

/// 100% offline extractive Short Notes engine for Zhot Study Packs.
/// Merges OCR across multiple whiteboard / slide / notebook photos, deduplicates
/// overlapping lines, extracts definitions & formulas, ranks key revision
/// bullet points via TF-IDF term frequency, and identifies key vocabulary terms.
class ShortNotesService {
  const ShortNotesService();

  static const Set<String> _stopWords = {
    'the', 'and', 'for', 'that', 'with', 'this', 'from', 'are', 'was', 'were',
    'have', 'has', 'had', 'not', 'but', 'you', 'your', 'can', 'will', 'all',
    'any', 'one', 'two', 'our', 'out', 'use', 'used', 'using', 'into', 'also',
    'than', 'then', 'when', 'where', 'which', 'what', 'who', 'why', 'how',
    'each', 'other', 'some', 'such', 'only', 'very', 'more', 'most', 'there',
    'their', 'they', 'them', 'these', 'those', 'been', 'being', 'about',
    'between', 'through', 'during', 'before', 'after', 'above', 'below',
    'under', 'over', 'again', 'further', 'once', 'here', 'both', 'few',
    'same', 'should', 'could', 'would', 'may', 'might', 'must', 'does', 'did',
    'its', 'it', 'is', 'in', 'on', 'of', 'to', 'at', 'by', 'as', 'an', 'be',
    'or', 'if', 'no', 'so', 'up', 'we', 'he', 'she', 'his', 'her',
  };

  static final RegExp _definitionPattern = RegExp(
    r'(\b(is defined as|refers to|means|defined as|formula|theorem|law|equation|rule)\b|^[A-Za-z0-9][A-Za-z0-9\s\-]{1,32}\s*[:=]\s*.{6,}|->|=>)',
    caseSensitive: false,
  );

  static final RegExp _formulaPattern = RegExp(
    r'[A-Za-z0-9\)]\s*=\s*[A-Za-z0-9\(\[\+\-\*\/\^]{2,}',
  );

  static final RegExp _wordTokenRegex = RegExp(r'[A-Za-z][A-Za-z0-9\-]{2,}');

  ShortNotesSummary generateFromRecords(List<ScreenshotRecord> records) {
    final texts = records
        .map((r) => r.ocrText)
        .where((t) => t.trim().isNotEmpty)
        .toList(growable: false);
    return generateFromTexts(texts);
  }

  ShortNotesSummary generateFromTexts(List<String> rawTexts) {
    if (rawTexts.isEmpty) return ShortNotesSummary.empty;

    // 1. Clean & deduplicate lines across overlapping board/slide photos
    final uniqueLines = <String>[];
    final seenNormalized = <String>{};

    for (final raw in rawTexts) {
      for (final rawLine in raw.split('\n')) {
        final cleaned = _cleanLine(rawLine);
        if (cleaned.length < 6) continue;
        final normalized = cleaned.toLowerCase().replaceAll(RegExp(r'\W+'), '');
        if (normalized.length < 4) continue;
        if (seenNormalized.add(normalized)) {
          uniqueLines.add(cleaned);
        }
      }
    }

    if (uniqueLines.isEmpty) return ShortNotesSummary.empty;

    // 2. Build term frequencies across all cleaned lines
    final termFreq = <String, int>{};
    final originalCasing = <String, String>{};
    int totalWords = 0;

    for (final line in uniqueLines) {
      for (final match in _wordTokenRegex.allMatches(line)) {
        final rawWord = match.group(0)!;
        final lower = rawWord.toLowerCase();
        totalWords++;
        if (_stopWords.contains(lower) || lower.length < 3) continue;
        termFreq[lower] = (termFreq[lower] ?? 0) + 1;
        // Prefer capitalized/uppercase representation for key term display
        final existing = originalCasing[lower];
        if (existing == null ||
            (rawWord[0].toUpperCase() == rawWord[0] &&
                existing[0].toUpperCase() != existing[0])) {
          originalCasing[lower] = rawWord;
        }
      }
    }

    // 3. Extract Definitions & Formulas (up to 6 concise items)
    final definitions = <String>[];
    final usedInDefinitions = <String>{};
    for (final line in uniqueLines) {
      if (line.length > 180) continue;
      if (_definitionPattern.hasMatch(line) || _formulaPattern.hasMatch(line)) {
        definitions.add(line);
        usedInDefinitions.add(line);
        if (definitions.length >= 6) break;
      }
    }

    // 4. Score remaining lines for top Revision Bullet Points
    final scored = <({String line, double score, int index})>[];
    for (int i = 0; i < uniqueLines.length; i++) {
      final line = uniqueLines[i];
      if (usedInDefinitions.contains(line)) continue;
      final words = _wordTokenRegex
          .allMatches(line)
          .map((m) => m.group(0)!.toLowerCase())
          .where((w) => !_stopWords.contains(w))
          .toList(growable: false);
      if (words.length < 3) continue;

      double score = 0;
      for (final w in words) {
        score += 1.0 + math.log(1 + (termFreq[w] ?? 1));
      }
      // Normalize gently by length so concise high-signal sentences win
      score = score / math.pow(words.length, 0.45);
      // Slight bonus for bullet-like or numbered lecture lines
      if (RegExp(r'^(\d+[\.\)]|\*|\-|•)').hasMatch(line)) {
        score *= 1.15;
      }
      scored.add((line: line, score: score, index: i));
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    final topBullets = scored.take(8).toList()
      ..sort((a, b) => a.index.compareTo(b.index)); // preserve lecture order

    final bulletPoints = topBullets.map((e) => e.line).toList(growable: false);

    // 5. Extract top Key Terms (repeated or prominent technical terms)
    final rankedTerms = termFreq.entries
        .where((e) => e.value >= 2 || (originalCasing[e.key]?.toUpperCase() == originalCasing[e.key] && e.key.length >= 3))
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final keyTerms = rankedTerms
        .take(10)
        .map((e) => originalCasing[e.key] ?? e.key)
        .toList(growable: false);

    return ShortNotesSummary(
      definitions: definitions,
      bulletPoints: bulletPoints,
      keyTerms: keyTerms,
      mergedWordCount: totalWords,
    );
  }

  /// Suggests a clean automatic topic title from OCR text when a pack is first
  /// created (e.g., first concise heading line if readable).
  String? suggestTopicTitle(List<String> rawTexts) {
    for (final raw in rawTexts) {
      for (final rawLine in raw.split('\n').take(4)) {
        final cleaned = _cleanLine(rawLine);
        if (cleaned.length >= 5 &&
            cleaned.length <= 42 &&
            RegExp(r'[A-Za-z]{3,}').hasMatch(cleaned) &&
            !cleaned.contains('http')) {
          return cleaned;
        }
      }
    }
    return null;
  }

  String _cleanLine(String input) {
    var line = input.replaceAll(RegExp(r'\s+'), ' ').trim();
    // Strip noisy leading bullets/symbols while keeping clean readable text
    line = line.replaceFirst(RegExp(r'^[\-\•\*\>\s]+'), '').trim();
    return line;
  }
}

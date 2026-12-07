import 'package:flutter_test/flutter_test.dart';
import 'package:zhot/services/short_notes_service.dart';

void main() {
  const service = ShortNotesService();

  group('ShortNotesService', () {
    test('deduplicates overlapping board lines and extracts definitions, bullets, and key terms',
        () {
      final summary = service.generateFromTexts(const [
        'Database Normalization\n'
            'Normalization is defined as reducing redundancy in relational tables\n'
            '1NF: Atomic values in every table column\n'
            'Primary key uniquely identifies each tuple in a relation',
        'Database Normalization\n'
            '1NF: Atomic values in every table column\n'
            '2NF: Removes partial dependency on composite primary key\n'
            '3NF: Removes transitive dependency between non-key attributes\n'
            'Normalization improves data integrity across relational tables',
      ]);

      expect(summary.isEmpty, isFalse);
      expect(summary.definitions, isNotEmpty);
      expect(
        summary.definitions.any((d) => d.contains('1NF:')),
        isTrue,
      );
      // Verify duplicate "1NF: Atomic values..." was deduplicated
      expect(
        summary.definitions.where((d) => d.contains('1NF:')).length,
        1,
      );
      expect(summary.bulletPoints, isNotEmpty);
      expect(summary.keyTerms, isNotEmpty);
      expect(
        summary.keyTerms.any((t) => t.toLowerCase() == 'normalization'),
        isTrue,
      );
    });

    test('suggests clean topic title from first heading line', () {
      final title = service.suggestTopicTitle(const [
        'Graph Traversal Algorithms\nBFS uses a queue while DFS uses a stack',
      ]);
      expect(title, 'Graph Traversal Algorithms');
    });

    test('returns empty summary for blank inputs', () {
      expect(service.generateFromTexts(const []).isEmpty, isTrue);
      expect(service.generateFromTexts(const ['   \n  ']).isEmpty, isTrue);
    });
  });
}

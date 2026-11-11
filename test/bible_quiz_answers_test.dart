import 'dart:convert';
import 'dart:io';

import 'package:church/core/models/bible/bible_quiz_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('BibleQuizAnswers.isCorrect matches the shared cases', () {
    final cases = jsonDecode(File('test/bible_quiz_cases.json').readAsStringSync()) as List;
    for (final c in cases) {
      final type = BibleQuizQuestionType.fromKey(c[0]);
      expect(BibleQuizAnswers.isCorrect(type, c[1], c[2]), c[3], reason: '$c');
    }
  });
}

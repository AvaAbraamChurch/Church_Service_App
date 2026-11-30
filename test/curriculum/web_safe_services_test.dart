import 'package:church/core/services/lesson_ai_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('LessonAiService resolves a URL without throwing', () {
    // On web this used to throw "Unsupported operation:
    // Platform._environment" as soon as the add-lesson screen opened.
    expect(LessonAiService().functionUrl, startsWith('https://'));
  });
}

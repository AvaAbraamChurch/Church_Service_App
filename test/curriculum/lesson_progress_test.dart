import 'package:church/core/models/competitions/competition_model.dart';
import 'package:church/core/models/curriculum/weekly_lesson_model.dart';
import 'package:church/core/services/lesson_progress_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

QuestionModel _q(QuestionType t, {String? one, List<String>? many}) =>
    QuestionModel(
      questionText: 'q',
      type: t,
      answerOptions: [
        AnswerOptionModel(id: 'a', answerText: 'A'),
        AnswerOptionModel(id: 'b', answerText: 'B'),
        AnswerOptionModel(id: 'c', answerText: 'C'),
      ],
      correctAnswerId: one,
      correctAnswerIds: many,
      orderIndex: 0,
    );

WeeklyLessonModel _lesson({int quiz = 2}) => WeeklyLessonModel.fromFirestore({
  'className': 'X',
  'title': 'T',
  'status': 'published',
  'story': '',
  'verseText': '',
  'quiz': [
    for (var i = 0; i < quiz; i++)
      _q(QuestionType.singleChoice, one: 'a').toJson(),
  ],
  'discussionQuestions': [],
}, 'L1');

void main() {
  test('single / true-false need exactly the right id', () {
    final q = _q(QuestionType.singleChoice, one: 'b');
    expect(isAnswerCorrect(q, {'b'}), isTrue);
    expect(isAnswerCorrect(q, {'a'}), isFalse);
    expect(isAnswerCorrect(q, {'a', 'b'}), isFalse);
    expect(isAnswerCorrect(q, {}), isFalse);
    expect(isAnswerCorrect(_q(QuestionType.trueFalse), {'a'}), isFalse);
  });

  test('multiple choice needs the exact set', () {
    final q = _q(QuestionType.multipleChoice, many: ['a', 'c']);
    expect(isAnswerCorrect(q, {'c', 'a'}), isTrue);
    expect(isAnswerCorrect(q, {'a'}), isFalse);
    expect(isAnswerCorrect(q, {'a', 'b', 'c'}), isFalse);
  });

  test('grade counts correct answers; unanswered is wrong', () {
    final quiz = [
      _q(QuestionType.singleChoice, one: 'a'),
      _q(QuestionType.singleChoice, one: 'b'),
      _q(QuestionType.multipleChoice, many: ['b', 'c']),
    ];
    expect(
      gradeQuiz(quiz, {
        0: {'a'},
        2: {'b', 'c'},
      }),
      2,
    );
  });

  test('progress: read is half, best quiz score kept', () async {
    SharedPreferences.setMockInitialValues({});
    final s = LessonProgressService();
    final l = _lesson();
    expect((await s.progressOf('u', l)).fraction, 0);
    await s.markRead('u', 'L1');
    expect((await s.progressOf('u', l)).fraction, 0.5);
    await s.saveQuiz('u', 'L1', 2);
    await s.saveQuiz('u', 'L1', 1);
    final p = await s.progressOf('u', l);
    expect(p.bestScore, 2);
    expect(p.complete, isTrue);
  });

  test('a lesson without a quiz is complete once read', () async {
    SharedPreferences.setMockInitialValues({});
    final s = LessonProgressService();
    await s.markRead('u', 'L1');
    expect((await s.progressOf('u', _lesson(quiz: 0))).complete, isTrue);
  });

  test('reading minutes', () {
    expect(readingMinutes(''), 1);
    expect(readingMinutes(List.filled(250, 'كلمة').join(' ')), 3);
  });
}

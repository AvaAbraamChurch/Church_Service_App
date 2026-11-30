import 'package:church/core/models/competitions/competition_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/weekly_lessons_repository.dart';
import 'package:church/core/services/lesson_progress_service.dart';
import 'package:church/modules/Curriculum/child_lessons_screen.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _child = UserModel.fromMap({
  'fullName': 'مارك',
  'userType': 'CH',
  'userClass': 'X',
  'gender': 'M',
}, id: 'c1');

Map<String, dynamic> _q(String text, String correct) => QuestionModel(
  questionText: text,
  type: QuestionType.singleChoice,
  answerOptions: [
    AnswerOptionModel(id: 'a', answerText: 'أ'),
    AnswerOptionModel(id: 'b', answerText: 'ب'),
  ],
  correctAnswerId: correct,
  orderIndex: 0,
).toJson();

void main() {
  late FakeFirebaseFirestore fs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    fs = FakeFirebaseFirestore();
    await fs.collection('weeklyLessons').doc('L1').set({
      'className': 'X',
      'status': 'published',
      'title': 'موسى والعليقة',
      'story': 'كان موسى يرعى الغنم.\nفظهر له ملاك الرب.',
      'verseText': 'اخلع حذاءك',
      'verseReference': 'خر ٣: ٥',
      'quiz': [_q('س١', 'a'), _q('س٢', 'b')],
      'discussionQuestions': [
        {'text': 'الله يسمع صلواتنا'},
      ],
      'weekOf': DateTime(2026, 11, 20),
    });
    await fs.collection('weeklyLessons').doc('L0').set({
      'className': 'X',
      'status': 'published',
      'title': 'درس قديم',
      'story': 'قصة',
      'verseText': '',
      'quiz': [],
      'discussionQuestions': [],
      'weekOf': DateTime(2026, 11, 13),
    });
    await fs.collection('weeklyLessons').doc('Lz').set({
      'className': 'Y',
      'status': 'published',
      'title': 'فصل تاني',
      'quiz': [],
      'discussionQuestions': [],
    });
  });

  testWidgets('journey, read, quiz, review and progress', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: ChildLessonsScreen(
          user: _child,
          repository: WeeklyLessonsRepository(firestore: fs),
          progress: LessonProgressService(),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('الأسبوع 2 • 0% مكتمل'), findsOneWidget);
    expect(find.text('فصل تاني'), findsNothing);
    expect(find.text('جديد'), findsNWidgets(2));

    await t.tap(find.byKey(const Key('lesson-L1')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('lesson-story')), findsOneWidget);
    expect(find.text('«اخلع حذاءك»'), findsOneWidget);
    await t.tap(find.byKey(const Key('lesson-verse-practice')));
    await t.pumpAndSettle();
    expect(find.text('1 / 3'), findsOneWidget);

    await t.scrollUntilVisible(find.byKey(const Key('lesson-quiz-start')), 300);
    await t.tap(find.byKey(const Key('lesson-quiz-start')));
    await t.pumpAndSettle();
    expect(find.text('س١'), findsOneWidget);
    await t.tap(find.byKey(const Key('lesson-quiz-option-a')));
    await t.pump();
    await t.tap(find.byKey(const Key('lesson-quiz-next')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('lesson-quiz-option-a'))); // wrong
    await t.pump();
    await t.tap(find.byKey(const Key('lesson-quiz-next')));
    await t.pumpAndSettle();
    expect(find.text('1 / 2'), findsOneWidget);
    expect(find.byKey(const Key('lesson-quiz-review-1-wrong')), findsOneWidget);
    expect(find.text('الإجابة الصح: ب'), findsOneWidget);
    await t.scrollUntilVisible(find.byKey(const Key('lesson-quiz-done')), 300);
    await t.tap(find.byKey(const Key('lesson-quiz-done')));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('أفضل نتيجة 1/2'), -300);
    expect(find.text('أفضل نتيجة 1/2'), findsOneWidget);

    await t.pageBack();
    await t.pumpAndSettle();
    // L1 read + quiz done = 100%, L0 not opened = 0% → 50% overall.
    expect(find.text('الأسبوع 2 • 50% مكتمل'), findsOneWidget);
    expect(find.text('تم'), findsOneWidget);
  });
}

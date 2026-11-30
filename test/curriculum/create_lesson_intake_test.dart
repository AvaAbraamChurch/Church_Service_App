import 'package:church/core/blocs/curriculum/weekly_lesson_cubit.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/weekly_lessons_repository.dart';
import 'package:church/modules/Curriculum/create_weekly_lesson_screen.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a lesson can be written by hand without uploading a PDF',
      (t) async {
    final servant = UserModel.fromMap(
        {'fullName': 'خادم', 'userType': 'SV', 'userClass': 'X', 'gender': 'M'},
        id: 's1');
    final fs = FakeFirebaseFirestore();
    await t.pumpWidget(MaterialApp(
      home: BlocProvider(
        create: (_) => WeeklyLessonCubit(
          lessonsRepository:
              WeeklyLessonsRepository(firestore: fs),
        ),
        child: CreateWeeklyLessonScreen(className: 'X', user: servant),
      ),
    ));
    await t.pumpAndSettle();
    final manual = find.byKey(const Key('lesson-start-manual'));
    expect(manual, findsOneWidget);
    await t.tap(manual);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('lesson-video-url')), findsOneWidget);

    await t.enterText(find.byType(TextField).first, 'موسى والعليقة');
    await t.tap(find.text('حفظ كمسودة'));
    await t.pumpAndSettle();
    final docs = (await fs.collection('weeklyLessons').get()).docs;
    expect(docs, hasLength(1));
    expect(docs.single['title'], 'موسى والعليقة');
    expect(docs.single['generatedByAI'], isFalse);
  });
}

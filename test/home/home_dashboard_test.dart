import 'package:church/core/models/home/home_content.dart';
import 'package:church/core/models/hymn_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/nogm_repository.dart';
import 'package:church/core/repositories/weekly_lessons_repository.dart';
import 'package:church/core/services/daily_progress_service.dart';
import 'package:church/modules/Home/home_dashboard.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

UserModel _u(String type, {String id = 'c1'}) => UserModel.fromMap({
  'fullName': 'مارك سمير',
  'userType': type,
  'userClass': 'X',
  'gender': 'M',
  'couponPoints': 340,
}, id: id);

void main() {
  late FakeFirebaseFirestore fs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    fs = FakeFirebaseFirestore();
    await fs.collection('weeklyLessons').doc('L1').set({
      'className': 'X',
      'status': 'published',
      'title': 'معجزة صيد السمك',
      'story': 'قصة',
      'verseText': 'أما أنا وبيتي فنعبد الرب',
      'verseReference': 'يش ٢٤: ١٥',
      'quiz': [],
      'discussionQuestions': [],
    });
    await fs.collection('settings').doc('homeContent').set({
      'todayNote': 'تذكار رئيس الملائكة ميخائيل',
      'dailyChallenge': 'صلّ من أجل زميلك',
      'hymnOfWeekId': 'h1',
    });
  });

  Future<void> pump(WidgetTester t, UserModel u, {int hour = 9}) async {
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: HomeDashboard(
              user: u,
              onMenu: () {},
              contentRepository: HomeContentRepository(firestore: fs),
              lessonsRepository: WeeklyLessonsRepository(firestore: fs),
              progress: DailyProgressService(),
              clock: () => DateTime(2026, 12, 1, hour),
              loadHymn: (id) async => id == 'h1'
                  ? const HymnModel(
                      id: 'h1',
                      title: 'Khen efran',
                      arabicTitle: 'خين أفران',
                      copticTitle: 'Ϧⲉⲛ ⲫ̀ⲣⲁⲛ',
                    )
                  : null,
              allHymns: () => Stream.value(const []),
              nogmRepository: NogmRepository(firestore: fs),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('child sees greeting, stats, verse, lesson, hymn, challenge', (
    t,
  ) async {
    await pump(t, _u('CH'));
    expect(find.text('صباح الخير يا مارك ✝️'), findsOneWidget);
    expect(find.text('1 يوم التزام'), findsOneWidget);
    expect(find.text('340 كوبون'), findsOneWidget);
    expect(find.byKey(const Key('home-today-note')), findsOneWidget);
    expect(find.byKey(const Key('home-verse')), findsOneWidget);
    await t.scrollUntilVisible(find.byKey(const Key('home-challenge')), 300);
    expect(find.byKey(const Key('home-lesson')), findsOneWidget);
    expect(find.byKey(const Key('home-hymn')), findsOneWidget);
    expect(find.byKey(const Key('home-edit-content')), findsNothing);
    expect(find.byKey(const Key('home-station-liturgy')), findsOneWidget);
  });

  testWidgets('evening greeting', (t) async {
    await pump(t, _u('CH'), hour: 19);
    expect(find.text('مساء الخير يا مارك ✝️'), findsOneWidget);
  });

  testWidgets('verse steps and challenge tick persist on device', (t) async {
    await pump(t, _u('CH'));
    await t.tap(find.byKey(const Key('home-verse-step-0')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('home-verse-step-1')));
    await t.pumpAndSettle();
    expect(find.text('67%'), findsOneWidget);
    expect(await DailyProgressService().verseSteps('c1', 'L1'), 2);

    await t.scrollUntilVisible(find.byKey(const Key('home-challenge')), 300);
    await t.tap(find.byKey(const Key('home-challenge')));
    await t.pumpAndSettle();
    expect(
      await DailyProgressService(now: () => DateTime.now()).challengeDone('c1'),
      isTrue,
    );
  });

  testWidgets('staff can edit the shared home content', (t) async {
    await pump(t, _u('SV', id: 'sv1'));
    await t.scrollUntilVisible(find.byKey(const Key('home-edit-content')), 300);
    await t.tap(find.byKey(const Key('home-edit-content')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('home-edit-note')), 'عيد الصليب');
    await t.tap(find.byKey(const Key('home-edit-save')));
    await t.pumpAndSettle();
    final d = (await fs.collection('settings').doc('homeContent').get())
        .data()!;
    expect(d['todayNote'], 'عيد الصليب');
    expect(d['updatedBy'], 'sv1');
    await t.pump(
      const Duration(seconds: 1),
    ); // let the sheet controllers dispose
    expect(d['hymnOfWeekId'], 'h1'); // unchanged while hymns load
  });
}

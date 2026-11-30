import 'package:church/core/models/nogm/nogm_models.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/nogm_repository.dart';
import 'package:church/core/services/nogm_notifier.dart';
import 'package:church/modules/Home/Nogm/nogm_servant_screen.dart';
import 'package:church/modules/Home/Nogm/nogm_style.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeFirebaseFirestore fs;
  late List<({String userId, String title, String body})> sent;
  final viewer = UserModel.fromMap({
    'fullName': 'Priest',
    'userType': 'PR',
    'userClass': '',
    'gender': 'M',
  }, id: 'pr1');

  Future<void> child(String id, String cls, [String name = '']) =>
      fs.collection('users').doc(id).set({
        'fullName': name.isEmpty ? 'Child $id' : name,
        'userType': 'CH',
        'userClass': cls,
        'gender': 'M',
      });

  Future<void> pump(WidgetTester t, {bool eid = false}) async {
    t.view.physicalSize = const Size(900, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: NogmServantScreen(
          user: viewer,
          season: NogmSeason(
            id: '2026',
            title: 't',
            isActive: true,
            starTarget: 50,
            eidAttendanceEnabled: eid,
          ),
          repository: NogmRepository(firestore: fs),
          notifier: NogmNotifier(
            firestore: fs,
            sender:
                ({
                  required userId,
                  required title,
                  required body,
                  required data,
                  required type,
                  fcmTokens,
                }) async => sent.add((userId: userId, title: title, body: body)),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  setUp(() async {
    fs = FakeFirebaseFirestore();
    sent = [];
    await fs
        .collection('nogmHymns')
        .doc('h1')
        .set(
          const NogmItem(
            id: '',
            seasonId: '2026',
            title: 'لحن أ',
            stars: 4,
            coupons: 2,
            kind: 'hymn',
          ).toMap(),
        );
    await fs
        .collection('nogmNights')
        .doc('n1')
        .set(
          const NogmItem(
            id: '',
            seasonId: '2026',
            title: 'سهرة ١',
            stars: 3,
            coupons: 1,
            kind: 'night',
          ).toMap(),
        );
    await fs
        .collection('nogmNights')
        .doc('e1')
        .set(
          const NogmItem(
            id: '',
            seasonId: '2026',
            title: 'قداس العيد',
            stars: 5,
            coupons: 3,
            kind: 'eid',
          ).toMap(),
        );
    await child('c1', 'X');
    await child('c2', '');
  });

  testWidgets('tapping a child records once; tapping again undoes', (t) async {
    await pump(t);
    expect(find.text('لحن أ'), findsWidgets);
    await t.tap(find.byKey(const Key('nogm-child-c1')));
    await t.pumpAndSettle();
    expect(
      (await fs.collection('nogmEvents').doc('2026_hymn_h1_c1').get()).exists,
      isTrue,
    );
    expect(
      (await fs.collection('nogmProgress').doc('2026_c1').get())['starPoints'],
      4,
    );
    expect(
      t.widget<NogmMarkRow>(find.byKey(const Key('nogm-child-c1'))).checked,
      isTrue,
    );

    await t.tap(find.byKey(const Key('nogm-child-c1')));
    await t.pumpAndSettle();
    expect(
      (await fs.collection('nogmEvents').doc('2026_hymn_h1_c1').get()).exists,
      isFalse,
    );
    expect(
      (await fs.collection('nogmProgress').doc('2026_c1').get())['starPoints'],
      0,
    );
  });

  testWidgets('recording a hymn tells the child; undoing does not', (t) async {
    await pump(t);
    await t.tap(find.byKey(const Key('nogm-child-c1')));
    await t.pumpAndSettle();
    expect(sent, hasLength(1));
    expect(sent.single.userId, 'c1');
    expect(sent.single.title, contains('حفظت'));
    expect(sent.single.body, contains('لحن أ'));

    await t.tap(find.byKey(const Key('nogm-child-c1')));
    await t.pumpAndSettle();
    expect(sent, hasLength(1));
  });

  testWidgets('recording attendance tells the child', (t) async {
    await pump(t);
    await t.tap(find.byKey(const Key('nogm-tab-attendance')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('nogm-child-c1')));
    await t.pumpAndSettle();
    expect(sent.single.userId, 'c1');
    expect(sent.single.title, contains('حضورك'));
    expect(sent.single.body, contains('سهرة ١'));
  });

  testWidgets(
    'a child with incomplete family data is disabled with a message',
    (t) async {
      await pump(t);
      final tile = t.widget<NogmMarkRow>(
        find.byKey(const Key('nogm-child-c2')),
      );
      expect(tile.onChanged, isNull);
      expect(find.text('بيانات الأسرة ناقصة'), findsOneWidget);
      await t.tap(find.byKey(const Key('nogm-child-c2')), warnIfMissed: false);
      await t.pumpAndSettle();
      expect((await fs.collection('nogmEvents').get()).docs, isEmpty);
    },
  );

  testWidgets('the Eid night is hidden until the season flag is on', (t) async {
    await pump(t);
    await t.tap(find.byKey(const Key('nogm-tab-attendance')));
    await t.pumpAndSettle();
    expect(find.text('سهرة ١'), findsWidgets);
    expect(find.text('قداس العيد'), findsNothing);
  });

  testWidgets('the Eid night shows and records when enabled', (t) async {
    await pump(t, eid: true);
    await t.tap(find.byKey(const Key('nogm-tab-attendance')));
    await t.pumpAndSettle();
    expect(find.text('قداس العيد'), findsOneWidget);
    await t.tap(find.byKey(const Key('nogm-item-e1')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('nogm-child-c1')));
    await t.pumpAndSettle();
    expect(
      (await fs.collection('nogmEvents').doc('2026_eid_e1_c1').get()).exists,
      isTrue,
    );
  });
}

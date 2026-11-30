import 'package:church/core/models/family_scope.dart';
import 'package:church/core/models/nogm/nogm_leaderboard.dart';
import 'package:church/core/models/nogm/nogm_models.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/nogm_repository.dart';
import 'package:church/modules/Home/Nogm/nogm_leaderboard_screen.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

UserModel _child(String id, String name, String cls, String g) =>
    UserModel.fromMap({
      'fullName': name,
      'userType': 'CH',
      'userClass': cls,
      'gender': g,
    }, id: id);

NogmProgress _p(String uid, int stars) => NogmProgress(
      id: '2026_$uid',
      seasonId: '2026',
      userId: uid,
      starPoints: stars,
      starReached: false,
    );

final kids = [
  _child('a', 'أنطون', 'X', 'M'),
  _child('b', 'بيشوي', 'X', 'M'),
  _child('c', 'كيرلس', 'Y', 'M'),
  _child('d', 'دميانة', 'X', 'F'),
  _child('e', 'إيريني', 'Y', 'M'),
];
final prog = {
  'a': _p('a', 10),
  'b': _p('b', 40),
  'c': _p('c', 90),
  'd': _p('d', 60),
  'e': _p('e', 5),
};

NogmSeason season({DateTime? endsAt, bool active = true}) => NogmSeason(
      id: '2026',
      title: 'ن',
      isActive: active,
      endsAt: endsAt,
      starTarget: 100,
    );

void main() {
  final now = DateTime(2027, 1, 10);

  group('familyBoards', () {
    test('ranks each family on its own', () {
      final boards = familyBoards(kids, prog);
      expect(boards.map((b) => b.family), [
        const FamilyScope(userClass: 'X', userGender: 'M'),
        const FamilyScope(userClass: 'X', userGender: 'F'),
        const FamilyScope(userClass: 'Y', userGender: 'M'),
      ]);
      expect(boards[0].rows.map((r) => r.child.id), ['b', 'a']);
      expect(boards[0].rows.first.rank, 1);
      expect(boards[2].rows.map((r) => r.child.id), ['c', 'e']);
      expect(boards[2].rows.first.rank, 1);
    });
  });

  group('overallTop3', () {
    test('top three across every family', () {
      expect(overallTop3(kids, prog).map((r) => r.child.id), ['c', 'd', 'b']);
    });

    test('ties at third place are all kept', () {
      final p = {...prog, 'a': _p('a', 40)};
      expect(overallTop3(kids, p).map((r) => r.child.id),
          ['c', 'd', 'a', 'b']);
    });

    test('children with no stars never make the podium', () {
      expect(overallTop3(kids, {'c': _p('c', 3)}).map((r) => r.child.id),
          ['c']);
    });
  });

  group('seasonEnded', () {
    test('after the end date', () {
      expect(seasonEnded(season(endsAt: DateTime(2027, 1, 7)), now), isTrue);
    });
    test('before the end date', () {
      expect(seasonEnded(season(endsAt: DateTime(2027, 1, 20)), now), isFalse);
    });
    test('no end date: ended once the admin closes it', () {
      expect(seasonEnded(season(), now), isFalse);
      expect(seasonEnded(season(active: false), now), isTrue);
    });
  });

  Future<FakeFirebaseFirestore> seed() async {
    final fs = FakeFirebaseFirestore();
    for (final k in kids) {
      await fs.collection('users').doc(k.id).set({
        'fullName': k.fullName,
        'userType': 'CH',
        'userClass': k.userClass,
        'gender': k.rawGender,
      });
      final s = FamilyScope.ofUser(k);
      await fs.collection('nogmProgress').doc('2026_${k.id}').set({
        'seasonId': '2026',
        'userId': k.id,
        'userClass': s.userClass,
        'userGender': s.userGender,
        'starPoints': prog[k.id]!.starPoints,
      });
    }
    return fs;
  }

  final admin = UserModel.fromMap({
    'fullName': 'أدمن',
    'userType': 'SV',
    'userClass': 'X',
    'gender': 'M',
    'isAdmin': true,
  }, id: 'adm');
  final servant = UserModel.fromMap({
    'fullName': 'خادم',
    'userType': 'SV',
    'userClass': 'X',
    'gender': 'M',
  }, id: 'sv');

  Future<void> open(WidgetTester t, UserModel u, NogmSeason s) async {
    final fs = await seed();
    t.view.physicalSize = const Size(900, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      home: NogmLeaderboardScreen(
        user: u,
        season: s,
        repository: NogmRepository(firestore: fs),
        now: () => now,
      ),
    ));
    await t.pumpAndSettle();
  }

  testWidgets('admin sees one board per family', (t) async {
    await open(t, admin, season());
    expect(find.byKey(const Key('nogm-board-X-M')), findsOneWidget);
    expect(find.byKey(const Key('nogm-board-X-F')), findsOneWidget);
    expect(find.byKey(const Key('nogm-board-Y-M')), findsOneWidget);
    expect(find.byKey(const Key('nogm-podium')), findsNothing);
  });

  testWidgets('admin can narrow to one family', (t) async {
    await open(t, admin, season());
    await t.tap(find.byKey(const Key('nogm-family-Y-M')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('nogm-board-Y-M')), findsOneWidget);
    expect(find.byKey(const Key('nogm-board-X-M')), findsNothing);
  });

  testWidgets('after the season ends the admin sees the overall top 3',
      (t) async {
    await open(t, admin, season(endsAt: DateTime(2027, 1, 7)));
    expect(find.byKey(const Key('nogm-podium')), findsOneWidget);
    for (final id in ['c', 'd', 'b']) {
      expect(find.byKey(Key('nogm-podium-$id')), findsOneWidget);
    }
    expect(find.byKey(const Key('nogm-podium-a')), findsNothing);
  });

  testWidgets('a servant sees only his family, no picker, no podium',
      (t) async {
    await open(t, servant, season(endsAt: DateTime(2027, 1, 7)));
    expect(find.byKey(const Key('nogm-board-X-M')), findsOneWidget);
    expect(find.byKey(const Key('nogm-board-X-F')), findsNothing);
    expect(find.byKey(const Key('nogm-family-X-M')), findsNothing);
    expect(find.byKey(const Key('nogm-podium')), findsNothing);
  });
}

import 'package:church/core/models/nogm/nogm_leaderboard.dart';
import 'package:church/core/models/nogm/nogm_models.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/nogm_quiz_repository.dart';
import 'package:church/core/repositories/nogm_repository.dart';
import 'package:church/modules/Home/Nogm/nogm_leaderboard_screen.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

UserModel _child(String id, String name, {String cls = 'X'}) =>
    UserModel.fromMap({
      'fullName': name,
      'userType': 'CH',
      'userClass': cls,
      'gender': 'M',
    }, id: id);

NogmProgress _p(String uid, int stars, {bool reached = false}) => NogmProgress(
  id: '2026_$uid',
  seasonId: '2026',
  userId: uid,
  starPoints: stars,
  starReached: reached,
);

void main() {
  group('rankChildren', () {
    test('sorts by stars, ties share a rank, no progress = 0', () {
      final rows = rankChildren(
        [
          _child('a', 'أ'),
          _child('b', 'ب'),
          _child('c', 'ج'),
          _child('d', 'د'),
        ],
        {'a': _p('a', 30), 'b': _p('b', 50), 'c': _p('c', 30)},
      );
      expect(rows.map((r) => r.child.id), ['b', 'a', 'c', 'd']);
      expect(rows.map((r) => r.rank), [1, 2, 2, 4]);
      expect(rows.last.stars, 0);
    });

    test('equal stars are ordered by name', () {
      final rows = rankChildren(
        [_child('z', 'زياد'), _child('a', 'أمير')],
        {'z': _p('z', 10), 'a': _p('a', 10)},
      );
      expect(rows.map((r) => r.child.id), ['a', 'z']);
    });
  });

  testWidgets('the screen lists my family ranked by stars', (t) async {
    final fs = FakeFirebaseFirestore();
    await fs.collection('nogmSeasons').doc('2026').set({
      'title': 'ن',
      'isActive': true,
      'starTarget': 100,
    });
    for (final (id, name, stars) in [('c1', 'مينا', 40), ('c2', 'بيتر', 70)]) {
      await fs.collection('users').doc(id).set({
        'fullName': name,
        'userType': 'CH',
        'userClass': 'X',
        'gender': 'M',
      });
      await fs.collection('nogmProgress').doc('2026_$id').set({
        'seasonId': '2026',
        'userId': id,
        'userClass': 'X',
        'userGender': 'M',
        'starPoints': stars,
      });
    }
    final servant = UserModel.fromMap({
      'fullName': 'خادم',
      'userType': 'SV',
      'userClass': 'X',
      'gender': 'M',
    }, id: 's1');
    t.view.physicalSize = const Size(900, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: NogmLeaderboardScreen(
          user: servant,
          season: const NogmSeason(
            id: '2026',
            title: 'ن',
            isActive: true,
            starTarget: 100,
          ),
          repository: NogmRepository(firestore: fs),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const Key('nogm-leader-row-c2')), findsOneWidget);
    final c2 = t.getTopLeft(find.byKey(const Key('nogm-leader-row-c2'))).dy;
    final c1 = t.getTopLeft(find.byKey(const Key('nogm-leader-row-c1'))).dy;
    expect(c2, lessThan(c1));
    expect(find.text('70 / 100'), findsOneWidget);
  });
}

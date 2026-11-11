import 'package:church/core/models/family_scope.dart';
import 'package:church/core/repositories/admin_repository.dart';
import 'package:church/core/repositories/users_reopsitory.dart';
import 'package:church/core/services/family_restamp_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuth implements FirebaseAuth {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late FakeFirebaseFirestore fs;

  Map<String, dynamic> stamp(String c, String g) => {
    'userClass': c,
    'userGender': g,
  };

  setUp(() async {
    fs = FakeFirebaseFirestore();
    await fs.collection('users').doc('c1').set({
      'name': 'c1',
      'userClass': 'X',
      'gender': 'M',
      'userType': 'child',
    });
    for (final i in [1, 2]) {
      await fs.collection('attendance').doc('a$i').set({
        'userId': 'c1',
        ...stamp('X', 'M'),
      });
      await fs.collection('pointsTransactions').doc('t$i').set({
        'userId': 'c1',
        ...stamp('X', 'M'),
      });
    }
    await fs.collection('visits').doc('v1').set({
      'childId': 'c1',
      ...stamp('X', 'M'),
    });
    await fs.collection('orders').doc('o1').set({
      'userId': 'c1',
      'metadata': {'userClass': 'X', 'userGender': 'M', 'other': 1},
    });
    // Another child's docs must never be touched.
    await fs.collection('attendance').doc('other').set({
      'userId': 'c2',
      ...stamp('X', 'M'),
    });
  });

  Future<void> expectStamp(
    String col,
    String id,
    String c,
    String g, {
    bool nested = false,
  }) async {
    final d = (await fs.collection(col).doc(id).get()).data()!;
    final m = nested ? d['metadata'] as Map : d;
    expect([m['userClass'], m['userGender']], [c, g], reason: '$col/$id');
  }

  test('restamp moves all four collections', () async {
    final r = await FamilyRestampService(
      firestore: fs,
    ).restampUser('c1', const FamilyScope(userClass: 'Y', userGender: 'M'));
    expect(r.total, 6);
    expect(
      [r.attendance, r.pointsTransactions, r.visits, r.orders],
      [2, 2, 1, 1],
    );
    expect(r.ordersSkipped, isFalse);
    for (final id in ['a1', 'a2']) {
      await expectStamp('attendance', id, 'Y', 'M');
    }
    for (final id in ['t1', 't2']) {
      await expectStamp('pointsTransactions', id, 'Y', 'M');
    }
    await expectStamp('visits', 'v1', 'Y', 'M');
    await expectStamp('orders', 'o1', 'Y', 'M', nested: true);
    expect(
      ((await fs.collection('orders').doc('o1').get()).data()!['metadata']
          as Map)['other'],
      1,
    );
    await expectStamp('attendance', 'other', 'X', 'M');
  });

  test('restamp skips already-matching docs', () async {
    final svc = FamilyRestampService(firestore: fs);
    const scope = FamilyScope(userClass: 'Y', userGender: 'M');
    await svc.restampUser('c1', scope);
    expect((await svc.restampUser('c1', scope)).total, 0);
  });

  test('denied orders are skipped; the other collections are restamped',
      () async {
    final svc = FamilyRestampService(
      firestore: fs,
      ordersQuery: (_) async => throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      ),
    );
    final r = await svc.restampUser(
      'c1',
      const FamilyScope(userClass: 'Y', userGender: 'M'),
    );
    expect(r.ordersSkipped, isTrue);
    expect(
      [r.attendance, r.pointsTransactions, r.visits, r.orders],
      [2, 2, 1, 0],
    );
    for (final id in ['a1', 'a2']) {
      await expectStamp('attendance', id, 'Y', 'M');
    }
    for (final id in ['t1', 't2']) {
      await expectStamp('pointsTransactions', id, 'Y', 'M');
    }
    await expectStamp('visits', 'v1', 'Y', 'M');
    await expectStamp('orders', 'o1', 'X', 'M', nested: true);
    // restampUsers succeeds too (no error reaches the transfer screens).
    await fs.collection('users').doc('c1').update({'userClass': 'Z'});
    expect(
      await FamilyRestampService(
        firestore: fs,
        ordersQuery: (_) async => throw FirebaseException(
          plugin: 'cloud_firestore',
          code: 'permission-denied',
        ),
      ).restampUsers(['c1']),
      5,
    );
  });

  test('other orders errors are rethrown', () async {
    final svc = FamilyRestampService(
      firestore: fs,
      ordersQuery: (_) async =>
          throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
    );
    expect(
      svc.restampUser('c1', const FamilyScope(userClass: 'Y', userGender: 'M')),
      throwsA(isA<FirebaseException>()),
    );
  });

  test('transferUsersToClass restamps moved children', () async {
    await UsersRepository(firestore: fs).transferUsersToClass(['c1'], 'Y');
    await expectStamp('attendance', 'a1', 'Y', 'M');
    await expectStamp('orders', 'o1', 'Y', 'M', nested: true);
  });

  test('updateUser restamps on class change', () async {
    await AdminRepository(
      firestore: fs,
      auth: _FakeAuth(),
    ).updateUser('c1', {'class': 'Z'});
    await expectStamp('attendance', 'a1', 'Z', 'M');
  });

  test('updateUser restamps on gender change', () async {
    await AdminRepository(
      firestore: fs,
      auth: _FakeAuth(),
    ).updateUser('c1', {'gender': 'F'});
    await expectStamp('visits', 'v1', 'X', 'F');
  });

  test(
    'updateUser without class or gender in payload does not restamp',
    () async {
      // History deliberately holds a stale stamp; no family field in payload.
      await fs.collection('attendance').doc('a1').update(stamp('STALE', 'M'));
      await AdminRepository(
        firestore: fs,
        auth: _FakeAuth(),
      ).updateUser('c1', {'name': 'New'});
      await expectStamp('attendance', 'a1', 'STALE', 'M');
      await expectStamp('visits', 'v1', 'X', 'M');
    },
  );

  test(
    'updateUser heals history when doc already holds new class (retry)',
    () async {
      await fs.collection('users').doc('c1').update({'userClass': 'Y'});
      await AdminRepository(
        firestore: fs,
        auth: _FakeAuth(),
      ).updateUser('c1', {'userClass': 'Y'});
      await expectStamp('attendance', 'a1', 'Y', 'M');
      await expectStamp('orders', 'o1', 'Y', 'M', nested: true);
    },
  );

  test('renameClass restamps every moved user, not others', () async {
    await fs.collection('users').doc('c3').set({
      'userClass': 'X',
      'gender': 'F',
      'userType': 'child',
    });
    await fs.collection('users').doc('c4').set({
      'userClass': 'Q',
      'gender': 'M',
      'userType': 'child',
    });
    await fs.collection('attendance').doc('a3').set({
      'userId': 'c3',
      ...stamp('X', 'F'),
    });
    await fs.collection('attendance').doc('a4').set({
      'userId': 'c4',
      ...stamp('Q', 'M'),
    });
    final n = await FamilyRestampService(firestore: fs).renameClass('X', 'Y');
    expect(n, 2);
    await expectStamp('attendance', 'a1', 'Y', 'M');
    await expectStamp('visits', 'v1', 'Y', 'M');
    await expectStamp('attendance', 'a3', 'Y', 'F');
    await expectStamp('attendance', 'a4', 'Q', 'M');
    expect(
      (await fs.collection('users').doc('c1').get()).data()!['userClass'],
      'Y',
    );
  });
}

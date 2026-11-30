import 'package:church/core/repositories/nogm_repository.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeFirebaseFirestore fs;
  late NogmRepository repo;

  Future<void> child(String id, {int coins = 10, bool user = true}) async {
    if (user) {
      await fs.collection('users').doc(id).set({
        'userType': 'CH',
        'userClass': 'X',
        'gender': 'M',
        'couponPoints': coins,
      });
    }
  }

  Future<void> progress(String id, int pending, {bool paid = false}) =>
      fs.collection('nogmProgress').doc('2026_$id').set({
        'seasonId': '2026',
        'userId': id,
        'userClass': 'X',
        'userGender': 'M',
        'starPoints': 5,
        'pendingCoupons': pending,
        'couponsPaid': paid,
      });

  setUp(() async {
    fs = FakeFirebaseFirestore();
    repo = NogmRepository(firestore: fs);
    await fs.collection('nogmSeasons').doc('2026').set({
      'title': 't',
      'isActive': true,
      'starTarget': 10,
    });
  });

  test('pays each child once with the right balance, tx row and stamp',
      () async {
    await child('c1', coins: 10);
    await child('c2', coins: 0);
    await progress('c1', 20);
    await progress('c2', 7);
    final calls = <List<int>>[];
    final r = await repo.payoutSeasonCoupons(
        seasonId: '2026',
        paidBy: 'pr1',
        onProgress: (d, t) => calls.add([d, t]));
    expect((r.paid, r.skipped, r.failed), (2, 0, 0));
    expect(calls.last, [2, 2]);

    expect((await fs.collection('users').doc('c1').get())['couponPoints'], 30);
    expect((await fs.collection('users').doc('c2').get())['couponPoints'], 7);
    final tx =
        await fs.collection('pointsTransactions').doc('nogm_2026_c1').get();
    expect(tx['type'], 'ADDITION');
    expect(tx['points'], 20);
    expect(tx['previousBalance'], 10);
    expect(tx['newBalance'], 30);
    expect(tx['userId'], 'c1');
    expect(tx['userClass'], 'X');
    expect(tx['userGender'], 'M');
    expect(tx['reason'], 'مكافآت نجم الميلاد');
    expect(
        (await fs.collection('nogmProgress').doc('2026_c1').get())['couponsPaid'],
        isTrue);
  });

  test('running twice credits nothing more', () async {
    await child('c1', coins: 10);
    await progress('c1', 20);
    await repo.payoutSeasonCoupons(seasonId: '2026', paidBy: 'pr1');
    final r2 = await repo.payoutSeasonCoupons(seasonId: '2026', paidBy: 'pr1');
    expect((r2.paid, r2.skipped, r2.failed), (0, 1, 0));
    expect((await fs.collection('users').doc('c1').get())['couponPoints'], 30);
    expect((await fs.collection('pointsTransactions').get()).docs.length, 1);
  });

  test('tx doc exists but flag false: flag fixed, balance unchanged', () async {
    await child('c1', coins: 30);
    await progress('c1', 20);
    await fs.collection('pointsTransactions').doc('nogm_2026_c1').set({
      'userId': 'c1',
      'points': 20,
      'type': 'ADDITION',
    });
    final r = await repo.payoutSeasonCoupons(seasonId: '2026', paidBy: 'pr1');
    expect((r.paid, r.skipped, r.failed), (0, 1, 0));
    expect((await fs.collection('users').doc('c1').get())['couponPoints'], 30);
    expect(
        (await fs.collection('nogmProgress').doc('2026_c1').get())['couponsPaid'],
        isTrue);
  });

  test('a child with zero pending coupons is skipped', () async {
    await child('c1');
    await progress('c1', 0);
    final r = await repo.payoutSeasonCoupons(seasonId: '2026', paidBy: 'pr1');
    expect((r.paid, r.skipped, r.failed), (0, 1, 0));
    expect((await fs.collection('pointsTransactions').get()).docs, isEmpty);
  });

  test('one failing user doc counts failed; others still pay; rerun resumes',
      () async {
    await child('c1');
    await child('c3');
    await progress('c1', 5);
    await progress('ghost', 9); // no users/ghost doc
    await progress('c3', 6);
    var r = await repo.payoutSeasonCoupons(seasonId: '2026', paidBy: 'pr1');
    expect((r.paid, r.skipped, r.failed), (2, 0, 1));
    expect((await fs.collection('users').doc('c3').get())['couponPoints'], 16);
    // the ghost appears later; a rerun pays only the one that failed
    await child('ghost', coins: 0);
    r = await repo.payoutSeasonCoupons(seasonId: '2026', paidBy: 'pr1');
    expect((r.paid, r.skipped, r.failed), (1, 2, 0));
    expect((await fs.collection('users').doc('ghost').get())['couponPoints'], 9);
    expect((await fs.collection('users').doc('c1').get())['couponPoints'], 15);
  });

  test('markSeasonPaidOut sets the flags', () async {
    await repo.markSeasonPaidOut('2026', 'pr1');
    final s = await fs.collection('nogmSeasons').doc('2026').get();
    expect(s['couponsPaidOut'], isTrue);
    expect(s['paidOutBy'], 'pr1');
    expect(s['paidOutAt'], isNotNull);
  });
}

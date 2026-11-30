import 'package:church/core/models/nogm/nogm_models.dart';
import 'package:church/core/services/nogm_notifier.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeFirebaseFirestore fs;
  late List<Map<String, Object?>> sent;
  late NogmNotifier notifier;

  setUp(() async {
    fs = FakeFirebaseFirestore();
    sent = [];
    notifier = NogmNotifier(
      firestore: fs,
      sender:
          ({
            required userId,
            required title,
            required body,
            required data,
            required type,
            fcmTokens,
          }) async {
            sent.add({
              'userId': userId,
              'title': title,
              'body': body,
              'type': type,
              'tokens': fcmTokens,
              'data': data,
            });
          },
    );
    await fs.collection('users').doc('c1').set({
      'userType': 'CH',
      'userClass': 'X',
      'fcmTokens': ['t1'],
    });
    await fs.collection('users').doc('c2').set({
      'userType': 'CH',
      'userClass': 'Y',
    });
    await fs.collection('users').doc('s1').set({
      'userType': 'SV',
      'userClass': 'X',
    });
  });

  test('notifies every child when no classes are given', () async {
    final n = await notifier.notifyChildren(title: 'ت', body: 'ب');
    expect(n, 2);
    expect(sent.map((e) => e['userId']).toSet(), {'c1', 'c2'});
    expect(sent.first['type'], 'nogm');
  });

  test('limits to the given classes and passes tokens', () async {
    final n = await notifier.notifyChildren(
      title: 'ت',
      body: 'ب',
      classes: const ['X'],
    );
    expect(n, 1);
    expect(sent.single['userId'], 'c1');
    expect(sent.single['tokens'], ['t1']);
  });

  test('a failing send never throws and the rest still go out', () async {
    var calls = 0;
    final flaky = NogmNotifier(
      firestore: fs,
      sender:
          ({
            required userId,
            required title,
            required body,
            required data,
            required type,
            fcmTokens,
          }) async {
            calls++;
            if (calls == 1) throw Exception('boom');
          },
    );
    final n = await flaky.notifyChildren(title: 'ت', body: 'ب');
    expect(calls, 2);
    expect(n, 1);
  });

  test('message helpers carry the season / quiz details', () {
    const season = NogmSeason(
      id: '2026',
      title: 'نجم الميلاد',
      isActive: true,
      starTarget: 100,
    );
    final eid = NogmNotifier.eidEnabledMessage(season);
    expect(eid.title, contains('قداس العيد'));
    final q = NogmNotifier.quizMessage(
      title: 'المسابقة الأولى',
      opensAt: DateTime(2026, 12, 4, 18, 30),
    );
    expect(q.body, contains('المسابقة الأولى'));
    final r = NogmNotifier.nightReminderMessage(
      title: 'سهرة كيهك الأولى',
      at: DateTime(2026, 12, 15),
    );
    expect(r.title, contains('سهرة كيهك الأولى'));
  });

  test('notifyChild sends to that child only, with tokens', () async {
    final ok = await notifier.notifyChild('c1', title: 'ت', body: 'ب');
    expect(ok, isTrue);
    expect(sent.single['userId'], 'c1');
    expect(sent.single['tokens'], ['t1']);
    expect(sent.single['type'], 'nogm');
  });

  test('notifyChild respects the nogm notification switch', () async {
    await fs.collection('users').doc('c1').update({
      'notificationPrefs': {'nogm': false},
    });
    expect(await notifier.notifyChild('c1', title: 'ت', body: 'ب'), isFalse);
    expect(sent, isEmpty);
  });

  test('notifyChild never throws for a missing child', () async {
    expect(await notifier.notifyChild('nobody', title: 'ت', body: 'ب'),
        isFalse);
  });

  test('new hymn and recorded messages name the item and stars', () {
    final h = NogmNotifier.newHymnMessage(title: 'تين ثينو');
    expect(h.title, contains('لحن جديد'));
    expect(h.body, contains('تين ثينو'));

    NogmItem item(String kind) => NogmItem(
          id: 'i',
          seasonId: '2026',
          title: 'تين ثينو',
          stars: 15,
          coupons: 0,
          kind: kind,
        );
    final hymn = NogmNotifier.recordedMessage(item(NogmItem.hymn));
    expect(hymn.title, contains('حفظت'));
    expect(hymn.body, contains('تين ثينو'));
    expect(hymn.body, contains('15'));
    final night = NogmNotifier.recordedMessage(item(NogmItem.night));
    expect(night.title, contains('حضورك'));
    expect(night.body, contains('15'));
  });
}

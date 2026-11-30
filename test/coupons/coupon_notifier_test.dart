import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:church/core/services/coupon_notifier.dart';
import 'package:church/core/utils/fcm_tokens.dart';

class _Call {
  _Call(this.userId, this.title, this.body, this.data, this.type, this.tokens);
  final String userId;
  final String title;
  final String body;
  final Map<String, String> data;
  final String type;
  final List<String>? tokens;
}

void main() {
  test('compose addition', () {
    final c = CouponNotifier.compose(delta: 5, reason: 'القداس', newBalance: 45);
    expect(c.title, '🎟️ تم إضافة 5 كوبون');
    expect(c.body, 'السبب: القداس • رصيدك الآن: 45');
  });

  test('compose deduction uses absolute value', () {
    final c = CouponNotifier.compose(delta: -3, reason: 'سلوك', newBalance: 12);
    expect(c.title, '🎟️ تم خصم 3 كوبون');
  });

  test('compose empty reason', () {
    final c = CouponNotifier.compose(delta: 5, reason: '  ', newBalance: 45);
    expect(c.body, 'رصيدك الآن: 45');
  });

  test('payload is all strings', () {
    final p = CouponNotifier.payload(
        userId: 'c1', delta: -3, reason: 'سلوك', newBalance: 12);
    expect(p, isA<Map<String, String>>());
    expect(p, {
      'screen': 'points_history',
      'points': '-3',
      'reason': 'سلوك',
      'newBalance': '12',
      'inboxSaved': 'true',
      'userId': 'c1',
    });
  });

  test('tokensFromUserData union and legacy fallback', () {
    expect(
        tokensFromUserData({
          'fcmTokens': ['a', '', 1],
          'fcmToken': 'b'
        })..sort(),
        ['a', 'b']);
    expect(tokensFromUserData({'fcm_token': 'z'}), ['z']);
    expect(
        tokensFromUserData({
          'fcmTokens': ['a'],
          'fcm_token': 'z'
        }),
        ['a']);
  });

  group('notify', () {
    late FakeFirebaseFirestore fs;
    late List<_Call> calls;
    setUp(() async {
      fs = FakeFirebaseFirestore();
      calls = [];
      await fs.collection('users').doc('c1').set({
        'fcmTokens': ['t1']
      });
    });

    Future<void> record({
      required String userId,
      required String title,
      required String body,
      required Map<String, String> data,
      required String type,
      List<String>? fcmTokens,
    }) async {
      calls.add(_Call(userId, title, body, data, type, fcmTokens));
    }

    test('notify sends via sender with tokens', () async {
      final n = CouponNotifier(firestore: fs, sender: record);
      await n.notify(userId: 'c1', delta: 5, reason: 'القداس', newBalance: 45);
      expect(calls, hasLength(1));
      final c = calls.single;
      expect(c.userId, 'c1');
      expect(c.type, 'coupon_update');
      expect(c.tokens, ['t1']);
      expect(c.data,
          CouponNotifier.payload(userId: 'c1', delta: 5, reason: 'القداس', newBalance: 45));
    });

    test('notify delta 0 sends nothing', () async {
      final n = CouponNotifier(firestore: fs, sender: record);
      await n.notify(userId: 'c1', delta: 0, reason: 'x', newBalance: 1);
      expect(calls, isEmpty);
    });

    test('notify swallows sender errors', () async {
      final n = CouponNotifier(
        firestore: fs,
        sender: ({
          required userId,
          required title,
          required body,
          required data,
          required type,
          fcmTokens,
        }) async =>
            throw Exception('boom'),
      );
      await n.notify(userId: 'c1', delta: 5, reason: 'x', newBalance: 1);
    });
  });
}

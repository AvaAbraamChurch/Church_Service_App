import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/notification_prefs.dart';
import '../utils/fcm_tokens.dart';
import 'event_notifier.dart';
import 'notification_service.dart';

typedef CouponPushSender = Future<void> Function({
  required String userId,
  required String title,
  required String body,
  required Map<String, String> data,
  required String type,
  List<String>? fcmTokens,
});

/// Sends a push + inbox notification to a child when a servant manually adds
/// or deducts coupons. Never throws.
class CouponNotifier {
  CouponNotifier({
    FirebaseFirestore? firestore,
    CouponPushSender? sender,
    EventNotifier? events,
  })  : _firestore = firestore,
        _sender = sender ?? _defaultSender,
        _events = sender == null ? (events ?? EventNotifier.instance) : events;

  /// Secure path; null only when a test injects its own [CouponPushSender].
  final EventNotifier? _events;

  final FirebaseFirestore? _firestore;
  final CouponPushSender _sender;

  // Created lazily on first real send: NotificationService touches
  // FirebaseAuth.instance in its constructor.
  static NotificationService? _service;

  static Future<void> _defaultSender({
    required String userId,
    required String title,
    required String body,
    required Map<String, String> data,
    required String type,
    List<String>? fcmTokens,
  }) async {
    _service ??= NotificationService();
    await _service!.createUserNotification(
      userId: userId,
      title: title,
      body: body,
      data: data,
      type: type,
      fcmTokens: fcmTokens,
    );
  }

  static ({String title, String body}) compose({
    required int delta,
    required String reason,
    required int newBalance,
  }) {
    final n = delta.abs();
    final title = delta >= 0 ? '🎟️ تم إضافة $n كوبون' : '🎟️ تم خصم $n كوبون';
    final r = reason.trim();
    final body =
        r.isEmpty ? 'رصيدك الآن: $newBalance' : 'السبب: $r • رصيدك الآن: $newBalance';
    return (title: title, body: body);
  }

  static Map<String, String> payload({
    required String userId,
    required int delta,
    required String reason,
    required int newBalance,
  }) =>
      {
        'screen': 'points_history',
        'points': delta.toString(),
        'reason': reason,
        'newBalance': newBalance.toString(),
        'inboxSaved': 'true',
        'userId': userId,
      };

  /// Reads users/{userId} for tokens, then sends. Never throws (logs instead).
  /// No-op when [delta] is 0.
  /// With [transactionId] (the `pointsTransactions` doc) the secure
  /// `notify-event` function verifies the change and notifies the child;
  /// without it (old queued entries) the legacy direct send is used.
  Future<void> notify({
    required String userId,
    required int delta,
    required String reason,
    required int newBalance,
    String? transactionId,
  }) async {
    if (delta == 0) return;
    final events = _events;
    if (transactionId != null && events != null) {
      await events.send(
        NotifyEvent.couponAdjusted,
        'pointsTransactions/$transactionId',
      );
      return;
    }
    try {
      final fs = _firestore ?? FirebaseFirestore.instance;
      var tokens = <String>[];
      try {
        final doc = await fs.collection('users').doc(userId).get();
        final data = doc.data();
        if (!NotificationPrefs.fromUserData(data).coupons) return;
        if (data != null) tokens = tokensFromUserData(data);
      } catch (e) {
        debugPrint('CouponNotifier: token lookup failed: $e');
      }
      final c = compose(delta: delta, reason: reason, newBalance: newBalance);
      await _sender(
        userId: userId,
        title: c.title,
        body: c.body,
        data: payload(
            userId: userId,
            delta: delta,
            reason: reason,
            newBalance: newBalance),
        type: 'coupon_update',
        fcmTokens: tokens.isEmpty ? null : tokens,
      );
    } catch (e) {
      debugPrint('CouponNotifier: notify failed: $e');
    }
  }
}

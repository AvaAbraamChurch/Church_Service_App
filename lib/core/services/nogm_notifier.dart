import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/nogm/nogm_models.dart';
import '../models/notification_prefs.dart';
import '../utils/fcm_tokens.dart';
import 'notification_service.dart';

typedef NogmPushSender =
    Future<void> Function({
      required String userId,
      required String title,
      required String body,
      required Map<String, String> data,
      required String type,
      List<String>? fcmTokens,
    });

/// Push + inbox notifications for «نجم الميلاد»: the Eid switch, a newly
/// published quiz and manual night reminders. Never throws.
class NogmNotifier {
  NogmNotifier({FirebaseFirestore? firestore, NogmPushSender? sender})
    : _firestore = firestore,
      _sender = sender ?? _defaultSender;

  final FirebaseFirestore? _firestore;
  final NogmPushSender _sender;

  // Created lazily: NotificationService touches FirebaseAuth in its constructor.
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

  static String _date(DateTime d) => '${d.day}/${d.month}';

  static String _time(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  static ({String title, String body}) eidEnabledMessage(NogmSeason s) => (
    title: '⭐ اتفتح حضور قداس العيد',
    body: 'سجّل حضورك في قداس العيد وخد نجوم بونص في ${s.title}.',
  );

  static ({String title, String body}) quizMessage({
    required String title,
    DateTime? opensAt,
  }) => (
    title: '📝 مسابقة جديدة في نجم الميلاد',
    body: opensAt == null
        ? '$title — ادخل وحلّ قبل ما الوقت يخلص!'
        : '$title — بتفتح ${_date(opensAt)} الساعة ${_time(opensAt)}.',
  );

  static ({String title, String body}) nightReminderMessage({
    required String title,
    DateTime? at,
  }) => (
    title: '🕯️ تذكير: $title',
    body: at == null
        ? 'متنساش تحضر السهرة وتاخد نجومك!'
        : 'السهرة يوم ${_date(at)} — متنساش تحضر وتاخد نجومك!',
  );

  static ({String title, String body}) newHymnMessage({
    required String title,
  }) => (
    title: '🎶 لحن جديد في نجم الميلاد',
    body: '«$title» — احفظه وسمّعه لخادمك وخد نجومك!',
  );

  /// Sent to a child when a servant records [item] for them.
  static ({String title, String body}) recordedMessage(NogmItem item) {
    final stars = item.stars > 0 ? ' و+${item.stars} نجمة اتضافت ليك' : '';
    return item.kind == NogmItem.hymn
        ? (
            title: '🎉 برافو! حفظت اللحن',
            body: 'اتسجل إنك حفظت «${item.title}»$stars.',
          )
        : (
            title: '✅ اتسجل حضورك',
            body: 'اتسجل حضورك في «${item.title}»$stars.',
          );
  }

  /// Sends to one child (if they keep «نجم الميلاد» notifications on).
  /// Returns whether it was sent.
  Future<bool> notifyChild(
    String childId, {
    required String title,
    required String body,
    Map<String, String> data = const {},
  }) async {
    try {
      final fs = _firestore ?? FirebaseFirestore.instance;
      final doc = await fs.collection('users').doc(childId).get();
      final d = doc.data();
      if (d == null || !NotificationPrefs.fromUserData(d).nogm) return false;
      final tokens = tokensFromUserData(d);
      await _sender(
        userId: childId,
        title: title,
        body: body,
        data: {'screen': 'nogm', 'userId': childId, ...data},
        type: 'nogm',
        fcmTokens: tokens.isEmpty ? null : tokens,
      );
      return true;
    } catch (e) {
      debugPrint('NogmNotifier: notifyChild $childId failed: $e');
      return false;
    }
  }

  /// Sends to every child, or only children of [classes]. Returns how many
  /// sends succeeded.
  Future<int> notifyChildren({
    required String title,
    required String body,
    List<String>? classes,
    Map<String, String> data = const {},
  }) async {
    var ok = 0;
    try {
      final fs = _firestore ?? FirebaseFirestore.instance;
      final snap = await fs
          .collection('users')
          .where('userType', isEqualTo: 'CH')
          .get();
      for (final doc in snap.docs) {
        final d = doc.data();
        if (classes != null &&
            classes.isNotEmpty &&
            !classes.contains((d['userClass'] ?? '').toString().trim())) {
          continue;
        }
        if (!NotificationPrefs.fromUserData(d).nogm) continue;
        final tokens = tokensFromUserData(d);
        try {
          await _sender(
            userId: doc.id,
            title: title,
            body: body,
            data: {'screen': 'nogm', 'userId': doc.id, ...data},
            type: 'nogm',
            fcmTokens: tokens.isEmpty ? null : tokens,
          );
          ok++;
        } catch (e) {
          debugPrint('NogmNotifier: send to ${doc.id} failed: $e');
        }
      }
    } catch (e) {
      debugPrint('NogmNotifier: notifyChildren failed: $e');
    }
    return ok;
  }
}

import 'package:cloud_firestore/cloud_firestore.dart';

/// Which optional push notifications a user wants, stored on their own
/// `users/{uid}.notificationPrefs` (users may edit their own doc). Missing
/// keys mean "on". Senders that honour it: coupons (CouponNotifier) and
/// «نجم الميلاد» (NogmNotifier), and the weekly absence alerts to servants
/// (supabase/functions/absence-alerts) and its monthly «المواظبين» report
/// (`regulars`). Church-wide announcements always go out.
class NotificationPrefs {
  final bool coupons;
  final bool nogm;
  final bool absence;
  final bool regulars;

  const NotificationPrefs({
    this.coupons = true,
    this.nogm = true,
    this.absence = true,
    this.regulars = true,
  });

  factory NotificationPrefs.fromUserData(Map<String, dynamic>? user) {
    final p = user?['notificationPrefs'];
    if (p is! Map) return const NotificationPrefs();
    return NotificationPrefs(
      coupons: p['coupons'] != false,
      nogm: p['nogm'] != false,
      absence: p['absence'] != false,
      regulars: p['regulars'] != false,
    );
  }

  NotificationPrefs copyWith({
    bool? coupons,
    bool? nogm,
    bool? absence,
    bool? regulars,
  }) => NotificationPrefs(
    coupons: coupons ?? this.coupons,
    nogm: nogm ?? this.nogm,
    absence: absence ?? this.absence,
    regulars: regulars ?? this.regulars,
  );

  Map<String, bool> toMap() => {
    'coupons': coupons,
    'nogm': nogm,
    'absence': absence,
    'regulars': regulars,
  };

  static Future<void> save(
    String uid,
    NotificationPrefs p, {
    FirebaseFirestore? firestore,
  }) => (firestore ?? FirebaseFirestore.instance)
      .collection('users')
      .doc(uid)
      .set({'notificationPrefs': p.toMap()}, SetOptions(merge: true));
}

import 'package:church/core/services/coupon_notification_router.dart';
import 'package:church/modules/Notifications/push_tap_router.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => CouponNotificationRouter.canOpenOther = PushTapRouter.handles);

  test(
    'a foreground push keeps where to go through the local notification',
    () {
      final data = {'type': 'liturgy', 'screen': 'liturgy', 'noteId': 'n1'};
      final payload = CouponNotificationRouter.payloadForData(data);
      expect(payload, startsWith('push:'));
      expect(CouponNotificationRouter.dataFromPayload(payload), data);
    },
  );

  test('coupons keep their own payload; plain announcements have none', () {
    expect(
      CouponNotificationRouter.payloadForData({
        'type': 'coupon_update',
        'userId': 'k',
      }),
      'coupon_update:k',
    );
    expect(
      CouponNotificationRouter.payloadForData({'type': 'announcement'}),
      isNull,
    );
  });

  test('every interaction type is tappable', () {
    for (final s in [
      'messages',
      'hymn_review',
      'hymns',
      'attendance_requests',
      'orders',
      'lessons',
      'liturgy',
    ]) {
      expect(PushTapRouter.handles({'screen': s}), isTrue, reason: s);
    }
  });

  test('absence alert push is tappable and keeps its family', () {
    final data = {
      'type': 'absence_alert',
      'userClass': 'أسرة مارمرقس',
      'userGender': 'M',
      'week': '2026-11-28',
      'inboxSaved': 'true',
    };
    expect(PushTapRouter.handles(data), isTrue);
    final payload = CouponNotificationRouter.payloadForData(data);
    expect(CouponNotificationRouter.dataFromPayload(payload), data);
  });
}

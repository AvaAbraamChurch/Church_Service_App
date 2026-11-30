import 'package:church/modules/Notifications/notifications_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('day labels', () {
    final now = DateTime(2026, 12, 1, 10);
    expect(NotificationsScreenDays.label(DateTime(2026, 12, 1, 0, 5), now), 'اليوم');
    expect(NotificationsScreenDays.label(DateTime(2026, 11, 30, 23), now), 'أمس');
    expect(NotificationsScreenDays.label(DateTime(2026, 11, 20), now), '20/11/2026');
  });
}

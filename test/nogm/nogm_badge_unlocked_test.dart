import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:church/modules/Home/Nogm/nogm_badge_unlocked_screen.dart';
import 'package:church/modules/Home/Nogm/nogm_celebration_store.dart';

void main() {
  testWidgets('shows the stars, coupons and pops on confirm', (t) async {
    var closed = false;
    await t.pumpWidget(
      MaterialApp(
        home: NogmBadgeUnlockedScreen(
          childName: 'مينا',
          starTarget: 100,
          coupons: 25,
          onDone: () => closed = true,
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 900));
    expect(find.text('مبروك يا مينا! وصلت لنجم الميلاد 🌟'), findsOneWidget);
    expect(find.text('100 / 100 نجمة مكتملة'), findsOneWidget);
    expect(find.text('+25 كوبون بركة'), findsOneWidget);
    await t.tap(find.byKey(const Key('nogm-badge-done')));
    expect(closed, isTrue);
  });

  test('the in-memory store remembers a celebration once', () async {
    final s = MemoryCelebrationStore();
    expect(await s.seen('k'), isFalse);
    await s.markSeen('k');
    expect(await s.seen('k'), isTrue);
  });
}

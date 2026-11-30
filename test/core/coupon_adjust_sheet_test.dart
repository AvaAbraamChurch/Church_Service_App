import 'package:church/modules/Coupons/widgets/coupon_adjust_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pump(
    WidgetTester t, {
    void Function(int, String)? onCorrection,
    required void Function(int, String) onSubmit,
    int? remaining,
  }) async {
    t.view.physicalSize = const Size(900, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CouponAdjustSheet(
              title: 'مينا',
              remainingThisWeek: remaining,
              balance: 50,
              loadHistory: null,
              onSubmit: onSubmit,
              onCorrection: onCorrection,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('no switch when the screen does not support corrections', (
    t,
  ) async {
    await pump(t, onSubmit: (_, __) {});
    expect(find.byKey(const Key('coupon_correction_switch')), findsNothing);
  });

  testWidgets('a correction ignores the weekly limit and is tagged', (t) async {
    (int, String)? got;
    var normal = 0;
    await pump(
      t,
      remaining: 0,
      onSubmit: (_, __) => normal++,
      onCorrection: (d, r) => got = (d, r),
    );
    await t.enterText(find.byKey(const Key('coupon_amount_field')), '5');
    await t.pump();
    expect(find.textContaining('وصل للحد الأسبوعي'), findsOneWidget);

    await t.tap(find.byKey(const Key('coupon_correction_switch')));
    await t.pump();
    expect(find.textContaining('وصل للحد الأسبوعي'), findsNothing);

    await t.tap(find.text('القداس'));
    await t.pump();
    await t.tap(find.text('حفظ'));
    expect(got, (5, 'تصحيح: القداس'));
    expect(normal, 0);
  });

  testWidgets('without the switch a normal save still goes to onSubmit', (
    t,
  ) async {
    (int, String)? got;
    await pump(t, onSubmit: (d, r) => got = (d, r), onCorrection: (_, __) {});
    await t.enterText(find.byKey(const Key('coupon_amount_field')), '10');
    await t.tap(find.text('الألحان'));
    await t.pump();
    await t.tap(find.text('حفظ'));
    expect(got, (10, 'الألحان'));
  });
}

import 'package:church/core/blocs/coupons/family_coupons_state.dart';
import 'package:church/modules/Coupons/widgets/coupon_adjust_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) => MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );

CouponAdjustSheet _sheet({
  int? remaining,
  int? balance,
  Future<List<CouponHistoryEntry>> Function()? history,
  void Function(int, String)? onSubmit,
}) =>
    CouponAdjustSheet(
      title: 'مينا',
      remainingThisWeek: remaining,
      balance: balance,
      loadHistory: history,
      onSubmit: onSubmit ?? (_, __) {},
    );

bool _saveEnabled(WidgetTester t) =>
    t.widget<FilledButton>(find.byType(FilledButton)).onPressed != null;

void main() {
  setUp(() {});

  testWidgets('save disabled until amount and reason', (t) async {
    await t.binding.setSurfaceSize(const Size(800, 1600));
    await t.pumpWidget(_wrap(_sheet()));
    expect(_saveEnabled(t), isFalse);
    await t.enterText(find.byKey(const Key('coupon_amount_field')), '4');
    await t.pump();
    expect(_saveEnabled(t), isFalse);
    await t.tap(find.text('سلوك'));
    await t.pump();
    expect(_saveEnabled(t), isTrue);
  });

  testWidgets('quick amount and chip submit addition', (t) async {
    await t.binding.setSurfaceSize(const Size(800, 1600));
    int? d;
    String? r;
    await t.pumpWidget(_wrap(_sheet(onSubmit: (a, b) {
      d = a;
      r = b;
    })));
    await t.tap(find.widgetWithText(ActionChip, '10'));
    await t.tap(find.text('القداس'));
    await t.pump();
    await t.tap(find.text('حفظ'));
    expect(d, 10);
    expect(r, 'القداس');
  });

  testWidgets('deduction submits negative', (t) async {
    await t.binding.setSurfaceSize(const Size(800, 1600));
    int? d;
    String? r;
    await t.pumpWidget(_wrap(_sheet(onSubmit: (a, b) {
      d = a;
      r = b;
    })));
    await t.tap(find.text('خصم'));
    await t.pump();
    await t.enterText(find.byKey(const Key('coupon_amount_field')), '3');
    await t.enterText(find.byKey(const Key('coupon_reason_field')), 'تأخير');
    await t.pump();
    await t.tap(find.text('حفظ'));
    expect(d, -3);
    expect(r, 'تأخير');
  });

  testWidgets('addition over remaining shows warning and blocks', (t) async {
    await t.binding.setSurfaceSize(const Size(800, 1600));
    await t.pumpWidget(_wrap(_sheet(remaining: 4)));
    await t.enterText(find.byKey(const Key('coupon_amount_field')), '5');
    await t.tap(find.text('سلوك'));
    await t.pump();
    expect(find.text('وصل للحد الأسبوعي — المتبقي 4 كوبون'), findsOneWidget);
    expect(_saveEnabled(t), isFalse);
  });

  testWidgets('deduction over balance blocks', (t) async {
    await t.binding.setSurfaceSize(const Size(800, 1600));
    await t.pumpWidget(_wrap(_sheet(balance: 2)));
    await t.tap(find.text('خصم'));
    await t.pump();
    await t.enterText(find.byKey(const Key('coupon_amount_field')), '5');
    await t.tap(find.text('سلوك'));
    await t.pump();
    expect(find.text('الرصيد لا يكفي للخصم'), findsOneWidget);
    expect(_saveEnabled(t), isFalse);
  });

  testWidgets('history renders entries', (t) async {
    await t.binding.setSurfaceSize(const Size(800, 1600));
    await t.pumpWidget(_wrap(_sheet(history: () async => [
          CouponHistoryEntry(
              createdAt: DateTime(2026, 11, 13),
              points: 5,
              reason: 'القداس',
              adjustedByName: 'أبانوب'),
          CouponHistoryEntry(
              createdAt: DateTime(2026, 11, 6),
              points: -2,
              reason: 'تأخير',
              adjustedByName: 'أبانوب'),
        ])));
    await t.pumpAndSettle();
    expect(find.text('آخر الحركات'), findsOneWidget);
    expect(find.textContaining('تأخير'), findsOneWidget);
    expect(find.textContaining('القداس'), findsWidgets);
  });
}

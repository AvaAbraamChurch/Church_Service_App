import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/statistics/statistics_calculator.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:church/core/utils/service_enum.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:church/core/constants/strings.dart' as s;
import 'package:church/modules/Statistics/statistics_screen.dart';
import 'package:church/modules/Statistics/widgets/detail_table.dart';
import 'package:church/modules/Statistics/widgets/kpi_cards.dart';
import 'package:church/modules/Statistics/widgets/month_bar.dart';
import 'package:church/modules/Statistics/widgets/needs_visit_list.dart';
import 'package:church/modules/Statistics/widgets/weekly_chart.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

UserModel kid(String id, String name, {String? phone}) => UserModel(
      id: id,
      shortId: id,
      fullName: name,
      username: id,
      email: '$id@x.com',
      userType: UserType.child,
      gender: Gender.male,
      userClass: 'X',
      serviceType: ServiceType.values.first,
      phoneNumber: phone,
    );

Widget wrap(Widget w) => MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: SingleChildScrollView(child: w)),
      ),
    );

MonthStats stats({double? rate, List<ChildRow> rows = const []}) => MonthStats(
      attendanceRate: rate,
      childCount: rows.length,
      mostAttendedType: rate == null ? null : s.holyMass,
      lowestChild: rows.isEmpty ? null : rows.first.child,
      weeks: const [],
      needsVisit: const [],
      topCoupons: const [],
      rows: rows,
    );

void main() {
  testWidgets('KpiCards shows dash for null rate', (t) async {
    await t.pumpWidget(wrap(KpiCards(stats: stats(rate: null))));
    expect(find.text('—'), findsWidgets);
    expect(find.text('نسبة الحضور'), findsOneWidget);
    expect(find.text('عدد المخدومين'), findsOneWidget);
    expect(find.text('أكثر نوع حضور'), findsOneWidget);
  });

  testWidgets('KpiCards shows NN% for rate', (t) async {
    await t.pumpWidget(wrap(KpiCards(stats: stats(rate: 0.756))));
    expect(find.text('76%'), findsOneWidget);
  });

  testWidgets('NeedsVisitList empty state', (t) async {
    await t.pumpWidget(wrap(NeedsVisitList(
      children: const [],
      onCall: (_) {},
      onVisit: (_) {},
    )));
    expect(find.text('لا يوجد أحد محتاج افتقاد 🎉'), findsOneWidget);
  });

  testWidgets('NeedsVisitList hides call without phone and visit when null',
      (t) async {
    await t.pumpWidget(wrap(NeedsVisitList(
      children: [kid('a', 'أ', phone: '0100'), kid('b', 'ب')],
      onCall: (_) {},
      onVisit: null,
    )));
    expect(find.text('اتصال'), findsOneWidget);
    expect(find.text('افتقاد'), findsNothing);
  });

  testWidgets('DetailTable renders one row per child', (t) async {
    final rows = [
      for (final n in ['أحمد', 'بيشوي', 'جورج'])
        ChildRow(
          child: kid(n, n),
          presentByType: {for (final ty in kStatsAttendanceTypes) ty: 1},
          visits: 2,
        ),
    ];
    await t.pumpWidget(wrap(DetailTable(rows: rows)));
    expect(find.text('أحمد'), findsOneWidget);
    expect(find.text('بيشوي'), findsOneWidget);
    expect(find.text('جورج'), findsOneWidget);
    expect(find.byType(DataRow), findsNothing); // custom rows, not DataTable
    for (final n in ['أحمد', 'بيشوي', 'جورج']) {
      expect(find.byKey(ValueKey('detail-row-$n')), findsOneWidget);
    }
  });

  testWidgets('MonthBar shows Arabic month and disables next', (t) async {
    var next = 0;
    await t.pumpWidget(wrap(MonthBar(
      year: 2026,
      month: 11,
      canGoNext: false,
      onPrev: () {},
      onNext: () => next++,
      onTap: () {},
    )));
    expect(find.text('نوفمبر 2026'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('month-next')));
    expect(next, 0);
    final btn = t.widget<IconButton>(find.byKey(const ValueKey('month-next')));
    expect(btn.onPressed, isNull);
  });

  testWidgets('MonthBar next enabled when canGoNext', (t) async {
    var next = 0;
    await t.pumpWidget(wrap(MonthBar(
      year: 2026,
      month: 3,
      canGoNext: true,
      onPrev: () {},
      onNext: () => next++,
      onTap: () {},
    )));
    expect(find.text('مارس 2026'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('month-next')));
    expect(next, 1);
  });

  testWidgets('MonthBar arrows: previous on the right pointing right, next on '
      'the left pointing left (RTL)', (t) async {
    await t.pumpWidget(wrap(MonthBar(
      year: 2026,
      month: 3,
      canGoNext: true,
      onPrev: () {},
      onNext: () {},
      onTap: () {},
    )));
    final prev = t.widget<IconButton>(find.byKey(const ValueKey('month-prev')));
    final next = t.widget<IconButton>(find.byKey(const ValueKey('month-next')));
    expect((prev.icon as Icon).icon, Icons.chevron_left_rounded);
    expect((next.icon as Icon).icon, Icons.chevron_right_rounded);
    // These glyphs mirror under RTL, so the rendered shapes are › and ‹.
    expect((prev.icon as Icon).icon!.matchTextDirection, isTrue);
    expect((next.icon as Icon).icon!.matchTextDirection, isTrue);
    expect(prev.tooltip, 'الشهر السابق');
    expect(next.tooltip, 'الشهر التالي');
    // Previous sits to the right of next in RTL.
    expect(
        t.getCenter(find.byKey(const ValueKey('month-prev'))).dx >
            t.getCenter(find.byKey(const ValueKey('month-next'))).dx,
        isTrue);
  });

  testWidgets('StatisticsBody keeps needs-visit when the month has no records',
      (t) async {
    final empty = MonthStats(
      attendanceRate: null,
      childCount: 1,
      mostAttendedType: null,
      lowestChild: null,
      weeks: const [],
      needsVisit: [kid('a', 'مينا', phone: '0100')],
      topCoupons: const [],
      rows: [
        ChildRow(
          child: kid('a', 'مينا'),
          presentByType: {for (final ty in kStatsAttendanceTypes) ty: 0},
          visits: 0,
        ),
      ],
    );
    expect(empty.isEmpty, isTrue);
    await t.pumpWidget(wrap(StatisticsBody(
      stats: empty,
      onCall: (_) {},
      onVisit: null,
      onExport: () {},
    )));
    expect(find.text('لا توجد بيانات لهذا الشهر'), findsOneWidget);
    expect(find.text('محتاجين افتقاد'), findsOneWidget);
    expect(find.text('مينا'), findsOneWidget);
    expect(find.text('اتصال'), findsOneWidget);
    expect(find.text('نسبة الحضور'), findsNothing);
    expect(find.text('التفاصيل'), findsNothing);
  });

  testWidgets('DetailTable shades cells by count', (t) async {
    ChildRow row(String id, int mass, int visits) => ChildRow(
          child: kid(id, id),
          presentByType: {
            for (final ty in kStatsAttendanceTypes)
              ty: ty == s.holyMass ? mass : 0,
          },
          visits: visits,
        );
    await t.pumpWidget(
        wrap(DetailTable(rows: [row('a', 4, 0), row('b', 2, 1)])));
    Color? colorOf(String key) => ((t.widget<Container>(
            find.byKey(ValueKey(key))).decoration) as BoxDecoration)
        .color;
    final high = colorOf('detail-cell-a-0')!;
    final low = colorOf('detail-cell-b-0')!;
    expect(high.a, greaterThan(low.a));
    expect(high.withValues(alpha: 1), kStatsTypeColors[0]);
    expect(colorOf('detail-cell-a-1'), isNull); // zero count unshaded
    expect(colorOf('detail-cell-b-visits'), isNotNull);
  });

  testWidgets('WeeklyChart draws one stacked bar per week', (t) async {
    final weeks = [
      for (var i = 0; i < 2; i++)
        WeekBar(label: 'أسبوع ${i + 1}', presentByType: {
          for (var k = 0; k < kStatsAttendanceTypes.length; k++)
            kStatsAttendanceTypes[k]: k + 1,
        }),
    ];
    await t.pumpWidget(wrap(WeeklyChart(weeks: weeks)));
    final chart = t.widget<BarChart>(find.byType(BarChart));
    expect(chart.data.barGroups.length, 2);
    for (final g in chart.data.barGroups) {
      expect(g.barRods.length, 1);
      final items = g.barRods.single.rodStackItems;
      expect(items.map((e) => e.color).toList(), kStatsTypeColors);
      expect(g.barRods.single.toY, 10);
      expect(items.last.toY, 10);
    }
  });

  testWidgets('MonthBar previous disabled at the earliest month', (t) async {
    await t.pumpWidget(wrap(MonthBar(
      year: 2026,
      month: 9,
      canGoNext: true,
      canGoPrev: false,
      onPrev: () {},
      onNext: () {},
      onTap: () {},
    )));
    final btn = t.widget<IconButton>(find.byKey(const ValueKey('month-prev')));
    expect(btn.onPressed, isNull);
  });

  testWidgets('KpiCards servants mode relabels the count', (t) async {
    await t.pumpWidget(
        wrap(KpiCards(stats: stats(rate: 0.5), servants: true)));
    expect(find.text('عدد الخدام'), findsOneWidget);
    expect(find.text('عدد المخدومين'), findsNothing);
  });
}

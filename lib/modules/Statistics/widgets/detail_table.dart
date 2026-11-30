import 'package:church/core/statistics/statistics_calculator.dart';
import 'package:church/modules/Statistics/widgets/weekly_chart.dart'
    show kStatsTypeColors;
import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:flutter/material.dart';

/// One row per child: name, present count per type, visits in the month.
class DetailTable extends StatelessWidget {
  final List<ChildRow> rows;
  const DetailTable({super.key, required this.rows});

  static const _headers = [...kStatsAttendanceTypes, 'افتقاد'];

  /// Neutral accent for the visits column.
  static const Color kVisitsColor = Color(0xFF64748B);

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 12, color: Colors.white);
    Widget cell(String t, {bool bold = false}) => SizedBox(
      width: 64,
      child: Text(
        t,
        textAlign: TextAlign.center,
        style: style.copyWith(
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
    );
    // Count cell shaded by count / column max, in the column's colour.
    Widget shaded(int count, int max, Color color, Key key) => Container(
      key: key,
      width: 64,
      margin: const EdgeInsets.symmetric(horizontal: 1),
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: count <= 0 || max <= 0
            ? null
            : color.withValues(alpha: 0.15 + 0.6 * (count / max)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text('$count', textAlign: TextAlign.center, style: style),
    );
    int colMax(int Function(ChildRow) f) =>
        rows.fold<int>(0, (m, r) => f(r) > m ? f(r) : m);
    final typeMax = [
      for (final t in kStatsAttendanceTypes)
        colMax((r) => r.presentByType[t] ?? 0),
    ];
    final visitsMax = colMax((r) => r.visits);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Stitch.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Column(
          children: [
            Row(
              children: [
                SizedBox(
                  width: 120,
                  child: Text(
                    'الاسم',
                    style: style.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                for (final h in _headers) cell(h, bold: true),
              ],
            ),
            const Divider(height: 12),
            for (final r in rows)
              Padding(
                key: ValueKey('detail-row-${r.child.id}'),
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    SizedBox(
                      width: 120,
                      child: Text(
                        r.child.fullName,
                        overflow: TextOverflow.ellipsis,
                        style: style,
                      ),
                    ),
                    for (var i = 0; i < kStatsAttendanceTypes.length; i++)
                      shaded(
                        r.presentByType[kStatsAttendanceTypes[i]] ?? 0,
                        typeMax[i],
                        kStatsTypeColors[i],
                        ValueKey('detail-cell-${r.child.id}-$i'),
                      ),
                    shaded(
                      r.visits,
                      visitsMax,
                      kVisitsColor,
                      ValueKey('detail-cell-${r.child.id}-visits'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

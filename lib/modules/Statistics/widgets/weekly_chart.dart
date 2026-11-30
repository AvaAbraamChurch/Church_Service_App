import 'package:church/core/statistics/statistics_calculator.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:flutter/material.dart';

/// Colors per attendance type: holy mass, Sunday school, hymns, Bible class.
const List<Color> kStatsTypeColors = [
  Color(0xFF0D9488),
  Color(0xFF0EA5E9),
  Color(0xFF8B5CF6),
  Color(0xFFF59E0B),
];

class WeeklyChart extends StatelessWidget {
  final List<WeekBar> weeks;
  const WeeklyChart({super.key, required this.weeks});

  /// One colored segment per attendance type, stacked in type order.
  static List<BarChartRodStackItem> _stack(WeekBar w) {
    final items = <BarChartRodStackItem>[];
    var from = 0.0;
    for (var t = 0; t < kStatsAttendanceTypes.length; t++) {
      final v = (w.presentByType[kStatsAttendanceTypes[t]] ?? 0).toDouble();
      items.add(BarChartRodStackItem(from, from + v, kStatsTypeColors[t]));
      from += v;
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    int total(WeekBar w) => kStatsAttendanceTypes.fold<int>(
      0,
      (s, t) => s + (w.presentByType[t] ?? 0),
    );
    final maxY = weeks.fold<int>(0, (m, w) => total(w) > m ? total(w) : m);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
      decoration: BoxDecoration(
        color: Stitch.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 200,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: BarChart(
                BarChartData(
                  maxY: (maxY == 0 ? 1 : maxY) * 1.2,
                  gridData: const FlGridData(
                    show: true,
                    drawVerticalLine: false,
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: const AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 28,
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (v, meta) {
                          final i = v.toInt();
                          if (i < 0 || i >= weeks.length) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              weeks[i].label,
                              style: const TextStyle(fontSize: 10),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < weeks.length; i++)
                      BarChartGroupData(
                        x: i,
                        barRods: [
                          BarChartRodData(
                            toY: total(weeks[i]).toDouble(),
                            width: 22,
                            borderRadius: BorderRadius.circular(3),
                            rodStackItems: _stack(weeks[i]),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            alignment: WrapAlignment.center,
            children: [
              for (var t = 0; t < kStatsAttendanceTypes.length; t++)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: kStatsTypeColors[t],
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      kStatsAttendanceTypes[t],
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

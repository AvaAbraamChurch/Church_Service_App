import 'package:church/core/statistics/statistics_calculator.dart';
import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:flutter/material.dart';

class KpiCards extends StatelessWidget {
  final MonthStats stats;

  /// Priest's الخدام mode: the count label becomes `عدد الخدام`.
  final bool servants;
  const KpiCards({super.key, required this.stats, this.servants = false});

  @override
  Widget build(BuildContext context) {
    final items = kpiItems(stats, servants: servants);
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.9,
      children: [for (final i in items) _Kpi(label: i.$1, value: i.$2)],
    );
  }
}

class _Kpi extends StatelessWidget {
  final String label;
  final String value;
  const _Kpi({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Stitch.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: Stitch.inkMuted,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

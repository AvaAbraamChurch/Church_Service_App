import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:flutter/material.dart';

class FamilyCouponsSummary extends StatelessWidget {
  final int total;
  final int children;
  final int weekly;

  const FamilyCouponsSummary({
    super.key,
    required this.total,
    required this.children,
    required this.weekly,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Stitch.card,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        child: Row(children: [
          _cell('إجمالي الكوبونات', total),
          _cell('عدد المخدومين', children),
          _cell('الموزع هذا الأسبوع', weekly),
        ]),
      ),
    );
  }

  Widget _cell(String label, int value) => Expanded(
        child: Column(children: [
          Text('$value',
              style: const TextStyle(
                  fontSize: 20, fontWeight: FontWeight.bold, color: Stitch.gold)),
          const SizedBox(height: 2),
          Text(label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: Stitch.inkMuted)),
        ]),
      );
}

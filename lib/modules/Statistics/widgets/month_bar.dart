import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:flutter/material.dart';

const List<String> kArabicMonths = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

String monthLabel(int year, int month) => '${kArabicMonths[month - 1]} $year';

/// `‹ نوفمبر 2026 ›` — the forward arrow is disabled on the current month, the
/// previous arrow at the earliest month, and the label opens the month picker.
class MonthBar extends StatelessWidget {
  final int year;
  final int month;
  final bool canGoNext;
  final bool canGoPrev;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onTap;

  const MonthBar({
    super.key,
    required this.year,
    required this.month,
    required this.canGoNext,
    this.canGoPrev = true,
    required this.onPrev,
    required this.onNext,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Stitch.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          // In RTL the first child is on the right. chevron_left/right have
          // matchTextDirection, so they mirror: chevron_left renders as ›
          // (previous, on the right) and chevron_right as ‹ (next, on the left).
          IconButton(
            key: const ValueKey('month-prev'),
            tooltip: 'الشهر السابق',
            icon: const Icon(Icons.chevron_left_rounded),
            color: Colors.white,
            onPressed: canGoPrev ? onPrev : null,
          ),
          Expanded(
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      monthLabel(year, month),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        fontFamily: 'Alexandria',
                      ),
                    ),
                    const Icon(
                      Icons.arrow_drop_down,
                      color: Colors.white,
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('month-next'),
            tooltip: 'الشهر التالي',
            icon: const Icon(Icons.chevron_right_rounded),
            color: Colors.white,
            onPressed: canGoNext ? onNext : null,
          ),
        ],
      ),
    );
  }
}

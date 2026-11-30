import 'package:church/core/statistics/statistics_calculator.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:flutter/material.dart';

class TopCoupons extends StatelessWidget {
  final List<CouponLeader> leaders;
  const TopCoupons({super.key, required this.leaders});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Stitch.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: leaders.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: Text('لا توجد بيانات لهذا الشهر',
                    style: TextStyle(color: Colors.white)),
              ),
            )
          : Column(
              children: [
                for (var i = 0; i < leaders.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 12,
                          backgroundColor: AppColors.accent,
                          child: Text('${i + 1}',
                              style: const TextStyle(
                                  fontSize: 12, color: Colors.white)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(leaders[i].child.fullName,
                              style: const TextStyle(
                                  color: Colors.white)),
                        ),
                        Text('${leaders[i].net}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: Colors.white)),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

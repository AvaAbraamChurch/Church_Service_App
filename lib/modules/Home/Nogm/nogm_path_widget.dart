import 'package:flutter/material.dart';

import '../../../core/models/nogm/nogm_award_math.dart';
import '../../../core/styles/colors.dart';

/// The child's journey: the cave at the bottom, three stations, and the star
/// at the top. Stations light up at 25 / 50 / 75 % of [starTarget]; the star
/// lights at 100 %.
class NogmPathWidget extends StatelessWidget {
  final int starPoints;
  final int starTarget;

  const NogmPathWidget({
    super.key,
    required this.starPoints,
    required this.starTarget,
  });

  static const _labels = [
    'مغارة بيت لحم (نقطة الانطلاق)',
    'محطة المجوس والهدايا',
    'محطة الرعاة والتسبيح',
    'محطة البشارة والرجاء',
    'نجم الميلاد الأكبر ⭐',
  ];

  /// Name of the station the child stands at now.
  static String currentLabel(int starPoints, int starTarget) =>
      _labels[stationIndex(starPoints, starTarget)];

  @override
  Widget build(BuildContext context) {
    final reached = stationIndex(starPoints, starTarget);
    final milestonePoints = starTarget > 0
        ? milestones(starTarget)
        : const <int>[];
    final starLit = starTarget > 0 && reached == 4;

    Widget node(int i) {
      final done = i <= reached;
      final current = i == reached;
      final icon = i == 0
          ? Icons.landscape_rounded
          : i == 4
          ? Icons.star_rounded
          : done
          ? Icons.verified_rounded
          : Icons.lock_rounded;
      final color = done
          ? (i == 4 ? AppColors.accent : AppColors.success)
          : AppColors.textOnDarkFaint;
      return Row(
        key: Key('nogm-node-$i-${done ? 'reached' : 'pending'}'),
        children: [
          Container(
            key: current ? Key('nogm-current-$i') : null,
            width: i == 4 ? 64 : 48,
            height: i == 4 ? 64 : 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done ? color.withValues(alpha: 0.18) : Colors.transparent,
              border: Border.all(color: color, width: current ? 3 : 1.5),
              boxShadow: (i == 4 && starLit)
                  ? [
                      BoxShadow(
                        color: AppColors.accent.withValues(alpha: 0.6),
                        blurRadius: 24,
                      ),
                    ]
                  : null,
            ),
            child: Icon(
              icon,
              key: (i == 4 && starLit) ? const Key('nogm-star-lit') : null,
              color: color,
              size: i == 4 ? 36 : 26,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _labels[i],
                  style: TextStyle(
                    color: done
                        ? AppColors.textOnDark
                        : AppColors.textOnDarkMuted,
                    fontWeight: current ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
                if (i == 0)
                  const Text(
                    'البداية المباركة • تم الوصول',
                    style: TextStyle(
                      color: AppColors.textOnDarkFaint,
                      fontSize: 12,
                    ),
                  )
                else if (milestonePoints.length == 4)
                  Text(
                    done
                        ? '${milestonePoints[i - 1]} نجمة • تم عبور المحطة ✓'
                        : '${milestonePoints[i - 1]} نجمة • تحتاج +${milestonePoints[i - 1] - starPoints} نجمة لفتحها',
                    style: TextStyle(
                      color: done
                          ? AppColors.success
                          : AppColors.textOnDarkFaint,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
    }

    Widget connector(int below) => Container(
      margin: const EdgeInsetsDirectional.only(start: 23),
      width: 2,
      height: 22,
      color: below <= reached ? AppColors.success : AppColors.border,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          starTarget > 0
              ? 'نجومك: $starPoints / $starTarget'
              : 'نجومك: $starPoints',
          style: const TextStyle(
            color: AppColors.textOnDark,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 4; i >= 0; i--) ...[node(i), if (i > 0) connector(i)],
      ],
    );
  }
}

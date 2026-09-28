import 'package:flutter/material.dart';

import '../core/styles/colors.dart';

/// A small gilded "coin" — the shared visual token for coupon points across
/// the app (Profile balance, Store balance and prices). Ties earning to
/// spending with one recognizable mark.
class CouponCoin extends StatelessWidget {
  final double size;
  const CouponCoin({super.key, this.size = 26});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const RadialGradient(
          center: Alignment(-0.3, -0.4),
          colors: [brown100, brown300, brown500],
          stops: [0.0, 0.55, 1.0],
        ),
        border: Border.all(
          color: brown100.withValues(alpha: 0.6),
          width: size * 0.045,
        ),
        boxShadow: [
          BoxShadow(
            color: brown900.withValues(alpha: 0.35),
            blurRadius: size * 0.14,
            offset: Offset(0, size * 0.06),
          ),
        ],
      ),
      child: Icon(
        Icons.star_rounded,
        size: size * 0.56,
        color: brown900.withValues(alpha: 0.5),
      ),
    );
  }
}

/// Coupon points shown as coin + value (+ optional "كوبون" unit).
class CouponPoints extends StatelessWidget {
  final int points;
  final double coinSize;
  final Color? valueColor;
  final bool showUnit;
  const CouponPoints({
    super.key,
    required this.points,
    this.coinSize = 26,
    this.valueColor,
    this.showUnit = true,
  });

  static String format(int n) => n.toString().replaceAllMapped(
        RegExp(r'(\d)(?=(\d{3})+$)'),
        (m) => '${m[1]},',
      );

  @override
  Widget build(BuildContext context) {
    final color = valueColor ?? Colors.white;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CouponCoin(size: coinSize),
        SizedBox(width: coinSize * 0.3),
        Text(
          format(points),
          style: TextStyle(
            fontFamily: 'Alexandria',
            fontWeight: FontWeight.bold,
            fontSize: coinSize * 0.7,
            color: color,
          ),
        ),
        if (showUnit) ...[
          SizedBox(width: coinSize * 0.18),
          Text(
            'كوبون',
            style: TextStyle(
              fontSize: coinSize * 0.42,
              color: color.withValues(alpha: 0.7),
            ),
          ),
        ],
      ],
    );
  }
}

/// Section header with a ✛ gold rule — the shared section divider so every
/// screen reads as one system.
class SectionHeader extends StatelessWidget {
  final String title;
  final Color color;
  final Color ruleColor;
  const SectionHeader(
    this.title, {
    super.key,
    this.color = AppColors.accent,
    this.ruleColor = AppColors.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: color,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Container(
            height: 1,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [ruleColor.withValues(alpha: 0.45), Colors.transparent],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        const Text('✛', style: TextStyle(color: AppColors.accentDark, fontSize: 13)),
      ],
    );
  }
}

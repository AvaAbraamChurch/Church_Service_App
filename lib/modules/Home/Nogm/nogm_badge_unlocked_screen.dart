import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/styles/colors.dart';
import 'nogm_style.dart';

/// Full-screen celebration shown once when the child reaches the star
/// (Stitch "فتح وسام نجم الميلاد").
class NogmBadgeUnlockedScreen extends StatefulWidget {
  final String childName;
  final int starTarget;
  final int coupons;
  final VoidCallback onDone;

  const NogmBadgeUnlockedScreen({
    super.key,
    required this.childName,
    required this.starTarget,
    required this.coupons,
    required this.onDone,
  });

  @override
  State<NogmBadgeUnlockedScreen> createState() =>
      _NogmBadgeUnlockedScreenState();
}

class _NogmBadgeUnlockedScreenState extends State<NogmBadgeUnlockedScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return NogmScaffold(
      title: 'وسام النجم',
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 12),
          Center(
            child: ScaleTransition(
              scale: CurvedAnimation(parent: _c, curve: Curves.elasticOut),
              child: Container(
                key: const Key('nogm-badge-star'),
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: nogmGold,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.accent.withValues(alpha: 0.45),
                      blurRadius: 40,
                    ),
                  ],
                ),
                child: Transform.rotate(
                  angle: math.pi / 12,
                  child: const Icon(
                    Icons.star_rounded,
                    size: 84,
                    color: AppColors.primaryDeep,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'مبروك يا ${widget.childName}! وصلت لنجم الميلاد 🌟',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.accent,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${widget.starTarget} / ${widget.starTarget} نجمة مكتملة',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textOnDark, fontSize: 16),
          ),
          const SizedBox(height: 20),
          NogmSection(
            icon: Icons.redeem_rounded,
            gradient: nogmGold,
            title: 'كوبونات هدية المذود',
            featured: true,
            children: [
              Text(
                '+${widget.coupons} كوبون بركة',
                style: const TextStyle(
                  color: AppColors.textOnDark,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'هتتصرف لك في آخر الموسم.',
                style: TextStyle(color: AppColors.textOnDarkMuted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          NogmGradientButton(
            key: const Key('nogm-badge-done'),
            label: 'تمام',
            icon: Icons.check_rounded,
            onPressed: widget.onDone,
          ),
        ],
      ),
    );
  }
}

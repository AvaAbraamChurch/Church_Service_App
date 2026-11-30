import 'package:church/core/blocs/coupons/family_coupons_state.dart';
import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:flutter/material.dart';

class ChildCouponTile extends StatelessWidget {
  final ChildCoupons item;
  final bool selecting;
  final bool selected;
  final VoidCallback onTap;

  const ChildCouponTile({
    super.key,
    required this.item,
    required this.selecting,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Stitch.card,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ListTile(
        onTap: onTap,
        leading: selecting
            ? Icon(selected ? Icons.check_circle : Icons.circle_outlined,
                color: Stitch.gold)
            : null,
        title: Text(item.child.fullName,
            style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontFamily: 'Alexandria',
                color: Colors.white)),
        subtitle: Text('المتبقي هذا الأسبوع: ${item.weeklyRemaining}',
            style: const TextStyle(color: Stitch.inkMuted)),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
              color: Stitch.gold.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12)),
          child: Text('${item.balance}',
              style: const TextStyle(
                  fontWeight: FontWeight.bold, fontSize: 16, color: Stitch.gold)),
        ),
      ),
    );
  }
}

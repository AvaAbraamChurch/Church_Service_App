import 'package:flutter/material.dart';

import '../../core/models/family_scope.dart';
import '../../core/models/user/user_model.dart';
import '../../core/services/active_family.dart';
import 'stitch_widgets.dart';

/// «الأسرة الحالية» chip for a servant in charge of several classes.
/// Renders nothing for everyone else.
class FamilySwitcherChip extends StatelessWidget {
  final UserModel user;

  /// Called with the newly chosen class after it has been saved.
  final void Function(String userClass) onSwitched;

  const FamilySwitcherChip({
    super.key,
    required this.user,
    required this.onSwitched,
  });

  String _label(String c) =>
      '$c — ${FamilyScope.ofUser(user).userGender == 'F' ? 'بنات' : 'بنين'}';

  Future<void> _pick(BuildContext context) async {
    final classes = ActiveFamily.classesOf(user);
    final chosen = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Stitch.ground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 18, 16, 8),
              child: Text(
                'اختار الأسرة اللي هتخدمها دلوقتي',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            for (final c in classes)
              ListTile(
                key: Key('family-opt-$c'),
                leading: Icon(
                  c == user.userClass
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: Stitch.gold,
                ),
                title: Text(
                  _label(c),
                  style: const TextStyle(color: Colors.white),
                ),
                subtitle: c == (user.homeClass ?? user.userClass)
                    ? const Text(
                        'أسرتك الأساسية',
                        style: TextStyle(color: Stitch.inkMuted),
                      )
                    : null,
                onTap: () => Navigator.of(ctx).pop(c),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (chosen == null || chosen == user.userClass) return;
    await ActiveFamily.select(user.id, chosen);
    onSwitched(chosen);
  }

  @override
  Widget build(BuildContext context) {
    if (!ActiveFamily.hasSeveral(user)) return const SizedBox.shrink();
    return InkWell(
      key: const Key('family-switcher'),
      borderRadius: BorderRadius.circular(999),
      onTap: () => _pick(context),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Stitch.gold.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Stitch.gold.withValues(alpha: 0.6)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.groups_rounded, size: 16, color: Stitch.gold),
            const SizedBox(width: 6),
            Text(
              _label(user.userClass),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Icon(Icons.expand_more_rounded, size: 18, color: Stitch.gold),
          ],
        ),
      ),
    );
  }
}

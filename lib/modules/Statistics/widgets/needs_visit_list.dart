import 'package:church/core/models/user/user_model.dart';
import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:flutter/material.dart';

class NeedsVisitList extends StatelessWidget {
  final List<UserModel> children;
  final void Function(UserModel) onCall;

  /// Null hides the visit button.
  final void Function(UserModel)? onVisit;

  const NeedsVisitList({
    super.key,
    required this.children,
    required this.onCall,
    required this.onVisit,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Stitch.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: children.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: Text('لا يوجد أحد محتاج افتقاد 🎉',
                    style: TextStyle(color: Colors.white)),
              ),
            )
          : Column(
              children: [
                for (final c in children)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(c.fullName,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white)),
                        ),
                        if ((c.phoneNumber ?? '').trim().isNotEmpty)
                          TextButton.icon(
                            onPressed: () => onCall(c),
                            icon: const Icon(Icons.phone_rounded, size: 18),
                            label: const Text('اتصال'),
                          ),
                        if (onVisit != null)
                          TextButton.icon(
                            onPressed: () => onVisit!(c),
                            icon: const Icon(Icons.home_rounded, size: 18),
                            label: const Text('افتقاد'),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

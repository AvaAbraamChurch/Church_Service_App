import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../core/styles/colors.dart';

/// «الأوسمة» row for the profile: the child's badges from
/// `users/{uid}/badges`. Takes no space when there are none.
class NogmBadgesRow extends StatelessWidget {
  final String userId;
  final FirebaseFirestore? firestore;

  const NogmBadgesRow({super.key, required this.userId, this.firestore});

  @override
  Widget build(BuildContext context) {
    final fs = firestore ?? FirebaseFirestore.instance;
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: fs
          .collection('users')
          .doc(userId)
          .collection('badges')
          .snapshots(),
      builder: (context, snap) {
        final docs = snap.data?.docs ?? const [];
        if (docs.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'الأوسمة',
                style: TextStyle(
                  color: AppColors.textOnDark,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final d in docs)
                    Chip(
                      avatar: const Icon(
                        Icons.star_rounded,
                        color: AppColors.accent,
                      ),
                      label: Text('${d.data()['title'] ?? 'وسام'}'),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

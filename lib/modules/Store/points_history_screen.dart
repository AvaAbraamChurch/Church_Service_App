import 'package:church/core/models/family_scope.dart';
import 'package:church/core/services/coupon_points_service.dart';
import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/styles/colors.dart';

/// Lets a servant/super servant/priest review a child's coupon points
/// history (every addition, deduction, and manual adjustment), not just the
/// current balance.
class PointsHistoryScreen extends StatelessWidget {
  final String childId;
  final String childName;

  /// Family of the child whose history is shown.
  final FamilyScope scope;

  PointsHistoryScreen({
    super.key,
    required this.childId,
    required this.childName,
    required this.scope,
    CouponPointsService? pointsService,
  }) : _pointsService = pointsService ?? CouponPointsService();

  final CouponPointsService _pointsService;

  bool _isAddition(String type) =>
      type == 'ADDITION' || type == 'MANUAL_ADDITION';

  String _reasonLabel(Map<String, dynamic> tx) {
    final reason = tx['reason']?.toString();
    if (reason != null && reason.isNotEmpty) return reason;
    switch (tx['type']) {
      case 'ADDITION':
        return 'إضافة نقاط';
      case 'DEDUCTION':
        return 'خصم نقاط (شراء)';
      case 'MANUAL_ADDITION':
        return 'تعديل يدوي (إضافة)';
      case 'MANUAL_DEDUCTION':
        return 'تعديل يدوي (خصم)';
      default:
        return 'تعديل نقاط';
    }
  }

  DateTime? _dateOf(Map<String, dynamic> tx) {
    final createdAt = tx['createdAt'];
    if (createdAt is Timestamp) return createdAt.toDate();
    if (createdAt is DateTime) return createdAt;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return StitchScaffold(
      appBar: AppBar(
        title: Text('سجل نقاط $childName'),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: _pointsService.watchUserTransactions(childId, scope: scope),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(child: CircularProgressIndicator(color: teal100));
          }
          if (snapshot.hasError) {
            // ignore: avoid_print
            debugPrint('PointsHistoryScreen error: ${snapshot.error}');
            final isMissingIndex = snapshot.error.toString().contains(
              'failed-precondition',
            );
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.error_outline, size: 48, color: red300),
                    const SizedBox(height: 12),
                    Text(
                      'حدث خطأ في تحميل السجل',
                      style: TextStyle(color: red300),
                      textAlign: TextAlign.center,
                    ),
                    if (isMissingIndex) ...[
                      const SizedBox(height: 8),
                      Text(
                        'يلزم إنشاء فهرس (index) في Firestore لمجموعة pointsTransactions',
                        style: TextStyle(color: red300, fontSize: 12),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ],
                ),
              ),
            );
          }

          final transactions = snapshot.data ?? [];

          if (transactions.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.receipt_long_outlined,
                    size: 64,
                    color: Colors.white.withValues(alpha: 0.4),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'لا يوجد سجل نقاط بعد',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: Colors.white.withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            itemCount: transactions.length,
            itemBuilder: (context, index) {
              final tx = transactions[index];
              final type = tx['type']?.toString() ?? '';
              final isAdded = _isAddition(type);
              final points = (tx['points'] is num)
                  ? (tx['points'] as num).abs().toInt()
                  : 0;
              final date = _dateOf(tx);
              final isFirst = index == 0;
              final isLast = index == transactions.length - 1;

              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 40,
                      child: Column(
                        children: [
                          Expanded(
                            child: Center(
                              child: Container(
                                width: 2,
                                color: isFirst
                                    ? Colors.transparent
                                    : colorScheme.outlineVariant,
                              ),
                            ),
                          ),
                          Container(
                            width: 16,
                            height: 16,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isAdded
                                  ? Colors.green.shade400
                                  : Colors.red.shade400,
                              boxShadow: [
                                BoxShadow(
                                  color:
                                      (isAdded ? Colors.green : Colors.red)
                                          .withValues(alpha: 0.4),
                                  blurRadius: 6,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Center(
                              child: Container(
                                width: 2,
                                color: isLast
                                    ? Colors.transparent
                                    : colorScheme.outlineVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Container(
                          decoration: BoxDecoration(
                            color: colorScheme.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: colorScheme.outlineVariant.withValues(
                                alpha: 0.5,
                              ),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.04),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: isAdded
                                      ? Colors.green.withValues(alpha: 0.12)
                                      : Colors.red.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  isAdded
                                      ? Icons.add_circle_outline
                                      : Icons.remove_circle_outline,
                                  color: isAdded
                                      ? Colors.green.shade600
                                      : Colors.red.shade600,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _reasonLabel(tx),
                                      key: const Key('points-reason'),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      date != null
                                          ? DateFormat(
                                              'd MMM y • hh:mm a',
                                              'ar',
                                            ).format(date)
                                          : '—',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: Colors.white
                                                .withValues(alpha: 0.65),
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                '${isAdded ? '+' : '-'}$points',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: isAdded
                                      ? Colors.green.shade600
                                      : Colors.red.shade600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

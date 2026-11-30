import 'package:church/core/styles/colors.dart';
import 'package:church/core/styles/button_themes.dart';
import 'package:church/core/styles/themeScaffold.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../core/blocs/club/club_cubit.dart';
import '../../core/models/club/club_subscription_info_model.dart';
import '../../core/models/club/club_subscription_request_model.dart';

class ClubSubscriptionAdminScreen extends StatefulWidget {
  const ClubSubscriptionAdminScreen({super.key});

  @override
  State<ClubSubscriptionAdminScreen> createState() => _ClubSubscriptionAdminScreenState();
}

class _ClubSubscriptionAdminScreenState extends State<ClubSubscriptionAdminScreen> {
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  SubscriptionRequestStatus? _filter;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController();
    _descriptionController = TextEditingController();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ClubCubit>();

    return DefaultTabController(
      length: 2,
      child: ThemedScaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: const Text('إدارة اشتراك النادي', style: TextStyle(color: Colors.white),),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.info_outline), text: 'المعلومات'),
              Tab(icon: Icon(Icons.how_to_reg_outlined), text: 'الطلبات'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _InfoTab(
              cubit: cubit,
              titleController: _titleController,
              descriptionController: _descriptionController,
            ),
            _RequestsTab(
              cubit: cubit,
              filter: _filter,
              onFilterChanged: (val) => setState(() => _filter = val),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoTab extends StatefulWidget {
  final ClubCubit cubit;
  final TextEditingController titleController;
  final TextEditingController descriptionController;

  const _InfoTab({
    required this.cubit,
    required this.titleController,
    required this.descriptionController,
  });

  @override
  State<_InfoTab> createState() => _InfoTabState();
}

class _InfoTabState extends State<_InfoTab> {
  bool _didLoadInfo = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return StreamBuilder<ClubSubscriptionInfo?>(
      stream: widget.cubit.clubSubscriptionInfoStream(),
      builder: (context, snapshot) {
        final info = snapshot.data;
        if (!_didLoadInfo && info != null) {
          widget.titleController.text = info.title;
          widget.descriptionController.text = info.description;
          _didLoadInfo = true;
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: widget.titleController,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'عنوان الاشتراك',
                border: OutlineInputBorder(),
                fillColor: Colors.white,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: widget.descriptionController,
              style: const TextStyle(color: Colors.white),
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'تفاصيل الاشتراك',
                border: OutlineInputBorder(),
                fillColor: Colors.white,
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () {
                  final title = widget.titleController.text.trim();
                  final description = widget.descriptionController.text.trim();
                  if (title.isEmpty || description.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: const Text('اكتب العنوان والتفاصيل أولاً'),
                        backgroundColor: Colors.orange.shade700,
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                    return;
                  }
                  widget.cubit.updateClubSubscriptionInfo(
                    title: title,
                    description: description,
                  );
                },
                icon: const Icon(Icons.save_outlined),
                label: const Text('حفظ المعلومات'),
              ),
            ),
            if (info?.updatedAt != null) ...[
              const SizedBox(height: 12),
              Text(
                'آخر تحديث: ${DateFormat('dd/MM/yyyy - hh:mm a').format(info!.updatedAt!)}',
                style: TextStyle(color: Colors.white60),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _RequestsTab extends StatelessWidget {
  final ClubCubit cubit;
  final SubscriptionRequestStatus? filter;
  final ValueChanged<SubscriptionRequestStatus?> onFilterChanged;

  const _RequestsTab({
    required this.cubit,
    required this.filter,
    required this.onFilterChanged,
  });

  @override
  Widget build(BuildContext context) {
    // One stream for all requests — filter & count client-side.
    return StreamBuilder<List<ClubSubscriptionRequest>>(
      stream: cubit.subscriptionRequestsStream(),
      builder: (context, snapshot) {
        final all      = snapshot.data ?? [];
        final pending  = all.where((r) => r.status == SubscriptionRequestStatus.pending).toList();
        final approved = all.where((r) => r.status == SubscriptionRequestStatus.approved).toList();

        final visible = switch (filter) {
          SubscriptionRequestStatus.pending  => pending,
          SubscriptionRequestStatus.approved => approved,
          _                                  => all,
        };

        return Column(
          children: [
            // ── Filter bar ───────────────────────────────────────────────
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _FilterChip(
                      label: 'الكل',
                      count: all.length,
                      selected: filter == null,
                      color: const Color(0xFF0D9488),
                      onTap: () => onFilterChanged(null),
                    ),
                    const SizedBox(width: 10),
                    _FilterChip(
                      label: 'قيد المراجعة',
                      count: pending.length,
                      selected: filter == SubscriptionRequestStatus.pending,
                      color: const Color(0xFFF59E0B),
                      onTap: () => onFilterChanged(SubscriptionRequestStatus.pending),
                    ),
                    const SizedBox(width: 10),
                    _FilterChip(
                      label: 'تمت الموافقة',
                      count: approved.length,
                      selected: filter == SubscriptionRequestStatus.approved,
                      color: const Color(0xFF10B981),
                      onTap: () => onFilterChanged(SubscriptionRequestStatus.approved),
                    ),
                  ],
                ),
              ),
            ),

            // ── List ─────────────────────────────────────────────────────
            Expanded(
              child: snapshot.connectionState == ConnectionState.waiting
                  ? const Center(child: CircularProgressIndicator())
                  : visible.isEmpty
                      ? _EmptyState(filter: filter)
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                          itemCount: visible.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (context, index) =>
                              _RequestCard(request: visible[index], cubit: cubit),
                        ),
            ),
          ],
        );
      },
    );
  }
}

// ── Filter chip ──────────────────────────────────────────────────────────────

class _FilterChip extends StatelessWidget {
  final String label;
  final int count;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? color : color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: selected ? color : color.withValues(alpha: 0.35),
            width: 1.5,
          ),
          boxShadow: selected
              ? [BoxShadow(color: color.withValues(alpha: 0.3), blurRadius: 8, offset: const Offset(0, 3))]
              : [],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : color,
                fontFamily: 'Alexandria',
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: selected ? Colors.white.withValues(alpha: 0.25) : color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: selected ? Colors.white : color,
                  fontFamily: 'Alexandria',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Request card ─────────────────────────────────────────────────────────────

class _RequestCard extends StatelessWidget {
  final ClubSubscriptionRequest request;
  final ClubCubit cubit;

  const _RequestCard({required this.request, required this.cubit});

  @override
  Widget build(BuildContext context) {
    final isPending = request.status == SubscriptionRequestStatus.pending;
    final statusColor = isPending ? const Color(0xFFF59E0B) : const Color(0xFF10B981);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 10, offset: const Offset(0, 3)),
        ],
        border: Border.all(color: statusColor.withValues(alpha: 0.25), width: 1.5),
      ),
      child: Column(
        children: [
          // ── Header row ───────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 46, height: 46,
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(color: statusColor.withValues(alpha: 0.3), width: 1.5),
                  ),
                  child: Icon(Icons.person_rounded, color: statusColor, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        request.childFullName.isNotEmpty ? request.childFullName : request.childName,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF134E4A),
                          fontFamily: 'Alexandria',
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Icon(Icons.class_rounded, size: 13, color: Colors.grey[500]),
                          const SizedBox(width: 4),
                          Text(
                            request.childClass,
                            style: TextStyle(fontSize: 12, color: Colors.grey[600], fontFamily: 'Alexandria'),
                          ),
                          const SizedBox(width: 10),
                          Icon(Icons.tag_rounded, size: 13, color: Colors.grey[500]),
                          const SizedBox(width: 4),
                          Text(
                            request.childShortId,
                            style: TextStyle(fontSize: 12, color: Colors.grey[600], fontFamily: 'Alexandria'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // Status badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: statusColor.withValues(alpha: 0.4), width: 1),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isPending ? Icons.hourglass_top_rounded : Icons.check_circle_rounded,
                        size: 13,
                        color: statusColor,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        request.status.labelAr,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: statusColor,
                          fontFamily: 'Alexandria',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ── Dates ────────────────────────────────────────────────────
          if (request.requestedAt != null || request.approvedAt != null)
            Container(
              margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.grey[50],
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  if (request.requestedAt != null) ...[
                    Icon(Icons.calendar_today_rounded, size: 13, color: Colors.grey[500]),
                    const SizedBox(width: 5),
                    Text(
                      'طلب: ${DateFormat('dd/MM/yyyy').format(request.requestedAt!)}',
                      style: TextStyle(fontSize: 12, color: Colors.grey[600], fontFamily: 'Alexandria'),
                    ),
                  ],
                  if (request.approvedAt != null) ...[
                    const SizedBox(width: 14),
                    Icon(Icons.check_rounded, size: 13, color: const Color(0xFF10B981)),
                    const SizedBox(width: 5),
                    Text(
                      'موافقة: ${DateFormat('dd/MM/yyyy').format(request.approvedAt!)}',
                      style: const TextStyle(fontSize: 12, color: Color(0xFF10B981), fontFamily: 'Alexandria'),
                    ),
                  ],
                ],
              ),
            ),

          // ── Approve button (pending only) ─────────────────────────────
          if (isPending)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => cubit.approveClubSubscriptionRequest(request: request),
                  style: FilledButton.styleFrom(
                    backgroundColor: readableFilled(const Color(0xFF0D9488)),
                    foregroundColor: onColorFor(readableFilled(const Color(0xFF0D9488))),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                  label: const Text('موافقة على الطلب', style: TextStyle(fontFamily: 'Alexandria', fontWeight: FontWeight.bold)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Empty state ───────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final SubscriptionRequestStatus? filter;
  const _EmptyState({this.filter});

  @override
  Widget build(BuildContext context) {
    final label = switch (filter) {
      SubscriptionRequestStatus.pending  => 'لا توجد طلبات قيد المراجعة',
      SubscriptionRequestStatus.approved => 'لا توجد طلبات موافق عليها',
      _                                  => 'لا توجد طلبات حالياً',
    };
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox_rounded, size: 64, color: Colors.white.withValues(alpha: 0.2)),
          const SizedBox(height: 14),
          Text(label, style: const TextStyle(color: Colors.white54, fontSize: 15, fontFamily: 'Alexandria')),
        ],
      ),
    );
  }
}

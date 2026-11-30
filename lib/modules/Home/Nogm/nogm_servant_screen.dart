import 'dart:async';
import '../../../core/services/nogm_notifier.dart';
import 'package:flutter/material.dart';

import '../../../core/models/family_scope.dart';
import '../../../core/models/nogm/nogm_models.dart';
import '../../../core/models/user/user_model.dart';
import '../../../core/repositories/nogm_repository.dart';
import '../../../core/styles/colors.dart';
import 'nogm_style.dart';

/// Servants mark, per child, that a hymn was memorised or that the child
/// attended a Koiak night / the Eid liturgy. Tap = record, tap again = undo.
/// A servant only sees the children of their own family.
class NogmServantScreen extends StatelessWidget {
  final UserModel user;
  final NogmSeason season;
  final NogmRepository? repository;

  /// Tells a child when something is recorded for them.
  final NogmNotifier? notifier;

  const NogmServantScreen({
    super.key,
    required this.user,
    required this.season,
    this.repository,
    this.notifier,
  });

  @override
  Widget build(BuildContext context) {
    final repo = repository ?? NogmRepository();
    final notify = notifier ?? NogmNotifier();
    return DefaultTabController(
      length: 2,
      child: NogmScaffold(
        title: 'تسجيل نجم الميلاد',
        subtitle: 'رصد مباشر • مسار نجم الميلاد',
        body: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: NogmGlassTabBar(
                tabs: [
                  Tab(key: Key('nogm-tab-hymns'), text: 'الألحان والتراتيل'),
                  Tab(key: Key('nogm-tab-attendance'), text: 'دفتر الحضور'),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: TabBarView(
                  children: [
                    _MarkTab(
                      user: user,
                      season: season,
                      repo: repo,
                      notifier: notify,
                      items: repo.watchHymns(season.id),
                      emptyText: 'الأدمن لسه مضافش ألحان للموسم',
                      pickLabel: 'اختر اللحن المطلوب تقييمه:',
                    ),
                    _MarkTab(
                      user: user,
                      season: season,
                      repo: repo,
                      notifier: notify,
                      items: repo.watchNights(
                        season.id,
                        includeEid: season.eidAttendanceEnabled,
                      ),
                      emptyText: 'الأدمن لسه مضافش سهرات للموسم',
                      pickLabel: 'اختر السهرة أو القداس:',
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MarkTab extends StatefulWidget {
  final UserModel user;
  final NogmSeason season;
  final NogmRepository repo;
  final NogmNotifier notifier;
  final Stream<List<NogmItem>> items;
  final String emptyText;
  final String pickLabel;

  const _MarkTab({
    required this.user,
    required this.season,
    required this.repo,
    required this.notifier,
    required this.items,
    required this.emptyText,
    required this.pickLabel,
  });

  @override
  State<_MarkTab> createState() => _MarkTabState();
}

class _MarkTabState extends State<_MarkTab> with AutomaticKeepAliveClientMixin {
  String? _itemId;
  String _query = '';
  final Set<String> _busy = {};

  @override
  bool get wantKeepAlive => true;

  late final FamilyScope? _scope = FamilyScope.restrictionFor(widget.user);

  Future<void> _toggle(NogmItem item, UserModel child, bool record) async {
    if (!_busy.add(child.id)) return;
    setState(() {});
    try {
      if (record) {
        final recorded = await widget.repo.recordEvent(
          season: widget.season,
          type: item.eventType,
          item: item,
          child: child,
          recordedBy: widget.user.id,
        );
        if (recorded) {
          final m = NogmNotifier.recordedMessage(item);
          unawaited(
            widget.notifier.notifyChild(child.id, title: m.title, body: m.body),
          );
        }
      } else {
        await widget.repo.undoEvent(
          season: widget.season,
          type: item.eventType,
          item: item,
          child: child,
          recordedBy: widget.user.id,
        );
      }
    } on NogmException catch (e) {
      _snack(e.messageAr);
    } catch (_) {
      _snack('تعذر الحفظ، تحقق من الاتصال وجرّب تاني');
    } finally {
      if (mounted) setState(() => _busy.remove(child.id));
    }
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return StreamBuilder<List<NogmItem>>(
      stream: widget.items,
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final items = snap.data!;
        if (items.isEmpty) {
          return Center(
            child: Text(
              widget.emptyText,
              style: const TextStyle(color: AppColors.textOnDarkMuted),
            ),
          );
        }
        final selected = items.firstWhere(
          (e) => e.id == _itemId,
          orElse: () => items.first,
        );
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 4, 0, 0),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  widget.pickLabel,
                  style: const TextStyle(
                    color: AppColors.textOnDarkMuted,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  for (final it in items)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        key: Key('nogm-item-${it.id}'),
                        label: Text(it.title),
                        selected: it.id == selected.id,
                        showCheckmark: false,
                        selectedColor: const Color(0xFFD3A34E),
                        labelStyle: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: it.id == selected.id
                              ? AppColors.primaryDeep
                              : AppColors.textOnDark,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        onSelected: (_) => setState(() => _itemId = it.id),
                      ),
                    ),
                ],
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFD3A34E).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: const Color(0xFFD3A34E).withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.workspace_premium_rounded,
                    color: Color(0xFFD3A34E),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${selected.title} — +${selected.stars} نجمة ⭐ · +${selected.coupons} كوبون 🎟️',
                      style: const TextStyle(
                        color: AppColors.accent,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            TextField(
              key: const Key('nogm-search'),
              onChanged: (v) => setState(() => _query = v.trim()),
              decoration: const InputDecoration(
                hintText: 'بحث عن اسم المخدوم…',
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(child: _children(selected)),
          ],
        );
      },
    );
  }

  Widget _children(NogmItem item) {
    return StreamBuilder<List<UserModel>>(
      stream: widget.repo.watchChildren(widget.user),
      builder: (context, kids) => StreamBuilder<Set<String>>(
        stream: widget.repo.watchRecordedChildIds(
          widget.season.id,
          item.id,
          scope: _scope,
        ),
        builder: (context, rec) {
          if (!kids.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final done = rec.data ?? const <String>{};
          final all = kids.data!;
          final children = _query.isEmpty
              ? all
              : all.where((c) => c.fullName.contains(_query)).toList();
          if (all.isEmpty) {
            return const Center(
              child: Text(
                'مفيش أطفال في أسرتك',
                style: TextStyle(color: AppColors.textOnDarkMuted),
              ),
            );
          }
          final doneCount = all.where((c) => done.contains(c.id)).length;
          return Column(
            children: [
              Container(
                key: const Key('nogm-progress'),
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: const Color(0xB3004D56),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$doneCount من أصل ${all.length} مخدوماً',
                      style: const TextStyle(
                        color: AppColors.textOnDark,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        minHeight: 8,
                        value: doneCount / all.length,
                        backgroundColor: Colors.white12,
                        color: const Color(0xFFD3A34E),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: [
                    for (final c in children)
                      _tile(item, c, done.contains(c.id)),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _tile(NogmItem item, UserModel child, bool checked) {
    final complete = FamilyScope.ofUser(child).isComplete;
    final busy = _busy.contains(child.id);
    return NogmMarkRow(
      key: Key('nogm-child-${child.id}'),
      name: child.fullName,
      checked: checked,
      busy: busy,
      status: checked ? 'مُرصد: +${item.stars} نجمة ⭐' : 'لم يُرصد بعد',
      warning: complete ? null : 'بيانات الأسرة ناقصة',
      onChanged: (!complete || busy) ? null : (v) => _toggle(item, child, v),
    );
  }
}

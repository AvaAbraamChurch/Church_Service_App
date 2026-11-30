import 'package:church/core/blocs/coupons/family_coupons_cubit.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/modules/Coupons/widgets/child_coupon_tile.dart';
import 'package:church/modules/Coupons/widgets/coupon_adjust_sheet.dart';
import 'package:church/modules/Coupons/widgets/family_coupons_summary.dart';
import 'package:flutter/material.dart';
import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class FamilyCouponsScreen extends StatelessWidget {
  final UserModel viewer;
  const FamilyCouponsScreen({super.key, required this.viewer});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => FamilyCouponsCubit(viewer: viewer)..load(),
      child: const _FamilyCouponsView(),
    );
  }
}

class _FamilyCouponsView extends StatelessWidget {
  const _FamilyCouponsView();

  void _openSheet(
    BuildContext context,
    FamilyCouponsCubit cubit,
    FamilyCouponsState state,
    List<ChildCoupons> targets,
  ) {
    if (targets.isEmpty || state.adjusting) return;
    final single = targets.length == 1 ? targets.first : null;
    final messenger = ScaffoldMessenger.of(context);
    Future<void> submit(
      BuildContext sheetCtx,
      int delta,
      String reason, {
      bool correction = false,
    }) async {
              Navigator.pop(sheetCtx);
              String msg;
              try {
                final r = await cubit.adjust(
                  childIds: targets.map((c) => c.child.id).toList(),
                  delta: delta,
                  reason: reason,
                  correction: correction,
                );
                if (r.busy) return;
                msg = _messageFor(r, single, delta);
                if (!cubit.isClosed && cubit.state.selecting) {
                  cubit.toggleSelecting();
                }
              } catch (_) {
                msg = 'تعذر الحفظ';
              }
              messenger.showSnackBar(SnackBar(content: Text(msg)));
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(sheetCtx).viewInsets.bottom,
          ),
          child: CouponAdjustSheet(
            title: single?.child.fullName ?? 'عدد المخدومين: ${targets.length}',
            remainingThisWeek: single?.weeklyRemaining,
            balance: single?.balance,
            loadHistory: single == null
                ? null
                : () => cubit.history(single.child.id),
            onCorrection: (delta, reason) =>
                submit(sheetCtx, delta, reason, correction: true),
            onSubmit: (delta, reason) => submit(sheetCtx, delta, reason),
          ),
        ),
      ),
    );
  }

  /// Single-child failures get the specific string; otherwise the summary.
  String _messageFor(AdjustResult r, ChildCoupons? single, int delta) {
    if (single != null && r.ok == 0) {
      if (r.capped > 0) {
        return 'وصل للحد الأسبوعي — المتبقي ${single.weeklyRemaining} كوبون';
      }
      if (r.insufficient > 0) return 'الرصيد لا يكفي للخصم';
      if (r.notFound > 0) return 'تعذر العثور على المخدوم';
    }
    return r.message;
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<FamilyCouponsCubit>();
    return BlocBuilder<FamilyCouponsCubit, FamilyCouponsState>(
      builder: (context, state) {
        final visible = state.visible;
        return Directionality(
          textDirection: TextDirection.rtl,
          child: StitchScaffold(
            appBar: StitchPageHeader(
              title: 'كوبونات المخدومين',
              subtitle: 'رصيد وتعديل كوبونات الأسرة',
              icon: Icons.confirmation_number_rounded,
              actions: [
                if (state.selecting)
                  TextButton(
                    onPressed: state.adjusting ? null : cubit.selectAll,
                    child: const Text(
                      'تحديد الكل',
                      style: TextStyle(color: Stitch.gold),
                    ),
                  ),
                TextButton(
                  onPressed: state.adjusting ? null : cubit.toggleSelecting,
                  child: Text(
                    state.selecting ? 'إلغاء' : 'تحديد',
                    style: const TextStyle(color: Stitch.gold),
                  ),
                ),
              ],
            ),
            bottomNavigationBar: state.selecting && state.selectedIds.isNotEmpty
                ? SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: FilledButton(
                        onPressed: state.adjusting
                            ? null
                            : () => _openSheet(
                                context,
                                cubit,
                                state,
                                state.children
                                    .where(
                                      (c) => state.selectedIds.contains(
                                        c.child.id,
                                      ),
                                    )
                                    .toList(),
                              ),
                        child: Text(
                          'إضافة / خصم (${state.selectedIds.length})',
                        ),
                      ),
                    ),
                  )
                : null,
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (state.families.length > 1)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: DropdownButtonFormField<FamilyOption>(
                      key: ValueKey(state.selected),
                      initialValue: state.selected,
                      items: [
                        for (final f in state.families)
                          DropdownMenuItem(value: f, child: Text(f.label)),
                      ],
                      onChanged: (f) {
                        if (f != null) cubit.selectFamily(f);
                      },
                      decoration: const InputDecoration(
                        filled: true,
                        fillColor: Color(0x14FFFFFF),
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                FamilyCouponsSummary(
                  total: state.totalCoupons,
                  children: state.childCount,
                  weekly: state.weeklyDistributed,
                ),
                if (state.adjusting) const LinearProgressIndicator(),
                const SizedBox(height: 8),
                TextField(
                  style: const TextStyle(color: Colors.white),
                  cursorColor: Stitch.gold,
                  onChanged: cubit.search,
                  decoration: const InputDecoration(
                    hintText: 'ابحث بالاسم',
                    prefixIcon: Icon(Icons.search),
                    filled: true,
                    fillColor: Color(0x14FFFFFF),
                    border: OutlineInputBorder(),
                  ),
                ),
                if (state.offline)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.amber[100],
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text('سيتم الحفظ والمزامنة عند عودة الاتصال'),
                  ),
                const SizedBox(height: 12),
                if (state.loading)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(
                      child: CircularProgressIndicator(color: teal600),
                    ),
                  )
                else if (state.error != null)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(child: Text(state.error!)),
                  )
                else
                  for (final c in visible)
                    ChildCouponTile(
                      item: c,
                      selecting: state.selecting,
                      selected: state.selectedIds.contains(c.child.id),
                      onTap: () => state.adjusting
                          ? null
                          : state.selecting
                          ? cubit.toggleChild(c.child.id)
                          : _openSheet(context, cubit, state, [c]),
                    ),
              ],
            ),
          ),
        );
      },
    );
  }
}

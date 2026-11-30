import 'package:church/core/blocs/attendance/attendance_cubit.dart';
import 'package:church/core/blocs/statistics/statistics_cubit.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:church/modules/Attendance/visits/visit_servant_view.dart';
import 'package:church/modules/Statistics/statistics_pdf_exporter.dart';
import 'package:church/modules/Statistics/widgets/detail_table.dart';
import 'package:church/modules/Statistics/widgets/kpi_cards.dart';
import 'package:church/modules/Statistics/widgets/month_bar.dart';
import 'package:church/modules/Statistics/widgets/needs_visit_list.dart';
import 'package:church/modules/Statistics/widgets/top_coupons.dart';
import 'package:church/modules/Statistics/widgets/weekly_chart.dart';
import 'package:church/shared/widgets.dart';
import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

class StatisticsScreen extends StatelessWidget {
  final UserModel viewer;

  /// Needed to open the visits screen (servants only). When null the visit
  /// button is hidden.
  final AttendanceCubit? attendanceCubit;

  const StatisticsScreen({
    super.key,
    required this.viewer,
    this.attendanceCubit,
  });

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => StatisticsCubit(viewer: viewer)..load(),
      child: _StatisticsView(viewer: viewer, attendanceCubit: attendanceCubit),
    );
  }
}

class _StatisticsView extends StatelessWidget {
  final UserModel viewer;
  final AttendanceCubit? attendanceCubit;
  const _StatisticsView({required this.viewer, required this.attendanceCubit});

  bool get _isPriest => viewer.userType == UserType.priest;

  Future<void> _call(BuildContext context, UserModel c) async {
    final phone = c.phoneNumber?.trim();
    if (phone == null || phone.isEmpty) return;
    final ok = await launchUrl(Uri(scheme: 'tel', path: phone));
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تعذر فتح الاتصال')));
    }
  }

  void _visit(BuildContext context, UserModel child) {
    if (attendanceCubit == null) return;
    // VisitServantView refetches its own users and cannot preselect a child,
    // so this only opens the visits screen.
    navigateTo(
      context,
      VisitServantView(
        users: [child],
        currentUser: viewer,
        attendanceCubit: attendanceCubit!,
      ),
    );
  }

  Future<void> _export(
    BuildContext context,
    StatisticsState state,
    MonthStats stats,
  ) async {
    try {
      await StatisticsPdfExporter.export(
        familyLabel: state.selected!.label,
        year: state.year,
        month: state.month,
        stats: stats,
        servants: state.userType == 'SV',
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('تعذر تصدير الملف')));
      }
    }
  }

  Future<void> _pickMonth(BuildContext context, StatisticsCubit cubit) async {
    final months = cubit.state.availableMonths;
    if (months.isEmpty) return;
    final picked = await showModalBottomSheet<(int, int)>(
      context: context,
      builder: (_) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final m in months)
              ListTile(
                title: Text(
                  monthLabel(m.$1, m.$2),
                  textAlign: TextAlign.center,
                ),
                selected: m.$1 == cubit.state.year && m.$2 == cubit.state.month,
                onTap: () => Navigator.pop(context, m),
              ),
          ],
        ),
      ),
    );
    if (picked != null) cubit.selectMonth(picked.$1, picked.$2);
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<StatisticsCubit>();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: StitchScaffold(
        appBar: const StitchPageHeader(
          title: 'الإحصائيات',
          icon: Icons.bar_chart_rounded,
        ),
        body: BlocBuilder<StatisticsCubit, StatisticsState>(
          builder: (context, state) {
            if (state.loading &&
                state.stats == null &&
                state.families.isEmpty) {
              return const Center(child: CircularProgressIndicator());
            }
            if (state.error != null && state.families.isEmpty) {
              return Center(
                child: Text(
                  state.error!,
                  style: const TextStyle(color: AppColors.textOnDark),
                ),
              );
            }
            if (state.families.isEmpty) {
              return const Center(
                child: Text(
                  'لا توجد بيانات لهذا الشهر',
                  style: TextStyle(color: AppColors.textOnDark),
                ),
              );
            }
            final stats = state.stats;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (state.families.length > 1) _familyPicker(state, cubit),
                if (_isPriest) _typeToggle(state, cubit),
                const SizedBox(height: 10),
                MonthBar(
                  year: state.year,
                  month: state.month,
                  canGoNext: state.canGoNext,
                  canGoPrev: state.canGoPrev,
                  onPrev: cubit.previousMonth,
                  onNext: cubit.nextMonth,
                  onTap: () => _pickMonth(context, cubit),
                ),
                const SizedBox(height: 14),
                if (state.loading)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (state.error != null)
                  Padding(
                    padding: const EdgeInsets.all(32),
                    child: Center(
                      child: Text(
                        state.error!,
                        style: const TextStyle(color: AppColors.textOnDark),
                      ),
                    ),
                  )
                else if (stats != null)
                  StatisticsBody(
                    stats: stats,
                    onCall: (c) => _call(context, c),
                    onVisit:
                        attendanceCubit != null &&
                            viewer.userType == UserType.servant &&
                            state.userType == 'CH'
                        ? (c) => _visit(context, c)
                        : null,
                    servants: state.userType == 'SV',
                    onExport: () => _export(context, state, stats),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _familyPicker(StatisticsState state, StatisticsCubit cubit) {
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Stitch.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: DropdownButton<FamilyOption>(
        isExpanded: true,
        underline: const SizedBox.shrink(),
        dropdownColor: Stitch.ground,
        iconEnabledColor: Colors.white,
        style: const TextStyle(color: Colors.white, fontFamily: 'Alexandria'),
        value: state.selected,
        items: [
          for (final f in state.families)
            DropdownMenuItem(value: f, child: Text(f.label)),
        ],
        onChanged: (f) {
          if (f != null) cubit.selectFamily(f);
        },
      ),
    );
  }

  Widget _typeToggle(StatisticsState state, StatisticsCubit cubit) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: SegmentedButton<String>(
        segments: const [
          ButtonSegment(value: 'CH', label: Text('المخدومين')),
          ButtonSegment(value: 'SV', label: Text('الخدام')),
        ],
        selected: {state.userType},
        onSelectionChanged: (s) => cubit.setUserType(s.first),
      ),
    );
  }
}

/// The sections under the month bar. Needs-visit is always shown (its window
/// reaches into the previous month); the other sections show an empty state
/// when the month has no data.
class StatisticsBody extends StatelessWidget {
  final MonthStats stats;
  final void Function(UserModel) onCall;
  final void Function(UserModel)? onVisit;
  final VoidCallback onExport;
  final bool servants;

  const StatisticsBody({
    super.key,
    required this.stats,
    required this.onCall,
    required this.onVisit,
    required this.onExport,
    this.servants = false,
  });

  static Widget _section(String title) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8, right: 4),
    child: Text(
      title,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: AppColors.textOnDark,
        fontFamily: 'Alexandria',
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (stats.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(
              child: Text(
                'لا توجد بيانات لهذا الشهر',
                style: TextStyle(color: AppColors.textOnDark),
              ),
            ),
          )
        else ...[
          KpiCards(stats: stats, servants: servants),
          _section('الحضور الأسبوعي'),
          WeeklyChart(weeks: stats.weeks),
        ],
        _section('محتاجين افتقاد'),
        NeedsVisitList(
          children: stats.needsVisit,
          onCall: onCall,
          onVisit: onVisit,
        ),
        if (!stats.isEmpty) ...[
          _section('أعلى 5 في الكوبونات'),
          TopCoupons(leaders: stats.topCoupons),
          _section('التفاصيل'),
          DetailTable(rows: stats.rows),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: onExport,
            icon: const Icon(Icons.picture_as_pdf_rounded),
            label: const Text('تصدير PDF'),
          ),
        ],
      ],
    );
  }
}

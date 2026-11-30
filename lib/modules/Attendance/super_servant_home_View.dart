import 'package:church/core/blocs/attendance/attendance_cubit.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:church/modules/Attendance/super_servant_view.dart';
import 'package:church/modules/Attendance/visits/visit_super_servant_view.dart';
import 'package:church/shared/widgets.dart';
import 'package:church/modules/Coupons/family_coupons_screen.dart';
import 'package:church/modules/Statistics/absent_children_screen.dart';
import 'package:church/modules/Statistics/statistics_screen.dart';
import 'package:church/modules/Notifications/send_notification_screen.dart';
import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:flutter/material.dart';

class SuperServantHomeView extends StatelessWidget {
  final AttendanceCubit cubit;
  final UserType userType;
  final Gender gender;

  const SuperServantHomeView({
    super.key,
    required this.cubit,
    required this.userType,
    required this.gender,
  });

  static const List<_AttendanceTypeDef> _types = [
    _AttendanceTypeDef(
      key: 'holy_mass',
      label: 'القداس',
      subtitle: 'تسجيل حضور القداس الإلهي',
      icon: Icons.church_rounded,
      gradient: [Color(0xFF0D9488), Color(0xFF0F766E)],
      pageIndex: 0,
    ),
    _AttendanceTypeDef(
      key: 'sunday_school',
      label: 'مدارس الأحد',
      subtitle: 'تسجيل حضور مدارس الأحد',
      icon: Icons.auto_stories_rounded,
      gradient: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
      pageIndex: 1,
    ),
    _AttendanceTypeDef(
      key: 'hymns',
      label: 'الألحان',
      subtitle: 'تسجيل حضور فصل الألحان',
      icon: Icons.music_note_rounded,
      gradient: [Color(0xFF8B5CF6), Color(0xFF7C3AED)],
      pageIndex: 2,
    ),
    _AttendanceTypeDef(
      key: 'bible',
      label: 'درس الكتاب',
      subtitle: 'تسجيل حضور درس الكتاب المقدس',
      icon: Icons.menu_book_rounded,
      gradient: [Color(0xFFF59E0B), Color(0xFFD97706)],
      pageIndex: 3,
    ),
    _AttendanceTypeDef(
      key: 'visit',
      label: 'الافتقاد',
      subtitle: 'تسجيل زيارات الافتقاد',
      icon: Icons.home_rounded,
      gradient: [Color(0xFF10B981), Color(0xFF059669)],
      pageIndex: 4,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      children: [
        // Greeting banner
        _GreetingBanner(cubit: cubit),
        const SizedBox(height: 24),

        // Section label
        StitchSectionLabel('أنواع الحضور'),

        // Attendance type cards
        ..._types.map(
          (t) => Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: _AttendanceCard(
              type: t,
              onTap: () {
                if (t.pageIndex == 4) {
                  navigateTo(context, VisitSuperServantView(
                    currentUser: cubit.currentUser!,
                    attendanceCubit: cubit,
                    users: cubit.users!,
                  ));
                } else {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => SuperServantView(
                        cubit,
                        pageIndex: t.pageIndex,
                      ),
                    ),
                  );
                }
              },
            ),
          ),
        ),
        // Coupons section
        StitchSectionLabel('الكوبونات'),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: _AttendanceCard(
            type: const _AttendanceTypeDef(
              key: 'family_coupons',
              label: 'كوبونات المخدومين',
              subtitle: 'إضافة وخصم الكوبونات وسجل الحركات',
              icon: Icons.card_giftcard_rounded,
              gradient: [Color(0xFFF59E0B), Color(0xFFD97706)],
              pageIndex: -1,
            ),
            onTap: () {
              final me = cubit.currentUser;
              if (me == null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('جارٍ تحميل بياناتك، حاول مرة أخرى'),
                  ),
                );
                return;
              }
              navigateTo(context, FamilyCouponsScreen(viewer: me));
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: _AttendanceCard(
            type: const _AttendanceTypeDef(
              key: 'statistics',
              label: 'الإحصائيات',
              subtitle: 'حضور وكوبونات أسرتك شهرياً',
              icon: Icons.bar_chart_rounded,
              gradient: [Color(0xFF0D9488), Color(0xFF0F766E)],
              pageIndex: -1,
            ),
            onTap: () {
              final me = cubit.currentUser;
              if (me == null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('جارٍ تحميل بياناتك، حاول مرة أخرى'),
                  ),
                );
                return;
              }
              navigateTo(
                context,
                StatisticsScreen(viewer: me, attendanceCubit: cubit),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: _AttendanceCard(
            type: const _AttendanceTypeDef(
              key: 'absent_children',
              label: 'الغايبين',
              subtitle: 'مين بقاله أسبوعين أو أكتر مش بيحضر',
              icon: Icons.person_off_rounded,
              gradient: [Color(0xFFEF4444), Color(0xFFDC2626)],
              pageIndex: -1,
            ),
            onTap: () {
              final me = cubit.currentUser;
              if (me == null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('جارٍ تحميل بياناتك، حاول مرة أخرى'),
                  ),
                );
                return;
              }
              navigateTo(context, AbsentChildrenScreen(viewer: me));
            },
          ),
        ),
        // Communication section
        StitchSectionLabel('التواصل'),
        _AttendanceCard(
          type: const _AttendanceTypeDef(
            key: 'send_notification',
            label: 'إرسال إشعار',
            subtitle: 'اكتب إشعاراً وأرسله لمن تخدمهم',
            icon: Icons.campaign_rounded,
            gradient: [Color(0xFFEC4899), Color(0xFFDB2777)],
            pageIndex: -1,
          ),
          onTap: () {
            final me = cubit.currentUser;
            if (me == null) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('جارٍ تحميل بياناتك، حاول مرة أخرى'),
                ),
              );
              return;
            }
            navigateTo(context, SendNotificationScreen(sender: me));
          },
        ),
      ],
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// Data class & Shared UI (identical to priest_home_view.dart)
// ════════════════════════════════════════════════════════════════════════════
class _AttendanceTypeDef {
  final String key, label, subtitle;
  final IconData icon;
  final List<Color> gradient;
  final int pageIndex;

  const _AttendanceTypeDef({
    required this.key,
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.gradient,
    required this.pageIndex,
  });
}

class _GreetingBanner extends StatelessWidget {
  final AttendanceCubit cubit;
  const _GreetingBanner({required this.cubit});

  @override
  Widget build(BuildContext context) => StitchBanner(
    title: 'أهلاً، ${cubit.currentUser?.fullName ?? 'الخادم'} 👋',
    subtitle: 'اختر نوع الحضور لتسجيله',
    icon: Icons.how_to_reg_rounded,
  );
}

class _AttendanceCard extends StatelessWidget {
  final _AttendanceTypeDef type;
  final VoidCallback onTap;

  const _AttendanceCard({required this.type, required this.onTap});

  @override
  Widget build(BuildContext context) => StitchMenuTile(
    icon: type.icon,
    colors: type.gradient,
    title: type.label,
    subtitle: type.subtitle,
    onTap: onTap,
  );
}

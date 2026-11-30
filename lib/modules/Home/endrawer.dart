import 'package:church/core/blocs/auth/auth_cubit.dart';
import 'package:church/core/styles/button_themes.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/services/account_manager_service.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:church/modules/AccountSwitcher/account_switcher_screen.dart';
import 'package:church/modules/Admin/navigation_screen.dart';
import 'package:church/modules/Auth/login/login_screen.dart';
import 'package:church/modules/Birthdays/birthdays_screen.dart';
import 'package:church/modules/Competitions/competitions_screen.dart';
import 'package:church/modules/Curriculum/weekly_lessons_screen.dart';
import 'package:church/shared/attendance_defaults_dialog.dart';
import 'package:church/shared/widgets.dart';
import 'package:flutter/material.dart';

import '../../core/styles/colors.dart';
import '../Classes/manage_classes_screen.dart';
import '../Settings/settings_screen.dart';
import '../Support/support_screen.dart';
import '../../core/constants/app_version.dart';

Widget drawer(BuildContext context, UserModel userData) => Drawer(
  width: MediaQuery.of(context).size.width * 0.75,
  backgroundColor: Colors.transparent,
  child: Container(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [teal900, teal700, teal500],
      ),
    ),
    child: Stack(
      children: [
        // Background pattern overlay
        Positioned.fill(
          child: Opacity(
            opacity: 0.4,
            child: Image.asset('assets/images/bg.png', fit: BoxFit.cover),
          ),
        ),

        // Main content
        SafeArea(
          child: Column(
            children: [
              // Modern Header Section
              _buildModernHeader(context, userData),

              const SizedBox(height: 20),

              // Menu Items
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(bottom: 12, right: 4),
                      child: Text(
                        '✛  القائمة والخدمات',
                        style: TextStyle(
                          color: Color(0xFFD3A34E),
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Alexandria',
                        ),
                      ),
                    ),
                    _buildMenuItem(
                      context: context,
                      icon: Icons.sports_score_outlined,
                      title: 'مسابقات',
                      subtitle: 'عرض المسابقات المتاحة',
                      gradient: [Colors.green[400]!, Colors.green[600]!],
                      onTap: () {
                        navigateTo(
                          context,
                          CompetitionsScreen(
                            user: userData,
                            isAdmin: userData.isAdmin,
                            type: userData.userType,
                          ),
                        );
                      },
                    ),

                    if (userData.userType == UserType.priest ||
                        userData.userType == UserType.superServant) ...[
                      const SizedBox(height: 12),
                      _buildMenuItem(
                        context: context,
                        icon: Icons.group,
                        title: 'إدارة الأسر',
                        subtitle: 'عرض وتعديل البيانات',
                        gradient: [brown300, brown500],
                        onTap: () {
                          navigateTo(context, ManageClassesScreen());
                        },
                      ),
                    ],

                    if (userData.userType == UserType.priest ||
                        userData.userType == UserType.superServant ||
                        userData.userType == UserType.servant) ...[
                      const SizedBox(height: 12),
                      _buildMenuItem(
                        context: context,
                        icon: Icons.menu_book_rounded,
                        title: 'المنهج الأسبوعي',
                        subtitle: 'إنشاء ومراجعة دروس المنهج',
                        gradient: [teal400, teal700],
                        onTap: () {
                          navigateTo(
                            context,
                            WeeklyLessonsScreen(user: userData),
                          );
                        },
                      ),
                    ],

                    if (userData.userType == UserType.priest ||
                        userData.userType == UserType.superServant ||
                        userData.userType == UserType.servant) ...[
                      const SizedBox(height: 12),
                      _buildMenuItem(
                        context: context,
                        icon: Icons.cake_rounded,
                        title: 'اعياد الميلاد',
                        subtitle: 'عرض أعياد الميلاد القادمة',
                        gradient: [tawny, red500],
                        onTap: () {
                          navigateTo(
                            context,
                            BirthdaysScreen(userGender: userData.gender.code),
                          );
                        },
                      ),
                    ],

                    // Admin Dashboard - Only for admins (priests or users with isAdmin flag)
                    if (userData.isAdmin ||
                        userData.userType == UserType.priest) ...[
                      const SizedBox(height: 12),

                      _buildMenuItem(
                        context: context,
                        icon: Icons.admin_panel_settings_rounded,
                        title: 'لوحة التحكم',
                        subtitle: 'إدارة إعدادات المظهر',
                        gradient: [Colors.purple[400]!, Colors.purple[600]!],
                        onTap: () {
                          Navigator.pop(context);
                          navigateTo(context, const NavigationScreen());
                        },
                      ),
                    ],

                    const SizedBox(height: 12),

                    _buildMenuItem(
                      context: context,
                      icon: Icons.settings_rounded,
                      title: 'الإعدادات',
                      subtitle: 'تخصيص التطبيق',
                      gradient: [sage500, brown500],
                      onTap: () {
                        Navigator.pop(context);
                        navigateTo(
                          context,
                          SettingsScreen(
                            user: userData,
                            onLogout: (ctx) async {
                              await AuthCubit().logOut();
                              if (ctx.mounted) {
                                navigateAndFinish(ctx, LoginScreen());
                              }
                            },
                          ),
                        );
                      },
                    ),

                    const SizedBox(height: 12),

                    _buildMenuItem(
                      context: context,
                      icon: Icons.help_rounded,
                      title: 'المساعدة',
                      subtitle: 'الدعم والمساعدة',
                      gradient: [Colors.blue[400]!, Colors.blue[600]!],
                      onTap: () {
                        navigateTo(context, SupportScreen());
                        // Display coming soon
                        // showComingSoonPopup(
                        //   context,
                        //   title: 'المساعدة',
                        //   // write short message
                        //   message: 'جاري العمل على إنشاء هذه الصفحة',
                        //   icon: Icons.help,
                        // );
                      },
                    ),

                    const SizedBox(height: 12),

                    _buildMenuItem(
                      context: context,
                      icon: Icons.stars_rounded,
                      title: 'نقاط الحضور',
                      subtitle: 'عرض النقاط المكتسبة',
                      gradient: [Colors.amber[400]!, Colors.amber[600]!],
                      onTap: () {
                        Navigator.pop(context); // Close drawer
                        showAttendanceDefaultsDialog(context);
                      },
                    ),

                    const SizedBox(height: 24),

                    // Divider
                    Container(
                      height: 1,
                      margin: const EdgeInsets.symmetric(horizontal: 20),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.white.withValues(alpha: 0),
                            Colors.white.withValues(alpha: 0.3),
                            Colors.white.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 24),

                    // Account Switcher button
                    _buildAccountSwitcherButton(context),

                    const SizedBox(height: 12),

                    // Logout button
                    _buildLogoutButton(context),

                    const SizedBox(height: 20),
                  ],
                ),
              ),

              // Footer
              _buildFooter(),
            ],
          ),
        ),
      ],
    ),
  ),
);

Widget _buildModernHeader(BuildContext context, UserModel userData) {
  return Container(
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0.15),
          Colors.white.withValues(alpha: 0.05),
        ],
      ),
      borderRadius: const BorderRadius.only(
        bottomLeft: Radius.circular(30),
        bottomRight: Radius.circular(30),
      ),
      border: Border(
        bottom: BorderSide(
          color: Colors.white.withValues(alpha: 0.2),
          width: 1,
        ),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            // Avatar
            Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: [teal100, teal300]),
                border: Border.all(color: const Color(0xFFD3A34E), width: 3),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.2),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ClipOval(
                child:
                    (userData.profileImageUrl != null &&
                        userData.profileImageUrl!.isNotEmpty)
                    ? Image.network(
                        userData.profileImageUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) {
                          return Icon(
                            Icons.person,
                            size: 40,
                            color: Colors.white.withValues(alpha: 0.8),
                          );
                        },
                      )
                    : Icon(
                        Icons.person,
                        size: 40,
                        color: Colors.white.withValues(alpha: 0.8),
                      ),
              ),
            ),

            const SizedBox(width: 16),

            // Welcome text
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'مرحباً بك مجدداً ✨',
                    style: TextStyle(
                      fontSize: 16,
                      color: Colors.white.withValues(alpha: 0.9),
                      fontFamily: 'Alexandria',
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    userData.fullName,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      fontFamily: 'Alexandria',
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      userData.userType.label,
                      if (userData.userClass.isNotEmpty) userData.userClass,
                    ].join(' • '),
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFFD3A34E),
                      fontFamily: 'Alexandria',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        const SizedBox(height: 16),

        // Status badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.green.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: Colors.green.withValues(alpha: 0.5),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: Colors.greenAccent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'نشط الآن',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontFamily: 'Alexandria',
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

Widget _buildMenuItem({
  required BuildContext context,
  required IconData icon,
  required String title,
  required String subtitle,
  required List<Color> gradient,
  required VoidCallback onTap,
}) {
  return Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      gradient: LinearGradient(
        colors: [
          Colors.white.withValues(alpha: 0.1),
          Colors.white.withValues(alpha: 0.05),
        ],
      ),
      border: Border.all(color: Colors.white.withValues(alpha: 0.1), width: 1),
    ),
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              // Icon container
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: const Color(0xFF009CA6).withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: const Color(0xFF7FE6EC), size: 24),
              ),

              const SizedBox(width: 16),

              // Text content
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        fontFamily: 'Alexandria',
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.7),
                        fontFamily: 'Alexandria',
                      ),
                    ),
                  ],
                ),
              ),

              // Arrow icon
              Icon(
                Icons.arrow_forward_ios_rounded,
                color: Colors.white.withValues(alpha: 0.5),
                size: 16,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _buildAccountSwitcherButton(BuildContext context) {
  return FutureBuilder<int>(
    future: AccountManagerService().getAccountCount(),
    builder: (context, snapshot) {
      final accountCount = snapshot.data ?? 0;

      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: const Color(0xFF009CA6).withValues(alpha: 0.18),
          border: Border.all(
            color: const Color(0xFF7FE6EC).withValues(alpha: 0.45),
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              Navigator.pop(context); // Close drawer
              navigateTo(context, const AccountSwitcherScreen());
            },
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const Icon(
                        Icons.swap_horiz_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                      if (accountCount > 1)
                        Positioned(
                          top: -4,
                          right: -8,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.orange,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: Text(
                              '$accountCount',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'تبديل الحساب',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      fontFamily: 'Alexandria',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

Widget _buildLogoutButton(BuildContext context) {
  return Container(
    margin: const EdgeInsets.symmetric(horizontal: 4),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      color: const Color(0xFF93000A).withValues(alpha: 0.35),
      border: Border.all(
        color: const Color(0xFFFFB4AB).withValues(alpha: 0.45),
      ),
    ),
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          showDialog(
            context: context,
            builder: (context) => AlertDialog(
              backgroundColor: teal700,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: const Text(
                'تسجيل الخروج',
                style: TextStyle(
                  color: Colors.white,
                  fontFamily: 'Alexandria',
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: const Text(
                'هل أنت متأكد من رغبتك في تسجيل الخروج؟',
                style: TextStyle(color: Colors.white, fontFamily: 'Alexandria'),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    'إلغاء',
                    style: TextStyle(
                      color: teal100,
                      fontFamily: 'Alexandria',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                ElevatedButton(
                  onPressed: () async {
                    // Save the navigator context before closing dialog
                    final navigator = Navigator.of(context);
                    final scaffoldContext = context;

                    // Close dialog first
                    navigator.pop();

                    // Perform logout
                    await AuthCubit().logOut();

                    // Navigate to login screen using the root navigator
                    if (scaffoldContext.mounted) {
                      navigateAndFinish(scaffoldContext, LoginScreen());
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: readableFilled(Colors.red),
                    foregroundColor: onColorFor(readableFilled(Colors.red)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'تسجيل الخروج',
                    style: TextStyle(
                      color: Colors.white,
                      fontFamily: 'Alexandria',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.logout_rounded, color: Colors.white, size: 24),
              const SizedBox(width: 12),
              const Text(
                'تسجيل الخروج',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  fontFamily: 'Alexandria',
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _buildFooter() {
  return Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      border: Border(
        top: BorderSide(color: Colors.white.withValues(alpha: 0.1), width: 1),
      ),
    ),
    child: Column(
      children: [
        Text(
          'برنامج أبناء الملك',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: Colors.white.withValues(alpha: 0.9),
            fontFamily: 'Alexandria',
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'الإصدار $kAppVersion',
          style: TextStyle(
            fontSize: 11,
            color: Colors.white.withValues(alpha: 0.6),
            fontFamily: 'Alexandria',
          ),
        ),
      ],
    ),
  );
}

import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:flutter/material.dart';
import 'package:church/modules/Admin/main_dashboard.dart';
import 'package:church/modules/Admin/admin_dashboard_screen.dart';
import 'package:church/modules/Admin/user_management/manage_user_classes_screen.dart';
import 'package:church/modules/Admin/user_management/manage_class_mappings_screen.dart';
import 'package:church/modules/Admin/attendance_defaults_page.dart';

class NavigationScreen extends StatelessWidget {
  const NavigationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return StitchScaffold(
      appBar: const StitchPageHeader(
        title: 'لوحة التحكم',
        subtitle: 'إدارة إعدادات التطبيق',
        icon: Icons.dashboard_customize_rounded,
      ),
      body: SingleChildScrollView(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const StitchBanner(
                  title: 'لوحة التحكم الإدارية',
                  subtitle: 'اختر لوحة تحكم للإدارة',
                  icon: Icons.admin_panel_settings_rounded,
                ),
                const SizedBox(height: 8),

                // Main Dashboard Button
                _buildModernButton(
                  context,
                  title: 'لوحة التحكم الرئيسية',
                  subtitle: 'عرض النظرة العامة والإحصائيات',
                  icon: Icons.dashboard_rounded,
                  gradientColors: [Colors.blue.shade400, Colors.blue.shade600],
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const MainDashboard(),
                      ),
                    );
                  },
                ),

                const SizedBox(height: 12),

                // Theme Dashboard Button
                _buildModernButton(
                  context,
                  title: 'لوحة تحكم المظهر',
                  subtitle: 'تخصيص مظهر التطبيق',
                  icon: Icons.palette_rounded,
                  gradientColors: [Colors.purple.shade400, Colors.purple.shade600],
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const AdminDashboardScreen(),
                      ),
                    );
                  },
                ),

                const SizedBox(height: 12),

                // User Classes Management Button
                _buildModernButton(
                  context,
                  title: 'إدارة صفوف المستخدمين',
                  subtitle: 'تعيين المستخدمين للصفوف الدراسية',
                  icon: Icons.school_rounded,
                  gradientColors: [Colors.green.shade400, Colors.green.shade600],
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const ManageUserClassesScreen(),
                      ),
                    );
                  },
                ),

                const SizedBox(height: 12),

                // Class Mappings Configuration Button
                _buildModernButton(
                  context,
                  title: 'إدارة تعيينات الصفوف',
                  subtitle: 'إضافة وتعديل أسماء الصفوف (مثال: اسرة القديس استفانوس)',
                  icon: Icons.settings_applications_rounded,
                  gradientColors: [Colors.orange.shade400, Colors.orange.shade600],
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const ManageClassMappingsScreen(),
                      ),
                    );
                  },
                ),

                const SizedBox(height: 12),

                // Attendance Defaults Button
                _buildModernButton(
                  context,
                  title: 'النقاط الافتراضية للحضور',
                  subtitle: 'تعيين قيم النقاط لأنواع الحضور المختلفة',
                  icon: Icons.stars_rounded,
                  gradientColors: [Colors.teal.shade400, Colors.teal.shade600],
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const AttendanceDefaultsPage(),
                      ),
                    );
                  },
                ),

                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModernButton(
    BuildContext context, {
    required String title,
    required String subtitle,
    required IconData icon,
    required List<Color> gradientColors,
    required VoidCallback onTap,
  }) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 400),
      child: StitchMenuTile(
        icon: icon,
        colors: gradientColors,
        title: title,
        subtitle: subtitle,
        onTap: onTap,
      ),
    );
  }
}

import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:church/modules/Admin/user_management/user_management_screen.dart';
import 'package:church/core/repositories/users_reopsitory.dart';
import 'package:church/modules/Statistics/statistics_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class MainDashboard extends StatelessWidget {
  const MainDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return StitchScaffold(
      appBar: const StitchPageHeader(
        title: 'لوحة التحكم الرئيسية',
        subtitle: 'إدارة المستخدمين',
        icon: Icons.dashboard_rounded,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const StitchSectionLabel('إدارة النظام'),

            // User Management Card
            _buildDashboardCard(
              context,
              icon: Icons.people_rounded,
              title: 'إدارة المستخدمين',
              subtitle: 'عرض وإدارة جميع المستخدمين',
              gradientColors: [Colors.blue.shade400, Colors.blue.shade700],
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const UserManagementScreen(),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),

            // Statistics Card (placeholder)
            _buildDashboardCard(
              context,
              icon: Icons.bar_chart_rounded,
              title: 'الإحصائيات',
              subtitle: 'عرض إحصائيات النظام',
              gradientColors: [Colors.green.shade400, Colors.green.shade700],
              onTap: () async {
                final navigator = Navigator.of(context);
                final messenger = ScaffoldMessenger.of(context);
                try {
                  final uid = FirebaseAuth.instance.currentUser?.uid;
                  if (uid == null) throw Exception('not signed in');
                  final me = await UsersRepository().getUserById(uid);
                  navigator.push(
                    MaterialPageRoute(
                      builder: (context) => StatisticsScreen(viewer: me),
                    ),
                  );
                } catch (_) {
                  messenger.showSnackBar(
                    const SnackBar(
                      content: Text('جارٍ تحميل بياناتك، حاول مرة أخرى'),
                    ),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDashboardCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required List<Color> gradientColors,
    required VoidCallback onTap,
  }) {
    return StitchMenuTile(
      icon: icon,
      colors: gradientColors,
      title: title,
      subtitle: subtitle,
      onTap: onTap,
    );
  }
}

import 'package:church/core/blocs/admin_user/admin_user_cubit.dart';
import 'package:church/core/blocs/admin_user/admin_user_states.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:church/modules/Admin/user_management/user_detail_screen.dart';
import 'package:church/modules/Admin/user_management/create_user_screen.dart';
import 'package:church/modules/Admin/user_management/registration_requests_screen.dart';
import 'package:church/modules/Admin/user_management/bulk_create_users_screen.dart';

class UserManagementScreen extends StatefulWidget {
  /// Builds the screen's cubit; tests pass one backed by a fake Firestore.
  final AdminUserCubit Function()? createCubit;

  const UserManagementScreen({super.key, this.createCubit});

  @override
  State<UserManagementScreen> createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends State<UserManagementScreen> {
  final TextEditingController _searchController = TextEditingController();
  int _pendingRequestsCount = 0;
  late AdminUserCubit _cubit;

  @override
  void initState() {
    super.initState();
    _cubit = (widget.createCubit ?? AdminUserCubit.new)();
    _cubit.loadAllUsers();
    _cubit.loadPendingRegistrationRequests();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _cubit,
      child: StitchScaffold(
        appBar: StitchPageHeader(
          title: 'إدارة المستخدمين',
          subtitle: 'إضافة وتعديل وحذف المستخدمين',
          icon: Icons.people_rounded,
          actions: [
            Material(
              color: Stitch.card,
              shape: const CircleBorder(),
              child: IconButton(
                icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                onPressed: () {
                  _cubit.loadAllUsers();
                  _cubit.loadPendingRegistrationRequests();
                },
                tooltip: 'تحديث',
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _buildActionButton(
                          icon: Icons.person_add_rounded,
                          label: 'إضافة مستخدم',
                          gradientStart: teal500,
                          gradientEnd: teal700,
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const CreateUserScreen(),
                              ),
                            ).then((_) => _cubit.loadAllUsers());
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: BlocBuilder<AdminUserCubit, AdminUserState>(
                          builder: (context, state) {
                            if (state is AdminPendingRequestsLoaded) {
                              _pendingRequestsCount = state.count;
                            }
                            return _buildActionButton(
                              icon: Icons.pending_actions_rounded,
                              label: 'طلبات التسجيل',
                              gradientStart: brown500,
                              gradientEnd: brown700,
                              badge: _pendingRequestsCount > 0 ? _pendingRequestsCount : null,
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => const RegistrationRequestsScreen(),
                                  ),
                                ).then((_) => _cubit.loadPendingRegistrationRequests());
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildActionButton(
                    icon: Icons.group_add_rounded,
                    label: 'إضافة مستخدمين بالجملة',
                    gradientStart: sage700,
                    gradientEnd: teal900,
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const BulkCreateUsersScreen(),
                        ),
                      ).then((_) => _cubit.loadAllUsers());
                    },
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _searchController,
                    style: const TextStyle(color: Colors.white),
                    cursorColor: Stitch.gold,
                    decoration: InputDecoration(
                      hintText: 'بحث عن مستخدم...',
                      hintStyle: const TextStyle(color: Stitch.inkMuted),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: Stitch.aqua,
                      ),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(
                                Icons.clear_rounded,
                                color: Stitch.inkMuted,
                              ),
                              onPressed: () {
                                _searchController.clear();
                                _cubit.loadAllUsers();
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: Stitch.card,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(
                          color: Colors.white.withValues(alpha: 0.08),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(
                          color: Colors.white.withValues(alpha: 0.08),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: Stitch.gold),
                      ),
                    ),
                    onChanged: (value) {
                      if (value.isEmpty) {
                        _cubit.loadAllUsers();
                      } else {
                        _cubit.searchUsers(value);
                      }
                    },
                  ),
                ],
              ),
            ),
            Expanded(
              child: BlocBuilder<AdminUserCubit, AdminUserState>(
                builder: (context, state) {
                  if (state is AdminUserLoading) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  if (state is AdminUserError) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24.0),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.error_outline, size: 64, color: red300),
                            const SizedBox(height: 16),
                            const Text(
                              'حدث خطأ',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: red300,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              state.message,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Stitch.inkMuted),
                            ),
                            const SizedBox(height: 24),
                            ElevatedButton.icon(
                              onPressed: () => _cubit.loadAllUsers(),
                              icon: const Icon(Icons.refresh_rounded),
                              label: const Text('إعادة المحاولة'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  if (state is AdminUserLoaded || state is AdminUserSearchResults) {
                    final users = state is AdminUserLoaded
                        ? state.users
                        : (state as AdminUserSearchResults).users;

                    if (users.isEmpty) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.people_outline, size: 64, color: Stitch.inkMuted),
                            const SizedBox(height: 16),
                            const Text(
                              'لا توجد مستخدمين',
                              style: TextStyle(
                                fontSize: 18,
                                color: Stitch.inkMuted,
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    return ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: users.length,
                      itemBuilder: (context, index) {
                        return _buildUserCard(users[index]);
                      },
                    );
                  }

                  return const Center(
                    child: Text(
                      'ابدأ بالبحث عن المستخدمين',
                      style: TextStyle(color: Stitch.inkMuted),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required Color gradientStart,
    required Color gradientEnd,
    int? badge,
    required VoidCallback onTap,
  }) {
    return Material(
      elevation: 2,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [gradientStart, gradientEnd],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(icon, color: Colors.white, size: 24),
                  if (badge != null)
                    Positioned(
                      right: -8,
                      top: -8,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                        ),
                        constraints: const BoxConstraints(
                          minWidth: 20,
                          minHeight: 20,
                        ),
                        child: Text(
                          badge.toString(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUserCard(UserModel user) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Stitch.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          _searchController.clear();
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => UserDetailScreen(user: user),
            ),
          ).then((_) => _cubit.loadAllUsers());
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                radius: 30,
                backgroundColor: _getUserTypeColor(user.userType),
                child: user.profileImageUrl != null
                    ? ClipOval(
                        child: Image.network(
                          user.profileImageUrl!,
                          width: 60,
                          height: 60,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return _buildAvatarInitials(user);
                          },
                        ),
                      )
                    : _buildAvatarInitials(user),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.fullName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      user.email,
                      style: const TextStyle(
                        fontSize: 14,
                        color: Stitch.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        _buildChip(
                          user.userType.label,
                          _getUserTypeColor(user.userType),
                        ),
                        const SizedBox(width: 8),
                        _buildChip(
                          user.gender.label,
                          user.gender == Gender.male ? teal500 : red500,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_ios_rounded,
                color: Stitch.aqua,
                size: 18,
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildAvatarInitials(UserModel user) {
    final initials = user.fullName.split(' ').map((e) => e[0]).take(2).join();
    return Text(
      initials,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 20,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  Widget _buildChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          // Lightened so the chip reads on the dark Stitch card.
          color: Color.lerp(color, Colors.white, 0.55),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Color _getUserTypeColor(UserType userType) {
    switch (userType) {
      case UserType.priest:
        return brown700;
      case UserType.superServant:
        return teal700;
      case UserType.servant:
        return sage700;
      case UserType.child:
        return tawny;
    }
  }
}


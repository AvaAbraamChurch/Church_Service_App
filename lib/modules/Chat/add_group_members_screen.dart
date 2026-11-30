import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:flutter/material.dart';

import '../../core/models/user/user_model.dart';
import '../../core/repositories/group_chat_repository.dart';
import '../../core/repositories/users_reopsitory.dart';
import '../../core/styles/colors.dart';
import '../../core/utils/gender_enum.dart';
import '../../core/utils/userType_enum.dart';
import '../../shared/avatar_display_widget.dart';

/// Lets a priest / super servant / servant add new members to an existing group.
/// Returns the number of members added (or null if cancelled).
class AddGroupMembersScreen extends StatefulWidget {
  final String groupId;
  final String groupName;
  final UserModel currentUser;
  final List<String> existingMemberIds;

  const AddGroupMembersScreen({
    super.key,
    required this.groupId,
    required this.groupName,
    required this.currentUser,
    required this.existingMemberIds,
  });

  @override
  State<AddGroupMembersScreen> createState() => _AddGroupMembersScreenState();
}

class _AddGroupMembersScreenState extends State<AddGroupMembersScreen> {
  final UsersRepository _usersRepository = UsersRepository();
  final GroupChatRepository _groupChatRepository = GroupChatRepository();
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _selectedUserIds = {};
  late final Stream<List<UserModel>> _usersStream;
  String _searchQuery = '';
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _usersStream = _getUsersStream();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Stream<List<UserModel>> _getUsersStream() {
    final user = widget.currentUser;
    if (user.userType == UserType.priest || user.isAdmin) {
      return _usersRepository.getUsers().map(
        (list) => list.map((data) => UserModel.fromJson(data)).toList(),
      );
    }
    // Super servants and servants: same-gender users of every type
    return _usersRepository.getUsersByMultipleTypesAndGender([
      UserType.priest.code,
      UserType.superServant.code,
      UserType.servant.code,
      UserType.child.code,
    ], user.gender.code);
  }

  Future<void> _save() async {
    if (_selectedUserIds.isEmpty || _isSaving) return;
    setState(() => _isSaving = true);
    try {
      await _groupChatRepository.addMembersToGroup(
        widget.groupId,
        _selectedUserIds.toList(),
      );
      if (mounted) Navigator.pop(context, _selectedUserIds.length);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('فشل إضافة الأعضاء: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return StitchScaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'إضافة أعضاء',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            Text(
              widget.groupName,
              style: TextStyle(
                fontSize: 13,
                color: Colors.white.withValues(alpha: 0.7),
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
      floatingActionButton: _selectedUserIds.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: _isSaving ? null : _save,
              backgroundColor: teal500,
              icon: _isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.person_add, color: Colors.white),
              label: Text(
                'إضافة (${_selectedUserIds.length})',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _searchController,
              style: const TextStyle(color: Colors.white),
              onChanged: (v) =>
                  setState(() => _searchQuery = v.trim().toLowerCase()),
              decoration: InputDecoration(
                hintText: 'ابحث بالاسم أو رقم الهاتف',
                hintStyle: TextStyle(
                  color: Colors.white.withValues(alpha: 0.5),
                ),
                prefixIcon: const Icon(Icons.search, color: teal300),
                filled: true,
                fillColor: sage900.withValues(alpha: 0.5),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Expanded(child: _buildUsersList()),
        ],
      ),
    );
  }

  Widget _buildUsersList() {
    return StreamBuilder<List<UserModel>>(
      stream: _usersStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: teal300));
        }
        if (snapshot.hasError) {
          return Center(
            child: Text(
              'حدث خطأ في تحميل المستخدمين',
              style: TextStyle(color: red300, fontSize: 16),
            ),
          );
        }

        final existing = widget.existingMemberIds.toSet();
        var users = (snapshot.data ?? [])
            .where((u) => u.id.isNotEmpty && !existing.contains(u.id))
            .toList();

        if (_searchQuery.isNotEmpty) {
          users = users.where((u) {
            final nameMatch = u.fullName.toLowerCase().contains(_searchQuery);
            final phoneMatch = u.phoneNumber?.contains(_searchQuery) ?? false;
            return nameMatch || phoneMatch;
          }).toList();
        }

        if (users.isEmpty) {
          return Center(
            child: Text(
              _searchQuery.isNotEmpty
                  ? 'لا توجد نتائج'
                  : 'كل المستخدمين المتاحين أعضاء بالفعل',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.8),
                fontSize: 16,
              ),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          itemCount: users.length,
          itemBuilder: (context, index) {
            final user = users[index];
            final isSelected = _selectedUserIds.contains(user.id);
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: isSelected
                    ? teal700.withValues(alpha: 0.5)
                    : sage900.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isSelected ? teal300 : sage300.withValues(alpha: 0.2),
                  width: isSelected ? 2 : 1,
                ),
              ),
              child: ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                onTap: () => setState(() {
                  isSelected
                      ? _selectedUserIds.remove(user.id)
                      : _selectedUserIds.add(user.id);
                }),
                leading: AvatarDisplayWidget(
                  user: user,
                  imageUrl: user.profileImageUrl,
                  name: user.fullName,
                  size: 44,
                  showBorder: false,
                ),
                title: Text(
                  user.fullName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  user.userType.label,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.6)),
                ),
                trailing: Icon(
                  isSelected ? Icons.check_circle : Icons.person_add_outlined,
                  color: isSelected
                      ? teal300
                      : Colors.white.withValues(alpha: 0.6),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

import 'package:church/core/blocs/classes/classes_cubit.dart';
import 'package:church/core/models/Classes/classes_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:church/core/repositories/users_reopsitory.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:flutter/material.dart';

/// Admin screen to transfer children from one class to another.
///
/// Pick a source class, choose which children to move (or all of them), pick a
/// destination class, and transfer. `userClass` is updated in a batch — the
/// same class NAME the edit-user screen assigns, so moved children keep their
/// store / competition / curriculum / attendance scoping.
class TransferChildrenScreen extends StatefulWidget {
  const TransferChildrenScreen({super.key});

  @override
  State<TransferChildrenScreen> createState() => _TransferChildrenScreenState();
}

class _TransferChildrenScreenState extends State<TransferChildrenScreen> {
  final ClassesCubit _classesCubit = ClassesCubit();
  final UsersRepository _usersRepo = UsersRepository();

  String? _sourceClass;
  String? _destClass;
  final Set<String> _selectedIds = {};
  String? _genderFilter; // null = all, 'M' = boys, 'F' = girls
  bool _isTransferring = false;

  @override
  void dispose() {
    _classesCubit.close();
    super.dispose();
  }

  Future<void> _transfer() async {
    final dest = _destClass;
    if (dest == null || _selectedIds.isEmpty) return;

    final ids = _selectedIds.toList();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'تأكيد النقل',
          style: TextStyle(fontFamily: 'Alexandria'),
        ),
        content: Text(
          'سيتم نقل ${ids.length} مخدوم من "$_sourceClass" إلى "$dest".',
          style: const TextStyle(fontFamily: 'Alexandria'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'تراجع',
              style: TextStyle(fontFamily: 'Alexandria'),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: teal600,
              foregroundColor: Colors.white,
            ),
            child: const Text(
              'نقل',
              style: TextStyle(fontFamily: 'Alexandria'),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isTransferring = true);
    try {
      await _usersRepo.transferUsersToClass(ids, dest);
      if (mounted) {
        setState(() {
          _selectedIds.clear();
          _isTransferring = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تم نقل ${ids.length} مخدوم إلى "$dest"',
              style: const TextStyle(fontFamily: 'Alexandria'),
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isTransferring = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('فشل النقل: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: sage50,
      appBar: AppBar(
        title: const Text(
          'نقل المخدومين',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
        ),
        backgroundColor: teal500,
        centerTitle: true,
        elevation: 0,
      ),
      body: StreamBuilder<List<Model>>(
        stream: _classesCubit.getAllClassesStream(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final classes = (snapshot.data ?? [])
              .map((c) => c.name ?? '')
              .where((n) => n.isNotEmpty)
              .toList();
          if (classes.isEmpty) {
            return const Center(
              child: Text(
                'لا توجد فصول',
                style: TextStyle(fontFamily: 'Alexandria'),
              ),
            );
          }

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: _classDropdown(
                  label: 'من فصل',
                  value: _sourceClass,
                  options: classes,
                  onChanged: (v) => setState(() {
                    _sourceClass = v;
                    _selectedIds.clear();
                    if (_destClass == v) _destClass = null;
                  }),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    const Text(
                      'النوع:',
                      style: TextStyle(fontFamily: 'Alexandria'),
                    ),
                    const SizedBox(width: 10),
                    _genderChip(null, 'الكل'),
                    const SizedBox(width: 8),
                    _genderChip('M', 'ذكر'),
                    const SizedBox(width: 8),
                    _genderChip('F', 'أنثى'),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _sourceClass == null
                    ? const Center(
                        child: Text(
                          'اختر الفصل المصدر لعرض المخدومين',
                          style: TextStyle(fontFamily: 'Alexandria'),
                        ),
                      )
                    : _buildChildrenList(),
              ),
              _buildBottomBar(classes),
            ],
          );
        },
      ),
    );
  }

  Widget _buildChildrenList() {
    return StreamBuilder<List<UserModel>>(
      stream: _usersRepo.getUsersByClassAndTypeStream(
        [_sourceClass!],
        [UserType.child.code],
      ),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Text(
              'حدث خطأ في تحميل المخدومين',
              style: TextStyle(color: Colors.red[700], fontFamily: 'Alexandria'),
            ),
          );
        }
        final children = (snapshot.data ?? []).where((child) {
          if (_genderFilter == null) return true;
          return child.gender.code == _genderFilter;
        }).toList();
        if (children.isEmpty) {
          return const Center(
            child: Text(
              'لا يوجد مخدومون في هذا الفصل',
              style: TextStyle(fontFamily: 'Alexandria'),
            ),
          );
        }

        final allSelected =
            _selectedIds.length == children.length && children.isNotEmpty;

        return Column(
          children: [
            CheckboxListTile(
              value: allSelected,
              onChanged: (v) => setState(() {
                if (v == true) {
                  _selectedIds
                    ..clear()
                    ..addAll(children.map((c) => c.id));
                } else {
                  _selectedIds.clear();
                }
              }),
              activeColor: teal600,
              title: Text(
                'تحديد الكل (${children.length})',
                style: const TextStyle(
                  fontFamily: 'Alexandria',
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                itemCount: children.length,
                itemBuilder: (context, i) {
                  final child = children[i];
                  return CheckboxListTile(
                    value: _selectedIds.contains(child.id),
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        _selectedIds.add(child.id);
                      } else {
                        _selectedIds.remove(child.id);
                      }
                    }),
                    activeColor: teal600,
                    title: Text(
                      child.fullName,
                      style: const TextStyle(fontFamily: 'Alexandria'),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildBottomBar(List<String> classes) {
    final destOptions =
        classes.where((c) => c != _sourceClass).toList();
    final canTransfer = _sourceClass != null &&
        _destClass != null &&
        _selectedIds.isNotEmpty &&
        !_isTransferring;

    return SafeArea(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 8,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _classDropdown(
              label: 'إلى فصل',
              value: _destClass,
              options: destOptions,
              onChanged: (v) => setState(() => _destClass = v),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: canTransfer ? _transfer : null,
                icon: _isTransferring
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor:
                              AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      )
                    : const Icon(Icons.swap_horiz),
                label: Text(
                  _selectedIds.isEmpty
                      ? 'نقل المخدومين'
                      : 'نقل ${_selectedIds.length} مخدوم',
                  style: const TextStyle(fontFamily: 'Alexandria'),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: teal600,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _genderChip(String? code, String label) {
    final selected = _genderFilter == code;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontFamily: 'Alexandria',
          color: selected ? Colors.white : Colors.black87,
          fontSize: 13,
        ),
      ),
      selected: selected,
      selectedColor: teal500,
      onSelected: (_) => setState(() {
        _genderFilter = code;
        // Clear selection so hidden-but-selected children are never moved.
        _selectedIds.clear();
      }),
    );
  }

  Widget _classDropdown({
    required String label,
    required String? value,
    required List<String> options,
    required ValueChanged<String?> onChanged,
  }) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(fontFamily: 'Alexandria'),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        filled: true,
        fillColor: Colors.white,
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isExpanded: true,
          value: value,
          hint: const Text(
            'اختر فصلاً',
            style: TextStyle(fontFamily: 'Alexandria'),
          ),
          items: options
              .map(
                (c) => DropdownMenuItem<String>(
                  value: c,
                  child: Text(
                    c,
                    style: const TextStyle(fontFamily: 'Alexandria'),
                  ),
                ),
              )
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }
}

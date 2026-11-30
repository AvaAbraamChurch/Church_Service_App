import 'dart:math' as math;
import 'package:church/core/styles/button_themes.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/users_reopsitory.dart';
import 'package:church/core/services/notification_service.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/core/utils/fcm_tokens.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:church/shared/avatar_display_widget.dart';
import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:flutter/material.dart';
import 'package:church/core/services/cloudinary_upload_service.dart';
import 'package:church/modules/Notifications/notification_image_picker.dart';
import 'package:church/modules/Notifications/recipient_scope.dart';

/// Lets a servant, super servant or priest write a notification (title + body)
/// and send it to people they serve. Audience is role-scoped, mirroring the
/// attendance permissions:
///   * servant       -> children of their own class (same gender)
///   * super servant -> servants + children of their service (same gender)
///   * priest        -> super servants, servants and children (everyone)
/// Each recipient gets a notification in their inbox plus a push, via the
/// existing Supabase `send-notification` edge function.
class SendNotificationScreen extends StatefulWidget {
  final UserModel sender;

  const SendNotificationScreen({super.key, required this.sender});

  @override
  State<SendNotificationScreen> createState() => _SendNotificationScreenState();
}

class _SendNotificationScreenState extends State<SendNotificationScreen> {
  static const int _titleMax = 60;
  static const int _bodyMax = 500;
  static const int _batchSize = 10;

  final _titleCtrl = TextEditingController();
  final _bodyCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();
  final NotificationService _notifications = NotificationService();
  final UsersRepository _usersRepo = UsersRepository();

  late final List<UserType> _groups;
  late final Stream<List<UserModel>> _recipientsStream;

  final Set<String> _selectedIds = <String>{};
  final Set<String> _selectedClasses = <String>{}; // empty = all classes
  List<UserModel> _people = <UserModel>[];
  String _search = '';
  bool _signWithName = true;

  /// Optional image (uploaded to Cloudinary as soon as it's picked).
  String? _imageUrl;
  bool _uploadingImage = false;
  final CloudinaryUploadService _uploader = CloudinaryUploadService();

  bool _sending = false;
  int _sent = 0;
  int _failed = 0;
  int _total = 0;
  int _pushed = 0; // devices that received a push
  int _noDevice = 0; // recipients with no registered device token

  @override
  void initState() {
    super.initState();
    final sender = widget.sender;
    final scope = recipientScopeFor(sender);
    _groups = scope.groups;
    final codes = _groups.map((g) => g.code).toList();
    if (_groups.isEmpty) {
      _recipientsStream = Stream.value(const <UserModel>[]);
    } else if (scope.wholeChurch) {
      _recipientsStream = _usersRepo.getUsersByMultipleTypesForPriest(codes);
    } else if (sender.userType == UserType.servant) {
      _recipientsStream = _usersRepo.getUsersByMultipleTypes(
        sender.userClass,
        codes,
        sender.gender.code,
      );
    } else {
      _recipientsStream = _usersRepo.getUsersByMultipleTypesAndGender(
        codes,
        sender.gender.code,
      );
    }
    _titleCtrl.addListener(_rebuild);
    _bodyCtrl.addListener(_rebuild);
  }

  void _rebuild() => setState(() {});

  @override
  void dispose() {
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    _searchCtrl.dispose();
    _notifications.dispose();
    super.dispose();
  }

  // ─── Helpers ──────────────────────────────────────────────────────────────

  String _groupLabel(UserType t) {
    switch (t) {
      case UserType.priest:
        return 'الكهنة';
      case UserType.superServant:
        return 'أمناء الخدمة';
      case UserType.servant:
        return 'الخدام';
      case UserType.child:
        return widget.sender.userType == UserType.servant &&
                !widget.sender.isAdmin
            ? 'مخدومي الفصل'
            : 'المخدومين';
    }
  }

  IconData _groupIcon(UserType t) {
    switch (t) {
      case UserType.priest:
        return Icons.church_rounded;
      case UserType.superServant:
        return Icons.admin_panel_settings_rounded;
      case UserType.servant:
        return Icons.people_alt_rounded;
      default:
        return Icons.child_care_rounded;
    }
  }

  /// Distinct classes among everyone in scope, sorted.
  List<String> get _availableClasses {
    final set = <String>{};
    for (final u in _people) {
      final c = u.userClass.trim();
      if (c.isNotEmpty) set.add(c);
    }
    return set.toList()..sort();
  }

  /// People inside the selected classes (everyone when no class is chosen).
  List<UserModel> get _scopedPeople => _selectedClasses.isEmpty
      ? _people
      : _people
          .where((u) => _selectedClasses.contains(u.userClass.trim()))
          .toList();

  void _toggleClass(String c) {
    setState(() {
      if (!_selectedClasses.remove(c)) _selectedClasses.add(c);
      // Keep the selection inside the chosen classes so nobody hidden by the
      // filter receives the notification by accident.
      _selectedIds.retainAll(_scopedPeople.map((u) => u.id));
    });
  }

  List<UserModel> _inGroup(UserType t) =>
      _scopedPeople.where((u) => u.userType == t).toList();

  bool _groupFullySelected(UserType t) {
    final members = _inGroup(t);
    return members.isNotEmpty && members.every((u) => _selectedIds.contains(u.id));
  }

  void _toggleGroup(UserType t) {
    final members = _inGroup(t);
    setState(() {
      if (_groupFullySelected(t)) {
        _selectedIds.removeAll(members.map((u) => u.id));
      } else {
        _selectedIds.addAll(members.map((u) => u.id));
      }
    });
  }

  bool get _allSelected =>
      _scopedPeople.isNotEmpty &&
      _scopedPeople.every((u) => _selectedIds.contains(u.id));

  void _toggleAll() {
    setState(() {
      if (_allSelected) {
        _selectedIds.clear();
      } else {
        _selectedIds.addAll(_scopedPeople.map((u) => u.id));
      }
    });
  }

  List<UserModel> get _visiblePeople {
    final scoped = _scopedPeople;
    final q = _search.trim().toLowerCase();
    if (q.isEmpty) return scoped;
    return scoped
        .where((u) => u.fullName.toLowerCase().contains(q))
        .toList();
  }

  String get _finalBody {
    final body = _bodyCtrl.text.trim();
    if (!_signWithName) return body;
    return '$body\n\n— ${widget.sender.fullName}';
  }

  bool get _canSend =>
      !_sending &&
      _titleCtrl.text.trim().isNotEmpty &&
      _bodyCtrl.text.trim().isNotEmpty &&
      _selectedIds.isNotEmpty &&
      !_uploadingImage;

  // ─── Sending ──────────────────────────────────────────────────────────────

  Future<void> _confirmAndSend() async {
    if (!_canSend) return;
    final count = _selectedIds.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'تأكيد الإرسال',
          style: TextStyle(fontFamily: 'Alexandria', fontWeight: FontWeight.bold),
        ),
        content: Text(
          'سيتم إرسال الإشعار إلى $count ${count == 1 ? 'شخص' : 'أشخاص'}. هل تريد المتابعة؟',
          style: const TextStyle(fontFamily: 'Alexandria'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء', style: TextStyle(fontFamily: 'Alexandria')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: readableFilled(teal500),
              foregroundColor: onColorFor(readableFilled(teal500)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إرسال', style: TextStyle(fontFamily: 'Alexandria')),
          ),
        ],
      ),
    );
    if (ok == true) await _send();
  }

  /// Reads each recipient's device tokens straight from `users/{id}`
  /// (`fcmTokens` array + `fcmToken`, legacy `fcm_token` as a fallback), so the
  /// push goes to the right devices regardless of how the edge function looks
  /// tokens up.
  Future<Map<String, List<String>>> _fetchTokens(List<String> ids) async {
    final out = <String, List<String>>{};
    for (var i = 0; i < ids.length; i += 30) {
      final chunk = ids.sublist(i, math.min(i + 30, ids.length));
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .where(FieldPath.documentId, whereIn: chunk)
          .get();
      for (final doc in snap.docs) {
        final data = doc.data();
        out[doc.id] = tokensFromUserData(data);
      }
    }
    return out;
  }

  Future<void> _pickImage() async {
    final picked = await _uploader.pickImageFromGallery();
    if (picked == null || !mounted) return;
    setState(() => _uploadingImage = true);
    try {
      final url = await _uploader.uploadNotificationImage(picked);
      if (!mounted) return;
      setState(() => _imageUrl = url);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر رفع الصورة، حاول مرة أخرى')),
      );
    } finally {
      if (mounted) setState(() => _uploadingImage = false);
    }
  }

  Future<void> _send() async {
    final recipients =
        _people.where((u) => _selectedIds.contains(u.id)).toList();
    final title = _titleCtrl.text.trim();
    final body = _finalBody;
    final data = <String, dynamic>{
      'senderId': widget.sender.id,
      'senderName': widget.sender.fullName,
      'senderType': widget.sender.userType.code,
      'inboxSaved': 'true',
    };

    setState(() {
      _sending = true;
      _sent = 0;
      _failed = 0;
      _pushed = 0;
      _noDevice = 0;
      _total = recipients.length;
    });

    Map<String, List<String>> tokens = {};
    try {
      tokens = await _fetchTokens(recipients.map((u) => u.id).toList());
    } catch (_) {
      // If the lookup fails, fall back to letting the edge function resolve
      // tokens itself.
    }
    if (!mounted) return;
    setState(() {
      _noDevice =
          recipients.where((u) => (tokens[u.id] ?? const []).isEmpty).length;
    });

    String? lastError;
    // Send in small batches so a large audience doesn't fire hundreds of
    // requests at once, and progress updates as each batch lands.
    for (var i = 0; i < recipients.length; i += _batchSize) {
      final batch = recipients.skip(i).take(_batchSize);
      final results = await Future.wait(batch.map((u) async {
        final userTokens = tokens[u.id] ?? const <String>[];
        try {
          final r = await _notifications.createNotificationViaEdge(
            userId: u.id,
            title: title,
            body: body,
            type: 'servant_message',
            data: data,
            imageUrl: _imageUrl,
            fcmTokens: userTokens.isEmpty ? null : userTokens,
          );
          return (ok: r.success, pushed: r.pushSent ?? 0);
        } catch (e) {
          lastError = e.toString().replaceFirst('Exception: ', '');
          return (ok: false, pushed: 0);
        }
      }));
      if (!mounted) return;
      setState(() {
        _sent += results.where((r) => r.ok).length;
        _failed += results.where((r) => !r.ok).length;
        _pushed += results.fold<int>(0, (sum, r) => sum + r.pushed);
      });
    }

    if (!mounted) return;
    setState(() => _sending = false);
    await _showSummary(lastError);
  }

  String _summaryText(String? lastError) {
    final lines = <String>[
      'وصل الإشعار إلى صندوق إشعارات $_sent من $_total داخل التطبيق.',
      'تم إرسال تنبيه فوري إلى $_pushed ${_pushed == 1 ? 'جهاز' : 'أجهزة'}.',
    ];
    if (_noDevice > 0) {
      lines.add(
        '$_noDevice ليس لديهم جهاز مسجّل للتنبيهات (لم يسجّلوا الدخول من هاتف بعد)، '
        'وسيجدون الإشعار عند فتح التطبيق.',
      );
    }
    if (_failed > 0) {
      lines.add(
        'تعذّر الإرسال إلى $_failed.${lastError != null ? '\nالسبب: $lastError' : ''}',
      );
    }
    return lines.join('\n\n');
  }

  Future<void> _showSummary(String? lastError) async {
    final allGood = _failed == 0;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(
              allGood ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
              color: allGood ? Colors.green : Colors.orange,
            ),
            const SizedBox(width: 8),
            Text(
              allGood ? 'تم الإرسال' : 'تم الإرسال جزئياً',
              style: const TextStyle(
                fontFamily: 'Alexandria',
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Text(
          _summaryText(lastError),
          style: const TextStyle(fontFamily: 'Alexandria'),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: readableFilled(teal500),
              foregroundColor: onColorFor(readableFilled(teal500)),
            ),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('حسناً', style: TextStyle(fontFamily: 'Alexandria')),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (allGood) {
      Navigator.pop(context);
    }
  }

  // ─── UI ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return StitchScaffold(
      appBar: const StitchPageHeader(
        title: 'إرسال إشعار',
        icon: Icons.campaign_rounded,
      ),
      body: StreamBuilder<List<UserModel>>(
        stream: _recipientsStream,
        builder: (context, snapshot) {
          if (snapshot.hasData) {
            _people = snapshot.data!
                .where((u) => u.isActive && u.id != widget.sender.id)
                .toList();
            // Drop classes / selections that are no longer in scope.
            _selectedClasses.retainAll(_availableClasses);
            _selectedIds.retainAll(_scopedPeople.map((u) => u.id));
          }
          final loading =
              snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData;
          final visible = _visiblePeople;

          return Column(
            children: [
              Expanded(
                child: CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(child: _buildComposer()),
                    SliverToBoxAdapter(child: _buildRecipientsHeader()),
                    if (loading)
                      const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: CircularProgressIndicator(color: Colors.white),
                        ),
                      )
                    else if (snapshot.hasError)
                      SliverToBoxAdapter(
                        child: _message('تعذّر تحميل قائمة المستلمين'),
                      )
                    else if (visible.isEmpty)
                      SliverToBoxAdapter(
                        child: _message(_search.isNotEmpty
                            ? 'لا توجد نتائج مطابقة'
                            : _selectedClasses.isNotEmpty
                                ? 'لا يوجد مستلمون في الفصول المختارة'
                                : 'لا يوجد مستلمون في نطاق خدمتك'),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        sliver: SliverList.separated(
                          itemCount: visible.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (_, i) => _personTile(visible[i]),
                        ),
                      ),
                  ],
                ),
              ),
              _buildSendBar(),
            ],
          );
        },
      ),
    );
  }

  Widget _card({required Widget child, EdgeInsets? margin}) => Container(
        margin: margin ?? const EdgeInsets.fromLTRB(16, 16, 16, 0),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Stitch.card,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: child,
      );

  InputDecoration _fieldDecoration(String label, IconData icon) =>
      InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(
          fontFamily: 'Alexandria',
          color: Stitch.inkMuted,
        ),
        counterStyle: const TextStyle(color: Stitch.inkMuted),
        prefixIcon: Icon(icon, color: Stitch.aqua),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.06),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Stitch.gold, width: 1.5),
        ),
      );

  Widget _buildComposer() {
    final title = _titleCtrl.text.trim();
    final body = _bodyCtrl.text.trim();
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _titleCtrl,
            maxLength: _titleMax,
            enabled: !_sending,
            style: const TextStyle(fontFamily: 'Alexandria', color: Colors.white),
            decoration: _fieldDecoration('عنوان الإشعار', Icons.title_rounded),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _bodyCtrl,
            maxLength: _bodyMax,
            minLines: 3,
            maxLines: 6,
            enabled: !_sending,
            style: const TextStyle(fontFamily: 'Alexandria', color: Colors.white),
            decoration: _fieldDecoration('نص الإشعار', Icons.notes_rounded),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            activeColor: teal500,
            value: _signWithName,
            onChanged: _sending ? null : (v) => setState(() => _signWithName = v),
            title: Text(
              'توقيع باسمي (${widget.sender.fullName})',
              style: const TextStyle(
                fontFamily: 'Alexandria',
                fontSize: 13,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 4),
          NotificationImagePicker(
            imageUrl: _imageUrl,
            uploading: _uploadingImage,
            enabled: !_sending,
            onPick: _pickImage,
            onRemove: () => setState(() => _imageUrl = null),
          ),
          if (title.isNotEmpty || body.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text(
              'معاينة',
              style: TextStyle(
                fontFamily: 'Alexandria',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Stitch.inkMuted,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Stitch.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: teal500,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.notifications_rounded,
                        color: Colors.white, size: 18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title.isEmpty ? 'بدون عنوان' : title,
                          style: const TextStyle(
                            fontFamily: 'Alexandria',
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          body.isEmpty ? '...' : _finalBody,
                          style: const TextStyle(
                            fontFamily: 'Alexandria',
                            fontSize: 13,
                            color: Stitch.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRecipientsHeader() {
    final selectedCount = _selectedIds.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.groups_rounded, color: Colors.white, size: 20),
              const SizedBox(width: 8),
              const Text(
                'المستلمون',
                style: TextStyle(
                  fontFamily: 'Alexandria',
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$selectedCount / ${_scopedPeople.length}',
                  style: const TextStyle(
                    fontFamily: 'Alexandria',
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    fontSize: 12,
                  ),
                ),
              ),
              const Spacer(),
              if (selectedCount > 0)
                TextButton(
                  onPressed: _sending
                      ? null
                      : () => setState(() => _selectedIds.clear()),
                  child: const Text(
                    'إلغاء التحديد',
                    style: TextStyle(fontFamily: 'Alexandria', color: Colors.white),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          // Group chips: tap to select / deselect everyone in the group.
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (_groups.length > 1)
                _groupChip(
                  key: const Key('notif-select-all'),
                  label: 'الكل (${_scopedPeople.length})',
                  icon: Icons.groups_rounded,
                  full: _allSelected,
                  onTap: (_sending || _scopedPeople.isEmpty) ? null : _toggleAll,
                ),
              ..._groups.map((g) {
              final count = _inGroup(g).length;
              final full = _groupFullySelected(g);
              return _groupChip(
                label: '${_groupLabel(g)} ($count)',
                icon: _groupIcon(g),
                full: full,
                onTap: (_sending || count == 0) ? null : () => _toggleGroup(g),
              );
            }),
            ],
          ),
          if (_availableClasses.length > 1) ...[

            const SizedBox(height: 12),
            _buildClassFilter(),
          ],
          const SizedBox(height: 12),
          Container(
            height: 46,
            decoration: BoxDecoration(
              color: Stitch.card,
              borderRadius: BorderRadius.circular(14),
            ),
            child: TextField(
              controller: _searchCtrl,
              textAlignVertical: TextAlignVertical.center,
              onChanged: (v) => setState(() => _search = v),
              style: const TextStyle(fontFamily: 'Alexandria', fontSize: 14),
              decoration: InputDecoration(
                hintText: 'ابحث بالاسم...',
                hintStyle: TextStyle(
                  color: Stitch.inkMuted,
                  fontFamily: 'Alexandria',
                  fontSize: 14,
                ),
                prefixIcon: const Icon(Icons.search_rounded, color: teal500, size: 20),
                suffixIcon: _search.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _search = '');
                        },
                      ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _classChip({
    required String label,
    required bool selected,
    required VoidCallback? onTap,
  }) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 6),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? teal600 : Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: selected
                    ? teal600.withValues(alpha: 0.35)
                    : Colors.black.withValues(alpha: 0.08),
                blurRadius: selected ? 8 : 5,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                const Icon(Icons.check_rounded, size: 14, color: Colors.white),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'Alexandria',
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                  color: selected ? Colors.white : Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _groupChip({
    Key? key,
    required String label,
    required IconData icon,
    required bool full,
    required VoidCallback? onTap,
  }) {
    return GestureDetector(
      key: key,
      onTap: onTap,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: full ? teal500 : Colors.white.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: full
                            ? teal500.withValues(alpha: 0.35)
                            : Colors.black.withValues(alpha: 0.08),
                        blurRadius: full ? 8 : 5,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        full ? Icons.check_circle_rounded : icon,
                        size: 16,
                        color: full ? Colors.white : Stitch.aqua,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: TextStyle(
                          fontFamily: 'Alexandria',
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                          color: full ? Colors.white : Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }

  Widget _buildClassFilter() {
    final classes = _availableClasses;
    return Row(
      children: [
        const Icon(Icons.class_, color: Colors.white, size: 16),
        const SizedBox(width: 8),
        Expanded(
          child: SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _classChip(
                  label: 'كل الفصول',
                  selected: _selectedClasses.isEmpty,
                  onTap: _sending
                      ? null
                      : () => setState(() => _selectedClasses.clear()),
                ),
                ...classes.map(
                  (c) => _classChip(
                    label: c,
                    selected: _selectedClasses.contains(c),
                    onTap: _sending ? null : () => _toggleClass(c),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _personTile(UserModel u) {
    final selected = _selectedIds.contains(u.id);
    return Material(
      color: Colors.white.withValues(alpha: 0.04),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _sending
            ? null
            : () => setState(() {
                  selected ? _selectedIds.remove(u.id) : _selectedIds.add(u.id);
                }),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              AvatarDisplayWidget(
                user: u,
                size: 40,
                showBorder: false,
                borderWidth: 0,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      u.fullName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Alexandria',
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        _groupLabel(u.userType),
                        if (u.userClass.isNotEmpty) u.userClass,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Alexandria',
                        fontSize: 11.5,
                        color: Stitch.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Checkbox(
                value: selected,
                activeColor: teal500,
                onChanged: _sending
                    ? null
                    : (v) => setState(() {
                          v == true
                              ? _selectedIds.add(u.id)
                              : _selectedIds.remove(u.id);
                        }),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _message(String text) => Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(fontFamily: 'Alexandria', color: Colors.white),
          ),
        ),
      );

  Widget _buildSendBar() {
    final count = _selectedIds.length;
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        MediaQuery.of(context).padding.bottom + 12,
      ),
      decoration: BoxDecoration(
        color: Stitch.card,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_sending) ...[
            LinearProgressIndicator(
              value: _total == 0 ? null : (_sent + _failed) / _total,
              color: teal500,
              backgroundColor: Colors.white.withValues(alpha: 0.12),
            ),
            const SizedBox(height: 8),
            Text(
              'جارٍ الإرسال... ${_sent + _failed} / $_total',
              style: const TextStyle(fontFamily: 'Alexandria', color: Colors.white),
            ),
            const SizedBox(height: 8),
          ],
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed: _canSend ? _confirmAndSend : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: readableFilled(teal500),
                foregroundColor: onColorFor(readableFilled(teal500)),
                disabledBackgroundColor: Colors.grey[300],
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              icon: const Icon(Icons.send_rounded),
              label: Text(
                count == 0 ? 'اختر المستلمين' : 'إرسال إلى $count',
                style: const TextStyle(
                  fontFamily: 'Alexandria',
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

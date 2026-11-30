import 'package:church/core/constants/strings.dart';
import 'package:church/core/models/hymn_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/users_reopsitory.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../core/models/family_scope.dart';
import '../../../core/models/hymn_recitation.dart';
import '../../../core/repositories/hymn_recitation_repository.dart';
import '../../../core/services/audio_player_service.dart';
import '../../../core/services/hymn_download_service.dart';
import '../../../core/services/hymns_service.dart';
import '../stitch_widgets.dart';
import 'add_hymn_screen.dart';
import 'coptic_alphabet/coptic_alphabet_screen.dart';
import 'edit_hymn_screen.dart';
import 'hymn_library_view.dart';
import 'hymn_player_bar.dart';
import 'hymn_reader_view.dart';
import 'hymn_recitation_widgets.dart';
import 'hymn_video_player.dart';

/// Hymns section: library (Stitch `_11`) ⇄ reader + player (Stitch `_12`).
/// The views live in their own files; this screen loads the user and data
/// and wires navigation, recitations and the staff menu.
class HymnsScreen extends StatefulWidget {
  /// Opens straight into this hymn (e.g. «لحن الأسبوع» on the home screen).
  final HymnModel? initialHymn;

  const HymnsScreen({super.key, this.initialHymn});

  @override
  State<HymnsScreen> createState() => _HymnsScreenState();
}

class _HymnsScreenState extends State<HymnsScreen> {
  final HymnsService _hymnsService = HymnsService();
  final AudioPlayerService _player = AudioPlayerService();
  final HymnDownloadService _downloads = HymnDownloadService();
  final UsersRepository _users = UsersRepository();
  final HymnRecitationRepository _recitations = HymnRecitationRepository();

  HymnModel? _selected;
  UserModel? _user;
  Stream<List<HymnModel>>? _hymns;
  Stream<Map<String, HymnRecitation>>? _mine;
  Stream<List<HymnRecitation>>? _pending;
  bool _fabOpen = false;

  bool get _isChild => _user?.userType == UserType.child;
  bool get _canManage =>
      _user != null &&
      (_user!.userType == UserType.servant ||
          _user!.userType == UserType.superServant ||
          _user!.userType == UserType.priest);

  @override
  void initState() {
    super.initState();
    _player.initialize();
    _hymns = _hymnsService.getAllHymns();
    _loadUser();
    final first = widget.initialHymn;
    if (first != null) _selected = first;
  }

  Future<void> _loadUser() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      final u = await _users.getUserById(uid);
      if (!mounted) return;
      setState(() {
        _user = u;
        if (u.userClass.isNotEmpty) {
          _hymns = _hymnsService.getHymnsByUserClass(u.userClass);
        }
        if (u.userType == UserType.child) {
          _mine = _recitations.watchMine(u.id);
        } else if (_canManage) {
          _pending = _recitations.watchPending(
            scope: FamilyScope.restrictionFor(u),
          );
        }
      });
    } catch (e) {
      debugPrint('Error loading current user: $e');
    }
  }

  @override
  void dispose() {
    _player.stop();
    super.dispose();
  }

  void _open(HymnModel h) {
    _player.stop();
    setState(() => _selected = h);
  }

  void _close() {
    _player.stop();
    setState(() => _selected = null);
  }

  @override
  Widget build(BuildContext context) {
    final h = _selected;
    return PopScope(
      canPop: h == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selected != null) _close();
      },
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: StitchScaffold(
          appBar: _appBar(h),
          floatingActionButton: _canManage ? _fabMenu() : null,
          body: h == null ? _library() : _reader(h),
        ),
      ),
    );
  }

  PreferredSizeWidget _appBar(HymnModel? h) => AppBar(
    backgroundColor: const Color(0xCC00222A),
    foregroundColor: Colors.white,
    leading: h == null
        ? null
        : IconButton(
            key: const Key('hymn-back'),
            tooltip: 'رجوع للقائمة',
            icon: const Icon(Icons.arrow_forward_rounded),
            onPressed: _close,
          ),
    title: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          h == null ? hymns : h.arabicTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        Text(
          h == null
              ? 'ألحان البرنامج التعليمي • مرتبة طقسياً'
              : (h.occasion ?? 'لحن'),
          style: const TextStyle(fontSize: 11, color: Stitch.inkMuted),
        ),
      ],
    ),
    actions: [
      if (h == null && _pending != null)
        StreamBuilder<List<HymnRecitation>>(
          stream: _pending,
          builder: (context, snap) {
            final n = snap.data?.length ?? 0;
            return IconButton(
              key: const Key('hymn-reviews'),
              tooltip: 'تسميعات الألحان',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => HymnRecitationsReviewScreen(reviewer: _user!),
                ),
              ),
              icon: Badge(
                isLabelVisible: n > 0,
                label: Text('$n'),
                child: const Icon(Icons.record_voice_over_rounded),
              ),
            );
          },
        ),
    ],
  );

  Widget _library() => StreamBuilder<List<HymnModel>>(
    stream: _hymns,
    builder: (context, hs) {
      if (hs.hasError) {
        return const Center(
          child: Text(
            'تعذّر تحميل الألحان. حاول مرة أخرى.',
            style: TextStyle(color: Colors.white),
          ),
        );
      }
      if (!hs.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      return StreamBuilder<Map<String, HymnRecitation>>(
        stream: _mine ?? const Stream.empty(),
        builder: (context, rs) => HymnLibraryView(
          hymns: hs.data!,
          recitations: rs.data ?? const {},
          isChild: _isChild,
          userClass: _user?.userClass,
          onOpen: _open,
          onCopticLesson: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const CopticAlphabetScreen()),
          ),
        ),
      );
    },
  );

  Widget _reader(HymnModel h) => Stack(
    children: [
      HymnReaderView(
        key: ValueKey('reader-${h.id}'),
        hymn: h,
        extras: [
          if ((h.videoUrl ?? '').isNotEmpty)
            StitchCard(
              child: HymnVideoPlayer(
                key: ValueKey(h.videoUrl),
                url: h.videoUrl!,
              ),
            ),
        ],
        footer: [
          if (_isChild)
            HymnRecitationCard(
              key: ValueKey('recite-${h.id}'),
              child: _user!,
              hymn: h,
              repository: _recitations,
            ),
        ],
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: SafeArea(
          top: false,
          child: HymnPlayerBar(
            key: ValueKey('player-${h.id}'),
            hymn: h,
            player: _player,
            downloads: _downloads,
          ),
        ),
      ),
    ],
  );

  // ---------------------------------------------------------------- staff

  Widget _fabMenu() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      if (_fabOpen) ...[
        _fabItem('تعديل لحن', Icons.edit_rounded, () async {
          setState(() => _fabOpen = false);
          final ok = await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => EditHymnScreen(initialHymn: _selected),
            ),
          );
          if (ok == true && mounted) _snack('تم تحديث اللحن بنجاح');
        }),
        const SizedBox(height: 10),
        _fabItem('إضافة لحن جديد', Icons.add_rounded, () async {
          setState(() => _fabOpen = false);
          final ok = await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => AddHymnScreen(currentUser: _user!),
            ),
          );
          if (ok == true && mounted) _snack('تم إضافة اللحن بنجاح');
        }),
        const SizedBox(height: 14),
      ],
      Padding(
        padding: EdgeInsets.only(bottom: _selected == null ? 0 : 150),
        child: FloatingActionButton(
          key: const Key('hymn-fab'),
          backgroundColor: Stitch.gold,
          foregroundColor: Stitch.ground,
          onPressed: () => setState(() => _fabOpen = !_fabOpen),
          child: Icon(_fabOpen ? Icons.close_rounded : Icons.edit_note_rounded),
        ),
      ),
    ],
  );

  Widget _fabItem(String label, IconData icon, VoidCallback onTap) => Material(
    color: Stitch.card,
    borderRadius: BorderRadius.circular(14),
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Stitch.gold, size: 20),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
}

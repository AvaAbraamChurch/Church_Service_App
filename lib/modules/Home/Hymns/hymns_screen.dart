import 'package:audioplayers/audioplayers.dart';
import 'package:church/core/constants/strings.dart';
import 'package:church/core/models/hymn_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/users_reopsitory.dart';
import 'package:church/core/styles/themeScaffold.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../core/services/audio_player_service.dart';
import '../../../core/services/hymn_download_service.dart';
import '../../../core/services/hymns_service.dart';
import '../../../core/styles/colors.dart';
import 'add_hymn_screen.dart';
import 'coptic_alphabet/coptic_alphabet_screen.dart';
import 'edit_hymn_screen.dart';
import 'hymn_video_player.dart';

class HymnsScreen extends StatefulWidget {
  const HymnsScreen({super.key});

  @override
  State<HymnsScreen> createState() => _HymnsScreenState();
}

class _HymnsScreenState extends State<HymnsScreen> {
  final HymnsService _hymnsService = HymnsService();
  final AudioPlayerService _audioPlayerService = AudioPlayerService();
  final HymnDownloadService _downloadService = HymnDownloadService();
  bool _isDownloaded = false;
  bool _isDownloading = false;
  double _downloadProgress = 0;
  final UsersRepository _usersRepository = UsersRepository();
  final ScrollController _scrollController = ScrollController();
  static const String _copticFontFamily = 'Athanasius';
  HymnModel? _selectedHymn;
  String? _currentUserClass;
  UserModel? _currentUser;
  bool _isFabMenuOpen = false;

  @override
  void initState() {
    super.initState();
    _audioPlayerService.initialize();
    _loadCurrentUserClass();
  }

  /// Load the current user's class from Firebase
  Future<void> _loadCurrentUserClass() async {
    try {
      final userId = FirebaseAuth.instance.currentUser?.uid;
      if (userId != null) {
        final userDoc = await _usersRepository.getUserById(userId);
        if (mounted) {
          setState(() {
            _currentUser = userDoc;
            _currentUserClass = userDoc.userClass;
          });
        }
      }
    } catch (e, st) {
      // Log to help diagnose failures loading the current user
      // ignore: avoid_print
      debugPrint('Error loading current user class: $e');
      // ignore: avoid_print
      debugPrint(st.toString());
    }
  }

  /// Initialize or update the video player controller for the selected hymn
  /// Check if current user can manage hymns (servant, superServant, or priest)
  bool get _canManageHymns {
    if (_currentUser == null) return false;
    return _currentUser!.userType == UserType.servant ||
        _currentUser!.userType == UserType.superServant ||
        _currentUser!.userType == UserType.priest;
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _audioPlayerService.stop();
    super.dispose();
  }


  @override
  Widget build(BuildContext context) {
    final bool viewingHymn = _selectedHymn != null;
    return ThemedScaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
        leading: viewingHymn
            ? IconButton(
                icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white),
                tooltip: 'رجوع للقائمة',
                onPressed: () {
                  _audioPlayerService.stop();
                  setState(() => _selectedHymn = null);
                },
              )
            : null,
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              viewingHymn ? _selectedHymn!.arabicTitle : hymns,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 3),
            Container(
              width: 34,
              height: 2,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(2),
                gradient: LinearGradient(
                  colors: [
                    AppColors.accent,
                    AppColors.accent.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: _canManageHymns ? _buildFabMenu() : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
      body: viewingHymn
          ? Stack(
              children: [
                _buildBookStyleContent(),
                _buildFloatingAudioPlayer(),
              ],
            )
          : _buildHymnLibrary(),
    );
  }

  /// Open a hymn into the reading view (resets media + download state).
  void _openHymn(HymnModel hymn) {
    setState(() {
      _selectedHymn = hymn;
      _isDownloaded = false;
      _isDownloading = false;
      _downloadProgress = 0;
    });
    _refreshDownloadStatus();
  }

  String _firstGlyph(String s) {
    final t = s.trim();
    return t.isEmpty ? '♪' : t.substring(0, 1);
  }

  /// Browsable library grouped by liturgical occasion.
  Widget _buildHymnLibrary() {
    return StreamBuilder<List<HymnModel>>(
      stream: _currentUserClass != null
          ? _hymnsService.getHymnsByUserClass(_currentUserClass!)
          : _hymnsService.getAllHymns(),
      builder: (context, snapshot) {
        // The alphabet lesson is bundled with the app, so it stays
        // reachable while hymns load, fail (offline) or are empty.
        Widget withLesson(Widget child) => ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              children: [
                _buildCopticLessonCard(),
                const SizedBox(height: 48),
                child,
              ],
            );
        if (snapshot.connectionState == ConnectionState.waiting) {
          return withLesson(const Center(
            child: CircularProgressIndicator(color: Colors.white),
          ));
        }
        if (snapshot.hasError) {
          return withLesson(const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'تعذّر تحميل الألحان. حاول مرة أخرى.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white),
              ),
            ),
          ));
        }
        final all = snapshot.data ?? [];
        final seen = <String>{};
        final unique = <HymnModel>[];
        for (final h in all) {
          final id = h.id.trim();
          if (id.isEmpty || seen.contains(id)) continue;
          seen.add(id);
          unique.add(h);
        }
        if (unique.isEmpty) return withLesson(_buildEmptyLibrary());

        final groups = <String, List<HymnModel>>{};
        for (final h in unique) {
          final key = (h.occasion == null || h.occasion!.trim().isEmpty)
              ? 'ألحان عامة'
              : h.occasion!.trim();
          groups.putIfAbsent(key, () => []).add(h);
        }
        for (final list in groups.values) {
          list.sort((a, b) => a.order.compareTo(b.order));
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          children: [
            _buildCopticLessonCard(),
            if (_currentUserClass != null) _buildClassFilterChip(),
            for (final entry in groups.entries) ...[
              _buildOccasionHeader(entry.key),
              for (final h in entry.value) _buildHymnCard(h),
            ],
          ],
        );
      },
    );
  }

  /// Entry point to the Coptic alphabet lesson.
  Widget _buildCopticLessonCard() {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(15),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const CopticAlphabetScreen()),
          ),
          child: Ink(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(15),
              border:
                  Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
              gradient: LinearGradient(
                colors: [
                  AppColors.accent.withValues(alpha: 0.22),
                  teal900.withValues(alpha: 0.6),
                ],
              ),
            ),
            child: Row(
              children: [
                const Text(
                  'Aa',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontFamily: _copticFontFamily,
                    fontSize: 32,
                    color: AppColors.accent,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'تعلّم الحروف القبطية',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '٣٢ حرفاً — الاسم والنطق وكلمة لكل حرف',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.65),
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_left, color: AppColors.accent),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildClassFilterChip() {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 2),
      child: Align(
        alignment: Alignment.centerRight,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          decoration: BoxDecoration(
            color: AppColors.accent.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: AppColors.accent.withValues(alpha: 0.25)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.filter_list_rounded,
                  size: 15, color: AppColors.accent),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  'ألحان فصلك: $_currentUserClass',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.accent,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOccasionHeader(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 20, 2, 12),
      child: Row(
        children: [
          Text(
            text,
            style: const TextStyle(
              color: AppColors.accent,
              fontSize: 13,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.4,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.accent.withValues(alpha: 0.4),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          const Text('✛',
              style: TextStyle(color: AppColors.accentDark, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _buildHymnCard(HymnModel hymn) {
    final hasAudio = hymn.audioUrl != null && hymn.audioUrl!.isNotEmpty;
    final hasVideo = hymn.videoUrl != null && hymn.videoUrl!.isNotEmpty;
    final initial = _firstGlyph(
      hymn.copticTitle.isNotEmpty ? hymn.copticTitle : hymn.arabicTitle,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(15),
          onTap: () => _openHymn(hymn),
          child: Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: teal900.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(15),
              border:
                  Border.all(color: AppColors.accent.withValues(alpha: 0.16)),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                        color: AppColors.accent.withValues(alpha: 0.35)),
                    gradient: RadialGradient(
                      colors: [
                        AppColors.accent.withValues(alpha: 0.28),
                        AppColors.accent.withValues(alpha: 0.04),
                      ],
                    ),
                  ),
                  child: Text(
                    initial,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontFamily: _copticFontFamily,
                      fontSize: 22,
                      color: AppColors.accent,
                    ),
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hymn.arabicTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (hymn.copticTitle.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            hymn.copticTitle,
                            textDirection: TextDirection.ltr,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: _copticFontFamily,
                              fontSize: 13,
                              color: Colors.white.withValues(alpha: 0.55),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (hasAudio) _mediaGlyph(Icons.volume_up_rounded),
                if (hasVideo)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _mediaGlyph(Icons.smart_display_rounded),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _mediaGlyph(IconData icon) {
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.accent.withValues(alpha: 0.10),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.30)),
      ),
      child: Icon(icon, size: 14, color: AppColors.accent),
    );
  }

  Widget _buildEmptyLibrary() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.library_music_outlined,
              size: 60, color: Colors.white.withValues(alpha: 0.5)),
          const SizedBox(height: 14),
          const Text(
            'لا توجد ألحان متاحة',
            style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }


  Widget _buildBookStyleContent() {
    final h = _selectedHymn!;
    final hasVideo = h.videoUrl != null && h.videoUrl!.isNotEmpty;
    return SingleChildScrollView(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border:
                  Border.all(color: AppColors.accent.withValues(alpha: 0.22)),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  teal800.withValues(alpha: 0.72),
                  teal900.withValues(alpha: 0.72),
                ],
              ),
            ),
            child: Column(
              children: [
                if (h.occasion != null && h.occasion!.trim().isNotEmpty)
                  Text(
                    h.occasion!.trim(),
                    style: const TextStyle(
                      color: AppColors.accent,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                    ),
                  ),
                if (h.copticTitle.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      h.copticTitle,
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        fontFamily: _copticFontFamily,
                        fontSize: 26,
                        color: AppColors.accent,
                      ),
                    ),
                  ),
                const SizedBox(height: 6),
                Text(
                  h.arabicTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 23,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (h.title.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      h.title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.6),
                        fontSize: 14,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (h.description != null && h.description!.trim().isNotEmpty) ...[
            _buildSectionPanel(
              title: 'عن اللحن',
              icon: Icons.info_outline_rounded,
              child: Text(
                h.description!.trim(),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 14.5,
                  height: 1.8,
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (hasVideo)
            _buildSectionPanel(
              title: 'الفيديو',
              icon: Icons.smart_display_rounded,
              child: _buildModernVideoPlayer(),
            ),
          if (hasVideo) const SizedBox(height: 16),
          _buildLyricsBook(h),
        ],
      ),
    );
  }

  Widget _buildSectionPanel({
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: teal900.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppColors.accent),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            height: 2,
            width: 46,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(2),
              gradient: const LinearGradient(
                colors: [AppColors.accent, Colors.transparent],
              ),
            ),
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  Widget _buildLyricsBook(HymnModel h) {
    final sections = <Widget>[];
    if (h.copticLyrics != null && h.copticLyrics!.trim().isNotEmpty) {
      sections.add(_buildScriptSection(
        'القبطية',
        h.copticLyrics!,
        direction: TextDirection.ltr,
        fontFamily: _copticFontFamily,
        coptic: true,
      ));
    }
    if (h.copticArlyrics != null && h.copticArlyrics!.trim().isNotEmpty) {
      sections.add(_buildScriptSection('قبطي معرّب', h.copticArlyrics!));
    }
    if (h.arabicLyrics != null && h.arabicLyrics!.trim().isNotEmpty) {
      sections.add(_buildScriptSection('العربية', h.arabicLyrics!));
    }
    if (sections.isEmpty) {
      return _buildSectionPanel(
        title: 'الكلمات',
        icon: Icons.menu_book_rounded,
        child: Text(
          'لا توجد كلمات لهذا اللحن بعد.',
          style: TextStyle(color: Colors.white.withValues(alpha: 0.6)),
        ),
      );
    }
    return Column(
      children: [
        for (int i = 0; i < sections.length; i++) ...[
          sections[i],
          if (i < sections.length - 1) const SizedBox(height: 14),
        ],
      ],
    );
  }

  Widget _buildScriptSection(
    String title,
    String lyrics, {
    TextDirection direction = TextDirection.rtl,
    String? fontFamily,
    bool coptic = false,
  }) {
    final verses =
        lyrics.split('\n\n').where((v) => v.trim().isNotEmpty).toList();
    final verseList = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (int i = 0; i < verses.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i < verses.length - 1 ? 16 : 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [red500, red700],
                    ),
                  ),
                  child: Text(
                    '${i + 1}',
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    verses[i].trim(),
                    textDirection: direction,
                    style: TextStyle(
                      fontSize: coptic ? 22 : 16,
                      height: 1.9,
                      color: Colors.white.withValues(alpha: 0.92),
                      letterSpacing: 0.2,
                      fontFamily: fontFamily,
                      fontFamilyFallback:
                          fontFamily == null ? null : const ['Alexandria'],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
    return _buildSectionPanel(
      title: title,
      icon: Icons.menu_book_rounded,
      child: SizedBox(
        width: double.infinity,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: teal900.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(10),
            border:
                Border.all(color: AppColors.accent.withValues(alpha: 0.10)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: CustomPaint(
              painter: _NotebookLinesPainter(
                lineColor: Colors.white.withValues(alpha: 0.06),
                marginColor: red500.withValues(alpha: 0.28),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: verseList,
              ),
            ),
          ),
        ),
      ),
    );
  }


  // Format duration as mm:ss
  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));
    return '$minutes:$seconds';
  }

  // Build modern video player with enhanced controls
  // Handles both YouTube links and uploaded (direct) files via HymnVideoPlayer.
  Widget _buildModernVideoPlayer() {
    final url = _selectedHymn?.videoUrl;
    if (url == null || url.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HymnVideoPlayer(key: ValueKey(url), url: url),
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(Icons.touch_app_rounded,
                size: 15, color: Colors.white.withValues(alpha: 0.5)),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'اضغط على الفيديو للتشغيل، واستخدم الشريط للتقديم أو ملء الشاشة',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.5),
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }


  // ── Offline download helpers ────────────────────────────────────────────
  Future<void> _refreshDownloadStatus() async {
    final hymn = _selectedHymn;
    if (hymn == null || hymn.audioUrl == null || hymn.audioUrl!.isEmpty) return;
    final downloaded =
        await _downloadService.isDownloaded(hymn.id, hymn.audioUrl!);
    if (mounted && identical(_selectedHymn, hymn)) {
      setState(() => _isDownloaded = downloaded);
    }
  }

  Future<void> _downloadSelectedHymn() async {
    final hymn = _selectedHymn;
    if (hymn == null || hymn.audioUrl == null || hymn.audioUrl!.isEmpty) return;
    if (_isDownloading) return;
    setState(() {
      _isDownloading = true;
      _downloadProgress = 0;
    });
    try {
      await _downloadService.download(
        hymn.id,
        hymn.audioUrl!,
        onProgress: (p) {
          if (mounted && identical(_selectedHymn, hymn)) {
            setState(() => _downloadProgress = p);
          }
        },
      );
      if (mounted && identical(_selectedHymn, hymn)) {
        setState(() {
          _isDownloaded = true;
          _isDownloading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم تحميل اللحن للاستماع بدون إنترنت'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isDownloading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('فشل تحميل اللحن: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _deleteSelectedDownload() async {
    final hymn = _selectedHymn;
    if (hymn == null || hymn.audioUrl == null || hymn.audioUrl!.isEmpty) return;
    await _downloadService.delete(hymn.id, hymn.audioUrl!);
    if (mounted && identical(_selectedHymn, hymn)) {
      setState(() => _isDownloaded = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حذف اللحن المحمّل')),
      );
    }
  }

  Widget _buildDownloadButton() {
    if (_isDownloading) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10.0),
        child: SizedBox(
          width: 26,
          height: 26,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CircularProgressIndicator(
                strokeWidth: 2,
                value: _downloadProgress > 0 ? _downloadProgress : null,
                valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
              ),
              if (_downloadProgress > 0)
                Text(
                  '${(_downloadProgress * 100).round()}',
                  style: const TextStyle(color: Colors.white, fontSize: 9),
                ),
            ],
          ),
        ),
      );
    }
    return IconButton(
      onPressed: _isDownloaded ? _deleteSelectedDownload : _downloadSelectedHymn,
      icon: Icon(
        _isDownloaded ? Icons.download_done : Icons.download_outlined,
      ),
      color: _isDownloaded ? Colors.greenAccent : Colors.white,
      iconSize: 26,
      tooltip: _isDownloaded
          ? 'حذف التحميل'
          : 'تحميل للاستماع بدون إنترنت',
    );
  }

  // Build floating audio player bar at the bottom
  Widget _buildFloatingAudioPlayer() {
    if (_selectedHymn == null || _selectedHymn!.audioUrl == null) {
      return const SizedBox.shrink();
    }

    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: ValueListenableBuilder<PlayerState>(
        valueListenable: _audioPlayerService.playerStateNotifier,
        builder: (context, playerState, child) {
          final isCurrentAudio = _audioPlayerService.isCurrentAudio(
            _selectedHymn!.audioUrl!,
          );

          // Always show the floating player if the hymn has an audioUrl

          return Container(
            decoration: BoxDecoration(
              color: teal900,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.3),
                  blurRadius: 10,
                  offset: const Offset(0, -3),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Progress slider
                ValueListenableBuilder<Duration>(
                  valueListenable: _audioPlayerService.positionNotifier,
                  builder: (context, position, child) {
                    return ValueListenableBuilder<Duration>(
                      valueListenable: _audioPlayerService.durationNotifier,
                      builder: (context, duration, child) {
                        return SliderTheme(
                          data: SliderThemeData(
                            trackHeight: 2,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 6,
                            ),
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 12,
                            ),
                            activeTrackColor: AppColors.accent,
                            inactiveTrackColor: Colors.white.withValues(
                              alpha: 0.3,
                            ),
                            thumbColor: AppColors.accent,
                            overlayColor: AppColors.accent.withValues(alpha: 0.2),
                          ),
                          child: Slider(
                            value: position.inSeconds.toDouble(),
                            max: duration.inSeconds > 0
                                ? duration.inSeconds.toDouble()
                                : 1.0,
                            onChanged: (value) async {
                              await _audioPlayerService.seek(
                                Duration(seconds: value.toInt()),
                              );
                            },
                          ),
                        );
                      },
                    );
                  },
                ),

                // Player controls
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16.0,
                    vertical: 8.0,
                  ),
                  child: Row(
                    children: [
                      // Hymn info
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _selectedHymn!.arabicTitle,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            ValueListenableBuilder<Duration>(
                              valueListenable:
                                  _audioPlayerService.positionNotifier,
                              builder: (context, position, child) {
                                return ValueListenableBuilder<Duration>(
                                  valueListenable:
                                      _audioPlayerService.durationNotifier,
                                  builder: (context, duration, child) {
                                    return Text(
                                      '${_formatDuration(position)} / ${_formatDuration(duration)}',
                                      style: TextStyle(
                                        color: Colors.white.withValues(
                                          alpha: 0.8,
                                        ),
                                        fontSize: 12,
                                      ),
                                    );
                                  },
                                );
                              },
                            ),
                          ],
                        ),
                      ),

                      // Control buttons
                      ValueListenableBuilder<bool>(
                        valueListenable: _audioPlayerService.isLoadingNotifier,
                        builder: (context, isLoading, child) {
                          final isPlaying =
                              isCurrentAudio &&
                              playerState == PlayerState.playing;
                          final isPaused =
                              isCurrentAudio &&
                              playerState == PlayerState.paused;

                          return Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Download-for-offline button
                              _buildDownloadButton(),
                              // Stop button - only show when audio is loaded
                              if (isCurrentAudio &&
                                  !_audioPlayerService.isStopped)
                                IconButton(
                                  onPressed: isLoading
                                      ? null
                                      : () async {
                                          await _audioPlayerService.stop();
                                        },
                                  icon: const Icon(Icons.stop),
                                  color: Colors.white,
                                  iconSize: 28,
                                ),

                              // Play/Pause button
                              if (isLoading)
                                const Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 12.0,
                                  ),
                                  child: SizedBox(
                                    width: 28,
                                    height: 28,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        Colors.white,
                                      ),
                                    ),
                                  ),
                                )
                              else
                                IconButton(
                                  onPressed: () async {
                                    try {
                                      if (isPlaying) {
                                        await _audioPlayerService.pause();
                                      } else if (isPaused) {
                                        await _audioPlayerService.resume();
                                      } else {
                                        final localPath =
                                            await _downloadService
                                                .localPathIfDownloaded(
                                          _selectedHymn!.id,
                                          _selectedHymn!.audioUrl!,
                                        );
                                        await _audioPlayerService.play(
                                          _selectedHymn!.audioUrl!,
                                          filePath: localPath,
                                        );
                                      }
                                    } catch (e) {
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'خطأ في تشغيل الصوت: $e',
                                            ),
                                            backgroundColor: Colors.red,
                                          ),
                                        );
                                      }
                                    }
                                  },
                                  icon: Icon(
                                    isPlaying ? Icons.pause : Icons.play_arrow,
                                  ),
                                  color: Colors.white,
                                  iconSize: 36,
                                ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Build FAB with menu for managing hymns (Add, Edit)
  Widget _buildFabMenu() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        // Menu options (shown when FAB is tapped)
        if (_isFabMenuOpen) ...[
          // Edit option
          _buildFabMenuItem(
            label: 'تعديل لحن',
            icon: Icons.edit,
            onTap: () {
              setState(() => _isFabMenuOpen = false);
              _showEditHymnDialog();
            },
          ),
          const SizedBox(height: 12),

          // Add option
          _buildFabMenuItem(
            label: 'إضافة لحن جديد',
            icon: Icons.add,
            onTap: () {
              setState(() => _isFabMenuOpen = false);
              _showAddHymnDialog();
            },
          ),
          const SizedBox(height: 16),
        ],

        // Main FAB button
        FloatingActionButton(
          onPressed: () {
            setState(() => _isFabMenuOpen = !_isFabMenuOpen);
          },
          backgroundColor: AppColors.accent,
          child: AnimatedRotation(
            turns: _isFabMenuOpen ? 0.125 : 0,
            duration: const Duration(milliseconds: 200),
            child: Icon(
              _isFabMenuOpen ? Icons.close : Icons.menu,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }

  /// Build individual FAB menu item
  Widget _buildFabMenuItem({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          elevation: 4,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                label,
                style: TextStyle(
                  color: teal700,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Material(
          color: teal700,
          borderRadius: BorderRadius.circular(24),
          elevation: 4,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(24),
            child: Container(
              padding: const EdgeInsets.all(12),
              child: Icon(icon, color: Colors.white, size: 24),
            ),
          ),
        ),
      ],
    );
  }

  /// Show dialog to add a new hymn
  void _showAddHymnDialog() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => AddHymnScreen(currentUser: _currentUser!)),
    );

    if (result == true && mounted) {
      // Refresh the hymns list if needed
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم إضافة اللحن بنجاح'),
          backgroundColor: teal500,
        ),
      );
    }
  }

  /// Show dialog to edit the selected hymn
  void _showEditHymnDialog() async {
    // Pass the currently selected hymn if available, otherwise let user choose in edit screen
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => EditHymnScreen(initialHymn: _selectedHymn),
      ),
    );

    if (result == true && mounted) {
      // Refresh the hymns list if needed
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم تحديث اللحن بنجاح'),
          backgroundColor: teal500,
        ),
      );
    }
  }
}

class _NotebookLinesPainter extends CustomPainter {
  final Color lineColor;
  final Color marginColor;
  final double gap;
  final double marginInset;

  const _NotebookLinesPainter({
    required this.lineColor,
    required this.marginColor,
    this.gap = 34,
    this.marginInset = 46,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 1;
    for (double y = gap; y < size.height; y += gap) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
    }
    final marginPaint = Paint()
      ..color = marginColor
      ..strokeWidth = 1.4;
    final mx = size.width - marginInset;
    canvas.drawLine(Offset(mx, 0), Offset(mx, size.height), marginPaint);
  }

  @override
  bool shouldRepaint(covariant _NotebookLinesPainter oldDelegate) =>
      oldDelegate.lineColor != lineColor ||
      oldDelegate.marginColor != marginColor ||
      oldDelegate.gap != gap ||
      oldDelegate.marginInset != marginInset;
}

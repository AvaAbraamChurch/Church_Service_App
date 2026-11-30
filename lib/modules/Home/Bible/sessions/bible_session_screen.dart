import 'dart:async';
import 'package:church/core/styles/button_themes.dart';

import 'package:church/core/models/bible/bible_models.dart';
import 'package:church/core/models/bible/bible_session_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/bible_repository.dart';
import 'package:church/core/repositories/bible_session_repository.dart';
import 'package:church/core/styles/app_dimens.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/core/styles/themeScaffold.dart';
import 'package:church/core/utils/bible/arabic_text.dart';
import 'package:church/core/utils/bible/bible_reference_parser.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' as intl;

import '../bible_reader_screen.dart';
import '../bible_widgets.dart';

/// A live group-reading session.
///
/// * Staff (servant / super-servant / priest) control the passage everyone
///   sees, tap a verse to highlight it for all, watch who joined, and the
///   app automatically credits each attending child's coupon points.
/// * Children follow the host's passage and see the points they earned.
///
/// Everyone who opens a live session is recorded as a participant, with a
/// presence heartbeat so the host can see who is still reading.
class BibleSessionScreen extends StatelessWidget {
  final UserModel user;
  final String sessionId;
  const BibleSessionScreen(
      {super.key, required this.user, required this.sessionId});

  @override
  Widget build(BuildContext context) {
    return ThemedScaffold(
      body: BibleDataBuilder(
        builder: (context, data) =>
            _SessionBody(user: user, sessionId: sessionId, bible: data.bible),
      ),
    );
  }
}

class _SessionBody extends StatefulWidget {
  final UserModel user;
  final String sessionId;
  final Bible bible;
  const _SessionBody(
      {required this.user, required this.sessionId, required this.bible});

  @override
  State<_SessionBody> createState() => _SessionBodyState();
}

class _SessionBodyState extends State<_SessionBody> {
  final _repo = BibleSessionRepository();
  StreamSubscription<BibleSessionModel?>? _sessionSub;
  StreamSubscription<List<BibleSessionParticipant>>? _participantsSub;
  Timer? _heartbeat;

  BibleSessionModel? _session;
  bool _loaded = false;
  bool _joined = false;
  String? _joinError;
  List<BibleSessionParticipant> _participants = const [];
  final Set<String> _awarding = {};
  double _fontSize = BiblePrefs.defaultFontSize;
  bool _tashkeel = true;

  bool get _staff => BibleSessionRepository.isStaff(widget.user);

  @override
  void initState() {
    super.initState();
    BiblePrefs.fontSize().then((v) => mounted ? setState(() => _fontSize = v) : null);
    BiblePrefs.showTashkeel()
        .then((v) => mounted ? setState(() => _tashkeel = v) : null);
    _sessionSub = _repo.watchSession(widget.sessionId).listen(_onSession);
  }

  void _onSession(BibleSessionModel? s) {
    final wasLive = _session?.isLive ?? false;
    setState(() {
      _session = s;
      _loaded = true;
    });
    if (s == null) return;
    if (s.isLive && !_joined && _joinError == null) _join(s);
    if (_staff && _participantsSub == null) {
      _participantsSub =
          _repo.watchParticipants(s.id).listen(_onParticipants);
    }
    if (wasLive && !s.isLive) _stopPresence();
  }

  Future<void> _join(BibleSessionModel s) async {
    if (!_staff && !s.isOpenToClass(widget.user.userClass)) {
      setState(() => _joinError = 'هذه الجلسة ليست لفصلك');
      return;
    }
    _joined = true;
    try {
      await _repo.join(s.id, widget.user);
      _heartbeat = Timer.periodic(const Duration(seconds: 45), (_) {
        _repo.heartbeat(s.id, widget.user.id).catchError((_) {});
      });
    } catch (e) {
      _joined = false;
      if (mounted) setState(() => _joinError = 'تعذر الانضمام للجلسة');
    }
  }

  void _stopPresence() {
    _heartbeat?.cancel();
    _heartbeat = null;
  }

  /// Staff devices credit every child who joined (idempotent per child).
  void _onParticipants(List<BibleSessionParticipant> list) {
    setState(() => _participants = list);
    final s = _session;
    if (s == null || s.pointsPerChild <= 0) return;
    for (final p in list) {
      if (!p.isChild || p.pointsAwarded || _awarding.contains(p.uid)) continue;
      _awarding.add(p.uid);
      _repo
          .awardAttendance(
              session: s, childId: p.uid, awardedBy: widget.user.id)
          .catchError((Object e) {
        debugPrint('Bible session: award failed for ${p.uid}: $e');
        return false;
      }).whenComplete(() {
        // Allow a retry on the next snapshot if it didn't stick.
        if (mounted) _awarding.remove(p.uid);
      });
    }
  }

  @override
  void dispose() {
    _stopPresence();
    _sessionSub?.cancel();
    _participantsSub?.cancel();
    final s = _session;
    if (_joined && s != null && s.isLive) {
      _repo.leave(s.id, widget.user.id).catchError((_) {});
    }
    super.dispose();
  }

  // ------------------------------------------------------------ host actions

  Future<void> _moveTo(BibleBook book, int chapter) async {
    final s = _session;
    if (s == null) return;
    await _repo.setPassage(s.id, book.id, chapter);
  }

  Future<void> _changePassage() async {
    final controller = TextEditingController();
    final result = await showDialog<BibleReferenceResult>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(builder: (ctx, setD) {
          final r = BibleReferenceParser.parse(controller.text, bible: widget.bible);
          return AlertDialog(
            title: const Text('انتقل إلى',
                style: TextStyle(fontFamily: BibleStyle.uiFont)),
            content: TextField(
              controller: controller,
              autofocus: true,
              onChanged: (_) => setD(() {}),
              decoration: InputDecoration(
                hintText: 'مثال: مز ٢٣ أو لو ١٥',
                helperText: controller.text.isEmpty
                    ? null
                    : (r?.error ?? (r == null ? 'شاهد غير معروف' : (r.passage?.label() ?? r.book.fullName))),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: r != null && r.error == null
                    ? () => Navigator.pop(ctx, r)
                    : null,
                child: const Text('انتقال'),
              ),
            ],
          );
        }),
      ),
    );
    controller.dispose();
    if (result == null) return;
    final book = widget.bible.book(result.book.id);
    if (book == null) return;
    await _moveTo(book, result.passage?.chapter ?? book.chapters.first.number);
    final v = result.passage?.verseStart;
    if (v != null && _session != null) {
      await _repo.setHighlightVerse(_session!.id, v);
    }
  }

  Future<void> _toggleHighlight(int verse) async {
    final s = _session;
    if (s == null) return;
    await _repo.setHighlightVerse(s.id, s.highlightVerse == verse ? null : verse);
  }

  Future<void> _end() async {
    final s = _session;
    if (s == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('إنهاء الجلسة؟',
              style: TextStyle(fontFamily: BibleStyle.uiFont)),
          content: const Text(
              'سيتم إنهاء الجلسة لكل المشاركين، وتأكيد نقاط كل من حضر.',
              style: TextStyle(fontFamily: BibleStyle.uiFont)),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: readableFilled(AppColors.danger),
              foregroundColor: onColorFor(readableFilled(AppColors.danger)),),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('إنهاء'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    // Make sure nobody who joined is left without points, then close.
    await _repo.awardAllPending(s, widget.user.id);
    await _repo.endSession(s.id, widget.user.id);
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final s = _session;
    if (!_loaded) {
      return const BibleMessage(
          icon: Icons.sensors, text: 'جارِ فتح الجلسة…', loading: true);
    }
    if (s == null) {
      return const BibleMessage(icon: Icons.help_outline, text: 'الجلسة غير موجودة');
    }
    final book = widget.bible.book(s.bookId) ?? widget.bible.books.first;
    final chapter = book.chapter(s.chapter) ?? book.chapters.first;

    final reader = _ReaderPane(
      book: book,
      chapter: chapter,
      session: s,
      fontSize: _fontSize,
      tashkeel: _tashkeel,
      isHost: _staff && s.isLive,
      onMove: (c) => _moveTo(book, c),
      onPick: () async {
        final n = await showChapterPicker(context, book, current: chapter.number);
        if (n != null) _moveTo(book, n);
      },
      onChangePassage: _changePassage,
      onVerseTap: _toggleHighlight,
    );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
        length: _staff ? 2 : 1,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: BibleStyle.appBar(
            s.title,
            titleWidget: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.title,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontFamily: BibleStyle.uiFont, fontSize: 16)),
                Row(
                  children: [
                    Icon(Icons.circle,
                        size: 9,
                        color: s.isLive ? Colors.redAccent : Colors.white38),
                    const SizedBox(width: AppSpacing.xs),
                    Text(s.isLive ? 'مباشر • ${s.hostName}' : 'انتهت الجلسة',
                        style: const TextStyle(
                            fontFamily: BibleStyle.uiFont,
                            fontSize: 11,
                            color: Colors.white70)),
                  ],
                ),
              ],
            ),
            actions: [
              if (_staff && s.isLive)
                IconButton(
                  tooltip: 'إنهاء الجلسة',
                  icon: const Icon(Icons.stop_circle_outlined),
                  onPressed: _end,
                ),
            ],
            bottom: _staff
                ? TabBar(
                    labelColor: Colors.white,
                    unselectedLabelColor: Colors.white60,
                    indicatorColor: AppColors.accent,
                    labelStyle: const TextStyle(fontFamily: BibleStyle.uiFont),
                    tabs: [
                      const Tab(text: 'القراءة'),
                      Tab(
                          text:
                              'الحضور (${toArabicDigits(_participants.where((p) => p.isChild).length)})'),
                    ],
                  )
                : null,
          ),
          body: _staff
              ? TabBarView(children: [
                  reader,
                  _AttendancePane(session: s, participants: _participants),
                ])
              : Column(
                  children: [
                    _ChildStatusStrip(
                      session: s,
                      user: widget.user,
                      joinError: _joinError,
                    ),
                    Expanded(child: reader),
                  ],
                ),
        ),
      ),
    );
  }
}

/// The shared passage, on the light reading page.
class _ReaderPane extends StatelessWidget {
  final BibleBook book;
  final BibleChapter chapter;
  final BibleSessionModel session;
  final double fontSize;
  final bool tashkeel;
  final bool isHost;
  final ValueChanged<int> onMove;
  final VoidCallback onPick;
  final VoidCallback onChangePassage;
  final ValueChanged<int> onVerseTap;

  const _ReaderPane({
    required this.book,
    required this.chapter,
    required this.session,
    required this.fontSize,
    required this.tashkeel,
    required this.isHost,
    required this.onMove,
    required this.onPick,
    required this.onChangePassage,
    required this.onVerseTap,
  });

  @override
  Widget build(BuildContext context) {
    final i = book.indexOfChapter(chapter.number);
    final prev = i > 0 ? book.chapters[i - 1].number : null;
    final next = i < book.chapters.length - 1 ? book.chapters[i + 1].number : null;
    final label = book.id == 'PSA'
        ? 'المزمور ${toArabicDigits(chapter.number)}'
        : '${book.name} ${toArabicDigits(chapter.number)}';

    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.sm),
      decoration: const BoxDecoration(
        color: BibleStyle.page,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          if (isHost)
            Container(
              color: teal50,
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'الأصحاح السابق',
                    onPressed: prev == null ? null : () => onMove(prev),
                    icon: const Icon(Icons.chevron_right),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: onPick,
                      child: Text(label,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontFamily: BibleStyle.uiFont,
                              fontSize: 15,
                              color: teal900)),
                    ),
                  ),
                  IconButton(
                    tooltip: 'الأصحاح التالي',
                    onPressed: next == null ? null : () => onMove(next),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  IconButton(
                    tooltip: 'انتقل إلى سفر آخر',
                    onPressed: onChangePassage,
                    icon: const Icon(Icons.travel_explore, color: teal700),
                  ),
                ],
              ),
            ),
          if (isHost)
            const Padding(
              padding: EdgeInsets.only(top: AppSpacing.xs),
              child: Text('اضغط على آية لتظليلها عند جميع المشاركين',
                  style: TextStyle(
                      fontFamily: BibleStyle.uiFont,
                      fontSize: 11,
                      color: AppColors.textOnLightMuted)),
            ),
          Expanded(
            child: BibleChapterView(
              key: ValueKey('${book.id}-${chapter.number}'),
              book: book,
              chapter: chapter,
              fontSize: fontSize,
              tashkeel: tashkeel,
              focusVerse: session.highlightVerse,
              onVerseTap: isHost ? onVerseTap : null,
            ),
          ),
        ],
      ),
    );
  }
}

/// Child's view: who is leading, and the points they earned for joining.
class _ChildStatusStrip extends StatelessWidget {
  final BibleSessionModel session;
  final UserModel user;
  final String? joinError;

  const _ChildStatusStrip(
      {required this.session, required this.user, this.joinError});

  @override
  Widget build(BuildContext context) {
    if (joinError != null) {
      return _strip(Icons.block, joinError!, AppColors.danger);
    }
    if (!session.isLive) {
      return _strip(Icons.check_circle_outline,
          'انتهت الجلسة — شكراً لمشاركتك!', AppColors.surfaceMuted);
    }
    return StreamBuilder<BibleSessionParticipant?>(
      stream: BibleSessionRepository().watchMyParticipation(session.id, user.id),
      builder: (context, snap) {
        final me = snap.data;
        if (session.pointsPerChild > 0 && me != null && me.pointsAwarded) {
          return _strip(
            Icons.stars_rounded,
            'حصلت على ${toArabicDigits(me.awardedPoints)} نقاط لحضورك الجلسة 🎉',
            AppColors.accentDark,
          );
        }
        return _strip(
          Icons.sensors,
          session.pointsPerChild > 0
              ? 'أنت في الجلسة — تابع القراءة مع ${session.hostName} '
                  '(${toArabicDigits(session.pointsPerChild)} نقاط للحضور)'
              : 'أنت في الجلسة — تابع القراءة مع ${session.hostName}',
          teal600,
        );
      },
    );
  }

  Widget _strip(IconData icon, String text, Color color) => Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, 0),
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md, vertical: AppSpacing.sm),
        decoration: BoxDecoration(color: color, borderRadius: AppRadius.button),
        child: Row(
          children: [
            Icon(icon, color: Colors.white, size: 20),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(text,
                  style: const TextStyle(
                      fontFamily: BibleStyle.uiFont,
                      fontSize: 12,
                      color: Colors.white)),
            ),
          ],
        ),
      );
}

/// Staff view of who joined, who is online now, and points status.
class _AttendancePane extends StatelessWidget {
  final BibleSessionModel session;
  final List<BibleSessionParticipant> participants;

  const _AttendancePane({required this.session, required this.participants});

  @override
  Widget build(BuildContext context) {
    final children = participants.where((p) => p.isChild).toList();
    final staff = participants.where((p) => !p.isChild).toList();
    final online = children.where((p) => p.isOnline).length;
    final awardedTotal =
        children.fold<int>(0, (s, p) => s + (p.pointsAwarded ? p.awardedPoints : 0));

    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.sm),
      decoration: const BoxDecoration(
        color: BibleStyle.page,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
      ),
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Row(
            children: [
              _stat('انضموا', children.length, Icons.groups_rounded),
              _stat('متصلون الآن', online, Icons.wifi_tethering),
              _stat('نقاط ممنوحة', awardedTotal, Icons.stars_rounded),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          if (children.isEmpty)
            const Padding(
              padding: EdgeInsets.all(AppSpacing.xl),
              child: Text('لم ينضم أي مخدوم بعد',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontFamily: BibleStyle.uiFont,
                      color: AppColors.textOnLightMuted)),
            ),
          for (final p in children) _tile(p),
          if (staff.isNotEmpty) ...[
            const Divider(height: AppSpacing.xxl),
            const Text('الخدام',
                style: TextStyle(
                    fontFamily: BibleStyle.uiFont, fontSize: 13, color: teal800)),
            for (final p in staff) _tile(p),
          ],
        ],
      ),
    );
  }

  Widget _stat(String label, int value, IconData icon) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: AppRadius.button,
            boxShadow: AppElevation.soft,
          ),
          child: Column(
            children: [
              Icon(icon, color: teal600, size: 20),
              Text(toArabicDigits(value),
                  style: const TextStyle(
                      fontFamily: BibleStyle.uiFont, fontSize: 20, color: teal900)),
              Text(label,
                  style: const TextStyle(
                      fontFamily: BibleStyle.uiFont,
                      fontSize: 11,
                      color: AppColors.textOnLightMuted)),
            ],
          ),
        ),
      );

  Widget _tile(BibleSessionParticipant p) {
    final joined = p.joinedAt == null
        ? ''
        : intl.DateFormat('h:mm a', 'ar').format(p.joinedAt!.toLocal());
    final online = session.isLive && p.isOnline;
    Widget trailing;
    if (!p.isChild || session.pointsPerChild <= 0) {
      trailing = const SizedBox.shrink();
    } else if (p.pointsAwarded) {
      trailing = Chip(
        avatar: const Icon(Icons.check, size: 16, color: Colors.white),
        label: Text('+${toArabicDigits(p.awardedPoints)}',
            style: const TextStyle(fontFamily: BibleStyle.uiFont, color: Colors.white)),
        backgroundColor: AppColors.success,
      );
    } else {
      trailing = const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2, color: teal500));
    }
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Stack(
        children: [
          CircleAvatar(
            backgroundColor: teal50,
            child: Text(p.name.isEmpty ? '؟' : p.name.characters.first,
                style: const TextStyle(fontFamily: BibleStyle.uiFont, color: teal700)),
          ),
          PositionedDirectional(
            end: 0,
            bottom: 0,
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: online ? Colors.green : Colors.grey,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ),
        ],
      ),
      title: Text(p.name,
          style: const TextStyle(fontFamily: BibleStyle.uiFont, fontSize: 14)),
      subtitle: Text(
        [
          if (p.userClass.isNotEmpty) p.userClass,
          if (joined.isNotEmpty) 'انضم $joined',
        ].join(' • '),
        style: const TextStyle(fontFamily: BibleStyle.uiFont, fontSize: 11),
      ),
      trailing: trailing,
    );
  }
}

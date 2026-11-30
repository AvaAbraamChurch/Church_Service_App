import 'dart:async';

import 'package:church/core/models/Classes/classes_model.dart';
import 'package:church/core/models/bible/bible_models.dart';
import 'package:church/core/models/bible/bible_session_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/bible_repository.dart';
import 'package:church/core/repositories/bible_session_repository.dart';
import 'package:church/core/repositories/classes_repository.dart';
import 'package:church/core/styles/app_dimens.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/core/styles/themeScaffold.dart';
import 'package:church/core/utils/bible/arabic_text.dart';
import 'package:church/core/utils/bible/bible_reference_parser.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' as intl;

import '../bible_widgets.dart';
import 'bible_session_screen.dart';

/// Compact card for the top of the Bible home screen:
/// * a child sees live sessions open to their class, with a "join" button;
/// * staff see live sessions plus an entry to start/manage sessions.
class BibleSessionsBanner extends StatelessWidget {
  final UserModel user;
  BibleSessionsBanner({super.key, required this.user});

  final BibleSessionRepository _repo = BibleSessionRepository();

  @override
  Widget build(BuildContext context) {
    final staff = BibleSessionRepository.isStaff(user);
    return StreamBuilder<List<BibleSessionModel>>(
      stream: _repo.watchLiveSessions(),
      builder: (context, snap) {
        final live = (snap.data ?? const <BibleSessionModel>[])
            .where((s) => staff || s.isOpenToClass(user.userClass))
            .toList();
        if (live.isEmpty && !staff) return const SizedBox.shrink();

        final first = live.isEmpty ? null : live.first;
        return Material(
          color: first != null ? AppColors.danger : AppColors.surface,
          borderRadius: AppRadius.card,
          child: InkWell(
            borderRadius: AppRadius.card,
            onTap: () {
              if (first != null && (live.length == 1 && !staff)) {
                openBibleSession(context, user, first.id);
              } else {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => BibleSessionsScreen(user: user),
                  ),
                );
              }
            },
            child: Padding(
              padding: AppSpacing.card,
              child: Row(
                children: [
                  Icon(
                    first != null ? Icons.sensors : Icons.groups_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          first != null
                              ? 'جلسة قراءة مباشرة الآن'
                              : 'جلسات القراءة الجماعية',
                          style: const TextStyle(
                            fontFamily: BibleStyle.uiFont,
                            fontSize: 12,
                            color: Colors.white70,
                          ),
                        ),
                        Text(
                          first != null
                              ? (live.length > 1
                                    ? '${first.title} و${toArabicDigits(live.length - 1)} أخرى'
                                    : first.title)
                              : 'ابدأ جلسة ليقرأ معك المخدومون',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: BibleStyle.uiFont,
                            fontSize: 15,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (first != null && !staff)
                    const Chip(
                      label: Text(
                        'انضم',
                        style: TextStyle(
                          fontFamily: BibleStyle.uiFont,
                          color: teal900,
                        ),
                      ),
                      backgroundColor: Colors.white,
                    )
                  else
                    const Icon(Icons.chevron_left, color: Colors.white),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Join (for children/observers) and open a session screen.
Future<void> openBibleSession(
  BuildContext context,
  UserModel user,
  String sessionId,
) {
  return Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => BibleSessionScreen(user: user, sessionId: sessionId),
    ),
  );
}

/// Live sessions (and, for staff, recent history + "start a session").
class BibleSessionsScreen extends StatefulWidget {
  final UserModel user;
  const BibleSessionsScreen({super.key, required this.user});

  @override
  State<BibleSessionsScreen> createState() => _BibleSessionsScreenState();
}

class _BibleSessionsScreenState extends State<BibleSessionsScreen> {
  final _repo = BibleSessionRepository();
  late Future<List<BibleSessionModel>> _history;

  bool get _staff => BibleSessionRepository.isStaff(widget.user);

  @override
  void initState() {
    super.initState();
    _history = _staff
        ? _repo.recentEndedSessions()
        : Future.value(const <BibleSessionModel>[]);
  }

  Future<void> _start() async {
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceLight,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheet),
      builder: (_) => CreateBibleSessionSheet(host: widget.user),
    );
    if (id != null && mounted) {
      await openBibleSession(context, widget.user, id);
      if (mounted) {
        setState(() {
          _history = _repo.recentEndedSessions();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ThemedScaffold(
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: BibleStyle.appBar('جلسات القراءة الجماعية'),
          floatingActionButton: _staff
              ? FloatingActionButton.extended(
                  backgroundColor: AppColors.accent,
                  foregroundColor: teal900,
                  onPressed: _start,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text(
                    'ابدأ جلسة',
                    style: TextStyle(fontFamily: BibleStyle.uiFont),
                  ),

                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                )
              : null,
          body: StreamBuilder<List<BibleSessionModel>>(
            stream: _repo.watchLiveSessions(),
            builder: (context, snap) {
              if (snap.hasError) {
                return const BibleMessage(
                  icon: Icons.error_outline,
                  text: 'تعذر تحميل الجلسات',
                );
              }
              if (!snap.hasData) {
                return const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                );
              }
              final live = snap.data!
                  .where(
                    (s) => _staff || s.isOpenToClass(widget.user.userClass),
                  )
                  .toList();
              return ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.lg,
                  96,
                ),
                children: [
                  _sectionTitle('مباشر الآن'),
                  if (live.isEmpty)
                    _emptyCard(
                      _staff
                          ? 'لا توجد جلسات مباشرة. اضغط «ابدأ جلسة» لبدء القراءة مع المخدومين.'
                          : 'لا توجد جلسة قراءة مباشرة الآن لفصلك.',
                    )
                  else
                    for (final s in live) _sessionTile(s, live: true),
                  if (_staff) ...[
                    const SizedBox(height: AppSpacing.xl),
                    _sectionTitle('جلسات سابقة'),
                    FutureBuilder<List<BibleSessionModel>>(
                      future: _history,
                      builder: (context, h) {
                        if (!h.hasData) {
                          return const Padding(
                            padding: EdgeInsets.all(AppSpacing.lg),
                            child: Center(
                              child: CircularProgressIndicator(
                                color: Colors.white,
                              ),
                            ),
                          );
                        }
                        if (h.data!.isEmpty) {
                          return _emptyCard('لا توجد جلسات سابقة بعد.');
                        }
                        return Column(
                          children: [
                            for (final s in h.data!)
                              _sessionTile(s, live: false),
                          ],
                        );
                      },
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String t) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Text(
      t,
      style: const TextStyle(
        fontFamily: BibleStyle.uiFont,
        fontSize: 15,
        color: AppColors.textOnDark,
      ),
    ),
  );

  Widget _emptyCard(String t) => Container(
    padding: AppSpacing.card,
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: AppRadius.card,
    ),
    child: Text(
      t,
      style: const TextStyle(
        fontFamily: BibleStyle.uiFont,
        fontSize: 13,
        height: 1.6,
        color: AppColors.textOnDarkMuted,
      ),
    ),
  );

  Widget _sessionTile(BibleSessionModel s, {required bool live}) {
    final when = s.createdAt == null
        ? ''
        : intl.DateFormat('d/M  h:mm a', 'ar').format(s.createdAt!);
    final classes = s.targetClasses.isEmpty
        ? 'كل الفصول'
        : s.targetClasses.join('، ');
    return Container(
      margin: AppSpacing.listGap,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: AppRadius.card,
        boxShadow: AppElevation.soft,
      ),
      child: ListTile(
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.card),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.xs,
        ),
        leading: CircleAvatar(
          backgroundColor: live ? AppColors.danger : teal50,
          child: Icon(
            live ? Icons.sensors : Icons.history,
            color: live ? Colors.white : teal700,
          ),
        ),
        title: Text(
          s.title,
          style: const TextStyle(
            fontFamily: BibleStyle.uiFont,
            fontSize: 15,
            color: teal900,
          ),
        ),
        subtitle: Text(
          '${s.passage.label()} • ${s.hostName}\n$classes'
          '${s.pointsPerChild > 0 ? ' • ${toArabicDigits(s.pointsPerChild)} نقاط' : ''}'
          '${when.isEmpty ? '' : '\n$when'}',
          style: const TextStyle(
            fontFamily: BibleStyle.uiFont,
            fontSize: 11,
            height: 1.5,
            color: AppColors.textOnLightMuted,
          ),
        ),
        isThreeLine: true,
        trailing: live
            ? FilledButton(
                style: FilledButton.styleFrom(backgroundColor: teal600,
                foregroundColor: onColorFor(teal600),),
                onPressed: () => openBibleSession(context, widget.user, s.id),
                child: Text(
                  _staff ? 'ادخل' : 'انضم',
                  style: const TextStyle(fontFamily: BibleStyle.uiFont),
                ),
              )
            : const Icon(Icons.chevron_left, color: teal300),
        onTap: () => openBibleSession(context, widget.user, s.id),
      ),
    );
  }
}

/// Bottom sheet where a servant sets up a session: title, starting passage
/// (typed as a reference, e.g. "يو ٣"), which classes may join, and how many
/// coupon points each attending child earns.
class CreateBibleSessionSheet extends StatefulWidget {
  final UserModel host;
  const CreateBibleSessionSheet({super.key, required this.host});

  @override
  State<CreateBibleSessionSheet> createState() =>
      _CreateBibleSessionSheetState();
}

class _CreateBibleSessionSheetState extends State<CreateBibleSessionSheet> {
  final _title = TextEditingController();
  final _ref = TextEditingController(text: 'يو ١');
  final Set<String> _classes = {};
  bool _allClasses = false;
  int _points = 5;
  bool _notify = true;
  bool _saving = false;
  String? _error;

  static const _label = TextStyle(
    fontFamily: BibleStyle.uiFont,
    fontSize: 14,
    color: AppColors.textOnLight,
  );

  @override
  void initState() {
    super.initState();
    final c = widget.host.userClass.trim();
    if (c.isNotEmpty) {
      _classes.add(c);
    } else {
      _allClasses = true;
    }
    BiblePrefs.lastRead().then((p) {
      final bible = BibleRepository.instance.loaded?.bible;
      if (p == null || bible == null || !mounted) return;
      final b = bible.book(p.bookId);
      if (b != null) {
        _ref.text = '${b.name} ${toArabicDigits(p.chapter)}';
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _ref.dispose();
    super.dispose();
  }

  BibleReferenceResult? get _parsed => BibleReferenceParser.parse(
    _ref.text,
    bible: BibleRepository.instance.loaded?.bible,
  );

  Future<void> _create() async {
    final r = _parsed;
    if (r == null || r.error != null) {
      setState(() => _error = r?.error ?? 'اكتب الشاهد مثل: يو ٣ أو مز ٢٣');
      return;
    }
    if (!_allClasses && _classes.isEmpty) {
      setState(() => _error = 'اختر فصلاً واحداً على الأقل');
      return;
    }
    final chapter =
        r.passage?.chapter ??
        BibleRepository.instance.loaded?.bible
            .book(r.book.id)
            ?.chapters
            .first
            .number ??
        1;
    final title = _title.text.trim().isEmpty
        ? 'قراءة ${r.book.name} ${toArabicDigits(chapter)}'
        : _title.text.trim();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = BibleSessionRepository();
      final targetClasses = _allClasses ? const <String>[] : _classes.toList();
      final id = await repo.createSession(
        host: widget.host,
        title: title,
        bookId: r.book.id,
        chapter: chapter,
        targetClasses: targetClasses,
        pointsPerChild: _points,
      );
      if (_notify && mounted) {
        // Fire-and-forget: the host goes straight into the session while
        // the notifications go out in the background.
        final messenger = ScaffoldMessenger.of(context);
        final passageLabel = BiblePassage(
          bookId: r.book.id,
          chapter: chapter,
        ).label();
        unawaited(() async {
          try {
            final n = await repo.notifyChildrenSessionStarted(
              sessionId: id,
              title: title,
              hostName: widget.host.fullName,
              passageLabel: passageLabel,
              targetClasses: targetClasses,
              pointsPerChild: _points,
            );
            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  n == 0
                      ? 'لم يتم إرسال إشعارات (لا يوجد مخدومون في الفصول المختارة)'
                      : 'تم إرسال إشعار الجلسة إلى ${toArabicDigits(n)} مخدوم',
                  style: const TextStyle(fontFamily: BibleStyle.uiFont),
                ),
              ),
            );
          } catch (e) {
            debugPrint('Bible session notifications failed: $e');
          }
        }());
      }
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'تعذر بدء الجلسة، تحقق من الاتصال';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _parsed;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.88,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(AppSpacing.xl),
            children: [
              const Text(
                'جلسة قراءة جديدة',
                style: TextStyle(
                  fontFamily: BibleStyle.uiFont,
                  fontSize: 18,
                  color: teal900,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              TextField(
                controller: _ref,
                onChanged: (_) => setState(() => _error = null),
                decoration: InputDecoration(
                  labelText: 'نبدأ القراءة من',
                  hintText: 'مثال: يو ٣ أو مز ٢٣',
                  helperText:
                      r?.error ??
                      (r == null
                          ? 'اكتب اسم السفر ورقم الأصحاح'
                          : (r.passage?.label() ?? r.book.fullName)),
                  border: const OutlineInputBorder(
                    borderRadius: AppRadius.input,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _title,
                decoration: const InputDecoration(
                  labelText: 'عنوان الجلسة (اختياري)',
                  border: OutlineInputBorder(borderRadius: AppRadius.input),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              const Text('الفصول المسموح لها بالانضمام', style: _label),
              const SizedBox(height: AppSpacing.sm),
              StreamBuilder<List<Model>>(
                stream: ClassesRepository().getAllClasses(),
                builder: (context, snap) {
                  final names = (snap.data ?? const <Model>[])
                      .map((c) => (c.name ?? '').trim())
                      .where((n) => n.isNotEmpty)
                      .toList();
                  return Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      FilterChip(
                        label: const Text(
                          'كل الفصول',
                          style: TextStyle(fontFamily: BibleStyle.uiFont),
                        ),
                        selected: _allClasses,
                        onSelected: (v) => setState(() => _allClasses = v),
                      ),
                      if (!_allClasses)
                        for (final n in {...names, ..._classes})
                          FilterChip(
                            label: Text(
                              n,
                              style: const TextStyle(
                                fontFamily: BibleStyle.uiFont,
                              ),
                            ),
                            selected: _classes.contains(n),
                            onSelected: (v) => setState(
                              () => v ? _classes.add(n) : _classes.remove(n),
                            ),
                          ),
                    ],
                  );
                },
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  const Expanded(
                    child: Text('نقاط لكل مخدوم يحضر الجلسة', style: _label),
                  ),
                  IconButton(
                    onPressed: _points > 0
                        ? () => setState(() => _points--)
                        : null,
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text(
                    toArabicDigits(_points),
                    style: const TextStyle(
                      fontFamily: BibleStyle.uiFont,
                      fontSize: 18,
                      color: teal900,
                    ),
                  ),
                  IconButton(
                    onPressed: _points < 50
                        ? () => setState(() => _points++)
                        : null,
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _notify,
                onChanged: (v) => setState(() => _notify = v),
                title: const Text('إرسال إشعار للمخدومين', style: _label),
                subtitle: const Text(
                  'إشعار لكل مخدومي الفصول المختارة بأن الجلسة بدأت',
                  style: TextStyle(
                    fontFamily: BibleStyle.uiFont,
                    fontSize: 12,
                    color: AppColors.textOnLightMuted,
                  ),
                ),
              ),
              const Text(
                'تُضاف النقاط تلقائياً لكل مخدوم بمجرد انضمامه للجلسة (مرة واحدة فقط).',
                style: TextStyle(
                  fontFamily: BibleStyle.uiFont,
                  fontSize: 12,
                  color: AppColors.textOnLightMuted,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  _error!,
                  style: const TextStyle(
                    fontFamily: BibleStyle.uiFont,
                    color: AppColors.danger,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: teal600,
                  foregroundColor: onColorFor(teal600),
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                ),
                onPressed: _saving ? null : _create,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.play_arrow_rounded),
                label: const Text(
                  'ابدأ الجلسة الآن',
                  style: TextStyle(fontFamily: BibleStyle.uiFont),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

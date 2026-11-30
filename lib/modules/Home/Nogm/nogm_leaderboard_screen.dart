import 'dart:convert';
import 'dart:typed_data';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';

import '../../../core/models/family_option.dart';
import '../../../core/models/family_scope.dart';
import '../../../core/models/nogm/nogm_export.dart';
import '../../../core/models/nogm/nogm_leaderboard.dart';
import '../../../core/models/nogm/nogm_models.dart';
import '../../../core/models/user/user_model.dart';
import '../../../core/repositories/nogm_repository.dart';
import '../../../core/styles/colors.dart';
import 'nogm_style.dart';

/// Staff-only ranking of the family's children by stars this season.
/// (Children can only read their own progress, so there is no child view.)
class NogmLeaderboardScreen extends StatefulWidget {
  final UserModel user;
  final NogmSeason season;
  final NogmRepository? repository;

  /// Saves the exported sheet. Defaults to the platform save dialog.
  final Future<void> Function(String name, Uint8List bytes)? exporter;

  /// Clock used to tell whether the season is over (tests pin it).
  final DateTime Function()? now;

  const NogmLeaderboardScreen({
    super.key,
    required this.user,
    required this.season,
    this.repository,
    this.exporter,
    this.now,
  });

  @override
  State<NogmLeaderboardScreen> createState() => _NogmLeaderboardScreenState();
}

class _NogmLeaderboardScreenState extends State<NogmLeaderboardScreen> {
  late final NogmRepository _repo = widget.repository ?? NogmRepository();
  late final FamilyScope? _scope = FamilyScope.restrictionFor(widget.user);
  late final Stream<List<UserModel>> _children = _repo.watchChildren(
    widget.user,
  );
  late final Stream<Map<String, NogmProgress>> _progress = _repo
      .watchSeasonProgress(widget.season.id, scope: _scope);

  List<UserModel> _kids = const [];
  Map<String, NogmProgress> _prog = const {};

  /// The family the staff viewer narrowed to; null = every family.
  FamilyScope? _family;

  /// Children in the current view (one family, or all).
  List<UserModel> get _shownKids => _family == null
      ? _kids
      : _kids.where((k) => FamilyScope.ofUser(k) == _family).toList();

  Future<void> _export() async {
    final csv = buildSeasonCsv(
      widget.season,
      rankChildren(_shownKids, _prog),
      _prog,
    );
    final bytes = Uint8List.fromList(utf8.encode(csv));
    final name = 'nogm_${widget.season.id}';
    try {
      final save =
          widget.exporter ??
          (String n, Uint8List b) async {
            await FileSaver.instance.saveFile(
              name: n.replaceAll('.csv', ''),
              bytes: b,
              fileExtension: 'csv',
              mimeType: MimeType.csv,
            );
          };
      await save('$name.csv', bytes);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('اتحفظ ملف الموسم')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تعذر حفظ الملف')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return NogmScaffold(
      title: 'ترتيب الأطفال',
      subtitle: 'رصد مباشر • مسار نجم الميلاد',
      actions: [
        IconButton(
          key: const Key('nogm-export'),
          tooltip: 'تصدير ملف الموسم (Excel)',
          icon: const Icon(Icons.download_rounded),
          onPressed: _export,
        ),
      ],
      body: StreamBuilder<List<UserModel>>(
        stream: _children,
        builder: (context, kids) => StreamBuilder<Map<String, NogmProgress>>(
          stream: _progress,
          builder: (context, prog) {
            if (!kids.hasData || !prog.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            _kids = kids.data!;
            _prog = prog.data!;
            if (_kids.isEmpty) {
              return const Center(
                child: Text(
                  'مفيش أطفال لسه',
                  style: TextStyle(color: AppColors.textOnDark),
                ),
              );
            }
            final staff = _scope == null;
            final allBoards = familyBoards(_kids, _prog);
            final boards = _family == null
                ? allBoards
                : allBoards.where((b) => b.family == _family).toList();
            final ended = seasonEnded(
              widget.season,
              (widget.now ?? DateTime.now)(),
            );
            final podium = staff && ended && _family == null
                ? overallTop3(_kids, _prog)
                : const <NogmRankRow>[];
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (staff && allBoards.length > 1) ...[
                  _familyPicker(allBoards.map((b) => b.family).toList()),
                  const SizedBox(height: 12),
                ],
                if (podium.isNotEmpty) _podium(podium),
                for (final b in boards)
                  NogmSection(
                    key: Key(
                      'nogm-board-${b.family.userClass}-${b.family.userGender}',
                    ),
                    icon: Icons.emoji_events_rounded,
                    gradient: nogmGold,
                    title: staff
                        ? FamilyOption(b.family).label
                        : widget.season.title,
                    subtitle: 'الهدف ${widget.season.starTarget} نجمة',
                    children: [for (final r in b.rows) _row(r)],
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _familyPicker(List<FamilyScope> families) {
    Widget chip(Key key, String label, bool selected, VoidCallback onTap) =>
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 8),
          child: GestureDetector(
            key: key,
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: selected
                    ? AppColors.accent
                    : Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selected
                      ? AppColors.accent
                      : Colors.white.withValues(alpha: 0.15),
                ),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: 'Alexandria',
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? const Color(0xFF00363A) : AppColors.textOnDark,
                ),
              ),
            ),
          ),
        );
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          chip(
            const Key('nogm-family-all'),
            'كل الأسر',
            _family == null,
            () => setState(() => _family = null),
          ),
          for (final f in families)
            chip(
              Key('nogm-family-${f.userClass}-${f.userGender}'),
              FamilyOption(f).label,
              _family == f,
              () => setState(() => _family = f),
            ),
        ],
      ),
    );
  }

  /// The overall top 3 across every family, shown once the season is over.
  Widget _podium(List<NogmRankRow> rows) {
    const medals = [
      Color(0xFFE9C46A), // gold
      Color(0xFFCBD5E1), // silver
      Color(0xFFD99A6C), // bronze
    ];
    return NogmSection(
      key: const Key('nogm-podium'),
      icon: Icons.workspace_premium_rounded,
      gradient: nogmGold,
      featured: true,
      title: 'أوائل الموسم على كل الأسر',
      subtitle: widget.season.title,
      children: [
        for (final r in rows)
          Container(
            key: Key('nogm-podium-${r.child.id}'),
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppColors.accent.withValues(alpha: 0.5),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: medals[r.rank - 1],
                  ),
                  child: Text(
                    '${r.rank}',
                    style: const TextStyle(
                      color: Color(0xFF00363A),
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.child.fullName,
                        style: const TextStyle(
                          color: AppColors.textOnDark,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        FamilyOption(FamilyScope.ofUser(r.child)).label,
                        style: const TextStyle(
                          color: AppColors.textOnDarkMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${r.stars} / ${widget.season.starTarget}',
                  style: const TextStyle(
                    color: AppColors.textOnDark,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _row(NogmRankRow r) {
    final top = r.rank <= 3 && r.stars > 0;
    return Container(
      key: Key('nogm-leader-row-${r.child.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: top ? 0.10 : 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: top
              ? AppColors.accent.withValues(alpha: 0.5)
              : Colors.white.withValues(alpha: 0.12),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 32,
            child: Text(
              '${r.rank}',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: top ? AppColors.accent : AppColors.textOnDarkMuted,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              r.child.fullName,
              style: const TextStyle(color: AppColors.textOnDark),
            ),
          ),
          if (r.starReached)
            const Padding(
              padding: EdgeInsets.only(left: 6),
              child: Icon(Icons.star_rounded, color: AppColors.accent),
            ),
          Text(
            '${r.stars} / ${widget.season.starTarget}',
            style: const TextStyle(
              color: AppColors.textOnDark,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

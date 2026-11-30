import 'package:flutter/material.dart';

import '../../../core/models/hymn_model.dart';
import '../../../core/models/hymn_recitation.dart';
import '../stitch_widgets.dart';
import 'hymn_reader_view.dart' show kCopticFont;
import 'hymn_recitation_widgets.dart' show HymnProgressHeader;

/// Groups hymns by occasion (blank → «ألحان عامة»), drops duplicate ids,
/// orders each group by [HymnModel.order].
Map<String, List<HymnModel>> groupHymns(List<HymnModel> all) {
  final seen = <String>{};
  final groups = <String, List<HymnModel>>{};
  for (final h in all) {
    final id = h.id.trim();
    if (id.isEmpty || !seen.add(id)) continue;
    final key = (h.occasion ?? '').trim().isEmpty
        ? 'ألحان عامة'
        : h.occasion!.trim();
    groups.putIfAbsent(key, () => []).add(h);
  }
  for (final l in groups.values) {
    l.sort((a, b) => a.order.compareTo(b.order));
  }
  return groups;
}

/// Stitch `_11` library: progress (children), Coptic alphabet card,
/// occasion filter and the hymn cards with their recitation status.
class HymnLibraryView extends StatefulWidget {
  final List<HymnModel> hymns;
  final Map<String, HymnRecitation> recitations;
  final bool isChild;
  final String? userClass;
  final ValueChanged<HymnModel> onOpen;
  final VoidCallback onCopticLesson;

  const HymnLibraryView({
    super.key,
    required this.hymns,
    required this.onOpen,
    required this.onCopticLesson,
    this.recitations = const {},
    this.isChild = false,
    this.userClass,
  });

  @override
  State<HymnLibraryView> createState() => _HymnLibraryViewState();
}

class _HymnLibraryViewState extends State<HymnLibraryView> {
  String _filter = 'الكل';

  @override
  Widget build(BuildContext context) {
    final groups = groupHymns(widget.hymns);
    final all = [for (final l in groups.values) ...l];
    final ids = {for (final h in all) h.id};
    final mine = widget.recitations.values.where((r) => ids.contains(r.hymnId));
    final occasions = ['الكل', ...groups.keys];
    if (!occasions.contains(_filter)) _filter = 'الكل';
    final shown = groups.entries
        .where((e) => _filter == 'الكل' || e.key == _filter)
        .toList();
    return ListView(
      key: const Key('hymn-library'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
      children: [
        if (widget.isChild && all.isNotEmpty)
          HymnProgressHeader(
            approved: mine.where((r) => r.isApproved).length,
            total: all.length,
            pending: mine.where((r) => r.isPending).length,
          ),
        _copticCard(),
        if ((widget.userClass ?? '').isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: StitchPill(
                'ألحان فصلك: ${widget.userClass}',
                icon: Icons.filter_list_rounded,
                color: Stitch.gold,
              ),
            ),
          ),
        if (occasions.length > 2) _chips(occasions),
        if (all.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Text(
              'لسه مفيش ألحان متاحة لفصلك',
              textAlign: TextAlign.center,
              style: TextStyle(color: Stitch.inkMuted),
            ),
          ),
        for (final e in shown) ...[
          _occasionHeader(e.key, e.value.length),
          for (final h in e.value) _card(h, widget.recitations[h.id]),
        ],
      ],
    );
  }

  Widget _copticCard() => StitchCard(
    key: const Key('hymn-coptic-lesson'),
    onTap: widget.onCopticLesson,
    padding: const EdgeInsets.all(14),
    child: const Row(
      children: [
        Text(
          'Ⲁⲁ',
          textDirection: TextDirection.ltr,
          style: TextStyle(
            fontFamily: kCopticFont,
            fontSize: 30,
            color: Stitch.gold,
          ),
        ),
        SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'تعلّم الحروف القبطية',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                '٣٢ حرفاً — الاسم والنطق وكلمة لكل حرف',
                style: TextStyle(color: Stitch.inkMuted, fontSize: 12),
              ),
            ],
          ),
        ),
        Icon(Icons.chevron_left, color: Stitch.gold),
      ],
    ),
  );

  Widget _chips(List<String> occasions) => SizedBox(
    height: 44,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(vertical: 4),
      children: [
        for (final o in occasions)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: ChoiceChip(
              key: Key('hymn-occasion-$o'),
              label: Text(o),
              selected: o == _filter,
              showCheckmark: false,
              selectedColor: Stitch.gold,
              backgroundColor: Stitch.card,
              side: BorderSide.none,
              labelStyle: TextStyle(
                color: o == _filter ? Stitch.ground : Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
              onSelected: (_) => setState(() => _filter = o),
            ),
          ),
      ],
    ),
  );

  Widget _occasionHeader(String text, int n) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 16, 2, 10),
    child: Row(
      children: [
        Container(
          width: 4,
          height: 18,
          decoration: BoxDecoration(
            color: Stitch.gold,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        Text(
          '$n ${n > 10 || n < 3 ? 'لحن' : 'ألحان'}',
          style: const TextStyle(color: Stitch.inkMuted, fontSize: 12),
        ),
      ],
    ),
  );

  Widget _card(HymnModel h, HymnRecitation? r) {
    final hasAudio = (h.audioUrl ?? '').isNotEmpty;
    final hasVideo = (h.videoUrl ?? '').isNotEmpty;
    final glyph = (h.copticTitle.isNotEmpty ? h.copticTitle : h.arabicTitle)
        .trim();
    final (label, color, icon) = r == null
        ? (null, null, null)
        : r.isApproved
        ? ('تم الحفظ', Stitch.gold, Icons.check_circle_rounded)
        : r.isPending
        ? ('جارِ الحفظ', Stitch.aqua, Icons.hourglass_top_rounded)
        : ('جرّب تاني', const Color(0xFFFF8A3D), Icons.refresh_rounded);
    return StitchCard(
      key: Key('hymn-card-${h.id}'),
      padding: const EdgeInsets.all(12),
      onTap: () => widget.onOpen(h),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Stitch.gold.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              glyph.isEmpty ? '♪' : glyph.substring(0, 1),
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                fontFamily: kCopticFont,
                fontSize: 24,
                color: Stitch.gold,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'لحن ${h.arabicTitle.isNotEmpty ? h.arabicTitle : h.title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                if (h.copticTitle.isNotEmpty)
                  Text(
                    h.copticTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontFamily: kCopticFont,
                      color: Stitch.inkMuted,
                      fontSize: 14,
                    ),
                  ),
                if (label != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: StitchPill(label, color: color!, icon: icon),
                  ),
              ],
            ),
          ),
          if (hasVideo)
            const Padding(
              padding: EdgeInsetsDirectional.only(start: 6),
              child: Icon(
                Icons.smart_display_rounded,
                color: Stitch.inkMuted,
                size: 20,
              ),
            ),
          if (hasAudio)
            Container(
              margin: const EdgeInsetsDirectional.only(start: 8),
              width: 38,
              height: 38,
              decoration: const BoxDecoration(
                color: Stitch.teal,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.play_arrow_rounded, color: Colors.white),
            ),
        ],
      ),
    );
  }
}

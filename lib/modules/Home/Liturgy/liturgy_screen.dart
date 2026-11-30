import 'package:flutter/material.dart';

import '../../../core/models/liturgy_note.dart';
import '../../../core/models/user/user_model.dart';
import '../../../core/repositories/liturgy_notes_repository.dart';
import '../stitch_widgets.dart';
import 'liturgy_editor.dart';

/// «القداس»: liturgy explanations written by servants, read by children.
class LiturgyScreen extends StatefulWidget {
  final UserModel user;
  final LiturgyNotesRepository? repository;

  const LiturgyScreen({super.key, required this.user, this.repository});

  @override
  State<LiturgyScreen> createState() => _LiturgyScreenState();
}

class _LiturgyScreenState extends State<LiturgyScreen> {
  late final LiturgyNotesRepository _repo =
      widget.repository ?? LiturgyNotesRepository();
  late final Stream<List<LiturgyNote>> _notes = _repo.watchAll();
  String? _filter; // null = all sections

  bool get _canWrite => LiturgyNotesRepository.canWrite(widget.user);

  void _openEditor([LiturgyNote? note]) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) =>
          LiturgyNoteEditor(author: widget.user, repository: _repo, note: note),
    ),
  );

  void _openReader(LiturgyNote n) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => LiturgyNoteReader(
        note: n,
        canWrite: _canWrite,
        onEdit: () => _openEditor(n),
        onDelete: () => _repo.delete(n.id),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => StitchScaffold(
    appBar: AppBar(
      backgroundColor: Colors.transparent,
      foregroundColor: Colors.white,
      title: const Text('القداس'),
    ),
    floatingActionButton: _canWrite
        ? FloatingActionButton.extended(
            key: const Key('liturgy-add'),
            backgroundColor: Stitch.gold,
            foregroundColor: Stitch.ground,
            icon: const Icon(Icons.edit_note_rounded),
            label: const Text('اكتب شرح'),
            shape: ContinuousRectangleBorder(
              borderRadius: BorderRadius.circular(30),
            ),
            onPressed: () => _openEditor(),
          )
        : null,
    body: StreamBuilder<List<LiturgyNote>>(
      stream: _notes,
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(
            child: CircularProgressIndicator(color: Stitch.gold),
          );
        }
        final groups = groupLiturgyNotes(snap.data!);
        if (groups.isEmpty) return _empty();
        final shown = _filter == null
            ? groups
            : {if (groups[_filter] != null) _filter!: groups[_filter]!};
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: [
            _intro(),
            const SizedBox(height: 12),
            _chips(groups.keys.toList()),
            for (final e in shown.entries) ...[
              const SizedBox(height: 18),
              StitchHeading(e.key, icon: Icons.church_rounded),
              const SizedBox(height: 8),
              for (final n in e.value) ...[
                _noteCard(n),
                const SizedBox(height: 10),
              ],
            ],
          ],
        );
      },
    ),
  );

  Widget _intro() => const StitchCard(
    highlighted: true,
    child: Row(
      children: [
        Icon(Icons.auto_awesome_rounded, color: Stitch.gold, size: 30),
        SizedBox(width: 12),
        Expanded(
          child: Text(
            'افهم كل جزء في القداس — علشان تصلّي وانت فاهم 🙏',
            style: TextStyle(color: Colors.white, fontSize: 15, height: 1.5),
          ),
        ),
      ],
    ),
  );

  Widget _chips(List<String> sections) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final s in [null, ...sections])
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: ChoiceChip(
              key: Key('liturgy-chip-${s ?? 'all'}'),
              label: Text(s ?? 'الكل'),
              selected: _filter == s,
              selectedColor: Stitch.gold,
              backgroundColor: Stitch.card,
              labelStyle: TextStyle(
                color: _filter == s ? Stitch.ground : Colors.white,
              ),
              onSelected: (_) => setState(() => _filter = s),
            ),
          ),
      ],
    ),
  );

  Widget _noteCard(LiturgyNote n) => StitchCard(
    onTap: () => _openReader(n),
    child: Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Stitch.teal.withValues(alpha: 0.25),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.menu_book_rounded, color: Stitch.aqua),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                n.title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                [
                  '${n.readingMinutes} دقيقة قراءة',
                  if (n.authorName.isNotEmpty) n.authorName,
                ].join(' • '),
                style: const TextStyle(color: Stitch.inkMuted, fontSize: 12),
              ),
            ],
          ),
        ),
        const Icon(Icons.chevron_left_rounded, color: Stitch.gold),
      ],
    ),
  );

  Widget _empty() => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.church_rounded, color: Stitch.gold, size: 64),
          const SizedBox(height: 12),
          const Text(
            'لسه مفيش شروحات',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _canWrite
                ? 'ابدأ اكتب أول شرح طقسي للأولاد من الزرار تحت'
                : 'الخدام هيكتبوا شرح أجزاء القداس هنا قريب',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Stitch.inkMuted),
          ),
        ],
      ),
    ),
  );
}

/// Full-screen reading of one note, with a text size control.
class LiturgyNoteReader extends StatefulWidget {
  final LiturgyNote note;
  final bool canWrite;
  final VoidCallback onEdit;
  final Future<void> Function() onDelete;

  const LiturgyNoteReader({
    super.key,
    required this.note,
    required this.canWrite,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<LiturgyNoteReader> createState() => _LiturgyNoteReaderState();
}

class _LiturgyNoteReaderState extends State<LiturgyNoteReader> {
  double _scale = 1;

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الشرح؟'),
        content: Text('«${widget.note.title}» هيتمسح عند كل الأولاد.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            key: const Key('liturgy-delete-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await widget.onDelete();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.note;
    return StitchScaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: Text(n.section),
        actions: [
          IconButton(
            tooltip: 'تصغير الخط',
            icon: const Icon(Icons.text_decrease_rounded),
            onPressed: _scale > 0.8
                ? () => setState(() => _scale -= 0.1)
                : null,
          ),
          IconButton(
            tooltip: 'تكبير الخط',
            icon: const Icon(Icons.text_increase_rounded),
            onPressed: _scale < 1.8
                ? () => setState(() => _scale += 0.1)
                : null,
          ),
          if (widget.canWrite) ...[
            IconButton(
              key: const Key('liturgy-edit'),
              tooltip: 'تعديل',
              icon: const Icon(Icons.edit_rounded),
              onPressed: () {
                Navigator.of(context).pop();
                widget.onEdit();
              },
            ),
            IconButton(
              key: const Key('liturgy-delete'),
              tooltip: 'حذف',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: _confirmDelete,
            ),
          ],
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          Text(
            n.title,
            style: TextStyle(
              color: Stitch.gold,
              fontSize: 24 * _scale,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            [
              if (n.authorName.isNotEmpty) 'كتبها: ${n.authorName}',
              '${n.readingMinutes} دقيقة قراءة',
            ].join(' • '),
            style: const TextStyle(color: Stitch.inkMuted, fontSize: 13),
          ),
          const SizedBox(height: 18),
          StitchCard(
            child: SelectableText(
              n.body,
              style: TextStyle(
                color: Colors.white,
                fontSize: 18 * _scale,
                height: 1.8,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

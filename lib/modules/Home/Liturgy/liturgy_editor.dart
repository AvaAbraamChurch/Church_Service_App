import 'package:flutter/material.dart';

import '../../../core/models/liturgy_note.dart';
import '../../../core/models/user/user_model.dart';
import '../../../core/repositories/liturgy_notes_repository.dart';
import '../stitch_widgets.dart';

/// Write or edit a liturgy explanation (servants/priests only).
class LiturgyNoteEditor extends StatefulWidget {
  final UserModel author;
  final LiturgyNotesRepository repository;
  final LiturgyNote? note;
  const LiturgyNoteEditor({
    super.key,
    required this.author,
    required this.repository,
    this.note,
  });

  @override
  State<LiturgyNoteEditor> createState() => _LiturgyNoteEditorState();
}

class _LiturgyNoteEditorState extends State<LiturgyNoteEditor> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.note?.title ?? '');
  late final _body = TextEditingController(text: widget.note?.body ?? '');
  late String _section = widget.note?.section ?? LiturgyNote.sections.first;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  InputDecoration _deco(String label, {String? hint}) => InputDecoration(
    labelText: label,
    hintText: hint,
    labelStyle: const TextStyle(color: Stitch.inkMuted),
    hintStyle: const TextStyle(color: Colors.white38),
    filled: true,
    fillColor: Stitch.card,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
  );

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await widget.repository.save(
        author: widget.author,
        id: widget.note?.id,
        title: _title.text,
        body: _body.text,
        section: _section,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('مقدرناش نحفظ — جرّب تاني')));
    }
  }

  @override
  Widget build(BuildContext context) => StitchScaffold(
    appBar: AppBar(
      backgroundColor: Colors.transparent,
      foregroundColor: Colors.white,
      title: Text(widget.note == null ? 'شرح طقسي جديد' : 'تعديل الشرح'),
    ),
    body: Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<String>(
            key: const Key('liturgy-section'),
            initialValue: _section,
            dropdownColor: Stitch.ground,
            style: const TextStyle(color: Colors.white),
            decoration: _deco('الجزء من القداس'),
            items: [
              for (final s in LiturgyNote.sections)
                DropdownMenuItem(value: s, child: Text(s)),
            ],
            onChanged: (v) => setState(() => _section = v ?? _section),
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('liturgy-title'),
            controller: _title,
            style: const TextStyle(color: Colors.white),
            decoration: _deco('العنوان', hint: 'مثلاً: ليه بنقف في الإنجيل؟'),
            validator: (v) => (v ?? '').trim().isEmpty ? 'اكتب العنوان' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('liturgy-body'),
            controller: _body,
            minLines: 10,
            maxLines: null,
            style: const TextStyle(color: Colors.white, height: 1.7),
            decoration: _deco(
              'الشرح',
              hint: 'اكتب ببساطة كأنك بتكلّم طفل في الفصل…',
            ),
            validator: (v) => (v ?? '').trim().isEmpty ? 'اكتب الشرح' : null,
          ),
          const SizedBox(height: 20),
          StitchButton(
            key: const Key('liturgy-save'),
            label: _saving ? 'جاري الحفظ…' : 'حفظ',
            icon: Icons.check_rounded,
            gold: true,
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
    ),
  );
}

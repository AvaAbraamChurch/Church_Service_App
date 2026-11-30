import 'dart:io';

import 'package:church/core/blocs/curriculum/weekly_lesson_cubit.dart';
import 'package:church/core/blocs/curriculum/weekly_lesson_states.dart';
import 'package:church/core/models/competitions/competition_model.dart';
import 'package:church/core/models/curriculum/weekly_lesson_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/services/cloudinary_upload_service.dart';
import 'package:church/core/styles/button_themes.dart';
import 'package:church/core/styles/colors.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Servant/priest authoring screen for one weekly lesson: upload the class's
/// curriculum PDF, generate an AI draft from it (or start blank), review and
/// edit every field, then save as a draft or publish it to the class.
class CreateWeeklyLessonScreen extends StatefulWidget {
  final String className;
  final UserModel user;
  final WeeklyLessonModel? existingLesson;

  const CreateWeeklyLessonScreen({
    super.key,
    required this.className,
    required this.user,
    this.existingLesson,
  });

  @override
  State<CreateWeeklyLessonScreen> createState() =>
      _CreateWeeklyLessonScreenState();
}

class _CreateWeeklyLessonScreenState extends State<CreateWeeklyLessonScreen> {
  final _titleController = TextEditingController();
  final _storyController = TextEditingController();
  final _verseController = TextEditingController();
  final _verseRefController = TextEditingController();
  final _videoController = TextEditingController();
  bool _uploadingVideo = false;
  final List<TextEditingController> _discussionControllers = [];
  List<QuestionModel> _quiz = [];

  String? _pdfUrl;
  bool _reviewMode = false;

  /// True once the form was filled from an AI draft.
  bool _fromAi = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingLesson;
    if (existing != null) {
      _titleController.text = existing.title;
      _storyController.text = existing.story;
      _verseController.text = existing.verseText;
      _verseRefController.text = existing.verseReference ?? '';
      _videoController.text = existing.videoUrl ?? '';
      _discussionControllers.addAll(
        existing.discussionQuestions.map(
          (q) => TextEditingController(text: q.text),
        ),
      );
      _quiz = List.from(existing.quiz);
      _pdfUrl = existing.sourcePdfUrl;
      _reviewMode = true;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _storyController.dispose();
    _verseController.dispose();
    _verseRefController.dispose();
    _videoController.dispose();
    for (final c in _discussionControllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _fillFromDraft(WeeklyLessonModel draft) {
    _titleController.text = draft.title;
    _storyController.text = draft.story;
    _verseController.text = draft.verseText;
    _verseRefController.text = draft.verseReference ?? '';
    for (final c in _discussionControllers) {
      c.dispose();
    }
    _discussionControllers
      ..clear()
      ..addAll(
        draft.discussionQuestions.map(
          (q) => TextEditingController(text: q.text),
        ),
      );
    _quiz = List.from(draft.quiz);
  }

  Future<void> _pickAndUploadPdf(WeeklyLessonCubit cubit) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
      withData: true, // web gives bytes only, never a path
    );
    if (result == null || result.files.isEmpty) return;
    final picked = result.files.single;
    final bytes =
        picked.bytes ??
        (picked.path == null ? null : await File(picked.path!).readAsBytes());
    if (bytes == null) return;
    final url = await cubit.uploadCurriculumPdfBytes(bytes, widget.className);
    if (url != null && mounted) {
      setState(() => _pdfUrl = url);
    }
  }

  Future<void> _generateWithAi(WeeklyLessonCubit cubit) async {
    if (_pdfUrl == null) return;
    final draft = await cubit.generateDraft(
      pdfUrl: _pdfUrl!,
      className: widget.className,
    );
    if (draft != null && mounted) {
      setState(() {
        _fillFromDraft(draft);
        _fromAi = true;
        _reviewMode = true;
      });
    }
  }

  void _startBlank() {
    setState(() => _reviewMode = true);
  }

  WeeklyLessonModel _buildLessonFromForm() {
    final existing = widget.existingLesson;
    return WeeklyLessonModel(
      id: existing?.id,
      className: widget.className,
      title: _titleController.text.trim(),
      status: existing?.status ?? WeeklyLessonStatus.draft,
      sourcePdfUrl: _pdfUrl,
      videoUrl: _videoController.text.trim().isEmpty
          ? null
          : _videoController.text.trim(),
      story: _storyController.text.trim(),
      verseText: _verseController.text.trim(),
      verseReference: _verseRefController.text.trim().isEmpty
          ? null
          : _verseRefController.text.trim(),
      discussionQuestions: _discussionControllers
          .map((c) => DiscussionQuestion(text: c.text.trim()))
          .where((q) => q.text.isNotEmpty)
          .toList(),
      quiz: _quiz,
      generatedByAI: (existing?.generatedByAI ?? false) || _fromAi,
      createdBy: existing?.createdBy ?? widget.user.id,
      weekOf: existing?.weekOf ?? DateTime.now(),
      createdAt: existing?.createdAt,
    );
  }

  Future<void> _save(WeeklyLessonCubit cubit, {required bool publish}) async {
    if (_titleController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اكتب عنوان الدرس أولاً')),
      );
      return;
    }
    final videoError = lessonVideoError(_videoController.text);
    if (videoError != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('فيديو الدرس: $videoError')));
      return;
    }
    if (_uploadingVideo) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('استنى لحد ما الفيديو يخلص رفع')),
      );
      return;
    }
    final lesson = _buildLessonFromForm();
    final id = await cubit.saveLesson(lesson, publish: publish);
    if (id != null && mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubit = WeeklyLessonCubit.get(context);

    return BlocListener<WeeklyLessonCubit, WeeklyLessonState>(
      listener: (context, state) {
        if (state is UploadPdfError ||
            state is GenerateDraftError ||
            state is SaveLessonError) {
          final message = state is UploadPdfError
              ? state.error
              : state is GenerateDraftError
              ? state.error
              : (state as SaveLessonError).error;
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(message)));
        }
      },
      child: BlocBuilder<WeeklyLessonCubit, WeeklyLessonState>(
        builder: (context, state) {
          final isBusy =
              state is UploadPdfLoading ||
              state is GenerateDraftLoading ||
              state is SaveLessonLoading;

          return StitchScaffold(
            appBar: StitchPageHeader(
              title: 'درس ${widget.className}',
              subtitle: 'إضافة أو تعديل الدرس',
              icon: Icons.edit_note_rounded,
            ),
            body: Stack(
              children: [
                _reviewMode ? _buildReviewForm() : _buildIntakeStep(cubit),
                if (isBusy)
                  Container(
                    color: Colors.black.withValues(alpha: 0.3),
                    child: const Center(
                      child: Card(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircularProgressIndicator(),
                              SizedBox(height: 12),
                              Text(
                                'برجاء الانتظار...',
                                style: TextStyle(fontFamily: 'Alexandria'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            bottomNavigationBar: _reviewMode
                ? SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: isBusy
                                  ? null
                                  : () => _save(cubit, publish: false),
                              child: const Text(
                                'حفظ كمسودة',
                                style: TextStyle(fontFamily: 'Alexandria'),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: isBusy
                                  ? null
                                  : () => _save(cubit, publish: true),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: teal600,
                                foregroundColor: Colors.white,
                              ),
                              child: const Text(
                                'نشر للفصل',
                                style: TextStyle(fontFamily: 'Alexandria'),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : null,
          );
        },
      ),
    );
  }

  Widget _buildIntakeStep(WeeklyLessonCubit cubit) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.picture_as_pdf_outlined, size: 72, color: teal400),
            const SizedBox(height: 16),
            Text(
              _pdfUrl == null
                  ? 'ارفع ملف المنهج (PDF) الخاص بفصل ${widget.className} علشان الذكاء الاصطناعي يجهزلك مسودة'
                  : 'تم رفع الملف بنجاح',
              style: const TextStyle(fontFamily: 'Alexandria', fontSize: 16),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: () => _pickAndUploadPdf(cubit),
              icon: const Icon(Icons.upload_file),
              label: Text(
                _pdfUrl == null ? 'اختيار ملف PDF' : 'استبدال الملف',
                style: const TextStyle(fontFamily: 'Alexandria'),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: readableFilled(teal500),
                foregroundColor: onColorFor(readableFilled(teal500)),
              ),
            ),
            if (_pdfUrl != null) ...[
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: () => _generateWithAi(cubit),
                icon: const Icon(Icons.auto_awesome),
                label: const Text(
                  'إنشاء مسودة بالذكاء الاصطناعي',
                  style: TextStyle(fontFamily: 'Alexandria'),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: teal700,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextButton(
              key: const Key('lesson-start-manual'),
              style: onDarkTextButtonStyle,
              onPressed: _startBlank,
              child: Text(
                _pdfUrl == null
                    ? 'أو اكتب الدرس بنفسك من غير PDF'
                    : 'أو ابدأ بكتابة الدرس يدوياً',
                style: const TextStyle(fontFamily: 'Alexandria'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReviewForm() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionLabel('عنوان الدرس'),
          _textField(_titleController, maxLines: 1),
          const SizedBox(height: 16),
          _sectionLabel('فيديو الدرس (اختياري)'),
          _videoSection(),
          const SizedBox(height: 16),
          _sectionLabel('القصة'),
          _textField(_storyController, maxLines: 6),
          const SizedBox(height: 16),
          _sectionLabel('الآية'),
          _textField(_verseController, maxLines: 3),
          const SizedBox(height: 8),
          _textField(
            _verseRefController,
            maxLines: 1,
            hint: 'مرجع الآية (مثال: يوحنا ٣: ١٦)',
          ),
          const SizedBox(height: 16),
          _sectionLabel('أسئلة للتفكير (غير مقيّمة)'),
          ..._discussionControllers.asMap().entries.map(
            (entry) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(child: _textField(entry.value, maxLines: 2)),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: () => setState(() {
                      _discussionControllers.removeAt(entry.key).dispose();
                    }),
                  ),
                ],
              ),
            ),
          ),
          TextButton.icon(
            onPressed: () => setState(
              () => _discussionControllers.add(TextEditingController()),
            ),
            icon: const Icon(Icons.add),
            label: const Text(
              'إضافة سؤال',
              style: TextStyle(fontFamily: 'Alexandria'),
            ),
          ),
          const SizedBox(height: 16),
          _sectionLabel('اختبار (${_quiz.length} سؤال)'),
          Text(
            'أسئلة الاختبار تم إنشاؤها بالذكاء الاصطناعي ويمكن مراجعتها من شاشة تعديل المسابقات بعد الحفظ.',
            style: TextStyle(
              fontFamily: 'Alexandria',
              fontSize: 12,
              color: Colors.white60,
            ),
          ),
          const SizedBox(height: 8),
          ..._quiz.map(
            (q) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              color: const Color(0xB3004D56),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      q.questionText,
                      style: const TextStyle(
                        fontFamily: 'Alexandria',
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ...q.answerOptions.map(
                      (a) => Row(
                        children: [
                          Icon(
                            a.id == q.correctAnswerId
                                ? Icons.check_circle
                                : Icons.circle_outlined,
                            size: 16,
                            color: a.id == q.correctAnswerId
                                ? const Color(0xFF6FCF97)
                                : Colors.white38,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              a.answerText,
                              style: const TextStyle(
                                fontFamily: 'Alexandria',
                                color: Color(0xE6E6FAF6),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _uploadVideo() async {
    final uploader = CloudinaryUploadService();
    final picked = await uploader.pickVideoFromGallery();
    if (picked == null || !mounted) return;
    setState(() => _uploadingVideo = true);
    try {
      final url = await uploader.uploadLessonVideo(picked, widget.className);
      if (!mounted) return;
      setState(() => _videoController.text = url);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر رفع الفيديو، حاول مرة أخرى')),
      );
    } finally {
      if (mounted) setState(() => _uploadingVideo = false);
    }
  }

  /// YouTube link field + «رفع فيديو» button. An uploaded video's URL is put
  /// in the same field, so one value is saved either way.
  Widget _videoSection() {
    final url = _videoController.text.trim();
    final isYouTube = youTubeIdOf(url) != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('lesson-video-url'),
          controller: _videoController,
          onChanged: (_) => setState(() {}),
          textDirection: TextDirection.ltr,
          style: const TextStyle(fontFamily: 'Alexandria', color: Colors.white),
          decoration: InputDecoration(
            hintText: 'الصق لينك يوتيوب هنا',
            hintStyle: const TextStyle(color: Colors.white38),
            prefixIcon: Icon(
              isYouTube ? Icons.smart_display_rounded : Icons.link_rounded,
              color: isYouTube ? Colors.redAccent : Colors.white54,
            ),
            suffixIcon: url.isEmpty
                ? null
                : IconButton(
                    tooltip: 'إزالة الفيديو',
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () => setState(_videoController.clear),
                  ),
            errorText: lessonVideoError(url),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0x33FFFFFF)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFD3A34E), width: 2),
            ),
            filled: true,
            fillColor: const Color(0x14FFFFFF),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Expanded(
              child: Text(
                'أو ارفع فيديو من الموبايل',
                style: TextStyle(
                  fontFamily: 'Alexandria',
                  color: Colors.white60,
                  fontSize: 12,
                ),
              ),
            ),
            OutlinedButton.icon(
              key: const Key('lesson-video-upload'),
              onPressed: _uploadingVideo ? null : _uploadVideo,
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFD3A34E),
                side: const BorderSide(color: Color(0xFFD3A34E)),
              ),
              icon: _uploadingVideo
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFFD3A34E),
                      ),
                    )
                  : const Icon(Icons.video_call_rounded),
              label: Text(
                _uploadingVideo ? 'جارٍ الرفع…' : 'رفع فيديو',
                style: const TextStyle(fontFamily: 'Alexandria'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          fontFamily: 'Alexandria',
          fontWeight: FontWeight.bold,
          fontSize: 14,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _textField(
    TextEditingController controller, {
    int maxLines = 1,
    String? hint,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      style: const TextStyle(fontFamily: 'Alexandria', color: Colors.white),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.white38),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0x33FFFFFF)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFD3A34E), width: 2),
        ),
        filled: true,
        fillColor: const Color(0x14FFFFFF),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
      ),
    );
  }
}

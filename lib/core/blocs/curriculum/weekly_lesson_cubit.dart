import 'dart:io';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../models/curriculum/weekly_lesson_model.dart';
import '../../repositories/weekly_lessons_repository.dart';
import '../../services/cloudinary_upload_service.dart';
import '../../services/lesson_ai_service.dart';
import 'weekly_lesson_states.dart';

class WeeklyLessonCubit extends Cubit<WeeklyLessonState> {
  final WeeklyLessonsRepository lessonsRepository;
  final LessonAiService aiService;
  final CloudinaryUploadService cloudinaryService;

  List<WeeklyLessonModel>? lessons;
  WeeklyLessonModel? draftLesson;

  WeeklyLessonCubit({
    WeeklyLessonsRepository? lessonsRepository,
    LessonAiService? aiService,
    CloudinaryUploadService? cloudinaryService,
  }) : lessonsRepository = lessonsRepository ?? WeeklyLessonsRepository(),
       aiService = aiService ?? LessonAiService(),
       cloudinaryService = cloudinaryService ?? CloudinaryUploadService(),
       super(WeeklyLessonInitial());

  static WeeklyLessonCubit get(context) => BlocProvider.of(context);

  // ==================== Load ====================

  Future<void> loadLessonsForClass(String className) async {
    try {
      emit(LoadLessonsLoading());
      lessons = await lessonsRepository.getLessonsByClass(className);
      emit(LoadLessonsSuccess());
    } catch (e) {
      emit(LoadLessonsError(e.toString()));
    }
  }

  Stream<List<WeeklyLessonModel>> watchLessonsForClass(String className) {
    return lessonsRepository.watchLessonsByClass(className);
  }

  Stream<List<WeeklyLessonModel>> watchPublishedLessonsForClass(
    String className,
  ) {
    return lessonsRepository.watchPublishedLessonsByClass(className);
  }

  // ==================== Upload + Generate ====================

  Future<String?> uploadCurriculumPdf(File pdfFile, String className) =>
      uploadCurriculumPdfBytes(pdfFile.readAsBytesSync(), className);

  /// Byte-based upload (web has no file paths).
  Future<String?> uploadCurriculumPdfBytes(
    List<int> bytes,
    String className,
  ) async {
    try {
      emit(UploadPdfLoading());
      final url = await cloudinaryService.uploadCurriculumPdfBytes(
        bytes,
        className,
      );
      emit(UploadPdfSuccess(url));
      return url;
    } catch (e) {
      emit(UploadPdfError(e.toString()));
      return null;
    }
  }

  /// Calls Gemini (via the Supabase Edge Function) to draft a lesson from
  /// the uploaded PDF. Stores the result in [draftLesson] for the review
  /// screen to edit before saving — nothing is written to Firestore yet.
  Future<WeeklyLessonModel?> generateDraft({
    required String pdfUrl,
    required String className,
  }) async {
    try {
      emit(GenerateDraftLoading());
      draftLesson = await aiService.generateDraft(
        pdfUrl: pdfUrl,
        className: className,
      );
      emit(GenerateDraftSuccess());
      return draftLesson;
    } catch (e) {
      emit(GenerateDraftError(e.toString()));
      return null;
    }
  }

  /// Starts a blank draft for manual authoring (skip AI generation).
  void startBlankDraft(String className, {String? sourcePdfUrl}) {
    draftLesson = WeeklyLessonModel(
      className: className,
      title: '',
      sourcePdfUrl: sourcePdfUrl,
      generatedByAI: false,
    );
    emit(GenerateDraftSuccess());
  }

  void updateDraft(WeeklyLessonModel updated) {
    draftLesson = updated;
    emit(GenerateDraftSuccess());
  }

  // ==================== Save / Publish ====================

  Future<String?> saveLesson(
    WeeklyLessonModel lesson, {
    bool publish = false,
  }) async {
    try {
      emit(SaveLessonLoading());
      final toSave = lesson.copyWith(
        status: publish
            ? WeeklyLessonStatus.published
            : WeeklyLessonStatus.draft,
      );

      String lessonId;
      if (toSave.id != null) {
        lessonId = toSave.id!;
        await lessonsRepository.updateLesson(lessonId, toSave.toJson());
      } else {
        lessonId = await lessonsRepository.addLesson(toSave);
      }

      await loadLessonsForClass(toSave.className);
      emit(SaveLessonSuccess());
      return lessonId;
    } catch (e) {
      emit(SaveLessonError(e.toString()));
      return null;
    }
  }

  Future<void> publishLesson(WeeklyLessonModel lesson) async {
    if (lesson.id == null) return;
    try {
      emit(SaveLessonLoading());
      await lessonsRepository.publishLesson(lesson.id!);
      await loadLessonsForClass(lesson.className);
      emit(SaveLessonSuccess());
    } catch (e) {
      emit(SaveLessonError(e.toString()));
    }
  }

  Future<void> unpublishLesson(WeeklyLessonModel lesson) async {
    if (lesson.id == null) return;
    try {
      emit(SaveLessonLoading());
      await lessonsRepository.unpublishLesson(lesson.id!);
      await loadLessonsForClass(lesson.className);
      emit(SaveLessonSuccess());
    } catch (e) {
      emit(SaveLessonError(e.toString()));
    }
  }

  Future<void> deleteLesson(WeeklyLessonModel lesson) async {
    if (lesson.id == null) return;
    try {
      emit(DeleteLessonLoading());
      await lessonsRepository.deleteLesson(lesson.id!);
      await loadLessonsForClass(lesson.className);
      emit(DeleteLessonSuccess());
    } catch (e) {
      emit(DeleteLessonError(e.toString()));
    }
  }

  void clearDraft() {
    draftLesson = null;
  }
}

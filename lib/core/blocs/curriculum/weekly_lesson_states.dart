abstract class WeeklyLessonState {}

class WeeklyLessonInitial extends WeeklyLessonState {}

// ==================== Load Lessons States ====================
class LoadLessonsLoading extends WeeklyLessonState {}

class LoadLessonsSuccess extends WeeklyLessonState {}

class LoadLessonsError extends WeeklyLessonState {
  final String error;
  LoadLessonsError(this.error);
}

// ==================== Generate Draft States ====================
class GenerateDraftLoading extends WeeklyLessonState {}

class GenerateDraftSuccess extends WeeklyLessonState {}

class GenerateDraftError extends WeeklyLessonState {
  final String error;
  GenerateDraftError(this.error);
}

// ==================== Upload PDF States ====================
class UploadPdfLoading extends WeeklyLessonState {}

class UploadPdfSuccess extends WeeklyLessonState {
  final String pdfUrl;
  UploadPdfSuccess(this.pdfUrl);
}

class UploadPdfError extends WeeklyLessonState {
  final String error;
  UploadPdfError(this.error);
}

// ==================== Save/Publish States ====================
class SaveLessonLoading extends WeeklyLessonState {}

class SaveLessonSuccess extends WeeklyLessonState {}

class SaveLessonError extends WeeklyLessonState {
  final String error;
  SaveLessonError(this.error);
}

// ==================== Delete States ====================
class DeleteLessonLoading extends WeeklyLessonState {}

class DeleteLessonSuccess extends WeeklyLessonState {}

class DeleteLessonError extends WeeklyLessonState {
  final String error;
  DeleteLessonError(this.error);
}

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:church/core/models/competitions/competition_model.dart';

/// Status of a weekly curriculum lesson.
enum WeeklyLessonStatus { draft, published }

extension WeeklyLessonStatusExtension on WeeklyLessonStatus {
  String get key {
    switch (this) {
      case WeeklyLessonStatus.draft:
        return 'draft';
      case WeeklyLessonStatus.published:
        return 'published';
    }
  }

  String get label {
    switch (this) {
      case WeeklyLessonStatus.draft:
        return 'مسودة';
      case WeeklyLessonStatus.published:
        return 'منشور';
    }
  }
}

WeeklyLessonStatus weeklyLessonStatusFromKey(String? key) {
  switch (key) {
    case 'published':
      return WeeklyLessonStatus.published;
    case 'draft':
    default:
      return WeeklyLessonStatus.draft;
  }
}

/// A single reflection/discussion question shown to children after the
/// story — not scored, meant to be thought about or discussed with family.
class DiscussionQuestion {
  final String text;

  const DiscussionQuestion({required this.text});

  factory DiscussionQuestion.fromJson(Map<String, dynamic> json) {
    return DiscussionQuestion(text: (json['text'] ?? '').toString());
  }

  Map<String, dynamic> toJson() => {'text': text};

  DiscussionQuestion copyWith({String? text}) {
    return DiscussionQuestion(text: text ?? this.text);
  }
}

/// A weekly curriculum lesson for a single class, built from the class's
/// curriculum PDF (optionally with an AI-generated first draft) and
/// delivered to children as a drip sequence (story -> verse -> discussion ->
/// quiz) rather than the raw PDF.
///
/// The quiz reuses [QuestionModel]/[QuestionType] from the competitions
/// module so it can plug directly into that engine (scoring, points) without
/// a second parallel data model.
class WeeklyLessonModel {
  final String? id;
  final String className; // matches `UserModel.userClass` / class names used
  final String title;
  final WeeklyLessonStatus status;
  final String? sourcePdfUrl;

  // Drip content
  final String story;
  final String verseText;
  final String? verseReference;
  final List<DiscussionQuestion> discussionQuestions;
  final List<QuestionModel> quiz;

  final bool generatedByAI;
  final String? createdBy; // user id of the servant/priest who created it
  final DateTime? weekOf;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const WeeklyLessonModel({
    this.id,
    required this.className,
    required this.title,
    this.status = WeeklyLessonStatus.draft,
    this.sourcePdfUrl,
    this.story = '',
    this.verseText = '',
    this.verseReference,
    this.discussionQuestions = const [],
    this.quiz = const [],
    this.generatedByAI = false,
    this.createdBy,
    this.weekOf,
    this.createdAt,
    this.updatedAt,
  });

  WeeklyLessonModel copyWith({
    String? id,
    String? className,
    String? title,
    WeeklyLessonStatus? status,
    String? sourcePdfUrl,
    String? story,
    String? verseText,
    String? verseReference,
    List<DiscussionQuestion>? discussionQuestions,
    List<QuestionModel>? quiz,
    bool? generatedByAI,
    String? createdBy,
    DateTime? weekOf,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return WeeklyLessonModel(
      id: id ?? this.id,
      className: className ?? this.className,
      title: title ?? this.title,
      status: status ?? this.status,
      sourcePdfUrl: sourcePdfUrl ?? this.sourcePdfUrl,
      story: story ?? this.story,
      verseText: verseText ?? this.verseText,
      verseReference: verseReference ?? this.verseReference,
      discussionQuestions: discussionQuestions ?? this.discussionQuestions,
      quiz: quiz ?? this.quiz,
      generatedByAI: generatedByAI ?? this.generatedByAI,
      createdBy: createdBy ?? this.createdBy,
      weekOf: weekOf ?? this.weekOf,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'className': className,
      'title': title,
      'status': status.key,
      if (sourcePdfUrl != null) 'sourcePdfUrl': sourcePdfUrl,
      'story': story,
      'verseText': verseText,
      if (verseReference != null) 'verseReference': verseReference,
      'discussionQuestions': discussionQuestions
          .map((q) => q.toJson())
          .toList(),
      'quiz': quiz.map((q) => q.toJson()).toList(),
      'generatedByAI': generatedByAI,
      if (createdBy != null) 'createdBy': createdBy,
      if (weekOf != null) 'weekOf': Timestamp.fromDate(weekOf!),
      if (createdAt != null) 'createdAt': Timestamp.fromDate(createdAt!),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  factory WeeklyLessonModel.fromJson(Map<String, dynamic> json) {
    DateTime? parseDate(dynamic value) {
      if (value == null) return null;
      if (value is Timestamp) return value.toDate();
      if (value is DateTime) return value;
      if (value is String) return DateTime.tryParse(value);
      return null;
    }

    return WeeklyLessonModel(
      id: json['id'] as String?,
      className: (json['className'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      status: weeklyLessonStatusFromKey(json['status'] as String?),
      sourcePdfUrl: json['sourcePdfUrl'] as String?,
      story: (json['story'] ?? '').toString(),
      verseText: (json['verseText'] ?? '').toString(),
      verseReference: json['verseReference'] as String?,
      discussionQuestions: (json['discussionQuestions'] as List<dynamic>?)
              ?.map(
                (q) => DiscussionQuestion.fromJson(q as Map<String, dynamic>),
              )
              .toList() ??
          [],
      quiz: (json['quiz'] as List<dynamic>?)
              ?.map((q) => QuestionModel.fromJson(q as Map<String, dynamic>))
              .toList() ??
          [],
      generatedByAI: (json['generatedByAI'] ?? false) as bool,
      createdBy: json['createdBy'] as String?,
      weekOf: parseDate(json['weekOf']),
      createdAt: parseDate(json['createdAt']),
      updatedAt: parseDate(json['updatedAt']),
    );
  }

  factory WeeklyLessonModel.fromFirestore(
    Map<String, dynamic> data,
    String documentId,
  ) {
    final merged = Map<String, dynamic>.from(data);
    merged['id'] = documentId;
    return WeeklyLessonModel.fromJson(merged);
  }

  @override
  String toString() {
    return 'WeeklyLessonModel(id: $id, className: $className, title: $title, status: ${status.key}, generatedByAI: $generatedByAI)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is WeeklyLessonModel && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}

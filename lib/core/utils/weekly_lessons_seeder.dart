import 'package:church/core/models/competitions/competition_model.dart';
import 'package:church/core/models/curriculum/weekly_lesson_model.dart';
import 'package:church/core/repositories/weekly_lessons_repository.dart';

/// Development helper: inserts a couple of sample weekly lessons for a class
/// so the curriculum screens can be tested without the full PDF -> Gemini
/// authoring flow. NOT meant for production use — wire it behind `kDebugMode`.
class WeeklyLessonsSeeder {
  final WeeklyLessonsRepository _repository;

  WeeklyLessonsSeeder({WeeklyLessonsRepository? repository})
    : _repository = repository ?? WeeklyLessonsRepository();

  /// Builds a small quiz reusing the competitions [QuestionModel] shape.
  List<QuestionModel> _sampleQuiz() {
    return [
      QuestionModel(
        questionText: 'من الذي بنى الفلك بأمر من الله؟',
        type: QuestionType.singleChoice,
        orderIndex: 0,
        points: 5,
        correctAnswerId: 'a1',
        answerOptions: [
          AnswerOptionModel(id: 'a1', answerText: 'نوح'),
          AnswerOptionModel(id: 'a2', answerText: 'موسى'),
          AnswerOptionModel(id: 'a3', answerText: 'داود'),
        ],
      ),
      QuestionModel(
        questionText: 'الله يحفظ عهده مع من يحبونه.',
        type: QuestionType.trueFalse,
        orderIndex: 1,
        points: 5,
        correctAnswerId: 'a1',
        answerOptions: [
          AnswerOptionModel(id: 'a1', answerText: 'صح'),
          AnswerOptionModel(id: 'a2', answerText: 'خطأ'),
        ],
      ),
    ];
  }

  /// Inserts two sample lessons (one published, one draft) for [className]
  /// and returns how many were created.
  Future<int> seedForClass(String className, {String? createdBy}) async {
    final now = DateTime.now();

    final published = WeeklyLessonModel(
      className: className,
      title: 'نوح والفلك',
      status: WeeklyLessonStatus.published,
      story:
          'أمر الله نوحاً أن يبني فلكاً كبيراً ليخلّص عائلته والحيوانات من '
          'الطوفان. أطاع نوح الله رغم أن الناس سخروا منه، وفي النهاية أنقذه '
          'الله لأنه وثق به وأطاعه.',
      verseText: 'ففعل نوح حسب كل ما أمره به الله. هكذا فعل.',
      verseReference: 'تكوين ٦: ٢٢',
      discussionQuestions: const [
        DiscussionQuestion(text: 'متى يصعب عليك أن تطيع رغم سخرية الآخرين؟'),
        DiscussionQuestion(text: 'كيف تُظهر ثقتك في الله هذا الأسبوع؟'),
      ],
      quiz: _sampleQuiz(),
      generatedByAI: false,
      createdBy: createdBy,
      weekOf: now,
      createdAt: now,
    );

    final draft = WeeklyLessonModel(
      className: className,
      title: 'وصية المحبة (مسودة)',
      status: WeeklyLessonStatus.draft,
      story:
          'علّمنا السيد المسيح أن نحب بعضنا بعضاً كما أحبنا هو. المحبة الحقيقية '
          'تظهر في أفعالنا اليومية تجاه أهلنا وأصدقائنا.',
      verseText: 'وصية جديدة أنا أعطيكم: أن تحبوا بعضكم بعضاً.',
      verseReference: 'يوحنا ١٣: ٣٤',
      discussionQuestions: const [
        DiscussionQuestion(text: 'من الشخص الذي يصعب عليك أن تحبه، ولماذا؟'),
      ],
      quiz: const [],
      generatedByAI: false,
      createdBy: createdBy,
      weekOf: now.subtract(const Duration(days: 7)),
      createdAt: now,
    );

    await _repository.addLesson(published);
    await _repository.addLesson(draft);
    return 2;
  }
}

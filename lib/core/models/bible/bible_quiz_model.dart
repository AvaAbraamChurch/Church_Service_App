import 'package:cloud_firestore/cloud_firestore.dart';

/// A Bible-study quiz ("مسابقة درس الكتاب") that a child opens by scanning a
/// printed QR code.
///
/// Firestore layout:
/// * `bibleQuizzes/{id}` — title, target classes, questions WITHOUT the
///   answers, open/closed flag. Readable by any signed-in user.
/// * `bibleQuizzes/{id}/private/key` — the correct option of every question
///   and the secret [code] printed in the QR. Staff only.
/// * `bibleQuizzes/{id}/submissions/{uid}` — one attempt per child. The child
///   writes their answers (+ the scanned code, checked by the rules); a staff
///   device then grades it and credits `couponPoints`.
class BibleQuizModel {
  final String id;
  final String title;
  final String description;
  final String createdBy;
  final String createdByName;

  /// Class names (`users.userClass`) allowed to answer; empty = every class.
  final List<String> targetClasses;
  final List<BibleQuizQuestion> questions;

  /// Coupon points for every correct answer.
  final int pointsPerCorrect;

  /// Children can only submit while the quiz is open (the printed QR never
  /// changes, so this is what stops it being answered outside the lesson).
  final bool isOpen;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const BibleQuizModel({
    required this.id,
    required this.title,
    required this.description,
    required this.createdBy,
    required this.createdByName,
    required this.targetClasses,
    required this.questions,
    required this.pointsPerCorrect,
    required this.isOpen,
    this.createdAt,
    this.updatedAt,
  });

  int get maxPoints => questions.length * pointsPerCorrect;

  bool isOpenToClass(String className) =>
      targetClasses.isEmpty || targetClasses.contains(className.trim());

  factory BibleQuizModel.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return BibleQuizModel(
      id: doc.id,
      title: (d['title'] ?? '').toString(),
      description: (d['description'] ?? '').toString(),
      createdBy: (d['createdBy'] ?? '').toString(),
      createdByName: (d['createdByName'] ?? '').toString(),
      targetClasses: List<String>.from(d['targetClasses'] ?? const []),
      questions: [
        for (final q in (d['questions'] as List?) ?? const [])
          if (q is Map) BibleQuizQuestion.fromMap(Map<String, dynamic>.from(q)),
      ],
      pointsPerCorrect: (d['pointsPerCorrect'] as num?)?.toInt() ?? 0,
      isOpen: d['isOpen'] == true,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (d['updatedAt'] as Timestamp?)?.toDate(),
    );
  }
}

/// Kinds of question a quiz can hold. [key] is what's stored in Firestore.
enum BibleQuizQuestionType {
  /// Multiple choice, one right answer.
  single('single', 'اختيار من متعدد'),

  /// True / false (options are always «صح» and «غلط»).
  trueFalse('trueFalse', 'صح أو غلط'),

  /// Multiple choice, several right answers — all of them must be picked.
  multi('multi', 'اختيار أكتر من إجابة'),

  /// The child types the missing word(s).
  fill('fill', 'أكمل الفراغ'),

  /// Put the events in the right order.
  order('order', 'رتّب الأحداث');

  final String key;
  final String labelAr;
  const BibleQuizQuestionType(this.key, this.labelAr);

  static BibleQuizQuestionType fromKey(Object? k) => values.firstWhere(
    (t) => t.key == k,
    orElse: () => BibleQuizQuestionType.single,
  );
}

/// A question as children see it (never contains the correct answer).
///
/// For [BibleQuizQuestionType.order] the [options] are stored already
/// shuffled; the right order lives only in the private answer key.
class BibleQuizQuestion {
  final BibleQuizQuestionType type;
  final String text;
  final List<String> options;

  const BibleQuizQuestion({
    this.type = BibleQuizQuestionType.single,
    required this.text,
    required this.options,
  });

  static const List<String> trueFalseOptions = ['صح', 'غلط'];

  factory BibleQuizQuestion.fromMap(Map<String, dynamic> m) =>
      BibleQuizQuestion(
        type: BibleQuizQuestionType.fromKey(m['type']),
        text: (m['text'] ?? '').toString(),
        options: List<String>.from(
          ((m['options'] as List?) ?? const []).map((e) => e.toString()),
        ),
      );

  Map<String, dynamic> toMap() => {
    'type': type.key,
    'text': text,
    'options': options,
  };
}

/// Encodes answers / answer keys as one string per question (Firestore
/// arrays can't nest), and grades them. The `submit-bible-quiz` Edge Function
/// implements exactly the same rules — keep the two in sync.
///
/// | type             | answer / key                                      |
/// |------------------|---------------------------------------------------|
/// | single/trueFalse | option index: `"2"`                               |
/// | multi            | sorted indexes: `"0,2"`                           |
/// | order            | option indexes in the chosen order: `"2,0,1"`     |
/// | fill             | answer: the typed text; key: accepted answers,    |
/// |                  | one per line                                      |
///
/// An empty answer means "skipped".
class BibleQuizAnswers {
  BibleQuizAnswers._();

  static String encodeIndexes(Iterable<int> ix) => ix.join(',');

  static List<int> decodeIndexes(String s) => s.trim().isEmpty
      ? const []
      : [for (final p in s.split(',')) int.tryParse(p.trim()) ?? -1];

  static String encodeMulti(Iterable<int> ix) =>
      encodeIndexes(ix.toSet().toList()..sort());

  /// Old quizzes stored plain ints; convert anything to the string form.
  static List<String> fromFirestore(Object? v) => [
    for (final e in (v as List?) ?? const [])
      if (e is num)
        (e < 0 ? '' : e.toInt().toString())
      else
        (e ?? '').toString(),
  ];

  static final RegExp _tashkeel = RegExp(
    r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640]',
  );
  static final RegExp _punct = RegExp(r'[\.,،؛;:!؟?"«»\(\)\-]');

  /// Lenient Arabic comparison for fill-in answers: ignores tashkeel,
  /// tatweel, hamza forms on alef, ى/ي, ة/ه, punctuation, case and extra
  /// spaces.
  static String normalize(String s) => s
      .replaceAll(_tashkeel, '')
      .replaceAll(RegExp('[أإآٱ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll('ؤ', 'و')
      .replaceAll('ئ', 'ي')
      .replaceAll(_punct, ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .toLowerCase();

  static List<String> acceptedFill(String key) => [
    for (final l in key.split('\n'))
      if (l.trim().isNotEmpty) l.trim(),
  ];

  static bool isCorrect(BibleQuizQuestionType type, String answer, String key) {
    if (answer.trim().isEmpty || key.trim().isEmpty) return false;
    switch (type) {
      case BibleQuizQuestionType.fill:
        final a = normalize(answer);
        return a.isNotEmpty && acceptedFill(key).any((k) => normalize(k) == a);
      case BibleQuizQuestionType.multi:
        return encodeMulti(decodeIndexes(answer)) ==
            encodeMulti(decodeIndexes(key));
      case BibleQuizQuestionType.single:
      case BibleQuizQuestionType.trueFalse:
      case BibleQuizQuestionType.order:
        return encodeIndexes(decodeIndexes(answer)) ==
            encodeIndexes(decodeIndexes(key));
    }
  }
}

/// What the QR code carries: which quiz, plus the secret code that proves
/// the child actually scanned it.
class BibleQuizQrPayload {
  static const String prefix = 'NQZ';

  final String quizId;
  final String code;

  const BibleQuizQrPayload(this.quizId, this.code);

  String encode() => '$prefix:$quizId:$code';

  /// Returns null for any QR that isn't a Bible-quiz code (e.g. a child's
  /// own club QR scanned by mistake).
  static BibleQuizQrPayload? tryParse(String raw) {
    final parts = raw.trim().split(':');
    if (parts.length != 3 || parts[0] != prefix) return null;
    if (parts[1].isEmpty || parts[2].isEmpty) return null;
    return BibleQuizQrPayload(parts[1], parts[2]);
  }
}

/// One child's attempt.
class BibleQuizSubmission {
  final String uid;
  final String name;
  final String userClass;

  /// One encoded answer per question ('' = skipped), see [BibleQuizAnswers].
  final List<String> answers;
  final DateTime? submittedAt;
  final bool graded;
  final int correctCount;
  final int awardedPoints;

  /// Encoded answer key — filled in only after grading.
  final List<String> correctAnswers;

  const BibleQuizSubmission({
    required this.uid,
    required this.name,
    required this.userClass,
    required this.answers,
    this.submittedAt,
    required this.graded,
    required this.correctCount,
    required this.awardedPoints,
    required this.correctAnswers,
  });

  factory BibleQuizSubmission.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? const <String, dynamic>{};
    return BibleQuizSubmission(
      uid: doc.id,
      name: (d['name'] ?? '').toString(),
      userClass: (d['userClass'] ?? '').toString(),
      answers: BibleQuizAnswers.fromFirestore(d['answers']),
      submittedAt: (d['submittedAt'] as Timestamp?)?.toDate(),
      graded: d['graded'] == true,
      correctCount: (d['correctCount'] as num?)?.toInt() ?? 0,
      awardedPoints: (d['awardedPoints'] as num?)?.toInt() ?? 0,
      correctAnswers: BibleQuizAnswers.fromFirestore(d['correctAnswers']),
    );
  }
}

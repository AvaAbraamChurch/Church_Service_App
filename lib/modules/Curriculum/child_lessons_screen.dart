import 'package:church/core/models/curriculum/weekly_lesson_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/weekly_lessons_repository.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/core/styles/themeScaffold.dart';
import 'package:flutter/material.dart';

/// Children's read-only view of the weekly Sunday School lessons published
/// for their own class (`UserModel.userClass`). This is the first, simple
/// version of the children's experience — story, verse, and reflection
/// questions. The gamified daily-drip + quiz-for-points flow is a later step.
class ChildLessonsScreen extends StatelessWidget {
  final UserModel user;
  final WeeklyLessonsRepository _repository = WeeklyLessonsRepository();

  ChildLessonsScreen({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    final className = user.userClass.trim();

    return ThemedScaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(60),
        child: AppBar(
          title: const Text(
            'مدارس الأحد',
            style: TextStyle(fontFamily: 'Alexandria'),
          ),
          backgroundColor: teal700,
        ),
      ),
      body: className.isEmpty
          ? _centeredMessage(
              icon: Icons.menu_book_outlined,
              text: 'لم يتم تعيين فصلك بعد',
            )
          : StreamBuilder<List<WeeklyLessonModel>>(
              stream: _repository.watchPublishedLessonsByClass(className),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return _centeredMessage(
                    icon: Icons.error_outline,
                    text: 'حدث خطأ في تحميل الدروس',
                  );
                }
                final lessons = snapshot.data ?? [];
                if (lessons.isEmpty) {
                  return _centeredMessage(
                    icon: Icons.auto_stories_outlined,
                    text: 'لا توجد دروس متاحة حالياً',
                    subtext: 'سيتم إضافة دروس جديدة قريباً',
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: lessons.length,
                  itemBuilder: (context, i) =>
                      _lessonCard(context, lessons[i]),
                );
              },
            ),
    );
  }

  Widget _lessonCard(BuildContext context, WeeklyLessonModel lesson) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ChildLessonDetailScreen(lesson: lesson),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: teal500.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Icons.auto_stories, color: teal600, size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        lesson.title.isEmpty ? 'درس' : lesson.title,
                        style: const TextStyle(
                          fontFamily: 'Alexandria',
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Color(0xFF111827),
                        ),
                      ),
                      if (lesson.verseReference != null &&
                          lesson.verseReference!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          lesson.verseReference!,
                          style: TextStyle(
                            fontFamily: 'Alexandria',
                            fontSize: 12,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey[400]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _centeredMessage({
    required IconData icon,
    required String text,
    String? subtext,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 64, color: Colors.white70),
            const SizedBox(height: 16),
            Text(
              text,
              style: const TextStyle(
                fontFamily: 'Alexandria',
                fontSize: 16,
                color: Colors.white,
              ),
              textAlign: TextAlign.center,
            ),
            if (subtext != null) ...[
              const SizedBox(height: 8),
              Text(
                subtext,
                style: const TextStyle(
                  fontFamily: 'Alexandria',
                  fontSize: 13,
                  color: Colors.white70,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Read-only detail for a single published lesson.
class ChildLessonDetailScreen extends StatelessWidget {
  final WeeklyLessonModel lesson;

  const ChildLessonDetailScreen({super.key, required this.lesson});

  @override
  Widget build(BuildContext context) {
    return ThemedScaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(60),
        child: AppBar(
          title: Text(
            lesson.title.isEmpty ? 'درس' : lesson.title,
            style: const TextStyle(fontFamily: 'Alexandria'),
          ),
          backgroundColor: teal700,
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (lesson.story.trim().isNotEmpty)
              _sectionCard(
                icon: Icons.auto_stories,
                title: 'القصة',
                child: Text(
                  lesson.story,
                  style: const TextStyle(
                    fontFamily: 'Alexandria',
                    fontSize: 15,
                    height: 1.6,
                    color: Color(0xFF111827),
                  ),
                ),
              ),
            if (lesson.verseText.trim().isNotEmpty)
              _sectionCard(
                icon: Icons.format_quote,
                title: 'الآية',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      lesson.verseText,
                      style: const TextStyle(
                        fontFamily: 'Alexandria',
                        fontSize: 15,
                        height: 1.6,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF111827),
                      ),
                    ),
                    if (lesson.verseReference != null &&
                        lesson.verseReference!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        lesson.verseReference!,
                        style: TextStyle(
                          fontFamily: 'Alexandria',
                          fontSize: 13,
                          color: teal700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            if (lesson.discussionQuestions.isNotEmpty)
              _sectionCard(
                icon: Icons.lightbulb_outline,
                title: 'أسئلة للتفكير',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: lesson.discussionQuestions
                      .map(
                        (q) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.circle,
                                size: 8,
                                color: teal500,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  q.text,
                                  style: const TextStyle(
                                    fontFamily: 'Alexandria',
                                    fontSize: 14,
                                    height: 1.5,
                                    color: Color(0xFF374151),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            if (lesson.quiz.isNotEmpty)
              _sectionCard(
                icon: Icons.quiz_outlined,
                title: 'اختبار (${lesson.quiz.length} سؤال)',
                child: Text(
                  'قريباً ستتمكن من حل الاختبار وكسب النقاط!',
                  style: TextStyle(
                    fontFamily: 'Alexandria',
                    fontSize: 13,
                    color: Colors.grey[600],
                  ),
                ),
              ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _sectionCard({
    required IconData icon,
    required String title,
    required Widget child,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: teal600),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontFamily: 'Alexandria',
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: teal800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

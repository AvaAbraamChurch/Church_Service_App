import 'package:church/core/blocs/curriculum/weekly_lesson_cubit.dart';
import 'package:church/core/models/curriculum/weekly_lesson_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/core/styles/themeScaffold.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:church/core/utils/weekly_lessons_seeder.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'create_weekly_lesson_screen.dart';

/// Servant/super-servant/priest screen listing the weekly curriculum
/// lessons for each class they're assigned to (`UserModel.curriculumClasses`
/// — priests see every class since they're full admins elsewhere too).
class WeeklyLessonsScreen extends StatefulWidget {
  final UserModel user;

  const WeeklyLessonsScreen({super.key, required this.user});

  @override
  State<WeeklyLessonsScreen> createState() => _WeeklyLessonsScreenState();
}

class _WeeklyLessonsScreenState extends State<WeeklyLessonsScreen> {
  String? _selectedClass;

  bool get _isPriest => widget.user.userType.code == UserType.priest.code;

  @override
  Widget build(BuildContext context) {
    final assignedClasses = widget.user.curriculumClasses;

    return BlocProvider(
      create: (_) => WeeklyLessonCubit(),
      // Builder gives us a context that sits UNDER the BlocProvider, so
      // WeeklyLessonCubit.get(context) in the body resolves correctly.
      child: Builder(
        builder: (context) => ThemedScaffold(
          appBar: PreferredSize(
            preferredSize: const Size.fromHeight(60),
            child: AppBar(
              title: const Text(
                'المنهج الأسبوعي',
                style: TextStyle(fontFamily: 'Alexandria'),
              ),
              backgroundColor: teal700,
            ),
          ),
          body: assignedClasses.isEmpty && !_isPriest
              ? _buildNoClassesAssigned()
              : _buildBody(context, assignedClasses),
        ),
      ),
    );
  }

  Widget _buildNoClassesAssigned() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.menu_book_outlined, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            const Text(
              'لم يتم تعيينك لإدارة منهج أي فصل بعد',
              style: TextStyle(fontFamily: 'Alexandria', fontSize: 16),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'تواصل مع الإدارة لتعيين الفصول التي تديرها',
              style: TextStyle(
                fontFamily: 'Alexandria',
                fontSize: 13,
                color: Colors.grey[600],
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, List<String> assignedClasses) {
    // Priests aren't restricted to specific classes, but still need a class
    // selected to view/author its curriculum.
    final classChoices = assignedClasses;

    return Column(
      children: [
        if (classChoices.length > 1) _buildClassSelector(classChoices),
        Expanded(
          child: _selectedClass == null && classChoices.isEmpty
              ? _buildNoClassesAssigned()
              : _buildLessonsList(
                  context,
                  _selectedClass ?? classChoices.first,
                ),
        ),
      ],
    );
  }

  Widget _buildClassSelector(List<String> classChoices) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: SizedBox(
        height: 40,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: classChoices.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, i) {
            final className = classChoices[i];
            final isSelected =
                (_selectedClass ?? classChoices.first) == className;
            return ChoiceChip(
              label: Text(
                className,
                style: const TextStyle(fontFamily: 'Alexandria'),
              ),
              selected: isSelected,
              selectedColor: teal500,
              labelStyle: TextStyle(
                color: isSelected ? Colors.white : Colors.black87,
              ),
              onSelected: (_) => setState(() => _selectedClass = className),
            );
          },
        ),
      ),
    );
  }

  Widget _buildLessonsList(BuildContext context, String className) {
    final cubit = WeeklyLessonCubit.get(context);

    return StreamBuilder<List<WeeklyLessonModel>>(
      stream: cubit.watchLessonsForClass(className),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Text(
              'حدث خطأ في تحميل المنهج',
              style: TextStyle(
                color: Colors.red[700],
                fontFamily: 'Alexandria',
              ),
            ),
          );
        }

        final lessons = snapshot.data ?? [];

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => BlocProvider(
                  create: (_) => WeeklyLessonCubit(),
                  child: CreateWeeklyLessonScreen(
                    className: className,
                    user: widget.user,
                  ),
                ),
              ),
            ),
            shape: ContinuousRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),
            backgroundColor: teal600,
            icon: const Icon(Icons.add, color: Colors.white),
            label: const Text(
              'درس جديد',
              style: TextStyle(color: Colors.white, fontFamily: 'Alexandria'),
            ),
          ),
          body: lessons.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.menu_book_outlined,
                          size: 64,
                          color: Colors.grey[400],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'لا توجد دروس لفصل $className بعد',
                          style: const TextStyle(fontFamily: 'Alexandria'),
                          textAlign: TextAlign.center,
                        ),
                        if (kDebugMode) ...[
                          const SizedBox(height: 16),
                          OutlinedButton.icon(
                            onPressed: () =>
                                _seedSampleData(context, className),
                            icon: const Icon(Icons.dataset_outlined),
                            label: const Text(
                              'إضافة بيانات تجريبية (debug)',
                              style: TextStyle(fontFamily: 'Alexandria'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                  itemCount: lessons.length,
                  itemBuilder: (context, i) =>
                      _buildLessonCard(lessons[i], cubit),
                ),
        );
      },
    );
  }

  Future<void> _seedSampleData(BuildContext context, String className) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final count = await WeeklyLessonsSeeder().seedForClass(
        className,
        createdBy: widget.user.id,
      );
      messenger.showSnackBar(
        SnackBar(content: Text('تمت إضافة $count دروس تجريبية')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('فشلت إضافة البيانات: $e')),
      );
    }
  }

  Widget _buildLessonCard(WeeklyLessonModel lesson, WeeklyLessonCubit cubit) {
    final isPublished = lesson.status == WeeklyLessonStatus.published;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => BlocProvider(
              create: (_) => WeeklyLessonCubit(),
              child: CreateWeeklyLessonScreen(
                className: lesson.className,
                user: widget.user,
                existingLesson: lesson,
              ),
            ),
          ),
        ),
        leading: CircleAvatar(
          backgroundColor: isPublished ? Colors.green[100] : Colors.amber[100],
          child: Icon(
            isPublished ? Icons.check_circle : Icons.edit_note,
            color: isPublished ? Colors.green[700] : Colors.amber[800],
          ),
        ),
        title: Text(
          lesson.title.isEmpty ? '(بدون عنوان)' : lesson.title,
          style: const TextStyle(
            fontFamily: 'Alexandria',
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Text(
          '${lesson.status.label}${lesson.generatedByAI ? ' • تم إنشاؤه بالذكاء الاصطناعي' : ''}',
          style: const TextStyle(fontFamily: 'Alexandria', fontSize: 12),
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (value) {
            if (value == 'publish') {
              cubit.publishLesson(lesson);
            } else if (value == 'unpublish') {
              cubit.unpublishLesson(lesson);
            } else if (value == 'delete') {
              _confirmDelete(lesson, cubit);
            }
          },
          itemBuilder: (context) => [
            if (!isPublished)
              const PopupMenuItem(value: 'publish', child: Text('نشر'))
            else
              const PopupMenuItem(
                value: 'unpublish',
                child: Text('إلغاء النشر'),
              ),
            const PopupMenuItem(value: 'delete', child: Text('حذف')),
          ],
        ),
      ),
    );
  }

  void _confirmDelete(WeeklyLessonModel lesson, WeeklyLessonCubit cubit) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'حذف الدرس؟',
          style: TextStyle(fontFamily: 'Alexandria'),
        ),
        content: const Text(
          'لا يمكن التراجع عن هذا الإجراء',
          style: TextStyle(fontFamily: 'Alexandria'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'إلغاء',
              style: TextStyle(fontFamily: 'Alexandria'),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              cubit.deleteLesson(lesson);
            },
            child: const Text(
              'حذف',
              style: TextStyle(color: Colors.red, fontFamily: 'Alexandria'),
            ),
          ),
        ],
      ),
    );
  }
}

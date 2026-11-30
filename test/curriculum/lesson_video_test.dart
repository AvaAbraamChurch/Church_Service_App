import 'package:church/core/models/curriculum/weekly_lesson_model.dart';
import 'package:church/modules/Curriculum/child_lessons_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('videoUrl on the lesson', () {
    test('round-trips through json; missing = null', () {
      const l = WeeklyLessonModel(
        className: 'X',
        title: 't',
        videoUrl: 'https://youtu.be/abc123def45',
      );
      expect(WeeklyLessonModel.fromJson(l.toJson()).videoUrl,
          'https://youtu.be/abc123def45');
      expect(WeeklyLessonModel.fromJson({'className': 'X'}).videoUrl, isNull);
      expect(l.toJson().containsKey('videoUrl'), isTrue);
      expect(
        const WeeklyLessonModel(className: 'X', title: 't')
            .toJson()
            .containsKey('videoUrl'),
        isFalse,
      );
    });

    test('copyWith can set and clear it', () {
      const l = WeeklyLessonModel(className: 'X', title: 't');
      final v = l.copyWith(videoUrl: 'https://x/v.mp4');
      expect(v.videoUrl, 'https://x/v.mp4');
      expect(v.copyWith(clearVideo: true).videoUrl, isNull);
    });
  });

  group('lessonVideoError', () {
    test('empty is fine (no video)', () {
      expect(lessonVideoError(''), isNull);
      expect(lessonVideoError('   '), isNull);
    });
    test('YouTube links are accepted', () {
      expect(lessonVideoError('https://www.youtube.com/watch?v=dQw4w9WgXcQ'),
          isNull);
      expect(lessonVideoError('https://youtu.be/dQw4w9WgXcQ'), isNull);
      expect(lessonVideoError('https://youtube.com/shorts/dQw4w9WgXcQ'),
          isNull);
    });
    test('uploaded (https) video links are accepted', () {
      expect(
        lessonVideoError(
            'https://res.cloudinary.com/x/video/upload/v1/lesson.mp4'),
        isNull,
      );
    });
    test('anything else is rejected', () {
      expect(lessonVideoError('موسى والعليقة'), isNotNull);
      expect(lessonVideoError('https://www.youtube.com/'), isNotNull);
    });
  });

  testWidgets('the child sees the video above the story', (t) async {
    SharedPreferences.setMockInitialValues({});
    String? played;
    await t.pumpWidget(MaterialApp(
      home: ChildLessonDetailScreen(
        lesson: const WeeklyLessonModel(
          id: 'L1',
          className: 'X',
          title: 'موسى',
          story: 'قصة',
          videoUrl: 'https://youtu.be/dQw4w9WgXcQ',
        ),
        videoBuilder: (url) {
          played = url;
          return const SizedBox(key: Key('fake-player'), height: 100);
        },
      ),
    ));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('lesson-video')), findsOneWidget);
    expect(played, 'https://youtu.be/dQw4w9WgXcQ');
    final video = t.getTopLeft(find.byKey(const Key('lesson-video'))).dy;
    final story = t.getTopLeft(find.byKey(const Key('lesson-story'))).dy;
    expect(video, lessThan(story));
  });

  testWidgets('no video card without a video', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(const MaterialApp(
      home: ChildLessonDetailScreen(
        lesson: WeeklyLessonModel(
            id: 'L1', className: 'X', title: 'موسى', story: 'قصة'),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('lesson-video')), findsNothing);
  });
}

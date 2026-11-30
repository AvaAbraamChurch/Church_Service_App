import 'package:church/modules/Home/Hymns/hymn_video_player.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget w) => MaterialApp(home: Scaffold(body: Center(child: SizedBox(width: 360, child: w))));

void main() {
  test('youTubeThumbnail uses the video id', () {
    expect(youTubeThumbnail('https://youtu.be/dQw4w9WgXcQ'),
        'https://img.youtube.com/vi/dQw4w9WgXcQ/hqdefault.jpg');
    expect(youTubeThumbnail('https://x.com/v.mp4'), isNull);
  });

  testWidgets('shows a poster with a play button until tapped', (t) async {
    var built = 0;
    await t.pumpWidget(_wrap(HymnVideoPlayer(
      url: 'https://res.cloudinary.com/x/video/upload/v1/h.mp4',
      playerBuilder: (_) {
        built++;
        return const SizedBox(key: Key('fake-player'));
      },
    )));
    expect(find.byKey(const Key('video-poster')), findsOneWidget);
    expect(find.byKey(const Key('fake-player')), findsNothing);
    expect(built, 0);

    await t.tap(find.byKey(const Key('video-play')));
    await t.pump();
    expect(find.byKey(const Key('fake-player')), findsOneWidget);
    expect(find.byKey(const Key('video-poster')), findsNothing);
  });

  testWidgets('a YouTube video offers «افتح في يوتيوب»', (t) async {
    await t.pumpWidget(_wrap(HymnVideoPlayer(
      url: 'https://youtu.be/dQw4w9WgXcQ',
      playerBuilder: (_) => const SizedBox(),
    )));
    expect(find.byKey(const Key('video-open-youtube')), findsOneWidget);
  });

  testWidgets('an uploaded video has no YouTube button', (t) async {
    await t.pumpWidget(_wrap(HymnVideoPlayer(
      url: 'https://x.com/v.mp4',
      playerBuilder: (_) => const SizedBox(),
    )));
    expect(find.byKey(const Key('video-open-youtube')), findsNothing);
  });
}

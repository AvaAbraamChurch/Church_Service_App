import 'package:church/modules/Home/Hymns/video_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakePlayer extends ChangeNotifier implements VideoControlsAdapter {
  @override
  Duration position = const Duration(seconds: 30);
  @override
  Duration duration = const Duration(minutes: 3);
  @override
  bool isPlaying = false;
  @override
  bool isBuffering = false;
  @override
  double speed = 1;
  final calls = <String>[];

  @override
  void play() {
    calls.add('play');
    isPlaying = true;
    notifyListeners();
  }

  @override
  void pause() {
    calls.add('pause');
    isPlaying = false;
    notifyListeners();
  }

  @override
  void seekTo(Duration d) {
    calls.add('seek ${d.inSeconds}');
    position = d;
    notifyListeners();
  }

  @override
  void setSpeed(double s) {
    calls.add('speed $s');
    speed = s;
    notifyListeners();
  }
}

Future<FakePlayer> pump(WidgetTester t, {VoidCallback? onFullscreen}) async {
  final p = FakePlayer();
  await t.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SizedBox(
        width: 400,
        height: 225,
        child: VideoControls(player: p, onFullscreen: onFullscreen ?? () {}),
      ),
    ),
  ));
  return p;
}

void main() {
  test('formatVideoTime', () {
    expect(formatVideoTime(const Duration(seconds: 5)), '0:05');
    expect(formatVideoTime(const Duration(minutes: 3, seconds: 7)), '3:07');
    expect(formatVideoTime(const Duration(hours: 1, minutes: 2, seconds: 3)),
        '1:02:03');
  });

  testWidgets('play / pause toggles the player', (t) async {
    final p = await pump(t);
    await t.tap(find.byKey(const Key('vc-play')));
    await t.pump();
    expect(p.calls, ['play']);
    await t.tap(find.byKey(const Key('vc-play')));
    await t.pump();
    expect(p.calls, ['play', 'pause']);
  });

  testWidgets('skip buttons move 10 seconds, clamped', (t) async {
    final p = await pump(t);
    await t.tap(find.byKey(const Key('vc-forward')));
    await t.pump();
    await t.tap(find.byKey(const Key('vc-back')));
    await t.pump();
    expect(p.calls, ['seek 40', 'seek 30']);
    p.position = const Duration(seconds: 4);
    await t.tap(find.byKey(const Key('vc-back')));
    await t.pump();
    expect(p.calls.last, 'seek 0');
  });

  testWidgets('shows position and duration', (t) async {
    await pump(t);
    expect(find.text('0:30'), findsOneWidget);
    expect(find.text('3:00'), findsOneWidget);
  });

  testWidgets('speed button cycles 1 → 1.25 → 1.5 → 0.75 → 1', (t) async {
    final p = await pump(t);
    for (var i = 0; i < 4; i++) {
      await t.tap(find.byKey(const Key('vc-speed')));
      await t.pump();
    }
    expect(p.calls, ['speed 1.25', 'speed 1.5', 'speed 0.75', 'speed 1.0']);
  });

  testWidgets('fullscreen button calls back', (t) async {
    var full = 0;
    await pump(t, onFullscreen: () => full++);
    await t.tap(find.byKey(const Key('vc-fullscreen')));
    await t.pump();
    expect(full, 1);
  });

  testWidgets('controls hide 3s after playing and come back on tap',
      (t) async {
    final p = await pump(t);
    await t.tap(find.byKey(const Key('vc-play')));
    await t.pump(const Duration(seconds: 4));
    await t.pump(const Duration(milliseconds: 400));
    expect(t.widget<AnimatedOpacity>(find.byKey(const Key('vc-layer'))).opacity,
        0);
    await t.tap(find.byKey(const Key('vc-surface')));
    await t.pump(const Duration(milliseconds: 400));
    expect(t.widget<AnimatedOpacity>(find.byKey(const Key('vc-layer'))).opacity,
        1);
    expect(p.isPlaying, isTrue);
  });

  testWidgets('double-tap on the right skips forward', (t) async {
    final p = await pump(t);
    final box = t.getRect(find.byKey(const Key('vc-surface')));
    final right = Offset(box.right - 30, box.center.dy);
    await t.tapAt(right);
    await t.pump(const Duration(milliseconds: 50));
    await t.tapAt(right);
    await t.pump(const Duration(milliseconds: 400));
    expect(p.calls, contains('seek 40'));
  });
}

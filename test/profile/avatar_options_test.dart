import 'package:church/modules/Profile/avatar_customizer_screen.dart';
import 'package:fluttermoji/fluttermoji.dart';
import 'package:fluttermoji/fluttermoji_assets/fluttermojimodel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the hidden hair option is the hijab', () {
    expect(
      [for (final i in kHiddenAvatarOptions['topType']!) TopType[i]],
      ['Hijab'],
    );
  });

  testWidgets('the hair picker does not offer the hijab', (t) async {
    SharedPreferences.setMockInitialValues({});
    Future<int> tiles(Map<String, Set<int>> hidden) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FluttermojiCustomizer(
              scaffoldWidth: 400,
              scaffoldHeight: 600,
              hiddenOptions: hidden,
            ),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 500));
      final grid = t.widget<GridView>(find.byType(GridView).first);
      return (grid.childrenDelegate as SliverChildBuilderDelegate).childCount!;
    }

    final all = await tiles(const {});
    final shown = await tiles(kHiddenAvatarOptions);
    expect(all, TopType.length);
    expect(shown, TopType.length - 1);
  });
}

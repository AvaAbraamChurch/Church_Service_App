import 'package:church/layout/stitch_bottom_nav.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('tabs switch, unread badge shows, home is the center', (t) async {
    var current = 2;
    await t.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, set) => Scaffold(
            bottomNavigationBar: StitchBottomNav(
              current: current,
              onTap: (i) => set(() => current = i),
              items: const [
                StitchNavItem(Icons.chat, Icons.chat, 'محادثاتي', badge: 3),
                StitchNavItem(Icons.person, Icons.person, 'حسابي'),
                StitchNavItem(Icons.home, Icons.home, 'الرئيسية'),
                StitchNavItem(Icons.event, Icons.event, 'الأنشطة'),
                StitchNavItem(
                  Icons.notifications,
                  Icons.notifications,
                  'الإشعارات',
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('3'), findsOneWidget);
    expect(find.text('الرئيسية'), findsOneWidget);
    await t.tap(find.byKey(const Key('nav-4')));
    await t.pumpAndSettle();
    expect(current, 4);
    await t.tap(find.byKey(const Key('nav-2')));
    await t.pumpAndSettle();
    expect(current, 2);
  });

  testWidgets('tab order runs left→right like the pages, even in RTL', (t) async {
    // HomeLayout's PageView (reverse: true under the app's Arabic locale)
    // lays pages out left→right, so tab i must sit left of tab i+1.
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            bottomNavigationBar: StitchBottomNav(
              current: 2,
              onTap: (_) {},
              items: const [
                StitchNavItem(Icons.chat, Icons.chat, 'محادثاتي'),
                StitchNavItem(Icons.person, Icons.person, 'حسابي'),
                StitchNavItem(Icons.home, Icons.home, 'الرئيسية'),
                StitchNavItem(Icons.event, Icons.event, 'الأنشطة'),
                StitchNavItem(Icons.notifications, Icons.notifications, 'الإشعارات'),
              ],
            ),
          ),
        ),
      ),
    );
    double x(int i) => t.getCenter(find.byKey(Key('nav-$i'))).dx;
    for (var i = 0; i < 4; i++) {
      expect(x(i), lessThan(x(i + 1)), reason: 'tab $i should be left of ${i + 1}');
    }
  });
}

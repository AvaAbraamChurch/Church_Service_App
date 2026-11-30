import 'package:church/modules/Notifications/notification_image_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget w) => MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: w),
      ),
    );

void main() {
  testWidgets('no image: shows the add button and asks to pick', (t) async {
    var picks = 0;
    await t.pumpWidget(_app(NotificationImagePicker(
      imageUrl: null,
      uploading: false,
      onPick: () => picks++,
      onRemove: () {},
    )));
    expect(find.text('إضافة صورة (اختياري)'), findsOneWidget);
    await t.tap(find.text('إضافة صورة (اختياري)'));
    expect(picks, 1);
  });

  testWidgets('uploading: shows progress and blocks picking', (t) async {
    var picks = 0;
    await t.pumpWidget(_app(NotificationImagePicker(
      imageUrl: null,
      uploading: true,
      onPick: () => picks++,
      onRemove: () {},
    )));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('جارٍ رفع الصورة…'), findsOneWidget);
    await t.tap(find.text('جارٍ رفع الصورة…'));
    expect(picks, 0);
  });

  testWidgets('with image: preview, change and remove', (t) async {
    var picks = 0, removes = 0;
    await t.pumpWidget(_app(NotificationImagePicker(
      imageUrl: 'https://res.cloudinary.com/x/image/upload/a.jpg',
      uploading: false,
      onPick: () => picks++,
      onRemove: () => removes++,
    )));
    expect(find.byKey(const Key('notif-image-preview')), findsOneWidget);
    await t.tap(find.text('تغيير'));
    await t.tap(find.text('حذف'));
    expect(picks, 1);
    expect(removes, 1);
  });

  testWidgets('disabled while sending', (t) async {
    var picks = 0;
    await t.pumpWidget(_app(NotificationImagePicker(
      imageUrl: null,
      uploading: false,
      enabled: false,
      onPick: () => picks++,
      onRemove: () {},
    )));
    await t.tap(find.text('إضافة صورة (اختياري)'));
    expect(picks, 0);
  });
}

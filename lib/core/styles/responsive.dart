import 'package:flutter/material.dart';

import 'colors.dart';

/// Screen-size classes used across the app.
enum ScreenSize { phone, tablet, desktop }

class Breakpoints {
  static const double tablet = 600;
  static const double desktop = 1000;

  /// Widest a page's content is allowed to grow; extra width becomes margin.
  static const double maxContent = 720;
  Breakpoints._();
}

extension ResponsiveContext on BuildContext {
  double get screenWidth => MediaQuery.sizeOf(this).width;

  ScreenSize get screenSize {
    final w = screenWidth;
    if (w >= Breakpoints.desktop) return ScreenSize.desktop;
    if (w >= Breakpoints.tablet) return ScreenSize.tablet;
    return ScreenSize.phone;
  }

  bool get isPhone => screenSize == ScreenSize.phone;

  /// Edge margin that grows with the screen (16 / 24 / 32).
  double get pageMargin => switch (screenSize) {
    ScreenSize.phone => 16,
    ScreenSize.tablet => 24,
    ScreenSize.desktop => 32,
  };

  /// Pick a value per screen size; falls back to the smaller one.
  T responsive<T>({required T phone, T? tablet, T? desktop}) =>
      switch (screenSize) {
        ScreenSize.phone => phone,
        ScreenSize.tablet => tablet ?? phone,
        ScreenSize.desktop => desktop ?? tablet ?? phone,
      };
}

/// Wrap the whole app (MaterialApp.builder): centres content at a readable
/// width on tablets/web, fills the sides with the app ground colour, and keeps
/// the user's font scale inside a range that does not break layouts.
class AppResponsiveShell extends StatelessWidget {
  final Widget? child;
  const AppResponsiveShell({super.key, this.child});

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final scale = mq.textScaler.clamp(minScaleFactor: 0.9, maxScaleFactor: 1.3);
    return MediaQuery(
      data: mq.copyWith(textScaler: scale),
      child: ColoredBox(
        color: AppColors.background,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: Breakpoints.maxContent,
            ),
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}

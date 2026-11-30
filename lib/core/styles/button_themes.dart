import 'package:flutter/material.dart';
import 'colors.dart';

// ---------------------------------------------------------------------------
// Button themes, defined through the WCAG helpers in colors.dart so every
// button reads clearly in both the default theme and the Remote-Config theme.
//
// Rules: text >= 4.5:1; icons and outlined borders >= 3:1 against the surface
// they sit on; disabled controls stay >= 3:1 (visible, WCAG-exempt).
// ---------------------------------------------------------------------------

/// Nudges [preferred] toward the best on-color for [bg] until it reaches
/// [minRatio] against [bg]. Returns [preferred] unchanged if already readable.
Color readableOn(Color bg, Color preferred, {double minRatio = 4.5}) {
  if (contrastRatio(preferred, bg) >= minRatio) return preferred;
  final target = onColorFor(bg);
  for (var i = 1; i <= 20; i++) {
    final c = Color.lerp(preferred, target, i / 20)!;
    if (contrastRatio(c, bg) >= minRatio) return c;
  }
  return target;
}

/// A filled-button background derived from [bg] that is readable with
/// [onColorFor]: returned unchanged when [bg] already reaches 4.5:1 with its
/// best on-color, otherwise darkened (keeping the hue) until white text does.
/// Use as `backgroundColor: readableFilled(c)` with
/// `foregroundColor: onColorFor(readableFilled(c))`.
Color readableFilled(Color bg) {
  const white = Color(0xFFFFFFFF);
  if (contrastRatio(onColorFor(bg), bg) >= 4.5) return bg;
  for (var i = 1; i <= 40; i++) {
    final c = Color.lerp(bg, const Color(0xFF000000), i / 40)!;
    if (contrastRatio(white, c) >= 4.5) return c;
  }
  return const Color(0xFF000000);
}

/// The surface a Material 3 `Dialog`/`AlertDialog` renders when it sets no
/// backgroundColor: `colorScheme.surfaceContainerHigh` (not white).
Color dialogSurfaceOf(BuildContext context) =>
    Theme.of(context).colorScheme.surfaceContainerHigh;

/// The surface a Material 3 `Card` renders when it sets no color:
/// `colorScheme.surfaceContainerLow`.
Color cardSurfaceOf(BuildContext context) =>
    Theme.of(context).colorScheme.surfaceContainerLow;

/// Disabled background/foreground pair derived from an enabled pair; the
/// foreground is guaranteed >= 3:1 on the disabled background.
(Color bg, Color fg) _disabledPair(Color bg, Color fg) {
  final dBg = Color.lerp(bg, fg, 0.12)!;
  final dFg = readableOn(dBg, Color.lerp(fg, dBg, 0.45)!, minRatio: 3.0);
  return (dBg, dFg);
}

/// Returns [base] with every button theme rebuilt through the contrast helpers.
/// Note: the IconButton foreground now overrides the ambient IconTheme color
/// (AppBar actions are unaffected: AppBar supplies its own IconButtonTheme).
///
/// [filled]  background of Elevated/Filled/Segmented-selected/Chip buttons;
///           passed through [readableFilled] (mid-tones are darkened).
/// [fab]     background of the FloatingActionButton; also [readableFilled].
/// [surface] background that text/outlined/icon buttons render on (dialogs).
/// [link]    preferred color for text/outlined/icon buttons on [surface];
///           it is darkened/lightened only if it fails 4.5:1.
ThemeData withReadableButtons(
  ThemeData base, {
  required Color filled,
  required Color fab,
  required Color surface,
  required Color link,
  required String? fontFamily,
}) {
  // Mid-tone brand colors (e.g. Remote-Config #009CA6) reach < 4.5:1 with
  // either on-color, so the backgrounds are made readable first.
  final filledBg = readableFilled(filled);
  final fabBg = readableFilled(fab);
  final onFilled = onColorFor(filledBg);
  final (dFilledBg, dFilledFg) = _disabledPair(filledBg, onFilled);
  final fg = readableOn(surface, link);
  final dFg = readableOn(surface, Color.lerp(fg, surface, 0.5)!, minRatio: 3.0);
  final onFab = onColorFor(fabBg);

  WidgetStateProperty<Color?> byDisabled(Color enabled, Color disabled) =>
      WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? disabled : enabled);

  final filledColors = ButtonStyle(
    foregroundColor: byDisabled(onFilled, dFilledFg),
    backgroundColor: byDisabled(filledBg, dFilledBg),
  );
  final onSurfaceColors = ButtonStyle(
    foregroundColor: byDisabled(fg, dFg),
  );

  final elevatedBase = base.elevatedButtonTheme.style ?? const ButtonStyle();

  return base.copyWith(
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: elevatedBase.copyWith(
        foregroundColor: filledColors.foregroundColor,
        backgroundColor: filledColors.backgroundColor,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(style: filledColors),
    textButtonTheme: TextButtonThemeData(
      style: (base.textButtonTheme.style ?? const ButtonStyle())
          .copyWith(foregroundColor: onSurfaceColors.foregroundColor),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: onSurfaceColors.merge(ButtonStyle(
        side: WidgetStateProperty.resolveWith((s) => BorderSide(
            color: s.contains(WidgetState.disabled) ? dFg : fg, width: 1.2)),
      )),
    ),
    iconButtonTheme: IconButtonThemeData(style: onSurfaceColors),
    floatingActionButtonTheme: base.floatingActionButtonTheme.copyWith(
      backgroundColor: fabBg,
      foregroundColor: onFab,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith((s) {
          if (s.contains(WidgetState.disabled)) return dFg;
          return s.contains(WidgetState.selected) ? onFilled : fg;
        }),
        backgroundColor: WidgetStateProperty.resolveWith((s) {
          if (s.contains(WidgetState.disabled)) return surface;
          return s.contains(WidgetState.selected) ? filledBg : surface;
        }),
        side: WidgetStateProperty.all(BorderSide(color: fg)),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      // Unselected chips keep the surface background (backgroundColor stays
      // null) so selected vs unselected remain visually distinct.
      selectedColor: filledBg,
      disabledColor: dFilledBg,
      // Label colors resolve per state: FilterChip/InputChip resolve
      // labelStyle with selected/disabled; ChoiceChip uses
      // secondaryLabelStyle when selected.
      labelStyle: TextStyle(
        fontFamily: fontFamily,
        color: WidgetStateColor.resolveWith((s) {
          if (s.contains(WidgetState.disabled)) return dFilledFg;
          return s.contains(WidgetState.selected) ? onFilled : fg;
        }),
      ),
      secondaryLabelStyle: TextStyle(
        fontFamily: fontFamily,
        color: WidgetStateColor.resolveWith((s) =>
            s.contains(WidgetState.disabled) ? dFilledFg : onFilled),
      ),
      iconTheme: IconThemeData(color: fg),
    ),
  );
}

/// Text button for use directly on the dark teal ground (AppColors.background /
/// AppColors.surface); the global default targets light dialog/sheet surfaces.
final ButtonStyle onDarkTextButtonStyle = TextButton.styleFrom(
  foregroundColor: AppColors.primaryLight,
  disabledForegroundColor: AppColors.textOnDarkFaint,
);

/// Outlined variant of [onDarkTextButtonStyle].
final ButtonStyle onDarkOutlinedButtonStyle = OutlinedButton.styleFrom(
  foregroundColor: AppColors.primaryLight,
  disabledForegroundColor: AppColors.textOnDarkFaint,
  side: const BorderSide(color: teal100),
);

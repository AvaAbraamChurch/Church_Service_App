import 'package:church/core/providers/theme_provider.dart';
import 'package:church/core/styles/button_themes.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/core/styles/theme.dart' as app_theme;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _disabled = <WidgetState>{WidgetState.disabled};
const _enabled = <WidgetState>{};

/// Same value as `dialogSurfaceOf(context)` for a Dialog without an explicit
/// backgroundColor (the themes leave dialogTheme.backgroundColor null).
Color _dialogSurface(ThemeData t) =>
    t.dialogTheme.backgroundColor ?? t.colorScheme.surfaceContainerHigh;

const _selected = <WidgetState>{WidgetState.selected};

Color _chipLabel(ThemeData t, Set<WidgetState> states,
        {bool choiceChip = false}) =>
    WidgetStateProperty.resolveAs<Color?>(
        (choiceChip && states.contains(WidgetState.selected)
                ? t.chipTheme.secondaryLabelStyle
                : t.chipTheme.labelStyle)!
            .color,
        states)!;

/// Text >= 4.5:1 (enabled) / >= 3:1 (disabled) for every filled-style control.
void _checkFilledControls(ThemeData t) {
  _checkFilledStyle('elevated', t.elevatedButtonTheme.style);
  _checkFilledStyle('filled', t.filledButtonTheme.style);

  final seg = t.segmentedButtonTheme.style!;
  _expectReadable('segmented selected', seg.foregroundColor!.resolve(_selected)!,
      seg.backgroundColor!.resolve(_selected)!, 4.5);
  final segDis = {WidgetState.disabled};
  _expectReadable('segmented disabled', seg.foregroundColor!.resolve(segDis)!,
      seg.backgroundColor!.resolve(segDis)!, 3.0);

  final c = t.chipTheme;
  for (final choice in [false, true]) {
    _expectReadable('chip selected (choice=$choice)',
        _chipLabel(t, _selected, choiceChip: choice), c.selectedColor!, 4.5);
    _expectReadable('chip disabled (choice=$choice)',
        _chipLabel(t, _disabled, choiceChip: choice), c.disabledColor!, 3.0);
  }
  _expectReadable('chip unselected', _chipLabel(t, _enabled), _dialogSurface(t),
      4.5);

  final f = t.floatingActionButtonTheme;
  _expectReadable('fab', f.foregroundColor!, f.backgroundColor!, 4.5);
}

Color _opaque(Color c, Color under) => Color.alphaBlend(c, under);

void _expectReadable(String label, Color fg, Color bg, double min) {
  final r = contrastRatio(_opaque(fg, bg), bg);
  expect(r, greaterThanOrEqualTo(min), reason: '$label: ratio $r < $min');
}

void _checkFilledStyle(String name, ButtonStyle? s) {
  expect(s, isNotNull, reason: '$name style missing');
  for (final states in [_enabled, _disabled]) {
    final fg = s!.foregroundColor?.resolve(states);
    final bg = s.backgroundColor?.resolve(states);
    expect(fg, isNotNull, reason: '$name fg $states');
    expect(bg, isNotNull, reason: '$name bg $states');
    _expectReadable('$name $states', fg!, bg!, states.isEmpty ? 4.5 : 3.0);
  }
}

void _checkOnSurface(String name, ButtonStyle? s, Color surface) {
  expect(s, isNotNull, reason: '$name style missing');
  for (final states in [_enabled, _disabled]) {
    final fg = s!.foregroundColor?.resolve(states);
    expect(fg, isNotNull, reason: '$name fg $states');
    _expectReadable('$name $states', fg!, surface, states.isEmpty ? 4.5 : 3.0);
  }
}

void _suite(String label, ThemeData Function() build) {
  group(label, () {
    late ThemeData t;
    setUp(() => t = build());

    test('elevated/filled buttons readable on their own background', () {
      _checkFilledStyle('elevated', t.elevatedButtonTheme.style);
      _checkFilledStyle('filled', t.filledButtonTheme.style);
    });

    test('text button readable on dialog background', () {
      _checkOnSurface('text', t.textButtonTheme.style, _dialogSurface(t));
    });

    test('outlined button text and border readable on surface', () {
      final surface = _dialogSurface(t);
      _checkOnSurface('outlined', t.outlinedButtonTheme.style, surface);
      final side = t.outlinedButtonTheme.style?.side?.resolve(_enabled);
      expect(side, isNotNull);
      _expectReadable('outlined border', side!.color, surface, 3.0);
    });

    test('icon button readable on surface', () {
      _checkOnSurface('icon', t.iconButtonTheme.style, _dialogSurface(t));
    });

    test('floating action button readable', () {
      final f = t.floatingActionButtonTheme;
      expect(f.backgroundColor, isNotNull);
      expect(f.foregroundColor, isNotNull);
      _expectReadable('fab', f.foregroundColor!, f.backgroundColor!, 4.5);
    });

    test('segmented button readable selected and unselected', () {
      final s = t.segmentedButtonTheme.style;
      expect(s, isNotNull);
      for (final states in [
        <WidgetState>{WidgetState.selected},
        _enabled,
      ]) {
        final fg = s!.foregroundColor!.resolve(states)!;
        final bg = s.backgroundColor!.resolve(states)!;
        _expectReadable('segmented $states', fg, bg, 4.5);
      }
      _checkOnSurface('segmented disabled', s, _dialogSurface(t));
    });

    test('chip states distinct and readable', () {
      final c = t.chipTheme;
      final surface = _dialogSurface(t);
      expect(c.backgroundColor, isNull);
      expect(c.selectedColor, isNotNull);
      expect(c.selectedColor, isNot(surface));
      _expectReadable('chip unselected', _chipLabel(t, _enabled), surface, 4.5);
      _expectReadable(
          'chip selected', _chipLabel(t, _selected), c.selectedColor!, 4.5);
      expect(c.disabledColor, isNotNull);
      _expectReadable(
          'chip disabled', _chipLabel(t, _disabled), c.disabledColor!, 3.0);
    });

    test('all filled controls readable (enabled 4.5:1, disabled 3:1)', () {
      _checkFilledControls(t);
    });
  });
}

void main() {
  group('on-dark button styles', () {
    for (final entry in {
      'background': AppColors.background,
      'surface': AppColors.surface,
    }.entries) {
      for (final style in {
        'text': onDarkTextButtonStyle,
        'outlined': onDarkOutlinedButtonStyle,
      }.entries) {
        test('${style.key} on ${entry.key}', () {
          final en = style.value.foregroundColor!.resolve(_enabled)!;
          final di = style.value.foregroundColor!.resolve(_disabled)!;
          _expectReadable('enabled', en, entry.value, 4.5);
          _expectReadable('disabled', di, entry.value, 3.0);
        });
      }
    }
    test('outlined border >= 3:1 on dark surfaces', () {
      final side = onDarkOutlinedButtonStyle.side!.resolve(_enabled)!;
      _expectReadable('border', side.color, AppColors.background, 3.0);
      _expectReadable('border', side.color, AppColors.surface, 3.0);
    });
  });

  group('helpers', () {
    test('contrastRatio black on white is 21', () {
      expect(contrastRatio(const Color(0xFF000000), const Color(0xFFFFFFFF)),
          closeTo(21.0, 0.001));
    });

    test('onColorFor picks white on teal900 and teal900 on teal100', () {
      expect(onColorFor(teal900), const Color(0xFFFFFFFF));
      expect(onColorFor(teal100), teal900);
    });

    test('accent buttons use dark text', () {
      expect(onColorFor(brown300), teal900);
    });
  });

  _suite('default theme', () => app_theme.theme);
  _suite('remote theme (default brand colors)',
      () => buildRemoteTheme(teal100, teal900));
  _suite('remote theme (light primary)',
      () => buildRemoteTheme(const Color(0xFFFFEB3B), const Color(0xFFFFF59D)));

  group('remote theme hard colors', () {
    const primaries = <Color>[
      Color(0xFF009CA6), Color(0xFF2196F3), Color(0xFFE91E63),
      Color(0xFFFF5722), Color(0xFF808080), Color(0xFFFFEB3B),
      Color(0xFFFFFFFF), Color(0xFF000000),
    ];
    const secondaries = <Color>[
      Color(0xFF808080), Color(0xFF2196F3), Color(0xFFFFF59D), teal900,
    ];
    String hex(Color c) =>
        c.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase();
    for (final p in primaries) {
      for (final s in secondaries) {
        for (final dark in [false, true]) {
          test('primary ${hex(p)} secondary ${hex(s)} dark=$dark', () {
            _checkFilledControls(buildRemoteTheme(p, s, isDarkMode: dark));
          });
        }
      }
    }
  });

  test('readable brand inputs are not altered', () {
    for (final c in [teal100, teal900, AppColors.primaryLight,
        AppColors.primaryDeep, const Color(0xFFFFEB3B), const Color(0xFFFFF59D)]) {
      expect(readableFilled(c), c);
    }
    final def = app_theme.theme;
    expect(def.elevatedButtonTheme.style!.backgroundColor!.resolve(_enabled),
        AppColors.primaryLight);
    expect(def.floatingActionButtonTheme.backgroundColor, AppColors.primaryDeep);
    final remote = buildRemoteTheme(teal100, teal900);
    expect(remote.elevatedButtonTheme.style!.backgroundColor!.resolve(_enabled),
        teal100);
    expect(remote.floatingActionButtonTheme.backgroundColor, teal900);
  });

  test('mid-tone primary #009CA6 is darkened for filled controls', () {
    final t = buildRemoteTheme(const Color(0xFF009CA6), const Color(0xFF808080));
    expect(t.elevatedButtonTheme.style!.backgroundColor!.resolve(_enabled),
        isNot(const Color(0xFF009CA6)));
    expect(t.floatingActionButtonTheme.backgroundColor,
        isNot(const Color(0xFF808080)));
  });

  testWidgets('dialogSurfaceOf / cardSurfaceOf match the M3 defaults',
      (tester) async {
    final t = app_theme.theme;
    late Color dialog, card;
    await tester.pumpWidget(MaterialApp(
      theme: t,
      home: Builder(builder: (c) {
        dialog = dialogSurfaceOf(c);
        card = cardSurfaceOf(c);
        return const SizedBox();
      }),
    ));
    expect(dialog, _dialogSurface(t));
    expect(dialog, const Color(0xFFE4EAE5)); // value the audit tool assumes
    expect(card, t.colorScheme.surfaceContainerLow);
  });

  test('remote theme with light primary uses dark foreground', () {
    final t = buildRemoteTheme(
        const Color(0xFFFFEB3B), const Color(0xFFFFF59D));
    expect(t.elevatedButtonTheme.style!.foregroundColor!.resolve(_enabled),
        teal900);
    expect(t.floatingActionButtonTheme.foregroundColor, teal900);
  });

  test('text button default is no longer teal100', () {
    expect(app_theme.theme.textButtonTheme.style!.foregroundColor!.resolve(_enabled),
        isNot(AppColors.primaryLight));
  });

  test('disabled colors meet 3:1', () {
    for (final t in [
      app_theme.theme,
      buildRemoteTheme(teal100, teal900),
      buildRemoteTheme(const Color(0xFFFFEB3B), const Color(0xFFFFF59D)),
    ]) {
      final s = t.elevatedButtonTheme.style!;
      _expectReadable('disabled elevated', s.foregroundColor!.resolve(_disabled)!,
          s.backgroundColor!.resolve(_disabled)!, 3.0);
    }
  });
}

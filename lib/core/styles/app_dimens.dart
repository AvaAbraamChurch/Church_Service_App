import 'package:flutter/material.dart';

// ---------------------------------------------------------------------------
// Nenshiri Emporo — dimensional tokens
//
// One scale for spacing, one for corner radius, one set of elevation shadows,
// and shared motion timings. Screens should reach for these instead of typing
// raw numbers, so rhythm and softness stay consistent everywhere. All values
// are const so they cost nothing at runtime.
// ---------------------------------------------------------------------------

/// Spacing scale — a 4pt base. Use `AppSpacing.md` etc. for padding, gaps,
/// and margins. Named by size, not by where they're used, so the same gap
/// reads the same across screens.
class AppSpacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double huge = 48;

  // Ready-made edge insets for the common cases.
  static const EdgeInsets screen = EdgeInsets.all(xl); // page gutter
  static const EdgeInsets card = EdgeInsets.all(lg); // inside a card
  static const EdgeInsets listGap = EdgeInsets.only(bottom: lg);

  AppSpacing._();
}

/// Corner radius scale. `AppRadius.card` and friends return ready BorderRadius
/// so a card and a button never disagree on how round they are.
class AppRadius {
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 28;
  static const double pill = 999;

  static const BorderRadius input = BorderRadius.all(Radius.circular(xs));
  static const BorderRadius button = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius card = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius sheet =
      BorderRadius.vertical(top: Radius.circular(xl));

  AppRadius._();
}

/// Elevation — soft, colored-to-the-brand shadows rather than flat grey, so
/// raised surfaces feel lifted without looking like Material default cards.
class AppElevation {
  /// Subtle lift for list rows and small cards.
  static List<BoxShadow> get soft => const [
        BoxShadow(
          color: Color(0x1A000000),
          blurRadius: 8,
          offset: Offset(0, 2),
        ),
      ];

  /// Standard lift for feature cards and buttons.
  static List<BoxShadow> get medium => const [
        BoxShadow(
          color: Color(0x22000000),
          blurRadius: 14,
          offset: Offset(0, 6),
        ),
      ];

  /// A tinted glow keyed to a card's own color — pass the card color in.
  static List<BoxShadow> glow(Color color) => [
        BoxShadow(
          color: color.withValues(alpha: 0.32),
          blurRadius: 16,
          spreadRadius: 1,
          offset: const Offset(0, 8),
        ),
        const BoxShadow(
          color: Color(0x14000000),
          blurRadius: 8,
          offset: Offset(0, 2),
        ),
      ];

  AppElevation._();
}

/// Motion timings — keep transitions in a small, consistent set.
class AppDuration {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration normal = Duration(milliseconds: 250);
  static const Duration slow = Duration(milliseconds: 400);

  AppDuration._();
}

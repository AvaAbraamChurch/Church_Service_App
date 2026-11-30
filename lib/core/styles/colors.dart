import 'dart:math' as math;
import 'dart:ui';

// ---------------------------------------------------------------------------
// Nenshiri Emporo — color palette
//
// The raw palette below is the original source of truth (kept unchanged so
// every existing reference keeps working). The `AppColors` section at the
// bottom adds SEMANTIC roles on top of it: use those in new/refactored code
// so the teal identity stays consistent as the app is reworked module by
// module. Prefer AppColors.* over reaching for a raw shade directly.
// ---------------------------------------------------------------------------

// Teal/Aqua Group
const Color teal900 = Color(0xFF003844); // Darkest
const Color teal800 = Color(0xFF004D56); // Dark
const Color teal700 = Color(0xFF005A69); // Darker
const Color teal600 = Color(0xFF00707B); // Medium-Dark
const Color teal500 = Color(0xFF009CA6); // Medium (Main Color)
const Color teal400 = Color(0xFF00B3B8); // Medium-Light
const Color teal300 = Color(0xFF75D1CF); // Lighter
const Color teal200 = Color(0xFFB2E6E3); // Light
const Color teal100 = Color(0xFFD4FFEE); // Lightest
const Color teal50 = Color(0xFFEFFDFD); // Extra Light


// Brown/Gold Group
const Color brown900 = Color(0xFF4C2F1F); // Darkest
const Color brown700 = Color(0xFF8B5A3C); // Darker
const Color brown500 = Color(0xFFB97C3A); // Medium (Main Color)
const Color brown300 = Color(0xFFD3A34E); // Lighter
const Color brown100 = Color(0xFFF9E4C9); // Lightest

const Color red700 = Color(0xFFE63946); // Darker red
const Color red500 = Color(0xFFFF4D6D); // Medium red
const Color red300 = Color(0xFFFF758F); // Lighter red
const Color sage50 = Color(0xFFF5F6F1);
const Color sage100 = Color(0xFFE6E8D9);
const Color sage300 = Color(0xFFC3C9B3);
const Color sage500 = Color(0xFFA4AC85);
const Color sage600 = Color(0xFF8D946E);
const Color sage700 = Color(0xFF737A57);
const Color sage900 = Color(0xFF4A4F3A);
const Color tawny = Color(0xFFBE8961);

// ---------------------------------------------------------------------------
// Semantic roles — the vocabulary the UI should speak in.
//
// These map the raw palette to intent (surface, accent, text, state) so a
// screen never has to decide "is teal600 or teal700 the right divider?" — it
// asks for AppColors.border. Changing the identity later means editing these
// lines, not hunting through every widget.
// ---------------------------------------------------------------------------

class AppColors {
  // Brand
  static const Color primary = teal500; // main brand color / interactive
  static const Color primaryDark = teal700; // pressed / deep brand
  static const Color primaryDeep = teal900; // darkest brand, app background
  static const Color primaryLight = teal100; // light brand (app bars, chips)

  // The single accent. Reserved for emphasis — a featured item, a highlight,
  // a value worth the eye. Restraint is the point; don't paint with gold.
  static const Color accent = brown300; // gold
  static const Color accentDark = brown500;

  // Backgrounds & surfaces (the app runs on a dark teal ground)
  static const Color background = teal900; // scaffold ground
  static const Color surface = teal800; // raised card on dark ground
  static const Color surfaceMuted = teal700; // secondary / disabled surface
  static const Color surfacePanel = teal300; // light panel that holds content
  static const Color surfaceLight = teal50; // near-white surface

  // Text — on dark ground unless the "-OnLight" variant is named
  static const Color textOnDark = Color(0xFFFFFFFF);
  static const Color textOnDarkMuted = Color(0xB3FFFFFF); // white @ 70%
  static const Color textOnDarkFaint = Color(0x80FFFFFF); // white @ 50%
  static const Color textOnLight = teal900;
  static const Color textOnLightMuted = Color(0xFF4A5B60);

  // Lines & dividers
  static const Color border = Color(0x1FFFFFFF); // hairline on dark
  static const Color borderStrong = Color(0x33FFFFFF);

  // State
  static const Color success = sage600;
  static const Color warning = brown500;
  static const Color danger = red700;
  static const Color info = teal400;

  // Icon defaults
  static const Color iconOnDark = Color(0xFFFFFFFF);
  static const Color iconOnLight = teal900;

  AppColors._();
}

// ---------------------------------------------------------------------------
// Contrast helpers (WCAG 2.x)
// ---------------------------------------------------------------------------

double _relativeLuminance(Color c) {
  double channel(double v) => v <= 0.03928
      ? v / 12.92
      : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

/// WCAG contrast ratio between two colors (1.0 .. 21.0). Alpha is ignored;
/// pass opaque colors.
double contrastRatio(Color a, Color b) {
  final la = _relativeLuminance(a);
  final lb = _relativeLuminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

/// The readable foreground for text/icons placed on [bg]: white or [teal900],
/// whichever has the higher contrast ratio.
Color onColorFor(Color bg) {
  const white = Color(0xFFFFFFFF);
  return contrastRatio(white, bg) >= contrastRatio(teal900, bg) ? white : teal900;
}

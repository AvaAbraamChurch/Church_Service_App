import 'package:flutter/material.dart';
import 'colors.dart';
import 'app_dimens.dart';

// ---------------------------------------------------------------------------
// Nenshiri Emporo — global theme
//
// Evolves the existing teal identity rather than replacing it. Every color
// contract the app already relies on is preserved (dark teal scaffold, light
// app bars, white body text, teal bottom bar). What's new is structure: a
// real Alexandria type scale tuned for Arabic, one consistent corner-radius
// language, and component themes so dialogs, inputs, snackbars and the rest
// speak with one voice. Colors here come from AppColors; sizes from AppSpacing
// / AppRadius.
// ---------------------------------------------------------------------------

const String _fontFamily = 'Alexandria';

// A type scale built for Arabic first: generous line height (Arabic script
// needs vertical room) and clear jumps between levels. Colors are left as the
// app already had them — only the white body default is kept explicit — so no
// screen loses contrast; every level just gains real hierarchy.
const TextTheme _textTheme = TextTheme(
  displayLarge: TextStyle(
    fontFamily: _fontFamily,
    fontSize: 32,
    fontWeight: FontWeight.bold,
    height: 1.25,
  ),
  displayMedium: TextStyle(
    fontFamily: _fontFamily,
    fontSize: 28,
    fontWeight: FontWeight.bold,
    height: 1.3,
  ),
  displaySmall: TextStyle(
    fontFamily: _fontFamily,
    fontSize: 24,
    fontWeight: FontWeight.bold,
    height: 1.3,
  ),
  headlineLarge: TextStyle(
    fontFamily: _fontFamily,
    fontSize: 24,
    fontWeight: FontWeight.w700,
    height: 1.35,
  ),
  headlineMedium: TextStyle(
    fontFamily: _fontFamily,
    fontSize: 20,
    fontWeight: FontWeight.w700,
    height: 1.35,
  ),
  headlineSmall: TextStyle(
    fontFamily: _fontFamily,
    fontSize: 18,
    fontWeight: FontWeight.w600,
    height: 1.4,
  ),
  titleLarge: TextStyle(
    fontFamily: _fontFamily,
    fontSize: 18,
    fontWeight: FontWeight.w600,
    height: 1.4,
  ),
  titleMedium: TextStyle(
    fontFamily: _fontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.45,
  ),
  titleSmall: TextStyle(
    fontFamily: _fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.45,
  ),
  bodyLarge: TextStyle(
    fontFamily: _fontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 1.55,
  ),
  bodyMedium: TextStyle(
    fontFamily: _fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.55,
    color: Colors.white,
  ),
  bodySmall: TextStyle(
    fontFamily: _fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.5,
  ),
  labelLarge: TextStyle(
    fontFamily: _fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.3,
  ),
  labelMedium: TextStyle(
    fontFamily: _fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.3,
  ),
  labelSmall: TextStyle(
    fontFamily: _fontFamily,
    fontSize: 11,
    fontWeight: FontWeight.w500,
    height: 1.3,
  ),
);

ThemeData theme = ThemeData(
  useMaterial3: true,
  colorSchemeSeed: teal100,
  scaffoldBackgroundColor: AppColors.background,
  fontFamily: _fontFamily,
  textTheme: _textTheme,

  drawerTheme: const DrawerThemeData(
    backgroundColor: AppColors.primaryDeep,
  ),

  pageTransitionsTheme: const PageTransitionsTheme(
    builders: {
      TargetPlatform.android: ZoomPageTransitionsBuilder(),
      TargetPlatform.iOS: ZoomPageTransitionsBuilder(),
    },
  ),

  appBarTheme: const AppBarTheme(
    titleSpacing: AppSpacing.xl,
    backgroundColor: AppColors.primaryLight,
    elevation: 0.0,
    scrolledUnderElevation: 0.0,
    centerTitle: false,
    titleTextStyle: TextStyle(
      color: Colors.black,
      fontSize: 20.0,
      fontWeight: FontWeight.bold,
      fontFamily: _fontFamily,
    ),
    iconTheme: IconThemeData(
      color: Colors.black,
    ),
  ),

  bottomNavigationBarTheme: const BottomNavigationBarThemeData(
    type: BottomNavigationBarType.fixed,
    selectedItemColor: AppColors.primaryLight,
    unselectedItemColor: Colors.grey,
    backgroundColor: AppColors.primaryDeep,
    elevation: 20.0,
    selectedLabelStyle: TextStyle(fontFamily: _fontFamily, fontSize: 12),
    unselectedLabelStyle: TextStyle(fontFamily: _fontFamily, fontSize: 12),
  ),

  floatingActionButtonTheme: const FloatingActionButtonThemeData(
    backgroundColor: AppColors.primaryDeep,
    foregroundColor: Colors.white,
    shape: CircleBorder(),
  ),

  buttonTheme: ButtonThemeData(
    buttonColor: AppColors.primaryLight,
    shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
    textTheme: ButtonTextTheme.primary,
  ),

  elevatedButtonTheme: ElevatedButtonThemeData(
    style: ElevatedButton.styleFrom(
      minimumSize: const Size(double.infinity, 50),
      backgroundColor: AppColors.primaryLight,
      foregroundColor: Colors.black,
      elevation: 0,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
      textStyle: const TextStyle(
        fontSize: 18.0,
        fontWeight: FontWeight.bold,
        fontFamily: _fontFamily,
      ),
    ),
  ),

  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(
      foregroundColor: AppColors.primaryLight,
      textStyle: const TextStyle(
        fontFamily: _fontFamily,
        fontWeight: FontWeight.w600,
      ),
    ),
  ),

  // Input fields: brand the focus state (was an off-brand Colors.blue in the
  // shared field widgets) without forcing a fill, so screens that paint their
  // own fields are unaffected.
  inputDecorationTheme: InputDecorationTheme(
    border: const OutlineInputBorder(borderRadius: AppRadius.input),
    enabledBorder: OutlineInputBorder(
      borderRadius: AppRadius.input,
      borderSide: BorderSide(color: AppColors.borderStrong),
    ),
    focusedBorder: const OutlineInputBorder(
      borderRadius: AppRadius.input,
      borderSide: BorderSide(color: AppColors.primary, width: 2),
    ),
    errorStyle: const TextStyle(color: AppColors.danger, fontFamily: _fontFamily),
    labelStyle: const TextStyle(fontFamily: _fontFamily),
    hintStyle: const TextStyle(fontFamily: _fontFamily),
  ),

  // Dialogs / sheets: only shape is imposed (rounded), so existing colors and
  // text contrast are untouched — just softer, consistent corners.
  dialogTheme: const DialogThemeData(
    shape: RoundedRectangleBorder(borderRadius: AppRadius.card),
  ),
  bottomSheetTheme: const BottomSheetThemeData(
    shape: RoundedRectangleBorder(borderRadius: AppRadius.sheet),
  ),
  popupMenuTheme: const PopupMenuThemeData(
    shape: RoundedRectangleBorder(borderRadius: AppRadius.button),
  ),

  snackBarTheme: SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    backgroundColor: AppColors.primaryDeep,
    contentTextStyle: const TextStyle(
      color: Colors.white,
      fontFamily: _fontFamily,
    ),
    actionTextColor: AppColors.accent,
    shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
  ),

  dividerTheme: const DividerThemeData(
    color: AppColors.border,
    thickness: 1,
    space: 1,
  ),

  progressIndicatorTheme: const ProgressIndicatorThemeData(
    color: AppColors.primary,
  ),

  tabBarTheme: const TabBarThemeData(
    labelColor: Colors.white,
    unselectedLabelColor: Colors.white70,
    labelStyle: TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.bold,
      fontFamily: _fontFamily,
    ),
    unselectedLabelStyle: TextStyle(
      fontSize: 14,
      fontFamily: _fontFamily,
    ),
    indicator: UnderlineTabIndicator(
      borderSide: BorderSide(color: Colors.white, width: 2.0),
      insets: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
    ),
  ),
);

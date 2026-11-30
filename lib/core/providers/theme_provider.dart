import 'package:flutter/material.dart';
import 'package:church/core/utils/remote%20config/remote_config.dart';
import 'package:church/core/styles/theme.dart' as app_theme;
import 'package:church/core/styles/button_themes.dart';
import 'package:church/core/styles/colors.dart';

class ThemeProvider extends ChangeNotifier {
  final RemoteConfigService _remoteConfigService = RemoteConfigService();
  ThemeData _currentTheme = app_theme.theme;
  bool _isInitialized = false;
  bool _isCustomThemeEnabled = false;

  ThemeProvider() {
    _initializeTheme();
    _listenToRemoteConfigUpdates();
  }

  ThemeData get currentTheme => _currentTheme;
  bool get isInitialized => _isInitialized;
  bool get isCustomThemeEnabled => _isCustomThemeEnabled;

  /// Initialize theme from Remote Config
  Future<void> _initializeTheme() async {
    try {
      await _remoteConfigService.initialize();
      _isCustomThemeEnabled = _remoteConfigService.isCustomThemeEnabled;

      if (_isCustomThemeEnabled) {
        _currentTheme = _buildThemeFromRemoteConfig();
      } else {
        _currentTheme = app_theme.theme;
      }

      _isInitialized = true;
      notifyListeners();
    } catch (e) {
      _currentTheme = app_theme.theme;
      _isInitialized = true;
      notifyListeners();
    }
  }

  /// Listen to Remote Config updates and refresh theme
  void _listenToRemoteConfigUpdates() {
    _remoteConfigService.onConfigUpdated.listen((event) async {
      await _remoteConfigService.activate();
      await refreshTheme();
    });
  }

  /// Refresh theme from Remote Config
  Future<void> refreshTheme() async {
    try {
      final updated = await _remoteConfigService.fetchAndActivate();
      if (updated) {
        _isCustomThemeEnabled = _remoteConfigService.isCustomThemeEnabled;

        if (_isCustomThemeEnabled) {
          _currentTheme = _buildThemeFromRemoteConfig();
        } else {
          _currentTheme = app_theme.theme;
        }

        notifyListeners();
      }
    } catch (e) {
    }
  }

  /// Build theme from Remote Config values
  ThemeData _buildThemeFromRemoteConfig() {
    return buildRemoteTheme(
      _remoteConfigService.primaryColor,
      _remoteConfigService.secondaryColor,
      scaffoldBackgroundColor: _remoteConfigService.scaffoldBackgroundColor,
      appBarBackgroundColor: _remoteConfigService.appBarBackgroundColor,
      fontFamily: _remoteConfigService.fontFamily,
      isDarkMode: _remoteConfigService.isDarkMode,
    );
  }

  /// Get theme configuration as a map
  Map<String, dynamic> getThemeConfig() {
    return _remoteConfigService.getThemeConfig();
  }

  /// Toggle between custom and default theme manually
  void toggleCustomTheme(bool enabled) {
    _isCustomThemeEnabled = enabled;
    if (enabled) {
      _currentTheme = _buildThemeFromRemoteConfig();
    } else {
      _currentTheme = app_theme.theme;
    }
    notifyListeners();
  }
}

/// Pure builder for the Remote-Config theme (testable without Firebase).
ThemeData buildRemoteTheme(
  Color primaryColor,
  Color secondaryColor, {
  Color scaffoldBackgroundColor = teal900,
  Color appBarBackgroundColor = teal100,
  String fontFamily = 'Alexandria',
  bool isDarkMode = false,
}) {
  final theme = ThemeData(
    brightness: isDarkMode ? Brightness.dark : Brightness.light,
    drawerTheme: DrawerThemeData(
      backgroundColor: secondaryColor,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: ZoomPageTransitionsBuilder(),
        TargetPlatform.iOS: ZoomPageTransitionsBuilder(),
      },
    ),
    colorSchemeSeed: primaryColor,
    scaffoldBackgroundColor: scaffoldBackgroundColor,
    fontFamily: fontFamily,
    appBarTheme: AppBarTheme(
      titleSpacing: 20.0,
      backgroundColor: appBarBackgroundColor,
      elevation: 0.0,
      titleTextStyle: TextStyle(
        color: isDarkMode ? Colors.white : Colors.black,
        fontSize: 20.0,
        fontWeight: FontWeight.bold,
        fontFamily: fontFamily,
      ),
      iconTheme: IconThemeData(
        color: isDarkMode ? Colors.white : Colors.black,
      ),
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      type: BottomNavigationBarType.fixed,
      selectedItemColor: primaryColor,
      unselectedItemColor: Colors.grey,
      backgroundColor: secondaryColor,
      elevation: 20.0,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: secondaryColor,
      shape: const CircleBorder(),
    ),
    textTheme: TextTheme(
      displayLarge: TextStyle(fontFamily: fontFamily),
      displayMedium: TextStyle(fontFamily: fontFamily),
      displaySmall: TextStyle(fontFamily: fontFamily),
      headlineLarge: TextStyle(fontFamily: fontFamily),
      headlineMedium: TextStyle(fontFamily: fontFamily),
      headlineSmall: TextStyle(fontFamily: fontFamily),
      titleLarge: TextStyle(fontFamily: fontFamily),
      titleMedium: TextStyle(fontFamily: fontFamily),
      titleSmall: TextStyle(fontFamily: fontFamily),
      bodyLarge: TextStyle(fontFamily: fontFamily),
      bodyMedium: TextStyle(
        fontFamily: fontFamily,
        fontSize: 14.0,
        color: isDarkMode ? Colors.white : Colors.white,
      ),
      bodySmall: TextStyle(fontFamily: fontFamily),
      labelLarge: TextStyle(fontFamily: fontFamily),
      labelMedium: TextStyle(fontFamily: fontFamily),
      labelSmall: TextStyle(fontFamily: fontFamily),
    ),
    buttonTheme: ButtonThemeData(
      buttonColor: primaryColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10.0),
      ),
      textTheme: ButtonTextTheme.primary,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        minimumSize: const Size(double.infinity, 50),
        backgroundColor: primaryColor,
        foregroundColor: onColorFor(primaryColor),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10.0),
        ),
        textStyle: TextStyle(
          fontSize: 18.0,
          fontWeight: FontWeight.bold,
          fontFamily: fontFamily,
        ),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: isDarkMode ? Colors.white : Colors.white,
      unselectedLabelColor: isDarkMode ? Colors.white70 : Colors.white70,
      labelStyle: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.bold,
        fontFamily: fontFamily,
      ),
      unselectedLabelStyle: TextStyle(
        fontSize: 14,
        fontFamily: fontFamily,
      ),
      indicator: const UnderlineTabIndicator(
        borderSide: BorderSide(color: Colors.white, width: 2.0),
        insets: EdgeInsets.symmetric(horizontal: 16.0),
      ),
    ),
  );

  return withReadableButtons(
    theme,
    filled: primaryColor,
    fab: secondaryColor,
    surface: theme.dialogTheme.backgroundColor ??
        theme.colorScheme.surfaceContainerHigh,
    link: primaryColor,
    fontFamily: fontFamily,
  );
}

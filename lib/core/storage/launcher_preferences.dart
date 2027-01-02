import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists user-facing launcher preferences between app launches.
class LauncherPreferences {
  LauncherPreferences._();

  static const _themeKey = 'launcher_theme';

  static const Map<String, Color> themes = {
    'Midnight Ice': Color(0xFF69D8FF),
    'Aurora Violet': Color(0xFFB49AFF),
    'Emerald Frost': Color(0xFF65E0B0),
    'Sunset Coral': Color(0xFFFF9A83),
  };

  static Future<String> loadTheme() async {
    final preferences = await SharedPreferences.getInstance();
    final saved = preferences.getString(_themeKey);
    return themes.containsKey(saved) ? saved! : 'Midnight Ice';
  }

  static Future<void> saveTheme(String themeName) async {
    if (!themes.containsKey(themeName)) return;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_themeKey, themeName);
  }

  static Color colorFor(String themeName) =>
      themes[themeName] ?? themes.values.first;
}

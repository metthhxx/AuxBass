import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum PlayerStyle {
  djx,    // DJX-4000 Винил / Турнтабл с сайта
  native, // Стандартный плеер (Material You)
}

class PlayerSettingsService {
  static const String _key = 'auxbass_player_style';
  static const String _keyScratch = 'auxbass_scratch_enabled';
  static const String _keyDynamicTheme = 'auxbass_dynamic_theme_enabled';
  static const String _keyVolume = 'auxbass_player_volume';
  static const String _keyStartupTab = 'auxbass_startup_tab';
  static const String _keyStartupLibraryFilter = 'auxbass_startup_library_filter';

  static const int startupTabLast = -1;

  static final ValueNotifier<PlayerStyle> playerStyleNotifier =
      ValueNotifier<PlayerStyle>(PlayerStyle.djx);

  static final ValueNotifier<bool> scratchEnabledNotifier =
      ValueNotifier<bool>(true);

  static final ValueNotifier<bool> dynamicThemeNotifier =
      ValueNotifier<bool>(true);

  /// Сохранённая громкость плеера (0.0–1.0). Применяется при старте.
  static final ValueNotifier<double> volumeNotifier = ValueNotifier<double>(1.0);

  static final ValueNotifier<int> startupTabNotifier =
      ValueNotifier<int>(startupTabLast);

  static final ValueNotifier<int> startupLibraryFilterNotifier =
      ValueNotifier<int>(0);

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_key);
      if (saved == 'native') {
        playerStyleNotifier.value = PlayerStyle.native;
      } else {
        // По умолчанию DJX-4000 с винилом и DJ-пультом
        playerStyleNotifier.value = PlayerStyle.djx;
      }

      scratchEnabledNotifier.value = prefs.getBool(_keyScratch) ?? true;
      dynamicThemeNotifier.value = prefs.getBool(_keyDynamicTheme) ?? true;
      volumeNotifier.value = (prefs.getDouble(_keyVolume) ?? 1.0).clamp(0.0, 1.0);

      final savedStartupTab = prefs.getInt(_keyStartupTab) ?? startupTabLast;
      startupTabNotifier.value =
          (savedStartupTab >= startupTabLast && savedStartupTab <= 4)
              ? savedStartupTab
              : startupTabLast;

      final savedStartupFilter = prefs.getInt(_keyStartupLibraryFilter) ?? 0;
      startupLibraryFilterNotifier.value = savedStartupFilter.clamp(0, 5);
    } catch (_) {}
  }

  /// Сохранить громкость (вызывается при изменении слайдера).
  static Future<void> setVolume(double volume) async {
    final clamped = volume.clamp(0.0, 1.0);
    volumeNotifier.value = clamped;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_keyVolume, clamped);
    } catch (_) {}
  }

  static Future<void> setPlayerStyle(PlayerStyle style) async {
    playerStyleNotifier.value = style;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, style == PlayerStyle.native ? 'native' : 'djx');
    } catch (_) {}
  }

  static Future<void> setScratchEnabled(bool enabled) async {
    scratchEnabledNotifier.value = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyScratch, enabled);
    } catch (_) {}
  }

  static Future<void> setDynamicThemeEnabled(bool enabled) async {
    dynamicThemeNotifier.value = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyDynamicTheme, enabled);
    } catch (_) {}
  }

  static Future<void> setStartupTab(int tabIndex) async {
    final clamped = (tabIndex >= startupTabLast && tabIndex <= 4)
        ? tabIndex
        : startupTabLast;
    startupTabNotifier.value = clamped;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_keyStartupTab, clamped);
    } catch (_) {}
  }

  static Future<void> setStartupLibraryFilter(int filterIndex) async {
    final clamped = filterIndex.clamp(0, 5);
    startupLibraryFilterNotifier.value = clamped;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_keyStartupLibraryFilter, clamped);
    } catch (_) {}
  }
}

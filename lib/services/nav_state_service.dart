import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Снимок навигационного состояния главного экрана.
///
/// Раньше все индексы жили только в `State` и сбрасывались при каждом
/// пересоздании `HomeScreen` (перезапуск приложения, повторный вход,
/// восстановление процесса после убийства системой). Пользователь
/// возвращался на «Главную» и терял выбранный раздел.
class NavState {
  /// Индекс нижней панели: 0 Главная, 1 Поиск, 2 Библиотека, 3 Любимые, 4 Кенты.
  final int navIndex;

  /// Под-таб «Библиотеки»: 0 Обзор, 1 Все треки, 2 Плейлисты, 3 Альбомы, 4 Артисты, 5 История.
  final int libraryFilter;

  /// Источник поиска: 0 Мои треки, 1 Треки на сайте.
  final int searchSource;

  /// Под-таб «Кентов»: 0 Лента, 1 Подписки, 2 Подписчики, 3 Поиск, 4 TG-Каналы.
  final int kentySubTab;

  /// Scope альбомов: 0 В медиатеке, 1 Все на сайте.
  final int albumsScope;

  /// Scope артистов: 0 В медиатеке, 1 Все на сайте.
  final int artistsScope;

  const NavState({
    this.navIndex = 0,
    this.libraryFilter = 0,
    this.searchSource = 0,
    this.kentySubTab = 0,
    this.albumsScope = 0,
    this.artistsScope = 0,
  });

  static const NavState initial = NavState();
}

/// Хранилище навигационного состояния в `SharedPreferences`.
///
/// Запись — «выстрелил и забыл»: навигация не должна ждать диск,
/// поэтому ошибки записи только логируются.
class NavStateService {
  static const String _kNavIndex = 'auxbass_nav_index';
  static const String _kLibraryFilter = 'auxbass_library_filter';
  static const String _kSearchSource = 'auxbass_search_source';
  static const String _kKentySubTab = 'auxbass_kenty_subtab';
  static const String _kAlbumsScope = 'auxbass_albums_scope';
  static const String _kArtistsScope = 'auxbass_artists_scope';

  /// Границы допустимых значений — защита от «мусора» в prefs
  /// (например, после отката версии, где табов было меньше).
  static const int _navCount = 5;
  static const int _libraryFilterCount = 6;
  static const int _searchSourceCount = 2;
  static const int _kentySubTabCount = 5;
  static const int _scopeCount = 2;

  static int _clamp(int value, int count) {
    if (value < 0) return 0;
    if (value >= count) return count - 1;
    return value;
  }

  /// Читает сохранённое состояние. Любая ошибка → значения по умолчанию.
  static Future<NavState> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return NavState(
        navIndex: _clamp(prefs.getInt(_kNavIndex) ?? 0, _navCount),
        libraryFilter: _clamp(prefs.getInt(_kLibraryFilter) ?? 0, _libraryFilterCount),
        searchSource: _clamp(prefs.getInt(_kSearchSource) ?? 0, _searchSourceCount),
        kentySubTab: _clamp(prefs.getInt(_kKentySubTab) ?? 0, _kentySubTabCount),
        albumsScope: _clamp(prefs.getInt(_kAlbumsScope) ?? 0, _scopeCount),
        artistsScope: _clamp(prefs.getInt(_kArtistsScope) ?? 0, _scopeCount),
      );
    } catch (e) {
      debugPrint('[NavState] Не удалось прочитать состояние: $e');
      return NavState.initial;
    }
  }

  static Future<void> _putInt(String key, int value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(key, value);
    } catch (e) {
      debugPrint('[NavState] Не удалось сохранить $key: $e');
    }
  }

  static Future<void> saveNavIndex(int value) => _putInt(_kNavIndex, value);
  static Future<void> saveLibraryFilter(int value) => _putInt(_kLibraryFilter, value);
  static Future<void> saveSearchSource(int value) => _putInt(_kSearchSource, value);
  static Future<void> saveKentySubTab(int value) => _putInt(_kKentySubTab, value);
  static Future<void> saveAlbumsScope(int value) => _putInt(_kAlbumsScope, value);
  static Future<void> saveArtistsScope(int value) => _putInt(_kArtistsScope, value);

  /// Сбрасывает состояние (например, при выходе из аккаунта).
  static Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kNavIndex);
      await prefs.remove(_kLibraryFilter);
      await prefs.remove(_kSearchSource);
      await prefs.remove(_kKentySubTab);
      await prefs.remove(_kAlbumsScope);
      await prefs.remove(_kArtistsScope);
    } catch (e) {
      debugPrint('[NavState] Не удалось очистить состояние: $e');
    }
  }
}

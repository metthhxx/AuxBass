import 'dart:async';

/// Простой TTL-кеш для списочных ответов API.
///
/// Зачем: раньше каждый переход между вкладками («Главная» → «Библиотека» →
/// «Кенты») заново дёргал сервер за плейлистами, альбомами, артистами и
/// пользователями. На мобильной сети это давало заметные задержки и мигание
/// скелетонов, хотя данные меняются раз в несколько минут.
///
/// Что делает:
///  * хранит результат в памяти с временем жизни (TTL);
///  * склеивает одновременные одинаковые запросы (in-flight dedup), чтобы
///    два виджета не грузили один и тот же список дважды;
///  * умеет принудительно обновлять (`forceRefresh`) — для pull-to-refresh;
///  * умеет точечно сбрасывать ключ или группу ключей после мутаций
///    (создал плейлист → сбросил кеш плейлистов).
class ApiCache {
  ApiCache._();

  static final ApiCache instance = ApiCache._();

  final Map<String, _CacheEntry> _entries = <String, _CacheEntry>{};
  final Map<String, Future<dynamic>> _inFlight = <String, Future<dynamic>>{};

  /// Сколько живёт закешированное значение по умолчанию.
  static const Duration defaultTtl = Duration(minutes: 2);

  /// Получить значение из кеша или загрузить его.
  ///
  /// [key] — уникальный ключ (включая все параметры запроса).
  /// [ttl] — время жизни; по умолчанию [defaultTtl].
  /// [forceRefresh] — игнорировать закешированное значение.
  Future<T> get<T>(
    String key, {
    required Future<T> Function() loader,
    Duration ttl = defaultTtl,
    bool forceRefresh = false,
  }) {
    if (!forceRefresh) {
      final cached = _entries[key];
      if (cached != null && !cached.isExpired) {
        return Future<T>.value(cached.value as T);
      }
    }

    // Склейка одновременных запросов с одинаковым ключом.
    final pending = _inFlight[key];
    if (pending != null) return pending as Future<T>;

    final future = loader().then<T>((value) {
      _entries[key] = _CacheEntry(value, DateTime.now().add(ttl));
      return value;
    }).whenComplete(() {
      _inFlight.remove(key);
    });

    _inFlight[key] = future;
    return future;
  }

  /// Есть ли в кеше живое значение.
  bool has(String key) {
    final entry = _entries[key];
    return entry != null && !entry.isExpired;
  }

  /// Сбросить конкретный ключ.
  void invalidate(String key) {
    _entries.remove(key);
  }

  /// Сбросить все ключи, начинающиеся с [prefix].
  ///
  /// Например, `invalidatePrefix('playlists')` сбросит `playlists`,
  /// `playlists:user:12` и т.п.
  void invalidatePrefix(String prefix) {
    _entries.removeWhere((key, _) => key == prefix || key.startsWith('$prefix:'));
  }

  /// Полностью очистить кеш (например, при выходе из аккаунта).
  void clear() {
    _entries.clear();
    _inFlight.clear();
  }

  /// Количество живых записей — для диагностики/настроек.
  int get size => _entries.length;
}

class _CacheEntry {
  _CacheEntry(this.value, this.expiresAt);

  final Object? value;
  final DateTime expiresAt;

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

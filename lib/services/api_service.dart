import 'package:dio/dio.dart';
import '../models/album.dart';
import '../models/artist.dart';
import '../models/feed_drop.dart';
import '../models/global_user.dart';
import '../models/json_utils.dart';
import '../models/music_tag.dart';
import '../models/paged_albums.dart';
import '../models/paged_artists.dart';
import '../models/paged_tracks.dart';
import '../models/playlist.dart';
import '../models/social_user.dart';
import '../models/track.dart';
import 'api_cache.dart';
import 'api_exception.dart';
import 'auth_service.dart';

class ApiService {
  static const String baseUrl = 'https://aux.ganj4craft.ru/api';
  final AuthService _authService = AuthService();
  final ApiCache _cache = ApiCache.instance;
  late final Dio _dio;

  ApiService() {
    _dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 15),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
      ),
    );

    // Интерцептор для автоматической подстановки токена авторизации
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _authService.getToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          return handler.next(options);
        },
      ),
    );
  }

  /// Получение одной страницы библиотеки (макс 100 треков) с опциональным поиском
  Future<PagedTracks> getLibraryTracksPage({
    int page = 1,
    int perPage = 100,
    String? search,
    CancelToken? cancelToken,
  }) async {
    try {
      final params = <String, dynamic>{'page': page, 'per_page': perPage};
      final trimmed = search?.trim();
      if (trimmed != null && trimmed.isNotEmpty) {
        params['search'] = trimmed;
      }
      final response = await _dio.get(
        '/tracks',
        queryParameters: params,
        cancelToken: cancelToken,
      );
      final items = _parseTracks(response.data);
      final total = (response.data is Map && response.data['total'] != null)
          ? (response.data['total'] as num).toInt()
          : items.length;
      return PagedTracks(
        total: total,
        page: page,
        perPage: perPage,
        items: items,
      );
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить библиотеку.');
    }
  }

  /// Получение всех ID треков библиотеки для полного Shuffle или поиска
  Future<List<int>> getLibraryTrackIds({
    String? search,
    bool likedOnly = false,
    String sortBy = 'random',
  }) async {
    try {
      final params = <String, dynamic>{
        'sort_by': sortBy,
        'liked_only': likedOnly,
      };
      final trimmed = search?.trim();
      if (trimmed != null && trimmed.isNotEmpty) {
        params['search'] = trimmed;
      }
      final response = await _dio.get('/tracks/ids', queryParameters: params);
      return _parseIds(response.data);
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось получить список треков.');
    }
  }

  /// Получение всех ID треков исполнителя для полного Shuffle
  Future<List<int>> getArtistTrackIds(
    String artistName, {
    bool shuffle = true,
  }) async {
    try {
      final encoded = Uri.encodeComponent(artistName);
      final response = await _dio.get(
        '/artists/$encoded/ids',
        queryParameters: {'shuffle': shuffle},
      );
      return _parseIds(response.data);
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось получить треки исполнителя.');
    }
  }

  /// Получение всех ID треков библиотеки пользователя для полного Shuffle
  Future<List<int>> getUserLibraryTrackIds(
    int userId, {
    String sortBy = 'random',
  }) async {
    try {
      final response = await _dio.get(
        '/social/user/$userId/ids',
        queryParameters: {'sort_by': sortBy},
      );
      return _parseIds(response.data);
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось получить треки пользователя.');
    }
  }

  List<int> _parseIds(dynamic data) {
    final raw = (data is Map && data['ids'] is List)
        ? data['ids'] as List
        : (data is List ? data : const []);
    return raw
        .map((e) => e is num ? e.toInt() : int.tryParse(e.toString()))
        .whereType<int>()
        .toList();
  }

  /// Получение одной страницы любимых (лайкнутых) треков (макс 100).
  ///
  /// Нужен для ленивой подгрузки: главный экран больше не выкачивает
  /// сразу все страницы лайков, а берёт по одной при прокрутке.
  Future<PagedTracks> getLikedTracksPage({int page = 1, int perPage = 100}) async {
    try {
      final response = await _dio.get(
        '/tracks/liked',
        queryParameters: {'page': page, 'per_page': perPage},
      );
      final items = _parseTracks(response.data);
      for (final t in items) {
        t.isLiked = true;
      }
      final total = (response.data is Map && response.data['total'] != null)
          ? (response.data['total'] as num).toInt()
          : items.length;
      return PagedTracks(
        total: total,
        page: page,
        perPage: perPage,
        items: items,
      );
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить любимые треки.');
    }
  }

  /// Получение всех треков библиотеки пользователя (все страницы до total)
  Future<List<Track>> getAllLibraryTracks({
    void Function(List<Track> currentLoaded, int total)? onProgress,
  }) async {
    final firstPage = await getLibraryTracksPage(page: 1, perPage: 100);
    final allTracks = List<Track>.from(firstPage.items);
    final total = firstPage.total;

    onProgress?.call(List.unmodifiable(allTracks), total);

    final totalPages = (total / 100).ceil();
    if (totalPages > 1) {
      // Загружаем оставшиеся страницы пачками по 3 параллельно
      for (int p = 2; p <= totalPages; p += 3) {
        final chunk = <Future<PagedTracks>>[];
        for (int i = p; i < p + 3 && i <= totalPages; i++) {
          chunk.add(getLibraryTracksPage(page: i, perPage: 100));
        }
        final results = await Future.wait(chunk);
        for (final r in results) {
          allTracks.addAll(r.items);
        }
        onProgress?.call(List.unmodifiable(allTracks), total);
      }
    }
    return allTracks;
  }

  /// Получение всех любимых (лайкнутых) треков (все страницы)
  Future<List<Track>> getAllLikedTracks({
    void Function(List<Track> currentLoaded, int total)? onProgress,
  }) async {
    try {
      final firstRes = await _dio.get(
        '/tracks/liked',
        queryParameters: {'page': 1, 'per_page': 100},
      );
      final firstItems = _parseTracks(firstRes.data);
      for (final t in firstItems) {
        t.isLiked = true;
      }
      final all = List<Track>.from(firstItems);
      final total = (firstRes.data is Map && firstRes.data['total'] != null)
          ? (firstRes.data['total'] as num).toInt()
          : all.length;

      onProgress?.call(List.unmodifiable(all), total);

      final totalPages = (total / 100).ceil();
      if (totalPages > 1) {
        for (int p = 2; p <= totalPages; p += 3) {
          final chunk = <Future<Response>>[];
          for (int i = p; i < p + 3 && i <= totalPages; i++) {
            chunk.add(_dio.get('/tracks/liked', queryParameters: {'page': i, 'per_page': 100}));
          }
          final responses = await Future.wait(chunk);
          for (final res in responses) {
            final items = _parseTracks(res.data);
            for (final t in items) {
              t.isLiked = true;
            }
            all.addAll(items);
          }
          onProgress?.call(List.unmodifiable(all), total);
        }
      }
      return all;
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить любимые треки.');
    }
  }

  /// Получение истории прослушиваний.
  ///
  /// Сервер принимает `limit` до 200 — раньше клиент молча обрезал историю
  /// на 100 записях, и «старые» прослушивания просто исчезали.
  Future<List<Track>> getHistoryTracks({int limit = 200, bool forceRefresh = false}) {
    final safeLimit = limit.clamp(1, 200);
    return _cache.get<List<Track>>(
      'history:$safeLimit',
      forceRefresh: forceRefresh,
      loader: () async {
        try {
          final response = await _dio.get(
            '/tracks/history',
            queryParameters: {'limit': safeLimit},
          );
          return _parseTracks(response.data);
        } catch (e) {
          throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить историю.');
        }
      },
    );
  }

  /// Получение страницы глобального каталога треков (с метаданными total, page, perPage)
  Future<PagedTracks> getGlobalTracksPage({
    int page = 1,
    int perPage = 100,
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.get(
        '/tracks/global',
        queryParameters: {'page': page, 'per_page': perPage},
        cancelToken: cancelToken,
      );
      final items = _parseTracks(response.data);
      final total = (response.data is Map && response.data['total'] != null)
          ? (response.data['total'] as num).toInt()
          : items.length;
      return PagedTracks(
        total: total,
        page: page,
        perPage: perPage,
        items: items,
      );
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить глобальные треки.');
    }
  }

  /// Получение глобального чарта / популярных треков AuxBass
  Future<List<Track>> getGlobalTracks({int page = 1, int perPage = 100}) async {
    final paged = await getGlobalTracksPage(page: page, perPage: perPage);
    return paged.items;
  }

  /// Полнотекстовый поиск по всей базе треков на сервере (все 4800+ треков)
  Future<PagedTracks> searchGlobalTracks(
    String query, {
    int page = 1,
    int perPage = 100,
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.get(
        '/tracks/global',
        queryParameters: {'search': query.trim(), 'page': page, 'per_page': perPage},
        cancelToken: cancelToken,
      );
      final items = _parseTracks(response.data);
      final total = (response.data is Map && response.data['total'] != null)
          ? (response.data['total'] as num).toInt()
          : items.length;
      return PagedTracks(
        total: total,
        page: page,
        perPage: perPage,
        items: items,
      );
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Ошибка поиска по сайту.');
    }
  }

  /// Шафл по всем трекам на сайте (случайная выборка из всей базы 4800+ треков сервера)
  Future<List<Track>> getRandomGlobalShuffle({int count = 100}) async {
    try {
      // 1. Узнаем точное общее количество треков
      final firstRes = await _dio.get('/tracks/global', queryParameters: {'page': 1, 'per_page': 100});
      final total = (firstRes.data is Map && firstRes.data['total'] != null)
          ? (firstRes.data['total'] as num).toInt()
          : 4800;
      final maxPage = (total / 100).ceil();

      // 2. Выбираем 3 случайные страницы из всей базы
      final now = DateTime.now().millisecondsSinceEpoch;
      final pages = <int>{};
      for (int i = 0; pages.length < 3 && i < 10; i++) {
        final p = 1 + ((now ~/ (i + 1) + i * 37) % maxPage);
        pages.add(p);
      }

      final futures = pages.map((p) => getGlobalTracks(page: p, perPage: 100));
      final results = await Future.wait(futures);

      final combined = <Track>[];
      for (final r in results) {
        combined.addAll(r);
      }
      combined.shuffle();
      return combined.take(count).toList();
    } catch (_) {
      final fallback = await getGlobalTracks(page: 1, perPage: 100);
      fallback.shuffle();
      return fallback;
    }
  }

  /// Получение списка плейлистов пользователя.
  ///
  /// Результат кешируется на [ApiCache.defaultTtl]: переключение вкладок
  /// больше не дёргает сервер за одним и тем же списком.
  Future<List<Playlist>> getPlaylists({bool forceRefresh = false}) {
    return _cache.get<List<Playlist>>(
      'playlists',
      forceRefresh: forceRefresh,
      loader: () async {
        try {
          final response = await _dio.get('/playlists');
          if (response.data is List) {
            return (response.data as List)
                .map((p) => Playlist.fromJson(p as Map<String, dynamic>))
                .toList();
          }
          if (response.data is Map && response.data['items'] is List) {
            return (response.data['items'] as List)
                .map((p) => Playlist.fromJson(p as Map<String, dynamic>))
                .toList();
          }
          return <Playlist>[];
        } catch (e) {
          throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить плейлисты.');
        }
      },
    );
  }

  /// Получение треков конкретного плейлиста (с TTL-кешем).
  Future<List<Track>> getPlaylistTracks(int playlistId, {bool forceRefresh = false}) {
    return _cache.get<List<Track>>(
      'playlist_tracks:$playlistId',
      forceRefresh: forceRefresh,
      loader: () async {
        try {
          final response = await _dio.get('/playlists/$playlistId');
          return _parseTracks(response.data);
        } catch (e) {
          throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить треки плейлиста.');
        }
      },
    );
  }

  /// Создание нового плейлиста
  Future<Playlist> createPlaylist(String name) async {
    try {
      final response = await _dio.post('/playlists', data: {'name': name});
      _cache.invalidatePrefix('playlists');
      return Playlist.fromJson(response.data);
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось создать плейлист.');
    }
  }

  /// Переименование плейлиста
  Future<Playlist> updatePlaylist(int playlistId, String name) async {
    try {
      final response = await _dio.put('/playlists/$playlistId', data: {'name': name});
      _cache.invalidatePrefix('playlists');
      _cache.invalidate('playlist_tracks:$playlistId');
      return Playlist.fromJson(response.data);
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось обновить плейлист.');
    }
  }

  /// Удаление плейлиста
  Future<bool> deletePlaylist(int playlistId) async {
    try {
      await _dio.delete('/playlists/$playlistId');
      _cache.invalidatePrefix('playlists');
      _cache.invalidate('playlist_tracks:$playlistId');
      return true;
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось удалить плейлист.');
    }
  }

  /// Добавление трека в плейлист
  Future<bool> addTrackToPlaylist(int playlistId, int trackId) async {
    try {
      await _dio.post('/playlists/$playlistId/tracks', data: {'track_id': trackId});
      _cache.invalidatePrefix('playlists');
      _cache.invalidate('playlist_tracks:$playlistId');
      return true;
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось добавить трек в плейлист.');
    }
  }

  /// Удаление трека из плейлиста
  Future<bool> removeTrackFromPlaylist(int playlistId, int trackId) async {
    try {
      await _dio.delete('/playlists/$playlistId/tracks/$trackId');
      _cache.invalidatePrefix('playlists');
      _cache.invalidate('playlist_tracks:$playlistId');
      return true;
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось убрать трек из плейлиста.');
    }
  }

  /// Сохранение нового порядка треков в плейлисте
  Future<bool> reorderPlaylistTracks(int playlistId, List<int> trackIds) async {
    try {
      await _dio.put('/playlists/$playlistId/reorder', data: {'track_ids': trackIds});
      _cache.invalidate('playlist_tracks:$playlistId');
      return true;
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось изменить порядок треков.');
    }
  }

  /// Получение списка пользователей / авторов с сайта.
  ///
  /// Сервер отдаёт максимум 100 — поднимаем дефолт с 50 до потолка,
  /// чтобы в «Кентах» не пропадала половина авторов.
  Future<List<GlobalUser>> getGlobalUsers({int limit = 100, bool forceRefresh = false}) {
    final safeLimit = limit.clamp(1, 100);
    return _cache.get<List<GlobalUser>>(
      'global_users:$safeLimit',
      forceRefresh: forceRefresh,
      loader: () async {
        try {
          final response = await _dio.get(
            '/tracks/global/users',
            queryParameters: {'limit': safeLimit},
          );
          if (response.data is List) {
            return (response.data as List)
                .map((u) => GlobalUser.fromJson(u as Map<String, dynamic>))
                .toList();
          }
          return <GlobalUser>[];
        } catch (e) {
          throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить пользователей.');
        }
      },
    );
  }

  /// Получение треков, загруженных конкретным пользователем.
  ///
  /// Сервер принимает `limit` до 200 — профиль автора больше не обрезается
  /// на сотне треков.
  Future<List<Track>> getUserTracks(int userId, {int limit = 200}) async {
    try {
      final response = await _dio.get(
        '/tracks/global/users/$userId/tracks',
        queryParameters: {'limit': limit.clamp(1, 200)},
      );
      return _parseTracks(response.data);
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить треки пользователя.');
    }
  }

  /// Статус подключения SoundCloud
  Future<Map<String, dynamic>?> getSoundCloudAccount() async {
    try {
      final response = await _dio.get('/ingestion/account/soundcloud');
      return response.data as Map<String, dynamic>?;
    } catch (_) {
      return null;
    }
  }

  /// Подключение / синхронизация профиля SoundCloud
  Future<void> connectSoundCloud(String profileUrlOrUsername) async {
    try {
      await _dio.post(
        '/ingestion/account/soundcloud/connect',
        data: {'url': profileUrlOrUsername.trim()},
      );
    } catch (e) {
      // Пробуем альтернативное поле username
      try {
        await _dio.post(
          '/ingestion/account/soundcloud/connect',
          data: {'username': profileUrlOrUsername.trim()},
        );
      } on DioException catch (de) {
        if (de.response?.data is Map && de.response?.data['detail'] != null) {
          throw Exception(de.response?.data['detail'].toString());
        }
        throw Exception('Не удалось подключить SoundCloud: ${de.message}');
      }
    }
  }

  /// Получение ссылки на аудиопоток трека
  Future<String> getStreamUrl(int trackId) async {
    try {
      final response = await _dio.get('/player/stream/$trackId');
      final relativeUrl = response.data['url'] as String;
      if (relativeUrl.startsWith('http')) {
        return relativeUrl;
      }
      return 'https://aux.ganj4craft.ru$relativeUrl';
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось получить поток аудио.');
    }
  }

  /// Фиксация прослушивания (скробблинг)
  Future<void> recordPlay(int trackId) async {
    try {
      await _dio.post('/player/play/$trackId');
    } catch (_) {}
  }

  /// Отправить трек пользователю в личку через Telegram-бота
  Future<void> sendTrackToTelegram(int trackId) async {
    try {
      await _dio.post('/player/download/$trackId');
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось отправить трек в Telegram.');
    }
  }

  /// Поставить или убрать лайк с трека
  Future<bool> toggleLike(int trackId, bool currentlyLiked) async {
    try {
      if (currentlyLiked) {
        await _dio.delete('/tracks/$trackId/like');
        return false;
      } else {
        await _dio.post('/tracks/$trackId/like');
        return true;
      }
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось обновить статус лайка.');
    }
  }

  /// Поставить дизлайк (трек исключается из рекомендаций и автоочереди).
  Future<void> dislikeTrack(int trackId) async {
    try {
      await _dio.post('/tracks/$trackId/dislike');
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось поставить дизлайк.');
    }
  }

  /// Убрать трек из своей медиатеки (и из канала-зеркала).
  Future<bool> removeTrackFromLibrary(int trackId) async {
    try {
      await _dio.delete('/tracks/$trackId/remove-from-library');
      _cache.invalidatePrefix('albums');
      _cache.invalidatePrefix('artists');
      _cache.invalidatePrefix('library');
      _cache.invalidatePrefix('liked');
      return true;
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось убрать трек из медиатеки.');
    }
  }

  /// Получить один трек по id (для deep links и восстановления).
  Future<Track> getTrack(int trackId) async {
    try {
      final response = await _dio.get('/tracks/$trackId');
      final data = response.data;
      if (data is Map<String, dynamic>) {
        return Track.fromJson(data);
      }
      throw const ApiException(
        ApiErrorKind.unknown,
        'Некорректный ответ сервера для трека.',
      );
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить трек.');
    }
  }

  /// Обновить метаданные трека (название / исполнитель / альбом / жанр).
  Future<Track> updateTrack(
    int trackId, {
    String? title,
    String? artist,
    String? album,
    String? genre,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (title != null) body['title'] = title;
      if (artist != null) body['artist'] = artist;
      if (album != null) body['album'] = album;
      if (genre != null) body['genre'] = genre;
      final response = await _dio.put('/tracks/$trackId', data: body);
      final data = response.data;
      if (data is Map<String, dynamic>) {
        _cache.invalidatePrefix('albums');
        _cache.invalidatePrefix('artists');
        return Track.fromJson(data);
      }
      throw const ApiException(
        ApiErrorKind.unknown,
        'Некорректный ответ сервера при обновлении трека.',
      );
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось обновить трек.');
    }
  }

  /// Найти (или создать) альбом для трека — для перехода «К альбому».
  Future<int?> resolveAlbumIdForTrack(int trackId) async {
    try {
      final response = await _dio.get(
        '/albums/resolve',
        queryParameters: {'track_id': trackId},
      );
      final data = response.data;
      if (data is Map && data['album_id'] != null) {
        return (data['album_id'] as num).toInt();
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Получить плейлист по id (для deep links).
  Future<Playlist> getPlaylist(int playlistId) async {
    try {
      final response = await _dio.get('/playlists/$playlistId');
      final data = response.data;
      if (data is Map<String, dynamic>) {
        return Playlist.fromJson(data);
      }
      throw const ApiException(
        ApiErrorKind.unknown,
        'Некорректный ответ сервера для плейлиста.',
      );
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить плейлист.');
    }
  }

  /// Сбросить весь кеш списков (выход из аккаунта, ручное обновление).
  void clearCache() => _cache.clear();

  List<Track> _parseTracks(dynamic data) {
    if (data is Map && data.containsKey('items') && data['items'] is List) {
      return (data['items'] as List)
          .map((item) => Track.fromJson(item as Map<String, dynamic>))
          .toList();
    }
    if (data is Map && data.containsKey('tracks') && data['tracks'] is List) {
      return (data['tracks'] as List)
          .map((item) => Track.fromJson(item as Map<String, dynamic>))
          .toList();
    }
    if (data is List) {
      return data
          .map((item) => Track.fromJson(item as Map<String, dynamic>))
          .toList();
    }
    return [];
  }

  // ==========================================
  // 1. СОЦИАЛЬНЫЙ ФУНКЦИОНАЛ («КЕНТЫ»)
  // ==========================================

  /// Получение ленты активности (updates от кентов)
  Future<List<FeedDrop>> getSocialFeed({String scope = 'following', int page = 1, int perPage = 30}) async {
    try {
      final response = await _dio.get(
        '/social/feed',
        queryParameters: {'scope': scope, 'page': page, 'per_page': perPage},
      );
      final data = response.data;
      final items = (data is Map && data['items'] is List)
          ? data['items'] as List
          : (data is List ? data : []);
      return items.map((i) => FeedDrop.fromJson(i as Map<String, dynamic>)).toList();
    } catch (e) {
      // Если подписок еще нет и following пуст, пробуем загрузить глобальную ленту
      if (scope == 'following') {
        try {
          return await getSocialFeed(scope: 'global', page: page, perPage: perPage);
        } catch (_) {
          // Глобальная лента тоже недоступна — сообщаем наверх.
        }
      }
      throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить ленту.');
    }
  }

  /// Список пользователей, на которых подписан текущий аккаунт
  Future<List<SocialUser>> getFollowing() async {
    try {
      final response = await _dio.get('/social/following');
      final data = response.data;
      final list = (data is Map && data['items'] is List)
          ? data['items'] as List
          : (data is List ? data : []);
      return list.map((u) => SocialUser.fromJson(u as Map<String, dynamic>)).toList();
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить подписки.');
    }
  }

  /// Список подписчиков текущего аккаунта
  Future<List<SocialUser>> getFollowers() async {
    try {
      final response = await _dio.get('/social/followers');
      final data = response.data;
      final list = (data is Map && data['items'] is List)
          ? data['items'] as List
          : (data is List ? data : []);
      return list.map((u) => SocialUser.fromJson(u as Map<String, dynamic>)).toList();
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить подписчиков.');
    }
  }

  /// Поиск кентов/пользователей по нику или имени
  Future<List<SocialUser>> searchSocialUsers(String query, {int page = 1, int perPage = 30}) async {
    try {
      final response = await _dio.get(
        '/social/search',
        queryParameters: {'q': query.trim(), 'page': page, 'per_page': perPage},
      );
      final data = response.data;
      final list = (data is Map && data['items'] is List)
          ? data['items'] as List
          : (data is List ? data : []);
      return list.map((u) => SocialUser.fromJson(u as Map<String, dynamic>)).toList();
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось выполнить поиск пользователей.');
    }
  }

  /// Подписаться на пользователя
  Future<bool> followUser(int userId) async {
    try {
      await _dio.post('/social/follow', data: {'user_id': userId});
      return true;
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось подписаться.');
    }
  }

  /// Отписаться от пользователя
  Future<bool> unfollowUser(int userId) async {
    try {
      await _dio.post('/social/unfollow', data: {'user_id': userId});
      return true;
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось отписаться.');
    }
  }

  /// Получить подробный профиль пользователя
  Future<SocialUser> getUserProfile(int userId) async {
    try {
      final response = await _dio.get('/social/user/$userId');
      final data = response.data is Map ? response.data as Map<String, dynamic> : <String, dynamic>{};
      return SocialUser.fromJson(data);
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить профиль пользователя.');
    }
  }

  /// Страница медиатеки конкретного пользователя с метаданными пагинации
  Future<PagedTracks> getUserLibraryPage(
    int userId, {
    int page = 1,
    int perPage = 100,
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.get(
        '/social/user/$userId/library',
        queryParameters: {'page': page, 'per_page': perPage},
        cancelToken: cancelToken,
      );
      final items = _parseTracks(response.data);
      final total = (response.data is Map && response.data['total'] != null)
          ? (response.data['total'] as num).toInt()
          : items.length;
      return PagedTracks(
        total: total,
        page: page,
        perPage: perPage,
        items: items,
      );
    } catch (_) {
      final items = await getUserTracks(userId, limit: perPage);
      return PagedTracks(
        total: items.length,
        page: page,
        perPage: perPage,
        items: items,
      );
    }
  }

  /// Медиатека треков конкретного пользователя
  Future<List<Track>> getUserLibrary(int userId, {int page = 1, int perPage = 100}) async {
    final paged = await getUserLibraryPage(userId, page: page, perPage: perPage);
    return paged.items;
  }

  /// Альбомы конкретного пользователя
  Future<List<Album>> getUserAlbums(int userId) async {
    try {
      final response = await _dio.get('/social/user/$userId/albums');
      final data = response.data;
      final list = (data is Map && data['items'] is List)
          ? data['items'] as List
          : (data is List ? data : []);
      return list.map((a) => Album.fromJson(a as Map<String, dynamic>)).toList();
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить альбомы пользователя.');
    }
  }

  /// Плейлисты конкретного пользователя
  Future<List<Playlist>> getUserPlaylists(int userId) async {
    try {
      final response = await _dio.get('/playlists/user/$userId');
      final data = response.data;
      final list = (data is Map && data['items'] is List)
          ? data['items'] as List
          : (data is List ? data : []);
      return list.map((p) => Playlist.fromJson(p as Map<String, dynamic>)).toList();
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить плейлисты пользователя.');
    }
  }

  // ==========================================
  // 2. АЛЬБОМЫ И АРТИСТЫ (КАТАЛОГ)
  // ==========================================

  /// Список альбомов (scope: 'library' или 'global') с TTL-кешем.
  Future<List<Album>> getAlbums({String scope = 'library', bool forceRefresh = false}) {
    return _cache.get<List<Album>>(
      'albums:$scope',
      forceRefresh: forceRefresh,
      loader: () => _fetchAlbums(scope),
    );
  }

  Future<List<Album>> _fetchAlbums(String scope) async {
    try {
      final paged = await getAlbumsPage(scope: scope, limit: 100, offset: 0);
      if (paged.items.isEmpty && scope == 'library') {
        final fallback = await getAlbumsPage(scope: 'global', limit: 100, offset: 0);
        return fallback.items;
      }
      return paged.items;
    } catch (e) {
      if (scope == 'library') {
        try {
          final fallback = await getAlbumsPage(scope: 'global', limit: 100, offset: 0);
          return fallback.items;
        } catch (_) {}
      }
      throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить альбомы.');
    }
  }

  /// Страница альбомов с пагинацией и серверным поиском
  Future<PagedAlbums> getAlbumsPage({
    String scope = 'library',
    int limit = 50,
    int offset = 0,
    String? search,
    CancelToken? cancelToken,
  }) async {
    final safeLimit = limit.clamp(1, 100);
    final path = scope == 'global' ? '/albums/global' : '/albums';
    final params = <String, dynamic>{'limit': safeLimit, 'offset': offset};
    final trimmed = search?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      params['search'] = trimmed;
    }
    try {
      final response = await _dio.get(
        path,
        queryParameters: params,
        cancelToken: cancelToken,
      );
      final data = response.data;
      final list = (data is Map && data['items'] is List)
          ? data['items'] as List
          : (data is List ? data : []);
      final total = (data is Map && data['total'] != null)
          ? (data['total'] as num).toInt()
          : list.length;
      return PagedAlbums(
        total: total,
        offset: offset,
        limit: safeLimit,
        items: list.map((a) => Album.fromJson(a as Map<String, dynamic>)).toList(),
      );
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить альбомы.');
    }
  }

  /// Детали альбома со списком всех треков
  Future<Album> getAlbumDetails(dynamic albumId, {String scope = 'library'}) async {
    try {
      Response response;
      try {
        response = await _dio.get('/albums/$albumId', queryParameters: {'scope': scope});
      } on DioException catch (de) {
        if (de.response?.statusCode == 404 && scope == 'library') {
          response = await _dio.get('/albums/$albumId', queryParameters: {'scope': 'global'});
        } else {
          rethrow;
        }
      }
      final data = response.data is Map ? response.data as Map<String, dynamic> : <String, dynamic>{};
      return Album.fromJson(data);
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить альбом.');
    }
  }

  /// Максимальный `limit`, который принимает сервер для списка артистов.
  /// У своей медиатеки лимит выше (500), у глобального каталога — 100.
  static int _artistLimitCap(String scope) => scope == 'global' ? 100 : 500;

  /// Список артистов (scope: 'library' или 'global').
  ///
  /// [limit] и [offset] позволяют листать каталог постранично вместо
  /// жёсткого обрезания на 150 записях.
  Future<List<Artist>> getArtists({
    String scope = 'library',
    int limit = 150,
    int offset = 0,
    bool forceRefresh = false,
  }) {
    final safeLimit = limit.clamp(1, _artistLimitCap(scope));
    return _cache.get<List<Artist>>(
      'artists:$scope:$safeLimit:$offset',
      forceRefresh: forceRefresh,
      loader: () => _fetchArtists(scope, safeLimit, offset),
    );
  }

  Future<List<Artist>> _fetchArtists(String scope, int safeLimit, int offset) async {
    final path = scope == 'global' ? '/artists/global' : '/artists';
    try {
      final response = await _dio.get(
        path,
        queryParameters: {'limit': safeLimit, 'offset': offset},
      );
      final data = response.data;
      final list = (data is Map && data['items'] is List)
          ? data['items'] as List
          : (data is List ? data : []);
      if (list.isEmpty && scope == 'library' && offset == 0) {
        return await _fetchArtists('global', safeLimit, 0);
      }
      return list.map((a) => Artist.fromJson(a as Map<String, dynamic>)).toList();
    } catch (e) {
      if (scope == 'library' && offset == 0) {
        try {
          return await _fetchArtists('global', safeLimit, 0);
        } catch (_) {}
      }
      throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить исполнителей.');
    }
  }

  /// Страница артистов вместе с общим количеством и серверным поиском
  Future<PagedArtists> getArtistsPage({
    String scope = 'library',
    int limit = 50,
    int offset = 0,
    String? search,
    CancelToken? cancelToken,
  }) async {
    final safeLimit = limit.clamp(1, _artistLimitCap(scope));
    final path = scope == 'global' ? '/artists/global' : '/artists';
    final params = <String, dynamic>{'limit': safeLimit, 'offset': offset};
    final trimmed = search?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      params['search'] = trimmed;
    }
    try {
      final response = await _dio.get(
        path,
        queryParameters: params,
        cancelToken: cancelToken,
      );
      final data = response.data;
      final list = (data is Map && data['items'] is List)
          ? data['items'] as List
          : (data is List ? data : []);
      final total = (data is Map && data['total'] != null)
          ? (data['total'] as num).toInt()
          : list.length;
      return PagedArtists(
        total: total,
        offset: offset,
        limit: safeLimit,
        items: list
            .map((a) => Artist.fromJson(a as Map<String, dynamic>))
            .toList(),
      );
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить исполнителей.');
    }
  }

  /// Информация об исполнителе (инфо, дискография/альбомы)
  Future<Artist> getArtistInfo(String artistName, {String scope = 'library'}) async {
    try {
      Response response;
      final encoded = Uri.encodeComponent(artistName);
      try {
        response = await _dio.get('/artists/$encoded/info', queryParameters: {'scope': scope});
      } on DioException catch (de) {
        if (de.response?.statusCode == 404 && scope == 'library') {
          response = await _dio.get('/artists/$encoded/info', queryParameters: {'scope': 'global'});
        } else {
          rethrow;
        }
      }
      final data = response.data is Map ? response.data as Map<String, dynamic> : <String, dynamic>{};
      return Artist.fromJson(data);
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить данные исполнителя.');
    }
  }

  /// Треки конкретного артиста.
  ///
  /// [offset] позволяет догружать треки порциями: сервер отдаёт не больше
  /// 100 записей за раз, а у плодовитых исполнителей их сотни.
  Future<List<Track>> getArtistTracks(
    String artistName, {
    String scope = 'library',
    int limit = 100,
    int offset = 0,
  }) async {
    final paged = await getArtistTracksPage(
      artistName,
      scope: scope,
      limit: limit,
      offset: offset,
    );
    return paged.items;
  }

  /// Страница треков артиста с общим количеством — для ленивой подгрузки.
  Future<PagedTracks> getArtistTracksPage(
    String artistName, {
    String scope = 'library',
    int limit = 100,
    int offset = 0,
    CancelToken? cancelToken,
  }) async {
    final safeLimit = limit.clamp(1, 100);
    try {
      final encoded = Uri.encodeComponent(artistName);
      final response = await _dio.get(
        '/artists/$encoded/tracks',
        queryParameters: {'scope': scope, 'limit': safeLimit, 'offset': offset},
        cancelToken: cancelToken,
      );
      final items = _parseTracks(response.data);
      final total = (response.data is Map && response.data['total'] != null)
          ? (response.data['total'] as num).toInt()
          : items.length;
      return PagedTracks(
        total: total,
        page: (offset ~/ safeLimit) + 1,
        perPage: safeLimit,
        items: items,
      );
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось загрузить треки исполнителя.');
    }
  }

  /// Добавить трек в свою медиатеку
  Future<bool> addTrackToLibrary(int trackId) async {
    try {
      await _dio.post('/tracks/$trackId/add-to-library');
      // Медиатека изменилась — сбрасываем кеш альбомов и исполнителей.
      _cache.invalidatePrefix('albums');
      _cache.invalidatePrefix('artists');
      return true;
    } catch (e) {
      throw ApiException.from(e, fallbackMessage: 'Не удалось добавить трек в медиатеку.');
    }
  }

  // ==========================================
  // 7. ЖАНРЫ, ТЕГИ И РЕКОМЕНДАЦИИ
  // ==========================================

  /// Получить популярные теги
  Future<List<MusicTag>> getTags({String scope = 'global', int limit = 40}) async {
    try {
      final response = await _dio.get('/tracks/tags', queryParameters: {'scope': scope, 'limit': limit});
      final data = response.data;
      final list = (data is Map && data['items'] is List)
          ? data['items'] as List
          : (data is List ? data : []);
      if (list.isEmpty && scope == 'library') {
        return await getTags(scope: 'global', limit: limit);
      }
      final tags = list.map((t) => MusicTag.fromJson(t)).toList();
      return tags.isNotEmpty ? tags : _defaultTags;
    } catch (_) {
      return _defaultTags;
    }
  }

  /// Получить список жанров (D9: раньше метод был мёртвым кодом).
  ///
  /// Бэкенд отдаёт массив объектов `{name, track_count, cover_url}`, а не
  /// строк — прежняя реализация делала `e.toString()` и превращала жанры
  /// в `"{name: phonk, ...}"`. Теперь корректно достаём `name` и
  /// поддерживаем оба формата (объекты и голые строки).
  Future<List<String>> getGenres({String scope = 'global'}) async {
    try {
      final response = await _dio.get('/tracks/genres', queryParameters: {'scope': scope});
      final data = response.data;
      final list = (data is Map && data['genres'] is List)
          ? data['genres'] as List
          : (data is List ? data : <dynamic>[]);
      final genres = <String>[];
      for (final item in list) {
        final name = item is Map
            ? asStringOrNull(item['name'] ?? item['genre'])
            : asStringOrNull(item);
        if (name != null && !genres.contains(name)) genres.add(name);
      }
      return genres;
    } catch (_) {
      return [];
    }
  }

  /// Популярные треки на AuxBass (топ)
  Future<List<Track>> getGlobalPopular({int limit = 20}) async {
    try {
      final response = await _dio.get('/tracks/global/popular', queryParameters: {'limit': limit});
      return _parseTracks(response.data);
    } catch (_) {
      return [];
    }
  }

  /// Получение текста песни (Lyrics)
  Future<Map<String, dynamic>?> getTrackLyrics(int trackId) async {
    try {
      final response = await _dio.get('/tracks/$trackId/lyrics');
      if (response.data is Map<String, dynamic>) {
        return response.data as Map<String, dynamic>;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Новые поступления треков на AuxBass (свежие добавления)
  Future<List<Track>> getGlobalRecent({int limit = 20}) async {
    try {
      final response = await _dio.get('/tracks/global/recent', queryParameters: {'limit': limit});
      return _parseTracks(response.data);
    } catch (_) {
      return [];
    }
  }

  static final List<MusicTag> _defaultTags = [
    MusicTag(name: 'phonk'),
    MusicTag(name: 'lo-fi'),
    MusicTag(name: 'dnb'),
    MusicTag(name: 'rock'),
    MusicTag(name: 'hiphop'),
    MusicTag(name: 'ambient'),
    MusicTag(name: 'synthwave'),
    MusicTag(name: 'chill'),
    MusicTag(name: 'nightdrive'),
    MusicTag(name: 'electronic'),
    MusicTag(name: 'indie'),
    MusicTag(name: 'workout'),
  ];
}

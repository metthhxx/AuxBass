import 'dart:async';
import 'dart:math';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import '../models/track.dart';
import 'api_service.dart';
import 'audio_cache_service.dart';
import 'playback_state_service.dart';
import 'player_settings_service.dart';

/// Глобальный обработчик воспроизведения аудио с поддержкой системных уведомлений
class AudioPlayerHandler extends BaseAudioHandler with SeekHandler {
  final AudioPlayer _player = AudioPlayer();
  final ApiService _apiService = ApiService();
  final AudioCacheService _cacheService = AudioCacheService();

  List<Track> _queue = [];
  int _currentIndex = -1;
  bool _isShuffle = false;
  LoopMode _loopMode = LoopMode.off;
  int _sessionCounter = 0;
  int _lastPreloadedTrackId = -1;
  /// Трек, для которого прелоад уже оценён. Не даёт пересчитывать
  /// следующий трек и дёргать файловую систему на каждом тике позиции (A12).
  int _preloadEvaluatedForTrackId = -1;
  /// Исходный порядок очереди до включения shuffle — для восстановления (A4).
  List<Track>? _originalQueue;
  List<int> _lazyIds = [];
  int _lazyIndex = -1;
  final Map<int, Track> _lazyTrackCache = {};
  final Random _random = Random();
  /// Счётчик подряд идущих сбоев загрузки/воспроизведения.
  /// Нужен, чтобы не уйти в бесконечный цикл переключения битых треков.
  int _consecutiveFailures = 0;

  final ValueNotifier<Track?> currentTrackNotifier = ValueNotifier<Track?>(null);
  final ValueNotifier<List<Track>> queueNotifier = ValueNotifier<List<Track>>([]);

  AudioPlayer get player => _player;
  AudioCacheService get cacheService => _cacheService;
  Track? get currentTrack => _currentIndex >= 0 && _currentIndex < _queue.length ? _queue[_currentIndex] : null;
  List<Track> get queueList => _queue;
  int get currentIndex => _currentIndex;
  bool get isShuffle => _isShuffle;
  bool get isLazyShuffle => _lazyIds.isNotEmpty;
  LoopMode get loopMode => _loopMode;

  AudioPlayerHandler() {
    _cacheService.init();
    _initAudioSession();
    _listenToPlayerEvents();
    _restorePlaybackSession();
  }

  /// Восстанавливает очередь/трек/позицию после перезапуска приложения.
  ///
  /// Воспроизведение НЕ стартует автоматически: пользователь мог закрыть
  /// приложение намеренно. Восстанавливаем только состояние очереди и
  /// позицию, чтобы мини-плеер и «Сейчас играет» были готовы к нажатию Play.
  Future<void> _restorePlaybackSession() async {
    final snapshot = await PlaybackStateService.load();
    if (snapshot == null || snapshot.isEmpty) return;
    if (_queue.isNotEmpty) return; // пользователь уже что-то включил

    _queue = List.from(snapshot.queue);
    _currentIndex = snapshot.index;
    _isShuffle = snapshot.shuffle;
    _loopMode = snapshot.loopMode;
    _originalQueue = null;
    queueNotifier.value = List.unmodifiable(_queue);

    final track = currentTrack;
    if (track == null) return;
    currentTrackNotifier.value = track;
    mediaItem.add(
      MediaItem(
        id: track.id.toString(),
        album: track.albumName ?? 'AuxBass',
        title: track.title,
        artist: track.artist,
        duration: Duration(seconds: track.duration),
        artUri: track.fullCoverUrl != null ? Uri.parse(track.fullCoverUrl!) : null,
      ),
    );
    _broadcastState();

    // Позицию применяем после того, как источник будет загружен.
    // Если трек в кэше — грузим сразу, иначе откладываем до первого play().
    _pendingRestorePosition = snapshot.position;
    final cachedFile = _cacheService.getCachedFile(track.id, version: track.telegramFileId);
    if (cachedFile != null) {
      try {
        await _player.setFilePath(cachedFile.path);
        await _applyPendingRestorePosition();
      } catch (e) {
        debugPrint('[AudioPlayerHandler] Не удалось восстановить позицию: $e');
      }
    }
  }

  /// Позиция, которую нужно применить после загрузки источника.
  Duration? _pendingRestorePosition;

  Future<void> _applyPendingRestorePosition() async {
    final pos = _pendingRestorePosition;
    if (pos == null) return;
    _pendingRestorePosition = null;
    if (pos <= Duration.zero) return;
    try {
      await _player.seek(pos);
    } catch (_) {}
  }

  /// Сохраняет текущую сессию в prefs (очередь, индекс, режимы).
  void _persistSession({Duration? position}) {
    PlaybackStateService.save(
      queue: _queue,
      index: _currentIndex,
      position: position,
      shuffle: _isShuffle,
      loopMode: _loopMode,
    );
  }

  Future<void> _initAudioSession() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());

    // Восстанавливаем сохранённую пользователем громкость
    try {
      await _player.setVolume(PlayerSettingsService.volumeNotifier.value);
    } catch (_) {}

    // Выдернули наушники / отключилось Bluetooth-устройство — ставим на паузу,
    // иначе звук продолжает играть из динамика телефона.
    session.becomingNoisyEventStream.listen((_) {
      debugPrint('[AudioPlayerHandler] becomingNoisy — пауза');
      pause();
    });

    // Обработка прерываний (звонки, другие приложения)
    session.interruptionEventStream.listen((event) {
      if (event.begin) {
        switch (event.type) {
          case AudioInterruptionType.duck:
            _player.setVolume(0.5);
            break;
          case AudioInterruptionType.pause:
          case AudioInterruptionType.unknown:
            pause();
            break;
        }
      } else {
        switch (event.type) {
          case AudioInterruptionType.duck:
            // Возвращаем пользовательскую громкость, а не жёсткую 1.0 —
            // иначе после звонка плеер звучит громче, чем настроил пользователь.
            _player.setVolume(PlayerSettingsService.volumeNotifier.value);
            break;
          case AudioInterruptionType.pause:
            // Не возобновляем воспроизведение автоматически при выходе из других приложений (TikTok и др.)
            break;
          case AudioInterruptionType.unknown:
            break;
        }
      }
    });
  }

  void _listenToPlayerEvents() {
    // Синхронизация состояния плеера с системным AudioService (шторка уведомлений Android)
    _player.playbackEventStream.listen((_) => _broadcastState());

    // Упреждающая предзагрузка следующего трека по мере воспроизведения текущего (бесшовный переход)
    _player.positionStream.listen((position) {
      // Позиция для восстановления после перезапуска (с троттлингом).
      PlaybackStateService.savePositionThrottled(position);

      final duration = _player.duration;
      if (duration != null && duration > Duration.zero) {
        final remaining = (duration - position).inSeconds;
        // За 25 секунд до конца или после 70% трека упреждающе кэшируем следующий
        if (remaining <= 25 || (position.inMilliseconds / duration.inMilliseconds) >= 0.70) {
          _preloadNextTrack();
        }
      }
    });

    // Отслеживание изменений состояния и автоматический переход к следующему треку только при реальном окончании
    _player.playerStateStream.listen((state) {
      _broadcastState();
      if (state.processingState == ProcessingState.completed) {
        // ProcessingState.completed — единственный достоверный сигнал окончания.
        // Раньше здесь была проверка «осталось ≤3 с», из-за которой при
        // неточной длительности очередь вставала в конце трека.
        if (_loopMode == LoopMode.one) {
          seek(Duration.zero);
          play();
        } else {
          skipToNext();
        }
      }
    });
  }

  void _broadcastState() {
    final playing = _player.playing;
    final track = currentTrack;

    AudioProcessingState processingState;
    switch (_player.processingState) {
      case ProcessingState.idle:
        // Если трек выбран или загружается — не шлем idle, чтобы Android не убивал службу и шторку
        processingState = track != null
            ? AudioProcessingState.loading
            : AudioProcessingState.idle;
        break;
      case ProcessingState.loading:
        processingState = AudioProcessingState.loading;
        break;
      case ProcessingState.buffering:
        processingState = AudioProcessingState.buffering;
        break;
      case ProcessingState.ready:
        processingState = AudioProcessingState.ready;
        break;
      case ProcessingState.completed:
        processingState = AudioProcessingState.completed;
        break;
    }

    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: processingState,
        playing: playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: _currentIndex,
      ),
    );
  }

  /// Установить очередь воспроизведения и начать проигрывать с указанного индекса
  Future<void> playTrackList(List<Track> tracks, int startIndex) async {
    if (tracks.isEmpty || startIndex < 0 || startIndex >= tracks.length) return;

    _clearLazyShuffle();
    _queue = List.from(tracks);
    _currentIndex = startIndex;
    _consecutiveFailures = 0;
    _originalQueue = null;
    _preloadEvaluatedForTrackId = -1;
    queueNotifier.value = List.unmodifiable(_queue);
    _persistSession(position: Duration.zero);

    await _loadAndPlayCurrentTrack();
  }

  /// Запуск ленивого Shuffle по полному списку ID без выкачивания всей библиотеки
  Future<void> playLazyShuffle(List<int> trackIds, {Track? startingTrack}) async {
    if (trackIds.isEmpty) return;

    final ids = List<int>.from(trackIds);
    if (startingTrack != null) {
      ids.remove(startingTrack.id);
      ids.insert(0, startingTrack.id);
      _lazyTrackCache[startingTrack.id] = startingTrack;
    }

    _lazyIds = ids;
    _lazyIndex = 0;
    _isShuffle = true;
    _originalQueue = null;
    _consecutiveFailures = 0;
    _preloadEvaluatedForTrackId = -1;

    final firstTrack = startingTrack ?? await _resolveLazyTrack(ids[0]);
    if (firstTrack == null) {
      _clearLazyShuffle();
      return;
    }

    _queue = [firstTrack];
    _currentIndex = 0;
    queueNotifier.value = List.unmodifiable(_queue);
    _persistSession(position: Duration.zero);

    await _loadAndPlayCurrentTrack();
  }

  void _clearLazyShuffle() {
    _lazyIds = [];
    _lazyIndex = -1;
    _lazyTrackCache.clear();
  }

  Future<Track?> _resolveLazyTrack(int trackId) async {
    final cached = _lazyTrackCache[trackId];
    if (cached != null) return cached;
    try {
      final track = await _apiService.getTrack(trackId);
      _lazyTrackCache[trackId] = track;
      return track;
    } catch (e) {
      debugPrint('[AudioPlayerHandler] Не удалось загрузить трек $trackId: $e');
      return null;
    }
  }

  /// Поставить трек играть следующим
  void playNext(Track track) {
    if (_queue.isEmpty || _currentIndex < 0) {
      _queue = [track];
      _currentIndex = 0;
      _loadAndPlayCurrentTrack();
    } else {
      _queue.insert(_currentIndex + 1, track);
    }
    queueNotifier.value = List.unmodifiable(_queue);
    _persistSession();
  }

  /// Добавить трек в конец очереди
  void addToQueue(Track track) {
    if (_queue.isEmpty) {
      _queue = [track];
      _currentIndex = 0;
      _loadAndPlayCurrentTrack();
    } else {
      _queue.add(track);
    }
    queueNotifier.value = List.unmodifiable(_queue);
    _persistSession();
  }

  /// Воспроизведение одиночного трека
  Future<void> playSingleTrack(Track track) async {
    final existingIndex = _queue.indexWhere((t) => t.id == track.id);
    if (existingIndex != -1) {
      _currentIndex = existingIndex;
    } else {
      _queue.insert(0, track);
      _currentIndex = 0;
    }
    // A5: очередь могла измениться (вставка) или индекс — UI очереди
    // должен обновиться в обеих ветках, иначе он показывает устаревший список.
    queueNotifier.value = List.unmodifiable(_queue);
    _persistSession(position: Duration.zero);
    await _loadAndPlayCurrentTrack();
  }

  Future<void> _loadAndPlayCurrentTrack() async {
    final track = currentTrack;
    if (track == null) return;

    final sessionId = ++_sessionCounter;
    currentTrackNotifier.value = track;

    final item = MediaItem(
      id: track.id.toString(),
      album: track.albumName ?? 'AuxBass',
      title: track.title,
      artist: track.artist,
      duration: Duration(seconds: track.duration),
      artUri: track.fullCoverUrl != null ? Uri.parse(track.fullCoverUrl!) : null,
    );

    // Сразу передаем информацию о треке в MediaItem шторки Android
    mediaItem.add(item);
    _broadcastState();

    try {
      // Активируем аудио-сессию
      final session = await AudioSession.instance;
      await session.setActive(true);

      // 1. Проверяем локальный кэш треков для мгновенного старта без интернета/задержек
      final cachedFile = _cacheService.getCachedFile(track.id, version: track.telegramFileId);
      if (cachedFile != null) {
        debugPrint('[AudioPlayerHandler] ⚡ Мгновенный запуск трека ${track.id} из дискового кэша: ${cachedFile.path}');
        if (sessionId != _sessionCounter) return;
        await _player.setFilePath(cachedFile.path);
      } else {
        // 2. Если трек не закэширован — получаем URL и начинаем потоковое воспроизведение
        final streamUrl = await _apiService.getStreamUrl(track.id);
        if (sessionId != _sessionCounter) return;

        await _player.setUrl(streamUrl);

        // В фоне кэшируем трек на диск для будущих мгновенных запусков
        _cacheService.cacheTrackInBackground(track.id, streamUrl, version: track.telegramFileId);
      }

      if (sessionId != _sessionCounter) return;

      await _player.play();

      // Если это восстановление сессии — перематываем на сохранённую позицию.
      await _applyPendingRestorePosition();

      // Успешный старт — сбрасываем счётчик сбоев
      _consecutiveFailures = 0;

      // Фиксируем воспроизведение (скробблинг)
      _apiService.recordPlay(track.id);

      // Запускаем упреждающую предзагрузку следующего трека для бесшовного перехода
      _preloadNextTrack();
    } catch (e) {
      debugPrint('[AudioPlayerHandler] Ошибка воспроизведения трека ${track.id}: $e');
      _consecutiveFailures++;
      _broadcastState();

      // Защита от бесконечного цикла: если подряд упало столько же треков,
      // сколько в очереди — считаем, что сеть/сервер недоступны, и останавливаемся.
      final totalAvailable = isLazyShuffle ? _lazyIds.length : _queue.length;
      if (_consecutiveFailures >= totalAvailable) {
        debugPrint('[AudioPlayerHandler] Все треки очереди недоступны — останавливаем воспроизведение');
        _consecutiveFailures = 0;
        await stop();
        return;
      }

      // Пробуем следующий трек, чтобы один битый файл не блокировал всю очередь
      final hasNext = isLazyShuffle
          ? (_lazyIndex + 1 < _lazyIds.length || (_loopMode == LoopMode.all && _lazyIds.length > 1))
          : (_currentIndex + 1 < _queue.length || (_loopMode == LoopMode.all && _queue.length > 1));
      if (hasNext) {
        await skipToNext();
      } else {
        _consecutiveFailures = 0;
        await stop();
      }
    }
  }

  /// Индекс следующего трека с учётом shuffle и loop.
  ///
  /// `respectLoopOne` — для прелоада: при повторе одного трека «следующий» —
  /// это он же. Для ручного `skipToNext` повтор одного игнорируется, иначе
  /// кнопка «дальше» не работала бы.
  int? _nextIndex({bool respectLoopOne = false}) {
    if (_queue.isEmpty) return null;
    if (respectLoopOne && _loopMode == LoopMode.one) return _currentIndex;

    // A3: при shuffle следующий трек — случайный, отличный от текущего.
    if (_isShuffle && _queue.length > 1) {
      int next;
      do {
        next = _random.nextInt(_queue.length);
      } while (next == _currentIndex);
      return next;
    }

    if (_currentIndex >= 0 && _currentIndex + 1 < _queue.length) {
      return _currentIndex + 1;
    }
    if (_loopMode == LoopMode.all) return 0;
    return null;
  }

  /// Определение следующего трека в очереди с учетом Shuffle и LoopMode
  Track? _getNextTrack() {
    final idx = _nextIndex(respectLoopOne: true);
    if (idx == null || idx < 0 || idx >= _queue.length) return null;
    return _queue[idx];
  }

  /// Упреждающая фоновая предзагрузка следующего трека
  void _preloadNextTrack() {
    final current = currentTrack;
    if (current == null) return;
    // A12: оцениваем прелоад один раз на трек, а не на каждом тике позиции.
    if (_preloadEvaluatedForTrackId == current.id) return;

    if (isLazyShuffle) {
      if (_loopMode == LoopMode.one) return;
      final nextLazyIdx = _nextLazyIndex();
      if (nextLazyIdx == null) return;
      _preloadEvaluatedForTrackId = current.id;
      final nextId = _lazyIds[nextLazyIdx];
      _resolveLazyTrack(nextId).then((nextTrack) {
        if (nextTrack == null) return;
        if (!_queue.any((t) => t.id == nextTrack.id)) {
          _queue.add(nextTrack);
          queueNotifier.value = List.unmodifiable(_queue);
        }
        if (nextTrack.id == _lastPreloadedTrackId) return;
        if (_cacheService.isCached(nextTrack.id, version: nextTrack.telegramFileId)) return;
        _lastPreloadedTrackId = nextTrack.id;
        _cacheService.preloadTrack(
          nextTrack.id,
          () => _apiService.getStreamUrl(nextTrack.id),
          version: nextTrack.telegramFileId,
        );
      });
      return;
    }

    final nextTrack = _getNextTrack();
    if (nextTrack == null || nextTrack.id == _lastPreloadedTrackId) return;
    if (_cacheService.isCached(nextTrack.id, version: nextTrack.telegramFileId)) return;

    _preloadEvaluatedForTrackId = current.id;
    _lastPreloadedTrackId = nextTrack.id;
    _cacheService.preloadTrack(
      nextTrack.id,
      () => _apiService.getStreamUrl(nextTrack.id),
      version: nextTrack.telegramFileId,
    );
  }

  int? _nextLazyIndex() {
    if (_lazyIds.isEmpty) return null;
    if (_lazyIndex + 1 < _lazyIds.length) return _lazyIndex + 1;
    if (_loopMode == LoopMode.all) return 0;
    return null;
  }

  @override
  Future<void> play() async {
    final session = await AudioSession.instance;
    await session.setActive(true);
    return _player.play();
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() async {
    _consecutiveFailures = 0;
    await _player.stop();
    // Очередь сохраняем, но позицию сбрасываем — при следующем запуске
    // трек начнётся с начала.
    _persistSession(position: Duration.zero);
    // Сбрасываем текущий трек, иначе мини-плеер и now-playing продолжают
    // показывать остановленный трек как активный.
    currentTrackNotifier.value = null;
    mediaItem.add(null);
    playbackState.add(
      playbackState.value.copyWith(
        processingState: AudioProcessingState.idle,
        playing: false,
      ),
    );
    return super.stop();
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() async {
    if (isLazyShuffle) {
      final nextLazyIdx = _nextLazyIndex();
      if (nextLazyIdx == null) {
        await _player.pause();
        await _player.seek(Duration.zero);
        _broadcastState();
        return;
      }
      _lazyIndex = nextLazyIdx;
      final track = await _resolveLazyTrack(_lazyIds[_lazyIndex]);
      if (track == null) {
        _consecutiveFailures++;
        if (_consecutiveFailures < _lazyIds.length) {
          await skipToNext();
        } else {
          _consecutiveFailures = 0;
          await stop();
        }
        return;
      }
      final existingIdx = _queue.indexWhere((t) => t.id == track.id);
      if (existingIdx != -1) {
        _currentIndex = existingIdx;
      } else {
        _queue.add(track);
        _currentIndex = _queue.length - 1;
        queueNotifier.value = List.unmodifiable(_queue);
      }
      _preloadEvaluatedForTrackId = -1;
      await _loadAndPlayCurrentTrack();
      return;
    }

    if (_queue.isEmpty) return;

    final next = _nextIndex();
    if (next == null) {
      // A8: конец очереди при выключенном повторе — останавливаемся и
      // сбрасываем позицию, иначе UI остаётся в состоянии «играет», а звука нет.
      await _player.pause();
      await _player.seek(Duration.zero);
      _broadcastState();
      return;
    }
    _currentIndex = next;
    await _loadAndPlayCurrentTrack();
  }

  @override
  Future<void> skipToPrevious() async {
    if (isLazyShuffle) {
      if (_player.position.inSeconds > 3) {
        await seek(Duration.zero);
        return;
      }
      int prevLazyIdx = _lazyIndex - 1;
      if (prevLazyIdx < 0) {
        if (_loopMode == LoopMode.all && _lazyIds.isNotEmpty) {
          prevLazyIdx = _lazyIds.length - 1;
        } else {
          return;
        }
      }
      _lazyIndex = prevLazyIdx;
      final track = await _resolveLazyTrack(_lazyIds[_lazyIndex]);
      if (track == null) return;
      final existingIdx = _queue.indexWhere((t) => t.id == track.id);
      if (existingIdx != -1) {
        _currentIndex = existingIdx;
      } else {
        _queue.insert(0, track);
        _currentIndex = 0;
        queueNotifier.value = List.unmodifiable(_queue);
      }
      _preloadEvaluatedForTrackId = -1;
      await _loadAndPlayCurrentTrack();
      return;
    }

    if (_queue.isEmpty) return;

    // Если играем больше 3 секунд, то перемотка в начало
    if (_player.position.inSeconds > 3) {
      await seek(Duration.zero);
      return;
    }

    if (_isShuffle && _queue.length > 1) {
      int prev;
      do {
        prev = _random.nextInt(_queue.length);
      } while (prev == _currentIndex);
      _currentIndex = prev;
      await _loadAndPlayCurrentTrack();
      return;
    }

    if (_currentIndex > 0) {
      _currentIndex--;
      await _loadAndPlayCurrentTrack();
    } else if (_loopMode == LoopMode.all) {
      _currentIndex = _queue.length - 1;
      await _loadAndPlayCurrentTrack();
    }
  }

  /// Переключение режима перемешивания (Shuffle)
  void toggleShuffle() {
    _isShuffle = !_isShuffle;
    if (_isShuffle) {
      if (_queue.isNotEmpty) {
        // A4: запоминаем исходный порядок, чтобы выключение shuffle его вернуло.
        _originalQueue = List.from(_queue);
        final current = currentTrack;
        _queue.shuffle(_random);
        if (current != null) {
          _queue.removeWhere((t) => t.id == current.id);
          _queue.insert(0, current);
          _currentIndex = 0;
        }
      }
    } else {
      final current = currentTrack;
      final original = _originalQueue;
      if (original != null && original.isNotEmpty) {
        final originalIds = original.map((t) => t.id).toSet();
        final restored = List<Track>.from(original);
        // Треки, добавленные во время shuffle, не теряем — дописываем в конец.
        for (final t in _queue) {
          if (!originalIds.contains(t.id)) restored.add(t);
        }
        _queue = restored;
        _originalQueue = null;
        if (current != null) {
          final idx = _queue.indexWhere((t) => t.id == current.id);
          _currentIndex = idx >= 0 ? idx : 0;
        }
      }
    }
    queueNotifier.value = List.unmodifiable(_queue);
    _persistSession();
  }

  /// Переключение режима повтора (Выкл -> Все -> Один)
  void toggleLoopMode() {
    switch (_loopMode) {
      case LoopMode.off:
        _loopMode = LoopMode.all;
        break;
      case LoopMode.all:
        _loopMode = LoopMode.one;
        break;
      case LoopMode.one:
        _loopMode = LoopMode.off;
        break;
    }
    _persistSession();
  }
}

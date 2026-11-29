import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/track.dart';

/// Снимок сессии воспроизведения.
///
/// Нужен, чтобы после убийства процесса системой (или перезапуска
/// приложения) пользователь вернулся к той же очереди, треку и позиции,
/// а не к пустому плееру.
class PlaybackSnapshot {
  final List<Track> queue;
  final int index;
  final Duration position;
  final bool shuffle;
  final LoopMode loopMode;

  const PlaybackSnapshot({
    required this.queue,
    required this.index,
    required this.position,
    required this.shuffle,
    required this.loopMode,
  });

  bool get isEmpty => queue.isEmpty || index < 0 || index >= queue.length;
}

/// Хранилище сессии воспроизведения в `SharedPreferences`.
///
/// Запись — «выстрелил и забыл»: плеер не должен ждать диск.
/// Позиция сохраняется с троттлингом (не чаще раза в 5 секунд),
/// чтобы не дёргать диск на каждом тике.
class PlaybackStateService {
  static const String _kQueue = 'auxbass_playback_queue';
  static const String _kIndex = 'auxbass_playback_index';
  static const String _kPosition = 'auxbass_playback_position_ms';
  static const String _kShuffle = 'auxbass_playback_shuffle';
  static const String _kLoop = 'auxbass_playback_loop';

  /// Максимум треков в сохраняемой очереди — защита от раздувания prefs.
  static const int _maxQueue = 300;

  static DateTime _lastPositionSave = DateTime.fromMillisecondsSinceEpoch(0);

  static LoopMode _loopFromString(String? raw) {
    switch (raw) {
      case 'all':
        return LoopMode.all;
      case 'one':
        return LoopMode.one;
      default:
        return LoopMode.off;
    }
  }

  static String _loopToString(LoopMode mode) {
    switch (mode) {
      case LoopMode.all:
        return 'all';
      case LoopMode.one:
        return 'one';
      case LoopMode.off:
        return 'off';
    }
  }

  /// Сохраняет очередь, индекс, режимы и (опционально) позицию.
  ///
  /// [position] = null — позицию не трогаем (например, при смене трека
  /// она и так сбросится в 0 при следующем сохранении).
  static Future<void> save({
    required List<Track> queue,
    required int index,
    Duration? position,
    required bool shuffle,
    required LoopMode loopMode,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final trimmed = queue.length > _maxQueue
          ? queue.sublist(0, _maxQueue)
          : queue;
      final safeIndex = index.clamp(0, trimmed.isEmpty ? 0 : trimmed.length - 1);

      await prefs.setString(
        _kQueue,
        jsonEncode(trimmed.map((t) => t.toJson()).toList()),
      );
      await prefs.setInt(_kIndex, safeIndex);
      await prefs.setBool(_kShuffle, shuffle);
      await prefs.setString(_kLoop, _loopToString(loopMode));
      if (position != null) {
        await prefs.setInt(_kPosition, position.inMilliseconds);
        _lastPositionSave = DateTime.now();
      }
    } catch (e) {
      debugPrint('[PlaybackState] Не удалось сохранить сессию: $e');
    }
  }

  /// Сохраняет только позицию — с троттлингом, чтобы не писать на диск
  /// на каждом тике плеера.
  static Future<void> savePositionThrottled(Duration position) async {
    final now = DateTime.now();
    if (now.difference(_lastPositionSave).inSeconds < 5) return;
    _lastPositionSave = now;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kPosition, position.inMilliseconds);
    } catch (_) {}
  }

  /// Читает сохранённую сессию. Любая ошибка → `null`.
  static Future<PlaybackSnapshot?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawQueue = prefs.getString(_kQueue);
      if (rawQueue == null || rawQueue.isEmpty) return null;

      final decoded = jsonDecode(rawQueue);
      if (decoded is! List) return null;

      final queue = <Track>[];
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          try {
            queue.add(Track.fromJson(item));
          } catch (_) {
            // Битый элемент — пропускаем, остальное восстанавливаем.
          }
        }
      }
      if (queue.isEmpty) return null;

      final index = (prefs.getInt(_kIndex) ?? 0).clamp(0, queue.length - 1);
      final positionMs = prefs.getInt(_kPosition) ?? 0;

      return PlaybackSnapshot(
        queue: queue,
        index: index,
        position: Duration(milliseconds: positionMs < 0 ? 0 : positionMs),
        shuffle: prefs.getBool(_kShuffle) ?? false,
        loopMode: _loopFromString(prefs.getString(_kLoop)),
      );
    } catch (e) {
      debugPrint('[PlaybackState] Не удалось прочитать сессию: $e');
      return null;
    }
  }

  /// Полный сброс (выход из аккаунта).
  static Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kQueue);
      await prefs.remove(_kIndex);
      await prefs.remove(_kPosition);
      await prefs.remove(_kShuffle);
      await prefs.remove(_kLoop);
    } catch (e) {
      debugPrint('[PlaybackState] Не удалось очистить сессию: $e');
    }
  }
}

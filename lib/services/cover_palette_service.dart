import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:palette_generator/palette_generator.dart';

/// Кеш доминирующего цвета обложки.
///
/// Раньше `NowPlayingScreen` пересчитывал палитру при каждом открытии
/// экрана и при каждом переключении трека (E3): `PaletteGenerator`
/// декодирует картинку и квантует цвета — это десятки миллисекунд
/// и заметный джанк на слабых устройствах. Здесь результат живёт в
/// памяти процесса, поэтому повторное открытие плеера мгновенное.
///
/// Дополнительно дедуплицируем одновременные запросы на одну и ту же
/// обложку через [_inFlight] — иначе быстрый свайп по трекам запускал
/// несколько параллельных декодирований одной картинки.
class CoverPaletteService {
  CoverPaletteService._();

  static const int _maxEntries = 64;
  static final Map<String, Color?> _cache = <String, Color?>{};
  static final Map<String, Future<Color?>> _inFlight = <String, Future<Color?>>{};

  /// Возвращает цвет для обложки. `null` — если палитру выделить не удалось.
  static Future<Color?> get(String url) {
    if (_cache.containsKey(url)) return Future<Color?>.value(_cache[url]);
    final pending = _inFlight[url];
    if (pending != null) return pending;

    final future = _compute(url);
    _inFlight[url] = future;
    return future;
  }

  static Future<Color?> _compute(String url) async {
    try {
      final palette = await PaletteGenerator.fromImageProvider(
        CachedNetworkImageProvider(url),
        maximumColorCount: 16,
      );
      final color = palette.vibrantColor?.color ??
          palette.dominantColor?.color ??
          palette.lightVibrantColor?.color;
      _put(url, color);
      return color;
    } catch (_) {
      _put(url, null);
      return null;
    } finally {
      _inFlight.remove(url);
    }
  }

  static void _put(String url, Color? color) {
    if (_cache.length >= _maxEntries) {
      // Простейшая эвикция: выкидываем самую старую запись.
      _cache.remove(_cache.keys.first);
    }
    _cache[url] = color;
  }

  /// Полный сброс кеша (например, при выходе из аккаунта).
  static void clear() {
    _cache.clear();
    _inFlight.clear();
  }
}

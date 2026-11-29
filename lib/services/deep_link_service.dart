import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Тип цели, на которую ведёт внешняя ссылка.
enum DeepLinkType {
  track,
  album,
  artist,
  playlist,
  user,
  liked,
  library,
}

/// Разобранная внешняя ссылка.
///
/// [value] — id (для track/album/playlist/user) или имя (для artist).
/// Для [DeepLinkType.liked] и [DeepLinkType.library] может быть `null`.
class DeepLinkTarget {
  final DeepLinkType type;
  final String? value;

  /// Дополнительный параметр (например, `tab` для библиотеки).
  final String? extra;

  const DeepLinkTarget(this.type, {this.value, this.extra});

  @override
  String toString() => 'DeepLinkTarget($type, value: $value, extra: $extra)';
}

/// Приёмник внешних ссылок (deep links).
///
/// Android-сторона (`MainActivity`) ловит `intent-filter` для
/// `https://aux.ganj4craft.ru/...` и схемы `auxbass://...`, затем
/// пересылает URI в Dart через MethodChannel. Здесь URI разбирается
/// в [DeepLinkTarget] и складывается в очередь до момента, когда
/// приложение будет готово к навигации (после авторизации).
class DeepLinkService {
  static const MethodChannel _channel =
      MethodChannel('ru.ganj4craft.aux/deeplink');

  /// Ссылка, ожидающая обработки (пришла до готовности UI).
  static DeepLinkTarget? _pending;

  /// Поток новых ссылок, пришедших уже после старта приложения.
  static final StreamController<DeepLinkTarget> _controller =
      StreamController<DeepLinkTarget>.broadcast();

  static Stream<DeepLinkTarget> get stream => _controller.stream;

  static bool _initialized = false;

  /// Подписывается на канал и забирает ссылку, с которой запустили приложение.
  ///
  /// Безопасно вызывать повторно — повторная инициализация игнорируется.
  static Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onDeepLink') {
        final raw = call.arguments is String ? call.arguments as String : null;
        if (raw != null) _handleRaw(raw);
      }
      return null;
    });

    try {
      final initial = await _channel.invokeMethod<String>('getInitialLink');
      if (initial != null && initial.isNotEmpty) {
        _handleRaw(initial);
      }
    } catch (e) {
      debugPrint('[DeepLink] Не удалось получить стартовую ссылку: $e');
    }
  }

  static void _handleRaw(String raw) {
    final target = parse(raw);
    if (target == null) {
      debugPrint('[DeepLink] Неизвестная ссылка: $raw');
      return;
    }
    debugPrint('[DeepLink] Получена ссылка: $target');
    _pending = target;
    if (!_controller.isClosed) _controller.add(target);
  }

  /// Забирает ожидающую ссылку (и очищает её).
  static DeepLinkTarget? consumePending() {
    final t = _pending;
    _pending = null;
    return t;
  }

  /// Разбирает URI в [DeepLinkTarget]. Возвращает `null`, если ссылка
  /// не относится к приложению.
  static DeepLinkTarget? parse(String raw) {
    Uri uri;
    try {
      uri = Uri.parse(raw.trim());
    } catch (_) {
      return null;
    }

    // Собственная схема: auxbass://track/123
    if (uri.scheme == 'auxbass') {
      final segments = uri.pathSegments;
      final host = uri.host.isNotEmpty ? uri.host : null;
      final type = host ?? (segments.isNotEmpty ? segments.first : null);
      final value = host != null
          ? (segments.isNotEmpty ? segments.first : null)
          : (segments.length > 1 ? segments[1] : null);
      return _build(type, value, uri);
    }

    // Веб-ссылки: https://aux.ganj4craft.ru/<type>/<value>
    if (uri.scheme == 'https' || uri.scheme == 'http') {
      final host = uri.host.toLowerCase();
      if (host != 'aux.ganj4craft.ru' && host != 'www.aux.ganj4craft.ru') {
        return null;
      }
      final segments = uri.pathSegments;
      if (segments.isEmpty) return null;
      final type = segments.first;
      final value = segments.length > 1 ? segments[1] : null;
      return _build(type, value, uri);
    }

    return null;
  }

  static DeepLinkTarget? _build(String? type, String? value, Uri uri) {
    switch (type) {
      case 'track':
        final id = int.tryParse(value ?? '');
        if (id == null) return null;
        return DeepLinkTarget(DeepLinkType.track, value: '$id');
      case 'album':
        if (value == null || value.isEmpty) return null;
        return DeepLinkTarget(DeepLinkType.album, value: value);
      case 'artist':
        if (value == null || value.isEmpty) return null;
        return DeepLinkTarget(
          DeepLinkType.artist,
          value: Uri.decodeComponent(value),
        );
      case 'playlist':
        final id = int.tryParse(value ?? '');
        if (id == null) return null;
        return DeepLinkTarget(DeepLinkType.playlist, value: '$id');
      case 'user':
        final id = int.tryParse(value ?? '');
        if (id == null) return null;
        return DeepLinkTarget(DeepLinkType.user, value: '$id');
      case 'liked':
        return const DeepLinkTarget(DeepLinkType.liked);
      case 'library':
        return DeepLinkTarget(
          DeepLinkType.library,
          extra: uri.queryParameters['tab'],
        );
      default:
        return null;
    }
  }
}

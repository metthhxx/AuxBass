import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// G8: учёт состояния сети.
///
/// Раньше приложение не отличало «офлайн» от «пусто» и «ошибка сервера»:
/// пользователь видел пустой список и не понимал, что делать. Сервис держит
/// единый [ValueNotifier] с текущим состоянием и позволяет UI показать
/// офлайн-баннер и предложить повтор, когда связь вернётся.
class ConnectivityService {
  ConnectivityService._();

  static final ConnectivityService instance = ConnectivityService._();

  final Connectivity _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _subscription;

  /// `true`, когда есть хоть один рабочий канал (wifi/mobile/ethernet/vpn).
  final ValueNotifier<bool> isOnline = ValueNotifier<bool>(true);

  /// Последнее известное состояние — для синхронных проверок в UI.
  bool get online => isOnline.value;

  bool _initialized = false;

  /// Подписывается на изменения сети. Идемпотентно.
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      final results = await _connectivity.checkConnectivity();
      isOnline.value = _hasConnection(results);
    } catch (_) {
      // Если платформа не ответила — считаем, что сеть есть, и не мешаем
      // приложению работать: ложный офлайн-баннер хуже, чем его отсутствие.
      isOnline.value = true;
    }

    _subscription = _connectivity.onConnectivityChanged.listen(
      (results) {
        isOnline.value = _hasConnection(results);
      },
      onError: (_) {},
    );
  }

  static bool _hasConnection(List<ConnectivityResult> results) {
    if (results.isEmpty) return false;
    return results.any(
      (r) =>
          r == ConnectivityResult.wifi ||
          r == ConnectivityResult.mobile ||
          r == ConnectivityResult.ethernet ||
          r == ConnectivityResult.vpn,
    );
  }

  Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
    _initialized = false;
  }
}

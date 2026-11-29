import 'package:dio/dio.dart';

/// Тип сетевой ошибки.
///
/// Нужен, чтобы UI мог показать осмысленный текст и решить,
/// имеет ли смысл предлагать пользователю кнопку «Повторить».
enum ApiErrorKind {
  /// Нет соединения / DNS / сокет закрыт — ретрай имеет смысл.
  network,

  /// Таймаут соединения или ответа — ретрай имеет смысл.
  timeout,

  /// 401/403 — нужен повторный вход, ретрай бесполезен.
  auth,

  /// 404 — ресурс не найден, ретрай бесполезен.
  notFound,

  /// 5xx — сервер упал, ретрай имеет смысл.
  server,

  /// Прочие 4xx — ошибка запроса, ретрай обычно бесполезен.
  client,

  /// Запрос отменён (например, при уходе с экрана).
  cancelled,

  /// Всё остальное: парсинг, неизвестные сбои.
  unknown,
}

/// Типизированная ошибка API.
///
/// Заменяет безликие `Exception('...: DioException ...')` и молчаливые
/// `catch (_) { return []; }`, из-за которых экраны показывали пустоту
/// вместо честного сообщения о сбое.
class ApiException implements Exception {
  final ApiErrorKind kind;

  /// Готовый для показа пользователю текст (на русском).
  final String message;

  /// HTTP-код, если он был.
  final int? statusCode;

  /// Исходная ошибка — для логов и отладки.
  final Object? cause;

  const ApiException(
    this.kind,
    this.message, {
    this.statusCode,
    this.cause,
  });

  /// Стоит ли предлагать кнопку «Повторить».
  bool get isRetryable =>
      kind == ApiErrorKind.network ||
      kind == ApiErrorKind.timeout ||
      kind == ApiErrorKind.server ||
      kind == ApiErrorKind.unknown;

  /// Превращает любую ошибку в [ApiException].
  ///
  /// [fallbackMessage] используется, когда из ошибки нельзя вытащить
  /// осмысленный текст (например, при ошибке парсинга ответа).
  factory ApiException.from(Object error, {String? fallbackMessage}) {
    if (error is ApiException) return error;

    if (error is DioException) {
      final status = error.response?.statusCode;
      final detail = _extractDetail(error.response?.data);

      switch (error.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.transformTimeout:
          return ApiException(
            ApiErrorKind.timeout,
            'Сервер не отвечает. Проверьте соединение и попробуйте снова.',
            cause: error,
          );
        case DioExceptionType.connectionError:
          return ApiException(
            ApiErrorKind.network,
            'Нет соединения с интернетом.',
            cause: error,
          );
        case DioExceptionType.badCertificate:
          return ApiException(
            ApiErrorKind.network,
            'Небезопасное соединение отклонено.',
            cause: error,
          );
        case DioExceptionType.cancel:
          return ApiException(
            ApiErrorKind.cancelled,
            'Запрос отменён.',
            cause: error,
          );
        case DioExceptionType.badResponse:
          if (status == 401 || status == 403) {
            return ApiException(
              ApiErrorKind.auth,
              'Сессия истекла. Войдите заново.',
              statusCode: status,
              cause: error,
            );
          }
          if (status == 404) {
            return ApiException(
              ApiErrorKind.notFound,
              detail ?? 'Не найдено на сервере.',
              statusCode: status,
              cause: error,
            );
          }
          if (status != null && status >= 500) {
            return ApiException(
              ApiErrorKind.server,
              'Сервер временно недоступен. Попробуйте позже.',
              statusCode: status,
              cause: error,
            );
          }
          return ApiException(
            ApiErrorKind.client,
            detail ?? 'Ошибка запроса${status != null ? ' (код $status)' : ''}.',
            statusCode: status,
            cause: error,
          );
        case DioExceptionType.unknown:
          return ApiException(
            status != null && status >= 500
                ? ApiErrorKind.server
                : ApiErrorKind.network,
            detail ?? fallbackMessage ?? 'Не удалось выполнить запрос.',
            statusCode: status,
            cause: error,
          );
      }
    }

    return ApiException(
      ApiErrorKind.unknown,
      fallbackMessage ?? 'Что-то пошло не так. Попробуйте ещё раз.',
      cause: error,
    );
  }

  /// FastAPI обычно кладёт текст ошибки в `detail`.
  static String? _extractDetail(dynamic data) {
    if (data is Map) {
      final detail = data['detail'] ?? data['message'] ?? data['error'];
      if (detail is String && detail.trim().isNotEmpty) {
        return detail.trim();
      }
    }
    return null;
  }

  @override
  String toString() => message;
}

/// Достаёт человекочитаемый текст из любой ошибки.
///
/// Удобно для `SnackBar` и текстовых блоков ошибок: не нужно помнить,
/// пришёл ли [ApiException] или обычный `Exception`.
String apiErrorMessage(Object error) {
  if (error is ApiException) return error.message;
  return error
      .toString()
      .replaceFirst('Exception: ', '')
      .replaceFirst('DioException [', '[')
      .trim();
}

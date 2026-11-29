import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aux_player/services/api_exception.dart';

/// G6: тесты классификации сетевых ошибок.
///
/// От корректной классификации зависит, показывать ли кнопку «Повторить»
/// и какой текст увидит пользователь.
void main() {
  group('ApiException.from', () {
    test('connectionError → network, ретрай возможен', () {
      final e = ApiException.from(
        DioException(
          requestOptions: RequestOptions(path: '/x'),
          type: DioExceptionType.connectionError,
        ),
      );

      expect(e.kind, ApiErrorKind.network);
      expect(e.isRetryable, isTrue);
      expect(e.message, contains('Нет соединения'));
    });

    test('таймауты → timeout, ретрай возможен', () {
      for (final type in [
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
      ]) {
        final e = ApiException.from(
          DioException(requestOptions: RequestOptions(path: '/x'), type: type),
        );
        expect(e.kind, ApiErrorKind.timeout);
        expect(e.isRetryable, isTrue);
      }
    });

    test('401/403 → auth, ретрай бесполезен', () {
      for (final status in [401, 403]) {
        final e = ApiException.from(
          DioException(
            requestOptions: RequestOptions(path: '/x'),
            type: DioExceptionType.badResponse,
            response: Response(
              requestOptions: RequestOptions(path: '/x'),
              statusCode: status,
            ),
          ),
        );
        expect(e.kind, ApiErrorKind.auth);
        expect(e.isRetryable, isFalse);
        expect(e.statusCode, status);
      }
    });

    test('404 → notFound, ретрай бесполезен', () {
      final e = ApiException.from(
        DioException(
          requestOptions: RequestOptions(path: '/x'),
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: RequestOptions(path: '/x'),
            statusCode: 404,
          ),
        ),
      );
      expect(e.kind, ApiErrorKind.notFound);
      expect(e.isRetryable, isFalse);
    });

    test('5xx → server, ретрай возможен', () {
      final e = ApiException.from(
        DioException(
          requestOptions: RequestOptions(path: '/x'),
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: RequestOptions(path: '/x'),
            statusCode: 503,
          ),
        ),
      );
      expect(e.kind, ApiErrorKind.server);
      expect(e.isRetryable, isTrue);
    });

    test('прочие 4xx → client, ретрай бесполезен', () {
      final e = ApiException.from(
        DioException(
          requestOptions: RequestOptions(path: '/x'),
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: RequestOptions(path: '/x'),
            statusCode: 422,
          ),
        ),
      );
      expect(e.kind, ApiErrorKind.client);
      expect(e.isRetryable, isFalse);
    });

    test('cancel → cancelled', () {
      final e = ApiException.from(
        DioException(
          requestOptions: RequestOptions(path: '/x'),
          type: DioExceptionType.cancel,
        ),
      );
      expect(e.kind, ApiErrorKind.cancelled);
    });

    test('detail из FastAPI попадает в сообщение', () {
      final e = ApiException.from(
        DioException(
          requestOptions: RequestOptions(path: '/x'),
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: RequestOptions(path: '/x'),
            statusCode: 400,
            data: {'detail': 'Трек уже в медиатеке'},
          ),
        ),
      );
      expect(e.message, 'Трек уже в медиатеке');
    });

    test('ApiException пробрасывается как есть', () {
      const original = ApiException(ApiErrorKind.auth, 'custom');
      expect(identical(ApiException.from(original), original), isTrue);
    });

    test('неизвестная ошибка → unknown с fallback', () {
      final e = ApiException.from(
        StateError('boom'),
        fallbackMessage: 'Не удалось загрузить.',
      );
      expect(e.kind, ApiErrorKind.unknown);
      expect(e.message, 'Не удалось загрузить.');
    });
  });

  group('apiErrorMessage', () {
    test('ApiException отдаёт свой message', () {
      expect(
        apiErrorMessage(const ApiException(ApiErrorKind.network, 'нет сети')),
        'нет сети',
      );
    });

    test('обычный Exception очищается от префикса', () {
      expect(apiErrorMessage(Exception('boom')), 'boom');
    });
  });
}

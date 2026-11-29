import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

/// Ошибка обновления с понятным пользователю текстом.
class UpdateException implements Exception {
  final String message;
  UpdateException(this.message);

  @override
  String toString() => message;
}

class UpdateInfo {
  final String version;
  final String title;
  final String changelog;
  final String downloadUrl;
  final int size;

  /// Ожидаемая SHA-256 сумма APK (hex, в нижнем регистре).
  /// Может быть null, если релиз опубликован без digest.
  final String? sha256;

  UpdateInfo({
    required this.version,
    required this.title,
    required this.changelog,
    required this.downloadUrl,
    required this.size,
    this.sha256,
  });

  String get formattedSize {
    if (size <= 0) return '';
    final mb = size / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} МБ';
  }
}

/// Приёмник результата потокового хеширования.
class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

class UpdateService {
  /// Версия приложения. Заполняется из pubspec через package_info_plus
  /// в [init] — чтобы не было дрейфа с `pubspec.yaml`.
  /// Значение по умолчанию — фолбэк, если плагин недоступен.
  static String currentVersion = '1.0.11';

  static String githubOwner = 'metthhxx';
  static String githubRepo = 'AuxBass';

  /// Читает реальную версию из манифеста приложения.
  static Future<void> init() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.isNotEmpty) {
        currentVersion = info.version;
      }
    } catch (_) {
      // Оставляем фолбэк-значение
    }
  }

  static void configureRepo(String owner, String repo) {
    githubOwner = owner;
    githubRepo = repo;
  }

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 30),
      headers: {
        'Accept': 'application/vnd.github.v3+json',
        'User-Agent': 'AuxBass-App/$currentVersion',
      },
    ),
  );

  /// Проверить наличие свежего релиза на GitHub
  Future<UpdateInfo?> checkForUpdate() async {
    try {
      final res = await _dio.get(
        'https://api.github.com/repos/$githubOwner/$githubRepo/releases/latest',
      );
      if (res.statusCode != 200 || res.data == null) return null;

      final data = res.data as Map<String, dynamic>;
      final rawTag = (data['tag_name'] as String? ?? '').replaceFirst('v', '').trim();
      if (rawTag.isEmpty) return null;

      if (_isNewer(rawTag, currentVersion)) {
        final assets = data['assets'] as List<dynamic>? ?? [];
        String? apkUrl;
        String? apkName;
        int apkSize = 0;
        String? apkDigest;

        for (final a in assets) {
          if (a is Map) {
            final name = (a['name'] as String? ?? '').toLowerCase();
            if (name.endsWith('.apk')) {
              apkUrl = a['browser_download_url'] as String?;
              apkName = a['name'] as String?;
              apkSize = (a['size'] as num?)?.toInt() ?? 0;
              // GitHub отдаёт digest в формате "sha256:<hex>"
              final digest = a['digest'] as String?;
              if (digest != null && digest.toLowerCase().startsWith('sha256:')) {
                apkDigest = digest.substring('sha256:'.length).trim().toLowerCase();
              }
              break;
            }
          }
        }

        // Fallback: отдельный ассет с контрольной суммой (<apk>.sha256)
        if (apkUrl != null && apkDigest == null && apkName != null) {
          final sumAsset = _findChecksumAsset(assets, apkName);
          if (sumAsset != null) {
            apkDigest = await _fetchChecksum(sumAsset);
          }
        }

        if (apkUrl != null) {
          return UpdateInfo(
            version: rawTag,
            title: data['name'] as String? ?? 'AuxBass v$rawTag',
            changelog: data['body'] as String? ?? 'Новое обновление доступно!',
            downloadUrl: apkUrl,
            size: apkSize,
            sha256: apkDigest,
          );
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Map? _findChecksumAsset(List<dynamic> assets, String apkName) {
    final target = apkName.toLowerCase();
    for (final a in assets) {
      if (a is! Map) continue;
      final name = (a['name'] as String? ?? '').toLowerCase();
      if (name == '$target.sha256' || name == '$target.sha256sum' || name == 'sha256sums.txt') {
        return a;
      }
    }
    return null;
  }

  Future<String?> _fetchChecksum(Map asset) async {
    try {
      final url = asset['browser_download_url'] as String?;
      if (url == null) return null;
      final res = await _dio.get<String>(
        url,
        options: Options(responseType: ResponseType.plain),
      );
      final text = res.data;
      if (text == null) return null;
      // Формат: "<hex>  <filename>" либо просто "<hex>"
      final match = RegExp(r'\b([a-fA-F0-9]{64})\b').firstMatch(text);
      return match?.group(1)?.toLowerCase();
    } catch (_) {
      return null;
    }
  }

  /// Скачивание обновления, проверка целостности и запуск системного установщика.
  ///
  /// Перед установкой APK обязательно сверяется SHA-256 (если релиз его публикует)
  /// и размер файла. При несовпадении файл удаляется и установка не запускается —
  /// это защищает от подмены APK через перехваченный трафик или битой загрузки.
  Future<void> downloadAndInstall(
    UpdateInfo update, {
    void Function(double progress)? onProgress,
  }) async {
    final cacheDir = await getTemporaryDirectory();
    final savePath = '${cacheDir.path}/AuxBass_update_${update.version}.apk';
    final file = File(savePath);
    if (await file.exists()) {
      await file.delete();
    }

    try {
      await _dio.download(
        update.downloadUrl,
        savePath,
        onReceiveProgress: (received, total) {
          if (total > 0 && onProgress != null) {
            onProgress(received / total);
          }
        },
      );
    } on DioException catch (e) {
      if (await file.exists()) {
        await file.delete();
      }
      throw UpdateException('Не удалось скачать обновление: ${e.message ?? e.type.name}');
    }

    if (!await file.exists()) {
      throw UpdateException('Файл обновления не был сохранён');
    }

    // 1. Проверка размера (ловит обрезанную/недокачанную загрузку)
    final actualSize = await file.length();
    if (update.size > 0 && actualSize != update.size) {
      await file.delete();
      throw UpdateException(
        'Размер загруженного файла не совпадает с ожидаемым '
        '($actualSize из ${update.size} байт). Обновление отменено.',
      );
    }

    // 2. Проверка SHA-256
    final expected = update.sha256;
    if (expected != null && expected.isNotEmpty) {
      final actual = await _sha256OfFile(file);
      if (actual != expected) {
        await file.delete();
        throw UpdateException(
          'Контрольная сумма обновления не совпадает. '
          'Файл повреждён или подменён — установка отменена.',
        );
      }
      debugPrint('[UpdateService] SHA-256 подтверждён: $actual');
    } else {
      // Не блокируем обновление, но фиксируем отсутствие проверки в логах.
      debugPrint(
        '[UpdateService] ВНИМАНИЕ: релиз не содержит SHA-256, '
        'целостность APK не подтверждена.',
      );
    }

    // Запуск системного установщика через MethodChannel
    const MethodChannel('ru.ganj4craft.aux/display').invokeMethod(
      'installApk',
      {'filePath': savePath},
    );
  }

  Future<String> _sha256OfFile(File file) async {
    final sink = _DigestSink();
    final input = sha256.startChunkedConversion(sink);
    await for (final chunk in file.openRead()) {
      input.add(chunk);
    }
    input.close();
    final digest = sink.value;
    if (digest == null) {
      throw UpdateException('Не удалось вычислить контрольную сумму файла');
    }
    return digest.toString().toLowerCase();
  }

  bool _isNewer(String latest, String current) {
    try {
      final lParts = latest.split('.').map(int.parse).toList();
      final cParts = current.split('.').map(int.parse).toList();
      for (int i = 0; i < 3; i++) {
        final l = i < lParts.length ? lParts[i] : 0;
        final c = i < cParts.length ? cParts[i] : 0;
        if (l > c) return true;
        if (l < c) return false;
      }
      return false;
    } catch (_) {
      return latest != current;
    }
  }
}

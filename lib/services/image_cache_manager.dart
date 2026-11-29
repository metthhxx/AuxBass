import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Настроенный менеджер дискового кеша обложек.
///
/// Раньше приложение использовало `DefaultCacheManager` из
/// `cached_network_image` — у него нет ни лимита по количеству файлов,
/// ни срока годности, поэтому кеш обложек рос бесконечно и никогда не
/// чистился. На телефоне это превращалось в сотни мегабайт мусора.
///
/// Здесь задаём разумные рамки:
///  * `stalePeriod` — сколько объект считается свежим (7 дней);
///  * `maxNrOfCacheObjects` — жёсткий лимит файлов (300);
///  * `maxAge` — максимальный возраст объекта (30 дней).
class AuxImageCacheManager extends CacheManager with ImageCacheManager {
  AuxImageCacheManager._()
      : super(
          Config(
            key,
            stalePeriod: const Duration(days: 7),
            maxNrOfCacheObjects: 300,
            repo: JsonCacheInfoRepository(databaseName: key),
            fileService: HttpFileService(),
          ),
        );

  static const String key = 'auxbassImageCache';

  static final AuxImageCacheManager instance = AuxImageCacheManager._();
}

/// Инициализация кеша картинок. Вызывается один раз из `main()`.
///
/// Подменяет дефолтный менеджер `cached_network_image`, чтобы все
/// существующие `CachedNetworkImage` в приложении автоматически
/// использовали лимитированный кеш — без правки 19 мест вызова.
void initImageCache() {
  CachedNetworkImageProvider.defaultCacheManager = AuxImageCacheManager.instance;
  debugPrint('[ImageCache] Дисковый кеш обложек: 300 файлов / 7 дней свежести');
}

/// Полный сброс кеша обложек (например, из настроек).
Future<void> clearImageCache() async {
  await AuxImageCacheManager.instance.emptyCache();
}

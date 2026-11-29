import 'artist.dart';

/// Страница списка исполнителей с метаданными пагинации.
///
/// Нужна для ленивой подгрузки каталога артистов: сервер отдаёт
/// `total` вместе с `items`, поэтому можно честно понять, есть ли ещё.
class PagedArtists {
  final int total;
  final int offset;
  final int limit;
  final List<Artist> items;

  const PagedArtists({
    required this.total,
    required this.offset,
    required this.limit,
    required this.items,
  });

  /// Есть ли ещё записи после текущей страницы.
  bool get hasMore => offset + items.length < total;

  /// Смещение для следующей страницы.
  int get nextOffset => offset + items.length;

  static const PagedArtists empty = PagedArtists(
    total: 0,
    offset: 0,
    limit: 0,
    items: <Artist>[],
  );
}

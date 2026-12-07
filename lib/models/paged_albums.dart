import 'album.dart';

class PagedAlbums {
  final int total;
  final int offset;
  final int limit;
  final List<Album> items;

  const PagedAlbums({
    required this.total,
    required this.offset,
    required this.limit,
    required this.items,
  });

  bool get hasMore => offset + items.length < total;

  int get nextOffset => offset + items.length;

  static const PagedAlbums empty = PagedAlbums(
    total: 0,
    offset: 0,
    limit: 0,
    items: <Album>[],
  );
}

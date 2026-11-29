import 'json_utils.dart';
import 'track.dart';

class Album {
  final dynamic id; // может быть int или String (например slug или hash)
  final String title;
  final String artist;
  final String? coverUrl;
  final int? year;
  final int trackCount;
  final int totalTracks;
  final List<Track> tracks;

  Album({
    required this.id,
    required this.title,
    required this.artist,
    this.coverUrl,
    this.year,
    this.trackCount = 0,
    this.totalTracks = 0,
    this.tracks = const [],
  });

  String? get fullCoverUrl {
    if (coverUrl == null || coverUrl!.trim().isEmpty || coverUrl == 'null') return null;
    final s = coverUrl!.trim();
    if (s.startsWith('http://') || s.startsWith('https://')) {
      if (s.startsWith('https://aux.ganj4craft.ru') || s.startsWith('http://aux.ganj4craft.ru')) {
        return s;
      }
      return 'https://aux.ganj4craft.ru/api/images/proxy?url=${Uri.encodeComponent(s)}';
    }
    if (s.startsWith('/')) return 'https://aux.ganj4craft.ru$s';
    return 'https://aux.ganj4craft.ru/$s';
  }

  factory Album.fromJson(Map<String, dynamic> json) {
    final rawTracks = json['tracks'] ?? json['full_tracklist'];
    final tracksList = <Track>[];
    if (rawTracks is List) {
      for (final item in rawTracks) {
        if (item is Map<String, dynamic>) {
          if (item['track'] is Map<String, dynamic>) {
            tracksList.add(Track.fromJson(item['track'] as Map<String, dynamic>));
          } else {
            tracksList.add(Track.fromJson(item));
          }
        }
      }
    }

    // D6: толерантный разбор.
    final tCount = asIntOrNull(json['track_count']) ?? tracksList.length;
    final totCount = asIntOrNull(json['total_tracks']) ?? tCount;

    return Album(
      id: json['id'] ?? json['album_id'] ?? 0,
      title: asStringOrNull(json['title']) ??
          asStringOrNull(json['name']) ??
          'Без названия',
      artist: asStringOrNull(json['artist']) ??
          asStringOrNull(json['artist_name']) ??
          'Неизвестный исполнитель',
      coverUrl: asStringOrNull(json['cover_url']) ?? asStringOrNull(json['cover']),
      year: asIntOrNull(json['year']) ?? asIntOrNull(json['release_year']),
      trackCount: tCount,
      totalTracks: totCount,
      tracks: tracksList,
    );
  }
}

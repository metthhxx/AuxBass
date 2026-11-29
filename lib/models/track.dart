import 'json_utils.dart';

class Track {
  final int id;
  final String title;
  final String artist;
  final int duration;
  final String? coverUrl;
  final String? albumName;
  final String? fileName;
  /// Идентификатор файла в Telegram. Меняется при перезаливке аудио,
  /// поэтому используется как версия в ключе дискового кэша (см. A10).
  final String? telegramFileId;
  final int playCount;
  bool isLiked;

  Track({
    required this.id,
    required this.title,
    required this.artist,
    required this.duration,
    this.coverUrl,
    this.albumName,
    this.fileName,
    this.telegramFileId,
    this.playCount = 0,
    this.isLiked = false,
  });

  /// Форматированное количество прослушиваний (например: 1.2k, 3.4M или 42)
  String get formattedPlayCount {
    if (playCount >= 1000000) {
      final m = playCount / 1000000.0;
      return '${m.toStringAsFixed(m >= 10 ? 0 : 1)}M';
    } else if (playCount >= 1000) {
      final k = playCount / 1000.0;
      return '${k.toStringAsFixed(k >= 10 ? 0 : 1)}k';
    }
    return playCount.toString();
  }

  /// Полная ссылка на обложку с учетом проксирования внешних ресурсов
  String? get fullCoverUrl {
    if (coverUrl == null || coverUrl!.trim().isEmpty || coverUrl == 'null') return null;
    final s = coverUrl!.trim();
    if (s.startsWith('http://') || s.startsWith('https://')) {
      if (s.startsWith('https://aux.ganj4craft.ru') || s.startsWith('http://aux.ganj4craft.ru')) {
        return s;
      }
      return 'https://aux.ganj4craft.ru/api/images/proxy?url=${Uri.encodeComponent(s)}';
    }
    if (s.startsWith('/')) {
      return 'https://aux.ganj4craft.ru$s';
    }
    return 'https://aux.ganj4craft.ru/$s';
  }

  /// Форматированная длительность (мм:сс)
  String get formattedDuration {
    final minutes = duration ~/ 60;
    final seconds = duration % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  factory Track.fromJson(Map<String, dynamic> json) {
    // D6: толерантный разбор — смена типа на бэкенде не должна ронять список.
    String? cover = asStringOrNull(json['cover_url']);
    String? album = asStringOrNull(json['album_name']);

    if (json['album'] is Map) {
      final albumMap = json['album'] as Map;
      album ??= asStringOrNull(albumMap['name']);
      cover ??= asStringOrNull(albumMap['cover_url']);
    }

    final rawPlayCount = json['play_count'] ?? json['plays'] ?? json['playCount'];
    final parsedPlayCount = asInt(rawPlayCount);

    final rawTitle = asStringOrNull(json['title']);
    final rawArtist = asStringOrNull(json['artist']);

    return Track(
      id: asInt(json['id']),
      title: rawTitle ?? asStringOrNull(json['file_name']) ?? 'Без названия',
      artist: rawArtist ?? 'Неизвестный исполнитель',
      duration: asInt(json['duration']),
      coverUrl: cover,
      albumName: album,
      fileName: asStringOrNull(json['file_name']),
      telegramFileId: asStringOrNull(json['telegram_file_id']),
      playCount: parsedPlayCount,
      isLiked: asBool(json['is_liked']),
    );
  }

  Track copyWith({
    int? id,
    String? title,
    String? artist,
    int? duration,
    String? coverUrl,
    String? albumName,
    String? fileName,
    String? telegramFileId,
    int? playCount,
    bool? isLiked,
  }) {
    return Track(
      id: id ?? this.id,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      duration: duration ?? this.duration,
      coverUrl: coverUrl ?? this.coverUrl,
      albumName: albumName ?? this.albumName,
      fileName: fileName ?? this.fileName,
      telegramFileId: telegramFileId ?? this.telegramFileId,
      playCount: playCount ?? this.playCount,
      isLiked: isLiked ?? this.isLiked,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'artist': artist,
      'duration': duration,
      'cover_url': coverUrl,
      'album_name': albumName,
      'file_name': fileName,
      'telegram_file_id': telegramFileId,
      'play_count': playCount,
      'is_liked': isLiked,
    };
  }
}

import 'json_utils.dart';

class MusicTag {
  final String name;
  final int count;

  MusicTag({
    required this.name,
    this.count = 0,
  });

  factory MusicTag.fromJson(dynamic json) {
    if (json is String) {
      return MusicTag(name: json);
    }
    if (json is Map) {
      // D6: толерантный разбор.
      return MusicTag(
        name: asStringOrNull(json['name']) ?? asStringOrNull(json['tag']) ?? '',
        count: asIntOrNull(json['count']) ?? asIntOrNull(json['track_count']) ?? 0,
      );
    }
    return MusicTag(name: json.toString());
  }
}

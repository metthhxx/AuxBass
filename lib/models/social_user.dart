import 'json_utils.dart';

class SocialUser {
  final int id;
  final String? username;
  final String? firstName;
  final String? lastName;
  final String? customNickname;
  final String? rawDisplayName;
  final String? photoUrl;
  final String? bio;
  final int followersCount;
  final int followingCount;
  final int trackCount;
  final int playlistCount;
  final int albumCount;
  bool isFollowing;
  final bool isMutual;
  final String? channelTitle;

  SocialUser({
    required this.id,
    this.username,
    this.firstName,
    this.lastName,
    this.customNickname,
    this.rawDisplayName,
    this.photoUrl,
    this.bio,
    this.followersCount = 0,
    this.followingCount = 0,
    this.trackCount = 0,
    this.playlistCount = 0,
    this.albumCount = 0,
    this.isFollowing = false,
    this.isMutual = false,
    this.channelTitle,
  });

  String get displayName {
    if (customNickname != null && customNickname!.trim().isNotEmpty) {
      return customNickname!.trim();
    }
    if (rawDisplayName != null &&
        rawDisplayName!.trim().isNotEmpty &&
        !rawDisplayName!.trim().toLowerCase().startsWith('user #') &&
        !rawDisplayName!.trim().toLowerCase().startsWith('пользователь #')) {
      return rawDisplayName!.trim();
    }
    final full = [firstName, lastName]
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .join(' ')
        .trim();
    if (full.isNotEmpty) return full;
    if (username != null && username!.trim().isNotEmpty) {
      return '@${username!.replaceFirst('@', '').trim()}';
    }
    if (rawDisplayName != null && rawDisplayName!.trim().isNotEmpty) {
      return rawDisplayName!.trim();
    }
    return id > 0 ? 'Пользователь #$id' : 'Пользователь';
  }

  /// Полный URL аватара пользователя
  String? get fullAvatarUrl {
    final raw = photoUrl;
    if (raw != null && raw.trim().isNotEmpty) {
      final s = raw.trim();
      if (s != 'null' && s != 'undefined') {
        if (s.startsWith('http://') || s.startsWith('https://')) {
          if (s.contains('t.me/i/userpic')) {
            final regMatch = RegExp(r'/userpic/\d+/([^./?]+)').firstMatch(s);
            final uName = (username != null && username!.trim().isNotEmpty)
                ? username!.replaceFirst('@', '').trim()
                : regMatch?.group(1);
            if (uName != null && uName.isNotEmpty) {
              return 'https://unavatar.io/telegram/$uName';
            }
          }
          return s;
        }
        if (s.startsWith('/')) {
          return 'https://aux.ganj4craft.ru$s';
        }
        return 'https://aux.ganj4craft.ru/$s';
      }
    }

    if (username != null && username!.trim().isNotEmpty) {
      final clean = username!.replaceFirst('@', '').trim();
      if (clean.isNotEmpty) {
        return 'https://unavatar.io/telegram/$clean';
      }
    }
    return null;
  }

  factory SocialUser.fromJson(Map<String, dynamic> rawJson) {
    final Map<String, dynamic> json = (rawJson['user'] is Map<String, dynamic>)
        ? rawJson['user'] as Map<String, dynamic>
        : (rawJson['uploader'] is Map<String, dynamic>)
            ? rawJson['uploader'] as Map<String, dynamic>
            : rawJson;

    final rawName = (json['display_name'] ??
            json['displayName'] ??
            json['name'] ??
            json['nickname'] ??
            json['uploader_name'] ??
            rawJson['display_name'] ??
            rawJson['displayName'] ??
            rawJson['name'] ??
            rawJson['nickname']) as String?;

    final uName = (json['username'] ?? rawJson['username']) as String?;
    final fName = (json['first_name'] ?? json['firstName'] ?? rawJson['first_name']) as String?;
    final lName = (json['last_name'] ?? json['lastName'] ?? rawJson['last_name']) as String?;
    final cNick = (json['custom_nickname'] ?? json['customNickname'] ?? rawJson['custom_nickname']) as String?;
    final pUrl = (json['custom_avatar_url'] ??
        json['customAvatarUrl'] ??
        json['photo_url'] ??
        json['photoUrl'] ??
        json['avatar_url'] ??
        json['avatarUrl'] ??
        json['avatar'] ??
        rawJson['photo_url'] ??
        rawJson['avatar_url'] ??
        rawJson['avatar']) as String?;

    // D6: толерантный разбор — id и счётчики могут прийти строкой.
    return SocialUser(
      id: asIntOrNull(json['id']) ??
          asIntOrNull(json['user_id']) ??
          asIntOrNull(rawJson['id']) ??
          asIntOrNull(rawJson['user_id']) ??
          0,
      username: uName,
      firstName: fName,
      lastName: lName,
      customNickname: cNick,
      rawDisplayName: rawName,
      photoUrl: pUrl,
      bio: asStringOrNull(json['bio'] ?? rawJson['bio']),
      followersCount: asIntOrNull(json['followers_count']) ??
          asIntOrNull(json['followersCount']) ??
          asIntOrNull(rawJson['followers_count']) ??
          0,
      followingCount: asIntOrNull(json['following_count']) ??
          asIntOrNull(json['followingCount']) ??
          asIntOrNull(rawJson['following_count']) ??
          0,
      trackCount: asIntOrNull(json['track_count']) ??
          asIntOrNull(json['trackCount']) ??
          asIntOrNull(json['upload_count']) ??
          asIntOrNull(rawJson['track_count']) ??
          asIntOrNull(rawJson['upload_count']) ??
          0,
      playlistCount: asIntOrNull(json['playlist_count']) ??
          asIntOrNull(json['playlistCount']) ??
          asIntOrNull(rawJson['playlist_count']) ??
          0,
      albumCount: asIntOrNull(json['album_count']) ??
          asIntOrNull(json['albumCount']) ??
          asIntOrNull(rawJson['album_count']) ??
          0,
      isFollowing: asBool(json['is_following']) ||
          asBool(json['isFollowing']) ||
          asBool(rawJson['is_following']),
      isMutual: asBool(json['is_mutual']) ||
          asBool(json['isMutual']) ||
          asBool(rawJson['is_mutual']),
      channelTitle: asStringOrNull(json['channel_title'] ??
          json['channelTitle'] ??
          rawJson['channel_title']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'username': username,
      'first_name': firstName,
      'last_name': lastName,
      'custom_nickname': customNickname,
      'display_name': rawDisplayName,
      'photo_url': photoUrl,
      'bio': bio,
      'followers_count': followersCount,
      'following_count': followingCount,
      'track_count': trackCount,
      'playlist_count': playlistCount,
      'album_count': albumCount,
      'is_following': isFollowing,
      'is_mutual': isMutual,
      'channel_title': channelTitle,
    };
  }
}

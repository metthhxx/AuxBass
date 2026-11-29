import 'json_utils.dart';

class User {
  final int id;
  final String? username;
  final String? firstName;
  final String? lastName;
  final String? photoUrl;
  final String? customAvatarUrl;
  final String? avatarUrl;

  User({
    required this.id,
    this.username,
    this.firstName,
    this.lastName,
    this.photoUrl,
    this.customAvatarUrl,
    this.avatarUrl,
  });

  String get displayName {
    if (firstName != null && firstName!.isNotEmpty) {
      if (lastName != null && lastName!.isNotEmpty) {
        return '$firstName $lastName';
      }
      return firstName!;
    }
    if (username != null && username!.isNotEmpty) {
      return '@$username';
    }
    return 'User #$id';
  }

  /// Полный URL аватара пользователя
  String? get fullAvatarUrl {
    final raw = customAvatarUrl ?? photoUrl ?? avatarUrl;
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

    // Если прямого URL аватара нет в профиле, берем Telegram юзерпик по username через unavatar.io
    if (username != null && username!.isNotEmpty) {
      final clean = username!.replaceFirst('@', '').trim();
      if (clean.isNotEmpty) {
        return 'https://unavatar.io/telegram/$clean';
      }
    }
    return null;
  }

  factory User.fromJson(Map<String, dynamic> json) {
    // D6: толерантный разбор.
    return User(
      id: asInt(json['id']),
      username: asStringOrNull(json['username']),
      firstName: asStringOrNull(json['first_name']),
      lastName: asStringOrNull(json['last_name']),
      photoUrl: asStringOrNull(json['photo_url'] ?? json['photoUrl']),
      customAvatarUrl: asStringOrNull(json['custom_avatar_url'] ?? json['customAvatarUrl']),
      avatarUrl: asStringOrNull(json['avatar_url'] ?? json['avatarUrl'] ?? json['avatar']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'username': username,
      'first_name': firstName,
      'last_name': lastName,
      'photo_url': photoUrl,
      'custom_avatar_url': customAvatarUrl,
      'avatar_url': avatarUrl,
    };
  }
}

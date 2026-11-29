import 'json_utils.dart';
import 'user.dart';

class AuthResponse {
  final String token;
  final User? user;

  AuthResponse({
    required this.token,
    this.user,
  });

  factory AuthResponse.fromJson(Map<String, dynamic> json) {
    // D6: толерантный разбор.
    final rawUser = json['user'];
    return AuthResponse(
      token: asString(json['token']),
      user: rawUser is Map ? User.fromJson(Map<String, dynamic>.from(rawUser)) : null,
    );
  }
}

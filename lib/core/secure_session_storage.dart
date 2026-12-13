import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/auth_models.dart';

/// Persists JWT Bearer token & user profile safely in Android Keystore via `flutter_secure_storage`.
class SecureSessionStorage {
  SecureSessionStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const String _keyToken = 'nhom8_access_token';
  static const String _keyUserJson = 'nhom8_user_profile';
  static const String _keySessionExpiresUtc = 'nhom8_session_expires_utc';

  Future<void> saveSession({
    required String accessToken,
    required UserProfile user,
    required String expiresAtUtc,
  }) async {
    await _storage.write(key: _keyToken, value: accessToken);
    await _storage.write(key: _keyUserJson, value: jsonEncode(user.toJson()));
    await _storage.write(key: _keySessionExpiresUtc, value: expiresAtUtc);
  }

  Future<void> updateUser(UserProfile user) async {
    await _storage.write(key: _keyUserJson, value: jsonEncode(user.toJson()));
  }

  Future<String?> readToken() async {
    try {
      final token = await _storage.read(key: _keyToken);
      if (token == null || token.isEmpty) return null;
      return token;
    } catch (_) {
      return null;
    }
  }

  Future<UserProfile?> readUser() async {
    try {
      final raw = await _storage.read(key: _keyUserJson);
      if (raw == null || raw.isEmpty) return null;
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return UserProfile.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  Future<String?> readExpiresAtUtc() async {
    try {
      return await _storage.read(key: _keySessionExpiresUtc);
    } catch (_) {
      return null;
    }
  }

  Future<void> clear() async {
    try {
      await _storage.delete(key: _keyToken);
      await _storage.delete(key: _keyUserJson);
      await _storage.delete(key: _keySessionExpiresUtc);
    } catch (_) {}
  }
}

import '../core/api_client.dart';
import '../core/secure_session_storage.dart';
import '../models/auth_models.dart';

class AuthRepository {
  AuthRepository({
    required ApiClient apiClient,
    required SecureSessionStorage sessionStorage,
  })  : _apiClient = apiClient,
        _sessionStorage = sessionStorage;

  final ApiClient _apiClient;
  final SecureSessionStorage _sessionStorage;

  Future<AuthResponse> login({
    required String phone,
    required String password,
    String deviceInfo = 'Android - NHOM8 HAIR STUDIO',
  }) async {
    final res = await _apiClient.post<Map<String, dynamic>>(
      '/api/v1/auth/login',
      data: <String, dynamic>{
        'phone': phone.trim(),
        'password': password,
        'deviceInfo': deviceInfo,
      },
    );
    final auth = AuthResponse.fromJson(res.data!);
    await _sessionStorage.saveSession(
      accessToken: auth.accessToken,
      user: auth.user,
      expiresAtUtc: auth.expiresAtUtc,
    );
    return auth;
  }

  Future<AuthResponse> register({
    required String fullName,
    required String phone,
    required String password,
    String deviceInfo = 'Android - NHOM8 HAIR STUDIO',
  }) async {
    final res = await _apiClient.post<Map<String, dynamic>>(
      '/api/v1/auth/register',
      data: <String, dynamic>{
        'fullName': fullName.trim(),
        'phone': phone.trim(),
        'password': password,
        'deviceInfo': deviceInfo,
      },
    );
    final auth = AuthResponse.fromJson(res.data!);
    await _sessionStorage.saveSession(
      accessToken: auth.accessToken,
      user: auth.user,
      expiresAtUtc: auth.expiresAtUtc,
    );
    return auth;
  }

  Future<MeResponse> me() async {
    final res = await _apiClient.get<Map<String, dynamic>>('/api/v1/auth/me');
    final meRes = MeResponse.fromJson(res.data!);
    await _sessionStorage.updateUser(meRes.user);
    return meRes;
  }

  Future<void> logout() async {
    try {
      await _apiClient.post<Map<String, dynamic>>('/api/v1/auth/logout');
    } catch (_) {
      // Best-effort revoke on server; always clear local secure session below.
    } finally {
      await _sessionStorage.clear();
    }
  }
}

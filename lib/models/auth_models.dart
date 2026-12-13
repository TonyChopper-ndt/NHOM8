class UserProfile {
  const UserProfile({
    required this.userId,
    required this.phone,
    required this.fullName,
    required this.role,
    this.email,
  });

  final int userId;
  final String phone;
  final String fullName;
  final String? email;
  final String role;

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      userId: (json['userId'] as num).toInt(),
      phone: (json['phone'] as String?) ?? '',
      fullName: (json['fullName'] as String?) ?? '',
      email: json['email'] as String?,
      role: (json['role'] as String?) ?? 'Customer',
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'userId': userId,
        'phone': phone,
        'fullName': fullName,
        'email': email,
        'role': role,
      };
}

class SessionInfo {
  const SessionInfo({
    required this.sessionId,
    required this.issuedAtUtc,
    required this.expiresAtUtc,
    required this.revokedOldestSession,
    this.deviceInfo,
  });

  final String sessionId;
  final String? deviceInfo;
  final String issuedAtUtc;
  final String expiresAtUtc;
  final bool revokedOldestSession;

  factory SessionInfo.fromJson(Map<String, dynamic> json) {
    return SessionInfo(
      sessionId: (json['sessionId'] as String?) ?? '',
      deviceInfo: json['deviceInfo'] as String?,
      issuedAtUtc: (json['issuedAtUtc'] as String?) ?? '',
      expiresAtUtc: (json['expiresAtUtc'] as String?) ?? '',
      revokedOldestSession: (json['revokedOldestSession'] as bool?) ?? false,
    );
  }
}

class AuthResponse {
  const AuthResponse({
    required this.accessToken,
    required this.tokenType,
    required this.expiresInSeconds,
    required this.expiresAtUtc,
    required this.user,
    required this.session,
  });

  final String accessToken;
  final String tokenType;
  final int expiresInSeconds;
  final String expiresAtUtc;
  final UserProfile user;
  final SessionInfo session;

  factory AuthResponse.fromJson(Map<String, dynamic> json) {
    return AuthResponse(
      accessToken: (json['accessToken'] as String?) ?? '',
      tokenType: (json['tokenType'] as String?) ?? 'Bearer',
      expiresInSeconds: (json['expiresInSeconds'] as num?)?.toInt() ?? 604800,
      expiresAtUtc: (json['expiresAtUtc'] as String?) ?? '',
      user: UserProfile.fromJson(json['user'] as Map<String, dynamic>),
      session: SessionInfo.fromJson(json['session'] as Map<String, dynamic>),
    );
  }
}

class MeResponse {
  const MeResponse({
    required this.user,
    required this.sessionId,
    required this.sessionExpiresAtUtc,
  });

  final UserProfile user;
  final String sessionId;
  final String sessionExpiresAtUtc;

  factory MeResponse.fromJson(Map<String, dynamic> json) {
    return MeResponse(
      user: UserProfile.fromJson(json),
      sessionId: (json['sessionId'] as String?) ?? '',
      sessionExpiresAtUtc: (json['sessionExpiresAtUtc'] as String?) ?? '',
    );
  }
}

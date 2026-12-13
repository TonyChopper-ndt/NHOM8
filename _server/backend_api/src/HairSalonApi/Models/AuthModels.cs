namespace HairSalonApi.Models;

public sealed class RegisterRequest
{
    public string? Phone { get; set; }
    public string? FullName { get; set; }
    public string? Password { get; set; }
    public string? DeviceInfo { get; set; }
}

public sealed class LoginRequest
{
    public string? Phone { get; set; }
    public string? Password { get; set; }
    public string? DeviceInfo { get; set; }
}

public sealed record UserProfile(
    int UserId,
    string Phone,
    string FullName,
    string? Email,
    string Role);

public sealed record SessionInfo(
    Guid SessionId,
    string? DeviceInfo,
    string IssuedAtUtc,
    string ExpiresAtUtc,
    bool RevokedOldestSession);

public sealed record AuthResponse(
    string AccessToken,
    string TokenType,
    int ExpiresInSeconds,
    string ExpiresAtUtc,
    UserProfile User,
    SessionInfo Session);

public sealed record LogoutResponse(
    bool LoggedOut,
    Guid SessionId,
    string Message);

public sealed record MeResponse(
    int UserId,
    string Phone,
    string FullName,
    string? Email,
    string Role,
    Guid SessionId,
    string SessionExpiresAtUtc);

public sealed record UserRecord(
    int UserId,
    string Phone,
    string PasswordHash,
    string FullName,
    string? Email,
    string Role,
    byte FailedLoginCount,
    DateTime? FirstFailedAtUtc,
    DateTime? LockedUntilUtc,
    bool IsActive);

public sealed record SessionValidationRecord(
    Guid SessionId,
    int UserId,
    string Phone,
    string FullName,
    string? Email,
    string Role,
    DateTime ExpiresAtUtc,
    bool IsRevoked,
    bool UserIsActive);

public sealed record CreatedSessionResult(
    DateTime IssuedAtUtc,
    bool RevokedOldestSession);

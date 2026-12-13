using System.Text;
using System.Text.RegularExpressions;
using HairSalonApi.Models;
using HairSalonApi.Repositories;

namespace HairSalonApi.Services;

public interface IAuthService
{
    Task<AuthResponse> RegisterAsync(
        RegisterRequest request,
        string correlationId,
        CancellationToken cancellationToken = default);

    Task<AuthResponse> LoginAsync(
        LoginRequest request,
        string correlationId,
        CancellationToken cancellationToken = default);

    Task<LogoutResponse> LogoutAsync(
        int userId,
        Guid sessionId,
        string correlationId,
        CancellationToken cancellationToken = default);

    Task<MeResponse> GetMeAsync(
        SessionValidationRecord session,
        CancellationToken cancellationToken = default);
}

public sealed partial class AuthService : IAuthService
{
    private const int LockoutThreshold = 5;
    private static readonly TimeSpan LockoutWindow = TimeSpan.FromMinutes(5);
    private static readonly TimeSpan LockoutDuration = TimeSpan.FromMinutes(5);

    private readonly IUserRepository _userRepository;
    private readonly ISessionRepository _sessionRepository;
    private readonly IPasswordHasher _passwordHasher;
    private readonly IJwtTokenService _jwtTokenService;
    private readonly IClockProvider _clock;
    private readonly ISecurityAuditLogger _auditLogger;

    public AuthService(
        IUserRepository userRepository,
        ISessionRepository sessionRepository,
        IPasswordHasher passwordHasher,
        IJwtTokenService jwtTokenService,
        IClockProvider clock,
        ISecurityAuditLogger auditLogger)
    {
        _userRepository = userRepository;
        _sessionRepository = sessionRepository;
        _passwordHasher = passwordHasher;
        _jwtTokenService = jwtTokenService;
        _clock = clock;
        _auditLogger = auditLogger;
    }

    public async Task<AuthResponse> RegisterAsync(
        RegisterRequest request,
        string correlationId,
        CancellationToken cancellationToken = default)
    {
        var phone = NormalizeAndValidatePhone(request.Phone);
        var fullName = NormalizeAndValidateFullName(request.FullName);
        var password = ValidatePassword(request.Password);
        var deviceInfo = NormalizeDeviceInfo(request.DeviceInfo);

        var existing = await _userRepository.GetByPhoneAsync(phone, cancellationToken);
        if (existing is not null)
        {
            _auditLogger.LogAuthRegister(correlationId, phone, success: false, ErrorCodes.PhoneAlreadyExists);
            throw new ApiException(409, ErrorCodes.PhoneAlreadyExists);
        }

        var passwordHash = _passwordHasher.HashPassword(password);
        var utcNow = _clock.UtcNow;

        var createdUser = await _userRepository.CreateCustomerAsync(
            phone, passwordHash, fullName, utcNow, cancellationToken);

        if (createdUser is null)
        {
            _auditLogger.LogAuthRegister(correlationId, phone, success: false, ErrorCodes.PhoneAlreadyExists);
            throw new ApiException(409, ErrorCodes.PhoneAlreadyExists);
        }

        var authResponse = await CreateSessionAndResponseAsync(createdUser, deviceInfo, utcNow, cancellationToken);
        _auditLogger.LogAuthRegister(correlationId, phone, success: true, "REGISTERED");
        return authResponse;
    }

    public async Task<AuthResponse> LoginAsync(
        LoginRequest request,
        string correlationId,
        CancellationToken cancellationToken = default)
    {
        var phone = NormalizeAndValidatePhone(request.Phone);
        var password = ValidatePassword(request.Password);
        var deviceInfo = NormalizeDeviceInfo(request.DeviceInfo);

        var user = await _userRepository.GetByPhoneAsync(phone, cancellationToken);
        if (user is null || !user.IsActive)
        {
            _passwordHasher.RunDummyVerify(password);
            _auditLogger.LogAuthLogin(
                correlationId,
                user?.UserId,
                phone,
                sessionId: null,
                revokedOldestSession: null,
                failedCount: null,
                lockedUntilUtc: null,
                success: false,
                reasonCode: ErrorCodes.InvalidCredentials);
            throw new ApiException(401, ErrorCodes.InvalidCredentials);
        }

        var utcNow = _clock.UtcNow;
        if (user.LockedUntilUtc is not null && user.LockedUntilUtc.Value > utcNow)
        {
            var retryAfter = Math.Max(1, (int)Math.Ceiling((user.LockedUntilUtc.Value - utcNow).TotalSeconds));
            _auditLogger.LogAuthLogin(
                correlationId,
                user.UserId,
                phone,
                sessionId: null,
                revokedOldestSession: null,
                failedCount: user.FailedLoginCount,
                lockedUntilUtc: user.LockedUntilUtc,
                success: false,
                reasonCode: ErrorCodes.AccountLocked);

            throw new ApiException(
                429,
                ErrorCodes.AccountLocked,
                details: new
                {
                    retryAfterSeconds = retryAfter,
                    lockedUntilUtc7 = Utc7Clock.FormatUtc7Iso(user.LockedUntilUtc.Value, _clock.Utc7Offset)
                },
                retryAfterSeconds: retryAfter);
        }

        var verified = _passwordHasher.VerifyPassword(password, user.PasswordHash);
        if (!verified)
        {
            var windowExpired = user.FirstFailedAtUtc is null
                || (utcNow - user.FirstFailedAtUtc.Value) > LockoutWindow
                || (user.LockedUntilUtc is not null && user.LockedUntilUtc.Value <= utcNow);

            byte newFailedCount;
            DateTime newFirstFailedAtUtc;
            DateTime? newLockedUntilUtc;

            if (windowExpired)
            {
                newFailedCount = 1;
                newFirstFailedAtUtc = utcNow;
                newLockedUntilUtc = null;
            }
            else
            {
                newFailedCount = (byte)Math.Min(255, user.FailedLoginCount + 1);
                newFirstFailedAtUtc = user.FirstFailedAtUtc!.Value;
                newLockedUntilUtc = newFailedCount >= LockoutThreshold
                    ? utcNow.Add(LockoutDuration)
                    : null;
            }

            await _userRepository.UpdateFailedLoginAsync(
                user.UserId,
                newFailedCount,
                newFirstFailedAtUtc,
                newLockedUntilUtc,
                utcNow,
                cancellationToken);

            _auditLogger.LogAuthLogin(
                correlationId,
                user.UserId,
                phone,
                sessionId: null,
                revokedOldestSession: null,
                failedCount: newFailedCount,
                lockedUntilUtc: newLockedUntilUtc,
                success: false,
                reasonCode: ErrorCodes.InvalidCredentials);

            throw new ApiException(401, ErrorCodes.InvalidCredentials);
        }

        if (user.FailedLoginCount > 0 || user.FirstFailedAtUtc is not null || user.LockedUntilUtc is not null)
        {
            await _userRepository.ResetFailedLoginAsync(user.UserId, utcNow, cancellationToken);
        }

        var response = await CreateSessionAndResponseAsync(user, deviceInfo, utcNow, cancellationToken);
        _auditLogger.LogAuthLogin(
            correlationId,
            user.UserId,
            phone,
            sessionId: response.Session.SessionId,
            revokedOldestSession: response.Session.RevokedOldestSession,
            failedCount: 0,
            lockedUntilUtc: null,
            success: true,
            reasonCode: "LOGIN_OK");

        return response;
    }

    public async Task<LogoutResponse> LogoutAsync(
        int userId,
        Guid sessionId,
        string correlationId,
        CancellationToken cancellationToken = default)
    {
        await _sessionRepository.RevokeSessionAsync(sessionId, userId, cancellationToken);
        _auditLogger.LogAuthLogout(correlationId, userId, sessionId);

        return new LogoutResponse(
            LoggedOut: true,
            SessionId: sessionId,
            Message: "Đăng xuất thành công.");
    }

    public Task<MeResponse> GetMeAsync(
        SessionValidationRecord session,
        CancellationToken cancellationToken = default)
    {
        var result = new MeResponse(
            UserId: session.UserId,
            Phone: session.Phone,
            FullName: session.FullName,
            Email: session.Email,
            Role: session.Role,
            SessionId: session.SessionId,
            SessionExpiresAtUtc: Utc7Clock.FormatUtcIso(session.ExpiresAtUtc));

        return Task.FromResult(result);
    }

    private async Task<AuthResponse> CreateSessionAndResponseAsync(
        UserRecord user,
        string? deviceInfo,
        DateTime utcNow,
        CancellationToken cancellationToken)
    {
        var sessionId = Guid.NewGuid();
        var jwt = _jwtTokenService.CreateToken(user.UserId, sessionId, user.Role, utcNow);

        var sessionResult = await _sessionRepository.CreateSessionAsync(
            sessionId,
            user.UserId,
            jwt.TokenHash,
            deviceInfo,
            jwt.ExpiresAtUtc,
            cancellationToken);

        return new AuthResponse(
            AccessToken: jwt.AccessToken,
            TokenType: "Bearer",
            ExpiresInSeconds: jwt.ExpiresInSeconds,
            ExpiresAtUtc: Utc7Clock.FormatUtcIso(jwt.ExpiresAtUtc),
            User: new UserProfile(
                UserId: user.UserId,
                Phone: user.Phone,
                FullName: user.FullName,
                Email: user.Email,
                Role: user.Role),
            Session: new SessionInfo(
                SessionId: sessionId,
                DeviceInfo: deviceInfo,
                IssuedAtUtc: Utc7Clock.FormatUtcIso(sessionResult.IssuedAtUtc),
                ExpiresAtUtc: Utc7Clock.FormatUtcIso(jwt.ExpiresAtUtc),
                RevokedOldestSession: sessionResult.RevokedOldestSession));
    }

    public static string NormalizeAndValidatePhone(string? rawPhone)
    {
        var trimmed = rawPhone?.Trim() ?? string.Empty;
        if (!VietnamPhoneRegex().IsMatch(trimmed))
        {
            throw new ApiException(400, ErrorCodes.InvalidPhone);
        }

        return trimmed;
    }

    public static string NormalizeAndValidateFullName(string? rawFullName)
    {
        if (string.IsNullOrWhiteSpace(rawFullName) || rawFullName.Any(char.IsControl))
        {
            throw new ApiException(400, ErrorCodes.InvalidFullName);
        }

        var collapsed = MultiWhitespaceRegex().Replace(rawFullName.Trim(), " ").Normalize(NormalizationForm.FormC);
        if (collapsed.Length is < 2 or > 60)
        {
            throw new ApiException(400, ErrorCodes.InvalidFullName);
        }

        return collapsed;
    }

    public static string ValidatePassword(string? rawPassword)
    {
        if (string.IsNullOrEmpty(rawPassword) || rawPassword.Length > 200)
        {
            throw new ApiException(400, ErrorCodes.InvalidPassword);
        }

        // Never auto-trim password; reject leading or trailing whitespace per bao-mat.md 3.1
        if (!string.Equals(rawPassword, rawPassword.Trim(), StringComparison.Ordinal))
        {
            throw new ApiException(400, ErrorCodes.InvalidPassword);
        }

        var nfc = rawPassword.Normalize(NormalizationForm.FormC);
        if (nfc.Length is < 6 or > 50 || nfc.Any(char.IsControl))
        {
            throw new ApiException(400, ErrorCodes.InvalidPassword);
        }

        return nfc;
    }

    private static string? NormalizeDeviceInfo(string? rawDeviceInfo)
    {
        if (string.IsNullOrWhiteSpace(rawDeviceInfo))
        {
            return null;
        }

        var trimmed = rawDeviceInfo.Trim();
        return trimmed.Length <= 200 ? trimmed : trimmed[..200];
    }

    [GeneratedRegex(@"^0[35789][0-9]{8}$", RegexOptions.CultureInvariant)]
    private static partial Regex VietnamPhoneRegex();

    [GeneratedRegex(@"\s+", RegexOptions.CultureInvariant)]
    private static partial Regex MultiWhitespaceRegex();
}

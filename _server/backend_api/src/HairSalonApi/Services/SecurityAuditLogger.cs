using System.Globalization;

namespace HairSalonApi.Services;

/// <summary>
/// Writes structured security audit events per bao-mat.md Section 7 without ever logging secrets,
/// raw passwords, JWT strings, or X-Demo-Pin values.
/// </summary>
public interface ISecurityAuditLogger
{
    void LogAuthRegister(string correlationId, string? rawPhone, bool success, string reasonCode);

    void LogAuthLogin(
        string correlationId,
        int? userId,
        string? rawPhone,
        Guid? sessionId,
        bool? revokedOldestSession,
        byte? failedCount,
        DateTime? lockedUntilUtc,
        bool success,
        string reasonCode);

    void LogAuthLogout(string correlationId, int userId, Guid sessionId);

    void LogAuthzDenied(
        string correlationId,
        string endpoint,
        string method,
        int statusCode,
        int? userId,
        string remoteIp,
        string reasonCode);

    void LogBookingAction(
        string correlationId,
        int userId,
        long? bookingId,
        int barberId,
        DateTime startTimeUtc,
        string outcome);

    void LogDemoReset(
        string correlationId,
        string remoteIp,
        bool allowed,
        string reasonCode);
}

public sealed class SecurityAuditLogger : ISecurityAuditLogger
{
    private readonly ILogger<SecurityAuditLogger> _logger;
    private readonly IClockProvider _clock;

    public SecurityAuditLogger(ILogger<SecurityAuditLogger> logger, IClockProvider clock)
    {
        _logger = logger;
        _clock = clock;
    }

    public void LogAuthRegister(string correlationId, string? rawPhone, bool success, string reasonCode)
    {
        var ts = _clock.Utc7Now.ToString("yyyy-MM-ddTHH:mm:ss+07:00", CultureInfo.InvariantCulture);
        _logger.LogInformation(
            "AUDIT AUTH_REGISTER TimestampUtc7={TimestampUtc7} CorrelationId={CorrelationId} MaskedPhone={MaskedPhone} Result={Result} ReasonCode={ReasonCode}",
            ts, correlationId, MaskPhone(rawPhone), success ? "SUCCESS" : "FAILED", reasonCode);
    }

    public void LogAuthLogin(
        string correlationId,
        int? userId,
        string? rawPhone,
        Guid? sessionId,
        bool? revokedOldestSession,
        byte? failedCount,
        DateTime? lockedUntilUtc,
        bool success,
        string reasonCode)
    {
        var ts = _clock.Utc7Now.ToString("yyyy-MM-ddTHH:mm:ss+07:00", CultureInfo.InvariantCulture);
        var lockedUtc7 = lockedUntilUtc.HasValue
            ? Utc7Clock.FormatUtc7Iso(lockedUntilUtc.Value, _clock.Utc7Offset)
            : "none";

        _logger.LogInformation(
            "AUDIT AUTH_LOGIN TimestampUtc7={TimestampUtc7} CorrelationId={CorrelationId} UserId={UserId} MaskedPhone={MaskedPhone} SessionId={SessionId} RevokedOldestSession={RevokedOldestSession} FailedCount={FailedCount} LockedUntilUtc7={LockedUntilUtc7} Result={Result} ReasonCode={ReasonCode}",
            ts,
            correlationId,
            userId?.ToString(CultureInfo.InvariantCulture) ?? "none",
            MaskPhone(rawPhone),
            sessionId?.ToString("D") ?? "none",
            revokedOldestSession?.ToString() ?? "false",
            failedCount?.ToString(CultureInfo.InvariantCulture) ?? "0",
            lockedUtc7,
            success ? "SUCCESS" : "FAILED",
            reasonCode);
    }

    public void LogAuthLogout(string correlationId, int userId, Guid sessionId)
    {
        var ts = _clock.Utc7Now.ToString("yyyy-MM-ddTHH:mm:ss+07:00", CultureInfo.InvariantCulture);
        _logger.LogInformation(
            "AUDIT AUTH_LOGOUT TimestampUtc7={TimestampUtc7} CorrelationId={CorrelationId} UserId={UserId} SessionId={SessionId}",
            ts, correlationId, userId, sessionId);
    }

    public void LogAuthzDenied(
        string correlationId,
        string endpoint,
        string method,
        int statusCode,
        int? userId,
        string remoteIp,
        string reasonCode)
    {
        var ts = _clock.Utc7Now.ToString("yyyy-MM-ddTHH:mm:ss+07:00", CultureInfo.InvariantCulture);
        _logger.LogWarning(
            "AUDIT AUTHZ_DENIED TimestampUtc7={TimestampUtc7} CorrelationId={CorrelationId} Endpoint={Endpoint} Method={Method} StatusCode={StatusCode} UserId={UserId} RemoteIp={RemoteIp} ReasonCode={ReasonCode}",
            ts,
            correlationId,
            endpoint,
            method,
            statusCode,
            userId?.ToString(CultureInfo.InvariantCulture) ?? "anonymous",
            remoteIp,
            reasonCode);
    }

    public void LogBookingAction(
        string correlationId,
        int userId,
        long? bookingId,
        int barberId,
        DateTime startTimeUtc,
        string outcome)
    {
        var ts = _clock.Utc7Now.ToString("yyyy-MM-ddTHH:mm:ss+07:00", CultureInfo.InvariantCulture);
        _logger.LogInformation(
            "AUDIT BOOKING_ACTION TimestampUtc7={TimestampUtc7} CorrelationId={CorrelationId} UserId={UserId} BookingId={BookingId} BarberId={BarberId} StartTimeUtc={StartTimeUtc} Outcome={Outcome}",
            ts,
            correlationId,
            userId,
            bookingId?.ToString(CultureInfo.InvariantCulture) ?? "none",
            barberId,
            Utc7Clock.FormatUtcIso(startTimeUtc),
            outcome);
    }

    public void LogDemoReset(
        string correlationId,
        string remoteIp,
        bool allowed,
        string reasonCode)
    {
        var ts = _clock.Utc7Now.ToString("yyyy-MM-ddTHH:mm:ss+07:00", CultureInfo.InvariantCulture);
        if (allowed)
        {
            _logger.LogInformation(
                "AUDIT DEMO_RESET TimestampUtc7={TimestampUtc7} CorrelationId={CorrelationId} RemoteIp={RemoteIp} Allowed=true ReasonCode={ReasonCode}",
                ts, correlationId, remoteIp, reasonCode);
        }
        else
        {
            _logger.LogWarning(
                "AUDIT DEMO_RESET TimestampUtc7={TimestampUtc7} CorrelationId={CorrelationId} RemoteIp={RemoteIp} Allowed=false ReasonCode={ReasonCode}",
                ts, correlationId, remoteIp, reasonCode);
        }
    }

    public static string MaskPhone(string? rawPhone)
    {
        if (string.IsNullOrWhiteSpace(rawPhone))
        {
            return "***";
        }

        var trimmed = rawPhone.Trim();
        if (trimmed.Length < 7)
        {
            return "***";
        }

        return string.Concat(trimmed.AsSpan(0, 3), "***", trimmed.AsSpan(trimmed.Length - 4));
    }
}

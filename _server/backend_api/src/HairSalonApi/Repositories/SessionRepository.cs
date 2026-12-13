using System.Data;
using HairSalonApi.Models;

namespace HairSalonApi.Repositories;

public interface ISessionRepository
{
    Task<CreatedSessionResult> CreateSessionAsync(
        Guid sessionId,
        int userId,
        string tokenHash,
        string? deviceInfo,
        DateTime expiresAtUtc,
        CancellationToken cancellationToken = default);

    Task<SessionValidationRecord?> GetSessionForValidationAsync(
        Guid sessionId,
        int userId,
        CancellationToken cancellationToken = default);

    Task<bool> RevokeSessionAsync(
        Guid sessionId,
        int userId,
        CancellationToken cancellationToken = default);
}

public sealed class SessionRepository : ISessionRepository
{
    private readonly IDbConnectionFactory _connectionFactory;

    public SessionRepository(IDbConnectionFactory connectionFactory)
    {
        _connectionFactory = connectionFactory;
    }

    public async Task<CreatedSessionResult> CreateSessionAsync(
        Guid sessionId,
        int userId,
        string tokenHash,
        string? deviceInfo,
        DateTime expiresAtUtc,
        CancellationToken cancellationToken = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(cancellationToken);
        await using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            DECLARE @ActiveBefore INT = (
                SELECT COUNT(1)
                FROM dbo.UserSessions
                WHERE UserId = @UserId
                  AND IsRevoked = 0
                  AND ExpiresAtUtc > SYSUTCDATETIME()
            );

            EXEC dbo.usp_CreateUserSession
                @SessionId = @SessionId,
                @UserId = @UserId,
                @TokenHash = @TokenHash,
                @DeviceInfo = @DeviceInfo,
                @ExpiresAtUtc = @ExpiresAtUtc;

            SELECT IssuedAtUtc,
                   CASE WHEN @ActiveBefore >= 3 THEN CAST(1 AS BIT) ELSE CAST(0 AS BIT) END AS RevokedOldestSession
            FROM dbo.UserSessions
            WHERE SessionId = @SessionId;
            """;

        cmd.Parameters.Add("@SessionId", SqlDbType.UniqueIdentifier).Value = sessionId;
        cmd.Parameters.Add("@UserId", SqlDbType.Int).Value = userId;
        cmd.Parameters.Add("@TokenHash", SqlDbType.Char, 64).Value = tokenHash;
        cmd.Parameters.Add("@DeviceInfo", SqlDbType.NVarChar, 200).Value =
            string.IsNullOrWhiteSpace(deviceInfo) ? DBNull.Value : deviceInfo;
        cmd.Parameters.Add("@ExpiresAtUtc", SqlDbType.DateTime2).Value = expiresAtUtc;

        await using var reader = await cmd.ExecuteReaderAsync(cancellationToken);
        do
        {
            if (reader.FieldCount == 2
                && string.Equals(reader.GetName(0), "IssuedAtUtc", StringComparison.OrdinalIgnoreCase)
                && await reader.ReadAsync(cancellationToken))
            {
                var issuedAtUtc = DateTime.SpecifyKind(reader.GetDateTime(0), DateTimeKind.Utc);
                var revokedOldest = reader.GetBoolean(1);
                return new CreatedSessionResult(issuedAtUtc, revokedOldest);
            }
        }
        while (await reader.NextResultAsync(cancellationToken));

        return new CreatedSessionResult(DateTime.UtcNow, false);
    }

    public async Task<SessionValidationRecord?> GetSessionForValidationAsync(
        Guid sessionId,
        int userId,
        CancellationToken cancellationToken = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(cancellationToken);
        await using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            SELECT s.SessionId, s.UserId, u.Phone, u.FullName, u.Email, u.Role,
                   s.ExpiresAtUtc, s.IsRevoked, u.IsActive
            FROM dbo.UserSessions s
            INNER JOIN dbo.Users u ON s.UserId = u.UserId
            WHERE s.SessionId = @SessionId
              AND s.UserId = @UserId;
            """;

        cmd.Parameters.Add("@SessionId", SqlDbType.UniqueIdentifier).Value = sessionId;
        cmd.Parameters.Add("@UserId", SqlDbType.Int).Value = userId;

        await using var reader = await cmd.ExecuteReaderAsync(cancellationToken);
        if (!await reader.ReadAsync(cancellationToken))
        {
            return null;
        }

        return new SessionValidationRecord(
            SessionId: reader.GetGuid(0),
            UserId: reader.GetInt32(1),
            Phone: reader.GetString(2),
            FullName: reader.GetString(3),
            Email: reader.IsDBNull(4) ? null : reader.GetString(4),
            Role: reader.GetString(5),
            ExpiresAtUtc: DateTime.SpecifyKind(reader.GetDateTime(6), DateTimeKind.Utc),
            IsRevoked: reader.GetBoolean(7),
            UserIsActive: reader.GetBoolean(8));
    }

    public async Task<bool> RevokeSessionAsync(
        Guid sessionId,
        int userId,
        CancellationToken cancellationToken = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(cancellationToken);
        await using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            UPDATE dbo.UserSessions
            SET IsRevoked = 1,
                RevokedAtUtc = SYSUTCDATETIME()
            WHERE SessionId = @SessionId
              AND UserId = @UserId
              AND IsRevoked = 0;
            """;

        cmd.Parameters.Add("@SessionId", SqlDbType.UniqueIdentifier).Value = sessionId;
        cmd.Parameters.Add("@UserId", SqlDbType.Int).Value = userId;

        var rows = await cmd.ExecuteNonQueryAsync(cancellationToken);
        return rows > 0;
    }
}

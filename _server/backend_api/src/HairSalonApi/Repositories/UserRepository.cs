using System.Data;
using HairSalonApi.Models;
using Microsoft.Data.SqlClient;

namespace HairSalonApi.Repositories;

public interface IUserRepository
{
    Task<UserRecord?> GetByPhoneAsync(string phone, CancellationToken cancellationToken = default);

    Task<UserRecord?> CreateCustomerAsync(
        string phone,
        string passwordHash,
        string fullName,
        DateTime utcNow,
        CancellationToken cancellationToken = default);

    Task UpdateFailedLoginAsync(
        int userId,
        byte failedLoginCount,
        DateTime? firstFailedAtUtc,
        DateTime? lockedUntilUtc,
        DateTime utcNow,
        CancellationToken cancellationToken = default);

    Task ResetFailedLoginAsync(
        int userId,
        DateTime utcNow,
        CancellationToken cancellationToken = default);
}

public sealed class UserRepository : IUserRepository
{
    private readonly IDbConnectionFactory _connectionFactory;

    public UserRepository(IDbConnectionFactory connectionFactory)
    {
        _connectionFactory = connectionFactory;
    }

    public async Task<UserRecord?> GetByPhoneAsync(string phone, CancellationToken cancellationToken = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(cancellationToken);
        await using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            SELECT UserId, Phone, PasswordHash, FullName, Email, Role,
                   FailedLoginCount, FirstFailedAtUtc, LockedUntilUtc, IsActive
            FROM dbo.Users
            WHERE Phone = @Phone;
            """;
        cmd.Parameters.Add("@Phone", SqlDbType.VarChar, 10).Value = phone;

        await using var reader = await cmd.ExecuteReaderAsync(cancellationToken);
        if (!await reader.ReadAsync(cancellationToken))
        {
            return null;
        }

        return new UserRecord(
            UserId: reader.GetInt32(0),
            Phone: reader.GetString(1),
            PasswordHash: reader.GetString(2),
            FullName: reader.GetString(3),
            Email: reader.IsDBNull(4) ? null : reader.GetString(4),
            Role: reader.GetString(5),
            FailedLoginCount: reader.GetByte(6),
            FirstFailedAtUtc: reader.IsDBNull(7) ? null : DateTime.SpecifyKind(reader.GetDateTime(7), DateTimeKind.Utc),
            LockedUntilUtc: reader.IsDBNull(8) ? null : DateTime.SpecifyKind(reader.GetDateTime(8), DateTimeKind.Utc),
            IsActive: reader.GetBoolean(9));
    }

    public async Task<UserRecord?> CreateCustomerAsync(
        string phone,
        string passwordHash,
        string fullName,
        DateTime utcNow,
        CancellationToken cancellationToken = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(cancellationToken);
        await using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            INSERT INTO dbo.Users (Phone, PasswordHash, FullName, Role, IsActive, CreatedAtUtc, UpdatedAtUtc)
            OUTPUT INSERTED.UserId, INSERTED.Phone, INSERTED.PasswordHash, INSERTED.FullName,
                   INSERTED.Email, INSERTED.Role, INSERTED.FailedLoginCount,
                   INSERTED.FirstFailedAtUtc, INSERTED.LockedUntilUtc, INSERTED.IsActive
            VALUES (@Phone, @PasswordHash, @FullName, 'Customer', 1, @UtcNow, @UtcNow);
            """;

        cmd.Parameters.Add("@Phone", SqlDbType.VarChar, 10).Value = phone;
        cmd.Parameters.Add("@PasswordHash", SqlDbType.NVarChar, 100).Value = passwordHash;
        cmd.Parameters.Add("@FullName", SqlDbType.NVarChar, 60).Value = fullName;
        cmd.Parameters.Add("@UtcNow", SqlDbType.DateTime2).Value = utcNow;

        try
        {
            await using var reader = await cmd.ExecuteReaderAsync(cancellationToken);
            if (!await reader.ReadAsync(cancellationToken))
            {
                return null;
            }

            return new UserRecord(
                UserId: reader.GetInt32(0),
                Phone: reader.GetString(1),
                PasswordHash: reader.GetString(2),
                FullName: reader.GetString(3),
                Email: reader.IsDBNull(4) ? null : reader.GetString(4),
                Role: reader.GetString(5),
                FailedLoginCount: reader.GetByte(6),
                FirstFailedAtUtc: reader.IsDBNull(7) ? null : DateTime.SpecifyKind(reader.GetDateTime(7), DateTimeKind.Utc),
                LockedUntilUtc: reader.IsDBNull(8) ? null : DateTime.SpecifyKind(reader.GetDateTime(8), DateTimeKind.Utc),
                IsActive: reader.GetBoolean(9));
        }
        catch (SqlException ex) when (ex.Number is 2601 or 2627)
        {
            return null;
        }
    }

    public async Task UpdateFailedLoginAsync(
        int userId,
        byte failedLoginCount,
        DateTime? firstFailedAtUtc,
        DateTime? lockedUntilUtc,
        DateTime utcNow,
        CancellationToken cancellationToken = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(cancellationToken);
        await using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            UPDATE dbo.Users
            SET FailedLoginCount = @FailedLoginCount,
                FirstFailedAtUtc = @FirstFailedAtUtc,
                LockedUntilUtc   = @LockedUntilUtc,
                UpdatedAtUtc     = @UtcNow
            WHERE UserId = @UserId;
            """;

        cmd.Parameters.Add("@UserId", SqlDbType.Int).Value = userId;
        cmd.Parameters.Add("@FailedLoginCount", SqlDbType.TinyInt).Value = failedLoginCount;
        cmd.Parameters.Add("@FirstFailedAtUtc", SqlDbType.DateTime2).Value =
            firstFailedAtUtc.HasValue ? firstFailedAtUtc.Value : DBNull.Value;
        cmd.Parameters.Add("@LockedUntilUtc", SqlDbType.DateTime2).Value =
            lockedUntilUtc.HasValue ? lockedUntilUtc.Value : DBNull.Value;
        cmd.Parameters.Add("@UtcNow", SqlDbType.DateTime2).Value = utcNow;

        await cmd.ExecuteNonQueryAsync(cancellationToken);
    }

    public async Task ResetFailedLoginAsync(
        int userId,
        DateTime utcNow,
        CancellationToken cancellationToken = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(cancellationToken);
        await using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            UPDATE dbo.Users
            SET FailedLoginCount = 0,
                FirstFailedAtUtc = NULL,
                LockedUntilUtc   = NULL,
                UpdatedAtUtc     = @UtcNow
            WHERE UserId = @UserId;
            """;

        cmd.Parameters.Add("@UserId", SqlDbType.Int).Value = userId;
        cmd.Parameters.Add("@UtcNow", SqlDbType.DateTime2).Value = utcNow;

        await cmd.ExecuteNonQueryAsync(cancellationToken);
    }
}

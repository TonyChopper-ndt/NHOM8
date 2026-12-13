using System.Diagnostics;
using HairSalonApi.Models;

namespace HairSalonApi.Repositories;

public interface IHealthRepository
{
    Task<SqlHealthCheckResult> CheckDatabaseAsync(CancellationToken cancellationToken = default);
}

public sealed class HealthRepository : IHealthRepository
{
    private readonly IDbConnectionFactory _connectionFactory;
    private readonly IConfiguration _configuration;
    private readonly ILogger<HealthRepository> _logger;

    public HealthRepository(
        IDbConnectionFactory connectionFactory,
        IConfiguration configuration,
        ILogger<HealthRepository> logger)
    {
        _connectionFactory = connectionFactory;
        _configuration = configuration;
        _logger = logger;
    }

    public async Task<SqlHealthCheckResult> CheckDatabaseAsync(CancellationToken cancellationToken = default)
    {
        var connStr = _configuration.GetConnectionString("DefaultConnection");
        var sw = Stopwatch.StartNew();

        if (string.IsNullOrWhiteSpace(connStr))
        {
            sw.Stop();
            return new SqlHealthCheckResult(
                Ok: false,
                LatencyMs: sw.ElapsedMilliseconds,
                SeedDataReady: false,
                Message: "Chưa cấu hình chuỗi kết nối SQL Server.");
        }

        try
        {
            await using var conn = await _connectionFactory.OpenConnectionWithTimeoutAsync(2, cancellationToken);
            await using var cmd = conn.CreateCommand();
            cmd.CommandTimeout = 3;
            cmd.CommandText = """
                SELECT
                    1 AS PingOk,
                    (SELECT COUNT(1) FROM dbo.Users WHERE IsActive = 1) AS UsersCount,
                    (SELECT COUNT(1) FROM dbo.Services WHERE IsActive = 1) AS ServicesCount,
                    (SELECT COUNT(1) FROM dbo.Barbers WHERE IsActive = 1) AS BarbersCount;
                """;

            await using var reader = await cmd.ExecuteReaderAsync(cancellationToken);
            var sqlOk = false;
            var seedReady = false;

            if (await reader.ReadAsync(cancellationToken))
            {
                sqlOk = reader.GetInt32(0) == 1;
                var usersCount = reader.GetInt32(1);
                var servicesCount = reader.GetInt32(2);
                var barbersCount = reader.GetInt32(3);
                seedReady = usersCount >= 2 && servicesCount >= 10 && barbersCount >= 5;
            }

            sw.Stop();
            var message = seedReady
                ? "Kết nối SQL Server và dữ liệu mẫu sẵn sàng."
                : "Kết nối SQL Server thành công nhưng dữ liệu mẫu chưa đầy đủ.";

            return new SqlHealthCheckResult(sqlOk, sw.ElapsedMilliseconds, seedReady, message);
        }
        catch (Exception ex)
        {
            sw.Stop();
            _logger.LogWarning(ex, "Health check SQL Server failed.");
            return new SqlHealthCheckResult(
                Ok: false,
                LatencyMs: sw.ElapsedMilliseconds,
                SeedDataReady: false,
                Message: "Không kết nối được tới SQL Server. Vui lòng khởi động lại dịch vụ SQL Server trên máy tính.");
        }
    }
}

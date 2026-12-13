using System.Diagnostics;
using System.Globalization;
using HairSalonApi.Config;
using HairSalonApi.Models;
using HairSalonApi.Repositories;
using Microsoft.Extensions.Options;

namespace HairSalonApi.Services;

public interface IHealthService
{
    Task<HealthResponse> GetHealthAsync(CancellationToken cancellationToken = default);
}

public sealed class HealthService : IHealthService
{
    private readonly IHealthRepository _healthRepository;
    private readonly IClockProvider _clock;
    private readonly DemoOptions _demoOptions;

    public HealthService(
        IHealthRepository healthRepository,
        IClockProvider clock,
        IOptions<DemoOptions> demoOptions)
    {
        _healthRepository = healthRepository;
        _clock = clock;
        _demoOptions = demoOptions.Value;
    }

    public async Task<HealthResponse> GetHealthAsync(CancellationToken cancellationToken = default)
    {
        var apiStopwatch = Stopwatch.StartNew();
        var sqlResult = await _healthRepository.CheckDatabaseAsync(cancellationToken);
        apiStopwatch.Stop();

        var utcNow = _clock.UtcNow;
        var utc7Now = _clock.Utc7Now;

        return new HealthResponse(
            OverallStatus: sqlResult.Ok ? "healthy" : "degraded",
            Api: new ApiHealthStatus(
                Status: "up",
                Ok: true,
                LatencyMs: apiStopwatch.ElapsedMilliseconds,
                Version: "1.0.0-c1"),
            SqlServer: new SqlServerHealthStatus(
                Status: sqlResult.Ok ? "up" : "down",
                Ok: sqlResult.Ok,
                LatencyMs: sqlResult.LatencyMs,
                SeedDataReady: sqlResult.SeedDataReady,
                Message: sqlResult.Message),
            DemoMode: _demoOptions.Enabled,
            ServerTimeUtc: utcNow.ToString("yyyy-MM-ddTHH:mm:ssZ", CultureInfo.InvariantCulture),
            ServerTimeUtc7: utc7Now.ToString("yyyy-MM-ddTHH:mm:ss+07:00", CultureInfo.InvariantCulture));
    }
}

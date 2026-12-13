namespace HairSalonApi.Models;

public sealed record ApiHealthStatus(
    string Status,
    bool Ok,
    long LatencyMs,
    string Version);

public sealed record SqlServerHealthStatus(
    string Status,
    bool Ok,
    long LatencyMs,
    bool SeedDataReady,
    string Message);

public sealed record HealthResponse(
    string OverallStatus,
    ApiHealthStatus Api,
    SqlServerHealthStatus SqlServer,
    bool DemoMode,
    string ServerTimeUtc,
    string ServerTimeUtc7);

public sealed record SqlHealthCheckResult(
    bool Ok,
    long LatencyMs,
    bool SeedDataReady,
    string Message);

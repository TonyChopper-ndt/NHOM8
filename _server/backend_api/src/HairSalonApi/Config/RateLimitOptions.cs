namespace HairSalonApi.Config;

/// <summary>
/// Strongly-typed rate limiting policy options.
/// </summary>
public sealed class RateLimitOptions
{
    public const string SectionName = "RateLimiting";

    public int LoginPermitLimit { get; set; } = 20;
    public int LoginWindowSeconds { get; set; } = 60;
    public int RegisterPermitLimit { get; set; } = 10;
    public int RegisterWindowSeconds { get; set; } = 60;
    public int BookingsPermitLimit { get; set; } = 20;
    public int BookingsWindowSeconds { get; set; } = 60;
    public int DemoResetPermitLimit { get; set; } = 5;
    public int DemoResetWindowSeconds { get; set; } = 300;
}

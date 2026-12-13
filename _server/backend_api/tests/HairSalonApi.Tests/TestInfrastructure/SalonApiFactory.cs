using System.Net;
using HairSalonApi.Repositories;
using HairSalonApi.Services;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Data.SqlClient;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Xunit;

namespace HairSalonApi.Tests.TestInfrastructure;

public sealed class TestClockProvider : IClockProvider
{
    private DateTime? _overriddenUtc;

    public TimeSpan Utc7Offset => TimeSpan.FromHours(7);
    public bool IsOverridden => _overriddenUtc.HasValue;

    public DateTime UtcNow
    {
        get
        {
            var dt = _overriddenUtc ?? DateTime.UtcNow;
            return new DateTime(dt.Year, dt.Month, dt.Day, dt.Hour, dt.Minute, dt.Second, DateTimeKind.Utc);
        }
    }

    public DateTimeOffset Utc7Now => new DateTimeOffset(UtcNow, TimeSpan.Zero).ToOffset(Utc7Offset);
    public DateOnly TodayLocal => DateOnly.FromDateTime(Utc7Now.DateTime);

    public void SetUtc7Now(DateTimeOffset utc7DateTime) =>
        _overriddenUtc = DateTime.SpecifyKind(utc7DateTime.UtcDateTime, DateTimeKind.Utc);

    public void Advance(TimeSpan delta)
    {
        var current = UtcNow;
        _overriddenUtc = DateTime.SpecifyKind(current.Add(delta), DateTimeKind.Utc);
    }

    public void ResetToRealClock() => _overriddenUtc = null;
}

internal sealed class TestRemoteIpStartupFilter : IStartupFilter
{
    public const string IpOverrideHeader = "X-Test-Client-Ip";

    public Action<IApplicationBuilder> Configure(Action<IApplicationBuilder> next)
    {
        return app =>
        {
            app.Use(async (context, nxt) =>
            {
                if (context.Request.Headers.TryGetValue(IpOverrideHeader, out var values)
                    && IPAddress.TryParse(values.FirstOrDefault(), out var customIp))
                {
                    context.Connection.RemoteIpAddress = customIp;
                }
                else
                {
                    context.Connection.RemoteIpAddress ??= IPAddress.Loopback;
                }

                await nxt();
            });

            next(app);
        };
    }
}

public sealed class SalonApiFactory : WebApplicationFactory<Program>, IAsyncLifetime
{
    public const string TestConnectionString =
        "Server=.\\SQLEXPRESS;Database=SalonBookingDB;Integrated Security=True;TrustServerCertificate=True;";

    public const string TestJwtSecret =
        "test-only-signing-secret-key-256bit-minimum-0123456789abcdef01234";

    public const string TestDemoPin = "2026";

    private readonly bool _demoEnabled;
    private readonly int _demoResetPermitLimit;
    private readonly int _loginPermitLimit;
    private readonly int _registerPermitLimit;
    private readonly int _bookingsPermitLimit;

    public string LogDirectory { get; } = Path.Combine(
        Path.GetTempPath(),
        "HairSalonApiTests",
        Guid.NewGuid().ToString("N"));

    public TestClockProvider Clock { get; } = new();

    public SalonApiFactory()
        : this(demoEnabled: true, demoResetPermitLimit: 5, loginPermitLimit: 100, registerPermitLimit: 100, bookingsPermitLimit: 100)
    {
    }

    internal SalonApiFactory(
        bool demoEnabled,
        int demoResetPermitLimit = 5,
        int loginPermitLimit = 100,
        int registerPermitLimit = 100,
        int bookingsPermitLimit = 100)
    {
        _demoEnabled = demoEnabled;
        _demoResetPermitLimit = demoResetPermitLimit;
        _loginPermitLimit = loginPermitLimit;
        _registerPermitLimit = registerPermitLimit;
        _bookingsPermitLimit = bookingsPermitLimit;
    }

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.UseEnvironment("Development");
        builder.ConfigureAppConfiguration((_, config) =>
        {
            config.AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["ConnectionStrings:DefaultConnection"] = TestConnectionString,
                ["Jwt:Issuer"] = "HairSalonApi",
                ["Jwt:Audience"] = "HairSalonMobile",
                ["Jwt:ExpiryDays"] = "7",
                ["Jwt:Secret"] = TestJwtSecret,
                ["DemoMode:Enabled"] = _demoEnabled ? "true" : "false",
                ["DemoMode:ResetPin"] = TestDemoPin,
                ["Logging:LogDirectory"] = LogDirectory,
                ["RateLimiting:DemoResetPermitLimit"] = _demoResetPermitLimit.ToString(),
                ["RateLimiting:LoginPermitLimit"] = _loginPermitLimit.ToString(),
                ["RateLimiting:RegisterPermitLimit"] = _registerPermitLimit.ToString(),
                ["RateLimiting:BookingsPermitLimit"] = _bookingsPermitLimit.ToString()
            });
        });

        builder.ConfigureServices(services =>
        {
            services.RemoveAll<IClockProvider>();
            services.AddSingleton<IClockProvider>(Clock);
            services.AddTransient<IStartupFilter, TestRemoteIpStartupFilter>();
        });
    }

    public async Task ResetDatabaseAsync()
    {
        using var scope = Services.CreateScope();
        var demoRepo = scope.ServiceProvider.GetRequiredService<IDemoRepository>();
        await demoRepo.ResetDemoDataAsync();
    }

    public static async Task<SqlConnection> OpenDirectSqlAsync()
    {
        var conn = new SqlConnection(TestConnectionString);
        await conn.OpenAsync();
        return conn;
    }

    public async Task InitializeAsync()
    {
        await ResetDatabaseAsync();
    }

    public new async Task DisposeAsync()
    {
        try
        {
            await ResetDatabaseAsync();
        }
        catch
        {
            // Ignore cleanup failure during teardown
        }

        await base.DisposeAsync();

        try
        {
            if (Directory.Exists(LogDirectory))
            {
                Directory.Delete(LogDirectory, recursive: true);
            }
        }
        catch
        {
            // Ignore file lock cleanup failure
        }
    }
}

[CollectionDefinition("SalonBookingIntegration")]
public sealed class SalonBookingCollection : ICollectionFixture<SalonApiFactory>
{
}

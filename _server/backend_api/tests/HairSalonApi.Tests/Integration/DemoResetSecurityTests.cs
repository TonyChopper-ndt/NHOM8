using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using HairSalonApi.Models;
using HairSalonApi.Tests.TestInfrastructure;
using Xunit;

namespace HairSalonApi.Tests.Integration;

[Collection("SalonBookingIntegration")]
public sealed class DemoResetSecurityTests
{
    private readonly SalonApiFactory _factory;

    public DemoResetSecurityTests(SalonApiFactory factory)
    {
        _factory = factory;
    }

    [Fact]
    public async Task DemoReset_ShouldReturn403_WhenAnyOf3LayersFails_And429After5Attempts_YC030()
    {
        await _factory.ResetDatabaseAsync();

        // Layer 1: DemoMode=false -> 403 DEMO_MODE_DISABLED
        await using (var disabledFactory = new SalonApiFactory(demoEnabled: false))
        using (var client = disabledFactory.CreateClient())
        {
            using var req = new HttpRequestMessage(HttpMethod.Post, "/api/v1/demo/reset");
            req.Headers.Add("X-Demo-Pin", SalonApiFactory.TestDemoPin);
            var resp = await client.SendAsync(req);
            Assert.Equal(HttpStatusCode.Forbidden, resp.StatusCode);
            var err = await resp.Content.ReadFromJsonAsync<ErrorResponse>();
            Assert.Equal(ErrorCodes.DemoModeDisabled, err?.Code);
        }

        // Layer 2 & Layer 3 & Rate-limit in dedicated factory (5 req / 5 min limit)
        await using var rateLimitedFactory = new SalonApiFactory(demoEnabled: true, demoResetPermitLimit: 5);
        using var rlClient = rateLimitedFactory.CreateClient();

        // Get a normal customer JWT to ensure customer JWT without PIN still gets 403
        var loginResp = await rlClient.PostAsJsonAsync("/api/v1/auth/login", new
        {
            phone = "0912345678",
            password = "Salon@2026"
        });
        var auth = await loginResp.Content.ReadFromJsonAsync<AuthResponse>();
        Assert.NotNull(auth);

        // Layer 2: Non-loopback IP -> 403 DEMO_LOOPBACK_ONLY
        using (var req = new HttpRequestMessage(HttpMethod.Post, "/api/v1/demo/reset"))
        {
            req.Headers.Add(TestRemoteIpStartupFilter.IpOverrideHeader, "203.0.113.50");
            req.Headers.Add("X-Demo-Pin", SalonApiFactory.TestDemoPin);
            var resp = await rlClient.SendAsync(req);
            Assert.Equal(HttpStatusCode.Forbidden, resp.StatusCode);
            var err = await resp.Content.ReadFromJsonAsync<ErrorResponse>();
            Assert.Equal(ErrorCodes.DemoLoopbackOnly, err?.Code);
        }

        // Layer 3a: Missing X-Demo-Pin (even with Customer JWT) -> 403 DEMO_PIN_INVALID
        using (var req = new HttpRequestMessage(HttpMethod.Post, "/api/v1/demo/reset"))
        {
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", auth.AccessToken);
            var resp = await rlClient.SendAsync(req);
            Assert.Equal(HttpStatusCode.Forbidden, resp.StatusCode);
            Assert.Contains("no-store", resp.Headers.CacheControl?.ToString() ?? string.Empty);
            var err = await resp.Content.ReadFromJsonAsync<ErrorResponse>();
            Assert.Equal(ErrorCodes.DemoPinInvalid, err?.Code);
        }

        // Layer 3b: Wrong X-Demo-Pin (4 more attempts from 127.0.0.1 -> total 5 requests from 127.0.0.1) -> 403 DEMO_PIN_INVALID
        for (var i = 0; i < 4; i++)
        {
            using var req = new HttpRequestMessage(HttpMethod.Post, "/api/v1/demo/reset");
            req.Headers.Add("X-Demo-Pin", "9999");
            var resp = await rlClient.SendAsync(req);
            Assert.Equal(HttpStatusCode.Forbidden, resp.StatusCode);
            var err = await resp.Content.ReadFromJsonAsync<ErrorResponse>();
            Assert.Equal(ErrorCodes.DemoPinInvalid, err?.Code);
        }

        // 6th request from 127.0.0.1 within 5 minutes -> 429 RATE_LIMIT_EXCEEDED
        using (var req = new HttpRequestMessage(HttpMethod.Post, "/api/v1/demo/reset"))
        {
            req.Headers.Add("X-Demo-Pin", SalonApiFactory.TestDemoPin);
            var resp = await rlClient.SendAsync(req);
            Assert.Equal(HttpStatusCode.TooManyRequests, resp.StatusCode);
            Assert.True(resp.Headers.Contains("Retry-After"));
            var err = await resp.Content.ReadFromJsonAsync<ErrorResponse>();
            Assert.Equal(ErrorCodes.RateLimitExceeded, err?.Code);
        }
    }

    [Fact]
    public async Task DemoReset_ShouldRestoreCleanSeedData_AndLogsMustNotContainSecrets_YC030_YC034()
    {
        await _factory.ResetDatabaseAsync();
        await using var cleanFactory = new SalonApiFactory(demoEnabled: true, demoResetPermitLimit: 5);
        using var client = cleanFactory.CreateClient();

        // Create extra customer + booking + modify service price
        var regResp = await client.PostAsJsonAsync("/api/v1/auth/register", new
        {
            phone = "0983334455",
            fullName = "Khách Tạm Demo",
            password = "TempPassword@2026"
        });
        Assert.Equal(HttpStatusCode.Created, regResp.StatusCode);
        var auth = await regResp.Content.ReadFromJsonAsync<AuthResponse>();
        Assert.NotNull(auth);

        var tomorrow = DateOnly.FromDateTime(DateTimeOffset.UtcNow.ToOffset(TimeSpan.FromHours(7)).DateTime).AddDays(1);
        using (var bookReq = new HttpRequestMessage(HttpMethod.Post, "/api/v1/bookings"))
        {
            bookReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", auth.AccessToken);
            bookReq.Content = JsonContent.Create(new
            {
                barberId = 5,
                serviceId = 1,
                startTime = $"{tomorrow:yyyy-MM-dd}T11:00:00+07:00"
            });
            var bookResp = await client.SendAsync(bookReq);
            Assert.Equal(HttpStatusCode.Created, bookResp.StatusCode);
        }

        // Call POST /api/v1/demo/reset with all 3 layers satisfied
        using (var resetReq = new HttpRequestMessage(HttpMethod.Post, "/api/v1/demo/reset"))
        {
            resetReq.Headers.Add("X-Demo-Pin", SalonApiFactory.TestDemoPin);
            var resetResp = await client.SendAsync(resetReq);
            Assert.Equal(HttpStatusCode.OK, resetResp.StatusCode);
            Assert.Contains("no-store", resetResp.Headers.CacheControl?.ToString() ?? string.Empty);

            var resetBody = await resetResp.Content.ReadFromJsonAsync<DemoResetResponse>();
            Assert.NotNull(resetBody);
            Assert.True(resetBody.Reset);
            Assert.Equal(2, resetBody.Counts.Users);
            Assert.Equal(10, resetBody.Counts.Services);
            Assert.Equal(5, resetBody.Counts.Barbers);
            Assert.Equal(35, resetBody.Counts.BarberSchedules);
            Assert.Equal(5, resetBody.Counts.Bookings);
        }

        // Verify extra user cannot log in anymore & revoked session returns 401
        using (var meReq = new HttpRequestMessage(HttpMethod.Get, "/api/v1/auth/me"))
        {
            meReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", auth.AccessToken);
            var meResp = await client.SendAsync(meReq);
            Assert.Equal(HttpStatusCode.Unauthorized, meResp.StatusCode);
        }

        // Verify rolling audit log contains UTC+7 events and ZERO passwords, JWTs, or PINs
        var logFile = Directory.GetFiles(cleanFactory.LogDirectory, "api-*.log")
            .OrderByDescending(File.GetLastWriteTimeUtc)
            .FirstOrDefault();
        Assert.True(logFile is not null && File.Exists(logFile), $"Expected rolling log file in {cleanFactory.LogDirectory}");
        using var logStream = new FileStream(logFile!, FileMode.Open, FileAccess.Read, FileShare.ReadWrite);
        using var logReader = new StreamReader(logStream);
        var logContent = await logReader.ReadToEndAsync();

        Assert.Contains("+07:00", logContent);
        Assert.Contains("AUTH_REGISTER", logContent);
        Assert.Contains("BOOKING_ACTION", logContent);
        Assert.Contains("DEMO_RESET", logContent);
        Assert.DoesNotContain("TempPassword@2026", logContent);
        Assert.DoesNotContain("Salon@2026", logContent);
        Assert.DoesNotContain("eyJ", logContent);
        Assert.DoesNotContain("X-Demo-Pin", logContent);
    }
}

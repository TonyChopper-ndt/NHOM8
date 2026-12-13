using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text;
using System.Text.Json;
using HairSalonApi.Models;
using HairSalonApi.Tests.TestInfrastructure;
using Xunit;

namespace HairSalonApi.Tests.Integration;

[Collection("SalonBookingIntegration")]
public sealed class HealthAndCatalogTests
{
    private readonly SalonApiFactory _factory;

    public HealthAndCatalogTests(SalonApiFactory factory)
    {
        _factory = factory;
    }

    [Fact]
    public async Task Health_ShouldReturnHealthyAndSeedDataReady_WithSecurityHeaders_YC034()
    {
        await _factory.ResetDatabaseAsync();
        using var client = _factory.CreateClient();

        // Warm up once, then verify latency < 150ms
        var warmResp = await client.GetAsync("/api/v1/health");
        Assert.Equal(HttpStatusCode.OK, warmResp.StatusCode);

        var response = await client.GetAsync("/api/v1/health");
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);

        Assert.Equal("nosniff", response.Headers.GetValues("X-Content-Type-Options").Single());
        Assert.Equal("DENY", response.Headers.GetValues("X-Frame-Options").Single());
        Assert.Equal("no-referrer", response.Headers.GetValues("Referrer-Policy").Single());
        Assert.True(response.Headers.Contains("X-Correlation-Id"));

        var health = await response.Content.ReadFromJsonAsync<HealthResponse>();
        Assert.NotNull(health);
        Assert.Equal("healthy", health.OverallStatus);
        Assert.True(health.Api.Ok);
        Assert.True(health.SqlServer.Ok);
        Assert.True(health.SqlServer.SeedDataReady);
        Assert.True(health.DemoMode);
        Assert.True(health.Api.LatencyMs < 150, $"Expected < 150ms, actual {health.Api.LatencyMs}ms");
    }

    [Fact]
    public async Task CatalogEndpoints_ShouldRequireJwt_AndReturn10ServicesAnd5Barbers_YC012_YC013()
    {
        await _factory.ResetDatabaseAsync();
        using var client = _factory.CreateClient();

        // Unauthorized without token
        var unauthServices = await client.GetAsync("/api/v1/services");
        Assert.Equal(HttpStatusCode.Unauthorized, unauthServices.StatusCode);

        var unauthBarbers = await client.GetAsync("/api/v1/barbers");
        Assert.Equal(HttpStatusCode.Unauthorized, unauthBarbers.StatusCode);

        // Login with seed user
        var loginResp = await client.PostAsJsonAsync("/api/v1/auth/login", new
        {
            phone = "0912345678",
            password = "Salon@2026"
        });
        Assert.Equal(HttpStatusCode.OK, loginResp.StatusCode);
        var auth = await loginResp.Content.ReadFromJsonAsync<AuthResponse>();
        Assert.NotNull(auth);

        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", auth.AccessToken);

        var servicesResp = await client.GetAsync("/api/v1/services");
        Assert.Equal(HttpStatusCode.OK, servicesResp.StatusCode);
        var services = await servicesResp.Content.ReadFromJsonAsync<PagedResponse<ServiceItem>>();
        Assert.NotNull(services);
        Assert.Equal(10, services.Items.Count);
        Assert.Equal(10, services.Pagination.TotalItems);
        Assert.Equal(120000L, services.Items[0].Price);
        Assert.Equal(45, services.Items[0].DurationMinutes);

        var barbersResp = await client.GetAsync("/api/v1/barbers");
        Assert.Equal(HttpStatusCode.OK, barbersResp.StatusCode);
        var barbers = await barbersResp.Content.ReadFromJsonAsync<PagedResponse<BarberItem>>();
        Assert.NotNull(barbers);
        Assert.Equal(5, barbers.Items.Count);
        Assert.Equal(5, barbers.Pagination.TotalItems);
    }

    [Fact]
    public async Task RequestOver64Kb_ShouldBeRejectedWithUnifiedErrorEnvelope_YC027()
    {
        using var client = _factory.CreateClient();
        var oversizedNotes = new string('A', 70_000);
        var body = JsonSerializer.Serialize(new
        {
            phone = "0912345678",
            password = "Salon@2026",
            deviceInfo = oversizedNotes
        });

        using var content = new StringContent(body, Encoding.UTF8, "application/json");
        var resp = await client.PostAsync("/api/v1/auth/login", content);

        Assert.Equal(HttpStatusCode.RequestEntityTooLarge, resp.StatusCode);
        var error = await resp.Content.ReadFromJsonAsync<ErrorResponse>();
        Assert.NotNull(error);
        Assert.Equal(ErrorCodes.PayloadTooLarge, error.Code);
        Assert.False(string.IsNullOrWhiteSpace(error.TraceId));
    }
}

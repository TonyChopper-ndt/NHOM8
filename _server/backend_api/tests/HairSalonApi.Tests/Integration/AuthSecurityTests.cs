using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using HairSalonApi.Models;
using HairSalonApi.Tests.TestInfrastructure;
using Microsoft.Data.SqlClient;
using Xunit;

namespace HairSalonApi.Tests.Integration;

[Collection("SalonBookingIntegration")]
public sealed class AuthSecurityTests
{
    private readonly SalonApiFactory _factory;

    public AuthSecurityTests(SalonApiFactory factory)
    {
        _factory = factory;
    }

    [Fact]
    public async Task Register_ShouldForceCustomerRole_RejectDuplicatePhone_AndSupportUtf8Over72Bytes_YC008_YC009_YC010()
    {
        await _factory.ResetDatabaseAsync();
        using var client = _factory.CreateClient();

        var longUtf8Password = new string('á', 40); // 80 bytes UTF-8
        var regResp = await client.PostAsJsonAsync("/api/v1/auth/register", new
        {
            phone = "0987654321",
            fullName = "  Lê   Minh   Hoàng ",
            password = longUtf8Password,
            role = "Manager", // Mass assignment attempt must be ignored
            deviceInfo = "Pixel 7 - Android 14"
        });

        Assert.Equal(HttpStatusCode.Created, regResp.StatusCode);
        Assert.Contains("no-store", regResp.Headers.CacheControl?.ToString() ?? string.Empty);

        var auth = await regResp.Content.ReadFromJsonAsync<AuthResponse>();
        Assert.NotNull(auth);
        Assert.Equal("Bearer", auth.TokenType);
        Assert.Equal(604800, auth.ExpiresInSeconds);
        Assert.Equal("Customer", auth.User.Role);
        Assert.Equal("Lê Minh Hoàng", auth.User.FullName);

        // Verify role and BCrypt hash directly in SQL Server
        await using (var conn = await SalonApiFactory.OpenDirectSqlAsync())
        await using (var cmd = conn.CreateCommand())
        {
            cmd.CommandText = "SELECT Role, PasswordHash FROM dbo.Users WHERE Phone = '0987654321';";
            await using var reader = await cmd.ExecuteReaderAsync();
            Assert.True(await reader.ReadAsync());
            Assert.Equal("Customer", reader.GetString(0));
            Assert.StartsWith("$2", reader.GetString(1));
        }

        // Duplicate phone -> 409 PHONE_ALREADY_EXISTS
        var dupResp = await client.PostAsJsonAsync("/api/v1/auth/register", new
        {
            phone = "0987654321",
            fullName = "Người Khác",
            password = "Password@123"
        });
        Assert.Equal(HttpStatusCode.Conflict, dupResp.StatusCode);
        var dupErr = await dupResp.Content.ReadFromJsonAsync<ErrorResponse>();
        Assert.NotNull(dupErr);
        Assert.Equal(ErrorCodes.PhoneAlreadyExists, dupErr.Code);

        // Login with exact 40 x 'á' -> 200 OK
        var okLogin = await client.PostAsJsonAsync("/api/v1/auth/login", new
        {
            phone = "0987654321",
            password = longUtf8Password
        });
        Assert.Equal(HttpStatusCode.OK, okLogin.StatusCode);

        // Login with 39 x 'á' + 'à' (differs past byte 72) -> 401 INVALID_CREDENTIALS
        var wrongTail = new string('á', 39) + 'à';
        var badLogin = await client.PostAsJsonAsync("/api/v1/auth/login", new
        {
            phone = "0987654321",
            password = wrongTail
        });
        Assert.Equal(HttpStatusCode.Unauthorized, badLogin.StatusCode);
    }

    [Fact]
    public async Task Login_ShouldLockAfter5WrongAttempts_PersistAcrossRestart_AndUnlockAfter5Minutes_YC009()
    {
        await _factory.ResetDatabaseAsync();
        _factory.Clock.SetUtc7Now(new DateTimeOffset(2026, 12, 10, 10, 0, 0, TimeSpan.FromHours(7)));
        try
        {
            using var client = _factory.CreateClient();

            // SQL injection attempt must be rejected safely and Users table preserved
            var sqliResp = await client.PostAsJsonAsync("/api/v1/auth/login", new
            {
                phone = "' OR '1'='1",
                password = "Salon@2026"
            });
            Assert.Equal(HttpStatusCode.BadRequest, sqliResp.StatusCode);
            var sqliErr = await sqliResp.Content.ReadFromJsonAsync<ErrorResponse>();
            Assert.Equal(ErrorCodes.InvalidPhone, sqliErr?.Code);

            // 5 wrong password attempts on seed user #2
            for (var i = 0; i < 5; i++)
            {
                var wrongResp = await client.PostAsJsonAsync("/api/v1/auth/login", new
                {
                    phone = "0901000002",
                    password = "WrongPassword1"
                });
                Assert.Equal(HttpStatusCode.Unauthorized, wrongResp.StatusCode);
            }

            // 6th attempt even with CORRECT password must return 429 ACCOUNT_LOCKED
            var lockedResp = await client.PostAsJsonAsync("/api/v1/auth/login", new
            {
                phone = "0901000002",
                password = "Salon@2026"
            });
            Assert.Equal(HttpStatusCode.TooManyRequests, lockedResp.StatusCode);
            Assert.True(lockedResp.Headers.TryGetValues("Retry-After", out var retryVals));
            Assert.True(int.Parse(retryVals.Single()) > 0);
            var lockedErr = await lockedResp.Content.ReadFromJsonAsync<ErrorResponse>();
            Assert.NotNull(lockedErr);
            Assert.Equal(ErrorCodes.AccountLocked, lockedErr.Code);

            // Simulate API restart with a fresh WebApplicationFactory: lock state persists in SQL Server
            await using var restartedFactory = new SalonApiFactory();
            restartedFactory.Clock.SetUtc7Now(new DateTimeOffset(2026, 12, 10, 10, 2, 0, TimeSpan.FromHours(7)));
            using var restartedClient = restartedFactory.CreateClient();

            var stillLockedResp = await restartedClient.PostAsJsonAsync("/api/v1/auth/login", new
            {
                phone = "0901000002",
                password = "Salon@2026"
            });
            Assert.Equal(HttpStatusCode.TooManyRequests, stillLockedResp.StatusCode);

            // Advance clock past 5 minutes -> login succeeds and resets failed count
            restartedFactory.Clock.SetUtc7Now(new DateTimeOffset(2026, 12, 10, 10, 5, 1, TimeSpan.FromHours(7)));
            var unlockedResp = await restartedClient.PostAsJsonAsync("/api/v1/auth/login", new
            {
                phone = "0901000002",
                password = "Salon@2026"
            });
            Assert.Equal(HttpStatusCode.OK, unlockedResp.StatusCode);
        }
        finally
        {
            _factory.Clock.ResetToRealClock();
        }
    }

    [Fact]
    public async Task Sessions_ShouldKeepMax3Devices_AndRevokeOnLogout_YC008_YC009()
    {
        await _factory.ResetDatabaseAsync();
        using var client = _factory.CreateClient();

        var tokens = new List<AuthResponse>();
        for (var i = 1; i <= 4; i++)
        {
            var resp = await client.PostAsJsonAsync("/api/v1/auth/login", new
            {
                phone = "0901000002",
                password = "Salon@2026",
                deviceInfo = $"Device-{i}"
            });
            Assert.Equal(HttpStatusCode.OK, resp.StatusCode);
            var auth = await resp.Content.ReadFromJsonAsync<AuthResponse>();
            Assert.NotNull(auth);
            tokens.Add(auth);

            if (i < 4)
            {
                Assert.False(auth.Session.RevokedOldestSession);
                await Task.Delay(1050);
            }
            else
            {
                Assert.True(auth.Session.RevokedOldestSession);
            }
        }

        // Token #1 (oldest) must now be revoked -> 401 SESSION_REVOKED
        using (var req1 = new HttpRequestMessage(HttpMethod.Get, "/api/v1/auth/me"))
        {
            req1.Headers.Authorization = new AuthenticationHeaderValue("Bearer", tokens[0].AccessToken);
            var me1 = await client.SendAsync(req1);
            Assert.Equal(HttpStatusCode.Unauthorized, me1.StatusCode);
            var err1 = await me1.Content.ReadFromJsonAsync<ErrorResponse>();
            Assert.Equal(ErrorCodes.SessionRevoked, err1?.Code);
        }

        // Tokens #2, #3, #4 remain valid -> 200 OK
        for (var idx = 1; idx < 4; idx++)
        {
            using var req = new HttpRequestMessage(HttpMethod.Get, "/api/v1/auth/me");
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", tokens[idx].AccessToken);
            var me = await client.SendAsync(req);
            Assert.Equal(HttpStatusCode.OK, me.StatusCode);
        }

        // Logout token #4 -> revokes its session
        using (var logoutReq = new HttpRequestMessage(HttpMethod.Post, "/api/v1/auth/logout"))
        {
            logoutReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", tokens[3].AccessToken);
            var logoutResp = await client.SendAsync(logoutReq);
            Assert.Equal(HttpStatusCode.OK, logoutResp.StatusCode);
            var logoutBody = await logoutResp.Content.ReadFromJsonAsync<LogoutResponse>();
            Assert.NotNull(logoutBody);
            Assert.True(logoutBody.LoggedOut);
            Assert.Equal(tokens[3].Session.SessionId, logoutBody.SessionId);
        }

        // Calling /me after logout -> 401 SESSION_REVOKED
        using (var afterLogoutReq = new HttpRequestMessage(HttpMethod.Get, "/api/v1/auth/me"))
        {
            afterLogoutReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", tokens[3].AccessToken);
            var afterLogoutResp = await client.SendAsync(afterLogoutReq);
            Assert.Equal(HttpStatusCode.Unauthorized, afterLogoutResp.StatusCode);
            var err = await afterLogoutResp.Content.ReadFromJsonAsync<ErrorResponse>();
            Assert.Equal(ErrorCodes.SessionRevoked, err?.Code);
        }
    }
}

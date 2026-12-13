using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.RegularExpressions;
using HairSalonApi.Models;
using HairSalonApi.Tests.TestInfrastructure;
using Xunit;

namespace HairSalonApi.Tests.Integration;

[Collection("SalonBookingIntegration")]
public sealed class BookingAndConcurrencyTests
{
    private readonly SalonApiFactory _factory;

    public BookingAndConcurrencyTests(SalonApiFactory factory)
    {
        _factory = factory;
    }

    private async Task<AuthResponse> LoginAsync(HttpClient client, string phone, string password = "Salon@2026")
    {
        var resp = await client.PostAsJsonAsync("/api/v1/auth/login", new { phone, password });
        resp.EnsureSuccessStatusCode();
        var auth = await resp.Content.ReadFromJsonAsync<AuthResponse>();
        return auth!;
    }

    private async Task<AuthResponse> RegisterCustomerAsync(HttpClient client, string phone, string fullName)
    {
        var resp = await client.PostAsJsonAsync("/api/v1/auth/register", new
        {
            phone,
            fullName,
            password = "Password@2026"
        });
        resp.EnsureSuccessStatusCode();
        var auth = await resp.Content.ReadFromJsonAsync<AuthResponse>();
        return auth!;
    }

    [Fact]
    public async Task Slots_ShouldReturnAvailableBookedPast_AndValidateErrors_YC014_YC017()
    {
        await _factory.ResetDatabaseAsync();
        var nowUtc7 = new DateTimeOffset(2026, 12, 10, 14, 15, 0, TimeSpan.FromHours(7));
        _factory.Clock.SetUtc7Now(nowUtc7);

        try
        {
            using var client = _factory.CreateClient();
            var auth = await LoginAsync(client, "0901000002");
            client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", auth.AccessToken);

            // Out-of-window date -> 400 OUT_OF_BOOKING_WINDOW
            var badDateResp = await client.GetAsync("/api/v1/barbers/1/slots?date=2026-12-09&serviceId=2");
            Assert.Equal(HttpStatusCode.BadRequest, badDateResp.StatusCode);
            var badDateErr = await badDateResp.Content.ReadFromJsonAsync<ErrorResponse>();
            Assert.Equal(ErrorCodes.OutOfBookingWindow, badDateErr?.Code);

            // Non-existent barber -> 404 BARBER_NOT_FOUND
            var missingBarber = await client.GetAsync("/api/v1/barbers/999/slots?date=2026-12-10&serviceId=2");
            Assert.Equal(HttpStatusCode.NotFound, missingBarber.StatusCode);

            // Book Barber 4, Service 2 (25m) today at 15:00+07:00
            var bookResp = await client.PostAsJsonAsync("/api/v1/bookings", new
            {
                barberId = 4,
                serviceId = 2,
                startTime = "2026-12-10T15:00:00+07:00"
            });
            Assert.Equal(HttpStatusCode.Created, bookResp.StatusCode);

            var slotsResp = await client.GetAsync("/api/v1/barbers/4/slots?date=2026-12-10&serviceId=2");
            Assert.Equal(HttpStatusCode.OK, slotsResp.StatusCode);
            var rawJson = await slotsResp.Content.ReadAsStringAsync();

            // Must NOT leak customer PII
            Assert.DoesNotContain("0901000002", rawJson);
            Assert.DoesNotContain("Trần Thị Bình", rawJson);

            var slots = await slotsResp.Content.ReadFromJsonAsync<BarberSlotsResponse>();
            Assert.NotNull(slots);
            Assert.True(slots.IsWorkingDay);
            Assert.Equal("past", slots.Slots.Single(s => s.Label == "14:30").Status);
            Assert.Equal("booked", slots.Slots.Single(s => s.Label == "15:00").Status);
            Assert.Equal("BARBER_BOOKED", slots.Slots.Single(s => s.Label == "15:00").Reason);
            Assert.Equal("booked", slots.Slots.Single(s => s.Label == "15:30").Status);
            Assert.Equal("BUFFER_BLOCKED", slots.Slots.Single(s => s.Label == "15:30").Reason);
            Assert.Equal("available", slots.Slots.Single(s => s.Label == "16:00").Status);
        }
        finally
        {
            _factory.Clock.ResetToRealClock();
        }
    }

    [Fact]
    public async Task CreateBooking_TrueConcurrencyRace_ShouldAllowOne201AndRejectOne409SlotConflict_YC017()
    {
        await _factory.ResetDatabaseAsync();
        using var clientA = _factory.CreateClient();
        using var clientB = _factory.CreateClient();

        var authA = await LoginAsync(clientA, "0912345678"); // has 2 active CONFIRMED, max 3
        var authB = await LoginAsync(clientB, "0901000002"); // has 0 active CONFIRMED

        var tomorrow = DateOnly.FromDateTime(DateTimeOffset.UtcNow.ToOffset(TimeSpan.FromHours(7)).DateTime).AddDays(1);
        var slotStart = $"{tomorrow:yyyy-MM-dd}T15:00:00+07:00";

        // Barber 3 has 0 bookings tomorrow -> tests parent-row locking on empty date range
        var gate = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);

        async Task<HttpResponseMessage> SendBookingAsync(HttpClient c, string token)
        {
            await gate.Task;
            using var req = new HttpRequestMessage(HttpMethod.Post, "/api/v1/bookings");
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
            req.Headers.Add("Idempotency-Key", Guid.NewGuid().ToString("D"));
            req.Content = JsonContent.Create(new
            {
                barberId = 3,
                serviceId = 1,
                startTime = slotStart
            });
            return await c.SendAsync(req);
        }

        var t1 = SendBookingAsync(clientA, authA.AccessToken);
        var t2 = SendBookingAsync(clientB, authB.AccessToken);
        gate.SetResult();

        var responses = await Task.WhenAll(t1, t2);
        var statuses = responses.Select(r => r.StatusCode).OrderBy(s => (int)s).ToArray();

        Assert.Equal([HttpStatusCode.Created, HttpStatusCode.Conflict], statuses);

        var conflictResp = responses.Single(r => r.StatusCode == HttpStatusCode.Conflict);
        var conflictErr = await conflictResp.Content.ReadFromJsonAsync<ErrorResponse>();
        Assert.NotNull(conflictErr);
        Assert.Equal(ErrorCodes.SlotConflict, conflictErr.Code);

        var createdResp = responses.Single(r => r.StatusCode == HttpStatusCode.Created);
        Assert.Contains("no-store", createdResp.Headers.CacheControl?.ToString() ?? string.Empty);
        var created = await createdResp.Content.ReadFromJsonAsync<BookingResponse>();
        Assert.NotNull(created);
        Assert.Matches(new Regex(@"^BK-\d{8}-\d{4}$"), created.BookingCode);
        Assert.Equal(120000L, created.PriceSnapshot);
        Assert.Equal(45, created.DurationSnapshot);
        Assert.False(created.IdempotentReplay);
    }

    [Fact]
    public async Task CreateBooking_BufferConflict_AndCustomerTimeConflict_ShouldReturn409_YC016_YC017()
    {
        await _factory.ResetDatabaseAsync();
        using var client = _factory.CreateClient();

        var auth1 = await LoginAsync(client, "0901000002");
        var auth2 = await RegisterCustomerAsync(client, "0981112233", "Khách Kiểm Thử Đệm");

        var dayPlus3 = DateOnly.FromDateTime(DateTimeOffset.UtcNow.ToOffset(TimeSpan.FromHours(7)).DateTime).AddDays(3);

        // Customer 1 books Barber 4, Service 2 (25m) at 15:00 -> BlockedUntil = 15:35
        using (var req = new HttpRequestMessage(HttpMethod.Post, "/api/v1/bookings"))
        {
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", auth1.AccessToken);
            req.Content = JsonContent.Create(new
            {
                barberId = 4,
                serviceId = 2,
                startTime = $"{dayPlus3:yyyy-MM-dd}T15:00:00+07:00"
            });
            var resp = await client.SendAsync(req);
            Assert.Equal(HttpStatusCode.Created, resp.StatusCode);
        }

        // Customer 2 tries Barber 4 at 15:30 -> overlaps 10-min buffer -> 409 BUFFER_CONFLICT
        using (var req = new HttpRequestMessage(HttpMethod.Post, "/api/v1/bookings"))
        {
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", auth2.AccessToken);
            req.Content = JsonContent.Create(new
            {
                barberId = 4,
                serviceId = 2,
                startTime = $"{dayPlus3:yyyy-MM-dd}T15:30:00+07:00"
            });
            var resp = await client.SendAsync(req);
            Assert.Equal(HttpStatusCode.Conflict, resp.StatusCode);
            var err = await resp.Content.ReadFromJsonAsync<ErrorResponse>();
            Assert.Equal(ErrorCodes.BufferConflict, err?.Code);
        }

        // Customer 2 books Barber 4 at 16:00 -> 201 Created
        using (var req = new HttpRequestMessage(HttpMethod.Post, "/api/v1/bookings"))
        {
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", auth2.AccessToken);
            req.Content = JsonContent.Create(new
            {
                barberId = 4,
                serviceId = 1, // 45m -> 16:00..16:45
                startTime = $"{dayPlus3:yyyy-MM-dd}T16:00:00+07:00"
            });
            var resp = await client.SendAsync(req);
            Assert.Equal(HttpStatusCode.Created, resp.StatusCode);
        }

        // Same Customer 2 tries Barber 5 at 16:30 (overlaps own 16:00..16:45) -> 409 CUSTOMER_TIME_CONFLICT
        using (var req = new HttpRequestMessage(HttpMethod.Post, "/api/v1/bookings"))
        {
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", auth2.AccessToken);
            req.Content = JsonContent.Create(new
            {
                barberId = 5,
                serviceId = 2,
                startTime = $"{dayPlus3:yyyy-MM-dd}T16:30:00+07:00"
            });
            var resp = await client.SendAsync(req);
            Assert.Equal(HttpStatusCode.Conflict, resp.StatusCode);
            var err = await resp.Content.ReadFromJsonAsync<ErrorResponse>();
            Assert.Equal(ErrorCodes.CustomerTimeConflict, err?.Code);
        }
    }

    [Fact]
    public async Task CreateBooking_SameCustomerExceeding3ActiveBookings_ShouldReturn409MaxReached_YC016()
    {
        await _factory.ResetDatabaseAsync();
        using var client = _factory.CreateClient();

        // Seed user 1 (0912345678) already has 2 active CONFIRMED bookings (BK-SEED-0001, BK-SEED-0002)
        var auth = await LoginAsync(client, "0912345678");
        var todayLocal = DateOnly.FromDateTime(DateTimeOffset.UtcNow.ToOffset(TimeSpan.FromHours(7)).DateTime);
        var d3 = todayLocal.AddDays(3);
        var d4 = todayLocal.AddDays(4);

        var gate = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);

        async Task<HttpResponseMessage> BookAsync(int barberId, DateOnly date)
        {
            await gate.Task;
            using var req = new HttpRequestMessage(HttpMethod.Post, "/api/v1/bookings");
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", auth.AccessToken);
            req.Headers.Add("Idempotency-Key", Guid.NewGuid().ToString("D"));
            req.Content = JsonContent.Create(new
            {
                barberId,
                serviceId = 2,
                startTime = $"{date:yyyy-MM-dd}T10:00:00+07:00"
            });
            return await client.SendAsync(req);
        }

        var t1 = BookAsync(4, d3);
        var t2 = BookAsync(5, d4);
        gate.SetResult();

        var responses = await Task.WhenAll(t1, t2);
        var statuses = responses.Select(r => r.StatusCode).OrderBy(s => (int)s).ToArray();

        Assert.Equal([HttpStatusCode.Created, HttpStatusCode.Conflict], statuses);

        var conflict = responses.Single(r => r.StatusCode == HttpStatusCode.Conflict);
        var err = await conflict.Content.ReadFromJsonAsync<ErrorResponse>();
        Assert.Equal(ErrorCodes.MaxActiveBookingsReached, err?.Code);
    }

    [Fact]
    public async Task IdempotencyKey_And_HistoryIsolationAndSnapshotImmutability_ShouldHold_YC002_YC010_YC015_YC018()
    {
        await _factory.ResetDatabaseAsync();
        using var client = _factory.CreateClient();

        var authNew = await RegisterCustomerAsync(client, "0982223344", "Khách Mới Đặt Lịch");
        var authSeed1 = await LoginAsync(client, "0912345678");

        var d5 = DateOnly.FromDateTime(DateTimeOffset.UtcNow.ToOffset(TimeSpan.FromHours(7)).DateTime).AddDays(5);
        var idempotencyKey = Guid.NewGuid().ToString("D");

        // 1. Sequential + duplicate Idempotency-Key replay (also include spoofed customerId in body -> must ignore!)
        Task<HttpResponseMessage> SendIdempotentAsync(string startTime)
        {
            var req = new HttpRequestMessage(HttpMethod.Post, "/api/v1/bookings");
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", authNew.AccessToken);
            req.Headers.Add("Idempotency-Key", idempotencyKey);
            req.Content = JsonContent.Create(new
            {
                customerId = authSeed1.User.UserId, // Anti-IDOR test: must be ignored
                barberId = 1,
                serviceId = 1, // 120000 VND / 45 min
                startTime,
                notes = "Giữ mái dài"
            });
            return client.SendAsync(req);
        }

        var firstResp = await SendIdempotentAsync($"{d5:yyyy-MM-dd}T15:00:00+07:00");
        Assert.Equal(HttpStatusCode.Created, firstResp.StatusCode);
        var firstBooking = await firstResp.Content.ReadFromJsonAsync<BookingResponse>();
        Assert.NotNull(firstBooking);
        Assert.False(firstBooking.IdempotentReplay);
        Assert.Equal(120000L, firstBooking.PriceSnapshot);
        Assert.Equal(45, firstBooking.DurationSnapshot);

        var replayResp = await SendIdempotentAsync($"{d5:yyyy-MM-dd}T15:00:00+07:00");
        Assert.Equal(HttpStatusCode.Created, replayResp.StatusCode);
        var replayBooking = await replayResp.Content.ReadFromJsonAsync<BookingResponse>();
        Assert.NotNull(replayBooking);
        Assert.True(replayBooking.IdempotentReplay);
        Assert.Equal(firstBooking.BookingId, replayBooking.BookingId);
        Assert.Equal(firstBooking.BookingCode, replayBooking.BookingCode);

        // Create a second booking for authNew so we also verify newest-first ordering
        await Task.Delay(1100); // CreatedAtUtc is DATETIME2(0) (1-second precision)
        using (var req2 = new HttpRequestMessage(HttpMethod.Post, "/api/v1/bookings"))
        {
            req2.Headers.Authorization = new AuthenticationHeaderValue("Bearer", authNew.AccessToken);
            req2.Content = JsonContent.Create(new
            {
                barberId = 2,
                serviceId = 2, // 70000 VND / 25 min
                startTime = $"{d5:yyyy-MM-dd}T17:00:00+07:00"
            });
            var resp2 = await client.SendAsync(req2);
            Assert.Equal(HttpStatusCode.Created, resp2.StatusCode);
        }

        // 2. Mutate service #1 price in SQL from 120000 -> 150000; snapshot in booking history must stay 120000
        await using (var conn = await SalonApiFactory.OpenDirectSqlAsync())
        await using (var cmd = conn.CreateCommand())
        {
            cmd.CommandText = "UPDATE dbo.Services SET Price = 150000 WHERE ServiceId = 1;";
            await cmd.ExecuteNonQueryAsync();
        }

        // 3. Anti-IDOR: passing ?customerId=<seed1> must still return only authNew's 2 bookings, newest first
        using (var myReq = new HttpRequestMessage(HttpMethod.Get, $"/api/v1/bookings/my?customerId={authSeed1.User.UserId}"))
        {
            myReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", authNew.AccessToken);
            var myResp = await client.SendAsync(myReq);
            Assert.Equal(HttpStatusCode.OK, myResp.StatusCode);
            Assert.Contains("no-store", myResp.Headers.CacheControl?.ToString() ?? string.Empty);

            var list = await myResp.Content.ReadFromJsonAsync<PagedResponse<BookingResponse>>();
            Assert.NotNull(list);
            Assert.Equal(2, list.Items.Count);
            Assert.Equal(70000L, list.Items[0].PriceSnapshot); // newest first
            Assert.Equal(firstBooking.BookingCode, list.Items[1].BookingCode);
            Assert.Equal(120000L, list.Items[1].PriceSnapshot); // immutable snapshot!
            Assert.Equal(45, list.Items[1].DurationSnapshot);
        }

        // 4. Seed user #1 still sees only their 5 seed bookings (isolated from authNew)
        using (var seedMyReq = new HttpRequestMessage(HttpMethod.Get, "/api/v1/bookings/my"))
        {
            seedMyReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", authSeed1.AccessToken);
            var seedMyResp = await client.SendAsync(seedMyReq);
            Assert.Equal(HttpStatusCode.OK, seedMyResp.StatusCode);
            var seedList = await seedMyResp.Content.ReadFromJsonAsync<PagedResponse<BookingResponse>>();
            Assert.NotNull(seedList);
            Assert.Equal(5, seedList.Items.Count);
            Assert.DoesNotContain(seedList.Items, b => b.BookingCode == firstBooking.BookingCode);
        }
    }
}

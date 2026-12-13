using HairSalonApi.Models;
using HairSalonApi.Services;
using Xunit;

namespace HairSalonApi.Tests.Unit;

public sealed class PasswordAndValidationTests
{
    [Theory]
    [InlineData("0391234567", "0391234567")]
    [InlineData("0581234567", "0581234567")]
    [InlineData("0771234567", "0771234567")]
    [InlineData("0861234567", "0861234567")]
    [InlineData(" 0981234567 ", "0981234567")]
    public void ValidatePhone_ShouldAcceptValidVietnamNumbers_YC009(string input, string expected)
    {
        var result = AuthService.NormalizeAndValidatePhone(input);
        Assert.Equal(expected, result);
    }

    [Theory]
    [InlineData("0123456789")]
    [InlineData("0241234567")]
    [InlineData("091234567")]
    [InlineData("09123456789")]
    [InlineData("09123abcde")]
    [InlineData("1912345678")]
    [InlineData("")]
    [InlineData(null)]
    public void ValidatePhone_ShouldRejectInvalidNumbers_YC009(string? input)
    {
        var ex = Assert.Throws<ApiException>(() => AuthService.NormalizeAndValidatePhone(input));
        Assert.Equal(400, ex.StatusCode);
        Assert.Equal(ErrorCodes.InvalidPhone, ex.Code);
    }

    [Theory]
    [InlineData("12345")]
    [InlineData(" 123456")]
    [InlineData("123456 ")]
    [InlineData("")]
    [InlineData(null)]
    public void ValidatePassword_ShouldRejectInvalidPasswords_YC009(string? raw)
    {
        var ex = Assert.Throws<ApiException>(() => AuthService.ValidatePassword(raw));
        Assert.Equal(400, ex.StatusCode);
        Assert.Equal(ErrorCodes.InvalidPassword, ex.Code);
    }

    [Fact]
    public void ValidatePassword_ShouldRejectOver50Chars_YC009()
    {
        var tooLong = new string('a', 51);
        var ex = Assert.Throws<ApiException>(() => AuthService.ValidatePassword(tooLong));
        Assert.Equal(ErrorCodes.InvalidPassword, ex.Code);
    }

    [Fact]
    public void PasswordHasher_ShouldVerifySeedHash_AndAvoid72ByteTruncationForUtf8_YC009()
    {
        var hasher = new Sha256BcryptPasswordHasher();

        // Verify seed hash in 03_seed_data.sql matches "Salon@2026"
        const string seedHash = "$2a$11$jOZ.fsR4lsiGV7XZOepSduvFLfHWl06fSvboS/rv68k51RH5bN1ZC";
        Assert.True(hasher.VerifyPassword("Salon@2026", seedHash));

        // 40 x 'á' = 80 bytes UTF-8 (> 72-byte raw bcrypt cutoff)
        var pass40Acute = new string('á', 40);
        var pass39Acute1Grave = new string('á', 39) + 'à';

        var hash = hasher.HashPassword(pass40Acute);
        Assert.StartsWith("$2", hash);
        Assert.True(hasher.VerifyPassword(pass40Acute, hash));
        Assert.False(hasher.VerifyPassword(pass39Acute1Grave, hash));
    }

    [Fact]
    public void SlotCalculator_ShouldEnforceLeadTimeShiftEndAnd10MinBuffer_YC014_YC017()
    {
        var date = new DateOnly(2026, 12, 10);
        var utc7Offset = TimeSpan.FromHours(7);
        // Simulate server clock = 2026-12-10 14:15:00+07:00 => minStart = 14:45+07:00
        var serverNowUtc = new DateTimeOffset(2026, 12, 10, 14, 15, 0, utc7Offset).UtcDateTime;

        // Existing 25-min booking at 15:00 -> End 15:25, BlockedUntil 15:35 (+10m buffer)
        var existingStartUtc = new DateTimeOffset(2026, 12, 10, 15, 0, 0, utc7Offset).UtcDateTime;
        var existingEndUtc = existingStartUtc.AddMinutes(25);
        var existingBlockedUtc = existingEndUtc.AddMinutes(10);

        var slots25 = SlotCalculatorService.ComputeSlots(
            dateLocal: date,
            shiftStart: new TimeSpan(8, 30, 0),
            shiftEnd: new TimeSpan(20, 30, 0),
            durationMinutes: 25,
            bufferMinutes: 10,
            stepMinutes: 30,
            minLeadMinutes: 30,
            serverNowUtc: serverNowUtc,
            utc7Offset: utc7Offset,
            occupiedBookings: [new BookingSlotWindowRecord(existingStartUtc, existingEndUtc, existingBlockedUtc)]);

        Assert.Equal("past", slots25.Single(s => s.Label == "14:30").Status);
        Assert.Equal("TOO_SOON", slots25.Single(s => s.Label == "14:30").Reason);

        var slot1500 = slots25.Single(s => s.Label == "15:00");
        Assert.Equal("booked", slot1500.Status);
        Assert.Equal("BARBER_BOOKED", slot1500.Reason);

        var slot1530 = slots25.Single(s => s.Label == "15:30");
        Assert.Equal("booked", slot1530.Status);
        Assert.Equal("BUFFER_BLOCKED", slot1530.Reason);

        var slot1600 = slots25.Single(s => s.Label == "16:00");
        Assert.Equal("available", slot1600.Status);
        Assert.Null(slot1600.Reason);

        // 60-min service cannot start at 20:00 because 20:00 + 60m = 21:00 > 20:30
        var slots60 = SlotCalculatorService.ComputeSlots(
            dateLocal: date,
            shiftStart: new TimeSpan(8, 30, 0),
            shiftEnd: new TimeSpan(20, 30, 0),
            durationMinutes: 60,
            bufferMinutes: 10,
            stepMinutes: 30,
            minLeadMinutes: 30,
            serverNowUtc: serverNowUtc,
            utc7Offset: utc7Offset,
            occupiedBookings: []);

        Assert.DoesNotContain(slots60, s => s.Label == "20:00");
        Assert.Contains(slots60, s => s.Label == "19:30");
    }
}

using System.Globalization;
using HairSalonApi.Config;
using Microsoft.Extensions.Options;

namespace HairSalonApi.Services;

/// <summary>
/// Server clock abstraction (UTC and UTC+7 store timezone) enabling deterministic boundary testing.
/// </summary>
public interface IClockProvider
{
    DateTime UtcNow { get; }
    DateTimeOffset Utc7Now { get; }
    DateOnly TodayLocal { get; }
    TimeSpan Utc7Offset { get; }
    bool IsOverridden { get; }
}

public sealed class Utc7Clock : IClockProvider
{
    private static readonly TimeSpan DefaultUtc7Offset = TimeSpan.FromHours(7);
    private readonly TimeZoneInfo? _timeZone;

    public Utc7Clock(IOptions<BookingRuleOptions> options)
    {
        var tzId = options.Value.TimeZoneId;
        if (!string.IsNullOrWhiteSpace(tzId))
        {
            try
            {
                _timeZone = TimeZoneInfo.FindSystemTimeZoneById(tzId);
            }
            catch (TimeZoneNotFoundException)
            {
                _timeZone = null;
            }
            catch (InvalidTimeZoneException)
            {
                _timeZone = null;
            }
        }
    }

    public TimeSpan Utc7Offset => _timeZone?.BaseUtcOffset ?? DefaultUtc7Offset;
    public bool IsOverridden => false;

    public DateTime UtcNow
    {
        get
        {
            var now = DateTime.UtcNow;
            return new DateTime(now.Year, now.Month, now.Day, now.Hour, now.Minute, now.Second, DateTimeKind.Utc);
        }
    }

    public DateTimeOffset Utc7Now
    {
        get
        {
            var utc = UtcNow;
            return new DateTimeOffset(utc, TimeSpan.Zero).ToOffset(Utc7Offset);
        }
    }

    public DateOnly TodayLocal => DateOnly.FromDateTime(Utc7Now.DateTime);

    public static string FormatUtcIso(DateTime utc)
    {
        var normalized = DateTime.SpecifyKind(utc, DateTimeKind.Utc);
        return normalized.ToString("yyyy-MM-ddTHH:mm:ssZ", CultureInfo.InvariantCulture);
    }

    public static string FormatUtc7Iso(DateTime utc, TimeSpan offset)
    {
        var dto = new DateTimeOffset(DateTime.SpecifyKind(utc, DateTimeKind.Utc), TimeSpan.Zero).ToOffset(offset);
        return dto.ToString("yyyy-MM-ddTHH:mm:ss+07:00", CultureInfo.InvariantCulture);
    }
}

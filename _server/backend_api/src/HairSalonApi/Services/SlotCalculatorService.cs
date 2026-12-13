using System.Globalization;
using HairSalonApi.Config;
using HairSalonApi.Models;
using HairSalonApi.Repositories;
using Microsoft.Extensions.Options;

namespace HairSalonApi.Services;

public interface ISlotCalculatorService
{
    Task<BarberSlotsResponse> GetBarberSlotsAsync(
        int barberId,
        string? dateStr,
        int serviceId,
        CancellationToken cancellationToken = default);
}

public sealed class SlotCalculatorService : ISlotCalculatorService
{
    private readonly ICatalogRepository _catalogRepository;
    private readonly IBookingRepository _bookingRepository;
    private readonly IClockProvider _clock;
    private readonly BookingRuleOptions _rules;

    public SlotCalculatorService(
        ICatalogRepository catalogRepository,
        IBookingRepository bookingRepository,
        IClockProvider clock,
        IOptions<BookingRuleOptions> rules)
    {
        _catalogRepository = catalogRepository;
        _bookingRepository = bookingRepository;
        _clock = clock;
        _rules = rules.Value;
    }

    public async Task<BarberSlotsResponse> GetBarberSlotsAsync(
        int barberId,
        string? dateStr,
        int serviceId,
        CancellationToken cancellationToken = default)
    {
        if (barberId < 1 || serviceId < 1 || string.IsNullOrWhiteSpace(dateStr)
            || !DateOnly.TryParseExact(dateStr.Trim(), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var dateLocal))
        {
            throw new ApiException(
                400,
                ErrorCodes.ValidationError,
                details: new { barberId, serviceId, date = dateStr });
        }

        var barber = await _catalogRepository.GetBarberAvailabilityAsync(barberId, cancellationToken);
        if (barber is null)
        {
            throw new ApiException(404, ErrorCodes.BarberNotFound);
        }

        if (!barber.IsActive)
        {
            throw new ApiException(400, ErrorCodes.BarberNotAvailable);
        }

        var service = await _catalogRepository.GetServiceAvailabilityAsync(serviceId, cancellationToken);
        if (service is null)
        {
            throw new ApiException(404, ErrorCodes.ServiceNotFound);
        }

        if (!service.IsActive)
        {
            throw new ApiException(400, ErrorCodes.ServiceNotAvailable);
        }

        var serverNowUtc = _clock.UtcNow;
        var serverNowUtc7 = _clock.Utc7Now;
        var todayLocal = _clock.TodayLocal;

        if (dateLocal < todayLocal || dateLocal > todayLocal.AddDays(_rules.MaxAdvanceDays))
        {
            throw new ApiException(
                400,
                ErrorCodes.OutOfBookingWindow,
                details: new
                {
                    date = dateLocal.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
                    today = todayLocal.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
                    maxAdvanceDays = _rules.MaxAdvanceDays
                });
        }

        var dayOfWeek = (byte)dateLocal.DayOfWeek; // 0 = Sunday .. 6 = Saturday
        var schedule = await _catalogRepository.GetBarberScheduleAsync(barberId, dayOfWeek, cancellationToken);
        var serverTimeUtc7Iso = serverNowUtc7.ToString("yyyy-MM-ddTHH:mm:ss+07:00", CultureInfo.InvariantCulture);

        if (schedule is null || !schedule.IsWorking)
        {
            return new BarberSlotsResponse(
                BarberId: barberId,
                ServiceId: serviceId,
                ServiceDurationMinutes: service.DurationMinutes,
                BufferMinutes: schedule?.BufferMinutes ?? 10,
                Date: dateLocal.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
                ShiftStart: null,
                ShiftEnd: null,
                IsWorkingDay: false,
                ServerTimeUtc7: serverTimeUtc7Iso,
                Slots: []);
        }

        var occupiedBookings = await _bookingRepository.GetBarberOccupiedSlotsAsync(
            barberId, dateLocal, cancellationToken);

        var slots = ComputeSlots(
            dateLocal,
            schedule.StartTime,
            schedule.EndTime,
            service.DurationMinutes,
            schedule.BufferMinutes,
            _rules.SlotStepMinutes,
            _rules.MinLeadMinutes,
            serverNowUtc,
            _clock.Utc7Offset,
            occupiedBookings);

        return new BarberSlotsResponse(
            BarberId: barberId,
            ServiceId: serviceId,
            ServiceDurationMinutes: service.DurationMinutes,
            BufferMinutes: schedule.BufferMinutes,
            Date: dateLocal.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
            ShiftStart: FormatTimeHhMm(schedule.StartTime),
            ShiftEnd: FormatTimeHhMm(schedule.EndTime),
            IsWorkingDay: true,
            ServerTimeUtc7: serverTimeUtc7Iso,
            Slots: slots);
    }

    public static IReadOnlyList<SlotItem> ComputeSlots(
        DateOnly dateLocal,
        TimeSpan shiftStart,
        TimeSpan shiftEnd,
        int durationMinutes,
        int bufferMinutes,
        int stepMinutes,
        int minLeadMinutes,
        DateTime serverNowUtc,
        TimeSpan utc7Offset,
        IReadOnlyList<BookingSlotWindowRecord> occupiedBookings)
    {
        var slots = new List<SlotItem>();
        var step = TimeSpan.FromMinutes(stepMinutes);
        var duration = TimeSpan.FromMinutes(durationMinutes);
        var buffer = TimeSpan.FromMinutes(bufferMinutes);
        var minStartUtc = DateTime.SpecifyKind(serverNowUtc, DateTimeKind.Utc).AddMinutes(minLeadMinutes);

        for (var current = shiftStart; current + duration <= shiftEnd; current = current.Add(step))
        {
            var startLocal = new DateTimeOffset(
                dateLocal.ToDateTime(TimeOnly.FromTimeSpan(current)),
                utc7Offset);
            var endLocal = startLocal.Add(duration);
            var startUtc = startLocal.UtcDateTime;
            var endUtc = endLocal.UtcDateTime;
            var blockedUntilUtc = endUtc.Add(buffer);

            string status;
            string? reason;

            if (startUtc < minStartUtc)
            {
                status = "past";
                reason = "TOO_SOON";
            }
            else if (HasDirectConflict(startUtc, endUtc, occupiedBookings))
            {
                status = "booked";
                reason = "BARBER_BOOKED";
            }
            else if (HasBufferConflict(startUtc, blockedUntilUtc, occupiedBookings))
            {
                status = "booked";
                reason = "BUFFER_BLOCKED";
            }
            else
            {
                status = "available";
                reason = null;
            }

            slots.Add(new SlotItem(
                StartTime: startLocal.ToString("yyyy-MM-ddTHH:mm:ss+07:00", CultureInfo.InvariantCulture),
                EndTime: endLocal.ToString("yyyy-MM-ddTHH:mm:ss+07:00", CultureInfo.InvariantCulture),
                StartTimeUtc: startUtc.ToString("yyyy-MM-ddTHH:mm:ssZ", CultureInfo.InvariantCulture),
                Label: FormatTimeHhMm(current),
                Status: status,
                Reason: reason));
        }

        return slots;
    }

    private static bool HasDirectConflict(
        DateTime startUtc,
        DateTime endUtc,
        IReadOnlyList<BookingSlotWindowRecord> occupiedBookings)
    {
        foreach (var existing in occupiedBookings)
        {
            if (startUtc < existing.EndTimeUtc && endUtc > existing.StartTimeUtc)
            {
                return true;
            }
        }

        return false;
    }

    private static bool HasBufferConflict(
        DateTime startUtc,
        DateTime blockedUntilUtc,
        IReadOnlyList<BookingSlotWindowRecord> occupiedBookings)
    {
        foreach (var existing in occupiedBookings)
        {
            if (startUtc < existing.BlockedUntilUtc && blockedUntilUtc > existing.StartTimeUtc)
            {
                return true;
            }
        }

        return false;
    }

    private static string FormatTimeHhMm(TimeSpan ts) =>
        $"{ts.Hours:00}:{ts.Minutes:00}";
}

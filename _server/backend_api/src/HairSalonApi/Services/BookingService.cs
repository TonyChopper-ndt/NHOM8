using System.Globalization;
using HairSalonApi.Models;
using HairSalonApi.Repositories;

namespace HairSalonApi.Services;

public interface IBookingService
{
    Task<BookingResponse> CreateBookingAsync(
        int customerId,
        CreateBookingRequest request,
        string? rawIdempotencyKeyHeader,
        bool hasIdempotencyHeader,
        string correlationId,
        CancellationToken cancellationToken = default);

    Task<PagedResponse<BookingResponse>> GetMyBookingsAsync(
        int customerId,
        int page,
        int pageSize,
        string? status,
        CancellationToken cancellationToken = default);
}

public sealed class BookingService : IBookingService
{
    private readonly IBookingRepository _bookingRepository;
    private readonly IClockProvider _clock;
    private readonly ISecurityAuditLogger _auditLogger;

    public BookingService(
        IBookingRepository bookingRepository,
        IClockProvider clock,
        ISecurityAuditLogger auditLogger)
    {
        _bookingRepository = bookingRepository;
        _clock = clock;
        _auditLogger = auditLogger;
    }

    public async Task<BookingResponse> CreateBookingAsync(
        int customerId,
        CreateBookingRequest request,
        string? rawIdempotencyKeyHeader,
        bool hasIdempotencyHeader,
        string correlationId,
        CancellationToken cancellationToken = default)
    {
        string? normalizedIdempotencyKey = null;
        if (hasIdempotencyHeader)
        {
            var trimmed = rawIdempotencyKeyHeader?.Trim();
            if (string.IsNullOrWhiteSpace(trimmed)
                || trimmed.Length > 64
                || !Guid.TryParse(trimmed, out _))
            {
                throw new ApiException(400, ErrorCodes.InvalidIdempotencyKey);
            }

            normalizedIdempotencyKey = trimmed;
        }

        if (request.BarberId < 1 || request.ServiceId < 1 || request.StartTime == default)
        {
            throw new ApiException(
                400,
                ErrorCodes.ValidationError,
                details: new { request.BarberId, request.ServiceId });
        }

        if (request.StartTime.Second != 0 || request.StartTime.Millisecond != 0 || request.StartTime.Microsecond != 0)
        {
            throw new ApiException(400, ErrorCodes.InvalidSlotStep);
        }

        string? normalizedNotes = null;
        if (request.Notes is not null)
        {
            var trimmedNotes = request.Notes.Trim();
            if (trimmedNotes.Length > 500)
            {
                throw new ApiException(
                    400,
                    ErrorCodes.ValidationError,
                    details: new { field = "notes", maxLength = 500 });
            }

            normalizedNotes = trimmedNotes.Length == 0 ? null : trimmedNotes;
        }

        var startTimeUtc = DateTime.SpecifyKind(request.StartTime.UtcDateTime, DateTimeKind.Utc);
        var nowUtcOverride = _clock.IsOverridden ? _clock.UtcNow : (DateTime?)null;

        var procResult = await _bookingRepository.CreateBookingAtomicAsync(
            customerId,
            request.BarberId,
            request.ServiceId,
            startTimeUtc,
            normalizedIdempotencyKey,
            normalizedNotes,
            nowUtcOverride,
            cancellationToken);

        if (procResult.ResultCode == 201 && procResult.CreatedBookingId.HasValue)
        {
            var isReplay = string.Equals(procResult.ErrorCode, "IDEMPOTENT_REPLAY", StringComparison.OrdinalIgnoreCase);
            var booking = await _bookingRepository.GetCustomerBookingByIdAsync(
                procResult.CreatedBookingId.Value,
                customerId,
                idempotentReplay: isReplay,
                cancellationToken);

            if (booking is null)
            {
                throw new ApiException(500, ErrorCodes.InternalError);
            }

            _auditLogger.LogBookingAction(
                correlationId,
                customerId,
                booking.BookingId,
                request.BarberId,
                startTimeUtc,
                procResult.ErrorCode);

            return booking;
        }

        _auditLogger.LogBookingAction(
            correlationId,
            customerId,
            bookingId: null,
            request.BarberId,
            startTimeUtc,
            procResult.ErrorCode);

        var startTimeLocalIso = Utc7Clock.FormatUtc7Iso(startTimeUtc, _clock.Utc7Offset);

        if (procResult.ResultCode == 409)
        {
            var mapped409Code = procResult.ErrorCode switch
            {
                ErrorCodes.SlotConflict => ErrorCodes.SlotConflict,
                ErrorCodes.BufferConflict => ErrorCodes.BufferConflict,
                ErrorCodes.CustomerTimeConflict => ErrorCodes.CustomerTimeConflict,
                ErrorCodes.MaxActiveBookingsReached => ErrorCodes.MaxActiveBookingsReached,
                _ => ErrorCodes.SlotConflict
            };

            throw new ApiException(
                409,
                mapped409Code,
                details: new
                {
                    barberId = request.BarberId,
                    startTime = startTimeLocalIso
                });
        }

        if (procResult.ResultCode == 400)
        {
            var mapped400Code = procResult.ErrorCode switch
            {
                ErrorCodes.OutOfBookingWindow => ErrorCodes.OutOfBookingWindow,
                ErrorCodes.InvalidSlotStep => ErrorCodes.InvalidSlotStep,
                ErrorCodes.OutsideShiftHours => ErrorCodes.OutsideShiftHours,
                ErrorCodes.BarberDayOff => ErrorCodes.BarberDayOff,
                ErrorCodes.ServiceNotAvailable => ErrorCodes.ServiceNotAvailable,
                ErrorCodes.BarberNotAvailable => ErrorCodes.BarberNotAvailable,
                ErrorCodes.CustomerNotAvailable => ErrorCodes.CustomerNotAvailable,
                _ => ErrorCodes.ValidationError
            };

            throw new ApiException(
                400,
                mapped400Code,
                details: new
                {
                    barberId = request.BarberId,
                    serviceId = request.ServiceId,
                    startTime = startTimeLocalIso
                });
        }

        throw new ApiException(500, ErrorCodes.InternalError);
    }

    public async Task<PagedResponse<BookingResponse>> GetMyBookingsAsync(
        int customerId,
        int page,
        int pageSize,
        string? status,
        CancellationToken cancellationToken = default)
    {
        CatalogService.ValidatePagination(page, pageSize);

        string? normalizedStatus = null;
        if (!string.IsNullOrWhiteSpace(status))
        {
            normalizedStatus = status.Trim().ToUpperInvariant();
            if (!BookingStatusHelper.ValidStatuses.Contains(normalizedStatus))
            {
                throw new ApiException(
                    400,
                    ErrorCodes.ValidationError,
                    details: new { status, allowed = BookingStatusHelper.ValidStatuses });
            }
        }

        var (items, totalItems) = await _bookingRepository.GetCustomerBookingsAsync(
            customerId, normalizedStatus, page, pageSize, cancellationToken);

        var totalPages = totalItems == 0 ? 0 : (int)Math.Ceiling(totalItems / (double)pageSize);

        return new PagedResponse<BookingResponse>(
            Items: items,
            Pagination: new PaginationMeta(page, pageSize, totalItems, totalPages));
    }
}

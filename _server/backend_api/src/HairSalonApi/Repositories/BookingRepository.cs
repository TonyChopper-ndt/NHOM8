using System.Data;
using System.Globalization;
using HairSalonApi.Models;
using Microsoft.Data.SqlClient;

namespace HairSalonApi.Repositories;

public interface IBookingRepository
{
    Task<IReadOnlyList<BookingSlotWindowRecord>> GetBarberOccupiedSlotsAsync(
        int barberId,
        DateOnly bookingDateLocal,
        CancellationToken cancellationToken = default);

    Task<AtomicBookingProcResult> CreateBookingAtomicAsync(
        int customerId,
        int barberId,
        int serviceId,
        DateTime startTimeUtc,
        string? idempotencyKey,
        string? notes,
        DateTime? nowUtcOverride,
        CancellationToken cancellationToken = default);

    Task<BookingResponse?> GetCustomerBookingByIdAsync(
        long bookingId,
        int customerId,
        bool idempotentReplay,
        CancellationToken cancellationToken = default);

    Task<(IReadOnlyList<BookingResponse> Items, int TotalItems)> GetCustomerBookingsAsync(
        int customerId,
        string? status,
        int page,
        int pageSize,
        CancellationToken cancellationToken = default);
}

public sealed class BookingRepository : IBookingRepository
{
    private static readonly TimeSpan Utc7Offset = TimeSpan.FromHours(7);
    private readonly IDbConnectionFactory _connectionFactory;

    public BookingRepository(IDbConnectionFactory connectionFactory)
    {
        _connectionFactory = connectionFactory;
    }

    public async Task<IReadOnlyList<BookingSlotWindowRecord>> GetBarberOccupiedSlotsAsync(
        int barberId,
        DateOnly bookingDateLocal,
        CancellationToken cancellationToken = default)
    {
        var result = new List<BookingSlotWindowRecord>();

        await using var conn = await _connectionFactory.OpenConnectionAsync(cancellationToken);
        await using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            SELECT StartTimeUtc, EndTimeUtc, BlockedUntilUtc
            FROM dbo.Bookings
            WHERE BarberId = @BarberId
              AND BookingDateLocal = @BookingDateLocal
              AND Status IN ('CONFIRMED', 'CHECKED_IN', 'IN_PROGRESS')
            ORDER BY StartTimeUtc ASC;
            """;

        cmd.Parameters.Add("@BarberId", SqlDbType.Int).Value = barberId;
        cmd.Parameters.Add("@BookingDateLocal", SqlDbType.Date).Value = bookingDateLocal.ToDateTime(TimeOnly.MinValue);

        await using var reader = await cmd.ExecuteReaderAsync(cancellationToken);
        while (await reader.ReadAsync(cancellationToken))
        {
            result.Add(new BookingSlotWindowRecord(
                StartTimeUtc: DateTime.SpecifyKind(reader.GetDateTime(0), DateTimeKind.Utc),
                EndTimeUtc: DateTime.SpecifyKind(reader.GetDateTime(1), DateTimeKind.Utc),
                BlockedUntilUtc: DateTime.SpecifyKind(reader.GetDateTime(2), DateTimeKind.Utc)));
        }

        return result;
    }

    public async Task<AtomicBookingProcResult> CreateBookingAtomicAsync(
        int customerId,
        int barberId,
        int serviceId,
        DateTime startTimeUtc,
        string? idempotencyKey,
        string? notes,
        DateTime? nowUtcOverride,
        CancellationToken cancellationToken = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(cancellationToken);
        await using var cmd = conn.CreateCommand();
        cmd.CommandType = CommandType.StoredProcedure;
        cmd.CommandText = "dbo.usp_CreateBookingAtomic";

        cmd.Parameters.Add("@CustomerId", SqlDbType.Int).Value = customerId;
        cmd.Parameters.Add("@BarberId", SqlDbType.Int).Value = barberId;
        cmd.Parameters.Add("@ServiceId", SqlDbType.Int).Value = serviceId;
        cmd.Parameters.Add("@StartTimeUtc", SqlDbType.DateTime2).Value = startTimeUtc;
        cmd.Parameters.Add("@IdempotencyKey", SqlDbType.VarChar, 64).Value =
            string.IsNullOrWhiteSpace(idempotencyKey) ? DBNull.Value : idempotencyKey;
        cmd.Parameters.Add("@Notes", SqlDbType.NVarChar, 500).Value =
            string.IsNullOrWhiteSpace(notes) ? DBNull.Value : notes;
        cmd.Parameters.Add("@NowUtc", SqlDbType.DateTime2).Value =
            nowUtcOverride.HasValue ? nowUtcOverride.Value : DBNull.Value;

        var pResultCode = new SqlParameter("@ResultCode", SqlDbType.Int)
        {
            Direction = ParameterDirection.Output
        };
        var pErrorCode = new SqlParameter("@ErrorCode", SqlDbType.VarChar, 40)
        {
            Direction = ParameterDirection.Output
        };
        var pCreatedBookingId = new SqlParameter("@CreatedBookingId", SqlDbType.BigInt)
        {
            Direction = ParameterDirection.Output
        };

        cmd.Parameters.Add(pResultCode);
        cmd.Parameters.Add(pErrorCode);
        cmd.Parameters.Add(pCreatedBookingId);

        await cmd.ExecuteNonQueryAsync(cancellationToken);

        var resultCode = pResultCode.Value is int rc ? rc : 500;
        var errorCode = pErrorCode.Value as string ?? ErrorCodes.InternalError;
        long? createdId = pCreatedBookingId.Value is long id ? id : null;

        return new AtomicBookingProcResult(resultCode, errorCode, createdId);
    }

    public async Task<BookingResponse?> GetCustomerBookingByIdAsync(
        long bookingId,
        int customerId,
        bool idempotentReplay,
        CancellationToken cancellationToken = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(cancellationToken);
        await using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            SELECT b.BookingId, b.BookingCode, b.BranchId, b.BarberId, br.FullName AS BarberName,
                   b.ServiceId, b.ServiceNameSnapshot, b.ServicePriceSnapshot,
                   b.DurationMinutesSnapshot, b.BufferMinutesSnapshot,
                   b.BookingDateLocal, b.StartTimeUtc, b.EndTimeUtc,
                   b.Status, b.Notes, b.CancelReason, b.CreatedAtUtc
            FROM dbo.Bookings b
            INNER JOIN dbo.Barbers br ON b.BarberId = br.BarberId
            WHERE b.BookingId = @BookingId
              AND b.CustomerId = @CustomerId;
            """;

        cmd.Parameters.Add("@BookingId", SqlDbType.BigInt).Value = bookingId;
        cmd.Parameters.Add("@CustomerId", SqlDbType.Int).Value = customerId;

        await using var reader = await cmd.ExecuteReaderAsync(cancellationToken);
        if (!await reader.ReadAsync(cancellationToken))
        {
            return null;
        }

        return MapBookingResponse(reader, idempotentReplay);
    }

    public async Task<(IReadOnlyList<BookingResponse> Items, int TotalItems)> GetCustomerBookingsAsync(
        int customerId,
        string? status,
        int page,
        int pageSize,
        CancellationToken cancellationToken = default)
    {
        var offset = (page - 1) * pageSize;
        var items = new List<BookingResponse>();
        var totalItems = 0;

        await using var conn = await _connectionFactory.OpenConnectionAsync(cancellationToken);
        await using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            SELECT COUNT(1)
            FROM dbo.Bookings
            WHERE CustomerId = @CustomerId
              AND (@Status IS NULL OR Status = @Status);

            SELECT b.BookingId, b.BookingCode, b.BranchId, b.BarberId, br.FullName AS BarberName,
                   b.ServiceId, b.ServiceNameSnapshot, b.ServicePriceSnapshot,
                   b.DurationMinutesSnapshot, b.BufferMinutesSnapshot,
                   b.BookingDateLocal, b.StartTimeUtc, b.EndTimeUtc,
                   b.Status, b.Notes, b.CancelReason, b.CreatedAtUtc
            FROM dbo.Bookings b
            INNER JOIN dbo.Barbers br ON b.BarberId = br.BarberId
            WHERE b.CustomerId = @CustomerId
              AND (@Status IS NULL OR b.Status = @Status)
            ORDER BY b.CreatedAtUtc DESC, b.BookingId DESC
            OFFSET @Offset ROWS FETCH NEXT @PageSize ROWS ONLY;
            """;

        cmd.Parameters.Add("@CustomerId", SqlDbType.Int).Value = customerId;
        cmd.Parameters.Add("@Status", SqlDbType.VarChar, 20).Value =
            string.IsNullOrWhiteSpace(status) ? DBNull.Value : status;
        cmd.Parameters.Add("@Offset", SqlDbType.Int).Value = offset;
        cmd.Parameters.Add("@PageSize", SqlDbType.Int).Value = pageSize;

        await using var reader = await cmd.ExecuteReaderAsync(cancellationToken);
        if (await reader.ReadAsync(cancellationToken))
        {
            totalItems = reader.GetInt32(0);
        }

        if (await reader.NextResultAsync(cancellationToken))
        {
            while (await reader.ReadAsync(cancellationToken))
            {
                items.Add(MapBookingResponse(reader, idempotentReplay: null));
            }
        }

        return (items, totalItems);
    }

    private static BookingResponse MapBookingResponse(SqlDataReader reader, bool? idempotentReplay)
    {
        var bookingDateLocal = DateOnly.FromDateTime(reader.GetDateTime(10));
        var startUtc = DateTime.SpecifyKind(reader.GetDateTime(11), DateTimeKind.Utc);
        var endUtc = DateTime.SpecifyKind(reader.GetDateTime(12), DateTimeKind.Utc);
        var createdAtUtc = DateTime.SpecifyKind(reader.GetDateTime(16), DateTimeKind.Utc);

        var startUtcOffset = new DateTimeOffset(startUtc, TimeSpan.Zero);
        var endUtcOffset = new DateTimeOffset(endUtc, TimeSpan.Zero);
        var createdUtcOffset = new DateTimeOffset(createdAtUtc, TimeSpan.Zero);
        var startLocal = startUtcOffset.ToOffset(Utc7Offset);
        var endLocal = endUtcOffset.ToOffset(Utc7Offset);

        var status = reader.GetString(13);

        return new BookingResponse(
            BookingId: reader.GetInt64(0),
            BookingCode: reader.GetString(1),
            BranchId: reader.GetInt32(2),
            BarberId: reader.GetInt32(3),
            BarberName: reader.GetString(4),
            ServiceId: reader.IsDBNull(5) ? null : reader.GetInt32(5),
            ServiceNameSnapshot: reader.GetString(6),
            PriceSnapshot: decimal.ToInt64(reader.GetDecimal(7)),
            DurationSnapshot: reader.GetInt16(8),
            BufferMinutesSnapshot: reader.GetByte(9),
            BookingDateLocal: bookingDateLocal.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
            StartTime: startLocal.ToString("yyyy-MM-ddTHH:mm:ss+07:00", CultureInfo.InvariantCulture),
            EndTime: endLocal.ToString("yyyy-MM-ddTHH:mm:ss+07:00", CultureInfo.InvariantCulture),
            StartTimeUtc: startUtcOffset.ToString("yyyy-MM-ddTHH:mm:ssZ", CultureInfo.InvariantCulture),
            EndTimeUtc: endUtcOffset.ToString("yyyy-MM-ddTHH:mm:ssZ", CultureInfo.InvariantCulture),
            Status: status,
            StatusLabelVi: BookingStatusHelper.ToVietnameseLabel(status),
            Notes: reader.IsDBNull(14) ? null : reader.GetString(14),
            CancelReason: reader.IsDBNull(15) ? null : reader.GetString(15),
            IdempotentReplay: idempotentReplay,
            CreatedAtUtc: createdUtcOffset.ToString("yyyy-MM-ddTHH:mm:ssZ", CultureInfo.InvariantCulture));
    }
}

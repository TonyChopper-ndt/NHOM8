using System.Data;
using HairSalonApi.Models;

namespace HairSalonApi.Repositories;

public interface ICatalogRepository
{
    Task<(IReadOnlyList<ServiceItem> Items, int TotalItems)> GetActiveServicesAsync(
        int page,
        int pageSize,
        CancellationToken cancellationToken = default);

    Task<(IReadOnlyList<BarberItem> Items, int TotalItems)> GetActiveBarbersAsync(
        int page,
        int pageSize,
        CancellationToken cancellationToken = default);

    Task<BarberAvailabilityRecord?> GetBarberAvailabilityAsync(
        int barberId,
        CancellationToken cancellationToken = default);

    Task<ServiceAvailabilityRecord?> GetServiceAvailabilityAsync(
        int serviceId,
        CancellationToken cancellationToken = default);

    Task<BarberScheduleRecord?> GetBarberScheduleAsync(
        int barberId,
        byte dayOfWeek,
        CancellationToken cancellationToken = default);
}

public sealed class CatalogRepository : ICatalogRepository
{
    private readonly IDbConnectionFactory _connectionFactory;

    public CatalogRepository(IDbConnectionFactory connectionFactory)
    {
        _connectionFactory = connectionFactory;
    }

    public async Task<(IReadOnlyList<ServiceItem> Items, int TotalItems)> GetActiveServicesAsync(
        int page,
        int pageSize,
        CancellationToken cancellationToken = default)
    {
        var offset = (page - 1) * pageSize;
        var items = new List<ServiceItem>();
        var totalItems = 0;

        await using var conn = await _connectionFactory.OpenConnectionAsync(cancellationToken);
        await using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            SELECT COUNT(1) FROM dbo.Services WHERE IsActive = 1;

            SELECT ServiceId, BranchId, Name, Category, Price, DurationMinutes,
                   Description, ImageUrl, DisplayOrder
            FROM dbo.Services
            WHERE IsActive = 1
            ORDER BY DisplayOrder ASC, ServiceId ASC
            OFFSET @Offset ROWS FETCH NEXT @PageSize ROWS ONLY;
            """;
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
                items.Add(new ServiceItem(
                    ServiceId: reader.GetInt32(0),
                    BranchId: reader.GetInt32(1),
                    Name: reader.GetString(2),
                    Category: reader.GetString(3),
                    Price: decimal.ToInt64(reader.GetDecimal(4)),
                    DurationMinutes: reader.GetInt16(5),
                    Description: reader.IsDBNull(6) ? null : reader.GetString(6),
                    ImageUrl: reader.IsDBNull(7) ? null : reader.GetString(7),
                    DisplayOrder: reader.GetInt16(8)));
            }
        }

        return (items, totalItems);
    }

    public async Task<(IReadOnlyList<BarberItem> Items, int TotalItems)> GetActiveBarbersAsync(
        int page,
        int pageSize,
        CancellationToken cancellationToken = default)
    {
        var offset = (page - 1) * pageSize;
        var items = new List<BarberItem>();
        var totalItems = 0;

        await using var conn = await _connectionFactory.OpenConnectionAsync(cancellationToken);
        await using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            SELECT COUNT(1) FROM dbo.Barbers WHERE IsActive = 1;

            SELECT BarberId, BranchId, FullName, Level, Specialty,
                   ExperienceYears, Rating, AvatarUrl
            FROM dbo.Barbers
            WHERE IsActive = 1
            ORDER BY BarberId ASC
            OFFSET @Offset ROWS FETCH NEXT @PageSize ROWS ONLY;
            """;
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
                items.Add(new BarberItem(
                    BarberId: reader.GetInt32(0),
                    BranchId: reader.GetInt32(1),
                    FullName: reader.GetString(2),
                    Level: reader.GetString(3),
                    Specialty: reader.GetString(4),
                    ExperienceYears: reader.GetByte(5),
                    Rating: reader.GetDecimal(6),
                    AvatarUrl: reader.IsDBNull(7) ? null : reader.GetString(7)));
            }
        }

        return (items, totalItems);
    }

    public async Task<BarberAvailabilityRecord?> GetBarberAvailabilityAsync(
        int barberId,
        CancellationToken cancellationToken = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(cancellationToken);
        await using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            SELECT BarberId, IsActive
            FROM dbo.Barbers
            WHERE BarberId = @BarberId;
            """;
        cmd.Parameters.Add("@BarberId", SqlDbType.Int).Value = barberId;

        await using var reader = await cmd.ExecuteReaderAsync(cancellationToken);
        if (!await reader.ReadAsync(cancellationToken))
        {
            return null;
        }

        return new BarberAvailabilityRecord(
            BarberId: reader.GetInt32(0),
            IsActive: reader.GetBoolean(1));
    }

    public async Task<ServiceAvailabilityRecord?> GetServiceAvailabilityAsync(
        int serviceId,
        CancellationToken cancellationToken = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(cancellationToken);
        await using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            SELECT ServiceId, DurationMinutes, IsActive
            FROM dbo.Services
            WHERE ServiceId = @ServiceId;
            """;
        cmd.Parameters.Add("@ServiceId", SqlDbType.Int).Value = serviceId;

        await using var reader = await cmd.ExecuteReaderAsync(cancellationToken);
        if (!await reader.ReadAsync(cancellationToken))
        {
            return null;
        }

        return new ServiceAvailabilityRecord(
            ServiceId: reader.GetInt32(0),
            DurationMinutes: reader.GetInt16(1),
            IsActive: reader.GetBoolean(2));
    }

    public async Task<BarberScheduleRecord?> GetBarberScheduleAsync(
        int barberId,
        byte dayOfWeek,
        CancellationToken cancellationToken = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(cancellationToken);
        await using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            SELECT BarberId, DayOfWeek, StartTime, EndTime, BufferMinutes, IsWorking
            FROM dbo.BarberSchedules
            WHERE BarberId = @BarberId AND DayOfWeek = @DayOfWeek;
            """;
        cmd.Parameters.Add("@BarberId", SqlDbType.Int).Value = barberId;
        cmd.Parameters.Add("@DayOfWeek", SqlDbType.TinyInt).Value = dayOfWeek;

        await using var reader = await cmd.ExecuteReaderAsync(cancellationToken);
        if (!await reader.ReadAsync(cancellationToken))
        {
            return null;
        }

        return new BarberScheduleRecord(
            BarberId: reader.GetInt32(0),
            DayOfWeek: reader.GetByte(1),
            StartTime: reader.GetTimeSpan(2),
            EndTime: reader.GetTimeSpan(3),
            BufferMinutes: reader.GetByte(4),
            IsWorking: reader.GetBoolean(5));
    }
}

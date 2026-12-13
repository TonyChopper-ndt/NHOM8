namespace HairSalonApi.Models;

public sealed record ServiceItem(
    int ServiceId,
    int BranchId,
    string Name,
    string Category,
    long Price,
    int DurationMinutes,
    string? Description,
    string? ImageUrl,
    int DisplayOrder);

public sealed record BarberItem(
    int BarberId,
    int BranchId,
    string FullName,
    string Level,
    string Specialty,
    int ExperienceYears,
    decimal Rating,
    string? AvatarUrl);

public sealed record ServiceAvailabilityRecord(
    int ServiceId,
    int DurationMinutes,
    bool IsActive);

public sealed record BarberAvailabilityRecord(
    int BarberId,
    bool IsActive);

public sealed record BarberScheduleRecord(
    int BarberId,
    byte DayOfWeek,
    TimeSpan StartTime,
    TimeSpan EndTime,
    byte BufferMinutes,
    bool IsWorking);

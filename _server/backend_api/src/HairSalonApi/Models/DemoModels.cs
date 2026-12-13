namespace HairSalonApi.Models;

public sealed record DemoResetCounts(
    int Users,
    int Services,
    int Barbers,
    int BarberSchedules,
    int Bookings);

public sealed record DemoResetResponse(
    bool Reset,
    long DurationMs,
    DemoResetCounts Counts,
    string ServerTimeUtc7,
    string Message);

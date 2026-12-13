using System.Text.Json.Serialization;

namespace HairSalonApi.Models;

public sealed record SlotItem(
    string StartTime,
    string EndTime,
    string StartTimeUtc,
    string Label,
    string Status,
    string? Reason);

public sealed record BarberSlotsResponse(
    int BarberId,
    int ServiceId,
    int ServiceDurationMinutes,
    int BufferMinutes,
    string Date,
    string? ShiftStart,
    string? ShiftEnd,
    bool IsWorkingDay,
    string ServerTimeUtc7,
    IReadOnlyList<SlotItem> Slots);

public sealed class CreateBookingRequest
{
    public int BarberId { get; set; }
    public int ServiceId { get; set; }
    public DateTimeOffset StartTime { get; set; }
    public string? Notes { get; set; }
}

public sealed record BookingResponse(
    long BookingId,
    string BookingCode,
    int BranchId,
    int BarberId,
    string BarberName,
    int? ServiceId,
    string ServiceNameSnapshot,
    long PriceSnapshot,
    int DurationSnapshot,
    int BufferMinutesSnapshot,
    string BookingDateLocal,
    string StartTime,
    string EndTime,
    string StartTimeUtc,
    string EndTimeUtc,
    string Status,
    string StatusLabelVi,
    string? Notes,
    string? CancelReason,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    bool? IdempotentReplay,
    string CreatedAtUtc);

public sealed record BookingSlotWindowRecord(
    DateTime StartTimeUtc,
    DateTime EndTimeUtc,
    DateTime BlockedUntilUtc);

public sealed record AtomicBookingProcResult(
    int ResultCode,
    string ErrorCode,
    long? CreatedBookingId);

public static class BookingStatusHelper
{
    public static readonly IReadOnlySet<string> ValidStatuses = new HashSet<string>(StringComparer.Ordinal)
    {
        "CONFIRMED",
        "CHECKED_IN",
        "IN_PROGRESS",
        "COMPLETED",
        "CANCELLED",
        "NO_SHOW"
    };

    public static string ToVietnameseLabel(string status) => status switch
    {
        "CONFIRMED" => "Đã đặt",
        "CHECKED_IN" => "Đã đến tiệm",
        "IN_PROGRESS" => "Đang phục vụ",
        "COMPLETED" => "Hoàn thành",
        "CANCELLED" => "Đã hủy",
        "NO_SHOW" => "Không đến",
        _ => status
    };
}

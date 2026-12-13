namespace HairSalonApi.Models;

/// <summary>
/// Unified error envelope returned across all 4xx and 5xx API responses.
/// </summary>
public sealed record ErrorResponse(
    string Code,
    string Message,
    object? Details,
    string TraceId);

/// <summary>
/// Canonical API error codes and default Vietnamese messages per api.md contract.
/// </summary>
public static class ErrorCodes
{
    public const string ValidationError = "VALIDATION_ERROR";
    public const string InvalidPhone = "INVALID_PHONE";
    public const string InvalidFullName = "INVALID_FULLNAME";
    public const string InvalidPassword = "INVALID_PASSWORD";
    public const string InvalidIdempotencyKey = "INVALID_IDEMPOTENCY_KEY";
    public const string OutOfBookingWindow = "OUT_OF_BOOKING_WINDOW";
    public const string InvalidSlotStep = "INVALID_SLOT_STEP";
    public const string OutsideShiftHours = "OUTSIDE_SHIFT_HOURS";
    public const string BarberDayOff = "BARBER_DAY_OFF";
    public const string ServiceNotAvailable = "SERVICE_NOT_AVAILABLE";
    public const string BarberNotAvailable = "BARBER_NOT_AVAILABLE";
    public const string CustomerNotAvailable = "CUSTOMER_NOT_AVAILABLE";
    public const string Unauthorized = "UNAUTHORIZED";
    public const string SessionRevoked = "SESSION_REVOKED";
    public const string InvalidCredentials = "INVALID_CREDENTIALS";
    public const string Forbidden = "FORBIDDEN";
    public const string DemoModeDisabled = "DEMO_MODE_DISABLED";
    public const string DemoLoopbackOnly = "DEMO_LOOPBACK_ONLY";
    public const string DemoPinInvalid = "DEMO_PIN_INVALID";
    public const string BarberNotFound = "BARBER_NOT_FOUND";
    public const string ServiceNotFound = "SERVICE_NOT_FOUND";
    public const string PhoneAlreadyExists = "PHONE_ALREADY_EXISTS";
    public const string SlotConflict = "SLOT_CONFLICT";
    public const string BufferConflict = "BUFFER_CONFLICT";
    public const string CustomerTimeConflict = "CUSTOMER_TIME_CONFLICT";
    public const string MaxActiveBookingsReached = "MAX_ACTIVE_BOOKINGS_REACHED";
    public const string AccountLocked = "ACCOUNT_LOCKED";
    public const string RateLimitExceeded = "RATE_LIMIT_EXCEEDED";
    public const string PayloadTooLarge = "PAYLOAD_TOO_LARGE";
    public const string InternalError = "INTERNAL_ERROR";
    public const string DatabaseUnavailable = "DATABASE_UNAVAILABLE";

    public static string GetDefaultMessage(string code) => code switch
    {
        ValidationError => "Dữ liệu đầu vào không hợp lệ, vui lòng kiểm tra lại.",
        InvalidPhone => "Số điện thoại gồm 10 chữ số, bắt đầu bằng 03, 05, 07, 08 hoặc 09.",
        InvalidFullName => "Vui lòng nhập họ tên từ 2 đến 60 ký tự.",
        InvalidPassword => "Mật khẩu phải từ 6 đến 50 ký tự và không có khoảng trắng ở đầu hoặc cuối.",
        InvalidIdempotencyKey => "Header Idempotency-Key phải là chuỗi UUID hợp lệ (tối đa 64 ký tự).",
        OutOfBookingWindow => "Chỉ được đặt lịch trước tối thiểu 30 phút và tối đa 14 ngày.",
        InvalidSlotStep => "Giờ bắt đầu phải theo bước 30 phút (ví dụ 08:30, 09:00, 09:30).",
        OutsideShiftHours => "Thời gian thực hiện dịch vụ vượt quá ca làm việc của thợ.",
        BarberDayOff => "Thợ không có ca làm việc vào ngày bạn chọn.",
        ServiceNotAvailable => "Dịch vụ đã chọn hiện không khả dụng.",
        BarberNotAvailable => "Thợ cắt tóc đã chọn hiện không hoạt động.",
        CustomerNotAvailable => "Tài khoản hiện không khả dụng.",
        Unauthorized => "Phiên đăng nhập đã hết hạn, vui lòng đăng nhập lại.",
        SessionRevoked => "Phiên đăng nhập đã bị thu hồi hoặc đăng xuất, vui lòng đăng nhập lại.",
        InvalidCredentials => "Số điện thoại hoặc mật khẩu chưa đúng.",
        Forbidden => "Bạn không có quyền thực hiện thao tác này.",
        DemoModeDisabled => "Chức năng khôi phục dữ liệu mẫu chỉ khả dụng ở Chế độ trình diễn.",
        DemoLoopbackOnly => "Chức năng khôi phục dữ liệu mẫu chỉ cho phép gọi từ máy cục bộ.",
        DemoPinInvalid => "Bạn không có quyền thực hiện khôi phục dữ liệu mẫu (PIN không hợp lệ).",
        BarberNotFound => "Không tìm thấy thông tin thợ cắt tóc.",
        ServiceNotFound => "Không tìm thấy thông tin dịch vụ.",
        PhoneAlreadyExists => "Số điện thoại này đã được đăng ký. Bạn có muốn đăng nhập không?",
        SlotConflict => "Khung giờ này vừa có người đặt, vui lòng chọn giờ hoặc thợ khác.",
        BufferConflict => "Khung giờ này chạm vào thời gian dọn ghế 10 phút của lịch liền kề, vui lòng chọn khung giờ khác.",
        CustomerTimeConflict => "Bạn đã có lịch hẹn khác trong khung giờ này.",
        MaxActiveBookingsReached => "Bạn đang có 3 lịch hẹn chưa hoàn thành (mức tối đa).",
        AccountLocked => "Bạn đã nhập sai quá 5 lần, vui lòng thử lại sau 5 phút.",
        RateLimitExceeded => "Bạn thao tác quá nhanh, vui lòng thử lại sau ít phút.",
        PayloadTooLarge => "Dữ liệu gửi lên vượt quá giới hạn cho phép (tối đa 64 KB).",
        DatabaseUnavailable => "Không kết nối được tới cơ sở dữ liệu SQL Server.",
        _ => "Hệ thống đang gặp sự cố tạm thời, vui lòng thử lại sau."
    };
}

/// <summary>
/// Domain exception mapped by GlobalExceptionMiddleware into the Unified Error Envelope.
/// </summary>
public sealed class ApiException : Exception
{
    public int StatusCode { get; }
    public string Code { get; }
    public object? Details { get; }
    public int? RetryAfterSeconds { get; }

    public ApiException(
        int statusCode,
        string code,
        string? message = null,
        object? details = null,
        int? retryAfterSeconds = null)
        : base(message ?? ErrorCodes.GetDefaultMessage(code))
    {
        StatusCode = statusCode;
        Code = code;
        Details = details;
        RetryAfterSeconds = retryAfterSeconds;
    }
}

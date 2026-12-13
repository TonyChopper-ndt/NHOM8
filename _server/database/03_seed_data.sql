-- ============================================================================
-- File: 03_seed_data.sql
-- Target: SalonBookingDB on Microsoft SQL Server 2022 Express
-- Purpose: Idempotent Seed Data (< 15s) - YC-030
--   2 Customers (0912345678 / Salon@2026 & 0901000002 / Salon@2026),
--   10 Services, 5 Barbers, 35 BarberSchedules, 5 Bookings (BK-SEED-0001..0005)
-- ============================================================================
USE [SalonBookingDB];
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

BEGIN TRAN;

-- 1. SEED 2 TAI KHOAN KHACH HANG MAU
-- @DemoPasswordHash duoc sinh that bang BCrypt.Net-Next (WorkFactor=11)
-- tu SHA-256 hex thuong 64 ky tu cua mat khau "Salon@2026" (da chuan hoa NFC).
DECLARE @DemoPasswordHash NVARCHAR(100) = N'$2a$11$jOZ.fsR4lsiGV7XZOepSduvFLfHWl06fSvboS/rv68k51RH5bN1ZC';

MERGE dbo.Users AS tgt
USING (VALUES
    ('0912345678', @DemoPasswordHash, N'Nguyễn Hoàng Nam', 'Customer'),
    ('0901000002', @DemoPasswordHash, N'Trần Thị Bình',    'Customer')
) AS src (Phone, PasswordHash, FullName, Role)
ON tgt.Phone = src.Phone
WHEN MATCHED THEN
    UPDATE SET
        tgt.PasswordHash = src.PasswordHash,
        tgt.FullName = src.FullName,
        tgt.Role = src.Role,
        tgt.IsActive = 1,
        tgt.FailedLoginCount = 0,
        tgt.FirstFailedAtUtc = NULL,
        tgt.LockedUntilUtc = NULL,
        tgt.UpdatedAtUtc = SYSUTCDATETIME()
WHEN NOT MATCHED THEN
    INSERT (Phone, PasswordHash, FullName, Role, IsActive)
    VALUES (src.Phone, src.PasswordHash, src.FullName, src.Role, 1);

-- 2. SEED 10 DICH VU TIENG VIET (co DV 120.000d / 45p va DV le 25p)
MERGE dbo.Services AS tgt
USING (VALUES
    (1, N'Cắt gội tạo kiểu',             N'Chung', 120000, 45, N'Cắt tạo kiểu theo dáng mặt, gội massage thư giãn và sấy tạo phom.', N'assets/images/svc_01.jpg', 1),
    (1, N'Cắt tóc nam nhanh',            N'Nam',    70000, 25, N'Cắt gọn nhanh, cạo viền sạch sẽ phù hợp lịch bận rộn.',             N'assets/images/svc_02.jpg', 2),
    (1, N'Cắt Fade / Undercut chuẩn',    N'Nam',   100000, 30, N'Kỹ thuật Fade chuyển tầng mịn, cạo viền và vuốt sáp hoàn thiện.',    N'assets/images/svc_03.jpg', 3),
    (1, N'Cắt tóc nữ Layer / Bob',       N'Nữ',    180000, 60, N'Tỉa tầng Layer mềm mại hoặc cắt Bob hiện đại kèm sấy tạo kiểu.',     N'assets/images/svc_04.jpg', 4),
    (1, N'Gội đầu dưỡng sinh thảo dược', N'Chung',  90000, 30, N'Gội thảo dược kết hợp bấm huyệt cổ vai gáy giúp giảm căng thẳng.',   N'assets/images/svc_05.jpg', 5),
    (1, N'Nhuộm thời trang phủ bóng',    N'Chung', 350000, 90, N'Nhuộm màu thời trang đều màu, dưỡng ẩm hạn chế khô xơ tóc.',         N'assets/images/svc_06.jpg', 6),
    (1, N'Nhuộm phủ bạc tự nhiên',       N'Chung', 250000, 60, N'Phủ bạc tông nâu đen/nâu trầm tự nhiên, dịu nhẹ da đầu.',            N'assets/images/svc_07.jpg', 7),
    (1, N'Uốn phồng / Uốn xoăn nhẹ',     N'Nam',   320000, 90, N'Tạo độ phồng chân tóc và nếp xoăn tự nhiên dễ chăm sóc tại nhà.',    N'assets/images/svc_08.jpg', 8),
    (1, N'Phục hồi tóc hư tổn Keratin',  N'Nữ',    280000, 60, N'Bổ sung Keratin và hấp dầu nóng giúp tóc mềm mượt chắc khỏe.',       N'assets/images/svc_09.jpg', 9),
    (1, N'Cắt mái & Tỉa đuôi nhẹ',       N'Nữ',     50000, 15, N'Cắt mái bay/mái thưa và tỉa bỏ phần đuôi tóc chẻ ngọn.',             N'assets/images/svc_10.jpg', 10)
) AS src (BranchId, Name, Category, Price, DurationMinutes, Description, ImageUrl, DisplayOrder)
ON tgt.BranchId = src.BranchId AND tgt.Name = src.Name
WHEN NOT MATCHED THEN
    INSERT (BranchId, Name, Category, Price, DurationMinutes, Description, ImageUrl, DisplayOrder, IsActive)
    VALUES (src.BranchId, src.Name, src.Category, src.Price, src.DurationMinutes, src.Description, src.ImageUrl, src.DisplayOrder, 1);

-- 3. SEED 5 THO CAT TOC MAU (Anh sach ban quyen)
MERGE dbo.Barbers AS tgt
USING (VALUES
    (1, N'Nguyễn Minh Tuấn', N'Master',     N'Fade, Undercut, tư vấn kiểu theo dáng mặt', 8, 4.9, N'assets/images/barber_01.jpg'),
    (1, N'Lê Hoàng Nam',     N'Chuyên gia', N'Tóc nam Hàn Quốc, Layer, uốn phồng',        6, 4.8, N'assets/images/barber_02.jpg'),
    (1, N'Phạm Thị Hương',   N'Master',     N'Layer nữ, Bob, nhuộm thời trang giữ ẩm',    7, 4.9, N'assets/images/barber_03.jpg'),
    (1, N'Trần Quốc Bảo',    N'Thợ chính',  N'Cắt gọn cổ điển, Side Part, cạo viền',      4, 4.7, N'assets/images/barber_04.jpg'),
    (1, N'Võ Minh Khôi',     N'Chuyên gia', N'Nhuộm màu sáng, phục hồi Keratin, tạo kiểu',5, 4.8, N'assets/images/barber_05.jpg')
) AS src (BranchId, FullName, Level, Specialty, ExperienceYears, Rating, AvatarUrl)
ON tgt.BranchId = src.BranchId AND tgt.FullName = src.FullName
WHEN NOT MATCHED THEN
    INSERT (BranchId, FullName, Level, Specialty, ExperienceYears, Rating, AvatarUrl, IsActive)
    VALUES (src.BranchId, src.FullName, src.Level, src.Specialty, src.ExperienceYears, src.Rating, src.AvatarUrl, 1);

-- 4. SEED CA LAM VIEC 7 NGAY (08:30 - 20:30, Buffer 10 phut) CHO 5 THO (35 dong)
;WITH Days AS (
    SELECT v.DayOfWeek
    FROM (VALUES (0),(1),(2),(3),(4),(5),(6)) AS v(DayOfWeek)
)
MERGE dbo.BarberSchedules AS tgt
USING (
    SELECT b.BarberId, d.DayOfWeek
    FROM dbo.Barbers b
    CROSS JOIN Days d
    WHERE b.IsActive = 1
) AS src
ON tgt.BarberId = src.BarberId AND tgt.DayOfWeek = src.DayOfWeek
WHEN NOT MATCHED THEN
    INSERT (BarberId, DayOfWeek, StartTime, EndTime, BufferMinutes, IsWorking)
    VALUES (src.BarberId, src.DayOfWeek, '08:30:00', '20:30:00', 10, 1);

-- 5. SEED 5 LICH HEN MAU CHO TAI KHOAN #1 (2 CONFIRMED, 2 COMPLETED, 1 CANCELLED)
DECLARE @Customer1Id INT = (SELECT TOP 1 UserId FROM dbo.Users WHERE Phone = '0912345678');
DECLARE @Barber1Id   INT = (SELECT TOP 1 BarberId FROM dbo.Barbers WHERE FullName = N'Nguyễn Minh Tuấn');
DECLARE @Barber2Id   INT = (SELECT TOP 1 BarberId FROM dbo.Barbers WHERE FullName = N'Lê Hoàng Nam');
DECLARE @Barber3Id   INT = (SELECT TOP 1 BarberId FROM dbo.Barbers WHERE FullName = N'Phạm Thị Hương');

DECLARE @Svc1Id INT = (SELECT TOP 1 ServiceId FROM dbo.Services WHERE Name = N'Cắt gội tạo kiểu');
DECLARE @Svc2Id INT = (SELECT TOP 1 ServiceId FROM dbo.Services WHERE Name = N'Cắt tóc nam nhanh');
DECLARE @Svc3Id INT = (SELECT TOP 1 ServiceId FROM dbo.Services WHERE Name = N'Cắt Fade / Undercut chuẩn');
DECLARE @Svc5Id INT = (SELECT TOP 1 ServiceId FROM dbo.Services WHERE Name = N'Gội đầu dưỡng sinh thảo dược');
DECLARE @Svc6Id INT = (SELECT TOP 1 ServiceId FROM dbo.Services WHERE Name = N'Nhuộm thời trang phủ bóng');

DECLARE @TodayLocal DATE = CAST(DATEADD(HOUR, 7, SYSUTCDATETIME()) AS DATE);

-- Helper: Gio VN 09:00 = 02:00 UTC; 10:00 = 03:00 UTC; 14:00 = 07:00 UTC; 15:00 = 08:00 UTC; 16:00 = 09:00 UTC
DECLARE @D_Plus1  DATE = DATEADD(DAY,  1, @TodayLocal);
DECLARE @D_Plus2  DATE = DATEADD(DAY,  2, @TodayLocal);
DECLARE @D_Minus2 DATE = DATEADD(DAY, -2, @TodayLocal);
DECLARE @D_Minus5 DATE = DATEADD(DAY, -5, @TodayLocal);
DECLARE @D_Minus1 DATE = DATEADD(DAY, -1, @TodayLocal);

MERGE dbo.Bookings AS tgt
USING (VALUES
    -- 1. CONFIRMED (Ngay mai 09:00 VN = 02:00 UTC, 45p + 10p dem)
    ('BK-SEED-0001', 1, @Customer1Id, @Barber1Id, @Svc1Id, N'Cắt gội tạo kiểu',             120000, 45, 10,
     @D_Plus1,  DATEADD(HOUR, 2, CAST(@D_Plus1 AS DATETIME2(0))),
     DATEADD(MINUTE, 45, DATEADD(HOUR, 2, CAST(@D_Plus1 AS DATETIME2(0)))),
     DATEADD(MINUTE, 55, DATEADD(HOUR, 2, CAST(@D_Plus1 AS DATETIME2(0)))),
     'CONFIRMED', N'Tỉa gọn hai bên, giữ độ dài phần mái.', NULL),

    -- 2. CONFIRMED (Ngay kia 14:00 VN = 07:00 UTC, 30p + 10p dem)
    ('BK-SEED-0002', 1, @Customer1Id, @Barber2Id, @Svc5Id, N'Gội đầu dưỡng sinh thảo dược',  90000, 30, 10,
     @D_Plus2,  DATEADD(HOUR, 7, CAST(@D_Plus2 AS DATETIME2(0))),
     DATEADD(MINUTE, 30, DATEADD(HOUR, 7, CAST(@D_Plus2 AS DATETIME2(0)))),
     DATEADD(MINUTE, 40, DATEADD(HOUR, 7, CAST(@D_Plus2 AS DATETIME2(0)))),
     'CONFIRMED', NULL, NULL),

    -- 3. COMPLETED (2 ngay truoc 10:00 VN = 03:00 UTC, 30p + 10p dem)
    ('BK-SEED-0003', 1, @Customer1Id, @Barber1Id, @Svc3Id, N'Cắt Fade / Undercut chuẩn',    100000, 30, 10,
     @D_Minus2, DATEADD(HOUR, 3, CAST(@D_Minus2 AS DATETIME2(0))),
     DATEADD(MINUTE, 30, DATEADD(HOUR, 3, CAST(@D_Minus2 AS DATETIME2(0)))),
     DATEADD(MINUTE, 40, DATEADD(HOUR, 3, CAST(@D_Minus2 AS DATETIME2(0)))),
     'COMPLETED', N'Fade thấp tự nhiên.', NULL),

    -- 4. COMPLETED (5 ngay truoc 16:00 VN = 09:00 UTC, 25p + 10p dem)
    ('BK-SEED-0004', 1, @Customer1Id, @Barber2Id, @Svc2Id, N'Cắt tóc nam nhanh',             70000, 25, 10,
     @D_Minus5, DATEADD(HOUR, 9, CAST(@D_Minus5 AS DATETIME2(0))),
     DATEADD(MINUTE, 25, DATEADD(HOUR, 9, CAST(@D_Minus5 AS DATETIME2(0)))),
     DATEADD(MINUTE, 35, DATEADD(HOUR, 9, CAST(@D_Minus5 AS DATETIME2(0)))),
     'COMPLETED', NULL, NULL),

    -- 5. CANCELLED (Hom qua 15:00 VN = 08:00 UTC, 90p + 10p dem)
    ('BK-SEED-0005', 1, @Customer1Id, @Barber3Id, @Svc6Id, N'Nhuộm thời trang phủ bóng',    350000, 90, 10,
     @D_Minus1, DATEADD(HOUR, 8, CAST(@D_Minus1 AS DATETIME2(0))),
     DATEADD(MINUTE, 90,  DATEADD(HOUR, 8, CAST(@D_Minus1 AS DATETIME2(0)))),
     DATEADD(MINUTE, 100, DATEADD(HOUR, 8, CAST(@D_Minus1 AS DATETIME2(0)))),
     'CANCELLED', N'Dự kiến nhuộm nâu hạt dẻ.', N'Khách bận việc đột xuất, hẹn đặt lại cuối tuần.')
) AS src (
    BookingCode, BranchId, CustomerId, BarberId, ServiceId,
    ServiceNameSnapshot, ServicePriceSnapshot, DurationMinutesSnapshot, BufferMinutesSnapshot,
    BookingDateLocal, StartTimeUtc, EndTimeUtc, BlockedUntilUtc,
    Status, Notes, CancelReason
)
ON tgt.BookingCode = src.BookingCode
WHEN NOT MATCHED THEN
    INSERT (
        BookingCode, BranchId, CustomerId, BarberId, ServiceId,
        ServiceNameSnapshot, ServicePriceSnapshot, DurationMinutesSnapshot, BufferMinutesSnapshot,
        BookingDateLocal, StartTimeUtc, EndTimeUtc, BlockedUntilUtc,
        Status, Notes, CancelReason
    )
    VALUES (
        src.BookingCode, src.BranchId, src.CustomerId, src.BarberId, src.ServiceId,
        src.ServiceNameSnapshot, src.ServicePriceSnapshot, src.DurationMinutesSnapshot, src.BufferMinutesSnapshot,
        src.BookingDateLocal, src.StartTimeUtc, src.EndTimeUtc, src.BlockedUntilUtc,
        src.Status, src.Notes, src.CancelReason
    );

COMMIT TRAN;
PRINT N'Seed Data hoan tat thanh cong (idempotent).';
GO

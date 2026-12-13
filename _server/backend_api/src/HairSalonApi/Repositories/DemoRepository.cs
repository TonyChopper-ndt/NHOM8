using HairSalonApi.Models;

namespace HairSalonApi.Repositories;

public interface IDemoRepository
{
    Task<DemoResetCounts> ResetDemoDataAsync(CancellationToken cancellationToken = default);
}

public sealed class DemoRepository : IDemoRepository
{
    private readonly IDbConnectionFactory _connectionFactory;

    public DemoRepository(IDbConnectionFactory connectionFactory)
    {
        _connectionFactory = connectionFactory;
    }

    public async Task<DemoResetCounts> ResetDemoDataAsync(CancellationToken cancellationToken = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(cancellationToken);
        await using var cmd = conn.CreateCommand();
        cmd.CommandTimeout = 15;
        cmd.CommandText = """
            SET XACT_ABORT ON;
            SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;

            BEGIN TRAN;

            -- 1. Clear transient runtime data and non-seed rows respecting FK NO ACTION order
            DELETE FROM dbo.UserSessions;
            DELETE FROM dbo.Bookings;

            UPDATE dbo.Barbers
            SET UserId = NULL
            WHERE UserId IS NOT NULL;

            DELETE FROM dbo.BarberSchedules
            WHERE BarberId NOT IN (
                SELECT BarberId FROM dbo.Barbers
                WHERE BranchId = 1
                  AND FullName IN (
                      N'Nguyễn Minh Tuấn',
                      N'Lê Hoàng Nam',
                      N'Phạm Thị Hương',
                      N'Trần Quốc Bảo',
                      N'Võ Minh Khôi'
                  )
            );

            DELETE FROM dbo.Barbers
            WHERE NOT (
                BranchId = 1
                AND FullName IN (
                    N'Nguyễn Minh Tuấn',
                    N'Lê Hoàng Nam',
                    N'Phạm Thị Hương',
                    N'Trần Quốc Bảo',
                    N'Võ Minh Khôi'
                )
            );

            DELETE FROM dbo.Services
            WHERE NOT (
                BranchId = 1
                AND Name IN (
                    N'Cắt gội tạo kiểu',
                    N'Cắt tóc nam nhanh',
                    N'Cắt Fade / Undercut chuẩn',
                    N'Cắt tóc nữ Layer / Bob',
                    N'Gội đầu dưỡng sinh thảo dược',
                    N'Nhuộm thời trang phủ bóng',
                    N'Nhuộm phủ bạc tự nhiên',
                    N'Uốn phồng / Uốn xoăn nhẹ',
                    N'Phục hồi tóc hư tổn Keratin',
                    N'Cắt mái & Tỉa đuôi nhẹ'
                )
            );

            DELETE FROM dbo.Users
            WHERE Phone NOT IN ('0912345678', '0901000002');

            -- 2. Restore 2 seed customer accounts (Salon@2026)
            DECLARE @DemoPasswordHash NVARCHAR(100) = N'$2a$11$jOZ.fsR4lsiGV7XZOepSduvFLfHWl06fSvboS/rv68k51RH5bN1ZC';

            MERGE dbo.Users AS tgt
            USING (VALUES
                ('0912345678', @DemoPasswordHash, N'Nguyễn Hoàng Nam', 'Customer'),
                ('0901000002', @DemoPasswordHash, N'Trần Thị Bình',    'Customer')
            ) AS src (Phone, PasswordHash, FullName, Role)
            ON tgt.Phone = src.Phone
            WHEN MATCHED THEN
                UPDATE SET
                    tgt.PasswordHash     = src.PasswordHash,
                    tgt.FullName         = src.FullName,
                    tgt.Email            = NULL,
                    tgt.Role             = src.Role,
                    tgt.NoShowCount      = 0,
                    tgt.FailedLoginCount = 0,
                    tgt.FirstFailedAtUtc = NULL,
                    tgt.LockedUntilUtc   = NULL,
                    tgt.IsActive         = 1,
                    tgt.UpdatedAtUtc     = SYSUTCDATETIME()
            WHEN NOT MATCHED THEN
                INSERT (Phone, PasswordHash, FullName, Role, IsActive)
                VALUES (src.Phone, src.PasswordHash, src.FullName, src.Role, 1);

            -- 3. Restore 10 seed services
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
            WHEN MATCHED THEN
                UPDATE SET
                    tgt.Category        = src.Category,
                    tgt.Price           = src.Price,
                    tgt.DurationMinutes = src.DurationMinutes,
                    tgt.Description     = src.Description,
                    tgt.ImageUrl        = src.ImageUrl,
                    tgt.DisplayOrder    = src.DisplayOrder,
                    tgt.IsActive        = 1,
                    tgt.UpdatedAtUtc    = SYSUTCDATETIME()
            WHEN NOT MATCHED THEN
                INSERT (BranchId, Name, Category, Price, DurationMinutes, Description, ImageUrl, DisplayOrder, IsActive)
                VALUES (src.BranchId, src.Name, src.Category, src.Price, src.DurationMinutes, src.Description, src.ImageUrl, src.DisplayOrder, 1);

            -- 4. Restore 5 seed barbers
            MERGE dbo.Barbers AS tgt
            USING (VALUES
                (1, N'Nguyễn Minh Tuấn', N'Master',     N'Fade, Undercut, tư vấn kiểu theo dáng mặt', 8, 4.9, N'assets/images/barber_01.jpg'),
                (1, N'Lê Hoàng Nam',     N'Chuyên gia', N'Tóc nam Hàn Quốc, Layer, uốn phồng',        6, 4.8, N'assets/images/barber_02.jpg'),
                (1, N'Phạm Thị Hương',   N'Master',     N'Layer nữ, Bob, nhuộm thời trang giữ ẩm',    7, 4.9, N'assets/images/barber_03.jpg'),
                (1, N'Trần Quốc Bảo',    N'Thợ chính',  N'Cắt gọn cổ điển, Side Part, cạo viền',      4, 4.7, N'assets/images/barber_04.jpg'),
                (1, N'Võ Minh Khôi',     N'Chuyên gia', N'Nhuộm màu sáng, phục hồi Keratin, tạo kiểu',5, 4.8, N'assets/images/barber_05.jpg')
            ) AS src (BranchId, FullName, Level, Specialty, ExperienceYears, Rating, AvatarUrl)
            ON tgt.BranchId = src.BranchId AND tgt.FullName = src.FullName
            WHEN MATCHED THEN
                UPDATE SET
                    tgt.Level           = src.Level,
                    tgt.Specialty       = src.Specialty,
                    tgt.ExperienceYears = src.ExperienceYears,
                    tgt.Rating          = src.Rating,
                    tgt.AvatarUrl       = src.AvatarUrl,
                    tgt.IsActive        = 1,
                    tgt.UpdatedAtUtc    = SYSUTCDATETIME()
            WHEN NOT MATCHED THEN
                INSERT (BranchId, FullName, Level, Specialty, ExperienceYears, Rating, AvatarUrl, IsActive)
                VALUES (src.BranchId, src.FullName, src.Level, src.Specialty, src.ExperienceYears, src.Rating, src.AvatarUrl, 1);

            -- 5. Restore 35 barber schedules (5 barbers x 7 days)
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
            WHEN MATCHED THEN
                UPDATE SET
                    tgt.StartTime     = '08:30:00',
                    tgt.EndTime       = '20:30:00',
                    tgt.BufferMinutes = 10,
                    tgt.IsWorking     = 1,
                    tgt.UpdatedAtUtc  = SYSUTCDATETIME()
            WHEN NOT MATCHED THEN
                INSERT (BarberId, DayOfWeek, StartTime, EndTime, BufferMinutes, IsWorking)
                VALUES (src.BarberId, src.DayOfWeek, '08:30:00', '20:30:00', 10, 1);

            -- 6. Restore 5 seed bookings (BK-SEED-0001..0005)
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
            DECLARE @D_Plus1  DATE = DATEADD(DAY,  1, @TodayLocal);
            DECLARE @D_Plus2  DATE = DATEADD(DAY,  2, @TodayLocal);
            DECLARE @D_Minus2 DATE = DATEADD(DAY, -2, @TodayLocal);
            DECLARE @D_Minus5 DATE = DATEADD(DAY, -5, @TodayLocal);
            DECLARE @D_Minus1 DATE = DATEADD(DAY, -1, @TodayLocal);

            INSERT INTO dbo.Bookings (
                BookingCode, BranchId, CustomerId, BarberId, ServiceId,
                ServiceNameSnapshot, ServicePriceSnapshot, DurationMinutesSnapshot, BufferMinutesSnapshot,
                BookingDateLocal, StartTimeUtc, EndTimeUtc, BlockedUntilUtc,
                Status, Notes, CancelReason
            )
            VALUES
                ('BK-SEED-0001', 1, @Customer1Id, @Barber1Id, @Svc1Id, N'Cắt gội tạo kiểu',             120000, 45, 10,
                 @D_Plus1,  DATEADD(HOUR, 2, CAST(@D_Plus1 AS DATETIME2(0))),
                 DATEADD(MINUTE, 45, DATEADD(HOUR, 2, CAST(@D_Plus1 AS DATETIME2(0)))),
                 DATEADD(MINUTE, 55, DATEADD(HOUR, 2, CAST(@D_Plus1 AS DATETIME2(0)))),
                 'CONFIRMED', N'Tỉa gọn hai bên, giữ độ dài phần mái.', NULL),

                ('BK-SEED-0002', 1, @Customer1Id, @Barber2Id, @Svc5Id, N'Gội đầu dưỡng sinh thảo dược',  90000, 30, 10,
                 @D_Plus2,  DATEADD(HOUR, 7, CAST(@D_Plus2 AS DATETIME2(0))),
                 DATEADD(MINUTE, 30, DATEADD(HOUR, 7, CAST(@D_Plus2 AS DATETIME2(0)))),
                 DATEADD(MINUTE, 40, DATEADD(HOUR, 7, CAST(@D_Plus2 AS DATETIME2(0)))),
                 'CONFIRMED', NULL, NULL),

                ('BK-SEED-0003', 1, @Customer1Id, @Barber1Id, @Svc3Id, N'Cắt Fade / Undercut chuẩn',    100000, 30, 10,
                 @D_Minus2, DATEADD(HOUR, 3, CAST(@D_Minus2 AS DATETIME2(0))),
                 DATEADD(MINUTE, 30, DATEADD(HOUR, 3, CAST(@D_Minus2 AS DATETIME2(0)))),
                 DATEADD(MINUTE, 40, DATEADD(HOUR, 3, CAST(@D_Minus2 AS DATETIME2(0)))),
                 'COMPLETED', N'Fade thấp tự nhiên.', NULL),

                ('BK-SEED-0004', 1, @Customer1Id, @Barber2Id, @Svc2Id, N'Cắt tóc nam nhanh',             70000, 25, 10,
                 @D_Minus5, DATEADD(HOUR, 9, CAST(@D_Minus5 AS DATETIME2(0))),
                 DATEADD(MINUTE, 25, DATEADD(HOUR, 9, CAST(@D_Minus5 AS DATETIME2(0)))),
                 DATEADD(MINUTE, 35, DATEADD(HOUR, 9, CAST(@D_Minus5 AS DATETIME2(0)))),
                 'COMPLETED', NULL, NULL),

                ('BK-SEED-0005', 1, @Customer1Id, @Barber3Id, @Svc6Id, N'Nhuộm thời trang phủ bóng',    350000, 90, 10,
                 @D_Minus1, DATEADD(HOUR, 8, CAST(@D_Minus1 AS DATETIME2(0))),
                 DATEADD(MINUTE, 90,  DATEADD(HOUR, 8, CAST(@D_Minus1 AS DATETIME2(0)))),
                 DATEADD(MINUTE, 100, DATEADD(HOUR, 8, CAST(@D_Minus1 AS DATETIME2(0)))),
                 'CANCELLED', N'Dự kiến nhuộm nâu hạt dẻ.', N'Khách bận việc đột xuất, hẹn đặt lại cuối tuần.');

            IF OBJECT_ID(N'dbo.SeqBookingCode', N'SO') IS NOT NULL
            BEGIN
                ALTER SEQUENCE dbo.SeqBookingCode RESTART WITH 1;
            END

            COMMIT TRAN;

            SELECT
                (SELECT COUNT(1) FROM dbo.Users WHERE IsActive = 1) AS UsersCount,
                (SELECT COUNT(1) FROM dbo.Services WHERE IsActive = 1) AS ServicesCount,
                (SELECT COUNT(1) FROM dbo.Barbers WHERE IsActive = 1) AS BarbersCount,
                (SELECT COUNT(1) FROM dbo.BarberSchedules) AS BarberSchedulesCount,
                (SELECT COUNT(1) FROM dbo.Bookings) AS BookingsCount;
            """;

        await using var reader = await cmd.ExecuteReaderAsync(cancellationToken);
        if (await reader.ReadAsync(cancellationToken))
        {
            return new DemoResetCounts(
                Users: reader.GetInt32(0),
                Services: reader.GetInt32(1),
                Barbers: reader.GetInt32(2),
                BarberSchedules: reader.GetInt32(3),
                Bookings: reader.GetInt32(4));
        }

        return new DemoResetCounts(0, 0, 0, 0, 0);
    }
}

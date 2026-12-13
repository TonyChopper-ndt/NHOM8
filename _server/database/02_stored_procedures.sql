-- ============================================================================
-- File: 02_stored_procedures.sql
-- Target: SalonBookingDB on Microsoft SQL Server 2022 Express
-- Procedures:
--   1. dbo.usp_CreateBookingAtomic (YC-014..YC-017)
--   2. dbo.usp_CreateUserSession   (YC-008..YC-010)
-- ============================================================================
USE [SalonBookingDB];
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE dbo.usp_CreateBookingAtomic
    @CustomerId       INT,
    @BarberId         INT,
    @ServiceId        INT,
    @StartTimeUtc     DATETIME2(0),
    @IdempotencyKey   VARCHAR(64)   = NULL,
    @Notes            NVARCHAR(500) = NULL,
    @NowUtc           DATETIME2(0)  = NULL, -- NULL -> dung SYSUTCDATETIME(); cho phep inject khi test bien
    @ResultCode       INT           OUTPUT,
    @ErrorCode        VARCHAR(40)   OUTPUT,
    @CreatedBookingId BIGINT        OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @EffectiveNowUtc   DATETIME2(0) = ISNULL(@NowUtc, SYSUTCDATETIME());
    DECLARE @NowLocal          DATETIME2(0) = DATEADD(HOUR, 7, @EffectiveNowUtc);
    DECLARE @StartLocal        DATETIME2(0) = DATEADD(HOUR, 7, @StartTimeUtc);
    DECLARE @BookingDateLocal  DATE         = CAST(@StartLocal AS DATE);
    DECLARE @TodayLocal        DATE         = CAST(@NowLocal AS DATE);

    -- Tinh DayOfWeek chuan 0=CN..6=T7 khong phu thuoc @@DATEFIRST (1900-01-07 la Chu Nhat)
    DECLARE @DayOfWeek TINYINT = DATEDIFF(DAY, '1900-01-07', @BookingDateLocal) % 7;

    SET @ResultCode = 500;
    SET @ErrorCode = 'INTERNAL_ERROR';
    SET @CreatedBookingId = NULL;

    -- 0. Kiem tra Idempotency truoc (fast path)
    IF @IdempotencyKey IS NOT NULL
    BEGIN
        SELECT @CreatedBookingId = BookingId
        FROM dbo.Bookings
        WHERE IdempotencyKey = @IdempotencyKey
          AND CustomerId = @CustomerId;

        IF @CreatedBookingId IS NOT NULL
        BEGIN
            SET @ResultCode = 201;
            SET @ErrorCode = 'IDEMPOTENT_REPLAY';
            RETURN;
        END
    END

    -- 1. Kiem tra cua so dat truoc: >= Now + 30 phut va <= Today + 14 ngay (UTC+7)
    IF @StartTimeUtc < DATEADD(MINUTE, 30, @EffectiveNowUtc)
       OR @BookingDateLocal > DATEADD(DAY, 14, @TodayLocal)
       OR @BookingDateLocal < @TodayLocal
    BEGIN
        SET @ResultCode = 400;
        SET @ErrorCode = 'OUT_OF_BOOKING_WINDOW';
        RETURN;
    END

    -- Kiem tra buoc 30 phut (phut = 00 hoac 30, giay = 00)
    IF (DATEPART(MINUTE, @StartLocal) NOT IN (0, 30)) OR (DATEPART(SECOND, @StartLocal) <> 0)
    BEGIN
        SET @ResultCode = 400;
        SET @ErrorCode = 'INVALID_SLOT_STEP';
        RETURN;
    END

    SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;

    BEGIN TRY
        BEGIN TRAN;

        -- 2. Kiem tra lai Idempotency ben trong transaction
        IF @IdempotencyKey IS NOT NULL
        BEGIN
            SELECT @CreatedBookingId = BookingId
            FROM dbo.Bookings WITH (UPDLOCK, HOLDLOCK)
            WHERE IdempotencyKey = @IdempotencyKey
              AND CustomerId = @CustomerId;

            IF @CreatedBookingId IS NOT NULL
            BEGIN
                COMMIT TRAN;
                SET @ResultCode = 201;
                SET @ErrorCode = 'IDEMPOTENT_REPLAY';
                RETURN;
            END
        END

        -- 3. THU TU KHOA CO DINH: (1) Barbers -> (2) Users -> (3) Services -> (4) BarberSchedules
        DECLARE @BarberActive BIT, @BranchId INT;
        SELECT @BarberActive = IsActive, @BranchId = BranchId
        FROM dbo.Barbers WITH (UPDLOCK, HOLDLOCK)
        WHERE BarberId = @BarberId;

        IF @BarberActive IS NULL OR @BarberActive = 0
        BEGIN
            ROLLBACK TRAN;
            SET @ResultCode = 400;
            SET @ErrorCode = 'BARBER_NOT_AVAILABLE';
            RETURN;
        END

        DECLARE @CustomerActive BIT;
        SELECT @CustomerActive = IsActive
        FROM dbo.Users WITH (UPDLOCK, HOLDLOCK)
        WHERE UserId = @CustomerId;

        IF @CustomerActive IS NULL OR @CustomerActive = 0
        BEGIN
            ROLLBACK TRAN;
            SET @ResultCode = 400;
            SET @ErrorCode = 'CUSTOMER_NOT_AVAILABLE';
            RETURN;
        END

        DECLARE @ServiceName NVARCHAR(120), @ServicePrice DECIMAL(12,0), @DurationMin SMALLINT, @ServiceActive BIT;
        SELECT
            @ServiceName   = Name,
            @ServicePrice  = Price,
            @DurationMin   = DurationMinutes,
            @ServiceActive = IsActive
        FROM dbo.Services WITH (HOLDLOCK)
        WHERE ServiceId = @ServiceId;

        IF @ServiceActive IS NULL OR @ServiceActive = 0
        BEGIN
            ROLLBACK TRAN;
            SET @ResultCode = 400;
            SET @ErrorCode = 'SERVICE_NOT_AVAILABLE';
            RETURN;
        END

        -- 4. Doc ca lam viec & kiem tra Start..End nam trong ca (UTC+7)
        DECLARE @ShiftStart TIME(0), @ShiftEnd TIME(0), @BufferMin TINYINT, @IsWorking BIT;
        SELECT
            @ShiftStart = StartTime,
            @ShiftEnd   = EndTime,
            @BufferMin  = BufferMinutes,
            @IsWorking  = IsWorking
        FROM dbo.BarberSchedules WITH (HOLDLOCK)
        WHERE BarberId = @BarberId AND DayOfWeek = @DayOfWeek;

        IF @IsWorking IS NULL OR @IsWorking = 0
        BEGIN
            ROLLBACK TRAN;
            SET @ResultCode = 400;
            SET @ErrorCode = 'BARBER_DAY_OFF';
            RETURN;
        END

        DECLARE @EndTimeUtc      DATETIME2(0) = DATEADD(MINUTE, @DurationMin, @StartTimeUtc);
        DECLARE @BlockedUntilUtc DATETIME2(0) = DATEADD(MINUTE, @BufferMin, @EndTimeUtc);
        DECLARE @EndLocal        DATETIME2(0) = DATEADD(HOUR, 7, @EndTimeUtc);

        IF CAST(@StartLocal AS TIME(0)) < @ShiftStart
           OR CAST(@EndLocal AS DATE) <> @BookingDateLocal
           OR CAST(@EndLocal AS TIME(0)) > @ShiftEnd
        BEGIN
            ROLLBACK TRAN;
            SET @ResultCode = 400;
            SET @ErrorCode = 'OUTSIDE_SHIFT_HOURS';
            RETURN;
        END

        -- 5a. Chong trung truc tiep gio cat voi tho -> SLOT_CONFLICT - YC-017
        IF EXISTS (
            SELECT 1
            FROM dbo.Bookings WITH (UPDLOCK, HOLDLOCK)
            WHERE BarberId = @BarberId
              AND BookingDateLocal = @BookingDateLocal
              AND Status IN ('CONFIRMED', 'CHECKED_IN', 'IN_PROGRESS')
              AND @StartTimeUtc < EndTimeUtc
              AND @EndTimeUtc > StartTimeUtc
        )
        BEGIN
            ROLLBACK TRAN;
            SET @ResultCode = 409;
            SET @ErrorCode = 'SLOT_CONFLICT';
            RETURN;
        END

        -- 5b. Chong cham khoang dem 10 phut hai dau -> BUFFER_CONFLICT - YC-017
        IF EXISTS (
            SELECT 1
            FROM dbo.Bookings WITH (UPDLOCK, HOLDLOCK)
            WHERE BarberId = @BarberId
              AND BookingDateLocal = @BookingDateLocal
              AND Status IN ('CONFIRMED', 'CHECKED_IN', 'IN_PROGRESS')
              AND @StartTimeUtc < BlockedUntilUtc
              AND @BlockedUntilUtc > StartTimeUtc
        )
        BEGIN
            ROLLBACK TRAN;
            SET @ResultCode = 409;
            SET @ErrorCode = 'BUFFER_CONFLICT';
            RETURN;
        END

        -- 6. Kiem tra toi da 3 lich CONFIRMED chua ket thuc (EndTimeUtc > SYSUTCDATETIME()) / khach hang - YC-016
        DECLARE @ActiveConfirmedCount INT;
        SELECT @ActiveConfirmedCount = COUNT(1)
        FROM dbo.Bookings WITH (UPDLOCK, HOLDLOCK)
        WHERE CustomerId = @CustomerId
          AND Status = 'CONFIRMED'
          AND (
                (@NowUtc IS NULL AND EndTimeUtc > SYSUTCDATETIME())
                OR (@NowUtc IS NOT NULL AND EndTimeUtc > @NowUtc)
              );

        IF @ActiveConfirmedCount >= 3
        BEGIN
            ROLLBACK TRAN;
            SET @ResultCode = 409;
            SET @ErrorCode = 'MAX_ACTIVE_BOOKINGS_REACHED';
            RETURN;
        END

        -- 7. Kiem tra khach hang khong tu trung gio (ke ca khac tho) - YC-016
        IF EXISTS (
            SELECT 1
            FROM dbo.Bookings WITH (UPDLOCK, HOLDLOCK)
            WHERE CustomerId = @CustomerId
              AND Status IN ('CONFIRMED', 'CHECKED_IN', 'IN_PROGRESS')
              AND @StartTimeUtc < EndTimeUtc
              AND @EndTimeUtc > StartTimeUtc
        )
        BEGIN
            ROLLBACK TRAN;
            SET @ResultCode = 409;
            SET @ErrorCode = 'CUSTOMER_TIME_CONFLICT';
            RETURN;
        END

        -- 8. Sinh BookingCode & INSERT Snapshot bat bien
        DECLARE @SeqVal BIGINT = NEXT VALUE FOR dbo.SeqBookingCode;
        DECLARE @BookingCode VARCHAR(20) = CONCAT(
            'BK-',
            CONVERT(CHAR(8), @BookingDateLocal, 112),
            '-',
            RIGHT('0000' + CAST(@SeqVal AS VARCHAR(10)), 4)
        );

        INSERT INTO dbo.Bookings (
            BookingCode, BranchId, CustomerId, BarberId, ServiceId,
            ServiceNameSnapshot, ServicePriceSnapshot, DurationMinutesSnapshot, BufferMinutesSnapshot,
            BookingDateLocal, StartTimeUtc, EndTimeUtc, BlockedUntilUtc,
            Status, IdempotencyKey, Notes, CreatedAtUtc, UpdatedAtUtc
        )
        VALUES (
            @BookingCode, @BranchId, @CustomerId, @BarberId, @ServiceId,
            @ServiceName, @ServicePrice, @DurationMin, @BufferMin,
            @BookingDateLocal, @StartTimeUtc, @EndTimeUtc, @BlockedUntilUtc,
            'CONFIRMED', @IdempotencyKey, @Notes, @EffectiveNowUtc, @EffectiveNowUtc
        );

        SET @CreatedBookingId = SCOPE_IDENTITY();

        COMMIT TRAN;
        SET @ResultCode = 201;
        SET @ErrorCode = 'CREATED';
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRAN;

        -- Bat loi trung IdempotencyKey trong truong hop race condition hiem gap
        IF ERROR_NUMBER() IN (2601, 2627) AND @IdempotencyKey IS NOT NULL
        BEGIN
            SELECT @CreatedBookingId = BookingId
            FROM dbo.Bookings
            WHERE IdempotencyKey = @IdempotencyKey AND CustomerId = @CustomerId;

            IF @CreatedBookingId IS NOT NULL
            BEGIN
                SET @ResultCode = 201;
                SET @ErrorCode = 'IDEMPOTENT_REPLAY';
                RETURN;
            END
        END;

        THROW;
    END CATCH
END
GO

-- ============================================================================
-- Stored Procedure: dbo.usp_CreateUserSession
-- Purpose: Tao phien moi va tu dong thu hoi phien cu nhat neu vuot qua 3 thiet bi
-- ============================================================================
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE dbo.usp_CreateUserSession
    @SessionId     UNIQUEIDENTIFIER,
    @UserId        INT,
    @TokenHash     CHAR(64),
    @DeviceInfo    NVARCHAR(200) = NULL,
    @ExpiresAtUtc  DATETIME2(0)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NowUtc DATETIME2(0) = SYSUTCDATETIME();
    SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;

    BEGIN TRAN;

    -- Khoa hang User de tuan tu hoa dang nhap dong thoi tren cung tai khoan
    SELECT 1 FROM dbo.Users WITH (UPDLOCK, HOLDLOCK) WHERE UserId = @UserId;

    -- Them phien moi
    INSERT INTO dbo.UserSessions (SessionId, UserId, TokenHash, DeviceInfo, IssuedAtUtc, ExpiresAtUtc, IsRevoked)
    VALUES (@SessionId, @UserId, @TokenHash, @DeviceInfo, @NowUtc, @ExpiresAtUtc, 0);

    -- Giu dung 3 phien hieu luc moi nhat; thu hoi cac phien cu hon (hang >= 4)
    ;WITH ActiveSessions AS (
        SELECT
            SessionId,
            ROW_NUMBER() OVER (ORDER BY IssuedAtUtc DESC, SessionId DESC) AS rn
        FROM dbo.UserSessions WITH (UPDLOCK, HOLDLOCK)
        WHERE UserId = @UserId
          AND IsRevoked = 0
          AND ExpiresAtUtc > @NowUtc
    )
    UPDATE us
    SET us.IsRevoked = 1,
        us.RevokedAtUtc = @NowUtc
    FROM dbo.UserSessions us
    INNER JOIN ActiveSessions a ON us.SessionId = a.SessionId
    WHERE a.rn > 3;

    COMMIT TRAN;
END
GO

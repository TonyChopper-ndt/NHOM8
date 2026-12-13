-- ============================================================================
-- File: 01_schema.sql
-- Target: Microsoft SQL Server 2022 Express (.\SQLEXPRESS)
-- Database: SalonBookingDB (6 tables + sequence + constraints + indexes)
-- Idempotent: Safe to re-run multiple times
-- ============================================================================
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
GO

IF DB_ID(N'SalonBookingDB') IS NULL
BEGIN
    CREATE DATABASE [SalonBookingDB]
    COLLATE SQL_Latin1_General_CP1_CI_AS;
    PRINT N'Da tao CSDL SalonBookingDB.';
END
ELSE
BEGIN
    PRINT N'CSDL SalonBookingDB da ton tai.';
END
GO

USE [SalonBookingDB];
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
GO

-- 1. Sequence sinh ma BookingCode an toan dong thoi
IF OBJECT_ID(N'dbo.SeqBookingCode', N'SO') IS NULL
BEGIN
    CREATE SEQUENCE dbo.SeqBookingCode
        AS BIGINT
        START WITH 1
        INCREMENT BY 1
        MINVALUE 1
        NO CYCLE
        CACHE 20;
END
GO

-- 2. Bang Users (YC-004, YC-007, YC-008, YC-009, YC-010, YC-011)
IF OBJECT_ID(N'dbo.Users', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Users (
        UserId            INT             IDENTITY(1,1) NOT NULL,
        Phone             VARCHAR(10)     NOT NULL,
        PasswordHash      NVARCHAR(100)   NOT NULL,
        FullName          NVARCHAR(60)    NOT NULL,
        Email             NVARCHAR(120)   NULL,
        Role              VARCHAR(20)     NOT NULL CONSTRAINT DF_Users_Role DEFAULT ('Customer'),
        NoShowCount       INT             NOT NULL CONSTRAINT DF_Users_NoShowCount DEFAULT (0),
        FailedLoginCount  TINYINT         NOT NULL CONSTRAINT DF_Users_FailedLoginCount DEFAULT (0),
        FirstFailedAtUtc  DATETIME2(0)    NULL,
        LockedUntilUtc    DATETIME2(0)    NULL,
        IsActive          BIT             NOT NULL CONSTRAINT DF_Users_IsActive DEFAULT (1),
        CreatedAtUtc      DATETIME2(0)    NOT NULL CONSTRAINT DF_Users_CreatedAtUtc DEFAULT (SYSUTCDATETIME()),
        UpdatedAtUtc      DATETIME2(0)    NOT NULL CONSTRAINT DF_Users_UpdatedAtUtc DEFAULT (SYSUTCDATETIME()),

        CONSTRAINT PK_Users PRIMARY KEY CLUSTERED (UserId),
        CONSTRAINT UQ_Users_Phone UNIQUE (Phone),
        CONSTRAINT CK_Users_Phone CHECK (
            LEN(Phone) = 10
            AND Phone LIKE '0[35789][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]'
        ),
        CONSTRAINT CK_Users_PasswordHash CHECK (LEN(PasswordHash) >= 60),
        CONSTRAINT CK_Users_FullName CHECK (LEN(LTRIM(RTRIM(FullName))) >= 2),
        CONSTRAINT CK_Users_Role CHECK (Role IN ('Customer', 'Barber', 'Manager')),
        CONSTRAINT CK_Users_NoShowCount CHECK (NoShowCount >= 0)
    );

    CREATE UNIQUE NONCLUSTERED INDEX UX_Users_Email
        ON dbo.Users (Email)
        WHERE Email IS NOT NULL;
END
GO

-- 3. Bang UserSessions (YC-008, YC-009, YC-010 — Toi da 3 thiet bi dong thoi)
IF OBJECT_ID(N'dbo.UserSessions', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.UserSessions (
        SessionId     UNIQUEIDENTIFIER NOT NULL CONSTRAINT DF_UserSessions_SessionId DEFAULT (NEWSEQUENTIALID()),
        UserId        INT              NOT NULL,
        TokenHash     CHAR(64)         NOT NULL,
        DeviceInfo    NVARCHAR(200)    NULL,
        IssuedAtUtc   DATETIME2(0)     NOT NULL CONSTRAINT DF_UserSessions_IssuedAtUtc DEFAULT (SYSUTCDATETIME()),
        ExpiresAtUtc  DATETIME2(0)     NOT NULL,
        IsRevoked     BIT              NOT NULL CONSTRAINT DF_UserSessions_IsRevoked DEFAULT (0),
        RevokedAtUtc  DATETIME2(0)     NULL,

        CONSTRAINT PK_UserSessions PRIMARY KEY CLUSTERED (SessionId),
        CONSTRAINT FK_UserSessions_Users FOREIGN KEY (UserId)
            REFERENCES dbo.Users (UserId) ON DELETE CASCADE,
        CONSTRAINT UQ_UserSessions_TokenHash UNIQUE (TokenHash),
        CONSTRAINT CK_UserSessions_Expiry CHECK (ExpiresAtUtc > IssuedAtUtc),
        CONSTRAINT CK_UserSessions_RevokedConsistency CHECK (
            (IsRevoked = 0 AND RevokedAtUtc IS NULL)
            OR (IsRevoked = 1 AND RevokedAtUtc IS NOT NULL)
        )
    );

    CREATE NONCLUSTERED INDEX IX_UserSessions_User_Active
        ON dbo.UserSessions (UserId, IsRevoked, ExpiresAtUtc)
        INCLUDE (IssuedAtUtc);
END
GO

-- 4. Bang Services (YC-002, YC-004, YC-007, YC-012, YC-030)
IF OBJECT_ID(N'dbo.Services', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Services (
        ServiceId        INT            IDENTITY(1,1) NOT NULL,
        BranchId         INT            NOT NULL CONSTRAINT DF_Services_BranchId DEFAULT (1),
        Name             NVARCHAR(120)  NOT NULL,
        Category         NVARCHAR(20)   NOT NULL CONSTRAINT DF_Services_Category DEFAULT (N'Chung'),
        Price            DECIMAL(12,0)  NOT NULL,
        DurationMinutes  SMALLINT       NOT NULL,
        Description      NVARCHAR(400)  NULL,
        ImageUrl         NVARCHAR(260)  NULL,
        DisplayOrder     SMALLINT       NOT NULL CONSTRAINT DF_Services_DisplayOrder DEFAULT (0),
        IsActive         BIT            NOT NULL CONSTRAINT DF_Services_IsActive DEFAULT (1),
        CreatedAtUtc     DATETIME2(0)   NOT NULL CONSTRAINT DF_Services_CreatedAtUtc DEFAULT (SYSUTCDATETIME()),
        UpdatedAtUtc     DATETIME2(0)   NOT NULL CONSTRAINT DF_Services_UpdatedAtUtc DEFAULT (SYSUTCDATETIME()),

        CONSTRAINT PK_Services PRIMARY KEY CLUSTERED (ServiceId),
        CONSTRAINT UQ_Services_Branch_Name UNIQUE (BranchId, Name),
        CONSTRAINT CK_Services_BranchId CHECK (BranchId >= 1),
        CONSTRAINT CK_Services_Category CHECK (Category IN (N'Nam', N'Nữ', N'Chung')),
        CONSTRAINT CK_Services_Price CHECK (Price > 0),
        CONSTRAINT CK_Services_Duration CHECK (DurationMinutes BETWEEN 10 AND 240),
        CONSTRAINT CK_Services_DisplayOrder CHECK (DisplayOrder >= 0)
    );

    CREATE NONCLUSTERED INDEX IX_Services_Active_Order
        ON dbo.Services (IsActive, DisplayOrder, ServiceId);
END
GO

-- 5. Bang Barbers (YC-004, YC-007, YC-013, YC-030)
IF OBJECT_ID(N'dbo.Barbers', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Barbers (
        BarberId         INT            IDENTITY(1,1) NOT NULL,
        BranchId         INT            NOT NULL CONSTRAINT DF_Barbers_BranchId DEFAULT (1),
        UserId           INT            NULL,
        FullName         NVARCHAR(60)   NOT NULL,
        Level            NVARCHAR(30)   NOT NULL CONSTRAINT DF_Barbers_Level DEFAULT (N'Thợ chính'),
        Specialty        NVARCHAR(150)  NOT NULL,
        ExperienceYears  TINYINT        NOT NULL CONSTRAINT DF_Barbers_ExperienceYears DEFAULT (1),
        Rating           DECIMAL(2,1)   NOT NULL CONSTRAINT DF_Barbers_Rating DEFAULT (5.0),
        AvatarUrl        NVARCHAR(260)  NULL,
        IsActive         BIT            NOT NULL CONSTRAINT DF_Barbers_IsActive DEFAULT (1),
        CreatedAtUtc     DATETIME2(0)   NOT NULL CONSTRAINT DF_Barbers_CreatedAtUtc DEFAULT (SYSUTCDATETIME()),
        UpdatedAtUtc     DATETIME2(0)   NOT NULL CONSTRAINT DF_Barbers_UpdatedAtUtc DEFAULT (SYSUTCDATETIME()),

        CONSTRAINT PK_Barbers PRIMARY KEY CLUSTERED (BarberId),
        CONSTRAINT FK_Barbers_Users FOREIGN KEY (UserId)
            REFERENCES dbo.Users (UserId) ON DELETE NO ACTION,
        CONSTRAINT CK_Barbers_BranchId CHECK (BranchId >= 1),
        CONSTRAINT CK_Barbers_FullName CHECK (LEN(LTRIM(RTRIM(FullName))) >= 2),
        CONSTRAINT CK_Barbers_Level CHECK (Level IN (N'Thợ chính', N'Chuyên gia', N'Master')),
        CONSTRAINT CK_Barbers_Experience CHECK (ExperienceYears BETWEEN 0 AND 50),
        CONSTRAINT CK_Barbers_Rating CHECK (Rating BETWEEN 1.0 AND 5.0)
    );

    CREATE UNIQUE NONCLUSTERED INDEX UX_Barbers_UserId
        ON dbo.Barbers (UserId)
        WHERE UserId IS NOT NULL;

    CREATE NONCLUSTERED INDEX IX_Barbers_Active
        ON dbo.Barbers (IsActive, BarberId);
END
GO

-- 6. Bang BarberSchedules (YC-007, YC-014, YC-017, YC-030)
IF OBJECT_ID(N'dbo.BarberSchedules', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.BarberSchedules (
        ScheduleId     INT           IDENTITY(1,1) NOT NULL,
        BarberId       INT           NOT NULL,
        DayOfWeek      TINYINT       NOT NULL,
        StartTime      TIME(0)       NOT NULL CONSTRAINT DF_BarberSchedules_StartTime DEFAULT ('08:30:00'),
        EndTime        TIME(0)       NOT NULL CONSTRAINT DF_BarberSchedules_EndTime DEFAULT ('20:30:00'),
        BufferMinutes  TINYINT       NOT NULL CONSTRAINT DF_BarberSchedules_BufferMinutes DEFAULT (10),
        IsWorking      BIT           NOT NULL CONSTRAINT DF_BarberSchedules_IsWorking DEFAULT (1),
        UpdatedAtUtc   DATETIME2(0)  NOT NULL CONSTRAINT DF_BarberSchedules_UpdatedAtUtc DEFAULT (SYSUTCDATETIME()),

        CONSTRAINT PK_BarberSchedules PRIMARY KEY CLUSTERED (ScheduleId),
        CONSTRAINT FK_BarberSchedules_Barbers FOREIGN KEY (BarberId)
            REFERENCES dbo.Barbers (BarberId) ON DELETE NO ACTION,
        CONSTRAINT UQ_BarberSchedules_Barber_Day UNIQUE (BarberId, DayOfWeek),
        CONSTRAINT CK_BarberSchedules_DayOfWeek CHECK (DayOfWeek BETWEEN 0 AND 6),
        CONSTRAINT CK_BarberSchedules_TimeRange CHECK (EndTime > StartTime),
        CONSTRAINT CK_BarberSchedules_Buffer CHECK (BufferMinutes BETWEEN 0 AND 60)
    );
END
GO

-- 7. Bang Bookings (YC-002, YC-004, YC-007, YC-015..YC-018, YC-030)
IF OBJECT_ID(N'dbo.Bookings', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Bookings (
        BookingId                BIGINT         IDENTITY(1,1) NOT NULL,
        BookingCode              VARCHAR(20)    NOT NULL,
        BranchId                 INT            NOT NULL CONSTRAINT DF_Bookings_BranchId DEFAULT (1),
        CustomerId               INT            NOT NULL,
        BarberId                 INT            NOT NULL,
        ServiceId                INT            NULL,
        ServiceNameSnapshot      NVARCHAR(120)  NOT NULL,
        ServicePriceSnapshot     DECIMAL(12,0)  NOT NULL,
        DurationMinutesSnapshot  SMALLINT       NOT NULL,
        BufferMinutesSnapshot    TINYINT        NOT NULL CONSTRAINT DF_Bookings_BufferSnapshot DEFAULT (10),
        BookingDateLocal         DATE           NOT NULL,
        StartTimeUtc             DATETIME2(0)   NOT NULL,
        EndTimeUtc               DATETIME2(0)   NOT NULL,
        BlockedUntilUtc          DATETIME2(0)   NOT NULL,
        Status                   VARCHAR(20)    NOT NULL CONSTRAINT DF_Bookings_Status DEFAULT ('CONFIRMED'),
        IdempotencyKey           VARCHAR(64)    NULL,
        Notes                    NVARCHAR(500)  NULL,
        CancelReason             NVARCHAR(300)  NULL,
        CreatedAtUtc             DATETIME2(0)   NOT NULL CONSTRAINT DF_Bookings_CreatedAtUtc DEFAULT (SYSUTCDATETIME()),
        UpdatedAtUtc             DATETIME2(0)   NOT NULL CONSTRAINT DF_Bookings_UpdatedAtUtc DEFAULT (SYSUTCDATETIME()),

        CONSTRAINT PK_Bookings PRIMARY KEY CLUSTERED (BookingId),
        CONSTRAINT UQ_Bookings_BookingCode UNIQUE (BookingCode),
        CONSTRAINT FK_Bookings_Customer FOREIGN KEY (CustomerId)
            REFERENCES dbo.Users (UserId) ON DELETE NO ACTION,
        CONSTRAINT FK_Bookings_Barber FOREIGN KEY (BarberId)
            REFERENCES dbo.Barbers (BarberId) ON DELETE NO ACTION,
        CONSTRAINT FK_Bookings_Service FOREIGN KEY (ServiceId)
            REFERENCES dbo.Services (ServiceId) ON DELETE NO ACTION,
        CONSTRAINT CK_Bookings_BranchId CHECK (BranchId >= 1),
        CONSTRAINT CK_Bookings_PriceSnapshot CHECK (ServicePriceSnapshot >= 0),
        CONSTRAINT CK_Bookings_DurationSnapshot CHECK (DurationMinutesSnapshot > 0),
        CONSTRAINT CK_Bookings_BufferSnapshot CHECK (BufferMinutesSnapshot BETWEEN 0 AND 60),
        CONSTRAINT CK_Bookings_TimeOrder CHECK (EndTimeUtc > StartTimeUtc AND BlockedUntilUtc >= EndTimeUtc),
        CONSTRAINT CK_Bookings_Status CHECK (
            Status IN ('CONFIRMED', 'CHECKED_IN', 'IN_PROGRESS', 'COMPLETED', 'CANCELLED', 'NO_SHOW')
        )
    );

    -- Index 1: Toi uu tinh slot trong & khoa pham vi chong trung theo tho + ngay
    CREATE NONCLUSTERED INDEX IX_Bookings_Barber_Date_Active
        ON dbo.Bookings (BarberId, BookingDateLocal, StartTimeUtc, BlockedUntilUtc)
        INCLUDE (Status, EndTimeUtc)
        WHERE Status IN ('CONFIRMED', 'CHECKED_IN', 'IN_PROGRESS');

    -- Index 2: Covering index cho Lich su dat lich (moi nhat len dau, YC-018)
    CREATE NONCLUSTERED INDEX IX_Bookings_Customer_Created
        ON dbo.Bookings (CustomerId, CreatedAtUtc DESC)
        INCLUDE (BookingCode, BarberId, ServiceNameSnapshot, ServicePriceSnapshot,
                 DurationMinutesSnapshot, StartTimeUtc, EndTimeUtc, Status);

    -- Index 3: Dem toi da 3 lich CONFIRMED & kiem tra khach tu trung gio (YC-016)
    CREATE NONCLUSTERED INDEX IX_Bookings_Customer_Active
        ON dbo.Bookings (CustomerId, Status, StartTimeUtc, EndTimeUtc)
        WHERE Status IN ('CONFIRMED', 'CHECKED_IN', 'IN_PROGRESS');

    -- Index 4: Chong gui trung request (Idempotency)
    CREATE UNIQUE NONCLUSTERED INDEX UX_Bookings_IdempotencyKey
        ON dbo.Bookings (IdempotencyKey)
        WHERE IdempotencyKey IS NOT NULL;
END
GO

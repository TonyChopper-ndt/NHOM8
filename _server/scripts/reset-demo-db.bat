@echo off
chcp 65001 >nul
setlocal EnableExtensions

title RESET DU LIEU DEMO - SALONBOOKINGDB
set "SCRIPT_DIR=%~dp0"
set "ROOT_DIR=%SCRIPT_DIR%..\"
set "SQL_SERVER=.\SQLEXPRESS"
set "DB_NAME=SalonBookingDB"
set "SEED_FILE=%ROOT_DIR%database\03_seed_data.sql"

echo ========================================================================
echo   RESET DU LIEU DEMO - %DB_NAME% (DUA VE SACH BAN DAU)
echo ========================================================================
echo.
echo Thao tac nay se:
echo   - Xoa cac lich hen / phien dang nhap / tai khoan thu nghiem phat sinh
echo   - Nap lai toan bo du lieu mau tu: database\03_seed_data.sql
echo     (2 tai khoan mau, 10 dich vu, 5 tho, 35 ca lam viec, 5 lich BK-SEED-0001..0005)
echo.

choice /C YN /N /M "Ban co chac chan muon reset CSDL demo khong? [Y/N]: "
if errorlevel 2 (
    echo.
    echo [HUY] Da huy thao tac. Du lieu khong thay doi.
    echo.
    pause
    exit /b 0
)

echo.
echo [1/3] Kiem tra dich vu SQL Server (MSSQL$SQLEXPRESS)...
sc query "MSSQL$SQLEXPRESS" | findstr /I "RUNNING" >nul 2>&1
if errorlevel 1 (
    echo [LOI] Dich vu MSSQL$SQLEXPRESS chua chay. Hay khoi dong SQL Server truoc.
    echo.
    pause
    exit /b 1
)

if not exist "%SEED_FILE%" (
    echo [LOI] Khong tim thay file seed: "%SEED_FILE%"
    echo.
    pause
    exit /b 1
)

echo [2/3] Dang don sach du lieu thu nghiem cu...
sqlcmd -S "%SQL_SERVER%" -E -b -d "%DB_NAME%" -Q "SET NOCOUNT ON; BEGIN TRAN; DELETE FROM dbo.Bookings; DELETE FROM dbo.UserSessions; DELETE FROM dbo.Users WHERE Phone NOT IN ('0912345678', '0901000002') AND UserId NOT IN (SELECT UserId FROM dbo.Barbers WHERE UserId IS NOT NULL); COMMIT TRAN;"
if errorlevel 1 (
    echo [LOI] Khong don duoc du lieu trong %DB_NAME%. Kiem tra CSDL da ton tai chua.
    echo.
    pause
    exit /b 1
)

echo [3/3] Dang chay lai 03_seed_data.sql...
sqlcmd -S "%SQL_SERVER%" -E -b -f 65001 -i "%SEED_FILE%"
if errorlevel 1 (
    echo [LOI] Chay 03_seed_data.sql that bai!
    echo.
    pause
    exit /b 1
)

echo.
echo ========================================================================
echo   [OK] DA DUA CSDL DEMO VE TRANG THAI SACH BAN DAU THANH CONG!
echo   - Tai khoan chinh: 0912345678 / Salon@2026 (Nguyen Hoang Nam)
echo   - Tai khoan phu  : 0901000002 / Salon@2026 (Tran Thi Binh)
echo ========================================================================
echo.
pause
exit /b 0

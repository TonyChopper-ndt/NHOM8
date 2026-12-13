$ErrorActionPreference = "SilentlyContinue"
$serverRoot = $PSScriptRoot
$apiExe = Join-Path $serverRoot "api_exe\HairSalonApi.exe"
$apiExeDir = Join-Path $serverRoot "api_exe"
$apiSrcDir = Join-Path $serverRoot "backend_api\src\HairSalonApi"

function Test-ApiUp {
    try {
        $r = Invoke-WebRequest -Uri "http://127.0.0.1:5000/api/v1/health" -TimeoutSec 2 -UseBasicParsing
        return ($r.StatusCode -eq 200)
    } catch {
        return $false
    }
}

if (-not (Test-ApiUp)) {
    $env:ASPNETCORE_ENVIRONMENT = "Development"
    $env:ConnectionStrings__DefaultConnection = "Server=.\SQLEXPRESS;Database=SalonBookingDB;Integrated Security=True;TrustServerCertificate=True;"
    if (Test-Path $apiExe) {
        Start-Process -FilePath $apiExe -WorkingDirectory $apiExeDir -ArgumentList "--urls http://127.0.0.1:5000" -WindowStyle Hidden
    } elseif (Test-Path $apiSrcDir) {
        Start-Process -FilePath "dotnet" -ArgumentList "run --project `"$apiSrcDir`" --urls http://127.0.0.1:5000" -WindowStyle Hidden
    }
    for ($i = 0; $i -lt 15; $i++) {
        Start-Sleep -Seconds 1
        if (Test-ApiUp) { break }
    }
}

$adb = (Get-Command adb -ErrorAction SilentlyContinue).Source
if (-not $adb) {
    foreach ($p in @("D:\Android\Sdk\platform-tools\adb.exe", "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe")) {
        if (Test-Path $p) { $adb = $p; break }
    }
}
if ($adb) {
    & $adb reverse tcp:5000 tcp:5000 2>$null | Out-Null
}
exit 0

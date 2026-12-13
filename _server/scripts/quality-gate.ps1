$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot

Write-Host "=== [1/4] Kiem tra bao mat tinh (khong lo bi mat / 0 byte anh AI) ==="
$mobileLib = Join-Path $root "mobile_app\lib"
if (Test-Path $mobileLib) {
    $leaks = Select-String -Path (Get-ChildItem $mobileLib -Recurse -Filter "*.dart").FullName -Pattern "SQLEXPRESS|JWT_SECRET|DEMO_RESET_PIN|Integrated Security" -ErrorAction SilentlyContinue
    if ($leaks) {
        $leaks | Format-Table Filename, LineNumber, Line
        throw "Phat hien chuoi nhay cam trong mobile_app/lib!"
    }
    $aiDir = Join-Path $mobileLib "services\ai"
    if (Test-Path $aiDir) {
        $aiFiles = Get-ChildItem $aiDir -Recurse -Filter "*.dart" -ErrorAction SilentlyContinue
        if ($aiFiles) {
            $netLeaks = Select-String -Path $aiFiles.FullName -Pattern "package:dio|package:http|dart:io.*HttpClient" -ErrorAction SilentlyContinue
            if ($netLeaks) {
                $netLeaks | Format-Table Filename, LineNumber, Line
                throw "Vi pham 0-byte AI on-device: lib/services/ai khong duoc import HTTP client!"
            }
        }
    }
}

Write-Host "=== [2/4] Flutter analyze & test ==="
Push-Location (Join-Path $root "mobile_app")
try {
    flutter analyze
    if ($LASTEXITCODE -ne 0) { throw "flutter analyze failed" }
    flutter test
    if ($LASTEXITCODE -ne 0) { throw "flutter test failed" }
} finally {
    Pop-Location
}

Write-Host "=== [3/4] Backend .NET build & kiem lo hong thu vien ==="
Push-Location (Join-Path $root "backend_api")
try {
    dotnet build HairSalonApi.sln --no-restore
    if ($LASTEXITCODE -ne 0) { throw "dotnet build failed" }
    dotnet list src\HairSalonApi\HairSalonApi.csproj package --vulnerable --include-transitive | Select-String -Pattern "has the following vulnerable packages|Critical|High" | ForEach-Object {
        Write-Warning $_
    }
} finally {
    Pop-Location
}

Write-Host "=== [4/4] Kiem tra ton tai 2 model AI .tflite ==="
foreach ($f in @("hair_segmenter.tflite", "yolo_hairstyle_fp16.tflite", "yolo_labels_vi.json")) {
    $p = Join-Path $root "mobile_app\assets\models\$f"
    if (-not (Test-Path $p)) { throw "Thieu asset AI: $p" }
}

Write-Host "QUALITY GATE PASSED!"

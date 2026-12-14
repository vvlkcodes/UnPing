$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

Write-Host "`n[1/4] Resolving Flutter packages..." -ForegroundColor Cyan
flutter pub get
if ($LASTEXITCODE -ne 0) { throw "flutter pub get failed." }

Write-Host "`n[2/4] Running widget and classifier tests..." -ForegroundColor Cyan
flutter test
if ($LASTEXITCODE -ne 0) { throw "flutter test failed." }

Write-Host "`n[3/4] Building release APK..." -ForegroundColor Cyan
flutter build apk --release
if ($LASTEXITCODE -ne 0) { throw "Release APK build failed." }

$apk = Join-Path $PSScriptRoot "build\app\outputs\flutter-apk\app-release.apk"
if (-not (Test-Path $apk)) { throw "APK not found at $apk" }

$adb = Join-Path $env:LOCALAPPDATA "Android\Sdk\platform-tools\adb.exe"
if (Test-Path $adb) {
    Write-Host "`n[4/4] Installing release APK on connected device..." -ForegroundColor Cyan
    & $adb devices -l
    & $adb install -r $apk
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "APK built successfully, but automatic installation failed. Copy this APK to your phone: $apk"
    } else {
        Write-Host "`nUnping release build installed. Open Unping on your phone." -ForegroundColor Green
    }
} else {
    Write-Host "`nADB not found. APK built successfully at: $apk" -ForegroundColor Yellow
}

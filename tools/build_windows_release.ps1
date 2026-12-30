# Сборка Windows-версии и установщика «Пивной деревни».
# Требуются Godot 4.8 с установленными export templates и Inno Setup 6.2+.
# Запуск из корня проекта:
#   pwsh -File tools/build_windows_release.ps1
# Переменные GODOT_CONSOLE и ISCC можно задать явно.

param(
    [string]$GodotConsole = $env:GODOT_CONSOLE,
    [string]$Iscc = $env:ISCC,
    [switch]$SkipExport
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$version = (Get-Content -LiteralPath (Join-Path $root "VERSION") -Raw).Trim()

if (-not $GodotConsole) {
    $candidates = @(
        (Join-Path $env:USERPROFILE "Downloads\Godot_v4.8-stable_win64_console.exe"),
        (Join-Path $env:USERPROFILE "Downloads\Godot_v4.8-stable_win64.exe")
    )
    $GodotConsole = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
}
if (-not $GodotConsole -or -not (Test-Path -LiteralPath $GodotConsole)) {
    throw "Не найден Godot 4.8. Задайте путь через `$env:GODOT_CONSOLE."
}

if (-not $SkipExport) {
    New-Item -ItemType Directory -Force -Path (Join-Path $root "build\windows") | Out-Null
    & $GodotConsole --headless --path $root --import --quit
    if ($LASTEXITCODE -ne 0) { throw "Импорт проекта Godot завершился с ошибкой: $LASTEXITCODE" }
    & $GodotConsole --headless --path $root --export-release "Windows Desktop" (Join-Path $root "build\windows\PivnayaDerevnya.exe")
    if ($LASTEXITCODE -ne 0) { throw "Экспорт Godot завершился с ошибкой: $LASTEXITCODE" }
}

$game = Join-Path $root "build\windows\PivnayaDerevnya.exe"
if (-not (Test-Path -LiteralPath $game)) {
    throw "Нет собранной игры: $game"
}

if (-not $Iscc) {
    $candidates = @(
        (Join-Path $root "build_tools\inno_setup\app\ISCC.exe"),
        (Join-Path $root "build_tools\inno_setup\ISCC.exe"),
        (Join-Path $env:LOCALAPPDATA "Programs\Inno Setup 6\ISCC.exe"),
        (Join-Path $env:LOCALAPPDATA "Programs\Inno Setup 7\ISCC.exe"),
        (Join-Path ${env:ProgramFiles(x86)} "Inno Setup 6\ISCC.exe"),
        (Join-Path $env:ProgramFiles "Inno Setup 6\ISCC.exe")
    )
    $Iscc = $candidates | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
}
if (-not $Iscc -or -not (Test-Path -LiteralPath $Iscc)) {
    throw "Не найден ISCC.exe. Установите Inno Setup 6.7+ или задайте `$env:ISCC."
}

& $Iscc (Join-Path $root "installer\PivnayaDerevnya.iss")
if ($LASTEXITCODE -ne 0) { throw "Inno Setup завершился с ошибкой: $LASTEXITCODE" }

$installer = Join-Path $root "dist\PivnayaDerevnya_Setup_v$version.exe"
if (-not (Test-Path -LiteralPath $installer)) {
    throw "Установщик не создан: $installer"
}

Write-Host ""
Write-Host "Готово. Версия $version"
foreach ($file in @($game, $installer)) {
    $item = Get-Item -LiteralPath $file
    $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $file).Hash
    Write-Host ("{0}  {1:N1} МБ  SHA256 {2}" -f $item.FullName, ($item.Length / 1MB), $hash)
}

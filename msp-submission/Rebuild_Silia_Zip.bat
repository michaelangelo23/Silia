@echo off
setlocal EnableExtensions

set "SUB_DIR=%~dp0"
set "OUT_ZIP=%SUB_DIR%Silia.zip"

echo ====================================================================
echo Group Silia - CpE 3104 MSP Final Submission Packager
echo ====================================================================
echo Folder: %SUB_DIR%
echo.

set "MISSING=0"
for %%F in (MSP.PDF source.ZIP codelisting.PDF) do (
    if not exist "%SUB_DIR%%%F" (
        echo [FAIL] Missing required file: %%F
        set "MISSING=1"
    )
)

if "%MISSING%"=="1" (
    echo.
    echo [ERROR] Cannot build Silia.zip until all 3 required files are present.
    echo Required files: MSP.PDF, source.ZIP, codelisting.PDF
    goto :fail
)

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
    "$ErrorActionPreference = 'Stop';" ^
    "Add-Type -AssemblyName System.IO.Compression;" ^
    "Add-Type -AssemblyName System.IO.Compression.FileSystem;" ^
    "$dir = '%SUB_DIR%';" ^
    "$zipPath = '%OUT_ZIP%';" ^
    "$files = @('MSP.PDF', 'source.ZIP', 'codelisting.PDF');" ^
    "if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force };" ^
    "$archive = [System.IO.Compression.ZipFile]::Open($zipPath, [System.IO.Compression.ZipArchiveMode]::Create);" ^
    "try {" ^
    "  foreach ($name in $files) {" ^
    "    $full = Join-Path $dir $name;" ^
    "    [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $full, $name, [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null;" ^
    "  }" ^
    "} finally { $archive.Dispose() };" ^
    "$check = [System.IO.Compression.ZipFile]::OpenRead($zipPath);" ^
    "try {" ^
    "  if ($check.Entries.Count -ne 3) { throw ('Expected 3 entries, got ' + $check.Entries.Count) };" ^
    "  Write-Host 'Verified Silia.zip contents:';" ^
    "  $buf = New-Object byte[] 65536;" ^
    "  foreach ($e in $check.Entries) {" ^
    "    $s = $e.Open();" ^
    "    $readTotal = [int64]0;" ^
    "    try { while (($n = $s.Read($buf, 0, $buf.Length)) -gt 0) { $readTotal += $n } } finally { $s.Dispose() };" ^
    "    if ($readTotal -ne $e.Length) { throw ('Integrity mismatch on ' + $e.FullName) };" ^
    "    Write-Host ('  [PASS] {0,-18} {1,10:N0} B  (compressed: {2,10:N0} B)' -f $e.FullName, $e.Length, $e.CompressedLength);" ^
    "  }" ^
    "} finally { $check.Dispose() };" ^
    "$zinfo = Get-Item -LiteralPath $zipPath;" ^
    "Write-Host '';" ^
    "Write-Host ('[PASS] Built Silia.zip successfully: {0:N0} bytes' -f $zinfo.Length);"

if errorlevel 1 (
    echo [FAIL] Failed to build or verify Silia.zip.
    goto :fail
)

echo.
echo Ready for Canvas upload: %OUT_ZIP%
echo %cmdcmdline% | findstr /i /c:"cmd /c \"\"" >nul && pause
exit /b 0

:fail
echo %cmdcmdline% | findstr /i /c:"cmd /c \"\"" >nul && pause
exit /b 1

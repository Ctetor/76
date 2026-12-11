@echo off
setlocal EnableExtensions EnableDelayedExpansion

for /f %%E in ('echo prompt $E^| cmd') do set "ESC=%%E"
set "C_RESET=%ESC%[0m"
set "C_STEP=%ESC%[96m"
set "C_OK=%ESC%[92m"
set "C_WARN=%ESC%[93m"
set "C_ERR=%ESC%[91m"
set "C_INFO=%ESC%[97m"

set "SCRIPT_DIR=%~dp0"
set "HOSTS_FILE=%SystemRoot%\System32\drivers\etc\hosts"
set "SERVER_SCRIPT=%SCRIPT_DIR%server\mock_keyauth_server.py"
set "GENERATOR_SCRIPT=%SCRIPT_DIR%service_name_generator.py"
set "POWERSHELL_EXE=powershell"
set "EXIT_CODE=0"

call :print_step "[1/6] Checking administrator rights..."
net session >nul 2>&1
if not "%errorlevel%"=="0" (
    call :print_error "This script must be run as Administrator."
    call :print_warn "Right-click the .bat file and choose \"Run as administrator\"."
    set "EXIT_CODE=1"
    goto :finish
)

call :print_step "[2/6] Updating hosts file..."
call :ensure_host "127.0.0.1     keyauth.win"
if errorlevel 1 (
    set "EXIT_CODE=1"
    goto :finish
)
call :ensure_host "127.0.0.1     2tacy.xyz"
if errorlevel 1 (
    set "EXIT_CODE=1"
    goto :finish
)

call :print_step "[3/6] Checking Python..."
where python >nul 2>&1
if not "%errorlevel%"=="0" (
    call :print_error "Python is not installed or not available in PATH."
    set "EXIT_CODE=1"
    goto :finish
)

if not exist "%GENERATOR_SCRIPT%" (
    call :print_error "Service name generator not found:"
    call :print_info "%GENERATOR_SCRIPT%"
    set "EXIT_CODE=1"
    goto :finish
)

if not exist "%SERVER_SCRIPT%" (
    call :print_error "Server script not found:"
    call :print_info "%SERVER_SCRIPT%"
    set "EXIT_CODE=1"
    goto :finish
)

call :print_step "[4/6] Resolving dynamic Config path..."
set "CONFIG_PATH="
for /f "usebackq delims=" %%I in (`python "%GENERATOR_SCRIPT%" --path-only`) do (
    set "CONFIG_PATH=%%I"
)

if not defined CONFIG_PATH (
    call :print_error "Failed to resolve Config path from:"
    call :print_info "%GENERATOR_SCRIPT%"
    set "EXIT_CODE=1"
    goto :finish
)

call :print_ok "Config path: !CONFIG_PATH!"

call :print_step "[5/6] Creating registry seed and values..."
%POWERSHELL_EXE% -NoProfile -ExecutionPolicy Bypass -Command ^
    "$config = '%CONFIG_PATH%';" ^
    "$config = $config -replace '^Computer\\', 'Registry::';" ^
    "$base = Split-Path -Parent $config;" ^
    "$seed = (Get-Random -Minimum 1 -Maximum 10).ToString() + (-join ((1..14) | ForEach-Object { Get-Random -Minimum 0 -Maximum 10 }));" ^
    "New-Item -Path $base -Force | Out-Null;" ^
    "New-Item -Path $config -Force | Out-Null;" ^
    "New-ItemProperty -Path $config -Name '0' -PropertyType String -Value $seed -Force | Out-Null;" ^
    "Write-Host ('Seed written to ' + $config + ': ' + $seed)"

if not "%errorlevel%"=="0" (
    call :print_error "Failed to create registry values."
    set "EXIT_CODE=!errorlevel!"
    goto :finish
)

call :print_step "[6/6] Starting mock KeyAuth server..."
python "%SERVER_SCRIPT%"
set "EXIT_CODE=%errorlevel%"
goto :finish

:ensure_host
set "HOST_ENTRY=%~1"
%POWERSHELL_EXE% -NoProfile -ExecutionPolicy Bypass -Command ^
    "$hostsFile = '%HOSTS_FILE%';" ^
    "$hostsDir = Split-Path -Parent $hostsFile;" ^
    "$entry = '%HOST_ENTRY%';" ^
    "if (-not (Test-Path -LiteralPath $hostsDir)) { New-Item -ItemType Directory -Path $hostsDir -Force | Out-Null }" ^
    "if (-not (Test-Path -LiteralPath $hostsFile)) { New-Item -ItemType File -Path $hostsFile -Force | Out-Null }" ^
    "$escaped = [regex]::Escape($entry);" ^
    "$exists = Select-String -LiteralPath $hostsFile -Pattern ('^\s*' + $escaped + '\s*$') -Quiet;" ^
    "if ($exists) { Write-Host ('Hosts entry already exists: ' + $entry); exit 0 }" ^
    "Add-Content -LiteralPath $hostsFile -Value $entry;" ^
    "Write-Host ('Added hosts entry: ' + $entry)"
if not "%errorlevel%"=="0" (
    call :print_error "Failed to update hosts file."
    exit /b 1
)
exit /b 0

:finish
echo.
if "%EXIT_CODE%"=="0" (
    call :print_ok "Completed."
) else (
    call :print_error "Finished with error code %EXIT_CODE%."
)
pause
exit /b %EXIT_CODE%

:print_step
echo %C_STEP%%~1%C_RESET%
exit /b 0

:print_ok
echo %C_OK%%~1%C_RESET%
exit /b 0

:print_warn
echo %C_WARN%%~1%C_RESET%
exit /b 0

:print_error
echo %C_ERR%%~1%C_RESET%
exit /b 0

:print_info
echo %C_INFO%%~1%C_RESET%
exit /b 0

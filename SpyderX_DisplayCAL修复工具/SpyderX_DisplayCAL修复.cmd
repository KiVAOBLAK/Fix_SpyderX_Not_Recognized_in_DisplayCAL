@echo off
setlocal EnableExtensions EnableDelayedExpansion
title SpyderX / DisplayCAL Argyll USB Driver Installer

set "SCRIPT_DIR=%~dp0"
if "%SCRIPT_DIR:~-1%"=="\" set "SCRIPT_DIR=%SCRIPT_DIR:~0,-1%"
set "SCRIPT_FOLDER="
set "ARG0=%~f0"
set "ARGS_RAW=%*"

powershell -NoProfile -NonInteractive -Command "if (([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { exit 0 } else { exit 1 }"
if errorlevel 1 (
    echo Requesting administrator privileges...
    set "ELEV_FILE=!ARG0!"
    set "ELEV_DIR=%CD%"
    set "ELEV_ARGS="!ARG0!" !ARGS_RAW!"
    powershell -NoProfile -NonInteractive -Command "$wd = if (Test-Path -LiteralPath $env:ELEV_DIR) { $env:ELEV_DIR } else { $env:windir }; Start-Process -FilePath $env:ELEV_FILE -ArgumentList $env:ELEV_ARGS -WorkingDirectory $wd -Verb RunAs -ErrorAction Stop"
    if errorlevel 1 (
        echo.
        echo [ERROR] Could not elevate; UAC denied or unavailable.
        echo         Right-click this .cmd and choose "Run as administrator".
        pause
        exit /b 1
    )
    exit /b 0
)

set "INSTALLER_PATH="
set "TMP_DIR=%TEMP%"
for /f "usebackq delims=" %%T in (`powershell -NoProfile -NonInteractive -Command "$p=$env:TEMP; if ($p -and [System.Text.Encoding]::ASCII.GetString([System.Text.Encoding]::ASCII.GetBytes($p)) -ceq $p) { $p } else { $env:SystemRoot + '\Temp' }"`) do set "TMP_DIR=%%T"
if not defined TMP_DIR set "TMP_DIR=%SystemRoot%\Temp"
if not exist "!TMP_DIR!\" md "!TMP_DIR!" 2>nul
set "TMP_TAG=%RANDOM%"
set "ENUM_FILE=!TMP_DIR!\SpyderX_pnputil_enum_!TMP_TAG!.txt"
set "DRIVERS_FILE=!TMP_DIR!\SpyderX_pnputil_drivers_!TMP_TAG!.txt"
set "INSTALLER_STATE_FILE=!TMP_DIR!\SpyderX_installer_state_!TMP_TAG!.txt"
set "STORE_FILE=!TMP_DIR!\SpyderX_argyll_store_!TMP_TAG!.txt"
set "INSTALL_STATE="
set "ARGYLL_STORE="
set "ASK_TRIES=0"
set "SPYDER_INSTANCE="
set "SPYDER_DESC="
set "SPYDER_CLASS="
set "SPYDER_DRIVER="
set "SPYDER_STATUS="
set "SPYDER_WINUSB="
set "SPYDER_ARGYLL="
set "IN_SPYDER_BLOCK="

rem --- Only allowed location: script in DisplayCAL root, any sibling Argyll_V* folder ---
for %%D in ("%SCRIPT_DIR%") do set "SCRIPT_FOLDER=%%~nxD"
if /i not "!SCRIPT_FOLDER!"=="DisplayCAL" (
    echo [ERROR] Place this script in the DisplayCAL root folder.
    pause
    exit /b 2
)
dir /ad /b "%SCRIPT_DIR%\Argyll_V*" >nul 2>&1
if errorlevel 1 (
    echo [ERROR] No Argyll_V* folder found next to this script.
    pause
    exit /b 2
)
for /f "usebackq delims=" %%V in (`dir /b /ad /o:-n "%SCRIPT_DIR%\Argyll_V*"`) do call :find_installer "%%V"
if not defined INSTALLER_PATH (
    echo [ERROR] ArgyllCMS_install_USB.exe not found under any Argyll_V* folder.
    pause
    exit /b 2
)
goto :begin_install

:find_installer
for /r "%~dp0%~1" %%F in (ArgyllCMS_install_USB.exe) do (
    if exist "%%F" if not defined INSTALLER_PATH set "INSTALLER_PATH=%%F"
)
goto :eof

:begin_install
echo [1/2] Installing official Argyll USB driver...
set "INSTALLER_EXE=!INSTALLER_PATH!"
type nul > "!INSTALLER_STATE_FILE!" 2>nul
powershell -NoProfile -NonInteractive -Command "try { $i = Start-Process -FilePath $env:INSTALLER_EXE -PassThru -WindowStyle Normal -ErrorAction Stop } catch { ('Start failed: ' + $_.Exception.GetType().Name) | Set-Content -LiteralPath $env:INSTALLER_STATE_FILE -Encoding Ascii -ErrorAction SilentlyContinue; exit 4 }; $dl = (Get-Date).AddSeconds(180); $seen = $false; $gone = $null; $rc = 3; while ($true) { if ($i.HasExited) { if (-not $seen) { $rc = 1 } elseif ($i.ExitCode -ne 0) { $rc = 2 } else { $rc = 0 }; break }; $i.Refresh(); if ($i.MainWindowHandle -ne [IntPtr]::Zero) { $seen = $true; $gone = $null } elseif ($seen) { if (-not $gone) { $gone = Get-Date }; $kids = @(Get-CimInstance Win32_Process -Filter ('ParentProcessId=' + $i.Id) | Where-Object { $_.Name -match '^installer_(x64|x86)\.exe$' }); if ($kids.Count -eq 0 -or ((Get-Date) - $gone).TotalSeconds -ge 15) { $rc = 2; break } }; if ((Get-Date) -ge $dl) { $rc = 3; break }; Start-Sleep -Milliseconds 300 }; $kids = @(Get-CimInstance Win32_Process -Filter ('ParentProcessId=' + $i.Id) | Where-Object { $_.Name -match '^installer_(x64|x86)\.exe$' }); $ws = 'window open'; if ($i.HasExited) { $ws = 'exited, code ' + $i.ExitCode } else { $i.Refresh(); if ($i.MainWindowHandle -ne [IntPtr]::Zero) { $ws = 'window open' } elseif ($seen) { $ws = 'window closed' } else { $ws = 'no window seen' } }; ('Window: ' + $ws + '; child installers: ' + $kids.Count) | Set-Content -LiteralPath $env:INSTALLER_STATE_FILE -Encoding Ascii -ErrorAction SilentlyContinue; if (-not $i.HasExited) { Get-CimInstance Win32_Process -Filter ('ParentProcessId=' + $i.Id) | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }; Stop-Process -Id $i.Id -Force -ErrorAction SilentlyContinue }; exit $rc"
set "INSTALL_RC=!ERRORLEVEL!"
set "INSTALL_STATE="
if exist "!INSTALLER_STATE_FILE!" set /p "INSTALL_STATE=" < "!INSTALLER_STATE_FILE!"
if "!INSTALL_RC!"=="0" (
    echo [OK] Installer completed.
    goto :step1_detail
)
if "!INSTALL_RC!"=="1" (
    echo [ERROR] Installer exited before showing a window. Step 1 failed.
    goto :step1_detail
)
if "!INSTALL_RC!"=="2" (
    echo [ERROR] Installer window was closed. Step 1 failed.
    goto :step1_detail
)
if "!INSTALL_RC!"=="3" (
    echo [ERROR] Installer timed out after 180s. Step 1 failed.
    goto :step1_detail
)
if "!INSTALL_RC!"=="4" (
    echo [ERROR] Installer failed to start. Step 1 failed.
    goto :step1_detail
)
echo [ERROR] Installer exited with code !INSTALL_RC!. Step 1 failed.
:step1_detail
call :show_failure_detail
echo.
goto :ask_step1

:ask_step1
echo       Refresh the instrument list in DisplayCAL.
set "STEP1_ANS="
set /p "STEP1_ANS=Did DisplayCAL find SpyderX? [Y/N]: "
set "STEP1_KEY=!STEP1_ANS:~0,1!"
if /i "!STEP1_KEY!"=="Y" goto :step1_ok
if /i "!STEP1_KEY!"=="N" goto :step2
set /a "ASK_TRIES+=1"
if !ASK_TRIES! LEQ 3 (
    echo       Please answer Y or N.
    goto :ask_step1
)
goto :step2

:step1_ok
echo.
echo [OK] DisplayCAL found SpyderX. You can close this window now.
echo.
pause
exit /b 0

:step2
echo [2/2] Rebinding SpyderX...
call :parse_enum
if defined SPYDER_INSTANCE (
    if not defined SPYDER_ARGYLL (
        pnputil /remove-device "!SPYDER_INSTANCE!" > "!ENUM_FILE!" 2>&1
        pnputil /scan-devices >nul 2>&1
        powershell -NoProfile -NonInteractive -Command "Start-Sleep -Seconds 3"
    )
) else (
    pnputil /scan-devices >nul 2>&1
    powershell -NoProfile -NonInteractive -Command "Start-Sleep -Seconds 3"
)

call :parse_enum
set "STEP2_OK="
if defined SPYDER_INSTANCE if defined SPYDER_ARGYLL if not defined SPYDER_WINUSB set "STEP2_OK=1"
echo       Refresh the instrument list in DisplayCAL.
if defined STEP2_OK (
    echo.
    echo [OK] SpyderX is bound to Argyll. You can close this window now.
    echo.
    pause
    exit /b 0
)
if defined SPYDER_WINUSB (
    echo.
    echo [ERROR] SpyderX is still bound to WinUSB. Update its driver in Device Manager.
    echo.
    pause
    exit /b 4
)
echo.
echo [WARN] SpyderX is not bound to Argyll yet. Replug it into a rear USB port and retry.
echo.
pause
exit /b 0

:parse_enum
set "SPYDER_INSTANCE="
set "SPYDER_DRIVER="
set "SPYDER_BINDING=Unknown"
set "SPYDER_WINUSB="
set "SPYDER_ARGYLL="
set "IN_SPYDER_BLOCK="
set "SPYDER_LINES=0"
set "SPYDER_INFO="
pnputil /enum-devices > "!ENUM_FILE!" 2>&1
for /f "usebackq delims=" %%L in ("!ENUM_FILE!") do (
    set "LINE=%%L"
    if not "!LINE:VID_085C&PID_0A00=!"=="!LINE!" (
        set "IN_SPYDER_BLOCK=1"
        set "SPYDER_LINES=0"
        set "SPYDER_INFO="
        set "SPYDER_DRIVER="
        for /f "tokens=1,* delims=:" %%A in ("!LINE!") do for /f "tokens=*" %%C in ("%%B") do set "SPYDER_INSTANCE=%%C"
    ) else if defined IN_SPYDER_BLOCK (
        set "FIELD_VALUE="
        for /f "tokens=1,* delims=:" %%A in ("!LINE!") do (
            set "FIELD_VALUE=%%B"
            for /f "tokens=*" %%V in ("!FIELD_VALUE!") do set "FIELD_VALUE=%%V"
        )
        if defined FIELD_VALUE if not "!FIELD_VALUE:\=!"=="!FIELD_VALUE!" (
            set "IN_SPYDER_BLOCK="
        ) else (
            set /a "SPYDER_LINES+=1"
            if !SPYDER_LINES! LEQ 24 (
                set "SPYDER_INFO=!SPYDER_INFO! !LINE!"
                if not "!LINE:.inf=!"=="!LINE!" (
                    for /f "tokens=1,* delims=:" %%A in ("!LINE!") do for /f "tokens=*" %%C in ("%%B") do set "SPYDER_DRIVER=%%C"
                )
            ) else (
                set "IN_SPYDER_BLOCK="
            )
        )
    )
)
if not "!SPYDER_INFO:Argyll=!"=="!SPYDER_INFO!" set "SPYDER_ARGYLL=1"
if not "!SPYDER_INFO:WinUSB=!"=="!SPYDER_INFO!" set "SPYDER_WINUSB=1"
if /i "!SPYDER_DRIVER!"=="winusb.inf" set "SPYDER_WINUSB=1"
if defined SPYDER_WINUSB set "SPYDER_BINDING=WinUSB"
if defined SPYDER_ARGYLL set "SPYDER_BINDING=Argyll"
goto :eof

:show_failure_detail
echo       Details:
if "!INSTALL_RC!"=="0" goto :detail_rc0
if "!INSTALL_RC!"=="1" goto :detail_rc1
if "!INSTALL_RC!"=="2" goto :detail_rc2
if "!INSTALL_RC!"=="3" goto :detail_rc3
if "!INSTALL_RC!"=="4" goto :detail_rc4
echo       Exit code !INSTALL_RC!: installer returned a non-zero status.
goto :detail_state
:detail_rc0
echo       Exit code 0: installer completed.
goto :detail_state
:detail_rc1
echo       Exit code 1: installer exited without showing a window.
goto :detail_state
:detail_rc2
echo       Exit code 2: installer window closed, setup was interrupted.
goto :detail_state
:detail_rc3
echo       Exit code 3: no completion within 180s timeout.
goto :detail_state
:detail_rc4
echo       Exit code 4: installer failed to start.
:detail_state
if defined INSTALL_STATE (
    echo       !INSTALL_STATE!
) else (
    echo       Window/child status: unavailable.
)
call :parse_enum
if defined SPYDER_INSTANCE (
    echo       SpyderX: !SPYDER_INSTANCE!
    echo       Binding: !SPYDER_BINDING! ^(driver: !SPYDER_DRIVER!^)
) else (
    echo       SpyderX: not detected by pnputil.
)
call :driver_store_check
echo       Argyll driver store: !ARGYLL_STORE!
goto :eof

:driver_store_check
set "ARGYLL_STORE=not found"
type nul > "!STORE_FILE!" 2>nul
pnputil /enum-drivers > "!DRIVERS_FILE!" 2>&1
powershell -NoProfile -NonInteractive -Command "$t = Get-Content -LiteralPath $env:DRIVERS_FILE -Raw -Encoding Default -ErrorAction SilentlyContinue; $b = ($t -split '(?m)^\s*$') | Where-Object { $_ -match 'argyllcms\.inf' } | Select-Object -First 1; if ($b -match '(?i)(oem\d+\.inf)') { $Matches[1] + ' (ArgyllCMS)' } elseif ($b) { 'ArgyllCMS entry found' }" > "!STORE_FILE!" 2>nul
if exist "!STORE_FILE!" set /p "ARGYLL_STORE=" < "!STORE_FILE!"
if not defined ARGYLL_STORE set "ARGYLL_STORE=not found"
goto :eof

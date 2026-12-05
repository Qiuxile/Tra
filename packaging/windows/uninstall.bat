@echo off
setlocal EnableExtensions DisableDelayedExpansion
title Tra Uninstaller

set "SCRIPT_DIR=%~dp0"
set "INSTALL_DIR=%LOCALAPPDATA%\Programs\Tra"
set "PROGRAM_FILES=%ProgramFiles%"
if defined ProgramW6432 set "PROGRAM_FILES=%ProgramW6432%"
set "SCOPE=User"
set "PURGE=0"
set "QUIET=0"

:parse
if "%~1"=="" goto parsed
if /I "%~1"=="/machine" goto opt_machine
if /I "%~1"=="/purge" goto opt_purge
if /I "%~1"=="/quiet" goto opt_quiet
if /I "%~1"=="/dir" goto opt_dir
if /I "%~1"=="/?" goto usage
if /I "%~1"=="/help" goto usage
echo [ERROR] Unknown option: %~1
goto usage

:opt_machine
set "SCOPE=Machine"
set "INSTALL_DIR=%PROGRAM_FILES%\Tra"
shift
goto parse

:opt_purge
set "PURGE=1"
shift
goto parse

:opt_quiet
set "QUIET=1"
shift
goto parse

:opt_dir
if "%~2"=="" (
  echo [ERROR] /dir needs a folder path.
  goto usage
)
set "INSTALL_DIR=%~2"
shift
shift
goto parse

:parsed
if not defined LOCALAPPDATA if /I "%SCOPE%"=="User" set "INSTALL_DIR=%USERPROFILE%\AppData\Local\Programs\Tra"
for %%I in ("%INSTALL_DIR%") do set "INSTALL_DIR=%%~fI"
for %%I in ("%SCRIPT_DIR%.") do set "SCRIPT_DIR=%%~fI"

if /I "%SCOPE%"=="Machine" goto check_admin
goto confirm

:check_admin
net session >nul 2>&1
if errorlevel 1 (
  echo [ERROR] /machine needs administrator rights.
  echo         Right-click uninstall.bat and choose "Run as administrator".
  goto fail
)
goto confirm

:confirm
if "%QUIET%"=="1" goto remove_path
echo This will remove Tra from:
echo   "%INSTALL_DIR%"
echo and remove that folder from your %SCOPE% PATH.
if "%PURGE%"=="1" echo The config and cache in "%APPDATA%\Tra" will also be deleted.
set /p "CONFIRM=Continue? [y/N] "
if /I not "%CONFIRM%"=="y" goto cancel

:remove_path
where powershell >nul 2>&1
if errorlevel 1 (
  echo [WARN] PowerShell was not found; remove this folder from PATH manually:
  echo        "%INSTALL_DIR%"
  goto remove_files
)
set "TRA_SCOPE=%SCOPE%"
set "TRA_DIR=%INSTALL_DIR%"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$scope=$env:TRA_SCOPE; $dir=($env:TRA_DIR).TrimEnd('\'); $cur=[Environment]::GetEnvironmentVariable('Path',$scope); if ($null -eq $cur) { $cur='' }; $parts=@($cur -split ';' | Where-Object { $_ -ne '' -and ([Environment]::ExpandEnvironmentVariables($_)).TrimEnd('\') -ine $dir }); $new=$parts -join ';'; if ($new -eq '') { $new=$null }; [Environment]::SetEnvironmentVariable('Path',$new,$scope); Write-Host ('Removed from ' + $scope + ' PATH: ' + $dir)"
if errorlevel 1 echo [WARN] Could not update PATH automatically.

:remove_files
if not exist "%INSTALL_DIR%\" goto purge
if not exist "%INSTALL_DIR%\tra.exe" (
  echo [WARN] tra.exe was not found in "%INSTALL_DIR%".
  echo        Skipping folder deletion; use /dir to point at the install folder.
  goto purge
)
del /F /Q "%INSTALL_DIR%\tra.exe" >nul 2>&1
del /F /Q "%USERPROFILE%\Desktop\Tra.lnk" >nul 2>&1
del /F /Q "%INSTALL_DIR%\README.md" >nul 2>&1
del /F /Q "%INSTALL_DIR%\LICENSE" >nul 2>&1
if /I "%SCRIPT_DIR%"=="%INSTALL_DIR%" goto schedule_dir
del /F /Q "%INSTALL_DIR%\uninstall.bat" >nul 2>&1
rmdir "%INSTALL_DIR%" >nul 2>&1
if exist "%INSTALL_DIR%\" echo [WARN] Folder not empty; remove it manually: "%INSTALL_DIR%"
goto purge

:schedule_dir
where powershell >nul 2>&1
if errorlevel 1 (
  echo [WARN] PowerShell was not found. Delete this folder manually: "%INSTALL_DIR%"
  goto purge
)
set "TRA_DIR=%INSTALL_DIR%"
start "" /b powershell -NoProfile -ExecutionPolicy Bypass -Command "Set-Location $env:TEMP; Start-Sleep -Milliseconds 800; Remove-Item -LiteralPath (Join-Path $env:TRA_DIR 'uninstall.bat') -Force -ErrorAction SilentlyContinue; Remove-Item -LiteralPath $env:TRA_DIR -Force -ErrorAction SilentlyContinue"
goto purge

:purge
if "%PURGE%"=="1" goto do_purge
goto done

:do_purge
if exist "%APPDATA%\Tra" rmdir /S /Q "%APPDATA%\Tra" >nul 2>&1
goto done

:done
echo.
echo Tra was removed.
if "%PURGE%"=="1" echo Config and cache were removed.
if not "%QUIET%"=="1" pause
exit /b 0

:cancel
echo Cancelled.
if not "%QUIET%"=="1" pause
exit /b 0

:usage
echo.
echo Usage: uninstall.bat [options]
echo.
echo   /machine       Uninstall the all-users install in "%PROGRAM_FILES%\Tra" (admin required)
echo   /dir PATH      Uninstall from PATH instead of the default folder
echo   /purge         Also delete config and cache in "%%APPDATA%%\Tra"
echo   /quiet         Do not ask for confirmation or pause at the end
echo.  /?             Show this help
echo.
echo Default: uninstall the current-user install from "%%LOCALAPPDATA%%\Programs\Tra".
if not "%QUIET%"=="1" pause
exit /b 2

:fail
echo.
if not "%QUIET%"=="1" pause
exit /b 1

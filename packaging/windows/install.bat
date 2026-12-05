@echo off
setlocal EnableExtensions DisableDelayedExpansion
title Tra Installer

set "SCRIPT_DIR=%~dp0"
set "SOURCE_EXE=%SCRIPT_DIR%tra.exe"
set "INSTALL_DIR=%LOCALAPPDATA%\Programs\Tra"
set "PROGRAM_FILES=%ProgramFiles%"
if defined ProgramW6432 set "PROGRAM_FILES=%ProgramW6432%"
set "SCOPE=User"
set "ADD_PATH=1"
set "DESKTOP=0"
set "QUIET=0"

:parse
if "%~1"=="" goto parsed
if /I "%~1"=="/machine" goto opt_machine
if /I "%~1"=="/nopath" goto opt_nopath
if /I "%~1"=="/desktop" goto opt_desktop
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

:opt_nopath
set "ADD_PATH=0"
shift
goto parse

:opt_desktop
set "DESKTOP=1"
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
goto check_source

:check_admin
net session >nul 2>&1
if errorlevel 1 (
  echo [ERROR] /machine installs for all users and needs administrator rights.
  echo         Right-click install.bat and choose "Run as administrator".
  goto fail
)
goto check_source

:check_source
if exist "%SOURCE_EXE%" goto check_target
echo [ERROR] tra.exe was not found next to install.bat.
echo         Extract the whole zip first, then run install.bat.
goto fail

:check_target
if /I not "%INSTALL_DIR%"=="%SCRIPT_DIR%" goto make_dir
echo [ERROR] Choose an install folder different from the one containing install.bat.
goto fail

:make_dir
if exist "%INSTALL_DIR%\" goto copy_exe
mkdir "%INSTALL_DIR%" >nul 2>&1
if errorlevel 1 (
  echo [ERROR] Could not create "%INSTALL_DIR%".
  echo         Check the path and try again.
  goto fail
)

:copy_exe
echo Installing Tra to:
echo   "%INSTALL_DIR%"
copy /Y "%SOURCE_EXE%" "%INSTALL_DIR%\tra.exe" >nul
if errorlevel 1 (
  echo [ERROR] Could not copy tra.exe. Close any running tra.exe and try again.
  goto fail
)
if exist "%SCRIPT_DIR%\README.md" copy /Y "%SCRIPT_DIR%\README.md" "%INSTALL_DIR%\README.md" >nul
if exist "%SCRIPT_DIR%\LICENSE" copy /Y "%SCRIPT_DIR%\LICENSE" "%INSTALL_DIR%\LICENSE" >nul
if exist "%SCRIPT_DIR%\uninstall.bat" copy /Y "%SCRIPT_DIR%\uninstall.bat" "%INSTALL_DIR%\uninstall.bat" >nul

if "%ADD_PATH%"=="1" goto add_path
goto desktop

:add_path
where powershell >nul 2>&1
if errorlevel 1 (
  echo [WARN] PowerShell was not found; add this folder to PATH manually:
  echo        "%INSTALL_DIR%"
  goto desktop
)
set "TRA_SCOPE=%SCOPE%"
set "TRA_DIR=%INSTALL_DIR%"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$scope=$env:TRA_SCOPE; $dir=($env:TRA_DIR).TrimEnd('\'); $cur=[Environment]::GetEnvironmentVariable('Path',$scope); if ($null -eq $cur) { $cur='' }; $parts=@($cur -split ';' | Where-Object { $_ -ne '' }); $found=$false; foreach ($p in $parts) { if (([Environment]::ExpandEnvironmentVariables($p)).TrimEnd('\') -ieq $dir) { $found=$true; break } }; if ($found) { Write-Host ('Already in ' + $scope + ' PATH: ' + $dir) } else { $new=(@($parts)+$dir) -join ';'; [Environment]::SetEnvironmentVariable('Path',$new,$scope); Write-Host ('Added to ' + $scope + ' PATH: ' + $dir) }"
if errorlevel 1 echo [WARN] Could not update PATH automatically; add "%INSTALL_DIR%" manually.

:desktop
if "%DESKTOP%"=="1" goto make_shortcut
goto verify

:make_shortcut
where powershell >nul 2>&1
if errorlevel 1 (
  echo [WARN] PowerShell was not found; desktop shortcut not created.
  goto verify
)
set "TRA_EXE=%INSTALL_DIR%\tra.exe"
set "TRA_DIR=%INSTALL_DIR%"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$s=(New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) 'Tra.lnk')); $s.TargetPath=$env:TRA_EXE; $s.WorkingDirectory=$env:TRA_DIR; $s.IconLocation=$env:TRA_EXE; $s.Save(); Write-Host 'Created desktop shortcut: Tra.lnk'"
if errorlevel 1 echo [WARN] Could not create desktop shortcut.

:verify
echo.
"%INSTALL_DIR%\tra.exe" -version
if errorlevel 1 echo [WARN] tra.exe was copied but did not run correctly.
echo.
echo Installed successfully.
if "%ADD_PATH%"=="1" echo Open a new terminal, then run: tra
if "%ADD_PATH%"=="0" echo Add "%INSTALL_DIR%" to PATH manually to run: tra
if exist "%INSTALL_DIR%\uninstall.bat" echo Uninstall: "%INSTALL_DIR%\uninstall.bat"
if not "%QUIET%"=="1" pause
exit /b 0

:usage
echo.
echo Usage: install.bat [options]
echo.
echo   /machine       Install for all users to "%PROGRAM_FILES%\Tra" (admin required)
echo   /dir PATH      Install to PATH instead of the default folder
echo   /desktop       Create a desktop shortcut
echo   /nopath        Do not add the install folder to PATH
echo   /quiet         Do not pause at the end
echo.  /?             Show this help
echo.
echo Default: install for the current user to "%%LOCALAPPDATA%%\Programs\Tra"
echo          and add that folder to the user PATH.
if not "%QUIET%"=="1" pause
exit /b 2

:fail
echo.
if not "%QUIET%"=="1" pause
exit /b 1

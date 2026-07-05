@echo off
setlocal enabledelayedexpansion
cd /d "%~dp0"

REM ============================================================
REM  LocalShare - build shareable release artifacts
REM    * Android APK  (installable on any phone for testing)
REM    * Windows app  (zipped Release folder)
REM
REM  Run this on your Windows machine from the project root.
REM  Just double-click it, or run:  build_release.bat
REM
REM  Requires: Flutter + Android SDK, and for the Windows build,
REM  Visual Studio with the "Desktop development with C++" workload.
REM ============================================================

set VERSION=1.0.0
set APPNAME=LocalShare

echo.
echo === [1/6] Flutter version ===
call flutter --version || goto :err

echo.
echo === [2/6] flutter pub get ===
call flutter pub get || goto :err

echo.
echo === [3/6] Analyze (catches any leftover theme-migration errors) ===
REM Non-fatal: warnings won't stop the build, but real errors will fail the builds below.
call flutter analyze

echo.
echo === [4/6] Build Android APK (release) ===
REM One universal APK = easiest to share. For smaller per-device files instead, use:
REM     call flutter build apk --release --split-per-abi
call flutter build apk --release || goto :err

echo.
echo === [5/6] Build Windows app (release) ===
call flutter build windows --release || goto :err

echo.
echo === [6/6] Collect artifacts into dist\ ===
if not exist "out" mkdir "out"

REM --- Android APK ---
set "APK=build\app\outputs\flutter-apk\app-release.apk"
if exist "%APK%" (
  copy /Y "%APK%" "out\%APPNAME%-v%VERSION%.apk" >nul
  echo   APK -^> out\%APPNAME%-v%VERSION%.apk
) else (
  echo   [!] APK not found at %APK%
)

REM --- Windows Release folder (path differs across Flutter versions) ---
set "WINDIR=build\windows\x64\runner\Release"
if not exist "%WINDIR%\droid.exe" set "WINDIR=build\windows\runner\Release"
if exist "%WINDIR%\droid.exe" (
  echo   Zipping "%WINDIR%" ...
  powershell -NoProfile -Command "Compress-Archive -Path '%WINDIR%\*' -DestinationPath 'out\%APPNAME%-Windows-v%VERSION%.zip' -Force"
  echo   WIN -^> out\%APPNAME%-Windows-v%VERSION%.zip
) else (
  echo   [!] Windows build not found under build\windows\...\Release
)

echo.
echo ============================================================
echo  DONE. Artifacts in the out\ folder:
echo ------------------------------------------------------------
dir /b "out"
echo ------------------------------------------------------------
echo  Phone : copy the .apk to the phone, tap it, allow
echo          "Install unknown apps" for your file manager.
echo  PC    : send the .zip, unzip anywhere, run droid.exe
echo          (keep every file next to the exe together).
echo ============================================================
echo.
pause
goto :eof

:err
echo.
echo *** BUILD FAILED - see the error above, fix it, and re-run. ***
echo.
pause
exit /b 1

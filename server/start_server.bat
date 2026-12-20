@echo off
setlocal
cd /d "%~dp0"
if not exist "FeiyangUpdateServer.exe" (
  echo FeiyangUpdateServer.exe not found in %~dp0
  pause
  exit /b 1
)
FeiyangUpdateServer.exe --config "%~dp0config.json"
if errorlevel 1 (
  echo.
  echo Update server exited with an error. Check server.log for details.
  pause
)

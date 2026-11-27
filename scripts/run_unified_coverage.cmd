@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0run_unified_coverage.ps1" %*
exit /b %errorlevel%

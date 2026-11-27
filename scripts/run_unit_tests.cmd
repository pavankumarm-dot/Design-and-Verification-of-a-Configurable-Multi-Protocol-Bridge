@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0run_unit_tests.ps1" %*
exit /b %errorlevel%

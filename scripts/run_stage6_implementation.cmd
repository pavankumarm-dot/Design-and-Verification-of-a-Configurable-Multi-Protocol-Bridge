@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0run_stage6_implementation.ps1" %*
exit /b %errorlevel%

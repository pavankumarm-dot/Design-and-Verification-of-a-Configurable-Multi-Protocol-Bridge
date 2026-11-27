@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0run_stage5_synthesis.ps1" %*
exit /b %errorlevel%

@echo off
setlocal
cd /d "%~dp0.."
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\run_stage6br_reset_sweep.ps1 %*
exit /b %errorlevel%

@echo off
setlocal
cd /d "%~dp0.."
set "SCRIPT="
if /i "%~1"=="regression" set "SCRIPT=run_stage6br_regression.ps1"
if /i "%~1"=="implementation" set "SCRIPT=run_stage6br_implementation.ps1"
if /i "%~1"=="sweep" set "SCRIPT=run_stage6br_corrected_sweep.ps1"
if /i "%~1"=="pin" set "SCRIPT=run_stage6br_pin_tests.ps1"
if /i "%~1"=="reset-rtl" set "SCRIPT=run_stage6br_reset_rtl.ps1"
if /i "%~1"=="baseline-smoke" set "SCRIPT=run_stage6br_original_smoke.ps1"
if not defined SCRIPT exit /b 2
if "%~2"=="" (
  powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\%SCRIPT%"
) else (
  powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\%SCRIPT%" -Implementation "%~2"
)
exit /b %errorlevel%

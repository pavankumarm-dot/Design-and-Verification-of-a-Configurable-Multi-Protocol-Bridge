@echo off
setlocal
set "stage7script=%~dp0"
if /I "%~1"=="starting-state" goto start
if /I "%~1"=="reference" goto reference
if /I "%~1"=="fixed" goto fixed
if /I "%~1"=="implement" goto implement
if /I "%~1"=="inspect" goto inspect
if /I "%~1"=="performance" goto performance
if /I "%~1"=="divider-bursts" goto divider
if /I "%~1"=="activity" goto activity
if /I "%~1"=="regression" goto regression
if /I "%~1"=="high" goto high
if /I "%~1"=="sdf" goto sdf
if /I "%~1"=="negative" goto negative
if /I "%~1"=="final-integrity" goto final
if /I "%~1"=="report" goto report
echo Supply a Stage 7 operation. See docs\stage7_characterization_workflow.md.
exit /b 2

:start
powershell -NoProfile -ExecutionPolicy Bypass -File "%stage7script%check_stage7_integrity.ps1"
exit /b %errorlevel%

:reference
powershell -NoProfile -ExecutionPolicy Bypass -File "%stage7script%run_stage7_timing.ps1" -Mode reference
exit /b %errorlevel%

:fixed
powershell -NoProfile -ExecutionPolicy Bypass -Command "& '%stage7script%run_stage7_timing.ps1' -Mode fixed -Frequency 100,110,120,130,140,145,146,150,160"
exit /b %errorlevel%

:implement
powershell -NoProfile -ExecutionPolicy Bypass -Command "& '%stage7script%run_stage7_timing.ps1' -Mode implement -Frequency 125,140,145,150"
exit /b %errorlevel%

:inspect
powershell -NoProfile -ExecutionPolicy Bypass -File "%stage7script%run_stage7_inspection.ps1"
exit /b %errorlevel%

:performance
powershell -NoProfile -ExecutionPolicy Bypass -File "%stage7script%run_stage7_performance.ps1"
exit /b %errorlevel%

:divider
powershell -NoProfile -ExecutionPolicy Bypass -File "%stage7script%run_stage7_divider_bursts.ps1"
exit /b %errorlevel%

:activity
powershell -NoProfile -ExecutionPolicy Bypass -File "%stage7script%run_stage7_activity.ps1"
exit /b %errorlevel%

:regression
powershell -NoProfile -ExecutionPolicy Bypass -File "%stage7script%run_stage7_regression.ps1"
exit /b %errorlevel%

:high
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; foreach ($f in 100,145,150) { & '%stage7script%run_stage7_high_frequency.ps1' -Frequency $f }"
exit /b %errorlevel%

:sdf
powershell -NoProfile -ExecutionPolicy Bypass -File "%stage7script%run_stage7_sdf.ps1" -Frequency 150
exit /b %errorlevel%

:negative
python -B "%stage7script%test_stage7_negative.py"
if errorlevel 1 exit /b %errorlevel%
powershell -NoProfile -ExecutionPolicy Bypass -File "%stage7script%test_stage7_timeout.ps1"
exit /b %errorlevel%

:final
powershell -NoProfile -ExecutionPolicy Bypass -File "%stage7script%check_stage7_integrity.ps1" -Final
exit /b %errorlevel%

:report
python -B "%stage7script%report_stage7.py"
exit /b %errorlevel%

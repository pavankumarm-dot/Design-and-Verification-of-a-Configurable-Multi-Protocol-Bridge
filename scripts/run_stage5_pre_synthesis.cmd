@echo off
setlocal
set "ROOT=%~dp0.."
cd /d "%ROOT%"
set "XILINX_LOCAL_USER_DATA=NO"
set "BRIDGE_VIVADO_BIN=P:\AMDDesignTools\2026.1\Vivado\bin"
if not exist build\stage5 mkdir build\stage5
if not exist reports\stage5 mkdir reports\stage5
set "TEMP=%CD%\build\stage5"
set "TMP=%TEMP%"
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\run_unit_tests.ps1 -BuildStage stage5 > build\stage5\retry-unit.log 2>&1 || exit /b 1
powershell -NoProfile -ExecutionPolicy Bypass -Command "& scripts/run_full_verification.ps1 -BuildStage stage5 -Checker Original -Suite legacy" > build\stage5\retry-legacy.log 2>&1 || exit /b 1
powershell -NoProfile -ExecutionPolicy Bypass -Command "& scripts/run_integration_tests.ps1 -BuildStage stage5 -Tests all" > build\stage5\retry-original.log 2>&1 || exit /b 1
powershell -NoProfile -ExecutionPolicy Bypass -Command "& scripts/run_full_verification.ps1 -BuildStage stage5 -Suite unit,integrated,legacy,controls,rulecontrols,closure,fixed,flush_handoff" > build\stage5\retry-enhanced.log 2>&1 || exit /b 1
powershell -NoProfile -ExecutionPolicy Bypass -Command "& scripts/run_integration_tests.ps1 -BuildStage stage5 -Tests fifo,arbitration,errors,reset" > build\stage5\functional-bin-replay-final.log 2>&1 || exit /b 1
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\run_integration_tests.ps1 -BuildStage stage5 -Tests smoke -InjectFailure > build\stage5\retry-injected.log 2>&1
if not errorlevel 1 exit /b 1
for %%F in (test_xsim_log_checker test_integration_log_checker test_assertion_log_checker test_unified_scenario_log) do (
  powershell -NoProfile -ExecutionPolicy Bypass -File scripts\%%F.ps1 > build\stage5\%%F.log 2>&1 || exit /b 1
)
python -B scripts\check_stage5_pre_synthesis.py
exit /b %errorlevel%

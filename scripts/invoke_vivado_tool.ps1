function Invoke-Tool([string]$Directory, [string]$Name, [string]$Tool, [string]$Arguments) {
    $launcher = Join-Path $VivadoBin "$Tool.bat"
    if (!(Test-Path -LiteralPath $launcher -PathType Leaf)) { throw "Missing launcher: $launcher" }
    $log = Join-Path $Directory "$Name.log"
    $command = Join-Path $Directory "$Name.cmd"
    if ($Tool -eq 'vivado') { $Arguments = "-nolog -nojournal $Arguments" }
    @('@echo off', "call ""$launcher"" $Arguments > ""$log"" 2>&1", 'exit /b %errorlevel%') |
        Set-Content -LiteralPath $command -Encoding ASCII
    $process = Start-Process $env:ComSpec -ArgumentList "/d /c call ""$command""" -WorkingDirectory $Directory -WindowStyle Hidden -PassThru
    if (!$process.WaitForExit($TimeoutSeconds * 1000)) {
        # Preserve the timeout verdict even if the sandbox denies process-tree cleanup.
        $cleanup='PROCESS_TREE_CLEANUP_EXIT=0'
        try {
            & taskkill.exe /PID $process.Id /T /F 2>&1 | Out-Null
            $cleanup="PROCESS_TREE_CLEANUP_EXIT=$LASTEXITCODE"
        } catch {
            $cleanup='PROCESS_TREE_CLEANUP_UNAVAILABLE'
        }
        $timeout=@('EXIT_CODE=TIMEOUT',$cleanup)
        $timeout | Set-Content -LiteralPath "$log.status.txt" -Encoding ASCII
        try { Add-Content -LiteralPath $log $timeout } catch [IO.IOException] {}
        throw "$Name timed out after $TimeoutSeconds seconds. See $log"
    }
    $code = $process.ExitCode
    Add-Content -LiteralPath $log "EXIT_CODE=$code"
    if ($code -ne 0) { throw "$Name exited $code. See $log" }
    $content = Get-Content -LiteralPath $log -Raw
    if ($content -match '(?m)^\s*(?:ERROR:|FATAL:|Usage:|Expected a switch)') { throw "$Name emitted an error. See $log" }
    $content
}

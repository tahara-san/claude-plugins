# Runs tests/*.cases.json against the Windows (PowerShell) half of each hook.
# The macOS/Linux half is covered by tests/run-tests.sh with the same cases.
# Usage: powershell -NoProfile -ExecutionPolicy Bypass -File tests\run-tests.ps1
# Keep this file ASCII-only (Windows PowerShell 5.1).

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$utf8 = New-Object System.Text.UTF8Encoding $false
$tmp  = Join-Path ([IO.Path]::GetTempPath()) ("hook-tests-" + [guid]::NewGuid())
New-Item -ItemType Directory $tmp | Out-Null

function Invoke-Hook([string]$Script, [string]$Stdin) {
    # Same launch as hooks.json: powershell.exe -File, stdin as UTF-8 bytes.
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = 'powershell.exe'
    $psi.Arguments = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$Script`""
    $psi.UseShellExecute = $false
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = $utf8
    $p = [Diagnostics.Process]::Start($psi)
    $bytes = $utf8.GetBytes($Stdin)
    $p.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
    $p.StandardInput.Close()
    $out = $p.StandardOutput.ReadToEnd()
    $err = $p.StandardError.ReadToEnd()
    $p.WaitForExit()
    return @{ Out = $out.Trim(); Err = $err.Trim(); Code = $p.ExitCode }
}

function Get-Verdict([string]$Out) {
    if (-not $Out) { return 'allow' }
    $o = $Out | ConvertFrom-Json
    if ($o.hookSpecificOutput) { return $o.hookSpecificOutput.permissionDecision }
    if ($o.decision) { return $o.decision }
    return "unknown output: $Out"
}

$failed = 0; $total = 0
function Test-Case([string]$Name, [string]$Expect, $Result) {
    $script:total++
    $verdict = Get-Verdict $Result.Out
    if ($verdict -eq $Expect -and $Result.Code -eq 0) { Write-Host "  ok    $Name" }
    else {
        $script:failed++
        Write-Host "  FAIL  $Name (expected $Expect, got $verdict, exit $($Result.Code)) $($Result.Err)"
    }
}

$readJson = { param($f) [IO.File]::ReadAllText((Join-Path $PSScriptRoot $f), $utf8) | ConvertFrom-Json }

Write-Host 'env-blocker (block-env-files.ps1)'
$script = Join-Path $root 'plugins\env-blocker\hooks\block-env-files.ps1'
foreach ($c in (& $readJson 'env-blocker.cases.json')) {
    Test-Case $c.name $c.expect (Invoke-Hook $script ($c.input | ConvertTo-Json -Compress -Depth 10))
}

Write-Host 'planner (check-out-of-scope-issues.ps1)'
$script = Join-Path $root 'plugins\planner\hooks\check-out-of-scope-issues.ps1'
$i = 0
foreach ($c in (& $readJson 'planner.cases.json')) {
    $i++
    $payload = @{ hook_event_name = 'Stop'; stop_hook_active = [bool]$c.stop_hook_active }
    if ($null -ne $c.transcript) {
        $lines = foreach ($e in $c.transcript) { if ($e -is [string]) { $e } else { $e | ConvertTo-Json -Compress -Depth 20 } }
        $tp = Join-Path $tmp "transcript-$i.jsonl"
        [IO.File]::WriteAllText($tp, (($lines -join "`n") + "`n"), $utf8)
        $payload.transcript_path = $tp
    }
    Test-Case $c.name $c.expect (Invoke-Hook $script ($payload | ConvertTo-Json -Compress))
}

Remove-Item -Recurse -Force $tmp
Write-Host ""
Write-Host "$($total - $failed)/$total passed"
if ($failed) { exit 1 }
exit 0
# Stop hook (Windows): remind the agent to log out-of-scope issues.
#
# hooks.json registers this script AND check-out-of-scope-issues.sh on every
# OS, because Claude Code has no per-OS hook selection. On macOS/Linux this
# entry cannot start (no powershell.exe), which Claude Code treats as a
# non-blocking error. Keep the logic in sync with
# check-out-of-scope-issues.jq: tests/planner.cases.json is run against both.
# The message is shared in check-out-of-scope-issues.reason.txt.
#
# Soft-blocks the Stop when the current assistant turn mentions issue-like
# keywords and wrote no file under tasks/out-of-scope-issues/.
#
# Runs on Windows PowerShell 5.1. Keep this file ASCII-only: 5.1 reads a
# BOM-less script in the ANSI code page.

$Keywords = '(pre-existing|out[- ]of[- ]scope|follow-up|no-op|\bskipped\b|code smell)'
$Utf8     = New-Object System.Text.UTF8Encoding $false

function Read-HookInput {
    # Read stdin as UTF-8 regardless of the console code page; a BOM is dropped.
    $reader = New-Object System.IO.StreamReader([Console]::OpenStandardInput(), $Utf8, $true)
    $text = $reader.ReadToEnd()
    if (-not $text.Trim()) { return $null }
    return $text | ConvertFrom-Json
}

function Write-HookOutput($Object) {
    $json  = $Object | ConvertTo-Json -Compress -Depth 5
    $bytes = $Utf8.GetBytes($json + "`n")
    $out   = [Console]::OpenStandardOutput()
    $out.Write($bytes, 0, $bytes.Length)
    $out.Flush()
}

# A real user message delimits the current turn. Synthetic user entries that
# carry tool_result objects are tool output, not turn boundaries.
function Test-RealUser($Entry) {
    if ($Entry.type -ne 'user') { return $false }
    $content = $null
    if ($null -ne $Entry.message) { $content = $Entry.message.content }
    if ($content -is [string]) { return $true }
    if ($content -is [array]) {
        foreach ($item in $content) {
            if ($item -is [pscustomobject] -and $item.type -eq 'text') { return $true }
        }
    }
    return $false
}

function Get-CurrentTurn([string[]]$Lines) {
    $turn = New-Object System.Collections.ArrayList
    for ($i = $Lines.Length - 1; $i -ge 0; $i--) {
        $raw = $Lines[$i].Trim()
        if (-not $raw) { continue }
        try { $entry = $raw | ConvertFrom-Json } catch { continue }   # skip bad lines, as before
        if (Test-RealUser $entry) { break }
        [void]$turn.Add($entry)
    }
    return ,$turn
}

function Get-Decision($Payload, [string]$Reason) {
    if ($Payload.stop_hook_active) { return $null }   # loop guard
    $transcript = [string]$Payload.transcript_path
    if (-not $transcript -or -not (Test-Path -LiteralPath $transcript)) { return $null }

    $turn = Get-CurrentTurn ([IO.File]::ReadAllLines($transcript, $Utf8))

    $texts = New-Object System.Collections.ArrayList
    $paths = New-Object System.Collections.ArrayList
    foreach ($entry in $turn) {
        if ($entry.type -ne 'assistant' -or $null -eq $entry.message) { continue }
        $content = $entry.message.content
        if ($content -is [string]) { [void]$texts.Add($content); continue }
        foreach ($item in @($content)) {
            if (-not ($item -is [pscustomobject])) { continue }
            if ($item.type -eq 'text' -and $item.text -is [string]) {
                [void]$texts.Add($item.text)
            }
            elseif ($item.type -eq 'tool_use' -and @('Write', 'Edit') -contains $item.name -and
                    $null -ne $item.input -and $item.input.file_path -is [string]) {
                [void]$paths.Add($item.input.file_path)
            }
        }
    }

    if (-not (($texts -join "`n") -match $Keywords)) { return $null }
    foreach ($fp in $paths) {
        if (($fp -replace '\\', '/') -like '*tasks/out-of-scope-issues/*') { return $null }
    }
    return @{ decision = 'block'; reason = $Reason }
}

try {
    $payload = Read-HookInput
} catch {
    exit 0   # unreadable input: allow, as before
}
if ($null -eq $payload) { exit 0 }

$reasonFile = Join-Path $PSScriptRoot 'check-out-of-scope-issues.reason.txt'
$reason = [IO.File]::ReadAllText($reasonFile, $Utf8).Trim()

$decision = Get-Decision $payload $reason
if ($null -ne $decision) { Write-HookOutput $decision }
exit 0
# PreToolUse hook (Windows): block access to .env / .env.* files.
#
# hooks.json registers this script AND block-env-files.sh on every OS,
# because Claude Code has no per-OS hook selection. On macOS/Linux this
# entry cannot start (no powershell.exe), which Claude Code treats as a
# non-blocking error. Keep the logic in sync with block-env-files.jq:
# tests/env-blocker.cases.json is run against both.
#
# Runs on Windows PowerShell 5.1. Keep this file ASCII-only: 5.1 reads a
# BOM-less script in the ANSI code page.

$Allowed     = @('.env.example', '.env.sample', '.env_example', '.env_sample')
$BlockedName = '^\.env(\..+|_.+)?$'
$ShellToken  = '(?<![A-Za-z0-9_\-])\.env(?:\.[A-Za-z0-9_\-]+|_[A-Za-z0-9_\-]+)?(?![A-Za-z0-9_\-])'
$Suffix      = ' env-blocker plugin policy forbids access to .env and .env.* files. ' +
               'Allowed: .env.example, .env.sample, .env_example, .env_sample. ' +
               'Source files like env.ts / env.js / env.mjs are allowed.'

function Read-HookInput {
    # Read stdin as UTF-8 regardless of the console code page; a BOM is dropped.
    $reader = New-Object System.IO.StreamReader([Console]::OpenStandardInput(), (New-Object System.Text.UTF8Encoding $false), $true)
    $text = $reader.ReadToEnd()
    if (-not $text.Trim()) { return $null }
    return $text | ConvertFrom-Json
}

function Write-HookOutput($Object) {
    $json  = $Object | ConvertTo-Json -Compress -Depth 5
    $bytes = (New-Object System.Text.UTF8Encoding $false).GetBytes($json + "`n")
    $out   = [Console]::OpenStandardOutput()
    $out.Write($bytes, 0, $bytes.Length)
    $out.Flush()
}

function Get-Leaf([string]$Path) { return ($Path -split '[\\/]')[-1] }

function Test-Allowed([string]$Name) { return [bool]($Allowed -contains $Name) }

function Test-BlockedName([string]$Name) {
    if (-not $Name) { return $false }
    if (Test-Allowed $Name) { return $false }
    return $Name -match $BlockedName
}

function Get-Deny([string]$Reason) {
    return @{ hookSpecificOutput = @{
        hookEventName            = 'PreToolUse'
        permissionDecision       = 'deny'
        permissionDecisionReason = $Reason + $Suffix
    } }
}

function Get-Decision($Payload) {
    $tool = [string]$Payload.tool_name
    $ti   = $Payload.tool_input
    if ($null -eq $ti) { return $null }

    if (@('Read', 'Edit', 'Write', 'MultiEdit') -contains $tool) {
        $p = [string]$ti.file_path
        if (Test-BlockedName (Get-Leaf $p)) { return Get-Deny "Blocked env-file access: $p." }
    }
    elseif ($tool -eq 'NotebookEdit') {
        $p = [string]$ti.notebook_path
        if (Test-BlockedName (Get-Leaf $p)) { return Get-Deny "Blocked env-file access: $p." }
    }
    elseif ($tool -eq 'Glob') {
        $p = [string]$ti.pattern
        $b = Get-Leaf $p
        if ($p -and -not (Test-Allowed $b) -and $b.StartsWith('.env', [StringComparison]::OrdinalIgnoreCase)) {
            return Get-Deny "Blocked glob targets env files: $p."
        }
    }
    elseif (@('Bash', 'PowerShell') -contains $tool) {
        $c = [string]$ti.command
        foreach ($m in [regex]::Matches($c, $ShellToken, 'IgnoreCase')) {
            if (-not (Test-Allowed $m.Value)) {
                return Get-Deny "Blocked: $tool command references env file '$($m.Value)'."
            }
        }
    }
    return $null
}

try {
    $payload = Read-HookInput
} catch {
    exit 0   # unreadable input: allow, as before
}
if ($null -eq $payload) { exit 0 }

$decision = Get-Decision $payload
if ($null -ne $decision) { Write-HookOutput $decision }
exit 0
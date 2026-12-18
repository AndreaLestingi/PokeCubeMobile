$ErrorActionPreference = 'Stop'
Push-Location (Join-Path $PSScriptRoot '..')
try {
    if (-not (Get-Command claude -ErrorAction SilentlyContinue)) { throw 'Install and log into Claude Code first.' }
    py -3 scripts/team.py status
    if ($LASTEXITCODE -ne 0) { throw 'Team status failed.' }
    $model = if ($env:SONNET_MODEL) { $env:SONNET_MODEL } else { 'claude-sonnet-5-5' }
    claude --model $model
} finally {
    Pop-Location
}

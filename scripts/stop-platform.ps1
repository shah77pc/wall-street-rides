[CmdletBinding()]
param()
. (Join-Path $PSScriptRoot 'common.ps1')
$runtime=Join-Path $ProjectRoot '.runtime'
$pidFile=Join-Path $runtime 'platform.pid'
if (-not (Test-Path -LiteralPath $pidFile)) { Write-Host 'No RidePlatform unified process recorded.'; exit 0 }
$value=(Get-Content -LiteralPath $pidFile -Raw).Trim()
$targetPid=0
if (-not [int]::TryParse($value,[ref]$targetPid) -or $targetPid -le 0) { throw 'Invalid local platform PID record.' }
$listeners=@(Get-NetTCPConnection -LocalPort 8000 -State Listen -ErrorAction SilentlyContinue | Select-Object -ExpandProperty OwningProcess)
if ($listeners -notcontains $targetPid) { throw 'Local platform PID record is stale; no unrelated process will be stopped.' }
# A stop signal is read only by our unified server after all active HTTP work can finish.
Set-Content -LiteralPath (Join-Path $runtime 'platform.stop') -Value ([string]$targetPid) -Encoding utf8
for ($attempt=0;$attempt -lt 30;$attempt++) {
    Start-Sleep -Milliseconds 500
    if (-not (Test-Path -LiteralPath $pidFile)) { Write-Host 'RidePlatform stopped cleanly.'; exit 0 }
}
throw 'Requested graceful stop; process is still shutting down. Do not terminate unrelated listeners.'

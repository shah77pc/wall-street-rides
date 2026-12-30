[CmdletBinding()]
param(
    [switch]$Demo,
    [ValidateRange(1024,65535)][int]$Port = 8000,
    [string]$Database,
    [ValidateSet('local','mapbox')][string]$Provider='local',
    [switch]$MapboxTest
)
. (Join-Path $PSScriptRoot 'common.ps1')
$python = Find-ProjectPython
Set-BackendProvider -Provider $Provider -Demo:$Demo -MapboxTest:$MapboxTest
$env:RIDE_DEMO = if ($Demo) { '1' } else { '0' }
if ($Database) { $env:RIDE_DB = [IO.Path]::GetFullPath($Database) }
elseif ($Demo) { $env:RIDE_DB = Join-Path $ProjectRoot 'backend\data\demo.db' }
else { $env:RIDE_DB = Join-Path $ProjectRoot 'backend\data\ride.db' }
if ($Demo) {
    Write-Warning 'Demo accounts enabled; not suitable for real users or payments.'
}
Push-Location -LiteralPath (Join-Path $ProjectRoot 'backend')
try { Invoke-Checked $python @('-m','uvicorn','main:app','--host','127.0.0.1','--port',[string]$Port) }
finally { Pop-Location }





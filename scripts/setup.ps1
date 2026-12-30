[CmdletBinding()]
param([switch]$BackendOnly)
. (Join-Path $PSScriptRoot 'common.ps1')
$backend = Join-Path $ProjectRoot 'backend'
Push-Location -LiteralPath $backend
try {
    $python = Join-Path $backend '.venv\Scripts\python.exe'
    if (-not (Test-Path -LiteralPath $python)) {
        $uv = Get-Command uv -ErrorAction SilentlyContinue
        if ($uv) { Invoke-Checked $uv.Source @('venv','--python','3.13','.venv') }
        else {
            $py = Get-Command py -ErrorAction SilentlyContinue
            if ($py) { Invoke-Checked $py.Source @('-3','-m','venv','.venv') }
            else {
                $globalPython = Get-Command python -ErrorAction SilentlyContinue
                if (-not $globalPython) { throw 'Python 3.11+ or uv is required.' }
                Invoke-Checked $globalPython.Source @('-m','venv','.venv')
            }
        }
    }
    $uv = Get-Command uv -ErrorAction SilentlyContinue
    if ($uv) { Invoke-Checked $uv.Source @('pip','install','--python',$python,'-r','requirements.txt') }
    else { Invoke-Checked $python @('-m','pip','install','-r','requirements.txt') }
}
finally { Pop-Location }
if (-not $BackendOnly) {
    $flutter = Find-Flutter
    foreach ($part in @('packages/wall_street_design','packages/ride_maps') + @(Get-ChildItem -LiteralPath (Join-Path $ProjectRoot 'apps') -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'pubspec.yaml') } | ForEach-Object { 'apps/'+$_.Name })) {
        $dir = Join-Path $ProjectRoot $part
        if (-not (Test-Path -LiteralPath (Join-Path $dir 'pubspec.yaml'))) { throw "Missing Flutter package: $part" }
        Push-Location -LiteralPath $dir
        try { Invoke-Checked $flutter @('pub','get') }
        finally { Pop-Location }
    }
}
Write-Host 'Setup complete. See README.md for next steps.'



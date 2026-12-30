$ErrorActionPreference = 'Stop'
$ProjectRoot = Split-Path -Parent $PSScriptRoot
function Find-Flutter {
    $installed = Join-Path $env:USERPROFILE 'flutter\bin\flutter.bat'
    if (Test-Path -LiteralPath $installed) { return $installed }
    $command = Get-Command flutter -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }
    throw 'Flutter SDK not found. Install Flutter or put flutter on PATH.'
}
function Find-ProjectPython {
    $python = Join-Path $ProjectRoot 'backend\.venv\Scripts\python.exe'
    if (-not (Test-Path -LiteralPath $python)) { throw 'Missing backend virtual environment. Run .\scripts\setup.ps1 first.' }
    return $python
}
function Invoke-Checked {
    param([string]$Program, [string[]]$Arguments)
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Program exited with $LASTEXITCODE" }
}

function Get-MapboxPublicToken { throw 'This published source preview ships offline only; no provider artwork or token config is bundled.' }
function Get-ProviderArguments {
    param([ValidateSet('local','mapbox')][string]$Provider='local', [switch]$Demo, [switch]$MapboxPermanentGeocoding,[switch]$MapboxTest)
    if ($Provider -eq 'local') {
        if($MapboxTest){throw 'MapboxTest requires -Provider mapbox.'}
        return @()
    }
    if ($Demo -and -not $MapboxTest) { throw 'Demo uses offline maps by default. Live metered maps require explicit -Provider mapbox -MapboxTest.' }
    if ($MapboxTest -and (-not $Demo -or $MapboxPermanentGeocoding)) { throw 'MapboxTest is synthetic demo only and cannot enable permanent geocoding.' }
    $token=Get-MapboxPublicToken
    $permanent=if($MapboxPermanentGeocoding){'true'}else{'false'}
    $testFlag=if($MapboxTest){'true'}else{'false'}
    return @('--dart-define=MAP_PROVIDER=mapbox','--dart-define=MAPBOX_STYLE_ID=dark-v11',"--dart-define=MAPBOX_PUBLIC_TOKEN=$token","--dart-define=MAPBOX_PERMANENT_GEOCODING=$permanent","--dart-define=MAPBOX_TEST_MODE=$testFlag")
}
function Set-BackendProvider {
    param([ValidateSet('local','mapbox')][string]$Provider='local',[switch]$Demo,[switch]$MapboxTest)
    if($Demo){
        $env:RIDE_ROUTING_URL=''
        Remove-Item Env:RIDE_SERVICE_ZONES_JSON,Env:RIDE_SERVICE_ZONES_FILE -ErrorAction SilentlyContinue
        if($Provider -eq 'mapbox' -and $MapboxTest){$env:RIDE_MAPBOX_PUBLIC_TOKEN=Get-MapboxPublicToken}
        elseif($Provider -eq 'local' -and -not $MapboxTest){$env:RIDE_MAPBOX_PUBLIC_TOKEN=''}
        else{throw 'Live metered demo maps require -Provider mapbox -MapboxTest.'}
    }elseif($Provider -eq 'mapbox'){
        if($MapboxTest){throw 'MapboxTest requires -Demo.'}
        if($env:RIDE_ROUTING_URL){throw 'Choose one routing backend: RIDE_ROUTING_URL or Mapbox provider.'}
        $env:RIDE_MAPBOX_PUBLIC_TOKEN=Get-MapboxPublicToken
    }else{$env:RIDE_MAPBOX_PUBLIC_TOKEN=''}
}
function Get-PlatformApps {
    param([switch]$Expanded)
    $names=@('rider','driver','admin')
    if($Expanded){
        $names+=@('fleet','finance','operations','courier','merchant')
        if(Test-Path -LiteralPath (Join-Path $ProjectRoot 'apps\business\pubspec.yaml')){$names+='business'}
    }
    return $names
}



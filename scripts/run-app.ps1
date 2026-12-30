[CmdletBinding()]
param(
    [Parameter(Mandatory,Position=0)][ValidateSet('rider','driver','admin','fleet','finance','operations','courier','business','merchant')][string]$App,
    [string]$Device = 'chrome',
    [string]$ApiOrigin,
    [switch]$Demo,
    [ValidateSet('local','mapbox')][string]$Provider='local',
    [switch]$MapboxPermanentGeocoding,
    [switch]$MapboxTest
)
. (Join-Path $PSScriptRoot 'common.ps1')
$flutter = Find-Flutter
if (-not $ApiOrigin) {
    $ApiOrigin = if ($Device -like 'emulator-*' -or $Device -eq 'android') { 'http://10.0.2.2:8000' } else { 'http://127.0.0.1:8000' }
}
$ApiOrigin = $ApiOrigin.TrimEnd('/')
$port = @{rider=8101;driver=8102;admin=8103;fleet=8104;finance=8105;operations=8106;courier=8107;business=8108;merchant=8109}[$App]
# Adopt the explicit app options and keep the two possible URL forms separate.
$argsList = @('run','-d',$Device,"--dart-define=RIDE_API_BASE=$ApiOrigin/api/v1","--dart-define=API_BASE=$ApiOrigin/api/v1","--dart-define=API_BASE_URL=$ApiOrigin/api/v1","--dart-define=RIDE_API_ORIGIN=$ApiOrigin")
$argsList += @(Get-ProviderArguments -Provider $Provider -Demo:$Demo -MapboxPermanentGeocoding:$MapboxPermanentGeocoding -MapboxTest:$MapboxTest)
if ($Demo) { $argsList += @('--dart-define=DEMO_MODE=true','--dart-define=RIDE_DEMO_MODE=true') }
if ($Device -in @('chrome','edge','web-server')) {
    $argsList += @('--web-hostname','127.0.0.1','--web-port',[string]$port)
}
Push-Location -LiteralPath (Join-Path $ProjectRoot "apps/$App")
try { Invoke-Checked $flutter $argsList }
finally { Pop-Location }








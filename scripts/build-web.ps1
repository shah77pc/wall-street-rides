[CmdletBinding()]
param([switch]$Demo,[string]$ApiOrigin='http://127.0.0.1:8000',[ValidateSet('local','mapbox')][string]$Provider='local',[switch]$MapboxPermanentGeocoding,[switch]$Expanded,[switch]$MapboxTest)
. (Join-Path $PSScriptRoot 'common.ps1')
$flutter=Find-Flutter
$origin=$ApiOrigin.TrimEnd('/')
$demoValue=if($Demo){'true'}else{'false'}
$providerArgs=@(Get-ProviderArguments -Provider $Provider -Demo:$Demo -MapboxPermanentGeocoding:$MapboxPermanentGeocoding -MapboxTest:$MapboxTest)
foreach($app in @(Get-PlatformApps -Expanded:$Expanded)){
    if($Provider -eq 'mapbox' -and $app -notin @('rider','driver','courier')){continue}
    $variant=if($Provider -eq 'mapbox'){'web-mapbox'}else{'web'}
    Push-Location -LiteralPath (Join-Path $ProjectRoot "apps/$app")
    try{
        Invoke-Checked $flutter (@('build','web','--no-pub','--no-web-resources-cdn','--output',('build/'+$variant),"--dart-define=RIDE_API_BASE=$origin/api/v1","--dart-define=API_BASE=$origin/api/v1","--dart-define=DEMO_MODE=$demoValue","--dart-define=RIDE_DEMO_MODE=$demoValue") + $providerArgs)
    }finally{Pop-Location}
}
if($Provider -eq 'mapbox'){
    $runtime=Join-Path $ProjectRoot '.runtime'; New-Item -ItemType Directory -Path $runtime -Force|Out-Null
    $apps=@(Get-PlatformApps -Expanded:$Expanded | Where-Object {$_ -in @('rider','driver','courier')})
    @{provider='mapbox';demo=[bool]$Demo;mapbox_test=[bool]$MapboxTest;permanent_geocoding=[bool]$MapboxPermanentGeocoding;apps=$apps;built_at=[DateTimeOffset]::Now.ToString('o')} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $runtime 'mapbox-build.json') -Encoding utf8
    Write-Host 'Mapbox-enabled artifacts are separate under build/web-mapbox; no live request was made by compiling.'
}else{Write-Host 'Offline artifacts are in each selected apps/<role>/build/web.'}





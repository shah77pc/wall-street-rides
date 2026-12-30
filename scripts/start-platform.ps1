[CmdletBinding()]
param([switch]$Demo,[string]$Database,[switch]$Build,[ValidateSet('local','mapbox')][string]$Provider='local',[switch]$MapboxPermanentGeocoding,[switch]$Expanded,[switch]$MapboxTest)
. (Join-Path $PSScriptRoot 'common.ps1')
if($Provider -eq 'mapbox' -and -not $Build){
    $marker=Join-Path $ProjectRoot '.runtime\mapbox-build.json'
    if(-not(Test-Path -LiteralPath $marker)){throw 'Mapbox test bundles are not built. Use explicit -Provider mapbox -Build.'}
    $metadata=Get-Content -LiteralPath $marker -Raw|ConvertFrom-Json
    if([bool]$metadata.demo -ne [bool]$Demo -or [bool]$metadata.mapbox_test -ne [bool]$MapboxTest -or [bool]$metadata.permanent_geocoding -ne [bool]$MapboxPermanentGeocoding){throw 'Mapbox bundle mode mismatch. Rebuild the requested mode explicitly.'}
    foreach($app in @(Get-PlatformApps -Expanded:$Expanded|Where-Object{$_ -in @('rider','driver','courier')})){
        if($app -notin $metadata.apps -or -not(Test-Path -LiteralPath (Join-Path $ProjectRoot "apps/$app/build/web-mapbox/main.dart.js"))){throw "Mapbox web artifact missing for $app; rebuild first."}
    }
}
if($Build){& (Join-Path $PSScriptRoot 'build-web.ps1') -Demo:$Demo -Provider $Provider -MapboxPermanentGeocoding:$MapboxPermanentGeocoding -Expanded:$Expanded -MapboxTest:$MapboxTest}
Set-BackendProvider -Provider $Provider -Demo:$Demo -MapboxTest:$MapboxTest
$python=Find-ProjectPython
$paramsList=@((Join-Path $PSScriptRoot 'serve-platform.py'))
if($Demo){$paramsList+='--demo'}
if($Expanded){$paramsList+='--expanded'}
if($Provider -eq 'mapbox'){$paramsList+='--mapbox-web'}
if($MapboxTest){$paramsList+='--mapbox-test'}
if($Database){$paramsList+=@('--database',$Database)}
Invoke-Checked $python $paramsList







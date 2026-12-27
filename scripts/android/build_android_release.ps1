param(
    [string]$MetadataPath = '.tools/release/public-metadata.json',
    [ValidateSet('apk','appbundle')][string]$Format = 'apk',
    [ValidateSet('standalone','vivo','disabled')][string]$UpdateChannel = 'disabled',
    [switch]$CheckOnly
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
if (-not [IO.Path]::IsPathRooted($MetadataPath)) { $MetadataPath = Join-Path $projectRoot $MetadataPath }
$defines = Join-Path $projectRoot 'artifacts/release-prep/release-defines.json'
& python (Join-Path $PSScriptRoot '../release/release_preflight.py') --metadata $MetadataPath --weekly (Join-Path $projectRoot 'config/weekly-content.json') --output $defines
if ($LASTEXITCODE -ne 0) { throw 'Release public metadata is incomplete. No build started.' }
foreach ($name in @('HL_KEYSTORE','HL_STORE_PASSWORD','HL_KEY_ALIAS','HL_KEY_PASSWORD')) {
    if (-not [Environment]::GetEnvironmentVariable($name)) { throw "Missing private signing environment variable: $name" }
}
if (-not [IO.Path]::IsPathRooted($env:HL_KEYSTORE) -or -not (Test-Path -LiteralPath $env:HL_KEYSTORE -PathType Leaf)) { throw 'HL_KEYSTORE must be an existing absolute path.' }
if ($CheckOnly) { Write-Host 'Preflight passed. No build, installation or publication performed.'; exit 0 }
$buildRoot = & (Join-Path $PSScriptRoot 'prepare_android_build_workspace.ps1') -ProjectRoot $projectRoot
# Merge the standalone provider into the isolated release manifest only.
if ($UpdateChannel -eq 'standalone') {
    $app = Join-Path $buildRoot 'android/app/src'
    $manifest = Join-Path $app 'pnvs/AndroidManifest.xml'
    [xml]$carrier = Get-Content -Raw -LiteralPath $manifest
    [xml]$update = Get-Content -Raw -LiteralPath (Join-Path $app 'standalone/AndroidManifest.xml')
    $permission = $carrier.ImportNode($update.SelectSingleNode('/manifest/uses-permission'), $true)
    [void]$carrier.manifest.InsertBefore($permission, $carrier.manifest.application)
    [void]$carrier.manifest.application.AppendChild($carrier.ImportNode($update.manifest.application.provider, $true))
    $carrier.Save($manifest)
}
$previousCarrier = $env:HL_PNVS_RELEASE_DIR
$env:HL_PNVS_RELEASE_DIR = Join-Path $projectRoot 'artifacts/pnvs'
$previousUpdateChannel = $env:HL_ANDROID_UPDATE_CHANNEL
$env:HL_ANDROID_UPDATE_CHANNEL = $UpdateChannel
Push-Location $buildRoot
try {
    # Let Flutter regenerate the release registrant without dev-only plugins.
    & (Join-Path $PSScriptRoot '../shared/invoke_logged_flutter.ps1') -ProjectRoot $projectRoot -WorkingDirectory $buildRoot -Name 'android-release-build' -FlutterArguments @('build',$Format,'--release','--pub','--dart-define=WORKSHOP_HTTPS=true',"--dart-define-from-file=$defines")
    if ($LASTEXITCODE -ne 0) { throw 'Release build failed.' }
    if ((Get-FileHash 'pubspec.lock').Hash -ne (Get-FileHash (Join-Path $projectRoot 'flutter_app/pubspec.lock')).Hash) {
        throw 'Release dependency lockfile changed.'
    }
} finally {
    Pop-Location
    $env:HL_ANDROID_UPDATE_CHANNEL = $previousUpdateChannel
    $env:HL_PNVS_RELEASE_DIR = $previousCarrier
}
. (Join-Path $projectRoot 'android-env.ps1')
$stagingDirectory = Join-Path $androidToolRoot 'horizon-artifacts'
New-Item -ItemType Directory -Path $stagingDirectory -Force | Out-Null
if ($Format -eq 'apk') {
    $source = Join-Path $buildRoot 'build/app/outputs/flutter-apk/app-release.apk'
    $destination = Join-Path $stagingDirectory 'horizon-link-release.apk'
    Copy-Item -LiteralPath $source -Destination $destination -Force
    $certificate = & (Join-Path $env:ANDROID_HOME 'build-tools/36.0.0/apksigner.bat') verify --verbose --print-certs $destination
    if ($LASTEXITCODE -ne 0) { throw 'APK signature verification failed.' }
    if (($certificate -join "`n") -match 'CN=Android Debug') { throw 'Debug certificate detected. Not a production release.' }
    $certificate | Set-Content -LiteralPath (Join-Path $projectRoot 'artifacts/release-prep/signing-certificate.txt')
} else {
    $source = Join-Path $buildRoot 'build/app/outputs/bundle/release/app-release.aab'
    $destination = Join-Path $stagingDirectory 'horizon-link-release.aab'
    Copy-Item -LiteralPath $source -Destination $destination -Force
    & (Join-Path $env:JAVA_HOME 'bin/jarsigner.exe') -verify $destination
    if ($LASTEXITCODE -ne 0) { throw 'AAB signature verification failed.' }
}
Get-FileHash -LiteralPath $destination -Algorithm SHA256 | Format-List
Write-Host "Built and staged: $destination. No installation or store upload performed."

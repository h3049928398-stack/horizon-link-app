# Only client AppID/AppKey; AppSecret must never enter the Android application.
$vivoConfiguration = Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) '.tools/release/vivo-push.json'
if (Test-Path -LiteralPath $vivoConfiguration) {
    $vivoClient = Get-Content -LiteralPath $vivoConfiguration -Raw | ConvertFrom-Json
    if (-not $env:VIVO_PUSH_APP_ID) { $env:VIVO_PUSH_APP_ID = [string]$vivoClient.appId }
    if (-not $env:VIVO_PUSH_APP_KEY) { $env:VIVO_PUSH_APP_KEY = [string]$vivoClient.appKey }
}

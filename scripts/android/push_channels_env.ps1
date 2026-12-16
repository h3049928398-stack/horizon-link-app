# Optional official vendor channels. No account creation or remote registration here.
$pushConfiguration = Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) '.tools/release/push-channels.json'
if (Test-Path -LiteralPath $pushConfiguration) {
    $pushChannels = Get-Content -LiteralPath $pushConfiguration -Raw | ConvertFrom-Json
    foreach ($vendorName in @('xiaomi','huawei','honor','oppo')) {
        $channelConfiguration = $pushChannels.$vendorName
        if (-not $channelConfiguration -or $channelConfiguration.enabled -ne $true) { continue }
        $vendorEnvironment = $vendorName.ToUpperInvariant()
        $enabledName = "HL_PUSH_$vendorEnvironment"
        if (-not [Environment]::GetEnvironmentVariable($enabledName)) {
            [Environment]::SetEnvironmentVariable($enabledName, '1', 'Process')
        }
        $inputNames = @{
            appId='PUSH_APP_ID'; appKey='PUSH_APP_KEY'; appSecret='PUSH_APP_SECRET'
            sdkPath='SDK_PATH'; sdkVersion='SDK_VERSION'; sdkSha256='SDK_SHA256'; configFile='CONFIG_FILE'
        }
        foreach ($fieldName in $inputNames.Keys) {
            $value = [string]$channelConfiguration.$fieldName
            if (-not $value) { continue }
            $environmentName = "HL_${vendorEnvironment}_$($inputNames[$fieldName])"
            if (-not [Environment]::GetEnvironmentVariable($environmentName)) {
                if ($fieldName -in @('sdkPath','configFile') -and -not [IO.Path]::IsPathRooted($value)) {
                    $value = [IO.Path]::GetFullPath((Join-Path (Split-Path $pushConfiguration -Parent) $value))
                }
                [Environment]::SetEnvironmentVariable($environmentName, $value, 'Process')
            }
        }
    }
}

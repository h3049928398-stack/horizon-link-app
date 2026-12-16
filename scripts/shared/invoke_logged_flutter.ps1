param(
    [Parameter(Mandatory=$true)][string]$ProjectRoot,
    [Parameter(Mandatory=$true)][string]$WorkingDirectory,
    [Parameter(Mandatory=$true)][string]$Name,
    [Parameter(Mandatory=$true)][string[]]$FlutterArguments
)
$ErrorActionPreference = 'Stop'
$previousWrapper = $env:HL_LOG_FLUTTER_WRAPPER
$previousArguments = $env:HL_LOG_FLUTTER_ARGUMENTS
$commandExit = 1
try {
    $env:HL_LOG_FLUTTER_WRAPPER = Join-Path $ProjectRoot 'flutter.ps1'
    $env:HL_LOG_FLUTTER_ARGUMENTS = ConvertTo-Json -Compress -InputObject $FlutterArguments
    $runner = Join-Path $ProjectRoot 'scripts/shared/check_log.py'
    $shell = (Get-Command pwsh -ErrorAction Stop).Source
    $command = '& $env:HL_LOG_FLUTTER_WRAPPER -FlutterArguments (ConvertFrom-Json $env:HL_LOG_FLUTTER_ARGUMENTS); exit $LASTEXITCODE'
    & python $runner --name $Name --cwd $WorkingDirectory -- $shell -NoProfile -Command $command
    $commandExit = $LASTEXITCODE
} finally {
    $env:HL_LOG_FLUTTER_WRAPPER = $previousWrapper
    $env:HL_LOG_FLUTTER_ARGUMENTS = $previousArguments
}
$global:LASTEXITCODE = $commandExit

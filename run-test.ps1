[CmdletBinding()]
param(
    [ValidateSet('emulator', 'phone')] [string]$Device,
    [ValidateSet('all', 'cart-total', 'login-logout', 'product-rating', 'webview')] [string]$Flow = 'all',
    [switch]$List
)

$ErrorActionPreference = 'Stop'
# Show the shortcuts without connecting to a device.
if ($List -or !$Device) {
    'Usage  .\run-test.ps1 <emulator|phone> [flow]'
    '  all            Run all four tests (default)'
    '  cart-total     Check zero quantity, the cart badge and the total'
    '  login-logout   Sign in with the demo user and verify logout'
    '  product-rating Verify the backpack review confirmation'
    '  webview        Load Selenium and return to the catalog'
    return
}

# GitHub Actions can supply device settings without a local .env file.
$settings = @{}
$envFile = Join-Path $PSScriptRoot '.env'
if (Test-Path -LiteralPath $envFile) {
    switch -Regex -File $envFile {
        '^\s*(EMULATOR_ID|PHONE_ID|MAESTRO_PATH)\s*=\s*(.+)$' { $settings[$Matches[1]] = $Matches[2].Trim() }
    }
}
foreach ($name in 'EMULATOR_ID','PHONE_ID','MAESTRO_PATH') {
    $value = [Environment]::GetEnvironmentVariable($name)
    if ($value) { $settings[$name] = $value }
}

# Check the device type before starting Maestro.
$key = $Device.ToUpperInvariant() + '_ID'
$serial = $settings[$key]
if (!$serial -or (($serial -like 'emulator-*') -ne ($Device -eq 'emulator'))) {
    throw "Set $key in .env or the environment using adb devices."
}

# Use a local Maestro install if one is specified, otherwise use PATH.
$maestro = if ($settings.MAESTRO_PATH) { $settings.MAESTRO_PATH } else { 'maestro' }

# Keep this run's report, screenshots and logs together.
$run = Join-Path $PSScriptRoot "artifacts/runs/$Device-$(Get-Date -Format 'yyyyMMdd-HHmmss-fff')"
New-Item -ItemType Directory -Path $run | Out-Null
$report = Join-Path $run 'maestro.html'

# A single flow uses its Maestro tag. The full suite needs no filter.
$filter = @()
if ($Flow -ne 'all') { $filter += "--include-tags=$($Flow.ToLowerInvariant())" }
Write-Host "Running $Flow on $Device"
& $maestro test --device $serial @filter --format html-detailed --output $report `
    --test-output-dir $run --debug-output $run --flatten-debug-output "$PSScriptRoot/.maestro"

# Generate both reports after failed tests too. Preserve Maestro's exit code.
$result = $LASTEXITCODE
try {
    $flows = @(& "$PSScriptRoot/scripts/read-steps.ps1" -Run $run -ExitCode $result)
    & "$PSScriptRoot/scripts/format-report.ps1" -Run $run -Device $Device -Flows $flows
    & "$PSScriptRoot/scripts/allure-report.ps1" -Run $run -Device $Device -Flows $flows
} catch {
    Write-Warning "Reporting failed. $_ See the run files in $run"
    if ($result -eq 0) { exit 1 }
}
exit $result

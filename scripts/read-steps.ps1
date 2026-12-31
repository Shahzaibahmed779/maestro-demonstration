param([string]$Run, [int]$ExitCode)

$ErrorActionPreference = 'Stop'
$controls = @{
    productRV = 'the product list'
    productIV = 'Product image'
    menuIV = 'View menu'
    loginBtn = 'Login'
    urlET = 'URL field'
    goBtn = 'Go To Site'
    minusIV = 'Decrease item quantity'
    plusIV = 'Increase item quantity'
    cartRL = 'View cart'
    cartBt = 'Add to cart'
    cartTV = 'the cart badge'
    noTV = 'the quantity'
    priceTV = 'the price'
    totalPriceTV = 'the cart total'
}

function Get-ElementLabel($Selector) {
    $id = [string]$Selector.idRegex
    $name = $controls[$id]
    $text = ([string]$Selector.textRegex).Replace('\$\s*', '$').Replace('\.', '.')
    if ($name -and $text -and $name -ne $text) { return "$name is $text" }
    if ($text) { $name = "'$text'" }
    if (!$name) { $name = $id }
    if ($Selector.leftOf) { return "$name is left of $(Get-ElementLabel $Selector.leftOf)" }
    if ($null -eq $Selector.enabled) { return $name }
    if ($Selector.enabled) { return "$name is enabled" }
    "$name is disabled"
}

function Get-StepLabel($Command) {
    $key = $Command.PSObject.Properties.Name | Select-Object -First 1
    $value = $Command.$key
    if ($value.label) { return $value.label }
    switch ($key) {
        'launchAppCommand'       { 'Launch the demo app' }
        'tapOnElement'           { "Tap $(Get-ElementLabel $value.selector)" }
        'inputTextCommand'       { 'Enter text' } # Never copy typed values into reports.
        'hideKeyboardCommand'    { 'Hide the keyboard' }
        'scrollUntilVisible'     { "Scroll to $(Get-ElementLabel $value.selector)" }
        'takeScreenshotCommand'  { "Capture screenshot ($($value.path -replace '_',' '))" }
        'assertConditionCommand' {
            if ($value.condition.notVisible) { return "Verify $(Get-ElementLabel $value.condition.notVisible) is hidden" }
            if (!$value.condition.visible) { return 'Check condition' }
            $target = Get-ElementLabel $value.condition.visible
            if ($value.timeout) { return "Wait for $target" }
            "Verify $target"
        }
        'runFlowCommand'         { "Run subflow '$($value.config.name)'" }
        default { ($key -replace 'Command$', '') -creplace '([a-z])([A-Z])', '$1 $2' }
    }
}

# Read each native flow once. Its duration includes setup and nested actions.
$native = [IO.File]::ReadAllText((Join-Path $Run 'maestro.html'))
$pattern = 'Status: (?<status>SUCCESS|ERROR|SKIPPED)<br>Duration: (?<duration>[^<]+)<br>Start Time: <time datetime="(?<start>[^"]+)"[^<]*</time><br>File Name: (?<file>[^<]+)'
$results = @{}
foreach ($row in [regex]::Matches($native, $pattern)) {
    $file = [Net.WebUtility]::HtmlDecode($row.Groups['file'].Value)
    $results[$file] = $row.Groups
}
$logs = @(Get-ChildItem -LiteralPath $Run -Directory | Get-ChildItem -Filter commands.json -File)
if (!$logs.Count -or $logs.Count -ne $results.Count) { throw 'Incomplete flow logs. Check maestro.html.' }

$statuses = @{ COMPLETED='passed'; FAILED='failed'; SKIPPED='skipped'; WARNED='broken' }
$flows = foreach ($log in $logs) {
    $commands = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($log.FullName))
    $file = $commands.command.defineVariablesCommand.env.MAESTRO_FILENAME | Select-Object -First 1
    $config = ($commands | Where-Object { !$_.metadata.depth }).command.applyConfigurationCommand.config | Select-Object -First 1
    $result = $results[[string]$file]
    if (!$result) { throw "Missing Maestro result for $($log.Directory.Name)" }
    $results.Remove($file)

    $steps = foreach ($entry in ($commands | Sort-Object { [long]$_.metadata.sequenceNumber })) {
        $meta = $entry.metadata
        $status = $statuses[[string]$meta.status]
        if (!$status) { $status = 'broken' }
        # Skip successful setup metadata and subflow wrappers, keeping their actions and any failures.
        $cmd = $entry.command
        $internal = $cmd.defineVariablesCommand -or $cmd.applyConfigurationCommand -or $cmd.runFlowCommand
        if ($internal -and $status -eq 'passed') { continue }
        [pscustomobject]@{
            Name = Get-StepLabel $cmd
            Status = $status
            Start = [long]$meta.timestamp
            Stop = [long]$meta.timestamp + [long]$meta.duration
            Error = [string]$meta.error.message
        }
    }
    $status = if ($steps.Status -contains 'failed') { 'failed' }
              elseif ($steps.Status -contains 'broken') { 'broken' }
              elseif ($steps.Status -contains 'passed') { 'passed' }
              else { 'skipped' }
    $failed = $status -in 'failed','broken'
    if (($result['status'].Value -eq 'ERROR') -ne $failed) { throw "Maestro status mismatch for $file" }
    $start = [DateTimeOffset]::Parse($result['start'].Value).ToUnixTimeMilliseconds()
    $stop = if ($result['duration'].Value -match '^(?:(\d+)m )?([\d.]+)s$') {
        $start + [long](([int]$Matches[1] * 60 + [double]$Matches[2]) * 1000)
    } else { ($steps | Measure-Object Stop -Maximum).Maximum }
    $captures = Join-Path $log.DirectoryName 'screenshots'
    [pscustomobject]@{
        Name = if ($config.name) { $config.name } else { $log.Directory.Name }
        Tag = $config.tags | Select-Object -First 1
        Status = $status
        Start = $start
        Stop = $stop
        Steps = @($steps)
        Error = ($steps | Where-Object Error | Select-Object -Last 1).Error
        Images = @(if ($failed -and (Test-Path -LiteralPath $captures)) {
            Get-ChildItem -LiteralPath $captures -Filter '*.png' -File | Sort-Object Name
        })
    }
}
if ($ExitCode -and !($flows | Where-Object { $_.Status -in 'failed','broken' })) { throw 'Maestro failed without a recorded failure.' }
$flows | Sort-Object Start

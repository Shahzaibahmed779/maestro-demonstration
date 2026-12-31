param(
    [Parameter(Mandatory)] [string]$Run,
    [Parameter(Mandatory)] [object[]]$Flows,
    [Parameter(Mandatory)] [string]$Device
)

$ErrorActionPreference = 'Stop'
$results = Join-Path $Run 'allure-results'
$output = Join-Path $Run 'allure-report'
if (Test-Path -LiteralPath $results) { throw "Results already exist in $results" }
New-Item -ItemType Directory -Path $results | Out-Null

# Allure uses millisecond timestamps and one result file per flow.
function ConvertTo-AllureStep($Step) {
    $item = @{
        name = $Step.Name
        status = $Step.Status
        stage = 'finished'
        start = $Step.Start
        stop = $Step.Stop
    }
    if ($Step.Error) { $item.statusDetails = @{ message = $Step.Error } }
    $item
}

foreach ($flow in $Flows) {
    $test = ConvertTo-AllureStep $flow
    $test.uuid = [guid]::NewGuid().ToString()
    $test.fullName = "Android shopping / $($flow.Name)"
    $test.historyId = "$Device/$($flow.Name)"
    $test.labels = @(
        @{ name = 'suite'; value = 'Android shopping' }
        @{ name = 'framework'; value = 'Maestro' }
        if ($flow.Tag) { @{ name = 'tag'; value = $flow.Tag } }
    )
    $test.parameters = @(@{ name = 'Device'; value = $Device })
    $test.steps = @(foreach ($step in $flow.Steps) { ConvertTo-AllureStep $step })
    $test.attachments = @(foreach ($image in $flow.Images) {
        $source = "$([guid]::NewGuid())-attachment.png"
        Copy-Item -LiteralPath $image.FullName -Destination (Join-Path $results $source)
        @{ name = $image.BaseName; source = $source; type = 'image/png' }
    })
    $path = Join-Path $results "$($test.uuid)-result.json"
    [IO.File]::WriteAllText($path, ($test | ConvertTo-Json -Depth 8))
}

# Use the project-local CLI on Windows and Linux. No report server is required.
$bin = Join-Path $PSScriptRoot '../node_modules/.bin'
$cli = if ($env:OS -eq 'Windows_NT') { Join-Path $bin 'allure.cmd' } else { Join-Path $bin 'allure' }
if (!(Test-Path -LiteralPath $cli)) { throw 'Run npm ci in the demo folder to install Allure.' }
& $cli generate $results --single-file -o $output
$index = Join-Path $output 'index.html'
if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $index)) { throw 'Allure generation failed.' }
Write-Host "Allure report saved to $index"

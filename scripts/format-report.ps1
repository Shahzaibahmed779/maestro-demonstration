param(
    [Parameter(Mandatory)] [string]$Run,
    [Parameter(Mandatory)] [ValidateSet("phone","emulator")] [string]$Device,
    [Parameter(Mandatory)] [object[]]$Flows
)

$ErrorActionPreference = 'Stop'

function Encode-Text($Value) { [Net.WebUtility]::HtmlEncode([string]$Value) }
function Format-TimeSpan($Item) {
    $ms = $Item.Stop - $Item.Start
    if ($ms -lt 1000) { return "$ms ms" }
    '{0:0.00} s' -f ($ms / 1000)
}

function Get-Badge($Status) {
    $labels = @{ passed='Passed'; failed='Failed'; broken='Incomplete'; skipped='Skipped' }
    "<span class='badge $Status'>$($labels[$Status])</span>"
}

function Save-Page($Path, $Title, $Caption, $Headers, $Rows, $Failure) {
    $heading = Encode-Text $Title
    $html = @"
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>$heading</title>
<style>
*{box-sizing:border-box}
body{background:#f4f6fa;color:#192c43;font:15px/1.5 system-ui,sans-serif;margin:0}
main{max-width:1120px;margin:auto;padding:clamp(16px,5vw,60px) 22px}
nav{display:flex;justify-content:space-between;gap:12px;color:#48627d;font-weight:600}
h1{font-size:clamp(24px,3vw,34px);line-height:1.2;max-width:900px;margin:28px 0 12px;letter-spacing:-.02em}
h2{font-size:20px;margin-top:28px}
p{margin:8px 0;color:#526780}
a{color:#1754a4;text-underline-offset:3px;font-weight:600}
.frame{margin-top:24px;overflow:auto;background:white;border-radius:12px;border:1px solid #dbe2eb}
table{border-collapse:collapse;width:100%;text-align:left;min-width:630px}
th,td{padding:14px 18px;font-variant-numeric:tabular-nums;white-space:nowrap}
th{background:#eaf0f7;color:#475d75;font-size:13px}
td{border-top:1px solid #e4e9ef}
.action{width:100%;white-space:normal;overflow-wrap:anywhere}
th:last-child,td:last-child{text-align:right}
.badge{display:inline-block;border-radius:6px;background:#edf1f6;color:#48596d;font-size:13px;font-weight:650;padding:4px 10px}
.passed{color:#14613e;background:#dcf6e8}
.failed,.broken{color:#982334;background:#ffe3e7}
tr.error{background:#fff6f7}
pre{white-space:pre-wrap;overflow-wrap:anywhere;padding:16px;border-left:4px solid #b3243c;background:#fff}
details{background:white;padding:12px;margin-top:8px;border:1px solid #dbe2eb;border-radius:8px}
summary{cursor:pointer;font-weight:600}
img{max-width:100%;max-height:75vh;display:block;margin:12px auto}
</style>
</head>
<body><main>
<nav><span>Sauce Labs My Demo App</span><span>$Device &middot; $started</span></nav>
<h1>$heading</h1>
<p>$Caption</p>
$Failure
<div class="frame"><table>
<thead><tr><th>$($Headers -join '</th><th>')</th></tr></thead>
<tbody>$($Rows -join [Environment]::NewLine)</tbody>
</table></div>
</main></body>
</html>
"@
    [IO.File]::WriteAllText($Path, $html)
}

function Get-FailureSection($Flow) {
    if ($Flow.Status -notin 'failed','broken') { return }
    '<h2>Failure details</h2>'
    if ($Flow.Error) { "<pre>$(Encode-Text $Flow.Error)</pre>" }
    if (!$Flow.Images.Count) { '<p>No failure screenshot was captured.</p>' }
    foreach ($image in $Flow.Images) {
        $label = Encode-Text $image.BaseName
        $data = [Convert]::ToBase64String([IO.File]::ReadAllBytes($image.FullName))
        "<details><summary>Failure screenshot &middot; $label</summary><img alt='$label' src='data:image/png;base64,$data'></details>"
    }
}

$started = [DateTimeOffset]::FromUnixTimeMilliseconds($Flows[0].Start).ToString('dd MMM yyyy HH:mm:ss UTC')
$details = Join-Path $Run 'details'
New-Item -ItemType Directory -Path $details -Force | Out-Null

# Relative links keep the summary and its detail pages portable.
$number = 0
$rows = foreach ($flow in $Flows) {
    $number++
    $file = "flow-$number.html"
    $badge = Get-Badge $flow.Status
    $duration = Format-TimeSpan $flow
    $index = 0
    $steps = foreach ($step in $flow.Steps) {
        $index++
        $class = if ($step.Status -in 'failed','broken') { 'error' } else { '' }
        "<tr class='$class'><td>$index</td><td class='action'>$(Encode-Text $step.Name)</td><td>$(Get-Badge $step.Status)</td><td>$(Format-TimeSpan $step)</td></tr>"
    }
    $caption = "<a href='../report.html'>Back to summary</a> &nbsp; $badge &nbsp; $duration &middot; $index steps"
    $headers = 'Step','Action','Status','Duration'
    Save-Page (Join-Path $details $file) $flow.Name $caption $headers $steps (Get-FailureSection $flow)
    "<tr><td class='action'>$(Encode-Text $flow.Name)</td><td>$badge</td><td>$duration</td><td><a href='details/$file'>Open detailed report</a></td></tr>"
}

$counts = foreach ($group in ($Flows | Group-Object Status)) { "$($group.Count) $($group.Name)" }
$path = Join-Path $Run 'report.html'
$caption = "$($Flows.Count) total &middot; $($counts -join ' &middot; ')"
Save-Page $path 'Test summary' $caption @('Test','Result','Duration','Details') $rows
Write-Host "HTML summary saved to $path"

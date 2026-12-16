# Disables (or with -Undo, enables again) the apps listed in scripts\debloat\<brand>.txt on the TV adb is
# connected to. Apps in the group "keep" are always enabled. On Xiaomi it first sets up Simple Home (group "setup").
# Usage:
# scripts\debloat.ps1 <brand> [-Undo] [-Skip group,group] [-Serial host:port]
param(
    [Parameter(Mandatory = $true)][string]$Brand,
    [switch]$Undo,
    [string]$Skip = "",
    [string]$Serial = ""
)
$list = Join-Path $PSScriptRoot "debloat\$Brand.txt"
if (-not (Test-Path $list)) {
    $brands = (Get-ChildItem (Join-Path $PSScriptRoot "debloat") -Filter *.txt | ForEach-Object { $_.BaseName }) -join "|"
    Write-Error "usage: debloat.ps1 <$brands> [-Undo] [-Skip group,group] [-Serial host:port]"
    exit 1
}
$skipped = $Skip -split ","
$adb = @()
if ($Serial) { $adb = @("-s", $Serial) }
function Step($what) {
    $out = & adb @adb shell @args 2>&1 | Select-Object -Last 1
    if (-not $out) { $out = "done" }
    "{0,-20} {1,-45} {2}" -f "setup", $what, $out
}
# The Xiaomi build of Simple Home is only the home with these: see docs/debloat.md.
if ($Brand -eq "xiaomi" -and -not $Undo -and $skipped -notcontains "setup") {
    $p = "com.ts.launcher"; $c = "com.ts.launcher/com.simplehometv"
    & adb @adb shell pm path $p *> $null
    if ($LASTEXITCODE -eq 0) {
        Step "secure settings permission" pm grant $p android.permission.WRITE_SECURE_SETTINGS
        Step "usage access" appops set $p GET_USAGE_STATS allow
        Step "notification listener" cmd notification allow_listener "$c.RevivalListener"
        Step "home button service" settings put secure enabled_accessibility_services "$c.HomeButton"
        Step "accessibility on" settings put secure accessibility_enabled 1
        Step "screensaver" settings put secure screensaver_components "$c.Screensaver"
    } else {
        "{0,-20} {1,-45} {2}" -f "setup", $p, "skipped: install simple-home-tv-xiaomi first"
    }
    $ime = "org.liskovsoft.androidtv.rukeyboard/com.liskovsoft.leankeyboard.ime.LeanbackImeService"
    & adb @adb shell pm path org.liskovsoft.androidtv.rukeyboard *> $null
    if ($LASTEXITCODE -eq 0) {
        Step "LeanKey keyboard on" ime enable $ime
        Step "LeanKey keyboard default" ime set $ime
    } else {
        "{0,-20} {1,-45} {2}" -f "setup", "LeanKey keyboard", "skipped: not installed"
    }
}
$group = ""
foreach ($raw in Get-Content $list) {
    $line = $raw.Trim()
    if ($line -eq "" -or $line.StartsWith("#")) { continue }
    if ($line -match '^\[(.+)\]$') { $group = $Matches[1]; continue }
    if ($skipped -contains $group) { continue }
    if ($line -eq "com.mitv.tvhome" -and -not $Undo) {
        & adb @adb shell pm path com.ts.launcher *> $null
        if ($LASTEXITCODE -ne 0) {
            "{0,-20} {1,-45} {2}" -f $group, $line, "skipped: install simple-home-tv-xiaomi first"
            continue
        }
    }
    if ($group -eq "keyboard" -and -not $Undo) {
        $ime = & adb @adb shell settings get secure default_input_method
        if ("$ime".StartsWith("$line/")) {
            "{0,-20} {1,-45} {2}" -f $group, $line, "skipped: set another keyboard first"
            continue
        }
    }
    if ($Undo -or $group -eq "keep") {
        $out = & adb @adb shell pm enable --user 0 $line 2>&1 | Select-Object -Last 1
    } else {
        $out = & adb @adb shell pm disable-user --user 0 $line 2>&1 | Select-Object -Last 1
    }
    "{0,-20} {1,-45} {2}" -f $group, $line, $out
}
& adb @adb shell sync

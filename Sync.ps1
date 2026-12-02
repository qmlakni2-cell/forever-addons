# Downloads the repo and copies ticked addons (in-game: /forever, Download column) into AddOns.
# No ticks saved yet = installs everything. Unticked addons are left alone, never deleted.
$Repo = "qmlakni2-cell/forever-addons"
$ErrorActionPreference = "Stop"
# WoW folder (the one containing Wow.exe): remembered next to this script, asked once.
$cfg = "$PSScriptRoot\wowpath.txt"
$wow = if (Test-Path $cfg) { (Get-Content $cfg -Raw).Trim() }
if (-not $wow -or -not (Test-Path "$wow\Interface")) {
  $wow = (Read-Host "Path to your WoW folder (contains Wow.exe)").Trim('" ')
  if (-not (Test-Path "$wow\Interface")) { throw "No Interface folder in $wow" }
  Set-Content $cfg $wow
}
$dest = "$wow\Interface\AddOns"
$tmp = Join-Path $env:TEMP "foreversync"; Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory $tmp | Out-Null
if ($env:FSYNC_LOCAL) { $src = $PSScriptRoot }  # local test mode
else {
  Invoke-WebRequest "https://github.com/$Repo/archive/refs/heads/main.zip" -OutFile "$tmp\r.zip"
  Expand-Archive "$tmp\r.zip" $tmp; $src = (Get-ChildItem $tmp -Directory | Select -First 1).FullName
}
# selection from the newest ForeverHub.lua SavedVariables
$sv = Get-ChildItem "$wow\WTF\Account\*\SavedVariables\ForeverHub.lua" -ErrorAction SilentlyContinue | Sort LastWriteTime -Desc | Select -First 1
$raw = if ($sv) { Get-Content $sv -Raw } else { "" }
function Get-Ticked($key) {  # names set to true inside ForeverHubDB[key] = { ... }
  if ($raw -match ('\["' + $key + '"\]\s*=\s*\{([^}]*)\}')) {
    [regex]::Matches($Matches[1], '\["([^"]+)"\]\s*=\s*true') | % { $_.Groups[1].Value }
  }
}
$sel = @(Get-Ticked "selected")
$hasSeen = $raw -match '\["seen"\]'
$seen = @(Get-Ticked "seen")
$all = Get-ChildItem "$src\addons" -Directory
foreach ($a in $all) {
  # install: everything on first use, ticked addons, the hub itself, and addons the hub has never shown (new)
  $new = $hasSeen -and ($seen -notcontains $a.Name)
  if ($sel.Count -gt 0 -and $sel -notcontains $a.Name -and $a.Name -ne "ForeverHub" -and -not $new) { continue }
  Remove-Item "$dest\$($a.Name)" -Recurse -Force -ErrorAction SilentlyContinue
  Copy-Item $a.FullName "$dest\$($a.Name)" -Recurse; "updated $($a.Name)"
}
# manifest so the in-game list knows what's available
$lines = foreach ($a in $all) {
  $t = @{}; Get-Content "$($a.FullName)\$($a.Name).toc" | % { if ($_ -match '^##\s*(\w+):\s*(.*)$') { $t[$Matches[1]] = $Matches[2].Trim() } }
  $q = { param($s) '"' + ("$s".Replace('\','\\').Replace('"','\"')) + '"' }
  "  { name=$(& $q $a.Name), title=$(& $q $(if($t.Title){$t.Title}else{$a.Name})), notes=$(& $q $t.Notes), version=$(& $q $(if($t.Version){$t.Version}else{"?"})), installed=$((Test-Path "$dest\$($a.Name)").ToString().ToLower()) },"
}
Remove-Item "$dest\ForeverSync" -Recurse -Force -ErrorAction SilentlyContinue  # replaced by ForeverHub
[IO.File]::WriteAllText("$dest\ForeverHub\Manifest.lua", "ForeverHubManifest = {`n" + ($lines -join "`n") + "`n}")  # no BOM
Remove-Item $tmp -Recurse -Force
"Done. /reload in game."

# Downloads the repo and copies ticked addons (from /fsync in-game) into AddOns.
# No ticks saved yet = installs everything. Unticked addons are left alone, never deleted.
$Repo = "OWNER/REPO"   # <- set by publish step
$ErrorActionPreference = "Stop"
$wow = Resolve-Path "$PSScriptRoot\..\..\.."          # ...\_forever_ (Interface\Projects addons\ForeverAddons -> up 3)
$dest = "$wow\Interface\AddOns"
$tmp = Join-Path $env:TEMP "foreversync"; Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory $tmp | Out-Null
if ($Repo -eq "OWNER/REPO") { $src = $PSScriptRoot }  # local test mode
else {
  Invoke-WebRequest "https://github.com/$Repo/archive/refs/heads/main.zip" -OutFile "$tmp\r.zip"
  Expand-Archive "$tmp\r.zip" $tmp; $src = (Get-ChildItem $tmp -Directory | Select -First 1).FullName
}
# selection from the newest ForeverSync.lua SavedVariables
$sv = Get-ChildItem "$wow\WTF\Account\*\SavedVariables\ForeverSync.lua" -ErrorAction SilentlyContinue | Sort LastWriteTime -Desc | Select -First 1
$sel = if ($sv) { [regex]::Matches((Get-Content $sv -Raw), '\["([^"]+)"\]\s*=\s*true') | % { $_.Groups[1].Value } }
$all = Get-ChildItem "$src\addons" -Directory
foreach ($a in $all) {
  if ($sel -and $sel -notcontains $a.Name -and $a.Name -ne "ForeverSync") { continue }
  Remove-Item "$dest\$($a.Name)" -Recurse -Force -ErrorAction SilentlyContinue
  Copy-Item $a.FullName "$dest\$($a.Name)" -Recurse; "updated $($a.Name)"
}
# manifest so the in-game list knows what's available
$lines = foreach ($a in $all) {
  $t = @{}; Get-Content "$($a.FullName)\$($a.Name).toc" | % { if ($_ -match '^##\s*(\w+):\s*(.*)$') { $t[$Matches[1]] = $Matches[2].Trim() } }
  $q = { param($s) '"' + ("$s".Replace('\','\\').Replace('"','\"')) + '"' }
  "  { name=$(& $q $a.Name), title=$(& $q $(if($t.Title){$t.Title}else{$a.Name})), notes=$(& $q $t.Notes), version=$(& $q $(if($t.Version){$t.Version}else{"?"})), installed=$((Test-Path "$dest\$($a.Name)").ToString().ToLower()) },"
}
Set-Content "$dest\ForeverSync\Manifest.lua" ("ForeverSyncManifest = {`n" + ($lines -join "`n") + "`n}") -Encoding UTF8
Remove-Item $tmp -Recurse -Force
"Done. /reload in game."

# Synthetic tests for SteelRoomView.cs / scripts\steel\Build-SteelRooms.ps1: room picking (shared rooms, lists, trailing *)
# and the steel-only viewer file. Windows PowerShell 5.1, fresh window:
#   powershell -ExecutionPolicy Bypass -File scripts\arms\tests\Test-SteelRoomView.ps1
# Exit code 0 = all pass.
$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "..\Import-Arms.ps1")
$script:fail = 0; $script:pass = 0
function Check($name, $cond) { if ($cond) { $script:pass++ } else { $script:fail++; Write-Output "FAIL: $name" } }
function Fails($name, [scriptblock]$body, $like) { try { & $body | Out-Null; Check "$name (no error)" $false } catch { Check "$name -> $($_.Exception.Message)" ($_.Exception.Message -like "*$like*") } }

$tmp = Join-Path $env:TEMP ("pluto-steel-rooms-" + [Guid]::NewGuid().ToString("N").Substring(0, 8))
$null = New-Item -ItemType Directory $tmp
$csv = Join-Path $tmp "steel.csv"
$cols = "MemberOid,X0,Y0,Z0,X1,Y1,Z1,YDirX,YDirY,YDirZ,SectionName,D,Bf,Tf,Tw,Room,CP"
function Row($oid, $x0, $y0, $z0, $x1, $y1, $z1, $room, $sec = "W12X26", $dims = "0.31,0.165,0.01,0.006", $cp = 8, $web = "0,0,1") { "$oid,$x0,$y0,$z0,$x1,$y1,$z1,$web,$sec,$dims,$room,$cp" }
@($cols,
  (Row "col"    0 0 0  0 0 6   "R101"      "W8X31" "0.203,0.203,0.011,0.007" 5 "1,0,0"),
  (Row "beam"   0 0 3  5 0 3   "R101"),
  (Row "shared" 0 0 5  0 5 5   "R101/R102"),
  (Row "var"    20 0 3 25 0 3  "R101A"),
  (Row "two"    0 9 3  5 9 3   "r102"),
  (Row "other"  0 20 3 5 20 3  "R201"),
  (Row "dash"   0 30 3 5 30 3  "B-11/12"),
  (Row "nodim"  0 40 3 5 40 3  "R301"      "W99X1" ",,," 8 ",,"),
  (Row "zero"   0 41 3 0 41 3  "R301"),
  (Row "none"   0 50 3 5 50 3  "")) | Set-Content $csv
function Pick([string[]]$rooms) { ([SteelRoomView]::Build($csv, $rooms, (Join-Path $tmp "m"), "t", $null).Members | ForEach-Object { $_.MemberOid }) -join " " }

# 1 rooms
Check "1 a room takes its own and its shared steel, not its variants" ((Pick "R101") -eq "col beam shared")
Check "1 the other side of the shared room, case ignored" ((Pick "R102") -eq "shared two")
Check "1 trailing * takes the room and its variants" ((Pick "R101*") -eq "col beam shared var")
Check "1 * also looks at the second room" ((Pick "R102*") -eq "shared two")
Check "1 shorter * takes more rooms" ((Pick "R10*") -eq "col beam shared var two")
Check "1 list: one model, shared steel once" ((Pick @("R101", "R102")) -eq "col beam shared two")
Check "1 list in one string, with a *" ((Pick "R201, R101*") -eq "col beam shared var other")
Check "1 short second room (B-11/12 = B-12)" ((Pick "B-12") -eq "dash" -and (Pick "B-12*") -eq "dash")
Fails "1 unknown room in a list stops" { Pick @("R101", "R999") } "no steel in room 'R999'"
Fails "1 a bare code with only variants suggests the *" { Pick "R20" } "use R20*"
Fails "1 * in the middle" { Pick "R*1" } "only allowed at the end"
Fails "1 * alone" { Pick "*" } "at least one character"
Fails "1 nothing given" { Pick " , " } "no room given"
Set-Content (Join-Path $tmp "bad.csv") ($cols.Replace("YDirZ", "ZDirZ"))
Fails "1 a missing column is named" { [SteelRoomView]::Build((Join-Path $tmp "bad.csv"), @("R101"), (Join-Path $tmp "m"), "t", $null) } "no column YDirZ"

# 2 model and files
$r = [SteelRoomView]::Build($csv, @("R101*", "R102"), (Join-Path $tmp "m"), "t", $null)
Check "2 column split by the two beams: 3 + 4 frames, all 5 members drawn" ($r.Model.Frames.Count -eq 7 -and $r.Drawn -eq 5)
$sc = Get-Content $r.SidecarPath -Raw | ConvertFrom-Json
$g = @{}; foreach ($x in $sc.groups.items) { $g[$x.name] = $x }
Check "2 one group per Room value, the shared one on its own" (@($g.Keys | Where-Object { $_ -like "Room: *" }).Count -eq 4 -and @($g["Room: R101/R102"].members[0].ids).Count -eq 1)
Check "2 sections coloured by depth, not context" ($g["Steel: W8X31"].color -ne $g["Steel: W12X26"].color -and $g["Steel: W8X31"].tags -notcontains "context")
$roomIds = @($g.Keys | Where-Object { $_ -like "Room: *" } | ForEach-Object { $g[$_].members[0].ids })
$secIds = @($g.Keys | Where-Object { $_ -like "Steel: *" } | ForEach-Object { $g[$_].members[0].ids })
Check "2 every frame in one room and one section group" ($roomIds.Count -eq 7 -and @($roomIds | Sort-Object -Unique).Count -eq 7 -and $secIds.Count -eq 7)
Check "2 end glyphs: hinges and open ends" ($g.ContainsKey("End: hinged") -and $g.ContainsKey("End: open-pinned") -and $g.ContainsKey("End: open-fixed"))
$r = [SteelRoomView]::Build($csv, @("R301"), (Join-Path $tmp "m3"), "t", $null)
Check "2 no dims, default orientation and zero length are counted" ($r.Unsized -eq 1 -and $r.OrientDefaulted -eq 1 -and ($r.NotDrawn -join " ") -eq "zero" -and $r.NoRoom -eq 1)

# 3 the runner
$log = & (Join-Path $PSScriptRoot "..\..\steel\Build-SteelRooms.ps1") -Room 'R101*', 'R201' -Csv $csv -OutDir (Join-Path $tmp "out") 6>&1 | Out-String
Check "3 runner writes both files, named by the rooms" ((Test-Path (Join-Path $tmp "out\steel_R101x_R201.bin")) -and (Test-Path (Join-Path $tmp "out\steel_R101x_R201.features.json")))
Check "3 runner reports what each request found" ($log -match "room R101\*: 4 members: R101 \(2\), R101/R102 \(1\), R101A \(1\)" -and $log -match "room R201: 1 members")

Remove-Item -Recurse -Force $tmp
Write-Output "pass $script:pass, fail $script:fail"
if ($script:fail -gt 0) { exit 1 }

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
$tags = New-Object 'SteelRoomView+Options'; $tags.Region = $false
function Pick([string[]]$rooms) { ([SteelRoomView]::Build($csv, $rooms, (Join-Path $tmp "m"), "t", $null, $tags).Members | ForEach-Object { $_.MemberOid }) -join " " }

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
Fails "1 a missing column is named" { [SteelRoomView]::Build((Join-Path $tmp "bad.csv"), @("R101"), (Join-Path $tmp "m"), "t", $null, $tags) } "no column YDirZ"

# 2 model and files
$r = [SteelRoomView]::Build($csv, @("R101*", "R102"), (Join-Path $tmp "m"), "t", $null, $tags)
Check "2 column split by the two beams: 3 + 4 frames, all 5 members drawn" ($r.Model.Frames.Count -eq 7 -and $r.Drawn -eq 5)
$sc = Get-Content $r.SidecarPath -Raw | ConvertFrom-Json
$g = @{}; foreach ($x in $sc.groups.items) { $g[$x.name] = $x }
Check "2 one group per Room value, the shared one on its own" (@($g.Keys | Where-Object { $_ -like "Room: *" }).Count -eq 4 -and @($g["Room: R101/R102"].members[0].ids).Count -eq 1)
Check "2 sections coloured by depth, not context" ($g["Steel: W8X31"].color -ne $g["Steel: W12X26"].color -and $g["Steel: W8X31"].tags -notcontains "context")
$roomIds = @($g.Keys | Where-Object { $_ -like "Room: *" } | ForEach-Object { $g[$_].members[0].ids })
$secIds = @($g.Keys | Where-Object { $_ -like "Steel: *" } | ForEach-Object { $g[$_].members[0].ids })
Check "2 every frame in one room and one section group" ($roomIds.Count -eq 7 -and @($roomIds | Sort-Object -Unique).Count -eq 7 -and $secIds.Count -eq 7)
Check "2 end glyphs: hinges and open ends" ($g.ContainsKey("End: hinged") -and $g.ContainsKey("End: open-pinned") -and $g.ContainsKey("End: open-fixed"))
$r = [SteelRoomView]::Build($csv, @("R301"), (Join-Path $tmp "m3"), "t", $null, $tags)
Check "2 no dims, default orientation and zero length are counted" ($r.Unsized -eq 1 -and $r.OrientDefaulted -eq 1 -and ($r.NotDrawn -join " ") -eq "zero" -and $r.NoRoom -eq 1)

# 2b region: the tagged steel gives the box, everything in it is taken. Room Q1 is 10 x 10 x 4 m; 1 ft = 0.3048 m
$csv2 = Join-Path $tmp "region.csv"
@($cols,
  (Row "t1"      0 0 4   10 0 4    "Q1"),
  (Row "t2"      0 10 0  0 10 4    "Q1"),
  (Row "t3"      10 0 0  10 0 4    "Q1/Q2"),
  (Row "blank"   0 5 4   10 5 4    ""),
  (Row "wrong"   5 0 4   5 10 4    "Q9"),
  (Row "through" -20 6 4 30 6 4    ""),
  (Row "touch"   10 5 4  20 5 4    ""),
  (Row "short"   10.1 7 4 10.1 7 4.3 ""),
  (Row "above"   0 5 9   10 5 9    ""),
  (Row "post"    3 3 4   3 3 8     ""),
  (Row "away"    40 0 4  50 0 4    ""),
  (Row "q3"      60 0 4  70 0 4    "Q3"),
  (Row "q3b"     60 5 0  60 5 4    "Q3"),
  (Row "between" 40 2 4  45 2 4    "")) | Set-Content $csv2
function Region([string[]]$rooms, $padZ = 1) {
    $o = New-Object 'SteelRoomView+Options'; $o.PadZFt = $padZ
    $script:rr = [SteelRoomView]::Build($csv2, $rooms, (Join-Path $tmp "q"), "t", $null, $o); ($script:rr.Members | ForEach-Object { $_.MemberOid }) -join " "
}
Check "2b untagged, wrongly tagged and passing-through steel in the box is taken; a beam only ending on it, steel above and away are not" ((Region "Q1") -eq "t1 t2 t3 blank wrong through short")
Check "2b counts: 3 tagged, 4 added, 3 of them with no room" ($rr.Tagged -eq 3 -and $rr.ByPosition -eq 4 -and (($rr.Lines -join "`n") -like "*3 tagged + 4 added (3 with no room, 1 tagged with another room: Q9 (1))*"))
Check "2b the box is reported" (($rr.Lines -join "`n") -like "*box Q1: 32.8 x 32.8 ft in plan, 13.1 ft high, from 3 tagged members*")
Check "2b PadZFt reaches higher steel" ((Region "Q1" 17) -eq "t1 t2 t3 blank wrong through short above post")
Check "2b a wildcard boxes each room, not the space between them" ((Region "Q*") -notmatch "between|away" -and (Region "Q*") -match "q3 q3b")
$g2 = (Get-Content $rr.SidecarPath -Raw | ConvertFrom-Json).groups.items | ForEach-Object { $_.name }
Check "2b steel with no room has its own group" ($g2 -contains "Room: (no room)")
Add-Content $csv2 (Row "stray" 200 0 4 205 0 4 "Q1")
$null = Region "Q1"
Check "2b one far tagged member is pointed out" (($rr.Lines -join "`n") -match "CHECK: one member stretches the box \d+ ft in \+X: stray")

# 2c shapes: WT with its dims, HSS from the name (depth x width x wall, or OD x wall), names with a prefix
function Shape($name, $dims = @()) {
    $m = New-Object SteelMember; $m.SectionName = $name
    if ($dims) { $m.D, $m.Bf, $m.Tf, $m.Tw = $dims } else { $m.D = $m.Bf = $m.Tf = $m.Tw = [double]::NaN }
    [SteelGeom]::ReadShape($m); "{0} {1:0.###} {2:0.###} {3:0.###}" -f $m.Shape, ($m.D / 0.0254), ($m.Bf / 0.0254), ($m.Tf / 0.0254)
}
Check "2c HSS sizes: fraction, decimal, mixed number, prefix, spaces" ((Shape "HSS6X4X1/4") -eq "BOX 6 4 0.25" -and (Shape "HSS8x8x.500") -eq "BOX 8 8 0.5" -and
    (Shape "HSS5-1/2X3-1/2X3/8") -eq "BOX 5.5 3.5 0.375" -and (Shape "XX-HSS12X6X0.625") -eq "BOX 12 6 0.625" -and (Shape "HSS 4 X 4 X 5/16") -eq "BOX 4 4 0.313")
Check "2c round HSS" ((Shape "HSS6.625X0.280") -eq "PIPE 6.625 6.625 0.28")
Check "2c an HSS name that does not read stays without dims" ((Shape "HSS6X4") -like "BOX NaN*" -and (Shape "HSS6X4XSTD") -like "BOX NaN*")
Check "2c plate: thickness x width" ((Shape "PL1x26") -eq "RECT 26 1 1" -and (Shape "XX-PL3/8X6") -eq "RECT 6 0.375 0.375" -and (Shape "PL1-1/4X12") -eq "RECT 12 1.25 1.25")
Check "2c angle: leg x leg x thickness" ((Shape "L2-1/2x2x1/4") -eq "L 2.5 2 0.25" -and (Shape "XX-L4X4X.375") -eq "L 4 4 0.375")
Check "2c plates and double angles are not angles; other names stay W" ((Shape "2L4X4X1/4") -like "2L NaN*" -and (Shape "PL1X26X40") -like "RECT NaN*" -and (Shape "RAIL9") -like "W *")
$a = New-Object SteelMember; $a.SectionName = "L4X4X1/4"; [SteelGeom]::ReadShape($a); $oy = 0.0; $oz = 0.0
$a.Cp = 1; [SteelGeom]::MemberOffsets($a, 1 / 0.0254, [ref]$oy, [ref]$oz); Check "2c angle placed at its heel: outline 2 in up and right" ([math]::Abs($oy - 2) -lt 1e-6 -and [math]::Abs($oz - 2) -lt 1e-6)
$a.Cp = 10; [SteelGeom]::MemberOffsets($a, 1 / 0.0254, [ref]$oy, [ref]$oz); Check "2c angle placed at its centroid (AISC x-bar 1.08 in): outline 0.92 in up and right" ([math]::Abs($oy - 0.92) -lt 0.02 -and [math]::Abs($oz - 0.92) -lt 0.02)
$wt = @(0.2017, 0.1405, 0.0112, 0.0070)
Check "2c WT keeps the data's dims; W12, W8 are not WT" ((Shape "WT8X15.5" $wt) -like "T 7.94*" -and (Shape "W12X26" $wt) -like "W *" -and (Shape "XX-W8X31" $wt) -like "W *")
$t = New-Object SteelMember; $t.SectionName = "WT8X15.5"; $t.D, $t.Bf, $t.Tf, $t.Tw = $wt; [SteelGeom]::ReadShape($t)
$oy = 0.0; $oz = 0.0
$t.Cp = 8; [SteelGeom]::MemberOffsets($t, 1 / 0.0254, [ref]$oy, [ref]$oz); Check "2c WT placed at its flange top: outline half a depth down" ([math]::Abs($oz + 3.97) -lt 0.01)
$t.Cp = 10; [SteelGeom]::MemberOffsets($t, 1 / 0.0254, [ref]$oy, [ref]$oz); Check "2c WT placed at its centroid (AISC y-bar 2.02 in): outline 1.95 in down" ([math]::Abs($oz + 1.95) -lt 0.05)
$csv3 = Join-Path $tmp "shapes.csv"
@($cols, (Row "w" 0 0 0 0 0 4 "S1" "W8X31" "0.203,0.203,0.011,0.007" 5 "1,0,0"), (Row "tee" 0 0 3 5 0 3 "S1" "WT8X15.5" "0.2017,0.1405,0.0112,0.0070"),
  (Row "tube" 0 0 2 5 0 2 "S1" "HSS6X4X1/4" ",,,"), (Row "round" 0 0 1 5 0 1 "S1" "HSS4.000X0.250" ",,,"), (Row "odd" 0 5 1 5 5 1 "S1" "HSS6X4" ",,,"),
  (Row "plate" 0 6 1 5 6 1 "S1" "PL1x26" ",,,"), (Row "angle" 0 7 1 5 7 1 "S1" "L2-1/2x2x1/4" ",,,")) | Set-Content $csv3
$r = [SteelRoomView]::Build($csv3, @("S1"), (Join-Path $tmp "s"), "t", $null, $tags)
$rep = $r.Lines -join "`n"
Check "2c report: shapes, and the name without dims" ($rep -like "*shapes: W 1, WT 1, HSS 2, HSS round 1, PL 1, L 1*" -and $rep -like "*without dims (drawn as a placeholder W): HSS6X4*" -and $r.Unsized -eq 1)
$old = New-Object SteelToPluto; $old.Progress = $false
Check "2c the other readers still get the W steel only" ($old.Build($csv3).Count -eq 1 -and $old.ShapeSkipped -eq 6 -and $old.Summary() -like "*not W, left out=6")

# the drawn sections, as written: type names from the viewer's own section table order
$sec = @("PL1x26", "L2-1/2x2x1/4") | ForEach-Object { $m = New-Object SteelMember; $m.SectionName = $_; [SteelGeom]::ReadShape($m); [SteelGeom]::Section($m, $_, 1 / 0.0254) }
Check "2c drawn sizes: plate 1 wide x 26 deep, angle 2 wide x 2.5 deep x 1/4" ((($sec[0].Params | ForEach-Object { [math]::Round($_, 3) }) -join " ") -eq "1 26" -and (($sec[1].Params | ForEach-Object { [math]::Round($_, 3) }) -join " ") -eq "2 2.5 0.25")

# 3 the runner
$log = & (Join-Path $PSScriptRoot "..\..\steel\Build-SteelRooms.ps1") -Room 'R101*', 'R201' -TagOnly -Csv $csv -OutDir (Join-Path $tmp "out") 6>&1 | Out-String
Check "3 runner writes both files, named by the rooms" ((Test-Path (Join-Path $tmp "out\steel_R101x_R201.bin")) -and (Test-Path (Join-Path $tmp "out\steel_R101x_R201.features.json")))
Check "3 runner reports what each request found" ($log -match "room R101\*: 4 members: R101 \(2\), R101/R102 \(1\), R101A \(1\)" -and $log -match "room R201: 1 members")

Remove-Item -Recurse -Force $tmp
Write-Output "pass $script:pass, fail $script:fail"
if ($script:fail -gt 0) { exit 1 }

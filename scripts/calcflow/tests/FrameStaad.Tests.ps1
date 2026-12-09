# FrameStaad.Tests.ps1 -- a model made in STAAD, read into Pluto's frame workbook and written back (the frame runner,
# scripts\frame\Build-Frame.ps1, which Setup and Run all call). The frame workbook was built to carry a model between
# SAP and STAAD exactly; a model made in STAAD holds things it did not carry: a material line written twice, a PRINT
# before the analysis, a G of its own, table shapes on a machine with no SAP section library, self weight on some
# members only or sideways, a load a hair past a member's end. Each is read, said in a note, and written back as STAAD
# had it; what the workbook still cannot hold is refused in words. The model's comments and its job information come
# back too, each comment above the line of the item it stood before. The runner writes nothing inside the repo, so
# everything is in a temporary folder outside it. The model and every name and number in it are made up.

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('calcflow-framestaad-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
$said = { param($o, $like) @($o | Where-Object { $_ -like $like }).Count }
function Invoke-Frame {
    $exe = (Get-Process -Id $PID).Path
    return @(& $exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path (Join-Path (Join-Path $script:Repo 'scripts') 'frame') 'Build-Frame.ps1') @args 2>&1 | ForEach-Object { "$_" })
}
function Set-Model([string]$Name, [string]$Text) {
    $p = Join-Path $tmp $Name
    [IO.File]::WriteAllText($p, $Text.Replace("`r`n", "`n").Replace("`n", "`r`n"), (New-Object Text.UTF8Encoding($false)))
    return $p
}
# the lines of a .std that are not comments
function Get-Commands([string]$Path) { return @([IO.File]::ReadAllLines($Path) | Where-Object { $_.Trim() -and -not $_.TrimStart().StartsWith('*') }) }

$model = @'
STAAD SPACE
START JOB INFORMATION
ENGINEER DATE 01-Jan-26
END JOB INFORMATION
INPUT WIDTH 79
UNIT FEET KIP
JOINT COORDINATES
1 0 0 0; 2 0 10 0; 3 5 10 0; 4 5 0 0; 5 7.6667 10 0;
MEMBER INCIDENCES
1 1 2; 2 2 3; 3 3 4; 4 3 5;
DEFINE MATERIAL START
ISOTROPIC MAT_A
E 4.2e+06
POISSON 0.3
G 1.5e+06
DENSITY 0.49
ALPHA 6.5e-06
DAMP 0.03
TYPE STEEL
TYPE STEEL
STRENGTH FY 7200 FU 9360 RY 1.1 RT 1.1
ISOTROPIC MAT_B
E 4.2e+06
POISSON 0.3
G 1.6153e+06
DENSITY 0.49
ALPHA 6.5e-06
DAMP 0.03
TYPE STEEL
STRENGTH FY 7200 FU 9360 RY 1.1 RT 1.1
END DEFINE MATERIAL
MEMBER PROPERTY AMERICAN
1 3 TABLE ST W12X26
2 TABLE T W12X26
4 TABLE ST HSST6X4X0.25
CONSTANTS
MATERIAL MAT_A MEMB 1 2
MATERIAL MAT_B MEMB 3 4
SUPPORTS
1 4 FIXED
DEFINE ENVELOPE
1 TO 5 ENVELOPE 1 TYPE STRENGTH
END DEFINE ENVELOPE
PRINT JOINT COORDINATES
LOAD 1 LOADTYPE Dead TITLE DL
SELFWEIGHT Y -1 LIST 1 TO 3
LOAD 3 LOADTYPE Dead TITLE EX
SELFWEIGHT X 1 LIST 1 TO 3
LOAD 4 LOADTYPE Dead TITLE EZ
SELFWEIGHT Z 0.5
LOAD 5 LOADTYPE Dead TITLE ALL
SELFWEIGHT Y -1.1
LOAD 2 LOADTYPE Live TITLE LL
MEMBER LOAD
4 CON GY -0.8 2.67
4 CMOM GZ 0.6 2.67
2 UNI GY -0.2 0 5.0
PERFORM ANALYSIS
PRINT MEMBER FORCES ALL
PRINT SUPPORT REACTIONS
FINISH
'@
# the same with its table shapes given as numbers: what does not depend on SAP's section library
$plain = $model.Replace("1 3 TABLE ST W12X26`n2 TABLE T W12X26`n4 TABLE ST HSST6X4X0.25", '1 TO 4 PRIS YD 1 ZD 0.5').Replace("1 3 TABLE ST W12X26`r`n2 TABLE T W12X26`r`n4 TABLE ST HSST6X4X0.25", '1 TO 4 PRIS YD 1 ZD 0.5')
$std = Set-Model 'made in staad.std' $model
$base = Join-Path $tmp 'made in staad'
# (with SAP's section library on the machine the shapes are read from it, as before: the tests of the shapes kept by
# name are for a machine without it, which is where the engineer's STAAD is)
$script:ByName = $false

Test 'a model made in STAAD reads into the frame workbook with no refusal, and each thing read other than as written is said' {
    $o = Invoke-Frame -In $std -Xlsx -Out $base
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o '`[refuse*') 0 ($o -join "`n")
    Assert-True (Test-Path -LiteralPath ($base + '.xlsx')) 'the frame workbook, under the model''s own name'
    Assert-Equal (& $said $o '*material MAT_A: TYPE STEEL twice, taken once') 1 ($o -join "`n")
    Assert-Equal (& $said $o '*MAT_B: TYPE STEEL twice*') 0 'a line written once is not said'
    Assert-Equal (& $said $o '*PRINT commands before the analysis, written after it with the model''s other prints (what they print is the same): PRINT JOINT COORDINATES') 1 ($o -join "`n")
    Assert-Equal (& $said $o '*material MAT_A: G 1500000 kept as the file has it, apart from E / (2 (1 + POISSON)) = 1615384.61538*') 1 ($o -join "`n")
    Assert-Equal (& $said $o '*material MAT_B: G 1615300 kept as the file has it*') 1 ($o -join "`n")
    Assert-Equal (& $said $o '*self weight on some members only, or sideways, read as SAP''s gravity load on each of those frames*: LOAD 1 Y -1 on 3 member(s), LOAD 3 X 1 on 3 member(s), LOAD 4 Z 0.5') 1 ($o -join "`n")
    Assert-Equal (& $said $o '*member loads typed a hair past the member''s end, read as at its end*: LOAD 2 member 4 at 2.67 of 2.6667') 1 ($o -join "`n")
    Assert-Equal (& $said $o '*made in staad.std is this workbook''s model as it stands: it is left alone until the workbook changes*') 1 ($o -join "`n")
    $script:ByName = (& $said $o '*table shapes kept by name, without their dimensions: SAP''s section library is not on this machine*: TABLE ST W12X26, TABLE T W12X26, TABLE ST HSST6X4X0.25') -eq 1
    if (-not $script:ByName) { Write-Host '        (SAP''s section library is on this machine: the shapes are read from it, not kept by name)' -ForegroundColor DarkGray }
}

Test 'the workbook writes the model back with each thing as STAAD had it; the written file reads again and gives the same file' {
    $back = Join-Path $tmp 'back'
    $o = Invoke-Frame -In ($base + '.xlsx') -Std -Out $back
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $t = Get-Commands ($back + '.std')
    $has = { param($line) @($t | Where-Object { $_ -eq $line }).Count }
    foreach ($line in 'G 1500000', 'G 1615300', 'SELFWEIGHT Y -1 LIST 1 TO 3', 'SELFWEIGHT X 1 LIST 1 TO 3', 'SELFWEIGHT Z 0.5', 'SELFWEIGHT Y -1.1', '4 CON GY -0.8 2.6667', '4 CMOM GZ 0.6 2.6667', 'PRINT JOINT COORDINATES', 'PRINT MEMBER FORCES ALL', 'PRINT SUPPORT REACTIONS') {
        Assert-Equal (& $has $line) 1 "$line`n$($t -join "`n")"
    }
    Assert-Equal (& $has 'TYPE STEEL') 2 'once in each material'
    Assert-True ([Array]::IndexOf($t, 'PRINT JOINT COORDINATES') -gt [Array]::IndexOf($t, 'PERFORM ANALYSIS')) 'the early print is with the others, after the analysis'
    Assert-Equal (@($t | Where-Object { $_ -like 'LOAD [0-9]*' } | ForEach-Object { ($_ -split ' ')[1] }) -join ' ') '1 3 4 5 2' 'the loads keep their numbers and their order'
    if ($script:ByName) {
        foreach ($line in '1 3 TABLE ST W12X26', '2 TABLE T W12X26', '4 TABLE ST HSST6X4X0.25') { Assert-Equal (& $has $line) 1 "$line`n$($t -join "`n")" }
        Assert-Equal (& $has 'MEMBER PROPERTY AMERICAN') 1
    }
    # read again and written again: the same commands
    $o = Invoke-Frame -In ($back + '.std') -Std -Out (Join-Path $tmp 'back2')
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o '`[refuse*') 0 ($o -join "`n")
    Assert-Equal ((Get-Commands (Join-Path $tmp 'back2.std')) -join "`n") ($t -join "`n")
}

Test 'a shape kept by name: the Sections sheet says so; a SAP export is refused, for SAP needs the section itself; an angle is not kept by name' {
    if (-not $script:ByName) { Write-Host '        (SAP''s section library is on this machine: skipped)' -ForegroundColor DarkGray; return }
    $s = [CalcFlow.Xlsx]::Read($base + '.xlsx').Sheet('Sections')
    $heads = @(0..20 | ForEach-Object { $s.Text(0, $_) })
    $cat = [Array]::IndexOf($heads, 'Catalog'); $nameAt = [Array]::IndexOf($heads, 'Name'); $shapeAt = [Array]::IndexOf($heads, 'Shape')
    $rows = @(1..6 | Where-Object { $s.Text($_, $nameAt) } | ForEach-Object { "$($s.Text($_, $nameAt)) | $($s.Text($_, $shapeAt)) | $($s.Text($_, $cat))" })
    Assert-Equal ($rows -join "`n") ("W12X26 | I/Wide Flange | by name, no dimensions: TABLE ST W12X26`nWT6X13 | Tee | by name, no dimensions: TABLE T W12X26`nHSST6X4X0.25 | Box/Tube | by name, no dimensions: TABLE ST HSST6X4X0.25")
    $o = Invoke-Frame -In ($base + '.xlsx') -S2k -Out (Join-Path $tmp 'for sap')
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (& $said $o '`[refuse*section W12X26 (W12X26): kept by name from a STAAD model (TABLE ST W12X26), without its numbers: SAP needs the section itself.*') 1 ($o -join "`n")
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $tmp 'for sap.s2k'))) 'no .s2k is written'
    $o = Invoke-Frame -In (Set-Model 'angle.std' $model.Replace('4 TABLE ST HSST6X4X0.25', '4 TABLE ST L40404')) -Xlsx -Out (Join-Path $tmp 'angle')
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (& $said $o '`[refuse*member 4: TABLE ST L40404, a STAAD table section with no SAP row in the comment above it: SAP''s section library is not on this machine*') 1 ($o -join "`n")
}

Test 'a load that ends within a thousandth of the member''s length past its end, whatever its digits, is read as at the end and said; further, or whole in that hair, it is refused' {
    # (2026-12-09: a first model stopped on a distributed load 0.0006 % past its member's end, typed with more digits
    # than the rule of the typed digits covers. Member 4 here is 2.6667 long: 2.6668 is 0.005 % past it.)
    $near = Set-Model 'near.std' $plain.Replace('2 UNI GY -0.2 0 5.0', "2 UNI GY -0.2 0 5.0`n4 UNI GZ 0.3 1 2.6668`n4 CON GX 0.7 2.6668")
    $o = Invoke-Frame -In $near -Xlsx -Out (Join-Path $tmp 'near')
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o '`[refuse*') 0 ($o -join "`n")
    Assert-Equal (& $said $o '*member loads typed a hair past the member''s end, read as at its end (the distance is the member''s length to the digits it is typed with, or within a thousandth of the length past it): *LOAD 2 member 4 at 2.6668 of 2.6667*') 1 ($o -join "`n")
    # written back, both end at the member's end
    $o = Invoke-Frame -In (Join-Path $tmp 'near.xlsx') -Std -Out (Join-Path $tmp 'near back')
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $t = Get-Commands (Join-Path $tmp 'near back.std')
    Assert-Equal (@($t | Where-Object { $_ -like '4 UNI GZ 0.3 *' }) -join ' / ') '4 UNI GZ 0.3 1 2.6667' ($t -join "`n")
    Assert-Equal (@($t | Where-Object { $_ -like '4 CON GX 0.7 *' }) -join ' / ') '4 CON GX 0.7 2.6667' ($t -join "`n")
    $try = { param($name, $text) $o = Invoke-Frame -In (Set-Model "$name.std" $text) -Xlsx -Out (Join-Path $tmp $name); return ,@($o) }
    # 2.671 is 0.16 % past the end, and not the length to its own digits
    $o = & $try 'past' $plain.Replace('2 UNI GY -0.2 0 5.0', "2 UNI GY -0.2 0 5.0`n4 UNI GZ 0.3 1 2.671")
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (& $said $o '`[refuse*LOAD 2: MEMBER LOAD 4 UNI GZ 0.3 1 2.671 (from 1 to 2.671, off its clear length 2.6667)') 1 ($o -join "`n")
    # a load that lies whole past the end has no length on the member
    $o = & $try 'whole' $plain.Replace('2 UNI GY -0.2 0 5.0', "2 UNI GY -0.2 0 5.0`n4 UNI GZ 0.3 2.66675 2.6668")
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (& $said $o '`[refuse*LOAD 2: MEMBER LOAD 4 UNI GZ 0.3 2.66675 2.6668 (from 2.66675 to 2.6668, off its clear length 2.6667)') 1 ($o -join "`n")
}

Test 'what the frame workbook still cannot hold is refused, in words; a blank of another kind between two words is read as a blank' {
    $try = { param($name, $text) $o = Invoke-Frame -In (Set-Model "$name.std" $text) -Xlsx -Out (Join-Path $tmp $name); return ,@($o) }
    # a second TYPE that says something else; a second E with another value
    $o = & $try 'type' $plain.Replace("TYPE STEEL`nTYPE STEEL", "TYPE STEEL`nTYPE CONCRETE").Replace("TYPE STEEL`r`nTYPE STEEL", "TYPE STEEL`r`nTYPE CONCRETE")
    Assert-Equal (& $said $o '`[refuse*DEFINE MATERIAL MAT_A: TYPE CONCRETE (a second TYPE in this material: the first says STEEL)') 1 ($o -join "`n")
    $o = & $try 'e' $plain.Replace('G 1.5e+06', "G 1.5e+06`nE 4.25e+06")
    Assert-Equal (& $said $o '`[refuse*DEFINE MATERIAL MAT_A: E 4.25e+06 (a second E in this material: the first says 4200000)') 1 ($o -join "`n")
    # a load further past the end than its own digits, or than half a percent of the length
    $o = & $try 'far' $plain.Replace('4 CMOM GZ 0.6 2.67', "4 CMOM GZ 0.6 2.7`n4 CON GY -1 3")
    Assert-Equal (& $said $o '`[refuse*LOAD 2: MEMBER LOAD 4 CMOM GZ 0.6 2.7 (at 2.7, off its clear length 2.6667)') 1 ($o -join "`n")
    Assert-Equal (& $said $o '`[refuse*LOAD 2: MEMBER LOAD 4 CON GY -1 3 (at 3, off its clear length 2.6667)') 1 ($o -join "`n")
    Assert-Equal (& $said $o '`[refuse*4 CON GY -0.8 2.67*') 0 'the one typed to its digits is read'
    # the same direction twice on a member in one load
    $o = & $try 'twice' $plain.Replace('SELFWEIGHT X 1 LIST 1 TO 3', "SELFWEIGHT X 1 LIST 1 TO 3`nSELFWEIGHT X 0.3 LIST 2")
    Assert-Equal (& $said $o '`[refuse*LOAD 3: SELFWEIGHT X 0.3 LIST 2 (member 2 has a self weight in X in this load already)') 1 ($o -join "`n")
    foreach ($n in 'type', 'e', 'far', 'twice') { Assert-True (-not (Test-Path -LiteralPath (Join-Path $tmp "$n.xlsx"))) "$n`: nothing is written" }
    # a no-break space between TYPE and STEEL reads as two words
    $o = & $try 'blank' $plain.Replace("TYPE STEEL`nSTRENGTH FY 7200 FU 9360 RY 1.1 RT 1.1`nEND", "TYPE$([char]0xA0)STEEL`nSTRENGTH FY 7200 FU 9360 RY 1.1 RT 1.1`nEND").Replace("TYPE STEEL`r`nSTRENGTH FY 7200 FU 9360 RY 1.1 RT 1.1`r`nEND", "TYPE$([char]0xA0)STEEL`r`nSTRENGTH FY 7200 FU 9360 RY 1.1 RT 1.1`r`nEND")
    Assert-Equal (& $said $o '`[refuse*') 0 ($o -join "`n")
    Assert-True (Test-Path -LiteralPath (Join-Path $tmp 'blank.xlsx')) ($o -join "`n")
}

Test 'a truss member left out of every self weight list is not refused for its density; in a list, it is' {
    $truss = $plain.Replace('1 TO 4 PRIS YD 1 ZD 0.5', "1 TO 3 PRIS YD 1 ZD 0.5`n4 PRIS AX 0.02").Replace('DEFINE MATERIAL START', "MEMBER TRUSS`n4`nDEFINE MATERIAL START")
    $truss = $truss.Replace("4 CON GY -0.8 2.67`n4 CMOM GZ 0.6 2.67`n", '').Replace("4 CON GY -0.8 2.67`r`n4 CMOM GZ 0.6 2.67`r`n", '')
    $truss = $truss.Replace("LOAD 4 LOADTYPE Dead TITLE EZ`nSELFWEIGHT Z 0.5`nLOAD 5 LOADTYPE Dead TITLE ALL`nSELFWEIGHT Y -1.1`n", '').Replace("LOAD 4 LOADTYPE Dead TITLE EZ`r`nSELFWEIGHT Z 0.5`r`nLOAD 5 LOADTYPE Dead TITLE ALL`r`nSELFWEIGHT Y -1.1`r`n", '').Replace('1 TO 5 ENVELOPE', '1 TO 3 ENVELOPE')
    $o = Invoke-Frame -In (Set-Model 'truss out.std' $truss) -Std -Out (Join-Path $tmp 'truss out back')
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $o = Invoke-Frame -In (Set-Model 'truss in.std' $truss.Replace('SELFWEIGHT X 1 LIST 1 TO 3', 'SELFWEIGHT X 1 LIST 1 TO 4')) -Std -Out (Join-Path $tmp 'truss in back')
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (& $said $o '`[refuse*member 4 (truss): its material MAT_B has a DENSITY under SELFWEIGHT (SAP''s links carry no weight)') 1 ($o -join "`n")
}

# ---- the comments of a model, and its job information: each comment travels with the item whose command it stood
# before, unseen in the workbook, and comes back above that item's line, as it was
$noted = @'
* A made-up portal, to try comments on
* a second line; with a semicolon and a "quote"
STAAD SPACE
START JOB INFORMATION
ENGINEER DATE 01-Jan-26
JOB NAME Made-up portal
END JOB INFORMATION
INPUT WIDTH 79
* still the opening block
UNIT FEET KIP
* before the joints
JOINT COORDINATES
* base of the left column
1 0 0 0; 2 0 10 0;
* roof level
3 5 10 0; 4 5 0 0;
* ---- members ----
MEMBER INCIDENCES
* the left column
1 1 2;
2 2 3;
* a long one a long one a long one a long one a long one a long one a long one a long one a long one, to its end
*
*   indented   and    spaced
* the right column
3 3 4;
DEFINE MATERIAL START
* our steel
ISOTROPIC MAT_A
E 4.2e+06
POISSON 0.3
* its weight
DENSITY 0.49
ALPHA 6.5e-06
END DEFINE MATERIAL
* properties follow
MEMBER PROPERTY AMERICAN
* columns
1 3 PRIS YD 1 ZD 0.5
* the beam
2 PRIS YD 1.2 ZD 0.5
CONSTANTS
* all one material
MATERIAL MAT_A ALL
* fixed bases
SUPPORTS
* both columns
1 4 FIXED
* ==== loads ====
LOAD 1 LOADTYPE Dead TITLE DL
* the frame's own weight
SELFWEIGHT Y -1
* on the beam
MEMBER LOAD
* roofing
2 UNI GY -0.2
* a load of nothing, kept for later
1 UNI GX 0
* the live load
LOAD 2 LOADTYPE Live TITLE LL
JOINT LOAD
* a hoist at the corner
3 FY -1.5
* and its trolley, on the same joint
3 FX 0.2
* factored
LOAD COMB 3 COMBO
1 1.2 2 1.6
* run it
PERFORM ANALYSIS
* joints, for the record
PRINT JOINT COORDINATES
* forces for the connections
PRINT MEMBER FORCES ALL
* reactions for the base plates
PRINT SUPPORT REACTIONS
* the end
FINISH
* after the end
'@

Test 'the comments of a model come back when the workbook writes it again: each above the line of the item it stood before, as it was; the job information too' {
    $src = Set-Model 'noted.std' $noted
    $o = Invoke-Frame -In $src -Xlsx -Out (Join-Path $tmp 'noted')
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o '*STAAD''s job information is kept for -Std, which writes it back as it is (ENGINEER DATE 01-Jan-26; JOB NAME Made-up portal)*') 1 ($o -join "`n")
    $o = Invoke-Frame -In (Join-Path $tmp 'noted.xlsx') -Std -Out (Join-Path $tmp 'noted back')
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $t = @([IO.File]::ReadAllLines((Join-Path $tmp 'noted back.std')))
    # the line a comment is written above: the next line that is not a comment
    $above = { param($comment) $i = [Array]::IndexOf($t, $comment); if ($i -lt 0) { return "(not in the file: $comment)" }; $j = $i + 1; while ($j -lt $t.Count -and $t[$j].StartsWith('*')) { $j++ }; return $t[$j] }
    $pairs = @(
        @('* before the joints', 'JOINT COORDINATES'), @('* base of the left column', '1 0 0 0'), @('* roof level', '3 5 10 0'),
        @('* ---- members ----', 'MEMBER INCIDENCES'), @('* the left column', '1 1 2'), @('* the right column', '3 3 4'),
        @('* our steel', 'ISOTROPIC MAT_A'), @('* its weight', 'ISOTROPIC MAT_A'),
        @('* properties follow', 'MEMBER PROPERTY AMERICAN'), @('* fixed bases', 'SUPPORTS'), @('* both columns', '1 FIXED'),
        @('* all one material', 'CONSTANTS'),       # (it stood before MATERIAL ... ALL, a line of no one member: with its block's heading)
        @('* ==== loads ====', 'LOAD R1 LOADTYPE Dead TITLE DL'), @('* the frame''s own weight', 'SELFWEIGHT Y -1'), @('* on the beam', 'MEMBER LOAD'), @('* roofing', '2 UNI GY -0.2'),
        @('* the live load', 'LOAD R2 LOADTYPE Live TITLE LL'), @('* a hoist at the corner', '3 FX 0.2 FY -1.5'), @('* and its trolley, on the same joint', '3 FX 0.2 FY -1.5'),
        @('* factored', 'LOAD COMBINATION 3 COMBO'), @('* run it', 'PERFORM ANALYSIS'),
        @('* joints, for the record', 'PRINT JOINT COORDINATES'), @('* forces for the connections', 'PRINT MEMBER FORCES ALL'), @('* reactions for the base plates', 'PRINT SUPPORT REACTIONS'),
        @('* the end', 'FINISH'))
    foreach ($p in $pairs) { Assert-Equal (& $above $p[0]) $p[1] "$($p[0])`n$($t -join "`n")" }
    # a property line's comment stands above the tool's own "SAP section" line, which is read as the tool's from there on
    $i = [Array]::IndexOf($t, '* columns')
    Assert-Match $t[$i + 1] '^\* SAP section ' ($t -join "`n")
    Assert-Match $t[$i + 2] '^1 3 PRIS ' ($t -join "`n")
    # as it was: a semicolon, a double quote, a long line, an empty one, its spacing
    foreach ($line in '* a second line; with a semicolon and a "quote"', '* a long one a long one a long one a long one a long one a long one a long one a long one a long one, to its end', '*', '*   indented   and    spaced') {
        Assert-True ([Array]::IndexOf($t, $line) -ge 0) "$line`n$($t -join "`n")"
    }
    # the opening block and the job information, at the top; what stood after FINISH, at the end
    Assert-Equal (($t[0..7]) -join '|') 'STAAD SPACE|START JOB INFORMATION|ENGINEER DATE 01-Jan-26|JOB NAME Made-up portal|END JOB INFORMATION|* A made-up portal, to try comments on|* a second line; with a semicolon and a "quote"|* still the opening block'
    Assert-Match $t[8] '^\* Written by Pluto ' 'then the tool''s own header'
    Assert-Equal "$($t[$t.Count - 2])|$($t[$t.Count - 1])" 'FINISH|* after the end'
    # a comment whose line is not written again (a load of nothing) is at the head of its block
    Assert-Equal $t[[Array]::IndexOf($t, 'DEFINE REFERENCE LOADS') + 1] '* a load of nothing, kept for later' ($t -join "`n")
    # every comment once
    foreach ($c in @($noted -split "`r?`n" | Where-Object { $_.StartsWith('*') })) { Assert-Equal @($t | Where-Object { $_ -eq $c }).Count 1 $c }
}

Test 'the written file, read and written again, holds the engineer''s comments once and in the same places; a SAP export holds none; a file with no comments gets none' {
    $o = Invoke-Frame -In (Join-Path $tmp 'noted back.std') -Std -S2k -Out (Join-Path $tmp 'noted again')
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o '`[refuse*') 0 ($o -join "`n")
    # (the tool's own header, from "Written by Pluto" to INPUT WIDTH, names the file it was written from, and so differs)
    $mine = {
        param($path)
        $all = @([IO.File]::ReadAllLines($path)); $out = @(); $own = $false
        foreach ($l in $all) { if ($l.StartsWith('* Written by Pluto ')) { $own = $true }; if ($l.StartsWith('INPUT WIDTH')) { $own = $false }; if (-not $own) { $out += $l } }
        return $out
    }
    Assert-Equal ((& $mine (Join-Path $tmp 'noted again.std')) -join "`n") ((& $mine (Join-Path $tmp 'noted back.std')) -join "`n")
    Assert-True (-not [IO.File]::ReadAllText((Join-Path $tmp 'noted again.s2k')).Contains('PLUTO STAAD')) 'SAP gets none of the model''s STAAD data, the comments among it'
    # no comments in, none out but the tool's own
    $bare = (@($noted -split "`r?`n" | Where-Object { -not $_.StartsWith('*') }) -join "`n")
    $o = Invoke-Frame -In (Set-Model 'bare.std' $bare) -Std -Out (Join-Path $tmp 'bare back')
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $b = @([IO.File]::ReadAllLines((Join-Path $tmp 'bare back.std')))
    Assert-True (@($b | Where-Object { $_.StartsWith('* Written by Pluto ') }).Count -eq 1) ($b -join "`n")
    # (outside its header the tool writes one kind of comment here: a section's name above its property line)
    Assert-Equal @(& $mine (Join-Path $tmp 'bare back.std') | Where-Object { $_.StartsWith('*') -and -not $_.StartsWith('* SAP section ') }).Count 0 ($b -join "`n")
}

Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue

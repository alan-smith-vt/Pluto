# PlateStress.Tests.ps1 -- a plate model's results, read with the original plate parsers of the Pluto lib
# (scripts\lib\readers\ANLReader.cs: AnlIndexer, AnlUnitStamper, AnlNodeParser, AnlGroupParser, AnlGeomParser,
# AnlStressParser) and with the reader made of them (AnlPlateReader), on two files.
#
# fixtures\plate-demo.anl is written by hand: it is laid out as STAAD lays out its input echo and its two element
# stress tables (PRINT ELEMENT STRESSES, PRINT ELEMENT JOINT STRESSES), and its numbers come from no analysis. Three
# elements (two quadrilaterals and a triangle), two load cases, a table of every element's centre, a table of two
# elements' corners, and one element again under FEET KIP.
#
# scripts\lib\probes\plate-stress-probe.anl is a real output (2026-12-03): the probe beside it, a made-up plate, run
# by the engineer in STAAD.Pro 2025. It is the proof of the layout: five stress tables, each closed by the maxima
# STAAD prints itself, which the reading is held against.

$fixture = Join-Path $script:Fixtures 'plate-demo.anl'
$dir = New-TestDir 'platestress'
$inv = [Globalization.CultureInfo]::InvariantCulture

# every record of a file, read as StaadModel reads them: the same parsers in the same order
function Read-PlateRecords([string]$Anl) {
    $sections = [AnlIndexer]::IndexFile($Anl, $false, $null)
    [AnlUnitStamper]::StampUnits($Anl, $sections)
    $anp = New-Object AnlNodeParser $Anl; $anp.Quiet = $true
    $anp.ParseSection(@($sections | Where-Object { $_.Name.ToUpper().Contains('JOINT COORDINATES') })[0])
    $nodes = New-Object 'System.Collections.Generic.Dictionary[int,Node]'
    foreach ($n in $anp.Nodes) { $nodes[$n.id] = $n }
    $grp = New-Object AnlGroupParser $Anl
    foreach ($s in $sections) { if ($s.Name.ToUpper().Contains('ELEMENT PROPERTY')) { $grp.ParseThickness($s) } }
    $geo = New-Object AnlGeomParser $Anl; $geo.Quiet = $true
    $geo.ParseElementSection(@($sections | Where-Object { $_.Name.ToUpper().Contains('ELEMENT INCIDENCES') })[0], $nodes, $grp.Thickness)
    $elems = New-Object 'System.Collections.Generic.Dictionary[int,Element]'
    foreach ($e in $geo.Elements) { $elems[$e.id] = $e }
    $asp = New-Object AnlStressParser $Anl
    foreach ($s in $sections) { if ($s.Name.ToUpper().Contains('STRESSES')) { $asp.ParseSection($s, $elems, [CoordFrame]::Local, $false) } }
    return , $asp.Stresses
}
$near = { param([float[]]$got, [double[]]$want) if ($null -eq $got -or $got.Length -ne $want.Length) { return $false }; for ($i = 0; $i -lt $want.Length; $i++) { if ([Math]::Abs($got[$i] - $want[$i]) -gt 1e-3 * [Math]::Max(1, [Math]::Abs($want[$i]))) { return $false } }; $true }

Test 'the original parser reads both tables as it did: a record per element centre, per corner and per load case, its eight values in lb and in' {
    $recs = Read-PlateRecords $fixture
    Assert-Equal $recs.Count 26 'six centres, then two elements with their corners under two cases (4 + 14), then two centres under FEET KIP'
    Assert-Equal (@($recs | ForEach-Object { "$($_.elemID)/$($_.node)/$($_.LC)" })[0..7] -join ' ') '1/-1/1 1/-1/2 2/-1/1 2/-1/2 201/-1/1 201/-1/2 1/-1/1 1/1/1'
    # Sf: Sx Sxy SQx Sy SQy Mx Mxy My (kip and in in the file: lb and in here)
    Assert-True (& $near $recs[0].Sf @(100, 10, 100, 50, 50, 500, 50, 300)) ($recs[0].Sf -join ' ')
    $corner = @($recs | Where-Object { $_.elemID -eq 1 -and $_.node -eq 5 -and $_.LC -eq 1 })[0]
    Assert-True (& $near $corner.Sf @(100, 10, 100, 50, 50, -1850, 110, -950)) ($corner.Sf -join ' ')
    Assert-Equal "$($corner.t)" '0.75' 'the element''s thickness goes with the record'
    # the same element printed under FEET KIP reads the same
    Assert-True (& $near $recs[24].Sf @(100, 10, 100, 50, 50, 500, 50, 300)) ($recs[24].Sf -join ' ')
    Assert-Equal (@($recs | Where-Object { $_.elemID -eq 201 } | ForEach-Object { $_.node } | Sort-Object -Unique) -join ',') '-1,3,6,7' 'a triangle has three corners'
}

Test 'beside them it keeps what STAAD prints for the same point: von Mises on both faces, and each face''s SMAX, SMIN, TMAX and ANGLE' {
    $recs = Read-PlateRecords $fixture
    Assert-Equal "$($recs[0].VonT)|$($recs[0].VonB)" '5100|5200'
    Assert-True (& $near $recs[0].Top @(5300, 1100, 2100, 10)) ($recs[0].Top -join ' ')
    Assert-True (& $near $recs[0].Bot @(-1000, -5400, 2200, 10)) ($recs[0].Bot -join ' ')
    $corner = @($recs | Where-Object { $_.elemID -eq 1 -and $_.node -eq 5 -and $_.LC -eq 1 })[0]
    Assert-Equal "$($corner.VonT)|$($corner.VonB)" '18400|18100'
    Assert-True (& $near $corner.Top @(19900, 3900, 8000, 14)) ($corner.Top -join ' ')
    Assert-True (& $near $corner.Bot @(-3800, -19600, 7900, 14)) ($corner.Bot -join ' ')
    # under FEET KIP: 4320 kip per ft2 is 30000 lb per in2; the angle is not a stress
    Assert-True (& $near $recs[25].Top @(1000, -3200, 30000, -80)) ($recs[25].Top -join ' ')
    Assert-True (@($recs | Where-Object { $null -eq $_.Top -or $null -eq $_.Bot -or [float]::IsNaN($_.VonT) }).Count -eq 0) 'every record has them'
}

$line = { param($x) "$($x.Point): $($x.Quantity)=$($x.Value.ToString('0.###', $inv)) $($x.Unit) $($x.Where) LC $($x.LoadCase) $($x.Face)".Trim() }

Test 'the plate reader gives a model''s largest of each over the centres and over the corners, with its element, its corner, and its load case' {
    $r = [AnlPlateReader]::Read($fixture)
    Assert-Equal "$($r.Ok)|$($r.Joints)|$($r.Elements)|$($r.CentreRecords)|$($r.CornerRecords)|$($r.LoadCases -join ',')" 'True|7|3|12|14|1,2'
    Assert-Equal ($r.Tables -join ' | ') 'PRINT ELEMENT STRESSES | PRINT ELEMENT JOINT STRESSES | PRINT ELEMENT STRESSES'
    Assert-Equal (@($r.Largest | ForEach-Object { & $line $_ }) -join "`n") (@(
        'Centre: Von Mises, top=7.25 ksi element 2 (centre) LC 1 top',
        'Centre: Von Mises, bottom=7.05 ksi element 2 (centre) LC 1 bottom',
        'Centre: SMAX=7.4 ksi element 2 (centre) LC 1 top',
        'Centre: SMIN=-7.2 ksi element 2 (centre) LC 1 bottom',
        'Centre: TMAX=30 ksi element 1 (centre) LC 2 top',
        'Centre: MX=0.8 kip-in/in element 2 (centre) LC 1',
        'Centre: MY=1.2 kip-in/in element 2 (centre) LC 1',
        'Centre: MXY=-0.25 kip-in/in element 1 (centre) LC 2',
        'Corner: Von Mises, top=20.9 ksi element 201 at joint 6 LC 2 top',
        'Corner: Von Mises, bottom=21.75 ksi element 201 at joint 6 LC 2 bottom',
        'Corner: SMAX=19.9 ksi element 1 at joint 5 LC 1 top',
        'Corner: SMIN=-22.3 ksi element 201 at joint 6 LC 2 bottom',
        'Corner: TMAX=13.6 ksi element 201 at joint 6 LC 2 bottom',
        'Corner: MX=-1.85 kip-in/in element 1 at joint 5 LC 1',
        'Corner: MY=-1.1 kip-in/in element 201 at joint 6 LC 2',
        'Corner: MXY=0.14 kip-in/in element 201 at joint 6 LC 1') -join "`n") 'the centres, then the corners; the largest in size keeps its sign; the centres'' shear and twisting moment come from the table under FEET KIP'
    Assert-Equal $r.Notes.Count 0
    Assert-Equal "$($r.Printed.Count)|$($r.TablesChecked)" '0|0' 'this file has no maxima of STAAD''s to hold the reading against'
}

Test 'a file with no element stress table gives none, with a note; one with no shell element says so' {
    # the same file with its prints taken out
    $text = [IO.File]::ReadAllText($fixture)
    $cut = $text.Substring(0, $text.IndexOf('PRINT ELEMENT STRESSES ALL')) + "FINISH`r`n"
    $none = Join-Path $dir 'no-stress.anl'
    [IO.File]::WriteAllText($none, $cut)
    $r = [AnlPlateReader]::Read($none)
    Assert-Equal "$($r.Ok)|$($r.PlateModel)|$($r.Elements)|$($r.Largest.Count)" 'True|True|3|0' 'what a model prints is what is reported: this one prints none'
    Assert-Match $r.Notes[0] '^the model prints no element stresses \(no PRINT ELEMENT STRESSES or PRINT ELEMENT JOINT STRESSES after its analysis\): no plate stress is reported$'
    $r = [AnlPlateReader]::Read((Join-Path $script:Fixtures 'frame-demo.anl'))
    Assert-Equal "$($r.Ok)|$($r.PlateModel)" 'False|False' 'no plate model: nothing for it to wait for'
    Assert-Match $r.Problems[0] '^the file has no shell elements \(no ELEMENT INCIDENCES in its input echo\): it is not a plate model, or its input is not echoed$'
}

# ---- a real output: the probe, run in STAAD.Pro 2025
$probe = Join-Path (Join-Path (Join-Path (Join-Path $script:Repo 'scripts') 'lib') 'probes') 'plate-stress-probe.anl'
# (the file as text and back, byte for byte: it holds STAAD's page control characters)
$latin = [Text.Encoding]::GetEncoding(28591)
function Save-Changed([string]$Name, [string]$Find, [string]$With, [int]$Times) {
    $text = [IO.File]::ReadAllText($probe, $latin)
    Assert-Equal ([regex]::Matches($text, [regex]::Escape($Find)).Count) $Times "'$Find' in the probe's output"
    $path = Join-Path $dir $Name
    [IO.File]::WriteAllText($path, $text.Replace($Find, $With), $latin)
    return $path
}

Test 'a real output reads whole: its joints (a comment among them is no joint), its elements, and a record for every row of its five tables' {
    $r = [AnlPlateReader]::Read($probe)
    Assert-Equal "$($r.Ok)|$($r.Joints)|$($r.Elements)|$($r.LoadCases -join ',')" 'True|21|13|1,2,3' 'the comment in the joint list, echoed with its line number, holds three numbers and is no joint'
    Assert-Equal ($r.Tables -join ' | ') 'PRINT ELEMENT STRESSES | PRINT ELEMENT STRESSES | PRINT ELEMENT JOINT STRESSES | PRINT ELEMENT STRESSES | PRINT ELEMENT STRESSES'
    Assert-Equal ($r.TableRecords -join ' ') '39 12 42 13 2' 'thirteen elements under three cases; four; three with their corners (9 and 33); thirteen under one case; two'
    Assert-Equal "$($r.CentreRecords)|$($r.CornerRecords)" '75|33'
    Assert-Equal $r.Notes.Count 0 ($r.Notes -join '; ')
    $recs = Read-PlateRecords $probe
    Assert-Equal $recs.Count 108
    Assert-True (@($recs | Where-Object { $null -eq $_.Top -or $null -eq $_.Bot -or [float]::IsNaN($_.VonT) -or [float]::IsNaN($_.VonB) }).Count -eq 0) 'every record has its von Mises and its TOP and BOTT lines, across the page breaks'
    Assert-Equal (@($recs | Where-Object { $_.elemID -eq 201 -and $_.node -gt 0 } | ForEach-Object { $_.node } | Sort-Object -Unique) -join ',') '14,19,20' 'a triangle has three corners'
    Assert-Equal @($recs | Where-Object { $_.elemID -eq 123456 }).Count 22 'an element number of six digits fills its column and still reads'
}

Test 'its largest values are the file''s own, the centres and the corners apart' {
    $r = [AnlPlateReader]::Read($probe)
    Assert-Equal (@($r.Largest | ForEach-Object { & $line $_ }) -join "`n") (@(
        'Centre: Von Mises, top=34.34 ksi element 3 (centre) LC 1 top',
        'Centre: Von Mises, bottom=33.98 ksi element 3 (centre) LC 1 bottom',
        'Centre: SMAX=37.68 ksi element 3 (centre) LC 1 bottom',
        'Centre: SMIN=-38.05 ksi element 3 (centre) LC 1 top',
        'Centre: TMAX=14.34 ksi element 3 (centre) LC 1 top',
        'Centre: MX=-1.58 kip-in/in element 7 (centre) LC 1',
        'Centre: MY=-3.48 kip-in/in element 3 (centre) LC 1',
        'Centre: MXY=1.06 kip-in/in element 4 (centre) LC 1',
        'Corner: Von Mises, top=36.21 ksi element 1 at joint 2 LC 1 top',
        'Corner: Von Mises, bottom=37.45 ksi element 1 at joint 2 LC 1 bottom',
        'Corner: SMAX=41.31 ksi element 1 at joint 2 LC 1 bottom',
        'Corner: SMIN=-40 ksi element 1 at joint 2 LC 1 top',
        'Corner: TMAX=15.87 ksi element 1 at joint 2 LC 1 bottom',
        'Corner: MX=-3.09 kip-in/in element 1 at joint 6 LC 1',
        'Corner: MY=-3.59 kip-in/in element 1 at joint 2 LC 1',
        'Corner: MXY=-1.11 kip-in/in element 1 at joint 7 LC 1') -join "`n")
}

Test 'a table printed in newtons and millimetres gives the values of the table in kips and inches' {
    $all = Read-PlateRecords $probe
    $recs = @($all | Where-Object { $_.elemID -eq 1 -and $_.node -le 0 -and $_.LC -eq 3 })
    Assert-Equal $recs.Count 5 'element 1 under case 3: once in each table'
    $kip = $recs[0]; $newton = $recs[4]
    # (lb and in: each table prints two decimals of its own unit, and a newton is taken as 0.2248 lb)
    Assert-Equal "$($kip.VonT)|$($kip.VonB)" '15680|16230'
    foreach ($pair in @(@($newton.VonT, $kip.VonT), @($newton.VonB, $kip.VonB), @($newton.Top[0], $kip.Top[0]), @($newton.Top[1], $kip.Top[1]), @($newton.Bot[2], $kip.Bot[2]))) {
        Assert-Near $pair[0] $pair[1] 10 'a stress, lb per in2'
    }
    foreach ($k in 5, 6, 7) { Assert-Near $newton.Sf[$k] $kip.Sf[$k] 7 'a moment per unit width, lb-in per in' }
}

Test 'what is read equals the maxima STAAD prints under each table; a value that does not is a note naming both' {
    $r = [AnlPlateReader]::Read($probe)
    Assert-Equal "$($r.Printed.Count)|$($r.TablesChecked)|$($r.TablesAgree)|$($r.Differences.Count)" '5|5|5|0'
    Assert-Equal (@($r.Printed[0].Value | ForEach-Object { $_.ToString('0.#####', $inv) }) -join ' ') '37.68441 -38.04737 14.34341 34.3377 38.04737'
    Assert-Equal "$($r.Printed[2].Plate -join ' ')|$($r.Printed[2].Case -join ' ')" '1 1 1 123456 123456|1 1 1 1 1' 'under the corner table the principal and shear maxima are a corner''s, the von Mises and Tresca maxima a centre''s'
    Assert-Equal ($r.Printed[4].Value[0].ToString('0.####', $inv)) '116.6924' 'each in its table''s own units'
    # one value of the first table changed, as a column read wrong would be
    $r = [AnlPlateReader]::Read((Save-Changed 'probe-changed.anl' '34.34       33.98' '44.34       33.98' 1))
    Assert-Equal "$($r.TablesChecked)|$($r.TablesAgree)|$($r.Differences.Count)" '5|4|1'
    Assert-Equal $r.Differences[0] 'stress table 1 (PRINT ELEMENT STRESSES): the largest von Mises stress at the centres read is 44.34, and STAAD prints 34.3377 for plate 3, case 1 (in the table''s units)'
    Assert-True ($r.Notes -contains $r.Differences[0]) 'a difference is among the notes'
}

Test 'the table is found whether its command names every element, a list, or none' {
    $r = [AnlPlateReader]::Read((Save-Changed 'probe-bare.anl' 'PRINT ELEMENT STRESSES ALL' 'PRINT ELEMENT STRESSES' 2))
    Assert-Equal "$($r.TableRecords -join ' ')|$($r.TablesAgree)" '39 12 42 13 2|5'
}

Test 'a joint given twice in the input echo is said in words' {
    $r = [AnlPlateReader]::Read((Save-Changed 'probe-twice.anl' '    18. 101 8 6 4' '    18. 101 8 6 4; 7 4 0 4' 1))
    Assert-Equal "$($r.Ok)|$($r.Largest.Count)" 'False|0'
    Assert-Equal $r.Problems[0] 'joint 7 is given twice in the file''s input echo (JOINT COORDINATES): the model cannot be read'
}

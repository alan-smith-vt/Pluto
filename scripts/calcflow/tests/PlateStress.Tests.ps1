# PlateStress.Tests.ps1 -- a plate model's results, read with the original plate parsers of the Pluto lib
# (scripts\lib\readers\ANLReader.cs: AnlIndexer, AnlUnitStamper, AnlNodeParser, AnlGroupParser, AnlGeomParser,
# AnlStressParser) and with the reader made of them (AnlPlateReader), on fixtures\plate-demo.anl.
#
# That file is written by hand: it is laid out as STAAD lays out its input echo and its two element stress tables
# (PRINT ELEMENT STRESSES, PRINT ELEMENT JOINT STRESSES), and its numbers come from no analysis. Three elements (two
# quadrilaterals and a triangle), two load cases, a table of every element's centre, a table of two elements'
# corners, and one element again under FEET KIP. It is no real STAAD output: the probe's .anl
# (scripts\lib\probes\plate-stress-probe.std, run in STAAD) is to take its place as the proof.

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

Test 'the plate reader gives a model''s largest of each, with its element, its corner or centre, and its load case' {
    $r = [AnlPlateReader]::Read($fixture)
    Assert-Equal "$($r.Ok)|$($r.Joints)|$($r.Elements)|$($r.CentreRecords)|$($r.CornerRecords)|$($r.LoadCases -join ',')" 'True|7|3|12|14|1,2'
    Assert-Equal ($r.Tables -join ' | ') 'PRINT ELEMENT STRESSES | PRINT ELEMENT JOINT STRESSES | PRINT ELEMENT STRESSES'
    Assert-Equal (@($r.Largest | ForEach-Object { "$($_.Quantity)=$($_.Value.ToString('0.###', $inv)) $($_.Unit) $($_.Where) LC $($_.LoadCase) $($_.Face)".Trim() }) -join "`n") (@(
        'Von Mises, top=20.9 ksi element 201 at joint 6 LC 2 top',
        'Von Mises, bottom=21.75 ksi element 201 at joint 6 LC 2 bottom',
        'SMAX=19.9 ksi element 1 at joint 5 LC 1 top',
        'SMIN=-22.3 ksi element 201 at joint 6 LC 2 bottom',
        'TMAX=30 ksi element 1 (centre) LC 2 top',
        'MX=-1.85 kip-in/in element 1 at joint 5 LC 1',
        'MY=1.2 kip-in/in element 2 (centre) LC 1',
        'MXY=-0.25 kip-in/in element 1 (centre) LC 2') -join "`n") 'the largest in size keeps its sign; the shear and the twisting moment come from the table under FEET KIP'
    Assert-Equal $r.Notes.Count 0
}

Test 'a file with no element stress table, and one with no shell element, say so' {
    # the same file with its prints taken out
    $text = [IO.File]::ReadAllText($fixture)
    $cut = $text.Substring(0, $text.IndexOf('PRINT ELEMENT STRESSES ALL')) + "FINISH`r`n"
    $none = Join-Path $dir 'no-stress.anl'
    [IO.File]::WriteAllText($none, $cut)
    $r = [AnlPlateReader]::Read($none)
    Assert-Equal "$($r.Ok)|$($r.PlateModel)|$($r.Elements)|$($r.Largest.Count)" 'False|True|3|0'
    Assert-Match $r.Problems[0] '^the file prints no element stresses: the model needs PRINT ELEMENT STRESSES \(or PRINT ELEMENT JOINT STRESSES\) after PERFORM ANALYSIS$'
    $r = [AnlPlateReader]::Read((Join-Path $script:Fixtures 'frame-demo.anl'))
    Assert-Equal "$($r.Ok)|$($r.PlateModel)" 'False|False' 'no plate model: nothing for it to wait for'
    Assert-Match $r.Problems[0] '^the file has no shell elements \(no ELEMENT INCIDENCES in its input echo\): it is not a plate model, or its input is not echoed$'
}

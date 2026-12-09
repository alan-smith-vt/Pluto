# Summary.Tests.ps1 -- the design summary on the fixture project with every status at once: the column-base group
# over the limit (each base with the DCRs of its own demand rows), the brace failed at its second step, one beam end
# never run, the other invalid, an excluded member end and one of an unknown type (a gap). The joint rollup, the
# check columns, the colours, and CalcFlow.ps1 summary. Then what the summary holds beside the connections: STAAD's
# member code checks (the fixture's one, and the frame probe's real output) and the Overview tab.

$dir = New-TestDir 'summary'
$P = New-CfFixtureProject (Join-Path $dir 'proj') @{ 'J5-M5B' = @{ Type = 'BC-WELD'; Disposition = 'Excluded'; Comment = 'by others' }; 'J6-M6A' = @{ Type = 'NO-SUCH-TYPE' } }
$plan = New-CfFixturePlan $P -AllowGaps
$lib = [CalcFlow.Library]::Load($P.Library)
$reg = [CalcFlow.Register]::Load($P.Register)
$script:Spec = Get-Spec $lib
$jobs = [CalcFlow.CalcJob]::FromPlan($plan, $lib, $P.Templates)
$runner = New-Object CalcFlow.CalcRunner -ArgumentList @($P.Work, 'R01', $P.Package)

# run 1: the bases at 2 + the usual DCR; the brace's second step (the 0.375 weld) falls over; J2-M2A left out
$e1 = New-Engine { param($b, $t, $d)
    if ($t.Template -eq 'BP') { $d['Calc!dcr_all'] = 2 + [double]$d['Calc!dcr_all'] }
    if ($t.Template -eq 'WG-RECT' -and [double](Get-Cell $b 'Rect. Fillet Weld Group!B6').Value -eq 0.375) { throw 'engine fell over' }
}
$some = New-Object 'System.Collections.Generic.List[string]'; foreach ($c in 'G-BP', 'J1-M4A', 'J3-M2B') { $some.Add($c) }
[void]$runner.Run($e1, $runner.Due($jobs, $false, $some))
# run 2: J3-M2B again, its DCR an error value
$e2 = New-Engine { param($b, $t, $d) if ($t.Template -eq 'WG-I') { $d['I Fillet Weld Group!F58'] = [CalcFlow.CellError]::new('#DIV/0!') } }
$one = New-Object 'System.Collections.Generic.List[string]'; $one.Add('J3-M2B')
[void]$runner.Run($e2, $runner.Due($jobs, $true, $one))
$sum = [CalcFlow.Summary]::Build($plan, $lib, $reg, $P.Work, 'R01')

function Get-Conn([string]$Id) { return @($sum.Connections | Where-Object { $_.Conn.Connection -eq $Id })[0] }
function Get-CellText($Cell) { if ($Cell -is [CalcFlow.XCell]) { return "$($Cell.Value)" }; return "$Cell" }
$book = $null
function Get-Book { if (-not $script:book) { $script:book = [CalcFlow.Xlsx]::Read([CalcFlow.Summary]::Write($sum, (Join-Path $dir 'written'), $P.Plan)) }; return $script:book }

Test 'every status of the ladder, each with why' {
    $got = @($sum.Connections | Sort-Object { $_.Conn.Connection } | ForEach-Object { "$($_.Conn.Connection)=$($_.Status)" }) -join ' '
    Assert-Equal $got 'J1-M1A=Over limit J1-M4A=Failed J2-M2A=Not run J3-M2B=Invalid J4-M3B=Over limit J5-M5B=Excluded J6-M6A=Gaps'
    Assert-Match (Get-Conn 'J1-M4A').Why 'step 2: .*not calculated'
    Assert-Match (Get-Conn 'J2-M2A').Why 'never run'
    Assert-Match (Get-Conn 'J3-M2B').Why 'Governing DCR is #DIV/0!'
    Assert-Match (Get-Conn 'J6-M6A').Why "type 'NO-SUCH-TYPE' is not in the calc library"
    Assert-Equal (Get-Conn 'J5-M5B').Why 'by others'
    Assert-Match (Get-Conn 'J1-M1A').Why 'Base plate above 1'
}

Test "a group's connections each carry the DCRs of their own demand rows; the check columns; records and engine" {
    foreach ($c in 'J1-M1A', 'J4-M3B') {
        $mine = @($plan.Demands | Where-Object { $_['Calc'] -eq 'G-BP' -and $_['Connection'] -eq $c } | ForEach-Object {
            2 + ([Math]::Abs([double]$_['Fx (kip)']) + [Math]::Abs([double]$_['Fy (kip)']) + [Math]::Abs([double]$_['Fz (kip)'])) / 10 } | Measure-Object -Maximum).Maximum
        $x = Get-Conn $c
        Assert-Near $x.Max $mine 1e-12 $c
        Assert-Equal $x.GoverningCheck 'Base plate'
        Assert-Near ([double]$x.CheckValues['Base plate']) $mine 1e-12
        Assert-Equal "$($x.Engine) $($x.Rev)" 'Scripted 1 R01'
        Assert-Match $x.Records 'FilledInCalcs[\\/]R01[\\/]BP_.*G-BP\.xlsx'
    }
    Assert-True ((Get-Conn 'J1-M1A').Max -ne (Get-Conn 'J4-M3B').Max) 'the two bases differ'
    Assert-Equal ($sum.CheckNames -join ',') 'Base plate,Weld'
    Assert-True ((Get-Conn 'J1-M4A').CheckValues.ContainsKey('Weld')) 'the step that ran still shows its DCR'
}

Test 'joints: the worst connection at each, and the counts' {
    $sheets = [CalcFlow.Summary]::Sheets($sum, 'plan')
    $j = @($sheets | Where-Object { $_.Name -eq 'Joints' })[0]
    Assert-Equal $j.Name 'Joints'
    $rows = @{}
    for ($r = 2; $r -lt $j.Rows.Count; $r++) { $cells = @($j.Rows[$r] | ForEach-Object { if ($_ -is [CalcFlow.XCell]) { "$($_.Value)" } else { "$_" } }); $rows[$cells[0]] = $cells }
    # Node, Beam ends, Worst Status, Max DCR, Governing Connection, At, OK, Over limit, Invalid, Failed, Not run, Gaps, Excluded
    Assert-Equal (@($j.Rows[1] | ForEach-Object { $_.Value })[0, 1, 4, 5] -join '|') 'Node|Beam ends|Governing Connection|At'
    Assert-Equal (($rows['1'])[2, 1, 7, 9] -join ' ') 'Over limit 2 1 1'
    Assert-Match (($rows['1'])[4, 5] -join ' ') '^\S+ beam \d+, end [IJ]$' 'the worst one by the name given to it, and the beam end it is at'
    Assert-Equal ($rows['3'])[2] 'Invalid'
    Assert-Equal ($rows['5'])[2] 'Excluded'
    Assert-Equal ($rows['6'])[2] 'Gaps'
}

Test 'the colours: statuses, DCRs above the limit, problems; numbers are numbers' {
    $sheets = [CalcFlow.Summary]::Sheets($sum, 'plan')
    $c = @($sheets | Where-Object { $_.Name -eq 'Connections' })[0]
    Assert-Equal (@($sheets | ForEach-Object { $_.Name }) -join ' | ') 'Overview | Connections | Joints | Forces used | Calcs | Filled-in copies | Members | Member checks | Problems'
    $texts = @($c.CondFormats | Where-Object { $_.EqualsText } | ForEach-Object { $_.EqualsText })
    foreach ($t in 'OK', 'Over limit', 'Invalid', 'Failed', 'Not run', 'Excluded') { Assert-True ($texts -contains $t) "no colour for $t" }
    $over = @($c.CondFormats | Where-Object { $_.Operator -eq 'greaterThan' })
    Assert-True ($over.Count -ge 3) 'Max DCR and each check column'
    Assert-Equal $over[0].Value 1
    Assert-Equal "$($over[0].Style.Color)|$($over[0].Style.Bold)|$($over[0].Style.Fill)" 'FF9C0006|True|' 'a DCR above the limit: bold dark red, no fill'
    $ok = @($c.CondFormats | Where-Object { $_.EqualsText -eq 'OK' })[0]; $bad = @($c.CondFormats | Where-Object { $_.EqualsText -eq 'Over limit' })[0]
    Assert-Equal "$($ok.Style.Fill)/$($ok.Style.Color) $($bad.Style.Fill)/$($bad.Style.Color)" 'FFC6EFCE/FF006100 FFFFC7CE/FF9C0006' 'soft fills with dark text of the same hue'
    $maxCol = [Array]::IndexOf([string[]]@($c.Rows[1] | ForEach-Object { $_.Value }), 'Max DCR')
    $first = $c.Rows[2][$maxCol]
    Assert-True ($first.Value -is [double]) 'Max DCR is a number'
    Assert-Equal $first.Style.NumFmt '0.000'
    $p = @($sheets | Where-Object { $_.Name -eq 'Problems' })[0]
    Assert-True (@($p.CondFormats | Where-Object { $_.EqualsText -eq 'Error' }).Count -eq 1) 'errors coloured'
}

Test 'CalcFlow.ps1 summary writes reports\Design_Summary_<date>.xlsx and exits 1 while a calc is failed or invalid' {
    $o = Invoke-CfCli summary -Plan $P.Plan
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    $path = Join-Path (Join-Path $P.Work 'reports') ('Design_Summary_' + (Get-Date -Format 'yyyy-MM-dd') + '.xlsx')
    Assert-True (Test-Path -LiteralPath $path) ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like 'summary *7 member ends -- 0 OK, 2 over the limit, 1 invalid, 1 failed, 1 not run, 1 gaps / blocked, 1 excluded' }).Count -eq 1) ($o -join "`n")
    $wb = [CalcFlow.Xlsx]::Read($path)
    Assert-Equal @($wb.TableRows('tblSummaryConnections')).Count 7
    $brace = @([CalcFlow.Csv]::ReadTable((Join-Path $P.Work 'data/results/J1-M4A__s1.checks.csv')) | Where-Object { $_['Connection'] -eq '' })[0]
    $s1 = if ([double]$brace['Max DCR'] -gt 1) { 'Over limit' } else { 'OK' }
    Assert-Equal (@($wb.TableRows('tblSummaryCalcs') | ForEach-Object { "$($_['Calc'])/$($_['Step'])=$($_['Status'])" }) -join ' ') "G-BP/1=Over limit J1-M4A/1=$s1 J1-M4A/2=Failed J2-M2A/1=Not run J3-M2B/1=Invalid J6-M6A/=Gaps"
}

Test 'a check named as one of the summary''s own columns is a column of its own, and the summary is written' {
    $s2 = [CalcFlow.Summary]::Build($plan, $lib, $reg, $P.Work, 'R01')
    foreach ($n in 'Status', 'why', 'Weld ') { $s2.CheckNames.Add($n) }
    $cn = @([CalcFlow.Summary]::Sheets($s2, 'plan') | Where-Object { $_.Name -eq 'Connections' })[0]
    $heads = @($cn.Rows[1] | ForEach-Object { $_.Value })
    Assert-Equal (@($heads | Where-Object { $_ -like 'Status*' -or $_ -like 'why*' -or $_ -like 'Why*' -or $_ -like 'Weld*' }) -join ' | ') 'Status | Weld | Status (check) | why (check) | Weld (check) | Why'
    $out = Join-Path $dir 'named-as-columns'
    $path = [CalcFlow.Summary]::Write($s2, $out, $P.Plan)
    Assert-Equal ([CalcFlow.XlsxCheck]::Tables($path) -join '; ') ''
}

Test 'the way from the summary to a filled-in copy: from its folder, with the slashes Excel follows; the copies have a tab' {
    Assert-Equal ([CalcFlow.Summary]::LinkTo('/p/job/calcflow', '/p/job/calcflow/reports', '../FilledInCalcs/R01/a b.xlsx')) '..\..\FilledInCalcs\R01\a b.xlsx'
    Assert-Equal ([CalcFlow.Summary]::LinkTo('/p/job/calcflow', '/p/job/calcflow/reports', '..\FilledInCalcs\R01\a.xlsx')) '..\..\FilledInCalcs\R01\a.xlsx' 'a record written on Windows'
    Assert-Equal ([CalcFlow.Summary]::LinkTo('/p/job/calcflow', '', '../FilledInCalcs/R01/a.xlsx')) '' 'no folder: no link'
    # the written summary: a group's two connections link the calc's one copy, and the copy is on the tab of copies
    $out = Join-Path $dir 'links'
    $path = [CalcFlow.Summary]::Write($sum, $out, $P.Plan)
    $b = [CalcFlow.Xlsx]::Read($path)
    $rows = @($b.TableRows('tblSummaryConnections'))
    $bp = @($rows | Where-Object { $_['Calc'] -eq 'G-BP' })
    Assert-Equal $bp.Count 2
    foreach ($r in $bp) { Assert-Match $r['Records'] '^BP_.*G-BP\.xlsx$' }
    $t = [CalcFlow.TemplateBook]::Open($path).Sheet('Connections')
    $rc = [Array]::IndexOf([string[]]@(0..40 | ForEach-Object { $b.Sheet('Connections').Text(1, $_) }), 'Records')
    $f = $t.Get([int]$bp[0]['__row'] - 1, $rc).Formula
    $m = [regex]::Match($f, '^HYPERLINK\("([^"]+)","([^"]+)"\)$')
    Assert-True $m.Success $f
    Assert-Equal $m.Groups[2].Value $bp[0]['Records'] 'the cell shows the copy''s name'
    Assert-True (Test-Path -LiteralPath (Join-Path $out $m.Groups[1].Value.Replace('\', '/'))) "the link leads to the copy: $($m.Groups[1].Value)"
    $copies = @($b.TableRows('tblSummaryCopies'))
    Assert-True (@($copies | Where-Object { $_['Calc'] -eq 'G-BP' -and $_['Filled-in copy'] -like 'BP_*G-BP.xlsx' }).Count -eq 1) 'the group''s copy is listed'
}

Test 'Connections reads as the workbook does: the name given, the beam, end I or J, the node; the tool''s own columns are folded at the end' {
    $cn = @([CalcFlow.Summary]::Sheets($sum, 'plan') | Where-Object { $_.Name -eq 'Connections' })[0]
    $heads = [string[]]@($cn.Rows[1] | ForEach-Object { $_.Value })
    Assert-Equal ($heads[0..8] -join ' | ') 'Connection | Beam | End | Node | Status | Max DCR | Governing Check | Governing Mode | Governing Case'
    $tools = [Array]::IndexOf($heads, 'Beam end')
    Assert-Equal ($heads[$tools..($heads.Count - 1)] -join ' | ') 'Beam end | Calc | Group | Disposition | Step | Engine | Rev | Last Run'
    Assert-Equal ($heads[($tools - 2)..($tools - 1)] -join ' | ') 'Why | Records' 'why and the record close what is read; the tool''s columns come after'
    Assert-Equal (@($cn.ColGroups | ForEach-Object { $_ -join ',' }) -join ' ') "$tools,$($heads.Count - 1),1" 'folded behind a +'
    $x = Get-Conn 'J4-M3B'
    $row = $null
    for ($r = 2; $r -lt $cn.Rows.Count; $r++) { if ((Get-CellText $cn.Rows[$r][$tools]) -eq 'J4-M3B') { $row = $cn.Rows[$r] } }
    Assert-Equal (@(0..3 | ForEach-Object { Get-CellText $row[$_] }) -join ' | ') "$($x.Conn.Type) | 3 | J | 4" 'STAAD''s end B is the workbook''s end J'
    Assert-Equal ([CalcFlow.Summary]::EndWords($x.Conn)) 'beam 3, end J'
    Assert-Equal "$([CalcFlow.Summary]::EndLetter('A'))$([CalcFlow.Summary]::EndLetter('b'))$([CalcFlow.Summary]::EndLetter('I'))" 'IJI'
}

Test 'Forces used: every force row a calc was given, by connection, beam, end and load case, as the plan wrote them' {
    $f = @([CalcFlow.Summary]::Sheets($sum, 'plan') | Where-Object { $_.Name -eq 'Forces used' })[0]
    $heads = [string[]]@($f.Rows[1] | ForEach-Object { $_.Value })
    Assert-Equal ($heads[0..3] -join ' | ') 'Connection | Beam | End | Load case'
    Assert-Equal ($heads[($heads.Count - 4)..($heads.Count - 1)] -join ' | ') 'What the row is | Template | Calc | Step'
    Assert-Equal ($f.Rows.Count - 2) $plan.Demands.Count 'a row for each of the plan''s'
    foreach ($k in 'Fx (kip)', 'Fy (kip)', 'Fz (kip)') { Assert-True ($heads -contains $k) "no column $k" }
    # a base of the group: its rows are the plan's, value for value
    $x = Get-Conn 'J4-M3B'
    $mine = @($plan.Demands | Where-Object { $_['Connection'] -eq 'J4-M3B' })
    $ix = @{}; for ($i = 0; $i -lt $heads.Count; $i++) { $ix[$heads[$i]] = $i }
    $rows = New-Object System.Collections.ArrayList
    for ($r = 2; $r -lt $f.Rows.Count; $r++) { $c = $f.Rows[$r]; if ((Get-CellText $c[0]) -eq $x.Conn.Type -and (Get-CellText $c[1]) -eq '3' -and (Get-CellText $c[2]) -eq 'J') { [void]$rows.Add($c) } }
    Assert-Equal $rows.Count $mine.Count
    Assert-True ($mine.Count -gt 0) 'the fixture gives the base forces'
    for ($i = 0; $i -lt $mine.Count; $i++) {
        Assert-Equal (Get-CellText $rows[$i][$ix['Load case']]) $mine[$i]['LC']
        Assert-Near ([double](Get-CellText $rows[$i][$ix['Fx (kip)']])) ([double]$mine[$i]['Fx (kip)']) 1e-12
        Assert-Near ([double](Get-CellText $rows[$i][$ix['Fy (kip)']])) ([double]$mine[$i]['Fy (kip)']) 1e-12
    }
    # written, the tab is a table and its numbers are numbers
    $rowsB = @((Get-Book).TableRows('tblSummaryForces'))
    Assert-Equal $rowsB.Count $plan.Demands.Count
}

Test 'what the reader of the results noted is on Problems and in the Overview''s count' {
    $pkg = Join-Path $dir 'noted'
    Copy-Item -LiteralPath $P.Package -Destination $pkg -Recurse
    $man = Join-Path $pkg 'manifest.json'
    $text = [IO.File]::ReadAllText($man)
    Assert-True ($text -match '"problems"\s*:\s*\[') 'the manifest lists problems'
    $text = [regex]::Replace($text, '"problems"\s*:\s*\[[^\]]*\]', '"problems": [ { "severity": "Warning", "code": "FORCE_GAP", "message": "member 9: no forces printed for case 4" } ]')
    [IO.File]::WriteAllText($man, $text)
    Assert-Equal (@([CalcFlow.ModelData]::ProblemsIn($pkg) | ForEach-Object { $_ -join '|' }) -join ' ') 'Warning|FORCE_GAP|member 9: no forces printed for case 4'
    Assert-Equal @([CalcFlow.ModelData]::ProblemsIn((Join-Path $dir 'no-such-folder'))).Count 0 'no package, no notes'
    $s3 = [CalcFlow.Summary]::Build($plan, $lib, $reg, $P.Work, 'R01')
    $s3.ReaderNotes.Clear(); foreach ($n in [CalcFlow.ModelData]::ProblemsIn($pkg)) { $s3.ReaderNotes.Add($n) }
    $b = [CalcFlow.Xlsx]::Read([CalcFlow.Summary]::Write($s3, (Join-Path $dir 'noted-out'), $P.Plan))
    $note = @($b.TableRows('tblSummaryProblems') | Where-Object { $_['Code'] -eq 'FORCE_GAP' })
    Assert-Equal $note.Count 1
    Assert-Equal "$($note[0]['Severity'])|$($note[0]['Calc'])|$($note[0]['Message'])" 'Warning|(the model''s results)|member 9: no forces printed for case 4'
    $listed = @($b.TableRows('tblSummaryOverview') | Where-Object { $_['Part'] -eq 'Problems' -and $_['What'] -eq 'Listed' })[0]
    Assert-Equal $listed['Value'] "$($s3.Problems.Count + 1)"
}

Test 'the latest summary is written beside the workbook, with its links from there; a work folder on its own gets none' {
    Assert-Equal ([CalcFlow.Summary]::WriteLatest($sum, $P.Plan)) '' 'the fixture''s work folder has no CalcFlow.xlsx above it'
    $proj = Join-Path $dir 'beside'
    $work = Join-Path $proj 'calcflow'
    [void](New-Item -ItemType Directory -Force -Path $proj)
    Copy-Item -LiteralPath $P.Work -Destination $work -Recurse
    Copy-Item -LiteralPath (Join-Path (Split-Path $P.Work -Parent) 'FilledInCalcs') -Destination (Join-Path $proj 'FilledInCalcs') -Recurse
    Copy-Item -LiteralPath (Get-ChildItem -LiteralPath (Join-Path $dir 'links') -Filter '*.xlsx')[0].FullName -Destination (Join-Path $proj 'CalcFlow.xlsx')     # (any workbook of that name)
    $was = $sum.WorkDir
    try {
        $sum.WorkDir = $work
        $path = [CalcFlow.Summary]::WriteLatest($sum, $P.Plan)
        Assert-Equal $path (Join-Path $proj 'Design_Summary.xlsx')
        $t = [CalcFlow.TemplateBook]::Open($path).Sheet('Connections')
        $links = @($t.Cells.Values | Where-Object { $_.IsFormula -and $_.Formula -like 'HYPERLINK(*' } | ForEach-Object { [regex]::Match($_.Formula, '^HYPERLINK\("([^"]+)"').Groups[1].Value } | Sort-Object -Unique)
        Assert-True ($links.Count -ge 1) 'records are links'
        foreach ($l in $links) {
            Assert-Match $l '^FilledInCalcs\\R01\\' 'from the project folder, no way up'
            Assert-True (Test-Path -LiteralPath (Join-Path $proj $l.Replace('\', '/'))) "the link leads to the copy: $l"
        }
        # written over by the next run, not numbered
        $again = [CalcFlow.Summary]::WriteLatest($sum, $P.Plan)
        Assert-Equal $again $path
        Assert-Equal @(Get-ChildItem -LiteralPath $proj -Filter 'Design_Summary*.xlsx').Count 1
    } finally { $sum.WorkDir = $was }
}

# ---- beside the connections: STAAD's member code checks, and the Overview
$memberLine = { param($r) "$($r['Member'])|$($r['Section'])|$($r['Status'])|$($r['Ratio'])|$($r['Critical'])|$($r['LC'])|$($r['Check'])|$($r['Checks'])|$($r['Failed'])" }

Test 'the workbook is the design summary: Overview first, the members after the calcs, each tab a table' {
    $b = Get-Book
    Assert-Equal (@($b.Sheets | ForEach-Object { $_.Name }) -join ' | ') 'Overview | Connections | Joints | Forces used | Calcs | Filled-in copies | Members | Member checks | Problems' 'no template of the fixture makes a model: no Models tab'
    Assert-Match ([IO.Path]::GetFileName(@(Get-ChildItem -LiteralPath (Join-Path $dir 'written'))[0].FullName)) '^Design_Summary_\d{4}-\d\d-\d\d\.xlsx$'
    foreach ($t in 'tblSummaryOverview', 'tblSummaryMembers', 'tblSummaryMemberChecks') { Assert-True ($null -ne $b.TableRows($t)) "table $t" }
}

Test 'Members: every member of the model, with STAAD''s check that governs it and STAAD''s own status; one the file has no result of says so' {
    $m = $sum.Members
    Assert-Equal "$($m.Any)|$($m.Members.Count)|$($m.Pass)|$($m.Fail)|$($m.NotDesigned)|$($m.NotChecked)" 'True|7|1|0|0|6'
    $rows = @((Get-Book).TableRows('tblSummaryMembers'))
    Assert-Equal (@($rows | ForEach-Object { & $memberLine $_ }) -join "`n") (@(
        '1|W14X90|PASS|0.215|AISC- H1-1B|101|4|1|0',
        '2|W24X55|Not checked|||||0|0',
        '3|W14X90|Not checked|||||0|0',
        '4|HSST6X6X0.375|Not checked|||||0|0',
        '5|W12X26|Not checked|||||0|0',
        '6|W8X31|Not checked|||||0|0',
        '7|W16X26|Not checked|||||0|0') -join "`n")
    Assert-Equal $rows[1]['Note'] 'the file holds no code check result of this member'
    Assert-Equal @((Get-Book).TableRows('tblSummaryMemberChecks')).Count 1
}

Test 'Overview: the counts behind the tabs, each line a link to its tab; the largest DCR and the largest ratio with where they are' {
    $b = Get-Book
    $rows = @($b.TableRows('tblSummaryOverview'))
    $of = { param($part, $what) @($rows | Where-Object { $_['Part'] -eq $part -and $_['What'] -eq $what })[0] }
    Assert-Equal (@('Beam ends with a connection', 'OK', 'Over limit', 'Invalid', 'Failed', 'Not run', 'Gaps / Blocked', 'Excluded' | ForEach-Object { (& $of 'Connections' $_)['Value'] }) -join ' ') '7 0 2 1 1 1 1 1'
    $top = @($sum.Connections | Where-Object { -not [double]::IsNaN($_.Max) } | Sort-Object Max -Descending)[0]
    $dcr = & $of 'Connections' 'Largest DCR'
    Assert-Near ([double]$dcr['Value']) $top.Max 1e-9
    Assert-Match $dcr['Where'] ('^' + [regex]::Escape($top.Conn.Type + ' at ' + [CalcFlow.Summary]::EndWords($top.Conn)) + ' \(') 'in the words of the workbook: the connection''s name, its beam and end'
    Assert-Equal (@('Members of the model', 'PASS', 'FAIL', 'NOT DESIGNED', 'Not checked' | ForEach-Object { (& $of 'Members' $_)['Value'] }) -join ' ') '7 1 0 0 6'
    $ratio = & $of 'Members' 'Largest ratio'
    Assert-Equal "$($ratio['Value'])|$($ratio['Where'])" '0.215|member 1 (AISC- H1-1B, case 101)'
    Assert-Equal @($rows | Where-Object { $_['Part'] -eq 'Plate models' }).Count 0 'no model, no plate lines'
    Assert-Equal (& $of 'Problems' 'Listed')['Value'] "$($sum.Problems.Count + $sum.ReaderNotes.Count)" 'the plan''s and the runs'' problems, and what the reader of the results noted'
    # each Part is a link to its tab; a count that is bad news is red when it is not zero
    $ov = [CalcFlow.TemplateBook]::Open(@(Get-ChildItem -LiteralPath (Join-Path $dir 'written'))[0].FullName).Sheet('Overview')
    $links = @($ov.Cells.Values | Where-Object { $_.IsFormula } | ForEach-Object { $_.Formula } | Sort-Object -Unique)
    Assert-Equal ($links -join ' ; ') 'HYPERLINK("#''Connections''!A1","Connections") ; HYPERLINK("#''Members''!A1","Members") ; HYPERLINK("#''Problems''!A1","Problems")'
}

Test 'on a real output with many checks of each member (the frame probe''s): the governing check is the largest ratio over them, a member with a FAIL is FAIL, one STAAD could not design says so' {
    $pkg = Join-Path $dir 'probe-package'
    [void][FramePackageWriter]::Write([AnlFrameReader]::Read((Join-Path (Join-Path (Join-Path (Join-Path $script:Repo 'scripts') 'lib') 'probes') 'anl-prints-probe.anl')), $pkg)
    $m = [CalcFlow.MemberChecks]::Load($pkg)
    Assert-Equal "$($m.Members.Count)|$($m.Checks.Count)|$($m.Pass)|$($m.Fail)|$($m.NotDesigned)|$($m.NotChecked)" '32|112|12|19|1|0'
    Assert-Equal "$($m.MaxRatio)|$($m.MaxMember)|$($m.MaxCritical)|$($m.MaxCase)|$($m.MaxStatus)" '5.003|233|Eq.H1-1b|104|FAIL'
    $by = @{}; foreach ($r in $m.Members) { $by[$r['Member']] = $r }
    Assert-Equal (& $memberLine $by['101']) '101|W10X49|FAIL|1.952|AISC- H1-3|104|12|7|7' 'seven checks of the member: the twelfth command''s ratio is the largest'
    Assert-Equal (& $memberLine $by['201']) '201|W16X26|FAIL|1.047|Slenderness (C)|4|1|8|2' 'two of its eight checks say FAIL'
    Assert-Equal (& $memberLine $by['103']) '103|W10X49|PASS|0.283|AISC- H1-1|102|12|7|0'
    Assert-Equal "$($by['306']['Status'])|$($by['306']['Ratio'])|$($by['306']['Note'])" 'NOT DESIGNED||DESIGN OF SECTION FOR MEMBER # 306 IS NOT SUPPORTED'
    # the governing row of each member is the one marked on the list of every check, which is Model_Data's Code Check tab
    Assert-Equal @($m.Checks | Where-Object { $_['Governs'] -eq 'Y' }).Count 31 'every member with a ratio has one'
    $md = [CalcFlow.ModelData]::Write([CalcFlow.AnalysisPackage]::Load($pkg), (Join-Path $dir 'probe-data'))
    $code = @([CalcFlow.Xlsx]::Read($md.Path).TableRows('tblCodeCheck'))
    Assert-Equal $code.Count 112
    Assert-Equal (@($code | Select-Object -First 3 | ForEach-Object { "$($_['Member'])/$($_['Check'])/$($_['Status'])/$($_['Ratio'])/$($_['Governs'])" }) -join ' ') (@($m.Checks | Select-Object -First 3 | ForEach-Object { "$($_['Member'])/$($_['Check'])/$($_['Status'])/$($_['Ratio'])/$($_['Governs'])" }) -join ' ')
}

Test 'a model whose results hold no code check: no member tabs, and the Overview says so' {
    $pkg = Join-Path $dir 'no-checks'
    Copy-Item -LiteralPath $P.Package -Destination $pkg -Recurse
    Remove-Item -LiteralPath (Join-Path $pkg 'codechecks.csv')
    $was = $sum.Members
    try {
        $sum.Members = [CalcFlow.MemberChecks]::Load($pkg)
        Assert-Equal "$($sum.Members.Any)|$($sum.Members.Members.Count)" 'False|0'
        $sheets = [CalcFlow.Summary]::Sheets($sum, $P.Plan)
        Assert-Equal (@($sheets | ForEach-Object { $_.Name }) -join ' | ') 'Overview | Connections | Joints | Forces used | Calcs | Filled-in copies | Problems'
        $path = Join-Path $dir 'no-checks.xlsx'
        [CalcFlow.XlsxWriter]::Write($path, [CalcFlow.XOutSheet[]]@($sheets), $null)
        $row = @([CalcFlow.Xlsx]::Read($path).TableRows('tblSummaryOverview') | Where-Object { $_['Part'] -eq 'Members' })
        Assert-Equal "$($row.Count)|$($row[0]['What'])|$($row[0]['Value'])|$($row[0]['Where'])" '1|Members STAAD checked|0|the model''s results hold no member code check (no CHECK CODE result was read)'
    }
    finally { $sum.Members = $was }
}

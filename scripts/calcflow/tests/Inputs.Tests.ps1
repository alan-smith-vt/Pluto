# Inputs.Tests.ps1 -- wrong or missing inputs, caught before a calc runs on them (2026-12-09, from the test users):
#   - a column whose label reads as a value of the model (axial, shear, moment, the beam's section) gets that reading
#     in its Source cell with a ? after it; nothing of the template is calculated until it is confirmed;
#   - text typed where the template's cell holds a number is said by Check, with the connection and the column;
#   - a connection named with no template is said once, not again as "not on the tab";
#   - the calcs that are ready run when another cannot start, and the run ends on the one that could not.
# Every name and number is made up.

$dir = New-TestDir 'inputs'
$anl = Join-Path $script:Fixtures 'frame-demo.anl'
$lib = Join-Path $dir 'library'
New-Item -ItemType Directory -Force -Path $lib | Out-Null
$y = New-Object CalcFlow.XStyle; $y.Fill = 'FFFFFF99'
$s = New-Object CalcFlow.XOutSheet 'Check'
$k = 1
foreach ($in in @(@('Axial force (kip)', 12), @('Shear (kip)', 3), @('Moment (kip-in)', 40), @('Beam section', 'W16X26'), @('Axial capacity (kip)', 50), @('Plate thickness (in)', 0.5))) {
    $s.Set($k, 0, $in[0]); $s.Set($k, 1, (New-Object CalcFlow.XCell $in[1], $y)); $k++
}
$s.Set($k, 0, 'Governing ratio'); $s.Set($k, 1, (New-Object CalcFlow.XFormula 'B2/B6', '0.24'))
[CalcFlow.XlsxWriter]::Write((Join-Path $lib 'Brace Check.xlsx'), [CalcFlow.XOutSheet[]]@($s), $null)
$s = New-Object CalcFlow.XOutSheet 'Check'
$s.Set(1, 0, 'Capacity (kip)'); $s.Set(1, 1, (New-Object CalcFlow.XCell 30, $y))
$s.Set(2, 0, 'Demand (kip)'); $s.Set(2, 1, (New-Object CalcFlow.XCell 12, $y))
$s.Set(3, 0, 'Governing ratio'); $s.Set(3, 1, (New-Object CalcFlow.XFormula 'B3/B2', '0.4'))
[CalcFlow.XlsxWriter]::Write((Join-Path $lib 'Tie Check.xlsx'), [CalcFlow.XOutSheet[]]@($s), $null)
$proj = Join-Path $dir 'proj'
$wb = Join-Path $proj 'CalcFlow.xlsx'
$brace = 'T001 Brace-Check'; $tie = 'T002 Tie-Check'
function Set-Cells([string]$File, [object[]]$Cells) { $t = $File + '.tmp'; Save-Cells $File $t $Cells; Move-Item -LiteralPath $t -Destination $File -Force }
function Get-Sources([string]$Tab) { $t = [CalcFlow.Xlsx]::Read($wb).Sheet($Tab); return (@(1..8 | ForEach-Object { if ($t.Text(4, $_)) { "$($t.Text(4, $_))=$($t.Text(1, $_))" } }) -join ' | ') }
function Get-ColOf([string]$Tab, [string]$Heading) { return Get-Col ([CalcFlow.Xlsx]::Read($wb)) $Tab $Heading 5 }
function Get-ColIx([string]$Letters) { $c = 0; $r = 0; [void][CalcFlow.Xlsx]::ParseRef($Letters + '1', [ref]$c, [ref]$r); return $c }
$said = { param($o, $like) @($o | Where-Object { $_ -like $like }).Count }
function Get-TabXml([string]$File, [string]$Tab) {
    $names = @([CalcFlow.Xlsx]::Read($File).Sheets | ForEach-Object { $_.Name })
    $zip = [IO.Compression.ZipFile]::OpenRead($File)
    try { $r = New-Object IO.StreamReader ($zip.GetEntry("xl/worksheets/sheet$([Array]::IndexOf($names, $Tab) + 1).xml").Open()); $x = $r.ReadToEnd(); $r.Dispose() }
    finally { $zip.Dispose() }
    return $x
}
$new = Invoke-CfCli new -Out $proj -Anl $anl -Templates $lib

Test 'what a label reads as: axial is Fx, torsion Mx, the beam''s section; a shear or a moment is one of two; a capacity, a stress or a dimension is nothing of the model' {
    $cases = @(
        @('Axial force (kip)', 'kip', '12', 'Fx ?'),
        @('Axial load', '', '', 'Fx ?'),
        @('Factored axial, Pu', 'kN', '80', 'Fx ?'),
        @('Torsion (kip-in)', 'kip-in', '5', 'Mx ?'),
        @('Shear (kip)', 'kip', '3', 'Fy or Fz ?'),
        @('Beam shear V', '', '3', 'Fy or Fz ?'),
        @('Moment (kip-in)', 'kip-in', '40', 'My or Mz ?'),
        @('Bending moment', 'kN-m', '', 'My or Mz ?'),
        @('Beam section', '', 'W16X26', 'Beam section ?'),
        @('Member size', '', 'HSS6X6X3/8', 'Beam section ?'),
        @('Column section', '', 'W10X49', 'Beam section or Framed-into section ?'),
        # not a demand of the model
        @('Axial capacity (kip)', 'kip', '50', ''),
        @('Shear strength (kip)', 'kip', '30', ''),
        @('Axial stress (ksi)', 'ksi', '10', ''),
        @('Shear plate thickness (in)', 'in', '0.5', ''),
        @('Bolt shear (kip)', 'kip', '9', ''),
        @('Moment arm (in)', 'in', '3', ''),
        @('Moment of inertia', '', '120', ''),
        @('Shear (in)', 'in', '3', ''),
        @('Section modulus', '', '54', ''),
        @('Section', '', '', ''),
        @('Axial', '', 'yes', ''),
        @('Demand (kip)', 'kip', '12', ''),
        @('', 'kip', '12', ''))
    foreach ($c in $cases) { Assert-Equal ([CalcFlow.ProjectBook]::LabelGuess($c[0], $c[1], $c[2])) $c[3] "label '$($c[0])' unit '$($c[1])' value '$($c[2])'" }
    Assert-Equal "$([CalcFlow.ProjectBook]::IsGuess('Fx ?')) $([CalcFlow.ProjectBook]::IsGuess('Fx')) $([CalcFlow.ProjectBook]::IsGuess('Typed here')) $([CalcFlow.ProjectBook]::GuessOf('Fy or Fz ?'))" 'True False False Fy or Fz'
    # a label that is the force's own name is taken as before, with nothing to confirm
    Assert-Equal ([CalcFlow.ProjectBook]::GuessSource('Fx (kip)', '', 'kip')) 'Fx'
}

Test 'a new workbook: each such column has its reading in the Source row with a ? after it, shown as a cell that is still needed; the others are typed' {
    Assert-Equal $LASTEXITCODE 0 ($new -join "`n")
    Assert-Equal (Get-Sources $brace) 'Axial force (kip)=Fx ? | Shear (kip)=Fy or Fz ? | Moment (kip-in)=My or Mz ? | Beam section=Beam section ? | Axial capacity (kip)=Typed here | Plate thickness (in)=Typed here'
    Assert-Equal (Get-Sources $tie) 'Capacity (kip)=Typed here | Demand (kip)=Typed here'
    $x = Get-TabXml $wb $brace
    Assert-Match $x 'RIGHT\(B2,1\)=&quot;\?&quot;' 'the look of a cell that is still needed, for a Source that ends in ?'
}

Test 'Check stops on a reading that is not confirmed, by its column, and says what to choose; a refresh keeps it as it is' {
    Copy-Item -LiteralPath $anl -Destination (Join-Path $proj 'frame-demo.anl')
    $st = [CalcFlow.Xlsx]::Read($wb).Sheet('Start')
    $row = @(0..60 | Where-Object { $st.Text($_, 0) -eq 'Anl file' })[0] + 1
    Set-Cells $wb @(@('Start', "B$row", 'frame-demo.anl'), @('1 Connections', 'A3', 'BR-1'), @('1 Connections', 'B3', $brace), @('1 Connections', 'A4', 'TC-1'), @('1 Connections', 'B4', $tie),
        @($brace, 'A6', 'BR-1'), @($tie, 'A6', 'TC-1'), @('2 Beam ends', 'H3', 'BR-1'), @('2 Beam ends', 'H4', 'TC-1'), @('3 Load cases', 'D3', 'Y'))
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen       # (the tabs of the templates now in use come up)
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $o = Invoke-CfCli check -Workbook $wb
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (& $said $o "``[fix  ``] ${brace}: column 'Axial force (kip)': its Source is read from the label and not confirmed yet (Fx?): choose Fx in the column's Source row, or 'Typed here' if its value is typed (the + above the headings opens the row)") 1 ($o -join "`n")
    Assert-Equal (& $said $o "``[fix  ``] ${brace}: column 'Shear (kip)': its label reads as a value of the model, and the tool cannot tell which (Fy or Fz?): choose one in the column's Source row, or 'Typed here' if its value is typed (the + above the headings opens the row)") 1 ($o -join "`n")
    Assert-Equal (& $said $o "``[fix  ``] ${brace}: column 'Moment (kip-in)': *") 1 ($o -join "`n")
    Assert-Equal (& $said $o "``[fix  ``] ${brace}: column 'Beam section': its Source is read from the label and not confirmed yet (Beam section?)*") 1 ($o -join "`n")
    Assert-Equal (& $said $o 'check    4 thing(s) to fix in the workbook.*') 1 ($o -join "`n")
    $q = [CalcFlow.Said]::Parts($brace, "column 'Axial force (kip)': its Source is read from the label and not confirmed yet (Fx?): choose Fx in the column's Source row, or 'Typed here' if its value is typed (the + above the headings opens the row)")
    Assert-Equal ($q -join ' | ') "Tab $brace, column 'Axial force (kip)' | Its Source is read from the label and not confirmed yet (Fx?). | Choose Fx in the column's Source row, or 'Typed here' if its value is typed (the + above the headings opens the row)."
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Sources $brace) 'Axial force (kip)=Fx ? | Shear (kip)=Fy or Fz ? | Moment (kip-in)=My or Mz ? | Beam section=Beam section ? | Axial capacity (kip)=Typed here | Plate thickness (in)=Typed here'
}

Test 'confirmed: the reading chosen, another one, or Typed here; Check then passes and the choice is kept by a refresh' {
    Set-Cells $wb @(@($brace, ((Get-ColOf $brace 'Axial force (kip)') + '2'), 'Fx'), @($brace, ((Get-ColOf $brace 'Shear (kip)') + '2'), 'Fy'),
        @($brace, ((Get-ColOf $brace 'Moment (kip-in)') + '2'), 'Typed here'), @($brace, ((Get-ColOf $brace 'Beam section') + '2'), 'Beam section'))
    $o = Invoke-CfCli check -Workbook $wb
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'check    2 of 2 connection calcs are ready*') 1 ($o -join "`n")
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Sources $brace) 'Axial force (kip)=Fx | Shear (kip)=Fy | Moment (kip-in)=Typed here | Beam section=Beam section | Axial capacity (kip)=Typed here | Plate thickness (in)=Typed here'
}

Test 'text typed where the template holds a number is said by Check with its connection and column; a number, a blank and (blank) pass' {
    $col = Get-ColOf $brace 'Plate thickness (in)'
    foreach ($bad in '0,625', 'half inch', '5/8 in') {
        Set-Cells $wb @(, @($brace, ($col + '6'), $bad))
        $o = Invoke-CfCli check -Workbook $wb
        Assert-Equal $LASTEXITCODE 1 "$bad`n$($o -join "`n")"
        Assert-Equal (& $said $o "``[fix  ``] ${brace}: connection BR-1, column 'Plate thickness (in)': '$bad' is text, and the template's cell holds a number (0.5): type a number, with a point before the decimals (0.625), or (blank) to empty the cell. If this input takes text as well, type text in the column's Unit row (the + above the headings opens it)") 1 ($o -join "`n")
    }
    $q = [CalcFlow.Said]::Parts($brace, "connection BR-1, column 'Plate thickness (in)': '0,625' is text, and the template's cell holds a number (0.5): type a number, with a point before the decimals (0.625), or (blank) to empty the cell. If this input takes text as well, type text in the column's Unit row (the + above the headings opens it)")
    Assert-Equal ($q -join ' | ') "Tab $brace, connection BR-1, column 'Plate thickness (in)' | '0,625' is text, and the template's cell holds a number (0.5). | Type a number, with a point before the decimals (0.625), or (blank) to empty the cell. If this input takes text as well, type text in the column's Unit row (the + above the headings opens it)."
    foreach ($good in 0.625, '0.625', '1e-1', '(blank)', '') {
        Set-Cells $wb @(, @($brace, ($col + '6'), $good))
        $o = Invoke-CfCli check -Workbook $wb
        Assert-Equal $LASTEXITCODE 0 "$good`n$($o -join "`n")"
    }
    # a cell that holds text in the template takes any text
    Set-Cells $wb @(, @($brace, ((Get-ColOf $brace 'Moment (kip-in)') + '6'), 55))
    $o = Invoke-CfCli check -Workbook $wb
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal "$([CalcFlow.ProjectBook]::IsNumber('0.625')) $([CalcFlow.ProjectBook]::IsNumber('-3')) $([CalcFlow.ProjectBook]::IsNumber('0,625')) $([CalcFlow.ProjectBook]::IsNumber('1,000')) $([CalcFlow.ProjectBook]::IsNumber(''))" 'True True False False False'
}

Test 'an input that takes text as well says so in its Unit row: with text there, Check takes a word or a number, the word reaches the calc as typed, and a refresh keeps the choice' {
    $col = Get-ColOf $brace 'Plate thickness (in)'
    Assert-Equal ([CalcFlow.Xlsx]::Read($wb).Sheet($brace).Text(2, (Get-ColIx $col))) 'in' 'the unit read from its label'
    Set-Cells $wb @(@($brace, ($col + '6'), 'by others'), @($brace, ($col + '3'), 'text'))
    $o = Invoke-CfCli check -Workbook $wb
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o '*is text, and the template''s cell holds a number*') 0 ($o -join "`n")
    $cells = @{}; foreach ($r in [CalcFlow.Csv]::ReadTable((Join-Path $proj 'calcflow/plan/plan.csv'))) { if ($r['Calc'] -eq 'J1-M1A') { $cells[$r['Cell']] = $r['Value'] } }
    Assert-Equal $cells['B7'] 'by others' 'written into the template''s cell as typed'
    # a number there is still a number, written as typed (no unit to convert from)
    Set-Cells $wb @(, @($brace, ($col + '6'), 0.625))
    $o = Invoke-CfCli check -Workbook $wb
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $cells = @{}; foreach ($r in [CalcFlow.Csv]::ReadTable((Join-Path $proj 'calcflow/plan/plan.csv'))) { if ($r['Calc'] -eq 'J1-M1A') { $cells[$r['Cell']] = $r['Value'] } }
    Assert-Equal $cells['B7'] '0.625'
    # the choice is the engineer's: a refresh carries it, and the note of the Unit row says what it does
    Set-Cells $wb @(, @($brace, ($col + '6'), 'by others'))
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wb)
    Assert-Equal "$($b.Sheet($brace).Text(2, (Get-ColIx $col)))|$($b.Sheet($brace).Text(5, (Get-ColIx $col)))" 'text|by others'
    Assert-Match (Get-TabXml $wb $brace) 'text: the input takes text as well as a number\.' 'said beside the Unit row'
    $o = Invoke-CfCli check -Workbook $wb
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    # the unit it had: a word there stops Check again
    Set-Cells $wb @(, @($brace, ($col + '3'), 'in'))
    $o = Invoke-CfCli check -Workbook $wb
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Set-Cells $wb @(, @($brace, ($col + '6'), ''))
    Assert-Equal "$([CalcFlow.ProjectBook]::TakesText('text')) $([CalcFlow.ProjectBook]::TakesText(' Text ')) $([CalcFlow.ProjectBook]::TakesText('in')) $([CalcFlow.ProjectBook]::TakesText('')) $([CalcFlow.ProjectBook]::TakesText('words'))" 'True True False False False'
}

Test 'a connection named with no template is said once, where it is named: not again as "not on the tab" at the beam end that calls it' {
    Set-Cells $wb @(@('1 Connections', 'A5', 'XX-1'), @('2 Beam ends', 'H5', 'XX-1'))
    $o = Invoke-CfCli check -Workbook $wb
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (& $said $o '`[fix  `] 1 Connections: connection XX-1 has no template: choose one in the Template column') 1 ($o -join "`n")
    Assert-Equal (& $said $o '*XX-1*is not on the 1 Connections tab*') 0 ($o -join "`n")
    Assert-Equal (& $said $o 'check    1 thing(s) to fix in the workbook.*') 1 ($o -join "`n")
    # a name that is on no row of the tab is still said so
    Set-Cells $wb @(@('1 Connections', 'A5', ''), @('2 Beam ends', 'H5', 'YY-9'))
    $o = Invoke-CfCli check -Workbook $wb
    Assert-Equal (& $said $o "``[fix  ``] 2 Beam ends: beam *, end I: connection 'YY-9' is not on the 1 Connections tab") 1 ($o -join "`n")
    Set-Cells $wb @(, @('2 Beam ends', 'H5', ''))
}

# CalcFlow.ps1 as its user sees it: the working lines not shown
function Invoke-CfShown {
    $was = $env:CALCFLOW_DETAIL
    [Environment]::SetEnvironmentVariable('CALCFLOW_DETAIL', $null)
    try { return @(Invoke-CfCli @args) } finally { $env:CALCFLOW_DETAIL = $was }
}
function Get-Closing($Lines) { $k = [Array]::IndexOf([string[]]$Lines, ('-' * 62)); if ($k -lt 0) { return @() }; return @($Lines[$k..($Lines.Count - 1)]) }
function Get-Steps($Lines) { return @($Lines | Where-Object { $_ -match '^ {1,2}\d+  \S' }) }

Test 'the calcs that are ready run when another cannot start: the run says which could not and why, and the summary holds both' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    # BR-1 and TC-1 are ready; the file of TC-1's template goes
    Move-Item -LiteralPath (Join-Path $lib 'Tie Check.xlsx') -Destination (Join-Path $dir 'Tie Check.aside')
    $o = Invoke-CfCli calcs -Workbook $wb -Engine libreoffice
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (& $said $o 'check    1 of 2 connection calcs are ready: 1 error(s)*') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'check    the 1 calc(s) that are ready run all the same; the run ends on what could not start') 1 ($o -join "`n")
    Assert-Equal (& $said $o "  ok       J1-M1A step 1 ($brace): *") 1 ($o -join "`n")
    Assert-Equal (& $said $o 'blocked  1 calc(s) could not start: 1 thing(s) stand in their way*') 1 ($o -join "`n")
    $rows = @([CalcFlow.Xlsx]::Read((Join-Path $proj 'Design_Summary.xlsx')).TableRows('tblSummaryConnections'))
    Assert-Equal (@($rows | ForEach-Object { "$($_['Connection']) $($_['Status'])" }) -join ' | ') 'BR-1 OK | TC-1 Blocked'
    Assert-Match (@($rows | Where-Object { $_['Connection'] -eq 'TC-1' })[0]['Why']) '^step 1: A template file is not in the templates folder, or cannot be read \(no template file .*Tie Check\.xlsx\)\.$' 'why, in the workbook''s words'
    # Check alone runs nothing, and stops on it as before
    $o = Invoke-CfCli check -Workbook $wb
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (& $said $o 'check    the * calc(s) that are ready run all the same*') 0 ($o -join "`n")
}

Test 'Run all then ends as done in part, with what stands in the way and its fix; put right, the next run takes the calc that waited' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    $o = Invoke-CfShown all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    $steps = Get-Steps $o
    Assert-Equal $steps[3] '  4  Check             1 PROBLEM(S)   1 of 2 calc(s) are ready and run all the same'
    Assert-Equal (& $said $o '       blocked  TC-1         beam 2, end I      step 1: A template file is not in the templates folder*') 1 ($o -join "`n")
    Assert-Equal (& $said $o '       ok       BR-1         beam 1, end I      ratio *') 1 ($o -join "`n")
    $c = Get-Closing $o
    Assert-Equal $c[1] ' DONE IN PART: 1 calc(s) could not start; 1 connection(s) ok, 1 waiting on a fix'
    Assert-Equal (@($c | Where-Object { $_ -match '^  1  |^     Fix: |^ What to do$|^   1\. ' }) -join "`n") (@(
        '  1  Tab Start, Templates folder',
        "     Fix: Put the file back, or correct 'Templates folder' on the Start tab; then run Refresh.",
        ' What to do',
        '   1. Fix each, save, and run Run all again. What has run is kept: only what changed is calculated.') -join "`n")
    Move-Item -LiteralPath (Join-Path $dir 'Tie Check.aside') -Destination (Join-Path $lib 'Tie Check.xlsx')
    $o = Invoke-CfShown all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Match (Get-Steps $o)[4] '^  5  Calcs             1 run, 1 up to date   \d+\.\d s$'
    Assert-Equal (Get-Closing $o)[1] ' DONE   2 connection(s) ok'
}

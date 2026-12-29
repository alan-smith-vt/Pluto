# ProjectBook.Tests.ps1 -- the engineer's tabs of CalcFlow.xlsx on the fixture project: "new" with the .anl and the
# generic templates writes 2 Beam ends, 1 Connections, Templates and a schedule tab per calc tab; the cells an
# engineer would fill are then written into a copy (as Excel would save them), and "check" and "calcs" run on it:
# two weld marks on one template with different leg sizes, and a base plate mark.

$dir = New-TestDir 'projectbook'
$fixture = Join-Path $script:Fixtures 'frame-demo.anl'
$templates = Join-Path $script:Fixtures 'templates'
$proj = Join-Path $dir 'proj'
$o = Invoke-CfCli new -Out $proj -Anl $fixture -Templates $templates
$newExit = $LASTEXITCODE
$wbPath = Join-Path $proj 'CalcFlow.xlsx'
$weld = 'T003 Rect. Fillet Weld Group'
$plate = 'T001 Base_Plate_Anchorage'      # the workbook's one calc: its Calc sheet, with the inputs of the sheets Calc works with

Test 'new with an .anl and templates: 2 Beam ends per beam with frames-into guesses, a schedule tab per calc tab, launchers' {
    Assert-Equal $newExit 0 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wbPath)
    $tabs = @($b.Sheets | ForEach-Object { $_.Name })
    foreach ($t in 'Start', '2 Beam ends', '1 Connections', 'Setup Templates', $weld, 'T007 I Fillet Weld Group', $plate, 'Template Cells', 'Setup Results', 'Setup Sign maps', '3 Load cases') { Assert-True ($tabs -contains $t) "no tab $t" }
    Assert-True (@($tabs | Where-Object { $_ -like 'Base_Plate_Anchorage ?*' }).Count -eq 0) 'the sheets of the base plate workbook read one another: one calc, one tab'
    $mc = @($b.TableRows('tblModelConfig'))
    Assert-Equal $mc.Count 7
    Assert-Equal "$($mc[1]['Beam ID']) $($mc[1]['Node I']) $($mc[1]['Node J']) $($mc[1]['Section']) $($mc[1]['Shape']) $($mc[1]['Frames into I']) $($mc[1]['Frames into J'])" '2 2 3 W24X55 W 1 3'
    # the weld tab's schedule: its 22 inputs as columns, the forces sourced from the beam end, the rest typed
    $s = $b.Sheet($weld)
    $heads = @(1..22 | ForEach-Object { $s.Text(4, $_) })
    Assert-Equal ($heads[0..3] -join '|') 'Des. method|FEXX (ksi)|wleg (in.)|fth'
    $src = @{}; foreach ($i in 1..22) { $src[$s.Text(4, $i)] = $s.Text(1, $i) }
    Assert-Equal "$($src['Fx']) $($src['Mz']) $($src['wleg (in.)'])" 'Fx Mz Typed here'
    Assert-Equal $s.Text(2, 3) 'in' 'the unit from the label'
    Assert-Equal $s.Text(3, 2) '70' "the template's own value"
    Assert-Equal (@(Get-ChildItem -LiteralPath $proj -Filter '*.cmd' | ForEach-Object { $_.Name }) -join ' | ') 'CalcFlow.cmd' 'one launcher, the menu'
    Assert-Match ([IO.File]::ReadAllText((Join-Path $proj 'CalcFlow.cmd'))) 'CalcFlow\.ps1" menu -Workbook "%~dp0CalcFlow\.xlsx"'
    Assert-Equal ([CalcFlow.EngineerWorkbook]::Settings($wbPath))['Templates folder'] $templates
    Assert-True (Test-Path -LiteralPath (Join-Path $proj 'Model_Data.xlsx')) 'Model_Data.xlsx'
}

Test 'results: one governing DCR is chosen per template, a row title does not name the helper cells along its row, a result at the end of a row is guarded by the row title' {
    $b = [CalcFlow.Xlsx]::Read($wbPath)
    $outs = @($b.TableRows('tblConfigOutputs'))
    foreach ($t in $weld, 'T004 Circ. Fillet Weld Group', 'T007 I Fillet Weld Group', $plate) {
        $y = @($outs | Where-Object { $_['Template'] -eq $t -and $_['Use'] -eq 'Y' })
        Assert-Equal "$($y.Count) $($y[0]['Result'])" '1 Governing DCR' $t
    }
    # the circular tab's sweep table shares rows 42 to 44 with the results: its cells are not results
    $circ = @($outs | Where-Object { $_['Template'] -eq 'T004 Circ. Fillet Weld Group' } | ForEach-Object { $_['Cell'] })
    Assert-Equal (@($circ | Where-Object { $_ -match '^(O|P|S|T|U|V|W|X|Y|Z|AA|AB|AC)4[2-4]$' }).Count) 0 ($circ -join ' ')
    Assert-True ($circ -contains 'F44') 'the governing DCR itself'
    # "DCR bearing fp / fpmax" holds the letters max, not the word
    Assert-Equal @($outs | Where-Object { $_['Template'] -eq $plate -and $_['Result'] -like '*fpmax*' -and $_['Use'] -eq 'Y' }).Count 0
    $h99 = @($outs | Where-Object { $_['Template'] -eq $plate -and $_['Cell'] -eq 'H99' })[0]
    Assert-True ("$($h99['Label cell'])|$($h99['Label'])" -like 'A99|Plate bending (k-in/in) * DG1') "the row title guards H99: $($h99['Label cell'])|$($h99['Label'])"
}

Test 'the base plate workbook is one calc: its tab holds the inputs of the Calc sheet and of the sheets Calc works with' {
    $b = [CalcFlow.Xlsx]::Read($wbPath)
    $s = $b.Sheet($plate)
    $heads = @(); $n = 1; while ($s.Text(4, $n)) { $heads += $s.Text(4, $n); $n++ }
    Assert-Equal (@($heads | Where-Object { $_ -like 'ACI: *' }).Count) 9 'the anchorage sheet has nine inputs of its own'
    Assert-True ($heads -contains 'Work: Es (ksi)' -and $heads -contains 'Rigid: Iteration 1') ($heads -join '|')
    Assert-Equal $heads[0] 'B (in)' "the Calc sheet's own inputs come first, under their own labels"
    $rows = @{}; foreach ($r in @($b.TableRows('tblTemplateSheets') | Where-Object { $_['File'] -eq 'Base_Plate_Anchorage.xlsx' })) { $rows[$r['Sheet']] = $r }
    Assert-Equal (@('Calc', 'ACI', 'Work', 'Rigid', 'Plate' | ForEach-Object { "$_=$($rows[$_]['On tab'])" }) -join ' ') "Calc=$plate ACI=$plate Work=$plate Rigid=$plate Plate="
    # the weld shapes read nothing of one another: a tab each
    Assert-Equal @($b.TableRows('tblTemplateSheets') | Where-Object { $_['File'] -eq 'Weld Group Design Tool.xlsx' -and $_['Says'] -eq 'A calc tab of its own.' }).Count 6
}

Test 'every tab keeps its heading rows and the columns that say what the row is in view' {
    $h = [CalcFlow.Harvest]::Run([string[]]@(Get-ChildItem -LiteralPath $templates -Filter '*.xlsx' | ForEach-Object { $_.FullName }), $templates)
    $pkgDir = Join-Path $dir 'freeze-pkg'
    [void][FramePackageWriter]::Write([AnlFrameReader]::Read($fixture), $pkgDir)
    $pkg = [CalcFlow.AnalysisPackage]::Load($pkgDir)
    $f = @{}; foreach ($s in [CalcFlow.ProjectBook]::Sheets($pkg, $h)) { $f[$s.Name] = "$($s.FreezeRows)/$($s.FreezeCols)" }
    Assert-Equal (@('2 Beam ends', '1 Connections', 'Setup Templates', 'Template Sheets', $plate, $weld, 'Template Cells', 'Setup Results', 'Setup Sign maps', '3 Load cases' | ForEach-Object { "$_ $($f[$_])" }) -join ' | ') "2 Beam ends 2/1 | 1 Connections 2/1 | Setup Templates 2/1 | Template Sheets 2/2 | $plate 5/1 | $weld 5/1 | Template Cells 2/2 | Setup Results 2/1 | Setup Sign maps 2/1 | 3 Load cases 2/2"
    # the generated workbooks too: a member's number and end stay beside its forces
    $md = @{}; foreach ($s in [CalcFlow.ModelData]::Sheets($pkg, (New-Object CalcFlow.ModelDataResult))) { $md[$s.Name] = "$($s.FreezeRows)/$($s.FreezeCols)" }
    Assert-Equal "$($md['Members']) $($md['Joints']) $($md['All End Forces'])" '2/1 2/1 2/4'
}

Test 'a note beside every cell to fill says what it is and what is expected: on each tab, on its heading too' {
    $h = [CalcFlow.Harvest]::Run([string[]]@(Get-ChildItem -LiteralPath $templates -Filter '*.xlsx' | ForEach-Object { $_.FullName }), $templates)
    $tabs = @{}; foreach ($s in [CalcFlow.ProjectBook]::Sheets($null, $h)) { $tabs[$s.Name] = $s }
    $note = { param($tab, $sqref) @($tabs[$tab].Validations | Where-Object { $_.Sqref -like $sqref })[0] }
    # a column with a drop-down carries its note on the drop-down; one drop-down over both ends became one an end
    $ci = & $note '2 Beam ends' 'H3:H*'
    Assert-Equal "$($ci.PromptTitle)|$($ci.List)" "Connection I|'1 Connections'!`$A`$3:`$A`$2000"
    Assert-Match $ci.Prompt '^Pick the connection at end I: a name from the 1 Connections tab'
    Assert-Match (& $note '2 Beam ends' 'I3:I*').Prompt 'at end J'
    Assert-Match (& $note '2 Beam ends' 'A2').Prompt "^The member's number in the STAAD model\. Written by the tool"
    Assert-Match (& $note 'Setup Templates' 'F3:F*').Prompt '^Member end forces: .* Support reaction: '
    Assert-Match (& $note 'Setup Templates' 'H3:H*').Prompt '^For a template that makes a model, with Write models = Automatic on Start: the macro that writes the model'
    Assert-Match (& $note 'Setup Templates' 'N3:N*').Prompt 'Start with the word also'
    Assert-Match (& $note 'Setup Results' 'D3:D*').Prompt '^dcr: a ratio'
    Assert-Match (& $note 'Setup Sign maps' 'I3:I*').Prompt '^on_member: '
    Assert-Equal (& $note 'Setup Sign maps' 'I3:I*').List '"on_member,on_connection"'
    Assert-Match (& $note '3 Load cases' 'D3:D*').Prompt '^Y = the calcs take this load case'
    Assert-Match (& $note 'Template Sheets' 'G3:G*').Prompt 'what to do when it needs an input that was not picked up'
    Assert-Match (& $note 'Template Sheets' 'F3:F*').Prompt '^The fill colours of the sheet''s typed cells, with how many'
    # a schedule tab: the three rows above the headings, the mark, and each input with its template cell and value
    Assert-Match (& $note $weld 'B2:*').Prompt "^Where this column's value comes from"
    Assert-Match (& $note $weld 'B3:*').Prompt 'needs one, such as kip'
    Assert-Match (& $note $weld 'A6:*').Prompt '^A name from the 1 Connections tab whose Template is this tab'
    $leg = @($tabs[$weld].Validations | Where-Object { $_.PromptTitle -eq 'wleg (in.)' })
    Assert-Equal (@($leg | ForEach-Object { $_.Sqref }) -join ' ') 'D5 D6:D2000' 'its heading and its cells'
    Assert-Equal $leg[1].Prompt "Template cell B6. The connection's value for this input, used when Source (row 2) is Typed here. Blank = the template's own value (0.25). (blank) = empty the cell."
    $aci = @($tabs[$plate].Validations | Where-Object { $_.PromptTitle -eq 'ACI: +x' })[1]
    Assert-Match $aci.Prompt "^Template cell 'ACI'!C310\. "
    foreach ($s in $tabs.Values) {
        foreach ($v in $s.Validations) { Assert-True ($v.Prompt.Length -le 255) "$($s.Name) $($v.Sqref): a note of $($v.Prompt.Length) characters" }
    }
    # the Start tab's settings, in the written workbook
    $zip = [IO.Compression.ZipFile]::OpenRead($wbPath)
    try { $r = New-Object IO.StreamReader($zip.GetEntry('xl/worksheets/sheet1.xml').Open()); $start = $r.ReadToEnd(); $r.Dispose() } finally { $zip.Dispose() }
    Assert-Match $start 'promptTitle="Templates folder" prompt="The folder that holds the calc template workbooks\." sqref="B\d+"'
}

Test 'cells that hold text as typed are formatted as text: the sign map entries, the given cells, a table column' {
    $h = [CalcFlow.Harvest]::Run([string[]]@(Get-ChildItem -LiteralPath $templates -Filter '*.xlsx' | ForEach-Object { $_.FullName }), $templates)
    $sheets = [CalcFlow.ProjectBook]::Sheets($null, $h)
    $sm = @($sheets | Where-Object { $_.Name -eq 'Setup Sign maps' })[0]
    Assert-Equal (@(1..6 | ForEach-Object { $sm.Rows[2][$_].Style.NumFmt }) -join '') '@@@@@@' '-Fz typed in Excel must stay text'
    $tt = @($sheets | Where-Object { $_.Name -eq 'Setup Templates' })[0]
    $ic = [Array]::IndexOf([string[]]@($tt.Rows[1] | ForEach-Object { $_.Value }), 'Input cells')
    Assert-Equal "$($tt.Rows[2][$ic].Style.NumFmt)$($tt.Rows[2][$ic + 1].Style.NumFmt)" '@@'
}

Test 'the looks: one heading colour on every tab, a typed key yellow like every cell to fill, four lines in the colour key' {
    $h = [CalcFlow.Harvest]::Run([string[]]@(Get-ChildItem -LiteralPath $templates -Filter '*.xlsx' | ForEach-Object { $_.FullName }), $templates)
    $pkgDir = Join-Path $dir 'looks-pkg'
    [void][FramePackageWriter]::Write([AnlFrameReader]::Read($fixture), $pkgDir)
    $sheets = [CalcFlow.ProjectBook]::Sheets([CalcFlow.AnalysisPackage]::Load($pkgDir), $h)
    # a heading is a bold white cell: all of them on the one fill, whatever the column is for
    $fills = @{}
    foreach ($s in $sheets) {
        foreach ($row in $s.Rows) {
            if ($null -eq $row) { continue }
            foreach ($c in $row) {
                if ($c -is [CalcFlow.XCell] -and $null -ne $c.Style -and $c.Style.Bold -and $c.Style.Color -eq [CalcFlow.Palette]::White) { $fills[[string]$c.Style.Fill] = 1 + [int]$fills[[string]$c.Style.Fill] }
            }
        }
    }
    Assert-Equal (@($fills.Keys) -join ',') ([CalcFlow.Palette]::Slate) 'every heading in the one colour'
    Assert-True ($fills[[CalcFlow.Palette]::Slate] -gt 40) "headings found: $($fills[[CalcFlow.Palette]::Slate])"
    # the name of a connection is typed: yellow on 1 Connections and on a template's tab; a beam's number is the tool's
    $tab = { param($n) @($sheets | Where-Object { $_.Name -eq $n })[0] }
    $pale = [CalcFlow.Palette]::PaleYellow
    Assert-Equal (& $tab '1 Connections').Rows[2][0].Style.Fill $pale
    Assert-True (& $tab '1 Connections').Rows[2][0].Style.Bold 'still bold, as a key'
    Assert-Equal (& $tab 'Setup Sign maps').Rows[2][0].Style.Fill $pale
    $calc = @($sheets | Where-Object { $_.Name -like 'T0*' -and $_.Name -notlike '* ends' })[0]
    Assert-Equal $calc.Rows[$calc.Rows.Count - 1][0].Style.Fill $pale "the Connection cell of $($calc.Name)"
    Assert-True ([string]::IsNullOrEmpty((& $tab '2 Beam ends').Rows[2][0].Style.Fill)) 'a beam is written by the tool'
    # the colour key: still needed, filled for you, does not fit, beside the cells that are yours
    Assert-Equal (@([CalcFlow.Needs]::Legend | ForEach-Object { $_[2] }) -join ' | ') 'Yours | Still needed | Filled for you | Does not fit'
    Assert-Equal ([CalcFlow.Palette]::Redo -join ',') ([CalcFlow.Palette]::Need -join ',') 'what waits for a refresh looks as what is still needed'
}

# ---- what the engineer fills in
$b = [CalcFlow.Xlsx]::Read($wbPath)
$cells = New-Object System.Collections.Generic.List[object]
$cells.Add(@('1 Connections', 'A3', 'WELD-A')); $cells.Add(@('1 Connections', 'B3', $weld)); $cells.Add(@('1 Connections', 'C3', 'beam end weld'))
$cells.Add(@('1 Connections', 'A4', 'WELD-B')); $cells.Add(@('1 Connections', 'B4', $weld))
$cells.Add(@('1 Connections', 'A5', 'BP-A')); $cells.Add(@('1 Connections', 'B5', $plate))
foreach ($f in 'Fx', 'Fy', 'Fz') { $cells.Add(@($weld, ((Get-Col $b $weld $f 5) + '3'), 'kip')); $cells.Add(@($plate, ((Get-Col $b $plate $f 5) + '3'), 'kip')) }
foreach ($f in 'Mx', 'My', 'Mz') { $cells.Add(@($weld, ((Get-Col $b $weld $f 5) + '3'), 'kip-in')); $cells.Add(@($plate, ((Get-Col $b $plate $f 5) + '3'), 'kip-ft')) }
$leg = Get-Col $b $weld 'wleg (in.)' 5
$cells.Add(@($weld, 'A6', 'WELD-A')); $cells.Add(@($weld, ($leg + '6'), 0.25))
$cells.Add(@($weld, 'A7', 'WELD-B')); $cells.Add(@($weld, ($leg + '7'), 0.5))
$cells.Add(@($plate, 'A6', 'BP-A'))
# the base plate's solver flags must hold
$out = $b.Sheet('Setup Results')
for ($r = 2; $r -lt $out.Rows.Count; $r++) {
    if ($out.Text($r, 0) -eq $plate -and $out.Text($r, 8) -in 'Converged', 'Singular') {
        $cells.Add(@('Setup Results', "B$($r + 1)", 'Y')); $cells.Add(@('Setup Results', "D$($r + 1)", 'health'))
        $cells.Add(@('Setup Results', "E$($r + 1)", $(if ($out.Text($r, 8) -eq 'Converged') { 'TRUE' } else { 'FALSE' })))
    }
}
# beam 2 (joints 2 to 3) welded at both ends, column 1 on a base plate at joint 1
$cells.Add(@('2 Beam ends', 'H4', 'WELD-A')); $cells.Add(@('2 Beam ends', 'I4', 'WELD-B')); $cells.Add(@('2 Beam ends', 'H3', 'BP-A'))
$filled = Join-Path $proj 'CalcFlow-filled.xlsx'
Save-Cells $wbPath $filled $cells.ToArray()

Test 'check: the tabs become the library text and a register, and every connection calc is ready' {
    $o = Invoke-CfCli check -Workbook $filled
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like 'read *3 connections on * templates, 3 beam ends with a connection*' }).Count -eq 1) ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like 'check *3 of 3 connection calcs are ready: 0 error(s)*' }).Count -eq 1) ($o -join "`n")
    $text = Join-Path $proj 'calcflow/generated/library/text'
    $in = [CalcFlow.Csv]::ReadTable((Join-Path $text 'inputs.csv'))
    $fx = @($in | Where-Object { $_['Template'] -eq $weld -and $_['Binding'] -eq 'load:Fx' })[0]
    Assert-Equal "$($fx['Cell'])|$($fx['Unit'])|$($fx['PerCase'])|$($fx['GuardText'])" 'B14|kip|Y|Fx'
    $lg = @($in | Where-Object { $_['Template'] -eq $weld -and $_['Cell'] -eq 'B6' })[0]
    Assert-Equal "$($lg['Binding'])|$($lg['Required'])" 'param:c_B6|N'
    $pa = [CalcFlow.Csv]::ReadTable((Join-Path $text 'params.csv'))
    Assert-Equal (@($pa | Where-Object { $_['Param'] -eq 'c_B6' } | ForEach-Object { "$($_['Type'])=$($_['Default'])" }) -join ' ') 'WELD-A=0.25 WELD-B=0.5'
    Assert-Equal (@([CalcFlow.Csv]::ReadTable((Join-Path $text 'steps.csv')) | ForEach-Object { "$($_['Type'])>$($_['Template'])>$($_['Demand'])" }) -join ' ') "BP-A>$plate>concurrent_envelope WELD-A>$weld>concurrent_envelope WELD-B>$weld>concurrent_envelope"
    $reg = [CalcFlow.Register]::Load((Join-Path $proj 'calcflow/generated/Connection_Register.xlsx'))
    Assert-Equal $reg.Connections.Count 14 'every member end of the model'
    Assert-Equal (@($reg.Connections | Where-Object { $_.Type } | ForEach-Object { "$($_.Connection)=$($_.Type)" }) -join ' ') 'J1-M1A=BP-A J2-M2A=WELD-A J3-M2B=WELD-B'
    Assert-True (@($o | Where-Object { $_ -like '*NEW_CONNECTIONS*' }).Count -eq 0) 'beam ends without a connection are not a warning'
    # the typed leg reaches the plan; a blank typed cell is not written at all
    $plan = [CalcFlow.Csv]::ReadTable((Join-Path $proj 'calcflow/plan/plan.csv'))
    Assert-Equal (@($plan | Where-Object { $_['Cell'] -eq 'B6' } | ForEach-Object { "$($_['Calc'])=$($_['Value'])" }) -join ' ') 'J2-M2A=0.25 J3-M2B=0.5'
    Assert-Equal @($plan | Where-Object { $_['Calc'] -eq 'J2-M2A' -and $_['Cell'] -eq 'F5' }).Count 0 'FEXX is left at the template value'
}

Test 'check says what to fix, by tab: a connection with no row, a force with no unit, a connection that does not exist, a renamed heading' {
    $b2 = [CalcFlow.Xlsx]::Read($filled)
    # named patched-*: the heading is renamed in its cell only (the test's stand-in for typing in Excel, which would
    # rename the table's column too), so the checks of every written workbook leave this file out
    $bad = Join-Path $proj 'patched-bad.xlsx'
    Save-Cells $filled $bad @(
        @($weld, 'A7', ''),
        @($weld, ((Get-Col $b2 $weld 'Fz' 5) + '3'), ''),
        @('2 Beam ends', 'H5', 'NOPE'),
        @($weld, ((Get-Col $b2 $weld 'fth' 5) + '5'), 'throat factor')
    )
    $o = Invoke-CfCli check -Workbook $bad
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    $all = $o -join "`n"
    Assert-Match $all "\[fix  \] $([regex]::Escape($weld)): connection WELD-B has no row on this tab"
    Assert-Match $all "column 'Fz' takes Fz: give its unit in the Unit row"
    Assert-Match $all "2 Beam ends: beam 3, end I: connection 'NOPE' is not on the 1 Connections tab"
    Assert-Match $all "column 'throat factor' is not one of the template's inputs"
    Assert-Match $all '4 thing\(s\) to fix in the workbook'
}

# ---- load sets (2026-12-10): any named sets of load cases. A case lists the sets it is in on 3 Load cases, a template
# the sets it takes on Setup Templates; the column was headed Basis and took LRFD or ASD.
$bs = [CalcFlow.Xlsx]::Read($filled)
$tset = Get-Col $bs 'Setup Templates' 'Load sets' 2
$cset = Get-Col $bs '3 Load cases' 'Load sets' 2
function Get-RowOf([string]$Tab, [string]$First) {
    $s = $bs.Sheet($Tab)
    for ($r = 2; $r -lt $s.Rows.Count; $r++) { if ($s.Text($r, 0) -eq $First) { return ($r + 1) } }
    throw "no row '$First' on $Tab"
}
# the weld template takes two sets, the base plate tool one; the cases in use (3, 101, 102) as given
function New-SetsBook([string]$Name, [string]$Lc3, [string]$Lc101, [string]$Lc102, [string]$PlateSets = 'omega', [string]$WeldSets = 'Gravity, Wind') {
    $p = Join-Path $proj $Name
    Save-Cells $filled $p @(
        @('Setup Templates', ($tset + (Get-RowOf 'Setup Templates' $weld)), $WeldSets),
        @('Setup Templates', ($tset + (Get-RowOf 'Setup Templates' $plate)), $PlateSets),
        @('3 Load cases', ($cset + (Get-RowOf '3 Load cases' '3')), $Lc3),
        @('3 Load cases', ($cset + (Get-RowOf '3 Load cases' '101')), $Lc101),
        @('3 Load cases', ($cset + (Get-RowOf '3 Load cases' '102')), $Lc102))
    return $p
}

Test 'the two columns are headed Load sets, take any names, and offer the names in the workbook to pick from' {
    Assert-Equal $bs.Sheet('Setup Templates').Text(1, 3) 'Load sets'
    Assert-Equal $bs.Sheet('3 Load cases').Text(1, 4) 'Load sets'
    $v = @([CalcFlow.TemplateBook]::Open($filled).Sheet('3 Load cases').Validations | Where-Object { $_.Sqref -like "${cset}3:*" })
    Assert-Equal $v.Count 1
    Assert-Equal $v[0].Formula1 '"LRFD,ASD"' 'the two usual names while none is typed'
    # typed names come up in the list at the next refresh, on both tabs: the templates' first
    $r = Join-Path $proj 'CalcFlow-sets-refresh.xlsx'
    Copy-Item -LiteralPath (New-SetsBook 'CalcFlow-sets-typed.xlsx' 'Gravity' 'Wind; Omega' 'Omega, Fatigue') -Destination $r
    $o = Invoke-CfCli refresh -Workbook $r -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $rb = [CalcFlow.TemplateBook]::Open($r)
    foreach ($pair in @(@('3 Load cases', $cset), @('Setup Templates', $tset))) {
        $v = @($rb.Sheet($pair[0]).Validations | Where-Object { $_.Sqref -like "$($pair[1])3:*" })
        Assert-Equal $v.Count 1 $pair[0]
        Assert-Equal $v[0].Formula1 '"omega,Gravity,Wind,Fatigue"' $pair[0]
    }
    # and what was typed is carried, several names in a cell too
    $x = [CalcFlow.Xlsx]::Read($r)
    Assert-Equal $x.Sheet('Setup Templates').Text((Get-RowOf 'Setup Templates' $weld) - 1, 3) 'Gravity, Wind'
    Assert-Equal $x.Sheet('3 Load cases').Text((Get-RowOf '3 Load cases' '101') - 1, 4) 'Wind; Omega'
}

Test 'load sets: each template gets the load cases in one of its sets; the names reach the library and the register' {
    $p = New-SetsBook 'CalcFlow-sets.xlsx' 'gravity' 'Wind; Omega' ' OMEGA '
    $o = Invoke-CfCli check -Workbook $p
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (($o -join "`n") -notmatch 'load set') ("nothing to say of the sets:`n" + ($o -join "`n"))
    $text = Join-Path $proj 'calcflow/generated/library/text'
    $t = [CalcFlow.Csv]::ReadTable((Join-Path $text 'templates.csv'))
    Assert-Equal (@($t | ForEach-Object { "$($_['Template'])=$($_['Basis'])" } | Sort-Object) -join ' | ') "$plate=omega | $weld=Gravity, Wind"
    $reg = [CalcFlow.Register]::Load((Join-Path $proj 'calcflow/generated/Connection_Register.xlsx'))
    Assert-Equal (@($reg.Combos.Values | Where-Object { $_.Use } | ForEach-Object { "$($_.LC)=$($_.Basis)" }) -join ' | ') '3=gravity | 101=Wind, Omega | 102=OMEGA'
    # the cases each calc is given: the welds Gravity or Wind, the base plate Omega (an envelope picks among them)
    $d = [CalcFlow.Csv]::ReadTable((Join-Path $proj 'calcflow/plan/demands.csv'))
    $lcs = { param($calc) (@($d | Where-Object { $_['Calc'] -eq $calc } | ForEach-Object { $_['LC'] } | Sort-Object -Unique) -join ',') }
    Assert-True (@((& $lcs 'J2-M2A') -split ',' | Where-Object { $_ -notin '3', '101' }).Count -eq 0) "the weld: $(& $lcs 'J2-M2A')"
    Assert-True (@((& $lcs 'J1-M1A') -split ',' | Where-Object { $_ -notin '101', '102' }).Count -eq 0) "the base plate: $(& $lcs 'J1-M1A')"
}

Test 'Check holds the set names against one another: a template whose sets no case is in, a case in a set no template takes' {
    # the base plate tool takes Seismic, and no case is in it: every case names a set, so it would get none
    $o = Invoke-CfCli check -Workbook (New-SetsBook 'CalcFlow-sets-none.xlsx' 'Gravity' 'Wind' 'Wind' 'Seismic')
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    $all = $o -join "`n"
    Assert-Match $all "3 Load cases: template $([regex]::Escape($plate)): no load case in use is in its load set 'Seismic'"
    Assert-Match $all 'type the set''s name under Load sets for each case the template takes'
    # the same with a case that names no set: the template gets that case, as every template does, and it is said
    $o = Invoke-CfCli check -Workbook (New-SetsBook 'CalcFlow-sets-blank.xlsx' 'Gravity' 'Wind' '' 'Seismic')
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $all = $o -join "`n"
    Assert-Match $all "no load case in use is in its load set 'Seismic'; it gets only the 1 load case\(s\) that name no set"
    Assert-Match $all 'some load cases in use name no load set: every template takes those'
    # a name typed another way on 3 Load cases: the templates that name sets leave the case out, and it is said
    $o = Invoke-CfCli check -Workbook (New-SetsBook 'CalcFlow-sets-stray.xlsx' 'Gravity' 'Omega' 'Omgea')
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Match ($o -join "`n") "load case 102 is in the load set 'Omgea', which no template takes \(the templates take omega, Gravity, Wind\)"
}

Test 'a workbook saved with the heading Basis is read as it is, and a refresh heads the column Load sets with what was under it' {
    # named patched-*: the heading is put back in its cell only, as in the test of a renamed heading above
    $old = Join-Path $proj 'patched-basis.xlsx'
    Save-Cells (New-SetsBook 'CalcFlow-sets-old.xlsx' 'LRFD' 'ASD' 'LRFD' 'ASD' 'LRFD') $old @(@('Setup Templates', ($tset + '2'), 'Basis'), @('3 Load cases', ($cset + '2'), 'Basis'))
    Assert-Equal ([CalcFlow.Xlsx]::Read($old).Sheet('3 Load cases').Text(1, 4)) 'Basis'
    $o = Invoke-CfCli check -Workbook $old
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $t = [CalcFlow.Csv]::ReadTable((Join-Path $proj 'calcflow/generated/library/text/templates.csv'))
    Assert-Equal (@($t | ForEach-Object { "$($_['Template'])=$($_['Basis'])" } | Sort-Object) -join ' | ') "$plate=ASD | $weld=LRFD"
    $reg = [CalcFlow.Register]::Load((Join-Path $proj 'calcflow/generated/Connection_Register.xlsx'))
    Assert-Equal (@($reg.Combos.Values | Where-Object { $_.Use } | ForEach-Object { "$($_.LC)=$($_.Basis)" }) -join ' | ') '3=LRFD | 101=ASD | 102=LRFD'
    $o = Invoke-CfCli refresh -Workbook $old -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $x = [CalcFlow.Xlsx]::Read($old)
    Assert-Equal "$($x.Sheet('Setup Templates').Text(1, 3))|$($x.Sheet('3 Load cases').Text(1, 4))" 'Load sets|Load sets'
    Assert-Equal "$($x.Sheet('Setup Templates').Text((Get-RowOf 'Setup Templates' $plate) - 1, 3))|$($x.Sheet('Setup Templates').Text((Get-RowOf 'Setup Templates' $weld) - 1, 3))" 'ASD|LRFD'
    Assert-Equal (@('3', '101', '102' | ForEach-Object { $x.Sheet('3 Load cases').Text((Get-RowOf '3 Load cases' $_) - 1, 4) }) -join '|') 'LRFD|ASD|LRFD'
}

# ---- naming a connection (2026-12-29): a card that says how, the list in the order of the names, a rename in one place
Test 'how a connection is named is said on the Help tab and beside the cell; 1 Connections has a column for a new name' {
    Assert-Equal (@(0..3 | ForEach-Object { $bs.Sheet('1 Connections').Text(1, $_) }) -join ' | ') 'Connection | Template | Description | New name'
    $help = @($bs.TableRows('tblHelp'))
    $at = [Array]::IndexOf(@($help | ForEach-Object { $_['Tab'] }), 'Naming a connection')
    Assert-True ($at -gt 0) 'the card is a row of the Help tab'
    Assert-Equal $help[$at - 1]['Tab'] '1 Connections' 'under the tab it is about'
    Assert-Match $help[$at]['In short'] '^What is joined, the check, which one: W-BP WLD F5 '
    foreach ($word in 'W-W = ', 'WT-W = ', 'W-SP = ', 'W-BP = ', 'BP = ', 'WLD = ', 'ANC = ', 'F5 = a 5/16 fillet', '4x0\.75', '01, 02', 'D7-A', 'TO RENAME a connection') { Assert-Match $help[$at]['In full'] $word }
    $h = [CalcFlow.Harvest]::Run([string[]]@(Get-ChildItem -LiteralPath $templates -Filter '*.xlsx' | ForEach-Object { $_.FullName }), $templates)
    $lib = @([CalcFlow.ProjectBook]::Sheets($null, $h) | Where-Object { $_.Name -eq '1 Connections' })[0]
    $note = { param($sqref) @($lib.Validations | Where-Object { $_.Sqref -like $sqref })[0] }
    Assert-Match (& $note 'A2').Prompt '^A short name of your own: what is joined, the check, which one\. W-BP WLD F5 = '
    Assert-Match (& $note 'D2').Prompt '^To rename this connection, type its new name here\. The next refresh '
    Assert-Match (& $note 'D3:D*').Prompt 'A name another connection has is not given\.$'
    Assert-Match $bs.Sheet('1 Connections').Text(0, 0) 'what is joined, the check, which one: W-BP WLD F5'
}

Test 'a refresh writes 1 Connections in the order of the names, a number inside a name by its size, each row whole' {
    $p = Join-Path $proj 'CalcFlow-sorted.xlsx'
    Save-Cells $filled $p @(
        @('1 Connections', 'A6', 'W-W WLD F10'), @('1 Connections', 'B6', $weld), @('1 Connections', 'C6', 'ten sixteenths'),
        @('1 Connections', 'A7', 'W-W WLD F5'), @('1 Connections', 'B7', $weld), @('1 Connections', 'C7', 'five sixteenths'),
        @('1 Connections', 'A8', 'bp anc 4x0.75'), @('1 Connections', 'B8', $plate),
        @('1 Connections', 'A9', 'W-W WLD 02'), @('1 Connections', 'B9', $weld),
        @('1 Connections', 'B10', $weld))
    $o = Invoke-CfCli refresh -Workbook $p -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $x = [CalcFlow.Xlsx]::Read($p)
    $rows = @($x.TableRows('tblConnectionLib'))
    Assert-Equal (@($rows | ForEach-Object { $_['Connection'] }) -join ' | ') 'bp anc 4x0.75 | BP-A | W-W WLD 02 | W-W WLD F5 | W-W WLD F10 | WELD-A | WELD-B | '
    Assert-Equal (@($rows | ForEach-Object { $_['Template'] }) -join ' | ') (@($plate, $plate, $weld, $weld, $weld, $weld, $weld, $weld) -join ' | ') 'the template of each goes with it'
    Assert-Equal "$($rows[4]['Description'])|$($rows[3]['Description'])|$($rows[5]['Description'])" 'ten sixteenths|five sixteenths|beam end weld' 'and its description'
    # the list of 2 Beam ends is that column, top to bottom, and what was picked stays picked
    Assert-Equal "$($x.Sheet('2 Beam ends').Text(3, 7))|$($x.Sheet('2 Beam ends').Text(3, 8))|$($x.Sheet('2 Beam ends').Text(2, 7))" 'WELD-A|WELD-B|BP-A'
}

Test 'a connection is renamed in one place: on 1 Connections, on its template''s tab and at the beam ends; what was typed for it stays with it' {
    $p = Join-Path $proj 'CalcFlow-renamed.xlsx'
    # WELD-A takes a new name, and so does BP-A; WELD-B takes the name BP-A leaves
    Save-Cells $filled $p @(@('1 Connections', 'D3', '  W-W   WLD F4 '), @('1 Connections', 'D4', 'BP-A'), @('1 Connections', 'D5', 'BP ANC 4x0.75'))
    # until a refresh, the new names wait, and Check says so
    $o = Invoke-CfCli check -Workbook $p
    Assert-Match ($o -join "`n") 'connection WELD-A has a new name on 1 Connections \(W-W WLD F4\): a refresh gives it'
    $o = Invoke-CfCli refresh -Workbook $p -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $all = $o -join "`n"
    Assert-Match $all "connection WELD-A is now W-W WLD F4: renamed on 1 Connections, on its template's tab and at 1 beam end\. Its calcs run once more under the new name"
    Assert-Match $all 'connection WELD-B is now BP-A: '
    Assert-Match $all 'connection BP-A is now BP ANC 4x0\.75: '
    $x = [CalcFlow.Xlsx]::Read($p)
    Assert-Equal (@($x.TableRows('tblConnectionLib') | ForEach-Object { "$($_['Connection'])=$($_['Template'])|$($_['New name'])" }) -join ' ; ') "BP ANC 4x0.75=$plate| ; BP-A=$weld| ; W-W WLD F4=$weld|" 'renamed, the cells under New name cleared'
    # on the templates' tabs each row keeps what was typed on it
    $c = 0; $r = 0; [void][CalcFlow.Xlsx]::ParseRef($leg + '1', [ref]$c, [ref]$r)
    Assert-Equal "$($x.Sheet($weld).Text(5, 0))=$($x.Sheet($weld).Text(5, $c)) $($x.Sheet($weld).Text(6, 0))=$($x.Sheet($weld).Text(6, $c))" 'W-W WLD F4=0.25 BP-A=0.5'
    Assert-Equal $x.Sheet($plate).Text(5, 0) 'BP ANC 4x0.75'
    # and at the beam ends
    Assert-Equal "$($x.Sheet('2 Beam ends').Text(3, 7))|$($x.Sheet('2 Beam ends').Text(3, 8))|$($x.Sheet('2 Beam ends').Text(2, 7))" 'W-W WLD F4|BP-A|BP ANC 4x0.75'
    $o = Invoke-CfCli check -Workbook $p
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (($o -join "`n") -notmatch 'new name') 'nothing waits any more'
    Assert-True (@($o | Where-Object { $_ -like 'check *3 of 3 connection calcs are ready: 0 error(s)*' }).Count -eq 1) ($o -join "`n")
    $reg = [CalcFlow.Register]::Load((Join-Path $proj 'calcflow/generated/Connection_Register.xlsx'))
    Assert-Equal (@($reg.Connections | Where-Object { $_.Type } | ForEach-Object { "$($_.Connection)=$($_.Type)" }) -join ' ') 'J1-M1A=BP ANC 4x0.75 J2-M2A=W-W WLD F4 J3-M2B=BP-A'
}

Test 'a new name another connection has, or is given too, is not given: the cell stays as typed and the refresh says why' {
    $p = Join-Path $proj 'CalcFlow-rename-clash.xlsx'
    Save-Cells $filled $p @(@('1 Connections', 'D3', 'bp-a'), @('1 Connections', 'D4', 'W-W WLD 01'), @('1 Connections', 'D5', 'w-w wld 01'))
    $o = Invoke-CfCli refresh -Workbook $p -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $all = $o -join "`n"
    Assert-Match $all "connection WELD-A is NOT renamed to 'bp-a': another connection has that name\. Type another under New name on 1 Connections, or clear the cell"
    Assert-Match $all "connection WELD-B is NOT renamed to 'W-W WLD 01': connection BP-A is given that name too"
    Assert-Match $all "connection BP-A is NOT renamed to 'w-w wld 01': connection WELD-B is given that name too"
    $x = [CalcFlow.Xlsx]::Read($p)
    Assert-Equal (@($x.TableRows('tblConnectionLib') | ForEach-Object { "$($_['Connection'])|$($_['New name'])" }) -join ' ; ') 'BP-A|w-w wld 01 ; WELD-A|bp-a ; WELD-B|W-W WLD 01' 'no name changed, and what was typed is still there'
    Assert-Equal "$($x.Sheet('2 Beam ends').Text(3, 7))|$($x.Sheet('2 Beam ends').Text(3, 8))|$($x.Sheet('2 Beam ends').Text(2, 7))" 'WELD-A|WELD-B|BP-A'
    $o = Invoke-CfCli check -Workbook $p
    Assert-Match ($o -join "`n") "connection WELD-A cannot take the new name 'bp-a' typed on 1 Connections: another connection has that name"
}

Test 'calcs: check, then LibreOffice fills and calculates each connection; two connections on one template give their own DCRs' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    $o = Invoke-CfCli calcs -Workbook $filled -Engine libreoffice
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like 'run      3 calc steps: 3 OK, 0 invalid, 0 failed*' }).Count -eq 1) ($o -join "`n")
    $work = Join-Path $proj 'calcflow'
    $a = @([CalcFlow.Csv]::ReadTable((Join-Path $work 'data/results/J2-M2A__s1.checks.csv')))[0]
    $c = @([CalcFlow.Csv]::ReadTable((Join-Path $work 'data/results/J3-M2B__s1.checks.csv')))[0]
    Assert-Equal "$($a['Check'])|$($c['Check'])" 'DCR|DCR'
    Assert-True ([double]$a['Max DCR'] -gt 0 -and [double]$c['Max DCR'] -gt 0) 'both welds have a DCR'
    # the record of WELD-A holds its own leg; the other cells are the template's
    $rec = [CalcFlow.TemplateBook]::Open((Join-Path $work $a['Record']))
    Assert-Equal $rec.Sheet('Rect. Fillet Weld Group').Get(5, 1).Value '0.25'
    # a template of one load case at a time: each beam end of a mark has its own filled-in copy, named with it
    Assert-Match $a['Record'] 'FilledInCalcs[\\/]T003 Rect\. Fillet Weld Group_[^_]+_J2-M2A(_LC[^_]+)?\.xlsx$'
    Assert-Equal $rec.Sheet('Rect. Fillet Weld Group').Get(4, 5).Value '70'
    $recB = [CalcFlow.TemplateBook]::Open((Join-Path $work $c['Record']))
    Assert-Equal $recB.Sheet('Rect. Fillet Weld Group').Get(5, 1).Value '0.5'
    $bp = @([CalcFlow.Csv]::ReadTable((Join-Path $work 'data/results/J1-M1A__s1.csv')))
    Assert-True (@($bp | Where-Object { $_['Valid'] -ne 'Y' }).Count -eq 0) 'the base plate converged in every case'
    Assert-True (@(Get-ChildItem -LiteralPath (Join-Path $work 'reports') -Filter 'Design_Summary_*.xlsx').Count -ge 1) 'the summary'
}

Test 'the calcs of a renamed connection run once more: their copies are named for it, and the copies under the name of before are set aside' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    $kept = Join-Path $proj 'FilledInCalcs'
    $was = @(Get-ChildItem -LiteralPath $kept -Filter "${weld}_WELD-A_J2-M2A*.xlsx" | ForEach-Object { $_.Name })
    Assert-True ($was.Count -ge 1) 'the calc of WELD-A left its copy'
    $p = Join-Path $proj 'CalcFlow-renamed-run.xlsx'
    Save-Cells $filled $p @(, @('1 Connections', 'D3', 'W-W WLD F4'))
    $o = Invoke-CfCli refresh -Workbook $p -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $o = Invoke-CfCli calcs -Workbook $p -Engine libreoffice
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $all = $o -join "`n"
    Assert-Match $all 'its connection or template has another name: 1'
    Assert-Match $all "renamed  $($was.Count) filled-in copy\(ies\) under the name of before: moved to FilledInCalcs\\No longer used"
    Assert-True (@($o | Where-Object { $_ -like 'run      1 calc steps: 1 OK, 0 invalid, 0 failed*' }).Count -eq 1) $all
    Assert-Equal @(Get-ChildItem -LiteralPath $kept -Filter "${weld}_WELD-A_J2-M2A*.xlsx").Count 0 'none under the name of before'
    Assert-Equal @(Get-ChildItem -LiteralPath $kept -Filter "${weld}_W-W WLD F4_J2-M2A*.xlsx").Count $was.Count 'the copy is named for the connection as it is called now'
    foreach ($n in $was) { Assert-True (Test-Path -LiteralPath (Join-Path (Join-Path $kept 'No longer used') $n)) "$n is set aside" }
    # the other connections were not touched, and nothing runs a second time
    Assert-Equal @(Get-ChildItem -LiteralPath $kept -Filter "${weld}_WELD-B_J3-M2B*.xlsx").Count 1
    $o = Invoke-CfCli calcs -Workbook $p -Engine libreoffice
    Assert-True (@($o | Where-Object { $_ -like 'run      every calc step is up to date*' }).Count -eq 1) ($o -join "`n")
}

# ---- a template that takes a table of load rows: one copy per mark, its rows from the beam ends that call the mark
$tdir2 = Join-Path $dir 'templates2'
New-Item -ItemType Directory -Force -Path $tdir2 | Out-Null
$rowsXml = '<sheetData><row r="1">' + (@('Beam', 'Node', 'LC', 'Fx (kip)', 'Fy (kip)', 'Fz (kip)', 'Mx (kip-in)', 'My (kip-in)', 'Mz (kip-in)', 'DCR') | ForEach-Object -Begin { $i = 0 } -Process { $c = [CalcFlow.Xlsx]::ColName($i); $i++; "<c r=`"${c}1`" t=`"inlineStr`"><is><t>$_</t></is></c>" }) -join ''
$rowsXml += '<c r="M1" t="inlineStr"><is><t>Capacity (kip)</t></is></c><c r="N1"><v>100</v></c></row>'
for ($r = 2; $r -le 21; $r++) {
    $rowsXml += "<row r=`"$r`">"
    if ($r -le 3) { foreach ($c in 'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I') { $rowsXml += "<c r=`"$c$r`"><v>9</v></c>" } }      # sample rows
    $rowsXml += "<c r=`"J$r`"><f>IF(A$r=`"`",`"`",(ABS(D$r)+ABS(E$r)+ABS(F$r))/`$N`$1)</f></c>"
    if ($r -eq 3) { $rowsXml += '<c r="M3" t="inlineStr"><is><t>Max DCR</t></is></c><c r="N3"><f>MAX(J2:J21)</f></c>' }
    $rowsXml += '</row>'
}
$rowsXml += '</sheetData>'
New-MiniXlsx (Join-Path $tdir2 'Beam Shear Batch.xlsx') $rowsXml ''
$proj2 = Join-Path $dir 'proj2'
$o2 = Invoke-CfCli new -Out $proj2 -Anl $fixture -Templates $tdir2
$batch = 'T001 Beam-Shear-Batch'

Test "a load table is found in a template: its first cell, its columns in order, its rows and its units" {
    Assert-Equal $LASTEXITCODE 0 ($o2 -join "`n")
    $b = [CalcFlow.Xlsx]::Read((Join-Path $proj2 'CalcFlow.xlsx'))
    $t = @($b.TableRows('tblConfigTemplates'))[0]
    Assert-Equal "$($t['Template'])|$($t['Load table at'])|$($t['Load table columns'])|$($t['Max rows'])|$($t['Force unit'])|$($t['Moment unit'])|$($t['Loads'])" "$batch|A2|Beam, Node, LC, Fx, Fy, Fz, Mx, My, Mz|20|kip|kip-in|All cases"
    Assert-Equal ($b.Sheet($batch).Text(4, 1)) 'Capacity (kip)' 'the one typed input is a column of the schedule'
}

$b = [CalcFlow.Xlsx]::Read((Join-Path $proj2 'CalcFlow.xlsx'))
$cap = Get-Col $b $batch 'Capacity (kip)' 5
$orow = 3; $os = $b.Sheet('Setup Results'); while ($os.Text($orow - 1, 0)) { $orow++ }
$filled2 = Join-Path $proj2 'CalcFlow-filled.xlsx'
Save-Cells (Join-Path $proj2 'CalcFlow.xlsx') $filled2 @(
    @('1 Connections', 'A3', 'SB-1'), @('1 Connections', 'B3', $batch), @('1 Connections', 'A4', 'SB-2'), @('1 Connections', 'B4', $batch),
    @($batch, 'A6', 'SB-1'), @($batch, 'A7', 'SB-2'), @($batch, ($cap + '7'), 50),
    # beam 2 end I and beam 5 end J call SB-1; beam 2 end J and beam 7 end I call SB-2
    @('2 Beam ends', 'H4', 'SB-1'), @('2 Beam ends', 'I7', 'SB-1'), @('2 Beam ends', 'I4', 'SB-2'), @('2 Beam ends', 'H9', 'SB-2'),
    # a result beside the table: one DCR per row, from J2 down
    @('Setup Results', "A$orow", $batch), @('Setup Results', "B$orow", 'Y'), @('Setup Results', "C$orow", 'Row DCR'), @('Setup Results', "D$orow", 'dcr'), @('Setup Results', "F$orow", 'Y'),
    @('Setup Results', "G$orow", 'DCR'), @('Setup Results', "H$orow", 'Calc'), @('Setup Results', "I$orow", 'J2')
)

Test 'a connection on a load-table template is one calc: its table lists only the beam ends that call it, each with its own cases' {
    $o = Invoke-CfCli check -Workbook $filled2
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like 'check *2 of 2 connection calcs are ready: 0 error(s)*' }).Count -eq 1) ($o -join "`n")
    $plan = Join-Path $proj2 'calcflow/plan'
    $calcs = [CalcFlow.Csv]::ReadTable((Join-Path $plan 'calcs.csv'))
    Assert-Equal (@($calcs | ForEach-Object { "$($_['Calc']): $($_['Connections'])" }) -join ' | ') 'SB-1: J2-M2A J5-M5B | SB-2: J2-M7A J3-M2B'
    $dem = @([CalcFlow.Csv]::ReadTable((Join-Path $plan 'demands.csv')) | Where-Object { $_['Calc'] -eq 'SB-1' })
    Assert-Equal (@($dem | ForEach-Object { "$($_['Connection']):$($_['LC'])" }) -join ' ') 'J2-M2A:3 J2-M2A:101 J2-M2A:102 J5-M5B:3 J5-M5B:101 J5-M5B:102'
    $cases = @([CalcFlow.Csv]::ReadTable((Join-Path $plan 'cases.csv')) | Where-Object { $_['Calc'] -eq 'SB-1' })
    $row4 = @{}; foreach ($c in $cases | Where-Object { $_['Row'] -eq '4' }) { $row4[$c['Cell']] = $c['Value'] }
    Assert-Equal "$($row4['A2']) $($row4['B2']) $($row4['C2'])" '5 5 3' 'the fourth row is beam 5 at node 5, case 3 (cells are given for the first row; each row sits one lower)'
    $in = [CalcFlow.Csv]::ReadTable((Join-Path $proj2 'calcflow/generated/library/text/inputs.csv'))
    $fx = @($in | Where-Object { $_['Binding'] -eq 'load:Fx' })[0]
    Assert-Equal "$($fx['Cell'])|$($fx['Unit'])|$($fx['PerCase'])|$($fx['GuardCell'])|$($fx['GuardText'])" 'D2|kip|Y|D1|Fx (kip)'
}

Test 'calcs on a load table: each row gets its DCR, the unused rows are cleared, each connection keeps its own copy and capacity' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    $o = Invoke-CfCli calcs -Workbook $filled2 -Engine libreoffice
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like 'run      2 calc steps: 2 OK, 0 invalid, 0 failed*' }).Count -eq 1) ($o -join "`n")
    $work = Join-Path $proj2 'calcflow'
    $dem = @([CalcFlow.Csv]::ReadTable((Join-Path $work 'plan/demands.csv')))
    foreach ($m in @(@('SB-1', 100.0), @('SB-2', 50.0))) {
        $rows = @([CalcFlow.Csv]::ReadTable((Join-Path $work "data/results/$($m[0])__s1.csv")))
        Assert-Equal $rows.Count 6 "$($m[0]): two beam ends x three cases"
        foreach ($r in $rows) {
            $d = @($dem | Where-Object { $_['Calc'] -eq $m[0] -and $_['Row'] -eq $r['Row'] })[0]
            $want = ([Math]::Abs([double]$d['Fx (kip)']) + [Math]::Abs([double]$d['Fy (kip)']) + [Math]::Abs([double]$d['Fz (kip)'])) / $m[1]
            Assert-Near ([double]$r['DCR']) $want 1e-9 "$($m[0]) row $($r['Row'])"
        }
    }
    # per connection: its own rows' largest DCR
    $chk = @([CalcFlow.Csv]::ReadTable((Join-Path $work 'data/results/SB-1__s1.checks.csv')) | Where-Object { $_['Check'] -eq 'Row DCR' })
    Assert-Equal (@($chk | ForEach-Object { $_['Connection'] }) -join ',') ',J2-M2A,J5-M5B'
    # the record: six rows filled, the seventh cleared (the template's sample rows are gone)
    $rec = [CalcFlow.TemplateBook]::Open((Join-Path $work @($chk)[0]['Record']))
    $s = $rec.Sheet('Calc')
    Assert-Equal "$($s.Get(1, 0).Value) $($s.Get(1, 1).Value) $($s.Get(6, 0).Value)" '2 2 5'
    Assert-True ($s.Get(7, 0) -eq $null -or $s.Get(7, 0).IsEmpty) 'row 8 is empty'
    Assert-True ($s.Get(7, 3) -eq $null -or $s.Get(7, 3).IsEmpty) 'its forces too'
    # the summary: each beam end shows its own DCR
    $sum = [CalcFlow.Xlsx]::Read(@(Get-ChildItem -LiteralPath (Join-Path $work 'reports') -Filter 'Design_Summary_*.xlsx')[0].FullName)
    $conn = @($sum.TableRows('tblSummaryConnections') | Where-Object { $_['Connection'] })
    Assert-Equal (@($conn | ForEach-Object { "$($_['Beam end'])=$($_['Calc'])" }) -join ' ') 'J2-M2A=SB-1 J2-M7A=SB-2 J3-M2B=SB-2 J5-M5B=SB-1'
    Assert-Equal (@($conn | ForEach-Object { "$($_['Connection']) $($_['Beam'])$($_['End'])" }) -join ' | ') 'SB-1 2I | SB-2 7I | SB-2 2J | SB-1 5J' 'each by the name given to it, its beam and its end'
    Assert-True (@($conn | ForEach-Object { [double]$_['Row DCR'] } | Sort-Object -Unique).Count -ge 3) 'the beam ends have their own DCRs'
}

Test 'a table with more rows than its template holds: every copy is kept, each row names its copy, and the summary links a beam end to a copy that holds it' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    # the template's table is said to hold four rows: SB-1's six rows (two beam ends x three cases) take two copies
    $small = Join-Path $proj2 'CalcFlow-small.xlsx'
    $bb = [CalcFlow.Xlsx]::Read($filled2)
    Save-Cells $filled2 $small @(, @('Setup Templates', ((Get-Col $bb 'Setup Templates' 'Max rows' 2) + '3'), 4))
    $o = Invoke-CfCli calcs -Workbook $small -Engine libreoffice
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $work = Join-Path $proj2 'calcflow'
    $filled = Join-Path $proj2 'FilledInCalcs'
    $names = @(Get-ChildItem -LiteralPath $filled -Filter "${batch}_SB-1*.xlsx" | ForEach-Object { $_.Name } | Sort-Object)
    Assert-Equal ($names -join ' | ') "${batch}_SB-1_part1of2.xlsx | ${batch}_SB-1_part2of2.xlsx" 'both copies are kept, and the one copy of the run before is gone'
    # each row of the results names the copy that holds it: rows 1 to 4 the first, 5 and 6 the second
    $rows = @([CalcFlow.Csv]::ReadTable((Join-Path $work 'data/results/SB-1__s1.csv')))
    Assert-Equal (@($rows | ForEach-Object { [IO.Path]::GetFileName($_['Filled-in copy'].Replace('\', '/')) -replace '^.*_part', 'part' }) -join ' ') 'part1of2.xlsx part1of2.xlsx part1of2.xlsx part1of2.xlsx part2of2.xlsx part2of2.xlsx'
    # and the copy holds it: the second copy has beam 5's last two cases in its first two rows, and nothing below
    $second = [CalcFlow.TemplateBook]::Open((Join-Path $filled "${batch}_SB-1_part2of2.xlsx")).Sheet('Calc')
    Assert-Equal "$($second.Get(1, 0).Value) $($second.Get(2, 0).Value)" '5 5'
    Assert-True ($second.Get(3, 0) -eq $null -or $second.Get(3, 0).IsEmpty) 'its third row is empty'
    # a beam end's own check points at the copy with its governing row
    $chk = @([CalcFlow.Csv]::ReadTable((Join-Path $work 'data/results/SB-1__s1.checks.csv')) | Where-Object { $_['Check'] -eq 'Row DCR' -and $_['Connection'] -eq 'J5-M5B' })[0]
    $gov = @($rows | Where-Object { $_['Row'] -eq $chk['Row'] })[0]
    Assert-Equal $chk['Record'] $gov['Filled-in copy'] 'the record of J5-M5B is the copy its governing row is in'
    # the summary: J5-M5B is in both copies (its first case is the fourth row of the first), J2-M2A in the first only;
    # the cell is a link that leads from the summary's folder to the copy with the governing row
    $sumPath = @(Get-ChildItem -LiteralPath (Join-Path $work 'reports') -Filter 'Design_Summary_*.xlsx' | Sort-Object LastWriteTime)[-1].FullName
    $sum = [CalcFlow.Xlsx]::Read($sumPath)
    $rec = @{}; foreach ($r in $sum.TableRows('tblSummaryConnections')) { $rec[$r['Beam end']] = $r['Records'] }
    Assert-Equal $rec['J2-M2A'] "${batch}_SB-1_part1of2.xlsx"
    Assert-Match $rec['J5-M5B'] "^$([regex]::Escape($batch))_SB-1_part[12]of2\.xlsx  \(\+1 more: tab Filled-in copies\)$"
    $cs = [CalcFlow.TemplateBook]::Open($sumPath).Sheet('Connections')
    $rc = [Array]::IndexOf([string[]]@(0..40 | ForEach-Object { $sum.Sheet('Connections').Text(1, $_) }), 'Records')
    $links = @(2..5 | ForEach-Object { $cs.Get($_, $rc) } | Where-Object { $_ -and $_.IsFormula } | ForEach-Object { $_.Formula })
    Assert-Equal $links.Count 4 'every beam end has its link'
    foreach ($f in $links) {
        $m = [regex]::Match($f, '^HYPERLINK\("([^"]+)","([^"]+)"\)$')
        Assert-True $m.Success $f
        Assert-Match $m.Groups[1].Value '^\.\.\\\.\.\\FilledInCalcs\\' 'from calcflow\reports, two folders up'
        Assert-True (Test-Path -LiteralPath (Join-Path (Split-Path -Parent $sumPath) $m.Groups[1].Value.Replace('\', '/'))) "the link leads to a file: $($m.Groups[1].Value)"
    }
    # the tab of the copies: each with the beam ends and the cases it holds
    $copies = @($sum.TableRows('tblSummaryCopies') | Where-Object { $_['Calc'] -eq 'SB-1' })
    Assert-Equal (@($copies | ForEach-Object { "$($_['Filled-in copy'] -replace '^.*_part', 'part'): $($_['Beam ends']) [$($_['Load cases'])] $($_['Rows'])" }) -join ' | ') 'part1of2.xlsx: beam 2, end I; beam 5, end J [3, 101, 102] 4 | part2of2.xlsx: beam 5, end J [101, 102] 2'
    # back to a table that holds them all: one copy, and the two parts are cleared away
    $o = Invoke-CfCli calcs -Workbook $filled2 -Engine libreoffice
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (@(Get-ChildItem -LiteralPath $filled -Filter "${batch}_SB-1*.xlsx" | ForEach-Object { $_.Name }) -join ' | ') "${batch}_SB-1.xlsx"
}

Test 'a calc that came out invalid is said again by the next run, which has nothing new to calculate: the run does not read as done' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    # a word where SB-2's capacity belongs is caught by Check, before anything runs (2026-12-09)
    $bad = Join-Path $proj2 'CalcFlow-bad.xlsx'
    Save-Cells $filled2 $bad @(, @($batch, ($cap + '7'), 'forty'))
    $o = Invoke-CfCli calcs -Workbook $bad -Engine libreoffice
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like "*${batch}: connection SB-2, column 'Capacity (kip)': 'forty' is text, and the template's cell holds a number*" }).Count -eq 1) ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like 'run      *' }).Count -eq 0) 'nothing ran'
    # a capacity of nothing: its ratios cannot be worked out
    Save-Cells $filled2 $bad @(, @($batch, ($cap + '7'), 0))
    $o = Invoke-CfCli calcs -Workbook $bad -Engine libreoffice
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like 'run      1 calc steps: 0 OK, 1 invalid, 0 failed*' }).Count -eq 1) ($o -join "`n")
    # again, nothing changed: nothing is due, and SB-2 is still invalid
    $o = Invoke-CfCli calcs -Workbook $bad -Engine libreoffice
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like 'run      1 calc step(s) stand as they ended in an earlier run, their inputs unchanged since:' }).Count -eq 1) ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like "  invalid  SB-2 step 1 ($batch): *" }).Count -eq 1) ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like '*every calc step is up to date*' }).Count -eq 0) ($o -join "`n")
    # the capacity back: it runs, and the run ends well
    $o = Invoke-CfCli calcs -Workbook $filled2 -Engine libreoffice
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like '*stand as they ended*' }).Count -eq 0) ($o -join "`n")
}

# ---- labels a real template can hold, and Excel's rules for the headings of a table (a workbook that breaks one is
# "repaired" by Excel when it opens): a note of 300 characters beside an input, two labels that differ by a
# superscript or by case only, a label on two lines, a label that is a number
$tdir3 = Join-Path $dir 'templates3'
New-Item -ItemType Directory -Force -Path $tdir3 | Out-Null
$longLabel = 'Plate width. ' + ('Measure it between the outer faces, not between the welds. ' * 5)
$awkward = @($longLabel, "Area (in$([char]0xB2))", 'Area (in2)', "Plate`nthickness", '12', 'd', 'D')
$x3 = '<sheetData>'
for ($i = 0; $i -lt $awkward.Count; $i++) {
    $r = $i + 2
    $x3 += "<row r=`"$r`"><c r=`"A$r`" t=`"inlineStr`"><is><t xml:space=`"preserve`">$([Security.SecurityElement]::Escape($awkward[$i]))</t></is></c><c r=`"B$r`" s=`"1`"><v>$($i + 1)</v></c></row>"
}
$x3 += '<row r="10"><c r="A10" t="inlineStr"><is><t>Governing DCR</t></is></c><c r="B10"><f>SUM(B2:B8)/100</f></c></row></sheetData>'
New-MiniXlsx (Join-Path $tdir3 'Awkward Labels.xlsx') $x3 ''
$proj3 = Join-Path $dir 'proj3'
$o3 = Invoke-CfCli new -Out $proj3 -Anl $fixture -Templates $tdir3
$new3 = $LASTEXITCODE
$wb3 = Join-Path $proj3 'CalcFlow.xlsx'
$awk = 'T001 Awkward-Labels'

Test "awkward template labels become headings Excel takes: cut at 255 characters, one line, and told apart where Excel would see one name" {
    Assert-Equal $new3 0 ($o3 -join "`n")
    Assert-True ($longLabel.Length -gt 255) 'the note is longer than a heading may be'
    Assert-Equal ([CalcFlow.XlsxCheck]::Tables($wb3) -join '; ') ''
    $s = [CalcFlow.Xlsx]::Read($wb3).Sheet($awk)
    $heads = @(1..7 | ForEach-Object { $s.Text(4, $_) })
    Assert-True ($heads[0].Length -le 255 -and $heads[0].StartsWith('Plate width. Measure it') -and $heads[0].EndsWith(' ...')) $heads[0]
    Assert-Equal ($heads[1..6] -join '|') "Area (in$([char]0xB2))|Area (in2) [B4]|Plate thickness|12|d|D [B8]"
    # the Template Cells tab names each column the same way: that is how a column finds its cell
    $cells = @([CalcFlow.Xlsx]::Read($wb3).TableRows('tblTemplateCells') | Where-Object { $_['Template'] -eq $awk })
    Assert-Equal (@($cells | ForEach-Object { "$($_['Column'].Length -le 255)$($_['Cell'])" }) -join ' ') 'TrueB2 TrueB3 TrueB4 TrueB5 TrueB6 TrueB7 TrueB8'
    Assert-Equal @($cells | Where-Object { $_['Cell'] -eq 'B2' })[0]['Column'] $heads[0]
}

Test 'a value typed under a cut heading reaches its cell, and a refresh keeps it' {
    $b = [CalcFlow.Xlsx]::Read($wb3)
    $filled3 = Join-Path $proj3 'CalcFlow-filled.xlsx'
    Save-Cells $wb3 $filled3 @(
        @('1 Connections', 'A3', 'AW-1'), @('1 Connections', 'B3', $awk),
        @($awk, 'A6', 'AW-1'), @($awk, 'B6', 42), @($awk, 'D6', 7),
        @('2 Beam ends', 'H4', 'AW-1')
    )
    $o = Invoke-CfCli check -Workbook $filled3
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $plan = [CalcFlow.Csv]::ReadTable((Join-Path $proj3 'calcflow/plan/plan.csv'))
    Assert-Equal (@($plan | Where-Object { $_['Calc'] -eq 'J2-M2A' } | Sort-Object { $_['Cell'] } | ForEach-Object { "$($_['Cell'])=$($_['Value'])" }) -join ' ') 'B2=42 B4=7'
    # refresh: the workbook is rebuilt, and the values stay under their headings
    $w = Join-Path $proj3 'refresh'
    New-Item -ItemType Directory -Force -Path $w | Out-Null
    foreach ($f in @(Get-ChildItem -LiteralPath $proj3 -File | Where-Object { $_.Name -notlike 'CalcFlow*.xlsx' })) { Copy-Item -LiteralPath $f.FullName -Destination $w }
    Copy-Item -LiteralPath (Join-Path $proj3 'calcflow') -Destination $w -Recurse
    Copy-Item -LiteralPath $filled3 -Destination (Join-Path $w 'CalcFlow.xlsx')
    $o = Invoke-CfCli refresh -Workbook (Join-Path $w 'CalcFlow.xlsx') -NoWait -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $s = [CalcFlow.Xlsx]::Read((Join-Path $w 'CalcFlow.xlsx')).Sheet($awk)
    Assert-Equal "$($s.Text(5, 0))|$($s.Text(5, 1))|$($s.Text(5, 3))|$($s.Text(4, 3))" 'AW-1|42|7|Area (in2) [B4]'
    Assert-Equal ([CalcFlow.XlsxCheck]::Tables((Join-Path $w 'CalcFlow.xlsx')) -join '; ') ''
}

# ---- a workbook's sheets as calcs: which sheet reads which says what is one calc, and no input is left on no tab
# without the Template Sheets tab saying so
$tdir4 = Join-Path $dir 'templates4'
New-Item -ItemType Directory -Force -Path $tdir4 | Out-Null
$sheetOf = {
    param($labels, $extra)
    $x = '<sheetData>'
    for ($i = 0; $i -lt $labels.Count; $i++) { $r = $i + 2; $x += "<row r=`"$r`"><c r=`"A$r`" t=`"inlineStr`"><is><t>$($labels[$i])</t></is></c><c r=`"B$r`"><v>$($i + 1)</v></c></row>" }
    $x + $extra + '</sheetData>'
}
$result = { param($row, $label, $formula) "<row r=`"$row`"><c r=`"A$row`" t=`"inlineStr`"><is><t>$label</t></is></c><c r=`"B$row`"><f>$formula</f></c></row>" }
New-MiniBook (Join-Path $tdir4 'Split Calc.xlsx') ([ordered]@{
    'Input'  = & $sheetOf @('Width (in)', 'Depth (in)', 'Thick (in)', 'Fy (ksi)', 'Bolts', 'Edge (in)') ''
    'Calc'   = & $sheetOf @('Factor', 'Limit') (& $result 5 'Governing DCR' 'SUM(Input!B2:B7)*B2/B3/100+Shared!B2*0')
    'Other'  = & $sheetOf @('a (in)', 'b (in)', 'c (in)', 't (in)', 'n') (& $result 8 'DCR' 'SUM(B2:B6)/100+Shared!B2*0')
    'Shared' = & $sheetOf @('Es (ksi)') ''
    'Small'  = & $sheetOf @('P (kip)', 'Cap (kip)') (& $result 5 'DCR' 'B2/B3')
    'Tiny'   = & $sheetOf @('k') (& $result 4 'Area' 'B2*2')
    'Info'   = '<sheetData><row r="1"><c r="A1" t="inlineStr"><is><t>Read me</t></is></c></row></sheetData>'
}) ''
$proj4 = Join-Path $dir 'proj4'
$o4 = Invoke-CfCli new -Out $proj4 -Anl $fixture -Templates $tdir4
$new4 = $LASTEXITCODE
$wb4 = Join-Path $proj4 'CalcFlow.xlsx'

Test "a workbook's sheets become calcs by which sheet reads which: a tab per calc with the inputs of every sheet it reads, a shared sheet on each" {
    Assert-Equal $new4 0 ($o4 -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wb4)
    Assert-Equal (@($b.TableRows('tblConfigTemplates') | ForEach-Object { "$($_['Template'])=$($_['Sheet'])" }) -join ' | ') 'T001 Split-Calc Calc=Calc | T002 Split-Calc Other=Other | T003 Split-Calc Small=Small'
    $heads = { param($tab) $s = $b.Sheet($tab); $n = 1; $h = @(); while ($s.Text(4, $n)) { $h += $s.Text(4, $n); $n++ }; $h -join '|' }
    # Calc reads Input and Shared: its tab has its own two inputs, then theirs under the sheet's name
    Assert-Equal (& $heads 'T001 Split-Calc Calc') 'Factor|Limit|Input: Width (in)|Input: Depth (in)|Input: Thick (in)|Input: Fy (ksi)|Input: Bolts|Input: Edge (in)|Shared: Es (ksi)'
    Assert-Equal (& $heads 'T002 Split-Calc Other') 'a (in)|b (in)|c (in)|t (in)|n|Shared: Es (ksi)' 'Other reads Shared too, and nothing of Calc'
    Assert-Equal (& $heads 'T003 Split-Calc Small') 'P (kip)|Cap (kip)' 'two inputs and a DCR: a small calc of its own'
    $cell = @($b.TableRows('tblTemplateCells') | Where-Object { $_['Template'] -eq 'T001 Split-Calc Calc' -and $_['Column'] -eq 'Input: Width (in)' })[0]
    Assert-Equal "$($cell['Sheet'])!$($cell['Cell'])" 'Input!B2'
    # the Template Sheets tab: every sheet, and where its inputs went
    $rows = @{}; foreach ($r in $b.TableRows('tblTemplateSheets')) { $rows[$r['Sheet']] = $r }
    Assert-Equal (@('Input', 'Calc', 'Other', 'Shared', 'Small', 'Tiny', 'Info' | ForEach-Object { "$_=$($rows[$_]['Inputs']):$($rows[$_]['On tab'])" }) -join ' | ') 'Input=6:T001 Split-Calc Calc | Calc=2:T001 Split-Calc Calc | Other=5:T002 Split-Calc Other | Shared=1:T001 Split-Calc Calc, T002 Split-Calc Other | Small=2:T003 Split-Calc Small | Tiny=1: | Info=0:'
    Assert-Match $rows['Calc']['Says'] 'A calc tab of its own, which also holds the inputs of the sheets it works with: Input, Shared\.'
    Assert-Match $rows['Shared']['Says'] "Part of that calc: its inputs are columns of the tab, headed 'Shared: \.\.\.'"
    Assert-Match $rows['Tiny']['Says'] 'Its inputs are on no tab: .* add a row on Setup Templates with this File and Sheet'
    Assert-Match $rows['Info']['Says'] '^No input found\.'
    Assert-True (@($o4 | Where-Object { $_ -like 'sheets *7 sheets in the template workbooks: 3 with a calc tab, 2 more whose inputs are on those tabs, 1 with inputs on no tab*Template Sheets*' }).Count -eq 1) ($o4 -join "`n")
}

Test 'a value typed for an input of another sheet of the calc reaches that sheet' {
    $filled4 = Join-Path $proj4 'CalcFlow-filled.xlsx'
    $b = [CalcFlow.Xlsx]::Read($wb4)
    $tab = 'T001 Split-Calc Calc'
    $orow = @(2..40 | Where-Object { $b.Sheet('Setup Results').Text($_, 0) -eq $tab })[0] + 1
    Save-Cells $wb4 $filled4 @(
        @('1 Connections', 'A3', 'SC-1'), @('1 Connections', 'B3', $tab),
        @($tab, 'A6', 'SC-1'), @($tab, ((Get-Col $b $tab 'Input: Width (in)' 5) + '6'), 12), @($tab, ((Get-Col $b $tab 'Shared: Es (ksi)' 5) + '6'), 30000), @($tab, ((Get-Col $b $tab 'Limit' 5) + '6'), 4),
        @('2 Beam ends', 'H4', 'SC-1')
    )
    Assert-Equal $b.Sheet('Setup Results').Text($orow - 1, 1) 'Y' 'the one governing DCR of the calc is chosen'
    $o = Invoke-CfCli check -Workbook $filled4
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $plan = [CalcFlow.Csv]::ReadTable((Join-Path $proj4 'calcflow/plan/plan.csv'))
    Assert-Equal (@($plan | Where-Object { $_['Calc'] -eq 'J2-M2A' } | Sort-Object { "$($_['Sheet'])$($_['Cell'])" } | ForEach-Object { "$($_['Sheet'])!$($_['Cell'])=$($_['Value'])" }) -join ' ') 'Calc!B3=4 Input!B2=12 Shared!B2=30000'
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: the calc itself is skipped)' -ForegroundColor DarkGray; return }
    $o = Invoke-CfCli calcs -Workbook $filled4 -Engine libreoffice
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    # Input!B2 = 12 in place of 1: (12 + 2 + 3 + 4 + 5 + 6) * 1 / 4 / 100
    $chk = @([CalcFlow.Csv]::ReadTable((Join-Path $proj4 'calcflow/data/results/J2-M2A__s1.checks.csv')))[0]
    Assert-Near ([double]$chk['Max DCR']) 0.08 1e-9
}

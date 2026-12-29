# Master.Tests.ps1 -- setting up the master, the workbook with no model that every project is made from
# (2026-12-09, from the test users):
#   - every template workbook has its row and its tab, also one on which no input was found: the tab says so;
#   - the Template Sheets tab is shown there, and lists the fill colours found on each sheet;
#   - a fill given as Input fill adds its cells to the yellow ones;
#   - Check works on a master: it checks the set-up, and asks for no model.
# Every name and number is made up.

$dir = New-TestDir 'master'
$lib = Join-Path $dir 'library'
New-Item -ItemType Directory -Force -Path $lib | Out-Null
$y = New-Object CalcFlow.XStyle; $y.Fill = 'FFFFFF99'
$blue = New-Object CalcFlow.XStyle; $blue.Fill = 'FFDDEBF7'
# a template with yellow inputs and a result
$s = New-Object CalcFlow.XOutSheet 'Check'
$s.Set(1, 0, 'Capacity (kip)'); $s.Set(1, 1, (New-Object CalcFlow.XCell 30, $y))
$s.Set(2, 0, 'Demand (kip)'); $s.Set(2, 1, (New-Object CalcFlow.XCell 12, $y))
$s.Set(3, 0, 'Governing ratio'); $s.Set(3, 1, (New-Object CalcFlow.XFormula 'B3/B2', '0.4'))
[CalcFlow.XlsxWriter]::Write((Join-Path $lib 'Tie Check.xlsx'), [CalcFlow.XOutSheet[]]@($s), $null)
# a template whose inputs are blue, and whose result is typed: nothing on it reads as an input or a result
$s = New-Object CalcFlow.XOutSheet 'Sheet1'
$s.Set(1, 0, 'Seat width (in)'); $s.Set(1, 1, (New-Object CalcFlow.XCell 4, $blue))
$s.Set(2, 0, 'Seat length (in)'); $s.Set(2, 1, (New-Object CalcFlow.XCell 6, $blue))
$s.Set(3, 0, 'Checked by hand'); $s.Set(3, 1, 'yes')
[CalcFlow.XlsxWriter]::Write((Join-Path $lib 'Seat Check.xlsx'), [CalcFlow.XOutSheet[]]@($s), $null)
# a template whose only result is a verdict in words
$s = New-Object CalcFlow.XOutSheet 'Check'
$s.Set(1, 0, 'Bearing length (in)'); $s.Set(1, 1, (New-Object CalcFlow.XCell 5, $y))
$s.Set(2, 0, 'Needed (in)'); $s.Set(2, 1, (New-Object CalcFlow.XCell 3, $y))
$s.Set(3, 0, 'Bearing'); $s.Set(3, 1, (New-Object CalcFlow.XFormula 'IF(B2>=B3,"ADEQUATE","INADEQUATE")', 'ADEQUATE'))
[CalcFlow.XlsxWriter]::Write((Join-Path $lib 'Bearing Check.xlsx'), [CalcFlow.XOutSheet[]]@($s), $null)
$central = Join-Path $dir 'central'
$m = Join-Path $central 'CalcFlow.xlsx'
$bearing = 'T001 Bearing-Check'; $seat = 'T002 Seat-Check'; $tie = 'T003 Tie-Check'
$said = { param($o, $like) @($o | Where-Object { $_ -like $like }).Count }
function Set-Cells([string]$File, [object[]]$Cells) { $t = $File + '.tmp'; Save-Cells $File $t $Cells; Move-Item -LiteralPath $t -Destination $File -Force }
function Get-StartCell([string]$Book, [string]$Setting) {
    $st = [CalcFlow.Xlsx]::Read($Book).Sheet('Start')
    for ($r = 0; $r -lt 80; $r++) { if ($st.Text($r, 0) -eq $Setting) { return "B$($r + 1)" } }
    throw "no setting '$Setting' on Start"
}
function Get-Heads([string]$Tab) { $t = [CalcFlow.Xlsx]::Read($m).Sheet($Tab); return (@(1..8 | ForEach-Object { $t.Text(4, $_) } | Where-Object { $_ }) -join ' | ') }
$new = Invoke-CfCli master -Out $central -Templates $lib

Test 'every template workbook has its row and its tab, also one on which no input was found: its tab says so and what to do' {
    Assert-Equal $LASTEXITCODE 0 ($new -join "`n")
    $b = [CalcFlow.Xlsx]::Read($m)
    Assert-Equal (@($b.TableRows('tblConfigTemplates') | ForEach-Object { "$($_['Template'])=$($_['File'])/$($_['Sheet'])" }) -join ' | ') "$bearing=Bearing Check.xlsx/Check | $seat=Seat Check.xlsx/Sheet1 | $tie=Tie Check.xlsx/Check"
    Assert-True ($null -ne $b.Sheet($seat)) 'the tab of the template with nothing found'
    Assert-Equal (Get-Heads $seat) '' 'no column: no input was found'
    Assert-Equal (Get-Heads $tie) 'Capacity (kip) | Demand (kip)'
    $help = @{}; foreach ($r in $b.TableRows('tblHelp')) { $help[$r['Tab']] = $r['In full'] }
    Assert-Match $help[$seat] '^NO INPUT WAS FOUND on this sheet of the template: no cell with the input fill that holds a typed value\. If its inputs have another colour, give it as Input fill on the Start tab'
}

Test 'Template Sheets is shown in a master, and lists the fill colours found on each sheet with the ones taken as inputs' {
    $b = [CalcFlow.Xlsx]::Read($m)
    Assert-True (-not $b.Sheet('Template Sheets').Hidden) 'shown where the templates are set up'
    Assert-True ($b.Sheet('Template Cells').Hidden) 'the tool''s own tab stays hidden'
    $rows = @{}; foreach ($r in $b.TableRows('tblTemplateSheets')) { $rows[$r['File']] = $r }
    Assert-Equal $rows['Tie Check.xlsx']['Fills found'] 'FFFF99 x2 (inputs)'
    Assert-Equal $rows['Seat Check.xlsx']['Fills found'] 'DDEBF7 x2'
    Assert-Equal "$($rows['Seat Check.xlsx']['Inputs'])|$($rows['Seat Check.xlsx']['On tab'])" "0|$seat"
    Assert-Match $rows['Seat Check.xlsx']['Says'] 'If its inputs have a colour of their own \(Fills found\), add it to Input fill on the Start tab'
}

Test 'the fill given as Input fill adds its cells to the yellow ones: the template with blue inputs gets its columns, the yellow one keeps its own' {
    Set-Cells $m @(, @('Start', (Get-StartCell $m 'Input fill'), 'DDEBF7'))
    $o = Invoke-CfCli refresh -Workbook $m -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Heads $seat) 'Seat width (in) | Seat length (in)'
    Assert-Equal (Get-Heads $tie) 'Capacity (kip) | Demand (kip)' 'yellow is still an input colour'
    $rows = @{}; foreach ($r in [CalcFlow.Xlsx]::Read($m).TableRows('tblTemplateSheets')) { $rows[$r['File']] = $r }
    Assert-Equal "$($rows['Seat Check.xlsx']['Fills found'])|$($rows['Seat Check.xlsx']['Inputs'])" 'DDEBF7 x2 (inputs)|2'
}

Test 'Check works on a master: with nothing named it says so and passes; a mistake in the set-up is found there, before a project is made' {
    $o = Invoke-CfCli check -Workbook $m
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'model    none: this is a master. Its set-up is checked; nothing is planned or calculated.') 1 ($o -join "`n")
    Assert-Equal (& $said $o '`[note `] 1 Connections: no connection is named yet: there is nothing to check.*') 1 ($o -join "`n")
    Assert-Equal (& $said $o '*run Run all first*') 0 'a master is not asked for a model'
    # two connections: one with its row, one without; a third on a template that does not exist
    Set-Cells $m @(@('1 Connections', 'A3', 'TC-1'), @('1 Connections', 'B3', $tie), @('1 Connections', 'A4', 'ST-1'), @('1 Connections', 'B4', $seat), @('1 Connections', 'A5', 'XX-1'), @('1 Connections', 'B5', 'T009 Nope'),
        @($tie, 'A6', 'TC-1'), @($tie, 'B6', 'thirty'))
    $o = Invoke-CfCli check -Workbook $m
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (& $said $o "``[fix  ``] 1 Connections: connection XX-1: no template 'T009 Nope' on the Setup Templates tab") 1 ($o -join "`n")
    Assert-Equal (& $said $o "``[fix  ``] ${tie}: connection TC-1, column 'Capacity (kip)': 'thirty' is text, and the template's cell holds a number (30)*") 1 ($o -join "`n")
    Assert-Equal (& $said $o "``[fix  ``] ${seat}: connection ST-1 has no row on this tab: add one (1 Connections says it uses this template)") 1 ($o -join "`n")
    Assert-Equal (& $said $o "``[fix  ``] Setup Results: template $seat has no result with Use = Y: nothing would be read back") 1 ($o -join "`n")
    Assert-Equal (& $said $o 'check    4 thing(s) to fix in the workbook.*') 1 ($o -join "`n")
    # put right: the set-up is ready, and nothing is written for a model that is not there
    Set-Cells $m @(@('1 Connections', 'A4', ''), @('1 Connections', 'B4', ''), @('1 Connections', 'A5', ''), @('1 Connections', 'B5', ''), @($tie, 'B6', 30))
    $o = Invoke-CfCli check -Workbook $m
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'check    the set-up of 1 connection(s) on 1 template(s) is ready for a project') 1 ($o -join "`n")
    Assert-Equal (& $said $o '`[note `] Setup Templates: 2 template(s) have no connection yet: their set-up is not checked until one uses them') 1 ($o -join "`n")
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $central 'calcflow/generated'))) 'nothing is generated for a master'
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $central 'calcflow/plan'))) 'and nothing is planned'
}

Test 'the master''s menu has Refresh and Check the set-up; as the user sees it, Check ends as done with what a master is for' {
    $was = $env:CALCFLOW_DETAIL
    [Environment]::SetEnvironmentVariable('CALCFLOW_DETAIL', $null)
    try { $o = @(Invoke-CfCli check -Workbook $m) } finally { $env:CALCFLOW_DETAIL = $was }
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal @($o | Where-Object { $_ -eq '  1  Check             ok   1 connection(s) on 1 template(s)' }).Count 1 ($o -join "`n")
    Assert-Equal @($o | Where-Object { $_ -eq ' DONE   the set-up of 1 connection(s) is ready for a project' }).Count 1 ($o -join "`n")
    Assert-Equal @($o | Where-Object { $_ -eq ' Nothing was calculated: a master has no model. A project is set up from it with Setup.cmd.' }).Count 1 ($o -join "`n")
    $menu = @('q' | & (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy Bypass -File (Join-Path $script:CalcFlow 'CalcFlow.ps1') menu -Workbook $m 2>&1 | ForEach-Object { "$_" })
    Assert-Equal (@($menu | Where-Object { $_ -match '^  \d  ' } | ForEach-Object { ($_ -replace '\s{2,}', '|').Trim('|') }) -join ' / ') '2|Refresh the workbook|rebuilds it around the templates folder, keeping what you set up / 3|Check the set-up|lists what is missing or does not fit, before a project is made from it'
}

function Get-Calculated([string]$File) {
    $so = [CalcFlow.LibreOffice]::Find()
    if (-not $so) { return $null }
    $out = Join-Path $dir ('recalc-' + [Guid]::NewGuid().ToString('N').Substring(0, 6))
    [void][CalcFlow.LibreOffice]::Convert($so, [string[]]@($File), $out, 'xlsx', $out, 180)
    return [CalcFlow.Xlsx]::Read((Join-Path $out ([IO.Path]::GetFileName($File))))
}
function Get-Steps($Book) {
    $s = $Book.Sheet('Start')
    $top = @(0..40 | Where-Object { $s.Text($_, 1) -eq 'Your steps' })[0]
    $h = [ordered]@{}
    for ($r = $top + 1; $s.Text($r, 1).Length -gt 0; $r++) { $h[$s.Text($r, 1)] = "$($s.Text($r, 0))|$($s.Text($r, 3))" }
    return $h
}

Test 'a verdict in words other than OK or NG is found as a result, and a run judges it: ADEQUATE passes, INADEQUATE does not' {
    $rows = @([CalcFlow.Xlsx]::Read($m).TableRows('tblConfigOutputs') | Where-Object { $_['Template'] -eq $bearing })
    Assert-Equal (@($rows | ForEach-Object { "$($_['Result'])|$($_['Kind'])|$($_['Cell'])" }) -join ' / ') 'Bearing (status)|status|B4'
    foreach ($w in 'ADEQUATE', 'Adequate', 'O.K.', 'Passes', 'SAFE', 'Good', 'Satisfactory') { Assert-True ([CalcFlow.CalcRunner]::OkStatus -contains $w.ToUpperInvariant()) "$w is not taken for a pass" }
    foreach ($w in 'INADEQUATE', 'NOT ADEQUATE', 'UNSAFE', 'NG', 'FAILS', 'NO GOOD', 'OVERSTRESSED') { Assert-True ([CalcFlow.CalcRunner]::OkStatus -notcontains $w) "$w is taken for a pass" }
}

Test 'the Start tab counts the templates in use that report no result: a dash with nothing named, a count once a connection uses one' {
    $b = [CalcFlow.Xlsx]::Read($m)
    $step = 'Each template in use reports a result (Use = Y)'
    Assert-True ((Get-Steps $b).Contains($step)) 'the step is there'
    $lo = Get-Calculated $m
    if (-not $lo) { Write-Host '        (no LibreOffice here: the counts are not calculated)' -ForegroundColor DarkGray; return }
    # TC-1 uses the tie template, whose ratio is in use
    Assert-Equal (Get-Steps $lo)[$step] 'ok|every template in use reports a result'
    # a connection on the template with nothing found: it reports nothing
    Set-Cells $m @(@('1 Connections', 'A4', 'ST-1'), @('1 Connections', 'B4', $seat))
    Assert-Equal (Get-Steps (Get-Calculated $m))[$step] 'to do|1 template(s) in use report nothing'
    Set-Cells $m @(@('1 Connections', 'A3', ''), @('1 Connections', 'B3', ''), @('1 Connections', 'A4', ''), @('1 Connections', 'B4', ''))
    Assert-Equal (Get-Steps (Get-Calculated $m))[$step] '-|once a connection is named'
    Set-Cells $m @(@('1 Connections', 'A3', 'TC-1'), @('1 Connections', 'B3', $tie))
}

Test 'retiring a template: its file out of the folder, it stays with a note that says how; its row on Setup Templates deleted too, its tab and its results leave the workbook' {
    Move-Item -LiteralPath (Join-Path $lib 'Bearing Check.xlsx') -Destination (Join-Path $dir 'Bearing Check.aside')
    $o = Invoke-CfCli refresh -Workbook $m -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o "*template ${bearing}: Bearing Check.xlsx, sheet Check, was not found in the templates folder; its tab is kept as it was. To take it out of the workbook for good, delete its row on Setup Templates and run Refresh") 1 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($m)
    Assert-True ($null -ne $b.Sheet($bearing)) 'kept while its row is there'
    Assert-Equal @($b.TableRows('tblConfigOutputs') | Where-Object { $_['Template'] -eq $bearing }).Count 1
    # the row deleted (here: its name cleared, which is what the tool reads)
    $row = @($b.TableRows('tblConfigTemplates') | Where-Object { $_['Template'] -eq $bearing })[0]['__row']
    Set-Cells $m @(, @('Setup Templates', "A$row", ''))
    $o = Invoke-CfCli refresh -Workbook $m -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o "*template $bearing is retired: it has no row on Setup Templates and its file is not in the templates folder. Its tab and its 1 row(s) on Setup Results are left out of the workbook; the copy from before this refresh holds them") 1 ($o -join "`n")
    Assert-Equal (& $said $o '`[lost `]*') 0 'a retired template is not something lost'
    Assert-Equal (& $said $o "*tab '$bearing' is not written any more*") 0 'said once, with its template'
    $b = [CalcFlow.Xlsx]::Read($m)
    Assert-True ($null -eq $b.Sheet($bearing)) 'its tab is gone'
    Assert-Equal (@($b.TableRows('tblConfigTemplates') | ForEach-Object { $_['Template'] }) -join ' | ') "$seat | $tie"
    Assert-Equal @($b.TableRows('tblConfigOutputs') | Where-Object { $_['Template'] -eq $bearing }).Count 0 'its results are gone with it'
    Assert-Equal @($b.TableRows('tblTemplateCells') | Where-Object { $_['Template'] -eq $bearing }).Count 0
    $kept = @(Get-ChildItem -LiteralPath (Join-Path $central 'calcflow/backups') -Filter 'CalcFlow (before refresh *).xlsx' | Sort-Object LastWriteTime)[-1].FullName
    Assert-True ($null -ne [CalcFlow.Xlsx]::Read($kept).Sheet($bearing)) 'the copy from before the refresh holds the tab'
    # the next refresh has nothing more to say of it
    $o = Invoke-CfCli refresh -Workbook $m -NoOpen
    Assert-Equal (& $said $o '*retired*') 0 ($o -join "`n")
}

Test 'a retired template that a connection still names: the refresh says which, and Check stops on it' {
    Set-Cells $m @(@('1 Connections', 'A4', 'ST-1'), @('1 Connections', 'B4', $seat), @($seat, 'A6', 'ST-1'))
    Move-Item -LiteralPath (Join-Path $lib 'Seat Check.xlsx') -Destination (Join-Path $dir 'Seat Check.aside')
    $b = [CalcFlow.Xlsx]::Read($m)
    $row = @($b.TableRows('tblConfigTemplates') | Where-Object { $_['Template'] -eq $seat })[0]['__row']
    Set-Cells $m @(, @('Setup Templates', "A$row", ''))
    $o = Invoke-CfCli refresh -Workbook $m -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o "*template $seat is retired:*Connection ST-1 still names it on 1 Connections: give it another template, or clear the row") 1 ($o -join "`n")
    $o = Invoke-CfCli check -Workbook $m
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (& $said $o "``[fix  ``] 1 Connections: connection ST-1: no template '$seat' on the Setup Templates tab") 1 ($o -join "`n")
    Set-Cells $m @(@('1 Connections', 'A4', ''), @('1 Connections', 'B4', ''))
}

# ---- the set-up taken from the master again, in a project that exists (the engineer's choice, 2026-12-09: the
# set-up, and the connections the project does not have; what the project has of its own stays)
$lib2 = Join-Path $dir 'library2'
New-Item -ItemType Directory -Force -Path $lib2 | Out-Null
Copy-Item -LiteralPath (Join-Path $lib 'Tie Check.xlsx') -Destination $lib2
$s = New-Object CalcFlow.XOutSheet 'Check'
$s.Set(1, 0, 'Strap width (in)'); $s.Set(1, 1, (New-Object CalcFlow.XCell 4, $y))
$s.Set(2, 0, 'Strap gauge'); $s.Set(2, 1, (New-Object CalcFlow.XCell 12, $y))
$s.Set(3, 0, 'Governing ratio'); $s.Set(3, 1, (New-Object CalcFlow.XFormula 'B3/(B2*10)', '0.3'))
[CalcFlow.XlsxWriter]::Write((Join-Path $lib2 'Strap Check.xlsx'), [CalcFlow.XOutSheet[]]@($s), $null)
$central2 = Join-Path $dir 'central2'
$m2 = Join-Path $central2 'CalcFlow.xlsx'
$strap = 'T001 Strap-Check'; $tie2 = 'T002 Tie-Check'
$proj = Join-Path $dir 'proj'
$pw = Join-Path $proj 'CalcFlow.xlsx'
$new2 = Invoke-CfCli master -Out $central2 -Templates $lib2
function Get-Rows([string]$Book, [string]$Tab) {
    $t = [CalcFlow.Xlsx]::Read($Book).Sheet($Tab)
    $heads = @(1..8 | ForEach-Object { $t.Text(4, $_) } | Where-Object { $_ })
    $out = @()
    for ($r = 5; $t.Text($r, 0).Length -gt 0; $r++) { $out += ($t.Text($r, 0) + ': ' + (@(1..$heads.Count | ForEach-Object { $t.Text($r, $_) }) -join ',')) }
    return ($out -join ' | ')
}

Test 'a project made from a master keeps the master''s path on its Start tab, and its menu offers to take the set-up again' {
    Assert-Equal $LASTEXITCODE 0 ($new2 -join "`n")
    Set-Cells $m2 @(@('1 Connections', 'A3', 'TC-1'), @('1 Connections', 'B3', $tie2), @($tie2, 'A6', 'TC-1'), @($tie2, 'B6', 30))
    [void][CalcFlow.EngineerWorkbook]::CopyFromMaster($m2, $proj, 'frame.xlsx')
    Assert-Equal ([CalcFlow.EngineerWorkbook]::Settings($pw))['Master workbook'] ([IO.Path]::GetFullPath($m2))
    Assert-True (-not [CalcFlow.EngineerWorkbook]::Settings($m2).ContainsKey('Master workbook')) 'a master names none'
    Assert-Equal (Get-Rows $pw $tie2) 'TC-1: 30,'
    $menu = @('q' | & (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy Bypass -File (Join-Path $script:CalcFlow 'CalcFlow.ps1') menu -Workbook $pw 2>&1 | ForEach-Object { "$_" })
    Assert-Equal @($menu | Where-Object { $_ -match '^  7  Take the master''s set-up +how each template is set up, and the connections this project lacks; yours stay$' }).Count 1 ($menu -join "`n")
}

Test 'the set-up taken again: how each template is set up is the master''s, the master''s new connections come with their values, and what the project had stays as it was' {
    # the project goes its own way: its own value for TC-1, and a connection of its own
    Set-Cells $pw @(@($tie2, 'B6', 55), @('1 Connections', 'A4', 'PX-1'), @('1 Connections', 'B4', $tie2), @($tie2, 'A7', 'PX-1'), @($tie2, 'B7', 70))
    # the master moves on: a Source, how the loads are taken, a check's name, two more connections; and another value for TC-1
    $b = [CalcFlow.Xlsx]::Read($m2)
    $orow = @($b.TableRows('tblConfigOutputs') | Where-Object { $_['Template'] -eq $tie2 })[0]['__row']
    $trow = @($b.TableRows('tblConfigTemplates') | Where-Object { $_['Template'] -eq $tie2 })[0]['__row']
    Set-Cells $m2 @(@($tie2, 'C2', 'Fx'), @($tie2, 'B6', 99),
        @('Setup Templates', ((Get-Col $b 'Setup Templates' 'Loads' 2) + $trow), 'All cases'),
        @('Setup Results', ((Get-Col $b 'Setup Results' 'Check' 2) + $orow), 'Tie ratio'),
        @('1 Connections', 'A4', 'TC-2'), @('1 Connections', 'B4', $tie2), @($tie2, 'A7', 'TC-2'), @($tie2, 'B7', 44),
        @('1 Connections', 'A5', 'SC-1'), @('1 Connections', 'B5', $strap), @($strap, 'A6', 'SC-1'), @($strap, 'B6', 6))
    $o = Invoke-CfCli refresh -Workbook $pw -Master $m2 -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o "*template ${tie2}: Loads on Setup Templates is the master's now") 1 ($o -join "`n")
    Assert-Equal (& $said $o "*from the master: 1 row(s) of Setup Results (Use, Check, Kind, Expect, Per row) are the master's now") 1 ($o -join "`n")
    Assert-Equal (& $said $o '*from the master: 2 connection(s) the project did not have, each with its row of values: SC-1, TC-2') 1 ($o -join "`n")
    Assert-Equal (& $said $o "*tab ${tie2}: 1 cell(s) of its Source and Unit rows are the master's now") 1 ($o -join "`n")
    Assert-Equal (& $said $o '*from the master: the set-up of 1 template(s) on Setup Templates changed. The connections the project already had, and everything of its model, are as they were') 1 ($o -join "`n")
    Assert-Equal (& $said $o '`[lost `]*') 0 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($pw)
    Assert-Equal (@($b.TableRows('tblConnectionLib') | Where-Object { $_['Connection'] } | ForEach-Object { "$($_['Connection'])=$($_['Template'])" }) -join ' | ') "PX-1=$tie2 | SC-1=$strap | TC-1=$tie2 | TC-2=$tie2" 'in the order of their names'
    Assert-Equal (Get-Rows $pw $tie2) 'TC-1: 55, | PX-1: 70, | TC-2: 44,' 'TC-1 keeps the project''s 55, not the master''s 99'
    Assert-Equal (Get-Rows $pw $strap) 'SC-1: 6,'
    Assert-Equal $b.Sheet($tie2).Text(1, 2) 'Fx' 'the Source the master chose'
    Assert-Equal @($b.TableRows('tblConfigTemplates') | Where-Object { $_['Template'] -eq $tie2 })[0]['Loads'] 'All cases'
    Assert-Equal @($b.TableRows('tblConfigOutputs') | Where-Object { $_['Template'] -eq $tie2 })[0]['Check'] 'Tie ratio'
    # the master is not changed, and the project's workbook from before is kept
    Assert-Equal (Get-Rows $m2 $tie2) 'TC-1: 99, | TC-2: 44,'
    Assert-True (@(Get-ChildItem -LiteralPath (Join-Path $proj 'calcflow/backups') -Filter 'CalcFlow (before refresh *).xlsx').Count -ge 1) 'the workbook as it was'
    # again, with nothing new in the master: nothing changes, and it says so
    $o = Invoke-CfCli refresh -Workbook $pw -Master $m2 -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o '*from the master: the set-up of 0 template(s) on Setup Templates changed.*') 1 ($o -join "`n")
    Assert-Equal (& $said $o '*connection(s) the project did not have*') 0 ($o -join "`n")
    Assert-Equal (Get-Rows $pw $tie2) 'TC-1: 55, | PX-1: 70, | TC-2: 44,'
}

Test 'what is given as the master must be one: a project''s workbook, the workbook itself and a file that is not there are refused, and nothing is changed' {
    $before = (Get-Item -LiteralPath $pw).LastWriteTimeUtc
    $o = Invoke-CfCli refresh -Workbook $pw -Master $pw -NoOpen
    Assert-Equal $LASTEXITCODE 2 ($o -join "`n")
    Assert-Match ($o -join "`n") 'The master is this workbook itself: give the master the project was set up from\.'
    $other = Join-Path $dir 'proj-other'
    [void][CalcFlow.EngineerWorkbook]::CopyFromMaster($m2, $other, 'frame.xlsx')
    $o = Invoke-CfCli refresh -Workbook $pw -Master (Join-Path $other 'CalcFlow.xlsx') -NoOpen
    Assert-Equal $LASTEXITCODE 2 ($o -join "`n")
    Assert-Match ($o -join "`n") "is a project's workbook \(its Start tab names a model\), not a master\."
    $o = Invoke-CfCli refresh -Workbook $pw -Master (Join-Path $dir 'nowhere.xlsx') -NoOpen
    Assert-Equal $LASTEXITCODE 2 ($o -join "`n")
    Assert-Match ($o -join "`n") 'No such master workbook: '
    Assert-Equal (Get-Item -LiteralPath $pw).LastWriteTimeUtc $before 'the workbook was not written'
}

Test 'the tool has a launcher that makes a master: it asks for the two folders and runs CalcFlow.ps1 master beside it' {
    $cmd = Join-Path $script:CalcFlow 'New-Master.cmd'
    Assert-True (Test-Path -LiteralPath $cmd) 'New-Master.cmd is beside CalcFlow.ps1'
    $text = [IO.File]::ReadAllText($cmd)
    Assert-True (@([IO.File]::ReadAllBytes($cmd) | Where-Object { $_ -gt 127 }).Count -eq 0) 'plain ASCII'
    Assert-Match $text '"%~dp0CalcFlow\.ps1" master -Out "%CF_OUT:"=%" -Templates "%CF_TEMPLATES:"=%"' 'the two folders as given, a pasted path''s quotes taken off'
    Assert-Match $text 'if defined CF_TEMPLATES if defined CF_OUT ' 'nothing is run while one of them is missing'
    Assert-True ($text -notmatch '(?m)^:\w') 'no label: the file works whatever its line endings'
}

# Carry.Tests.ps1 -- what a refresh does with the things an engineer typed that it cannot simply carry (found by the
# test users of 2026-12-08). A cell given by hand in Input cells or Left out cells is an address, and follows its
# label when rows are put into the template: where the label is found in one other place the address is corrected,
# where the tool cannot tell the entry is set aside with a ? and check stops the template's calcs. What is typed
# beside a table, and a tab of the engineer's own, are not in the refreshed workbook: the refresh lists them apart,
# ends differently, and Run all stops on them. A beam end's row that goes takes its values with it, and that is said;
# a column the template no longer has is kept while it holds a value or a Source that reads the model.
# Every name and number is made up.

$dir = New-TestDir 'carry'
$anl = Join-Path $script:Fixtures 'frame-demo.anl'
$lib = Join-Path $dir 'library'
New-Item -ItemType Directory -Force -Path $lib | Out-Null
$y = New-Object CalcFlow.XStyle; $y.Fill = 'FFFFFF99'
$said = { param($o, $like) @($o | Where-Object { $_ -like $like }).Count }
function Set-Cells([string]$File, [object[]]$Cells) { $t = $File + '.tmp'; Save-Cells $File $t $Cells; Move-Item -LiteralPath $t -Destination $File -Force }

# A one-sheet check: two inputs with the input fill, two more that are plain cells (given by hand), and a line of
# instructions that has the fill and is no input. Shift: a row put in above "Beam depth" moves everything under it.
function Write-Splice([int]$Shift, [string]$Thickness = 'Web plate thickness (in)', [string]$Width = 'Web plate width (in)', [string[]]$Again = @(), [string]$Ratio = 'Governing ratio') {
    $s = New-Object CalcFlow.XOutSheet 'Check'
    $s.Set(0, 0, 'Splice check')
    $s.Set(2, 0, 'Bolt diameter (in)'); $s.Set(2, 1, (New-Object CalcFlow.XCell 0.75, $y))
    if ($Shift -gt 0) { $s.Set(3, 0, 'Grade'); $s.Set(3, 1, 'A36') }
    $s.Set(3 + $Shift, 0, 'Beam depth (in)'); $s.Set(3 + $Shift, 1, (New-Object CalcFlow.XCell 12, $y))
    $s.Set(5 + $Shift, 0, $Thickness); $s.Set(5 + $Shift, 1, 0.375)
    $s.Set(6 + $Shift, 0, $Width); $s.Set(6 + $Shift, 1, 9)
    $s.Set(8 + $Shift, 1, (New-Object CalcFlow.XCell 'Type the plate sizes above', $y))
    $t = 6 + $Shift; $w = 7 + $Shift; $d = 4 + $Shift
    $s.Set(10 + $Shift, 0, $Ratio); $s.Set(10 + $Shift, 1, (New-Object CalcFlow.XFormula "B3*B$d/(B$t*B$w*10)", '0.27'))
    $k = 14
    foreach ($a in $Again) { $s.Set($k, 0, $a); $s.Set($k, 1, 5); $k++ }
    [CalcFlow.XlsxWriter]::Write((Join-Path $lib 'Splice Check.xlsx'), [CalcFlow.XOutSheet[]]@($s), $null)
}
Write-Splice 0
$proj = Join-Path $dir 'proj'
$wb = Join-Path $proj 'CalcFlow.xlsx'
$tpl = 'T001 Splice-Check'
$new = Invoke-CfCli new -Out $proj -Anl $anl -Templates $lib
function Get-Given { $r = @([CalcFlow.Xlsx]::Read($wb).TableRows('tblConfigTemplates'))[0]; return "$($r['Input cells']) / $($r['Left out cells'])" }
function Get-Heads { $s = [CalcFlow.Xlsx]::Read($wb).Sheet($tpl); return (@(1..12 | ForEach-Object { $s.Text(4, $_) } | Where-Object { $_ }) -join ' | ') }
# the number of a column from its letter (A = 0)
function Get-ColIx([string]$Letters) { $c = 0; $r = 0; [void][CalcFlow.Xlsx]::ParseRef($Letters + '1', [ref]$c, [ref]$r); return $c }
function Get-Typed([string]$Head) { $b = [CalcFlow.Xlsx]::Read($wb); return $b.Sheet($tpl).Text(5, (Get-ColIx (Get-Col $b $tpl $Head 5))) }
function Get-CellOf([string]$Column) { return @([CalcFlow.Xlsx]::Read($wb).TableRows('tblTemplateCells') | Where-Object { $_['Template'] -eq $tpl -and $_['Column'] -eq $Column })[0] }

Test 'cells given by hand are columns under the names given; a cell left out is no column, and Template Cells keeps the label beside each' {
    Assert-Equal $LASTEXITCODE 0 ($new -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wb)
    Set-Cells $wb @(
        @('Setup Templates', ((Get-Col $b 'Setup Templates' 'Input cells' 2) + '3'), 'also Web t = B6, Web w = B7'),
        @('Setup Templates', ((Get-Col $b 'Setup Templates' 'Left out cells' 2) + '3'), 'B9'),
        @('1 Connections', 'A3', 'SP-1'), @('1 Connections', 'B3', $tpl), @('2 Beam ends', 'H3', 'SP-1'))
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Heads) 'Bolt diameter (in) | Beam depth (in) | Web t | Web w'
    $b = [CalcFlow.Xlsx]::Read($wb)
    Set-Cells $wb @(@($tpl, 'A6', 'SP-1'), @($tpl, ((Get-Col $b $tpl 'Beam depth (in)' 5) + '6'), 14), @($tpl, ((Get-Col $b $tpl 'Web t' 5) + '6'), 0.5), @($tpl, ((Get-Col $b $tpl 'Web w' 5) + '6'), 10))
    $t = Get-CellOf 'Web t'
    Assert-Equal "$($t['Cell'])|$($t['Label cell'])|$($t['Label'])" 'B6|A6|Web plate thickness (in)'
    $left = @($b.TableRows('tblTemplateCells') | Where-Object { $_['Kind'] -eq 'left out' })
    Assert-Equal (@($left | ForEach-Object { "$($_['Template'])|$($_['Column'])|$($_['Cell'])|$($_['Label cell'])|$($_['Label'])" }) -join ' ; ') "$tpl||B9|B9|Type the plate sizes above" 'a cell with nothing beside it is known by what it holds'
}

Test 'a refresh with nothing changed carries everything, marks no entry and says nothing is lost' {
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Given) 'also Web t = B6, Web w = B7 / B9'
    Assert-Equal (& $said $o '`[lost `]*') 0 ($o -join "`n")
    Assert-Equal (& $said $o '*has moved in*') 0 ($o -join "`n")
    Assert-Equal (& $said $o 'written  *: everything you had filled in is carried over') 1 ($o -join "`n")
    Assert-Equal "$(Get-Typed 'Web t') $(Get-Typed 'Web w') $(Get-Typed 'Beam depth (in)')" '0.5 10 14'
}

Test 'a row put into the template: each cell given by hand follows its label, the address is corrected and said, and every value typed stays with its input' {
    Write-Splice 1
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Given) 'also Web t = B7, Web w = B8 / B10'
    Assert-Equal (& $said $o "*template ${tpl}: the cell given in 'Input cells' as 'Web t = B6' has moved in Splice Check.xlsx (its label 'Web plate thickness (in)' moved, 1 row(s) down): the entry is now 'Web t = B7', and what was typed for it is kept") 1 ($o -join "`n")
    Assert-Equal (& $said $o "*the cell given in 'Input cells' as 'Web w = B7' has moved*the entry is now 'Web w = B8'*") 1 ($o -join "`n")
    Assert-Equal (& $said $o "*the cell given in 'Left out cells' as 'B9' has moved in Splice Check.xlsx (its label 'Type the plate sizes above' moved, 1 row(s) down): the entry is now 'B10'") 1 ($o -join "`n")
    Assert-Equal (Get-Heads) 'Bolt diameter (in) | Beam depth (in) | Web t | Web w' 'the line of instructions is still no column, and no input went missing'
    Assert-Equal "$(Get-Typed 'Web t') $(Get-Typed 'Web w') $(Get-Typed 'Beam depth (in)')" '0.5 10 14'
    Assert-Equal "$((Get-CellOf 'Web t')['Cell']) $((Get-CellOf 'Web w')['Cell']) $((Get-CellOf 'Beam depth (in)')['Cell'])" 'B7 B8 B5'
    # The result's cell moved too, and its row on Setup Results follows it by its label (2026-12-09; until then
    # Check stopped on it and the row was the engineer's to correct), with its Use as it was
    Assert-Equal (& $said $o "*Setup Results: ${tpl}, 'Governing ratio': its cell has moved in Splice Check.xlsx (its label 'Governing ratio' moved, 1 row(s) down): the row now reads B12 and keeps its Use and Check") 1 ($o -join "`n")
    $res = @([CalcFlow.Xlsx]::Read($wb).TableRows('tblConfigOutputs') | Where-Object { $_['Template'] -eq $tpl })
    Assert-Equal (@($res | ForEach-Object { "$($_['Result'])|$($_['Use'])|$($_['Cell'])|$($_['Label cell'])" }) -join ' / ') 'Governing ratio|Y|B12|A12' 'one row, moved: not a stale one and a new one'
    # and the calc is planned with each value in the cell its input is in now
    $c = Invoke-CfCli check -Workbook $wb
    Assert-Equal $LASTEXITCODE 0 ($c -join "`n")
    $cells = @{}; foreach ($r in [CalcFlow.Csv]::ReadTable((Join-Path $proj 'calcflow/plan/plan.csv'))) { $cells[$r['Cell']] = $r['Value'] }
    Assert-Equal "$($cells['B5']) $($cells['B7']) $($cells['B8'])" '14 0.5 10'
}

Test 'a result whose label is nowhere in the template now is not followed: its row is left as it is, and the refresh says what to correct' {
    # the template again, with the result's label reworded where it stands
    Write-Splice 1 -Ratio 'Utilisation'
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o "*Setup Results: ${tpl}, 'Governing ratio' (B12): the label it was read with, 'Governing ratio', is no longer at A12 in Splice Check.xlsx, and is nowhere on sheet Check now. The row is left as it is: correct its Cell and Label cell on Setup Results, or clear its Use") 1 ($o -join "`n")
    $res = @([CalcFlow.Xlsx]::Read($wb).TableRows('tblConfigOutputs') | Where-Object { $_['Template'] -eq $tpl })
    Assert-Equal (@($res | ForEach-Object { "$($_['Use'])|$($_['Cell'])|$($_['Label cell'])|$($_['Label'])" }) -join ' / ') 'Y|B12|A12|Governing ratio'
    # a template that has not changed since the workbook was last refreshed is not opened to look again
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal (& $said $o '*the label it was read with*') 0 ($o -join "`n")
    # the template as it was: the label is where the row says, and nothing is said
    Write-Splice 1
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o '*the label it was read with*') 0 ($o -join "`n")
    Assert-Equal (Get-Given) 'also Web t = B7, Web w = B8 / B10' 'the cells given by hand are where they were'
}

Test 'a label reworded where it stands: the tool cannot tell a move from a new wording, so the entry is set aside with a ?, its values kept, and check stops' {
    Write-Splice 1 'Web PL t (in)'
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Given) 'also ?Web t = B7, Web w = B8 / B10'
    Assert-Equal (& $said $o "*template ${tpl}: 'Web t = B7' in 'Input cells' on Setup Templates may no longer be the cell it was given for. The label beside B7 was 'Web plate thickness (in)', and is 'Web PL t (in)' now; that label is nowhere on sheet Check now. The entry is marked with a ? and is not used until you have looked: open Splice Check.xlsx, correct the address if the cell has moved, then take the ? away and run Refresh. What was typed for it stays on the tab.") 1 ($o -join "`n")
    Assert-Equal (Get-Heads) 'Bolt diameter (in) | Beam depth (in) | Web w | Web t' 'its column is kept, at the end'
    Assert-Equal "$(Get-Typed 'Web t') $(Get-Typed 'Web w')" '0.5 10'
    $c = Invoke-CfCli check -Workbook $wb
    Assert-Equal $LASTEXITCODE 1 ($c -join "`n")
    Assert-Equal (& $said $c "``[fix  ``] Setup Templates: template ${tpl}: 'Input cells' has an entry marked with a ? (Web t = B7). The template's layout changed under it and a refresh could not tell where the cell went: open the template, correct the address if the cell has moved, take the ? away, then run Refresh*") 1 ($c -join "`n")
    # the engineer looks: the cell is where it was. The ? away, and it is an input again, with its value
    $b = [CalcFlow.Xlsx]::Read($wb)
    Set-Cells $wb @(, @('Setup Templates', ((Get-Col $b 'Setup Templates' 'Input cells' 2) + '3'), 'also Web t = B7, Web w = B8'))
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Given) 'also Web t = B7, Web w = B8 / B10'
    Assert-Equal "$(Get-Typed 'Web t') $(Get-Typed 'Web w')" '0.5 10'
    Assert-Equal (Get-CellOf 'Web t')['Label'] 'Web PL t (in)' 'the label it has now is the one kept'
    $c = Invoke-CfCli check -Workbook $wb
    Assert-Equal $LASTEXITCODE 0 ($c -join "`n")
}

Test 'a label that now stands in two places is not followed to either: the entry is set aside' {
    Write-Splice 1 'Web PL t (in)' 'Plate width' @('Web plate width (in)', 'Web plate width (in)')
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Given) 'also Web t = B7, ?Web w = B8 / B10'
    Assert-Equal (& $said $o "*'Web w = B8' in 'Input cells' on Setup Templates may no longer be the cell it was given for. The label beside B8 was 'Web plate width (in)', and is 'Plate width' now; that label is in 2 places on the sheet.*") 1 ($o -join "`n")
    # in one other place only: it is followed there
    Write-Splice 1 'Web PL t (in)' 'Plate width' @('Web plate width (in)')
    $b = [CalcFlow.Xlsx]::Read($wb)
    Set-Cells $wb @(, @('Setup Templates', ((Get-Col $b 'Setup Templates' 'Input cells' 2) + '3'), 'also Web t = B7, Web w = B8'))
    # (the entry was set aside, so no label is kept for it: taken as given. Give it its label back first)
    Write-Splice 1 'Web PL t (in)'
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal (Get-Given) 'also Web t = B7, Web w = B8 / B10' ($o -join "`n")
    Write-Splice 1 'Web PL t (in)' 'Plate width' @('Web plate width (in)')
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Given) 'also Web t = B7, Web w = B15 / B10' ($o -join "`n")
    Assert-Equal (& $said $o "*as 'Web w = B8' has moved in Splice Check.xlsx (its label 'Web plate width (in)' moved, 7 row(s) down): the entry is now 'Web w = B15'*") 1 ($o -join "`n")
    Assert-Equal (Get-Typed 'Web w') '10'
}

# ---- what is not in the refreshed workbook: typed beside a table, a tab of the engineer's own
$lib2 = Join-Path $dir 'library2'
New-Item -ItemType Directory -Force -Path $lib2 | Out-Null
$s = New-Object CalcFlow.XOutSheet 'Check'
$s.Set(1, 0, 'Capacity (kip)'); $s.Set(1, 1, (New-Object CalcFlow.XCell 30, $y))
$s.Set(2, 0, 'Demand (kip)'); $s.Set(2, 1, (New-Object CalcFlow.XCell 12, $y))
$s.Set(3, 0, 'Governing ratio'); $s.Set(3, 1, (New-Object CalcFlow.XFormula 'B3/B2', '0.4'))
[CalcFlow.XlsxWriter]::Write((Join-Path $lib2 'Tie Check.xlsx'), [CalcFlow.XOutSheet[]]@($s), $null)
$s2 = New-Object CalcFlow.XOutSheet 'Rows'
$s2.Set(0, 0, 'Shelf batch')
$k = 0; foreach ($h in 'Braced?', 'Beam #', 'Node #', 'FX (kip)', 'FY (kip)', 'Shear ratio') { $s2.Set(5, $k, $h); $k++ }
foreach ($r in 6..11) { foreach ($c in 0..4) { $s2.Set($r, $c, (New-Object CalcFlow.XCell '', $y)) }; $s2.Set($r, 5, (New-Object CalcFlow.XFormula "IF(B$($r + 1)=`"`",`"`",ABS(E$($r + 1))/30)", '')) }
$s2.Set(6, 0, (New-Object CalcFlow.XCell 'Yes', $y)); $s2.Set(6, 1, (New-Object CalcFlow.XCell 12, $y)); $s2.Set(6, 2, (New-Object CalcFlow.XCell 5, $y)); $s2.Set(6, 3, (New-Object CalcFlow.XCell 3, $y)); $s2.Set(6, 4, (New-Object CalcFlow.XCell 4, $y))
[CalcFlow.XlsxWriter]::Write((Join-Path $lib2 'Shelf Batch.xlsx'), [CalcFlow.XOutSheet[]]@($s2), $null)
$proj2 = Join-Path $dir 'proj2'
$wb2 = Join-Path $proj2 'CalcFlow.xlsx'
$shelf = 'T001 Shelf-Batch'; $tie = 'T002 Tie-Check'
$new2 = Invoke-CfCli new -Out $proj2 -Anl $anl -Templates $lib2

Test 'what is typed beside a table is not in the refreshed workbook: listed apart, the refresh ends on it with its own exit code, and the copy from before holds it' {
    Assert-Equal $LASTEXITCODE 0 ($new2 -join "`n")
    Set-Cells $wb2 @(@('1 Connections', 'A3', 'TC-1'), @('1 Connections', 'B3', $tie), @('1 Connections', 'F3', 'ask the checker'), @('2 Beam ends', 'M5', 'see the sketch'))
    $o = Invoke-CfCli refresh -Workbook $wb2 -NoOpen
    Assert-Equal $LASTEXITCODE 3 ($o -join "`n")
    Assert-Equal (& $said $o '`[lost `] 2 cell(s) typed beside a table: 1 Connections!F3 (ask the checker), 2 Beam ends!M5 (see the sketch). A refresh keeps what is in a tab''s table (a column of your own inside it too), and nothing next to it') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'written  *CalcFlow.xlsx: 1 thing(s) you had typed are NOT in it: the line(s) marked `[lost `] above say which*') 1 ($o -join "`n")
    Assert-Equal (& $said $o '         They are in the workbook as it was: CalcFlow (before refresh *).xlsx, in *backups.') 1 ($o -join "`n")
    Assert-Equal (& $said $o '*everything you had filled in is carried over*') 0 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wb2)
    Assert-Equal "$($b.Sheet('1 Connections').Text(2, 0))|$($b.Sheet('1 Connections').Text(2, 5))" 'TC-1|' 'the table''s row is carried, the cell beside it is not'
    $kept = @(Get-ChildItem -LiteralPath (Join-Path $proj2 'calcflow/backups') -Filter 'CalcFlow (before refresh *).xlsx' | Sort-Object LastWriteTime)[-1].FullName
    Assert-Equal ([CalcFlow.Xlsx]::Read($kept).Sheet('1 Connections').Text(2, 5)) 'ask the checker'
    # the next refresh has nothing of the kind
    $o = Invoke-CfCli refresh -Workbook $wb2 -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o '`[lost `]*') 0 ($o -join "`n")
}

Test 'Run all stops after a refresh that could not carry everything, before anything is calculated; the next Run all carries on' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    Copy-Item -LiteralPath $anl -Destination (Join-Path $proj2 'frame-demo.anl')
    $st = [CalcFlow.Xlsx]::Read($wb2).Sheet('Start')
    $row = @(0..60 | Where-Object { $st.Text($_, 0) -eq 'Anl file' })[0] + 1
    # a template new to the folder (a refresh is due), and a note typed beside the table
    Copy-Item -LiteralPath (Join-Path $lib2 'Tie Check.xlsx') -Destination (Join-Path $lib2 'Strap Check.xlsx')
    Set-Cells $wb2 @(@('Start', "B$row", 'frame-demo.anl'), @('2 Beam ends', 'H3', 'TC-1'), @($tie, 'A6', 'TC-1'), @('1 Connections', 'F3', 'ask the checker'))
    $o = Invoke-CfCli all -Workbook $wb2 -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (& $said $o '`[lost `] 1 cell(s) typed beside a table: 1 Connections!F3 (ask the checker)*') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      stopped: the refresh could not carry everything you had typed (the lines marked `[lost `] above).') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      the calcs:*') 0 'nothing is calculated before the engineer has looked'
    $o = Invoke-CfCli all -Workbook $wb2 -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'all      done:*') 1 ($o -join "`n")
}

Test 'a beam end that no longer calls the connection: its row on the tab of beam ends goes, and what it held is said' {
    $b = [CalcFlow.Xlsx]::Read($wb2)
    Set-Cells $wb2 @(@('1 Connections', 'A4', 'SH-1'), @('1 Connections', 'B4', $shelf), @($shelf, 'A6', 'SH-1'), @('2 Beam ends', 'H4', 'SH-1'), @('2 Beam ends', 'I4', 'SH-1'))
    $o = Invoke-CfCli refresh -Workbook $wb2 -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wb2)
    $ends = "$shelf ends"
    $col = Get-Col $b $ends 'Braced?' 2
    Assert-Equal "$($b.Sheet($ends).Text(2, 0)) $($b.Sheet($ends).Text(2, 1)) | $($b.Sheet($ends).Text(3, 0)) $($b.Sheet($ends).Text(3, 1))" '2 I | 2 J'
    Set-Cells $wb2 @(@($ends, ($col + '3'), 'Yes'), @($ends, ($col + '4'), 'No'), @('2 Beam ends', 'I4', ''))
    $o = Invoke-CfCli refresh -Workbook $wb2 -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o "``[note ``] tab ${ends}: beam 2, end J does not call a connection of this template now: its row is gone, with what it held (Braced? = No)") 1 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wb2)
    Assert-Equal "$($b.Sheet($ends).Text(2, 0)) $($b.Sheet($ends).Text(2, 1)) $($b.Sheet($ends).Text(2, (Get-ColIx $col)))|$($b.Sheet($ends).Text(3, 0))" '2 I Yes|'
}

Test 'a column the template no longer has is kept while it holds a value or a Source that reads the model, and said; one with neither goes' {
    # the Source of Demand reads the model, and nothing is typed under it; Capacity has a value
    $b = [CalcFlow.Xlsx]::Read($wb2)
    $dem = Get-Col $b $tie 'Demand (kip)' 5; $cap = Get-Col $b $tie 'Capacity (kip)' 5
    Set-Cells $wb2 @(@($tie, ($dem + '2'), 'Fx'), @($tie, ($dem + '3'), 'kip'), @($tie, ($cap + '6'), 45))
    # the template again, with other cells altogether: neither input is where it was, nor under its name
    $n = New-Object CalcFlow.XOutSheet 'Check'
    $n.Set(6, 0, 'Strength (kip)'); $n.Set(6, 3, (New-Object CalcFlow.XCell 30, $y))
    $n.Set(7, 0, 'Governing ratio'); $n.Set(7, 3, (New-Object CalcFlow.XFormula '12/D7', '0.4'))
    [CalcFlow.XlsxWriter]::Write((Join-Path $lib2 'Tie Check.xlsx'), [CalcFlow.XOutSheet[]]@($n), $null)
    $o = Invoke-CfCli refresh -Workbook $wb2 -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o "*tab ${tie}: column 'Capacity (kip)' is no longer an input of the template (renamed or moved in the template?). It is kept at the end with its values: move them to the right column, then delete it") 1 ($o -join "`n")
    Assert-Equal (& $said $o "*tab ${tie}: column 'Demand (kip)' is no longer an input of the template (renamed or moved in the template?). It is kept at the end with its Source (Fx): move it to the right column, then delete it") 1 ($o -join "`n")
    $s = [CalcFlow.Xlsx]::Read($wb2).Sheet($tie)
    Assert-Equal (@(1..6 | ForEach-Object { "$($s.Text(4, $_))=$($s.Text(1, $_))" } | Where-Object { $_ -ne '=' }) -join ' | ') 'Strength (kip)=Typed here | Capacity (kip)=Typed here | Demand (kip)=Fx'
}

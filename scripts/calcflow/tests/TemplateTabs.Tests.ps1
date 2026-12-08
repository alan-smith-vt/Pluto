# TemplateTabs.Tests.ps1 -- which template tabs a workbook shows. A project's workbook (one tied to a model) shows the
# tabs of the templates in use: a template with a mark chosen at a beam end on Model Config, or with a mark on
# Connection Lib that has no row on its tab yet. The other templates' tabs are in the workbook, hidden, each with its
# tab of beam ends: what is typed on them is kept, checked and used. A workbook with no model (a master) shows every
# tab. Every name and number is made up.

$dir = New-TestDir 'tabs'
$anl = Join-Path $script:Fixtures 'frame-demo.anl'
$lib = Join-Path $dir 'library'
New-Item -ItemType Directory -Force -Path $lib | Out-Null
$y = New-Object CalcFlow.XStyle; $y.Fill = 'FFFFFF99'

# three one-sheet templates, and one that is a table of rows with a column typed per beam end
foreach ($name in 'Clip Check', 'Lug Check', 'Seat Check') {
    $s = New-Object CalcFlow.XOutSheet 'Check'
    $s.Set(1, 0, 'Capacity (kip)'); $s.Set(1, 1, (New-Object CalcFlow.XCell 30, $y))
    $s.Set(2, 0, 'Demand (kip)'); $s.Set(2, 1, (New-Object CalcFlow.XCell 12, $y))
    $s.Set(3, 0, 'Governing ratio'); $s.Set(3, 1, (New-Object CalcFlow.XFormula 'B3/B2', '0.4'))
    [CalcFlow.XlsxWriter]::Write((Join-Path $lib "$name.xlsx"), [CalcFlow.XOutSheet[]]@($s), $null)
}
$s2 = New-Object CalcFlow.XOutSheet 'Rows'
$s2.Set(0, 0, 'Shelf batch')
$s2.Set(2, 0, 'Grade:'); $s2.Set(2, 1, (New-Object CalcFlow.XCell 'G1', $y))
$k = 0; foreach ($h in 'Braced?', 'Beam #', 'Node #', 'FX (kip)', 'FY (kip)', 'Shear ratio') { $s2.Set(5, $k, $h); $k++ }
foreach ($r in 6..11) { foreach ($c in 0..4) { $s2.Set($r, $c, (New-Object CalcFlow.XCell '', $y)) }; $s2.Set($r, 5, (New-Object CalcFlow.XFormula "IF(B$($r + 1)=`"`",`"`",ABS(E$($r + 1))/30)", '')) }
$s2.Set(6, 0, (New-Object CalcFlow.XCell 'Yes', $y)); $s2.Set(6, 1, (New-Object CalcFlow.XCell 12, $y)); $s2.Set(6, 2, (New-Object CalcFlow.XCell 5, $y)); $s2.Set(6, 3, (New-Object CalcFlow.XCell 3, $y)); $s2.Set(6, 4, (New-Object CalcFlow.XCell 9, $y))
[CalcFlow.XlsxWriter]::Write((Join-Path $lib 'Shelf Batch.xlsx'), [CalcFlow.XOutSheet[]]@($s2), $null)

$proj = Join-Path $dir 'proj'
$wb = Join-Path $proj 'CalcFlow.xlsx'
$clip = 'T001 Clip-Check'; $lug = 'T002 Lug-Check'; $seat = 'T003 Seat-Check'; $shelf = 'T004 Shelf-Batch'
$said = { param($o, $like) @($o | Where-Object { $_ -like $like }).Count }
function Set-Cells([string]$File, [object[]]$Cells) { $t = $File + '.tmp'; Save-Cells $File $t $Cells; Move-Item -LiteralPath $t -Destination $File -Force }
# the tabs a workbook holds hidden, in its order
function Get-Hidden([string]$File) { return (@([CalcFlow.Xlsx]::Read($File).Sheets | Where-Object { $_.Hidden } | ForEach-Object { $_.Name }) -join ' | ') }

Test 'a new project''s workbook holds its template tabs hidden, none being in use yet; every other tab is shown, and the workbook opens on Start' {
    $o = Invoke-CfCli new -Out $proj -Anl $anl -Templates $lib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Hidden $wb) "$clip | $lug | $seat | $shelf | $shelf ends" ($o -join "`n")
    Assert-Equal (& $said $o 'tabs     0 template tab(s) shown, 4 in the workbook and hidden: no beam end calls their connections*Unhide*') 1 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wb)
    Assert-Equal $b.Sheets[0].Name 'Start'
    foreach ($t in 'Start', 'Model Config', 'Connection Lib', 'Templates', 'Outputs', 'Load Cases') { Assert-True (-not $b.Sheet($t).Hidden) "$t is shown" }
    # a hidden tab is a full tab: its columns are there
    Assert-Equal "$($b.Sheet($lug).Text(4, 0))|$($b.Sheet($lug).Text(4, 1))" 'Connection|Capacity (kip)'
    # in the file: the sheet is marked hidden where Excel reads it, and the first sheet is the one selected
    $zip = [IO.Compression.ZipFile]::OpenRead($wb)
    try {
        $r = New-Object IO.StreamReader ($zip.GetEntry('xl/workbook.xml').Open()); $x = $r.ReadToEnd(); $r.Dispose()
    }
    finally { $zip.Dispose() }
    Assert-Equal ([regex]::Matches($x, 'state="hidden"').Count) 5
    Assert-True ($x -like '*activeTab="0"*') $x
}

Test 'a mark typed on Connection Lib brings its template''s tab up at the next refresh, for its row; the others stay hidden' {
    Set-Cells $wb @(@('Connection Lib', 'A3', 'LG-1'), @('Connection Lib', 'B3', $lug))
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Hidden $wb) "$clip | $seat | $shelf | $shelf ends" ($o -join "`n")
    Assert-Equal (& $said $o 'tabs     1 template tab(s) shown, 3 in the workbook and hidden*') 1 ($o -join "`n")
}

Test 'once the mark has its row and no beam end calls it, the next refresh hides the tab again and keeps the row' {
    Set-Cells $wb @(@($lug, 'A6', 'LG-1'), @($lug, 'B6', 45))
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Hidden $wb) "$clip | $lug | $seat | $shelf | $shelf ends" ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wb)
    Assert-Equal "$($b.Sheet($lug).Text(5, 0))|$($b.Sheet($lug).Text(5, 1))|$($b.Sheet('Connection Lib').Text(2, 0))" 'LG-1|45|LG-1' 'what was typed is on the hidden tab'
}

Test 'a mark chosen at a beam end shows its template''s tab, and the tab of beam ends with it; the last beam end cleared, the next refresh hides both and keeps what was typed' {
    Set-Cells $wb @(@('Connection Lib', 'A4', 'SB-1'), @('Connection Lib', 'B4', $shelf), @($shelf, 'A6', 'SB-1'), @($shelf, ((Get-Col ([CalcFlow.Xlsx]::Read($wb)) $shelf 'Grade' 5) + '6'), 'G2'),
        @('Model Config', 'F3', 'LG-1'), @('Model Config', 'G4', 'SB-1'))
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Hidden $wb) "$clip | $seat" ($o -join "`n")
    Assert-Equal (& $said $o 'tabs     2 template tab(s) shown, 2 in the workbook and hidden*') 1 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wb)
    Assert-Equal (@($b.TableRows('tblEnds1') | ForEach-Object { "$($_['Beam'])$($_['End'])=$($_['Connection'])" }) -join ' ') '2J=SB-1'
    # what is typed per beam end, then the beam ends cleared
    Set-Cells $wb @(@("$shelf ends", ((Get-Col $b "$shelf ends" 'Braced?' 2) + '3'), 'Yes'), @('Model Config', 'F3', ''), @('Model Config', 'G4', ''))
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Hidden $wb) "$clip | $lug | $seat | $shelf | $shelf ends" ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wb)
    Assert-Equal "$($b.Sheet($lug).Text(5, 1))|$($b.Sheet($shelf).Text(5, 0))|$($b.Sheet($shelf).Text(5, [Array]::IndexOf(@(0..9 | ForEach-Object { $b.Sheet($shelf).Text(4, $_) }), 'Grade')))" '45|SB-1|G2' 'the marks'' rows are kept on the hidden tabs'
}

Test 'a workbook with no model shows every tab: a master, and its refresh with marks in it' {
    $central = Join-Path $dir 'central'
    $o = Invoke-CfCli master -Out $central -Templates $lib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $m = Join-Path $central 'CalcFlow.xlsx'
    Assert-Equal (Get-Hidden $m) '' ($o -join "`n")
    Assert-Equal (& $said $o 'tabs     *') 0 ($o -join "`n")
    Set-Cells $m @(@('Connection Lib', 'A3', 'LG-1'), @('Connection Lib', 'B3', $lug), @($lug, 'A6', 'LG-1'), @($lug, 'B6', 45))
    $o = Invoke-CfCli refresh -Workbook $m -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Hidden $m) '' ($o -join "`n")
    Assert-Equal (& $said $o 'tabs     *') 0 ($o -join "`n")
}

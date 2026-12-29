# Refresh.Tests.ps1 -- what happens after the workbook was set up: a template is added to the folder, the model has
# other beams, a template's inputs are given by hand. post-process and check say so, "refresh" rebuilds the workbook
# around what was filled in, and the Start tab checks the force units as they are typed.

$dir = New-TestDir 'refresh'
$fixture = Join-Path $script:Fixtures 'frame-demo.anl'
$tdir = Join-Path $dir 'templates'
New-Item -ItemType Directory -Force -Path $tdir | Out-Null
Copy-Item -Path (Join-Path (Join-Path $script:Fixtures 'templates') '*') -Destination $tdir -Recurse
$proj = Join-Path $dir 'proj'
$o = Invoke-CfCli new -Out $proj -Anl $fixture -Templates $tdir
$newExit = $LASTEXITCODE
$wbPath = Join-Path $proj 'CalcFlow.xlsx'
$weld = 'T003 Rect. Fillet Weld Group'
$plate = 'T001 Base_Plate_Anchorage'      # the workbook's one calc: its Calc sheet, with the inputs of the sheets Calc works with

# cells written into the workbook itself, as Excel saves it
# a tab's sheet as the file holds it
function Get-RefreshSheetXml([string]$File, [string]$Tab) {
    $names = @([CalcFlow.Xlsx]::Read($File).Sheets | ForEach-Object { $_.Name })
    $zip = [IO.Compression.ZipFile]::OpenRead($File)
    try { $r = New-Object IO.StreamReader ($zip.GetEntry("xl/worksheets/sheet$([Array]::IndexOf($names, $Tab) + 1).xml").Open()); $x = $r.ReadToEnd(); $r.Dispose() }
    finally { $zip.Dispose() }
    return $x
}

function Save-InPlace([string]$Path, [object[]]$Cells) {
    $tmp = $Path + '.tmp'
    Save-Cells $Path $tmp $Cells
    Move-Item -LiteralPath $tmp -Destination $Path -Force
}

# the column index of a heading on a tab
function Get-ColIndex($Book, [string]$Tab, [string]$Heading, [int]$Row) {
    $s = $Book.Sheet($Tab)
    for ($c = 0; $c -lt 300; $c++) { if ($s.Text($Row - 1, $c).Trim() -eq $Heading) { return $c } }
    throw "no heading '$Heading' on $Tab"
}

# the workbook as LibreOffice calculates it ($null: no LibreOffice here)
function Get-Recalculated([string]$File) {
    $so = [CalcFlow.LibreOffice]::Find()
    if (-not $so) { return $null }
    $out = Join-Path $dir ('recalc-' + [Guid]::NewGuid().ToString('N').Substring(0, 6))
    [void][CalcFlow.LibreOffice]::Convert($so, [string[]]@($File), $out, 'xlsx', $out, 180)
    return [CalcFlow.Xlsx]::Read((Join-Path $out ([IO.Path]::GetFileName($File))))
}

# the Start tab's unit check: tab -> "status|missing"
function Get-UnitCheck($Book) {
    $s = $Book.Sheet('Start')
    $top = @(0..80 | Where-Object { $s.Text($_, 0) -eq 'Units' -and $s.Text($_, 1) -eq 'Template tab' })[0]
    $h = @{}
    for ($r = $top + 1; $s.Text($r, 1).Length -gt 0; $r++) { $h[$s.Text($r, 1)] = "$($s.Text($r, 0))|$($s.Text($r, 3))" }
    return $h
}

Test 'the Start tab checks the force units as they are typed: Fix with a count, then OK' {
    Assert-Equal $newExit 0 ($o -join "`n")
    # as written no template is in use: each has its tab in the workbook, hidden, and the Start tab lists none
    $bk = [CalcFlow.Xlsx]::Read($wbPath)
    Assert-Equal (@((Get-UnitCheck $bk).Keys) -join ' | ') '(no template tab yet)'
    Assert-True ($bk.Sheet($weld).Hidden -and $bk.Sheet($plate).Hidden) 'the template tabs are hidden'
    # the connections named on 1 Connections: the next refresh brings their templates' tabs up, and Start lists them
    Save-InPlace $wbPath @(@('1 Connections', 'A3', 'WELD-A'), @('1 Connections', 'B3', $weld), @('1 Connections', 'A4', 'BP-A'), @('1 Connections', 'B4', $plate))
    $up = Invoke-CfCli refresh -Workbook $wbPath -NoWait -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($up -join "`n")
    $bk = [CalcFlow.Xlsx]::Read($wbPath)
    Assert-True (-not $bk.Sheet($weld).Hidden -and -not $bk.Sheet($plate).Hidden) ($up -join "`n")
    $u = Get-UnitCheck $bk
    Assert-Equal "$($u[$weld]) $($u[$plate])" 'Fix|6 Fix|6' 'as written: six forces without a unit on each tab'
    $b = [CalcFlow.TemplateBook]::Open($wbPath)
    $s = $b.Sheet('Start')
    $row = @(0..80 | Where-Object { $c = $s.Get($_, 1); $c -and $c.Value -eq $weld })[0]
    Assert-Match $s.Get($row, 3).Formula "^SUMPRODUCT\(ISNUMBER\(MATCH\('T003 Rect\. Fillet Weld Group'!\`$B\`$2:\`$XFD\`$2,"
    Assert-Match $s.Get($row, 1).Formula "^HYPERLINK\(""#'T003 Rect\. Fillet Weld Group'!A1"""
    $lo = Get-Recalculated $wbPath
    if (-not $lo) { Write-Host '        (no LibreOffice here: the formulas are not calculated)' -ForegroundColor DarkGray; return }
    $u = Get-UnitCheck $lo
    Assert-Equal "$($u[$weld]) $($u[$plate])" 'Fix|6 Fix|6' 'as calculated'
    # five of the weld template's six units typed: one is left to fix
    $part = Join-Path $dir 'part.xlsx'
    $typed = @(@('Fx', 'Fy', 'Fz', 'Mx', 'My') | ForEach-Object { , @($weld, ((Get-Col $bk $weld $_ 5) + '3'), 'kip') })
    Save-Cells $wbPath $part $typed
    $u = Get-UnitCheck (Get-Recalculated $part)
    Assert-Equal "$($u[$weld]) $($u[$plate])" 'Fix|1 Fix|6'
}

# ---- what the engineer fills in, saved in the workbook itself
$b = [CalcFlow.Xlsx]::Read($wbPath)
$cells = New-Object System.Collections.Generic.List[object]
$cells.Add(@('1 Connections', 'A3', 'WELD-A')); $cells.Add(@('1 Connections', 'B3', $weld)); $cells.Add(@('1 Connections', 'C3', 'beam end weld'))
$cells.Add(@('1 Connections', 'A4', 'WELD-B')); $cells.Add(@('1 Connections', 'B4', $weld))
$cells.Add(@('1 Connections', 'A5', 'BP-A')); $cells.Add(@('1 Connections', 'B5', $plate))
foreach ($f in 'Fx', 'Fy', 'Fz') { $cells.Add(@($weld, ((Get-Col $b $weld $f 5) + '3'), 'kip')); $cells.Add(@($plate, ((Get-Col $b $plate $f 5) + '3'), 'kip')) }
foreach ($f in 'Mx', 'My', 'Mz') { $cells.Add(@($weld, ((Get-Col $b $weld $f 5) + '3'), 'kip-in')); $cells.Add(@($plate, ((Get-Col $b $plate $f 5) + '3'), 'kip-ft')) }
$leg = Get-Col $b $weld 'wleg (in.)' 5
$fth = Get-Col $b $weld 'fth' 5
$cells.Add(@($weld, ($fth + '2'), "Template's own value"))
$cells.Add(@($weld, 'A6', 'WELD-A')); $cells.Add(@($weld, ($leg + '6'), 0.25))
$cells.Add(@($weld, 'A7', 'WELD-B')); $cells.Add(@($weld, ($leg + '7'), 0.5))
$cells.Add(@($plate, 'A6', 'BP-A'))
$out = $b.Sheet('Setup Results')
for ($r = 2; $r -lt $out.Rows.Count; $r++) {
    if ($out.Text($r, 0) -eq $plate -and $out.Text($r, 8) -in 'Converged', 'Singular') {
        $cells.Add(@('Setup Results', "B$($r + 1)", 'Y')); $cells.Add(@('Setup Results', "D$($r + 1)", 'health'))
        $cells.Add(@('Setup Results', "E$($r + 1)", $(if ($out.Text($r, 8) -eq 'Converged') { 'TRUE' } else { 'FALSE' })))
    }
}
$cells.Add(@('2 Beam ends', 'H4', 'WELD-A')); $cells.Add(@('2 Beam ends', 'I4', 'WELD-B')); $cells.Add(@('2 Beam ends', 'H3', 'BP-A')); $cells.Add(@('2 Beam ends', 'N4', 'check the weld access'))
$trow = @(2..40 | Where-Object { $b.Sheet('Setup Templates').Text($_, 0) -eq $weld })[0] + 1
$cells.Add(@('Setup Templates', ((Get-Col $b 'Setup Templates' 'Load sets' 2) + $trow), 'LRFD'))
$lrow = @(2..40 | Where-Object { $b.Sheet('3 Load cases').Text($_, 0) -eq '3' })[0] + 1
$cells.Add(@('3 Load cases', "D$lrow", 'N'))
$st = $b.Sheet('Start')
$cells.Add(@('Start', ('B' + (@(0..60 | Where-Object { $st.Text($_, 0) -eq 'DCR limit' })[0] + 1)), 0.9))
$cells.Add(@('Start', ('B' + (@(0..60 | Where-Object { $st.Text($_, 0) -eq 'Anl file' })[0] + 1)), 'frame-demo.anl'))
Save-InPlace $wbPath $cells.ToArray()
Copy-Item -LiteralPath $fixture -Destination (Join-Path $proj 'frame-demo.anl')      # the "Anl file" setting names it
$before = Invoke-CfCli check -Workbook $wbPath
$beforeExit = $LASTEXITCODE

Test 'with the units typed the Start tab says OK; check is quiet about changes when nothing changed' {
    Assert-Equal $beforeExit 0 ($before -join "`n")
    Assert-True (@($before | Where-Object { $_ -like 'check *3 of 3 connection calcs are ready*' }).Count -eq 1) ($before -join "`n")
    Assert-True (@($before | Where-Object { $_ -cmatch '\bRefresh\b' }).Count -eq 0) 'no refresh is asked for'
    $lo = Get-Recalculated $wbPath
    if (-not $lo) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    $u = Get-UnitCheck $lo
    # (a template nothing uses has its tab hidden, and is not listed)
    Assert-Equal "$($u[$weld]) $($u[$plate]) $($u.ContainsKey('T007 I Fillet Weld Group'))" 'OK|0 OK|0 False'
}

# ---- a template is added to the folder; a beam is missing from 2 Beam ends, another is no longer in the model
$rowsXml = '<sheetData><row r="1">' + (@('Beam', 'Node', 'LC', 'Fx (kip)', 'Fy (kip)', 'Fz (kip)', 'Mx (kip-in)', 'My (kip-in)', 'Mz (kip-in)', 'DCR') | ForEach-Object -Begin { $i = 0 } -Process { $c = [CalcFlow.Xlsx]::ColName($i); $i++; "<c r=`"${c}1`" t=`"inlineStr`"><is><t>$_</t></is></c>" }) -join ''
$rowsXml += '<c r="M1" t="inlineStr"><is><t>Capacity (kip)</t></is></c><c r="N1"><v>100</v></c></row>'
for ($r = 2; $r -le 11; $r++) { $rowsXml += "<row r=`"$r`"><c r=`"J$r`"><f>IF(A$r=`"`",`"`",(ABS(D$r)+ABS(E$r)+ABS(F$r))/`$N`$1)</f></c></row>" }
$rowsXml += '</sheetData>'
New-MiniXlsx (Join-Path $tdir 'Beam Shear Batch.xlsx') $rowsXml ''
$b = [CalcFlow.Xlsx]::Read($wbPath)
$mc = $b.Sheet('2 Beam ends')
$r7 = @(2..40 | Where-Object { $mc.Text($_, 0) -eq '7' })[0] + 1
Save-InPlace $wbPath @(@('2 Beam ends', "A$r7", 99), @('2 Beam ends', "H$r7", 'WELD-A'))

Test 'post-process and check say what changed: a template the workbook does not know, a beam without a row' {
    $o = Invoke-CfCli post-process -Workbook $wbPath -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like '*`[note `] the templates folder has a template the workbook does not know: Beam Shear Batch.xlsx' }).Count -eq 1) ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like '*1 beam(s) of the model have no row on 2 Beam ends: 7' }).Count -eq 1) ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like '*Refresh (the menu''s 2, and Run all by itself) brings the workbook up to date and keeps what you have filled in.' }).Count -eq 1) ($o -join "`n")
    $c = Invoke-CfCli check -Workbook $wbPath
    Assert-Equal $LASTEXITCODE 1 'beam 99 is not in the model'
    Assert-True (@($c | Where-Object { $_ -like '*template the workbook does not know: Beam Shear Batch.xlsx' }).Count -eq 1) ($c -join "`n")
}

$ref = Invoke-CfCli refresh -Workbook $wbPath -NoWait -NoOpen
$refExit = $LASTEXITCODE

Test 'refresh: the new template gets its tab, the model its beams, and everything filled in is carried over' {
    Assert-Equal $refExit 0 ($ref -join "`n")
    $kept = @(Get-ChildItem -LiteralPath (Join-Path $proj 'calcflow/backups') -Filter 'CalcFlow (before refresh *).xlsx')
    Assert-Equal $kept.Count 2 'the workbook as it was is kept (and the one from before the tabs came up)'
    Assert-True (@($ref | Where-Object { $_ -like '*new template: T008 Beam-Shear-Batch (Beam Shear Batch.xlsx, sheet Calc)*' }).Count -eq 1) ($ref -join "`n")
    Assert-True (@($ref | Where-Object { $_ -like '*1 beam(s) of the model are new on 2 Beam ends: 7' }).Count -eq 1) ($ref -join "`n")
    # beam 99 is no beam of the model, and its row holds a connection: the row is kept, and said
    Assert-True (@($ref | Where-Object { $_ -like '*beam 99 is not a beam of the model (its number typed over, the model renumbered, or the beam taken out): its row is kept at the end of 2 Beam ends, with WELD-A at end I. Give that to the right beam, then clear the row' }).Count -eq 1) ($ref -join "`n")
    Assert-True (@($ref | Where-Object { $_ -like 'written  *: everything you had filled in is carried over (* note(s) above)' }).Count -eq 1) ($ref -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wbPath, 300)
    $tabs = @($b.Sheets | ForEach-Object { $_.Name })
    Assert-True ($tabs -contains 'T008 Beam-Shear-Batch') 'the new tab'
    $t = @($b.TableRows('tblConfigTemplates'))
    $nt = @($t | Where-Object { $_['Template'] -eq 'T008 Beam-Shear-Batch' })[0]
    Assert-Equal "$($nt['Load table at'])|$($nt['Max rows'])|$($nt['Force unit'])" 'A2|10|kip'
    Assert-Equal @($t | Where-Object { $_['Template'] -eq $weld })[0]['Load sets'] 'LRFD' 'a Templates setting'
    # (1 Connections is written in the order of the names, each row whole)
    Assert-Equal (@($b.TableRows('tblConnectionLib') | ForEach-Object { "$($_['Connection'])=$($_['Template'])" }) -join ' ') "BP-A=$plate WELD-A=$weld WELD-B=$weld"
    Assert-Equal @($b.TableRows('tblConnectionLib') | Where-Object { $_['Connection'] -eq 'WELD-A' })[0]['Description'] 'beam end weld'
    # the weld tab: its marks, their values, the units and the Source that were typed
    $s = $b.Sheet($weld)
    $lc = (Get-ColIndex $b $weld 'wleg (in.)' 5); $fc = (Get-ColIndex $b $weld 'fth' 5); $mz = (Get-ColIndex $b $weld 'Mz' 5)
    Assert-Equal "$($s.Text(5, 0)) $($s.Text(5, $lc)) | $($s.Text(6, 0)) $($s.Text(6, $lc))" 'WELD-A 0.25 | WELD-B 0.5'
    Assert-Equal "$($s.Text(1, $fc))|$($s.Text(2, $mz))|$($s.Text(1, $mz))" "Template's own value|kip-in|Mz"
    Assert-Equal ([CalcFlow.TemplateBook]::Open($wbPath).Sheet($weld).Get(5, $lc).Type) '' 'a typed number is a number again, not text'
    # 2 Beam ends: the connections and the comment; beam 7 back, and the row of 99 last, with its connection and no joint
    $mc = @($b.TableRows('tblModelConfig'))
    Assert-Equal (@($mc | ForEach-Object { $_['Beam ID'] }) -join ' ') '1 2 3 4 5 6 7 99'
    $ghost = @($mc | Where-Object { $_['Beam ID'] -eq '99' })[0]
    Assert-Equal "$($ghost['Connection I'])|$($ghost['Node I'])|$($ghost['Section'])" 'WELD-A||' 'nothing of the model on a row that is no beam of it'
    Assert-True (@([CalcFlow.ProjectBook]::Sheets($null, $null) | Where-Object { $_.Name -eq '2 Beam ends' })[0].CondFormats.Count -ge 1) 'the tab has its rules'
    $b2 = @($mc | Where-Object { $_['Beam ID'] -eq '2' })[0]
    Assert-Equal "$($b2['Connection I']) $($b2['Connection J']) $($b2['Comment'])|$(@($mc | Where-Object { $_['Beam ID'] -eq '1' })[0]['Connection I'])" 'WELD-A WELD-B check the weld access|BP-A'
    # Outputs, 3 Load cases, the settings
    $health = @($b.TableRows('tblConfigOutputs') | Where-Object { $_['Template'] -eq $plate -and $_['Kind'] -eq 'health' -and $_['Use'] -eq 'Y' })
    Assert-Equal (@($health | ForEach-Object { "$(($_['Result'] -split ' ')[0])=$($_['Expect'])" } | Sort-Object) -join ' ') 'Converged=TRUE Singular=FALSE'
    Assert-Equal @($b.TableRows('tblConfigCases') | Where-Object { $_['LC'] -eq '3' })[0]['Use'] 'N'
    $set = [CalcFlow.EngineerWorkbook]::Settings($wbPath)
    Assert-Equal "$($set['DCR limit'])|$($set['Anl file'])|$($set['Templates folder'])" "0.9|frame-demo.anl|$tdir"
    Assert-True (Test-Path -LiteralPath (Join-Path $proj 'CalcFlow.cmd')) 'the launcher'
    Assert-Match ([IO.File]::ReadAllText((Join-Path $proj 'CalcFlow.cmd'))) 'CalcFlow\.ps1" menu -Workbook "%~dp0CalcFlow\.xlsx"'
}

Test 'the row that is no beam of the model stops check until it is cleared; a row with nothing typed is then dropped by the next refresh' {
    $c = Invoke-CfCli check -Workbook $wbPath
    Assert-Equal $LASTEXITCODE 1 ($c -join "`n")
    Assert-True (@($c | Where-Object { $_ -like '`[fix  `] 2 Beam ends: beam 99 is not in the model (renumbered or removed?), but has connection WELD-A at end I' }).Count -eq 1) ($c -join "`n")
    # the rule that shows such a row red: a beam number with no joint beside it
    $x = Get-RefreshSheetXml $wbPath '2 Beam ends'
    Assert-Match $x '<conditionalFormatting sqref="A3:A2000"><cfRule type="expression"[^>]*><formula>AND\(\$A3&lt;&gt;&quot;&quot;,\$C3=&quot;&quot;\)</formula>'
    # the engineer clears it (the connection was a slip)
    $b = [CalcFlow.Xlsx]::Read($wbPath)
    $mc = $b.Sheet('2 Beam ends')
    $rg = @(2..40 | Where-Object { $mc.Text($_, 0) -eq '99' })[0] + 1
    Save-InPlace $wbPath @(@('2 Beam ends', "A$rg", ''), @('2 Beam ends', "H$rg", ''))
}

Test 'after the refresh check finds the same three calcs ready, and asks for no refresh' {
    $c = Invoke-CfCli check -Workbook $wbPath
    Assert-Equal $LASTEXITCODE 0 ($c -join "`n")
    Assert-True (@($c | Where-Object { $_ -like 'check *3 of 3 connection calcs are ready: 0 error(s)*' }).Count -eq 1) ($c -join "`n")
    Assert-True (@($c | Where-Object { $_ -cmatch '\bRefresh\b' }).Count -eq 0) ($c -join "`n")
}

Test 'a schedule column the template no longer has is kept at the end with its values, and said' {
    $b = [CalcFlow.Xlsx]::Read($wbPath, 300)
    $p4 = Join-Path $dir 'proj4'
    New-Item -ItemType Directory -Force -Path $p4 | Out-Null
    $w4 = Join-Path $p4 'CalcFlow.xlsx'
    Save-Cells $wbPath $w4 @(, @($weld, ((Get-Col $b $weld 'wleg (in.)' 5) + '5'), 'weld leg'))
    Copy-Item -LiteralPath (Join-Path $proj 'calcflow') -Destination $p4 -Recurse
    $o = Invoke-CfCli refresh -Workbook $w4 -NoWait -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like "*tab ${weld}: column 'weld leg' is no longer an input of the template*" }).Count -eq 1) ($o -join "`n")
    $n = [CalcFlow.Xlsx]::Read($w4, 300)
    $s = $n.Sheet($weld)
    $old = (Get-ColIndex $n $weld 'weld leg' 5); $new = (Get-ColIndex $n $weld 'wleg (in.)' 5)
    Assert-Equal "$($s.Text(5, $old)) $($s.Text(6, $old))|$($s.Text(5, $new))$($s.Text(6, $new))" '0.25 0.5|'
    # a workbook that Excel has open is not touched
    $fs = [IO.File]::Open($w4, 'Open', 'ReadWrite', 'None')
    try {
        $o = Invoke-CfCli refresh -Workbook $w4 -NoWait -NoOpen
        Assert-Equal $LASTEXITCODE 2 ($o -join "`n")
        Assert-True (@($o | Where-Object { $_ -like '*is open in Excel: save and close it, then refresh.*' }).Count -eq 1) ($o -join "`n")
    }
    finally { $fs.Dispose() }
}

# ---- a template whose inputs and results the engineer gives: a block typed as one table
$t5 = Join-Path $dir 'templates5'
New-Item -ItemType Directory -Force -Path $t5 | Out-Null
$txt = { param($ref, $text) "<c r=`"$ref`" t=`"inlineStr`"><is><t>$text</t></is></c>" }
$x = '<sheetData>'
$x += '<row r="1">' + (& $txt 'A1' 'Plate width (in)') + '<c r="B1"><v>12</v></c>' + (& $txt 'D1' 'N anchors') + '<c r="E1"><f>COUNT(A5:A10)</f></c></row>'
$x += '<row r="2">' + (& $txt 'A2' 'Plate depth (in)') + '<c r="B2"><v>12</v></c>' + (& $txt 'D2' 'Depth seen') + '<c r="E2"><f>IF(B2="","none",B2)</f></c></row>'
$x += '<row r="3">' + (& $txt 'D3' 'Anchor DCR') + '<c r="E3"><f>(SUM(A5:B10)+ABS(B12))/(B1*100)</f></c></row>'
$x += '<row r="4">' + (& $txt 'A4' 'x (in)') + (& $txt 'B4' 'y (in)') + '</row>'
foreach ($r in 5..9) { $x += "<row r=`"$r`"><c r=`"A$r`"><v>$r</v></c><c r=`"B$r`"><v>1</v></c></row>" }
$x += '<row r="12">' + (& $txt 'A12' 'Fx (kip)') + '<c r="B12"><v>5</v></c></row>'
$x += '</sheetData>'
New-MiniXlsx (Join-Path $t5 'Anchor Plate.xlsx') $x ''
$p5 = Join-Path $dir 'proj5'
[void](Invoke-CfCli new -Out $p5 -Anl $fixture -Templates $t5)
$w5 = Join-Path $p5 'CalcFlow.xlsx'
$ap = 'T001 Anchor-Plate'

Test "a template's Input cells and Result cells given by hand become its columns at a refresh; a block is one table column" {
    $b = [CalcFlow.Xlsx]::Read($w5)
    $s = $b.Sheet($ap)
    Assert-Equal (@(1..6 | ForEach-Object { $s.Text(4, $_) } | Where-Object { $_ }) -join '|') 'Plate width (in)|Plate depth (in)|Fx (kip)' 'what harvest finds: the anchor block is not an input to it'
    $ic = Get-Col $b 'Setup Templates' 'Input cells' 2; $rc = Get-Col $b 'Setup Templates' 'Result cells' 2
    Save-InPlace $w5 @(@('Setup Templates', ($ic + '3'), 'B1, B2, B12, Anchors = table A5:B10'), @('Setup Templates', ($rc + '3'), 'E1, E2, E3'))
    $c = Invoke-CfCli check -Workbook $w5
    Assert-True (@($c | Where-Object { $_ -like "*template ${ap}: its 'Input cells' are not the columns of its tab yet*" }).Count -eq 1) ($c -join "`n")
    $o = Invoke-CfCli refresh -Workbook $w5 -NoWait -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($w5)
    $s = $b.Sheet($ap)
    Assert-Equal (@(1..6 | ForEach-Object { $s.Text(4, $_) } | Where-Object { $_ }) -join '|') 'Plate width (in)|Plate depth (in)|Fx (kip)|Anchors'
    Assert-Equal "$($s.Text(3, 4))|$($s.Text(1, 3))|$($s.Text(2, 3))" '5, 1; 6, 1; 7, 1; 8, 1; 9, 1|Fx|kip' "the block as the template holds it; the force column with the unit of its label"
    $cell = @($b.TableRows('tblTemplateCells') | Where-Object { $_['Column'] -eq 'Anchors' })[0]
    Assert-Equal "$($cell['Cell'])|$($cell['Kind'])" 'A5:B10|table'
    $outs = @($b.TableRows('tblConfigOutputs') | Where-Object { $_['Template'] -eq $ap })
    Assert-Equal (@($outs | ForEach-Object { "$($_['Result']):$($_['Kind']):$($_['Use']):$($_['Cell'])" }) -join ' ') 'Anchor DCR:dcr:Y:E3 N anchors:value:Y:E1 Depth seen:value:Y:E2'
}

Test 'a table typed in one cell fills its block per connection and empties the rest; (blank) empties a cell' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    $b = [CalcFlow.Xlsx]::Read($w5)
    $an = Get-Col $b $ap 'Anchors' 5; $wd = Get-Col $b $ap 'Plate width (in)' 5; $dp = Get-Col $b $ap 'Plate depth (in)' 5
    Save-InPlace $w5 @(
        @('1 Connections', 'A3', 'AP-1'), @('1 Connections', 'B3', $ap), @('1 Connections', 'A4', 'AP-2'), @('1 Connections', 'B4', $ap),
        @($ap, 'A6', 'AP-1'), @($ap, ($an + '6'), '2, 2; 2, 10; 10, 2; 10, 10'),
        @($ap, 'A7', 'AP-2'), @($ap, ($an + '7'), "3, 3`n3, 9"), @($ap, ($wd + '7'), 14), @($ap, ($dp + '7'), '(blank)'),
        @('2 Beam ends', 'H4', 'AP-1'), @('2 Beam ends', 'I4', 'AP-2')
    )
    $o = Invoke-CfCli calcs -Workbook $w5 -Engine libreoffice
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like 'run      2 calc steps: 2 OK, 0 invalid, 0 failed*' }).Count -eq 1) ($o -join "`n")
    $work = Join-Path $p5 'calcflow'
    $a = @([CalcFlow.Csv]::ReadTable((Join-Path $work 'data/results/J2-M2A__s1.csv')))
    $c = @([CalcFlow.Csv]::ReadTable((Join-Path $work 'data/results/J3-M2B__s1.csv')))
    Assert-Equal "$($a[0]['N anchors']) $($a[0]['Depth seen'])|$($c[0]['N anchors']) $($c[0]['Depth seen'])" '4 12|2 none' 'four anchors and the plate as it is; two anchors, the rest of the block and the depth emptied'
    # the DCR follows the coordinates typed: (sum of the block + |Fx|) / (width x 100)
    $dem = @([CalcFlow.Csv]::ReadTable((Join-Path $work 'plan/demands.csv')) | Where-Object { $_['Calc'] -eq 'J3-M2B' })
    foreach ($r in $c) {
        $d = @($dem | Where-Object { $_['Row'] -eq $r['Row'] })[0]
        Assert-Near ([double]$r['Anchor DCR']) ((18 + [Math]::Abs([double]$d['Fx (kip)'])) / 1400) 1e-9 "row $($r['Row'])"
    }
    # a table too long for its block, or a row of another width, is said by check
    $bad = Join-Path $p5 'CalcFlow-bad.xlsx'
    Save-Cells $w5 $bad @(@($ap, ($an + '6'), '1,1; 2,2; 3,3; 4,4; 5,5; 6,6; 7,7'), @($ap, ($an + '7'), '3, 3, 3'))
    $o = Invoke-CfCli check -Workbook $bad
    Assert-Equal $LASTEXITCODE 1
    Assert-True (@($o | Where-Object { $_ -like "*row 6, column 'Anchors': its table has 7 rows; the template's block A5:B10 holds 6*" }).Count -eq 1) ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like "*row 7, column 'Anchors': a row of its table holds 3 value(s) (3, 3, 3); the template's block A5:B10 is 2 wide*" }).Count -eq 1) ($o -join "`n")
}

Test "'also' adds the given cells to the ones found; the block's label guards each of its cells" {
    $p6 = Join-Path $dir 'proj6'
    [void](Invoke-CfCli new -Out $p6 -Anl $fixture -Templates $t5)
    $w6 = Join-Path $p6 'CalcFlow.xlsx'
    $b = [CalcFlow.Xlsx]::Read($w6)
    Save-InPlace $w6 @(, @('Setup Templates', ((Get-Col $b 'Setup Templates' 'Input cells' 2) + '3'), 'also Anchors = table A5:B10'))
    $o = Invoke-CfCli refresh -Workbook $w6 -NoWait -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($w6)
    $s = $b.Sheet($ap)
    Assert-Equal (@(1..6 | ForEach-Object { $s.Text(4, $_) } | Where-Object { $_ }) -join '|') 'Plate width (in)|Plate depth (in)|Fx (kip)|Anchors' 'the three found, then the block'
    $an = Get-Col $b $ap 'Anchors' 5
    $outs = $b.Sheet('Setup Results'); $orow = 3; while ($outs.Text($orow - 1, 0)) { $orow++ }
    Save-InPlace $w6 @(@('1 Connections', 'A3', 'AP-1'), @('1 Connections', 'B3', $ap), @($ap, 'A6', 'AP-1'), @($ap, ($an + '6'), '-2, 2; 2, 10'), @('2 Beam ends', 'H4', 'AP-1'),
        @('Setup Results', "A$orow", $ap), @('Setup Results', "B$orow", 'Y'), @('Setup Results', "C$orow", 'DCR'), @('Setup Results', "D$orow", 'dcr'), @('Setup Results', "G$orow", 'Anchor DCR'), @('Setup Results', "H$orow", 'Calc'), @('Setup Results', "I$orow", 'E3'))
    $c = Invoke-CfCli check -Workbook $w6
    Assert-Equal $LASTEXITCODE 0 ($c -join "`n")
    Assert-True (@($c | Where-Object { $_ -like '*NO_GUARD: input*' }).Count -eq 0) ($c -join "`n")
    $in = @([CalcFlow.Csv]::ReadTable((Join-Path $p6 'calcflow/generated/library/text/inputs.csv')) | Where-Object { $_['Cell'] -in 'A5', 'B10' })
    Assert-Equal (@($in | ForEach-Object { "$($_['GuardCell'])=$($_['GuardText'])" } | Sort-Object -Unique) -join ';') 'A4=x (in)'
    $tb = [CalcFlow.TemplateBook]::Open($w6)
    Assert-Equal ($tb.Sheet($ap).Get(5, (Get-ColIndex $b $ap 'Anchors' 5)).Value) '-2, 2; 2, 10' 'a table that starts with a minus sign is kept as text'
}

Test 'the cells an engineer gives: a list of cells, ranges and named tables on any sheet' {
    $why = ''
    $p = [CalcFlow.ProjectBook]::ParseCells("B4, B6:B7; 'Bolt group'!C3, Anchors = table Sheet2!`$B`$5:`$C`$12", 'Calc', [ref]$why)
    Assert-Equal (@($p | ForEach-Object { $_ -join '/' }) -join ' ') 'Calc/B4// Calc/B6// Calc/B7// Bolt group/C3// Sheet2/B5:C12/table/Anchors'
    Assert-Equal $null ([CalcFlow.ProjectBook]::ParseCells('B4, weld leg', 'Calc', [ref]$why))
    Assert-Match $why "'weld leg' is not a cell or a range"
}

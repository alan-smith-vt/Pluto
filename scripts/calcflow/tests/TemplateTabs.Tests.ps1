# TemplateTabs.Tests.ps1 -- which template tabs a workbook shows. A project's workbook (one tied to a model) shows the
# tabs of the templates in use: a template with a mark chosen at a beam end on 2 Beam ends, or with a mark on
# 1 Connections that has no row on its tab yet. The other templates' tabs are in the workbook, hidden, each with its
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
# the template tabs a workbook holds hidden, in its order; and its other hidden tabs
function Get-Hidden([string]$File) { return (@([CalcFlow.Xlsx]::Read($File).Sheets | Where-Object { $_.Hidden -and $_.Name -like 'T0*' } | ForEach-Object { $_.Name }) -join ' | ') }
function Get-HiddenOther([string]$File) { return (@([CalcFlow.Xlsx]::Read($File).Sheets | Where-Object { $_.Hidden -and $_.Name -notlike 'T0*' } | ForEach-Object { $_.Name }) -join ' | ') }
# a tab's sheet as the file holds it
function Get-SheetXml([string]$File, [string]$Tab) {
    $names = @([CalcFlow.Xlsx]::Read($File).Sheets | ForEach-Object { $_.Name })
    $zip = [IO.Compression.ZipFile]::OpenRead($File)
    try { $r = New-Object IO.StreamReader ($zip.GetEntry("xl/worksheets/sheet$([Array]::IndexOf($names, $Tab) + 1).xml").Open()); $x = $r.ReadToEnd(); $r.Dispose() }
    finally { $zip.Dispose() }
    return $x
}
# the colour of a tab ('' none)
function Get-TabColour([string]$File, [string]$Tab) { return [regex]::Match((Get-SheetXml $File $Tab), '<tabColor rgb="([0-9A-F]+)"').Groups[1].Value }
# the columns and rows of a tab that are folded behind a +, by number; an h after one that is closed (not shown)
function Get-Folds([string]$File, [string]$Tab) {
    $x = Get-SheetXml $File $Tab
    $one = { param($m) $h = ''; if ($m.Value -like '*hidden="1"*') { $h = 'h' }; $m.Groups[1].Value + $h }
    $cols = @([regex]::Matches($x, '<col min="(\d+)"[^>]*>') | Where-Object { $_.Value -like '*outlineLevel="1"*' } | ForEach-Object { & $one $_ })
    $rows = @([regex]::Matches($x, '<row r="(\d+)"[^>]*>') | Where-Object { $_.Value -like '*outlineLevel="1"*' } | ForEach-Object { & $one $_ })
    return ('cols ' + ($cols -join ',') + ' rows ' + ($rows -join ',')).Trim()
}

Test 'a new project''s workbook holds its template tabs hidden, none being in use yet; every other tab is shown, and the workbook opens on Start' {
    $o = Invoke-CfCli new -Out $proj -Anl $anl -Templates $lib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Hidden $wb) "$clip | $lug | $seat | $shelf | $shelf ends" ($o -join "`n")
    Assert-Equal (& $said $o 'tabs     0 template tab(s) shown, 4 in the workbook and hidden: no beam end calls their connections*Unhide*') 1 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wb)
    Assert-Equal $b.Sheets[0].Name 'Start'
    foreach ($t in 'Start', '2 Beam ends', '1 Connections', 'Setup Templates', 'Setup Results', '3 Load cases') { Assert-True (-not $b.Sheet($t).Hidden) "$t is shown" }
    # a hidden tab is a full tab: its columns are there
    Assert-Equal "$($b.Sheet($lug).Text(4, 0))|$($b.Sheet($lug).Text(4, 1))" 'Connection|Capacity (kip)'
    # in the file: the sheet is marked hidden where Excel reads it, and the first sheet is the one selected
    $zip = [IO.Compression.ZipFile]::OpenRead($wb)
    try {
        $r = New-Object IO.StreamReader ($zip.GetEntry('xl/workbook.xml').Open()); $x = $r.ReadToEnd(); $r.Dispose()
    }
    finally { $zip.Dispose() }
    Assert-Equal ([regex]::Matches($x, 'state="hidden"').Count) 7 'the five template tabs, and the tool''s own two'
    Assert-True ($x -like '*activeTab="0"*') $x
}

Test 'the tabs are in the order a job is worked, coloured and shown by what they are for: yours, set-up, the tool''s own' {
    $b = [CalcFlow.Xlsx]::Read($wb)
    Assert-Equal (@($b.Sheets | ForEach-Object { $_.Name }) -join ' | ') "Start | 1 Connections | 2 Beam ends | 3 Load cases | Setup Templates | Setup Results | Setup Sign maps | $clip | $lug | $seat | $shelf | $shelf ends | Help | Template Sheets | Template Cells"
    # the tool's own tabs are always hidden; a workbook made new is set up in itself, so its set-up tabs are shown
    Assert-Equal (Get-HiddenOther $wb) 'Template Sheets | Template Cells'
    Assert-Equal ([CalcFlow.EngineerWorkbook]::Settings($wb)['Set-up tabs']) 'Shown'
    Assert-Equal "$(Get-TabColour $wb '1 Connections')|$(Get-TabColour $wb '2 Beam ends')|$(Get-TabColour $wb '3 Load cases')|$(Get-TabColour $wb $lug)|$(Get-TabColour $wb "$shelf ends")" 'FFD9A400|FFD9A400|FFD9A400|FFD9A400|FFD9A400' 'yours'
    Assert-Equal "$(Get-TabColour $wb 'Setup Templates')|$(Get-TabColour $wb 'Setup Results')|$(Get-TabColour $wb 'Setup Sign maps')|$(Get-TabColour $wb 'Start')|$(Get-TabColour $wb 'Template Cells')" 'FF1F6F78|FF1F6F78|FF1F6F78||' 'set-up is teal; the others have none'
    # Set-up tabs = Hidden on Start, as in a project made from a master: the next refresh hides them; Shown brings them back
    $st = $b.Sheet('Start')
    $row = @(0..60 | Where-Object { $st.Text($_, 0) -eq 'Set-up tabs' })[0] + 1
    Set-Cells $wb @(, @('Start', "B$row", 'Hidden'))
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-HiddenOther $wb) 'Setup Templates | Setup Results | Setup Sign maps | Template Sheets | Template Cells' ($o -join "`n")
    Assert-Equal ([CalcFlow.EngineerWorkbook]::Settings($wb)['Set-up tabs']) 'Hidden' 'the setting is kept'
    # ... and on a template's tab the set-up rows (Source, Unit, Template value) and the table's own columns are folded shut
    Assert-Equal (Get-Folds $wb $shelf) 'cols 3h,4h,5h,6h,7h rows 2h,3h,4h'
    Assert-Equal (Get-Folds $wb $lug) 'cols  rows 2h,3h,4h'
    Assert-True ((Get-SheetXml $wb $shelf) -like '*<row r="5"*collapsed="1"*') 'the row under the closed rows carries the +'
    # (a hidden set-up tab is read all the same)
    Assert-Equal @([CalcFlow.Xlsx]::Read($wb).TableRows('tblConfigTemplates')).Count 4
    # (the Start tab has one step fewer while the set-up tabs are hidden, so the setting's row is looked up again)
    $st = [CalcFlow.Xlsx]::Read($wb).Sheet('Start')
    $row = @(0..60 | Where-Object { $st.Text($_, 0) -eq 'Set-up tabs' })[0] + 1
    Set-Cells $wb @(, @('Start', "B$row", 'Shown'))
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-HiddenOther $wb) 'Template Sheets | Template Cells' ($o -join "`n")
    # where the template is set up in the workbook itself, the same groups are there, open
    Assert-Equal (Get-Folds $wb $shelf) 'cols 3,4,5,6,7 rows 2,3,4'
}

Test 'the columns a job rarely needs sit together behind a +, closed: on 2 Beam ends, Setup Templates and Setup Results; what is typed under them is read as before' {
    $b = [CalcFlow.Xlsx]::Read($wb)
    Assert-Equal (@(0..13 | ForEach-Object { $b.Sheet('2 Beam ends').Text(1, $_) }) -join ' | ') 'Beam ID | Section | Node I | Node J | Shape | Frames into I | Frames into J | Connection I | Connection J | Connection I (2) | Connection J (2) | Connection I (3) | Connection J (3) | Comment'
    # (two groups: the model's columns, and the second and third connection of a beam end, closed while none is used)
    Assert-Equal (Get-Folds $wb '2 Beam ends') 'cols 5h,6h,7h,10h,11h,12h,13h rows'
    Assert-True ((Get-SheetXml $wb '2 Beam ends') -like '*<col min="8"*collapsed="1"*') 'the column after the closed ones carries the +'
    Assert-Equal (@(0..21 | ForEach-Object { $b.Sheet('Setup Templates').Text(1, $_) }) -join ' | ') 'Template | Short name | Loads | Load sets | Sign map | Forces | Makes a model | Model macro | Force unit | Moment unit | Load table at | Load table columns | Max rows | Input cells | Left out cells | Result cells | Notes | ID | File | Sheet | Sha256 | Beam ends tab'
    Assert-Equal (Get-Folds $wb 'Setup Templates') 'cols 11h,12h,13h,14h,15h,16h,18h,19h,20h,21h,22h rows'
    Assert-Equal (Get-Folds $wb 'Setup Results') 'cols 8h,9h,10h,11h,12h rows'
    # a folded column is a column like any other: its values are read
    $t = @($b.TableRows('tblConfigTemplates') | Where-Object { $_['Template'] -eq $shelf })[0]
    Assert-Equal "$($t['ID'])|$($t['File'])|$($t['Sheet'])|$($t['Load table at'])|$($t['Beam ends tab'])" "T004|Shelf Batch.xlsx|Rows|A7|$shelf ends"
    Assert-True (@($b.TableRows('tblModelConfig') | Where-Object { $_['Node I'] -and $_['Frames into I'] }).Count -gt 0) 'the nodes and the framed-into guesses are there'
}

Test 'the framed-into columns of 2 Beam ends open by themselves where a template reads the framed-into member' {
    $b = [CalcFlow.Xlsx]::Read($wb)
    $cap = Get-Col $b $lug 'Capacity (kip)' 5
    Set-Cells $wb @(, @($lug, "${cap}2", 'Framed-into section'))
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Folds $wb '2 Beam ends') 'cols 5,6,7,10h,11h,12h,13h rows' ($o -join "`n")
    Set-Cells $wb @(, @($lug, "${cap}2", 'Typed here'))
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Folds $wb '2 Beam ends') 'cols 5h,6h,7h,10h,11h,12h,13h rows' ($o -join "`n")
}

Test 'each tab opens with one line of help; what it said at length is on the Help tab, a row a tab, and how a connection is named under 1 Connections' {
    $b = [CalcFlow.Xlsx]::Read($wb)
    Assert-Equal $b.Sheet('2 Beam ends').Text(0, 0) 'Choose a connection at each beam end that needs a calc (Connection I, Connection J). Blank = no calc there. More than one at an end: the columns behind the +.'
    Assert-Equal $b.Sheet($lug).Text(0, 0) 'One row per connection that uses this template. A blank cell keeps the template''s own value.'
    Assert-Match $b.Sheet($shelf).Text(0, 0) '^One row per connection that uses this template\. The tool writes a row of the template''s table for each beam end'
    Assert-Match $b.Sheet("$shelf ends").Text(0, 0) '^One row per beam end that calls a connection of this template'
    foreach ($t in '2 Beam ends', '1 Connections', '3 Load cases', 'Setup Templates', 'Setup Results', 'Setup Sign maps', $lug, $shelf, "$shelf ends") { Assert-True ($b.Sheet($t).Text(0, 0).Length -le 200) "$t opens with one line" }
    $help = @{}; foreach ($r in $b.TableRows('tblHelp')) { $help[$r['Tab']] = $r }
    Assert-Equal (@($b.TableRows('tblHelp') | ForEach-Object { $_['Tab'] }) -join ' | ') "1 Connections | Naming a connection | 2 Beam ends | 3 Load cases | Setup Templates | Setup Results | Setup Sign maps | $clip | $lug | $seat | $shelf | $shelf ends"
    Assert-Equal $help['2 Beam ends']['In short'] $b.Sheet('2 Beam ends').Text(0, 0)
    Assert-Match $help['2 Beam ends']['In full'] '^One row per beam of the model\. Choose the connection at each end'
    Assert-Match $help[$shelf]['In full'] '^This template is a table of load rows: a connection is ONE copy of it'
    Assert-Match $help['Setup Templates']['In full'] 'Loads: Envelope'
    Assert-True (-not $b.Sheet('Help').Hidden) 'the Help tab is shown'
}

Test 'a connection typed on 1 Connections brings its template''s tab up at the next refresh, for its row; the others stay hidden' {
    Set-Cells $wb @(@('1 Connections', 'A3', 'LG-1'), @('1 Connections', 'B3', $lug))
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Hidden $wb) "$clip | $seat | $shelf | $shelf ends" ($o -join "`n")
    Assert-Equal (& $said $o 'tabs     1 template tab(s) shown, 3 in the workbook and hidden*') 1 ($o -join "`n")
}

Test 'once the connection has its row and no beam end calls it, the next refresh hides the tab again and keeps the row' {
    Set-Cells $wb @(@($lug, 'A6', 'LG-1'), @($lug, 'B6', 45))
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Hidden $wb) "$clip | $lug | $seat | $shelf | $shelf ends" ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wb)
    Assert-Equal "$($b.Sheet($lug).Text(5, 0))|$($b.Sheet($lug).Text(5, 1))|$($b.Sheet('1 Connections').Text(2, 0))" 'LG-1|45|LG-1' 'what was typed is on the hidden tab'
}

Test 'a connection chosen at a beam end shows its template''s tab, and the tab of beam ends with it; the last beam end cleared, the next refresh hides both and keeps what was typed' {
    Set-Cells $wb @(@('1 Connections', 'A4', 'SB-1'), @('1 Connections', 'B4', $shelf), @($shelf, 'A6', 'SB-1'), @($shelf, ((Get-Col ([CalcFlow.Xlsx]::Read($wb)) $shelf 'Grade' 5) + '6'), 'G2'),
        @('2 Beam ends', 'H3', 'LG-1'), @('2 Beam ends', 'I4', 'SB-1'))
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Hidden $wb) "$clip | $seat" ($o -join "`n")
    Assert-Equal (& $said $o 'tabs     2 template tab(s) shown, 2 in the workbook and hidden*') 1 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wb)
    Assert-Equal (@($b.TableRows('tblEnds1') | ForEach-Object { "$($_['Beam'])$($_['End'])=$($_['Connection'])" }) -join ' ') '2J=SB-1'
    # what is typed per beam end, then the beam ends cleared
    Set-Cells $wb @(@("$shelf ends", ((Get-Col $b "$shelf ends" 'Braced?' 2) + '3'), 'Yes'), @('2 Beam ends', 'H3', ''), @('2 Beam ends', 'I4', ''))
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Hidden $wb) "$clip | $lug | $seat | $shelf | $shelf ends" ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wb)
    Assert-Equal "$($b.Sheet($lug).Text(5, 1))|$($b.Sheet($shelf).Text(5, 0))|$($b.Sheet($shelf).Text(5, [Array]::IndexOf(@(0..9 | ForEach-Object { $b.Sheet($shelf).Text(4, $_) }), 'Grade')))" '45|SB-1|G2' 'the connections'' rows are kept on the hidden tabs'
}

Test 'a workbook with no model shows every template tab and its set-up tabs, and holds the model''s two tabs hidden: a master, and its refresh with connections in it' {
    $central = Join-Path $dir 'central'
    $o = Invoke-CfCli master -Out $central -Templates $lib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $m = Join-Path $central 'CalcFlow.xlsx'
    Assert-Equal (Get-Hidden $m) '' ($o -join "`n")
    Assert-Equal (Get-HiddenOther $m) '2 Beam ends | 3 Load cases | Template Cells' 'nothing to fill on them without a model'
    Assert-Equal (& $said $o 'tabs     *') 0 ($o -join "`n")
    Set-Cells $m @(@('1 Connections', 'A3', 'LG-1'), @('1 Connections', 'B3', $lug), @($lug, 'A6', 'LG-1'), @($lug, 'B6', 45))
    $o = Invoke-CfCli refresh -Workbook $m -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Hidden $m) '' ($o -join "`n")
    Assert-Equal (Get-HiddenOther $m) '2 Beam ends | 3 Load cases | Template Cells' ($o -join "`n")
    Assert-Equal (& $said $o 'tabs     *') 0 ($o -join "`n")
}

Test 'Run all, while no beam end has a connection, says how many template tabs are hidden and what brings one up' {
    # (Run all starts from the .anl named on Start)
    Copy-Item -LiteralPath $anl -Destination (Join-Path $proj 'frame-demo.anl')
    $st = [CalcFlow.Xlsx]::Read($wb).Sheet('Start')
    $row = @(0..60 | Where-Object { $st.Text($_, 0) -eq 'Anl file' })[0] + 1
    Set-Cells $wb @(, @('Start', "B$row", 'frame-demo.anl'))
    $o = Invoke-CfCli all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'all      waits for you: no beam end has a connection yet.') 1 ($o -join "`n")
    Assert-Equal (& $said $o '         Its template tabs: 0 template tab(s) shown, 4 in the workbook and hidden*') 1 ($o -join "`n")
    Assert-Equal (& $said $o '         A tab comes up at the next Run all once one of its connections is chosen at a beam end*') 1 ($o -join "`n")
}

Test 'Run all brings a tab up by itself once its connection is chosen at a beam end, and runs on to the summary' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    Set-Cells $wb @(, @('2 Beam ends', 'H3', 'LG-1'))
    $o = Invoke-CfCli all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o "*tab $lug is hidden, and connection LG-1 is chosen at a beam end") 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      the workbook: Refresh (1 thing(s) changed since it was set up)') 1 ($o -join "`n")
    Assert-Equal (Get-Hidden $wb) "$clip | $seat | $shelf | $shelf ends" ($o -join "`n")
    Assert-Equal (& $said $o 'all      done:*') 1 ($o -join "`n")
    # the next run has nothing to bring up
    $o = Invoke-CfCli all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'all      the workbook: it holds the model and the templates as they are') 1 ($o -join "`n")
}

Test 'a tab that is shown and no longer in use starts no refresh: Run all leaves it as it is, and the next refresh hides it' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    # a second mark at a beam end: its tab and its tab of beam ends come up, and the run waits once for the beam end's row
    Set-Cells $wb @(, @('2 Beam ends', 'I4', 'SB-1'))
    $o = Invoke-CfCli all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o "*tab $shelf is hidden, and connection SB-1 is chosen at a beam end") 1 ($o -join "`n")
    Assert-Equal (& $said $o "all      waits for you: tab '$shelf ends' now lists 1 beam end(s) with nothing typed yet in Braced?.") 1 ($o -join "`n")
    Assert-Equal (Get-Hidden $wb) "$clip | $seat" ($o -join "`n")
    # that beam end cleared: the tab is shown and nothing uses it
    Set-Cells $wb @(, @('2 Beam ends', 'I4', ''))
    $o = Invoke-CfCli all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'all      the workbook: it holds the model and the templates as they are') 1 ($o -join "`n")
    Assert-Equal (Get-Hidden $wb) "$clip | $seat" 'still shown: no refresh ran'
    $o = Invoke-CfCli refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Hidden $wb) "$clip | $seat | $shelf | $shelf ends" ($o -join "`n")
}

Test 'Check says of a line about a hidden tab that the tab is hidden, and how to see it' {
    # a mark of a template nothing uses, with two rows on its tab
    Set-Cells $wb @(@('1 Connections', 'A5', 'CL-1'), @('1 Connections', 'B5', $clip), @($clip, 'A6', 'CL-1'), @($clip, 'A7', 'CL-1'))
    $o = Invoke-CfCli check -Workbook $wb
    Assert-Equal (& $said $o "*$clip`: connection CL-1 has two rows: keep one (this tab is hidden: in Excel, right-click a tab and choose Unhide)") 1 ($o -join "`n")
    # a line about a tab that is shown says nothing of the kind
    Assert-Equal (& $said $o "*$lug`:*(this tab is hidden*") 0 ($o -join "`n")
}

# ---- the Start tab: a checklist
# the workbook as LibreOffice calculates it ($null: no LibreOffice here)
function Get-Calculated([string]$File) {
    $so = [CalcFlow.LibreOffice]::Find()
    if (-not $so) { return $null }
    $out = Join-Path $dir ('recalc-' + [Guid]::NewGuid().ToString('N').Substring(0, 6))
    [void][CalcFlow.LibreOffice]::Convert($so, [string[]]@($File), $out, 'xlsx', $out, 180)
    return [CalcFlow.Xlsx]::Read((Join-Path $out ([IO.Path]::GetFileName($File))))
}
# the steps of the Start tab: step -> "ok or to do|what it says now"
function Get-Steps($Book) {
    $s = $Book.Sheet('Start')
    $top = @(0..40 | Where-Object { $s.Text($_, 1) -eq 'Your steps' })[0]
    $h = [ordered]@{}
    for ($r = $top + 1; $s.Text($r, 1).Length -gt 0; $r++) { $h[$s.Text($r, 1)] = "$($s.Text($r, 0))|$($s.Text($r, 3))" }
    return $h
}

Test 'the Start tab is a checklist: one link, to the menu; a row a step, with where it is done and a count that follows what is typed; settings, colours and units folded shut' {
    $p2 = Join-Path $dir 'proj-start'
    $o = Invoke-CfCli new -Out $p2 -Anl $anl -Templates $lib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $w2 = Join-Path $p2 'CalcFlow.xlsx'
    $st = [CalcFlow.TemplateBook]::Open($w2).Sheet('Start')
    $files = @($st.Cells.Values | Where-Object { $_.IsFormula -and $_.Formula -like 'HYPERLINK(*' -and $_.Formula -notlike 'HYPERLINK("#*' } | ForEach-Object { $_.Formula })
    Assert-Equal ($files -join ' | ') ('HYPERLINK("CalcFlow.cmd","' + [char]0x25B6 + '  Run all") | HYPERLINK("Design_Summary.xlsx","The results: Design_Summary.xlsx")') 'two links to a file: the menu, and the latest results beside the workbook'
    $b = [CalcFlow.Xlsx]::Read($w2)
    Assert-Equal (@((Get-Steps $b).Keys) -join ' | ') 'The model is read | Name your connections, and the template each uses | Give each connection its row of values on its template''s tab | Set up each template once: how it takes its loads, the results to report | Each template in use reports a result (Use = Y) | Choose a connection at each beam end that needs a calc | Fill in what differs from one beam end to the next | Mark the load cases that count (Use = Y) | Give each force its unit'
    # the settings are a table still, read as before; folded shut with the colours and the units, each under its title
    Assert-Equal ([CalcFlow.EngineerWorkbook]::Settings($w2)['Templates folder']) $lib
    $x = Get-SheetXml $w2 'Start'
    Assert-True ($x -like '*<outlinePr summaryBelow="0"/>*') 'a folded block opens from its title'
    $s = $b.Sheet('Start')
    foreach ($t in 'Settings', 'Colours', 'Force units') {
        $r = @(0..80 | Where-Object { $s.Text($_, 0) -eq $t })[0] + 1
        Assert-True ($x -match ('<row r="' + $r + '"[^>]*collapsed="1"')) "$t is folded shut, its + beside the title"
    }
    Assert-Equal @([regex]::Matches($x, '<row r="\d+"[^>]*hidden="1"[^>]*outlineLevel="1"')).Count (@([regex]::Matches($x, '<row r="\d+"[^>]*outlineLevel="1"')).Count) 'every folded row is closed'
    $lo = Get-Calculated $w2
    if (-not $lo) { Write-Host '        (no LibreOffice here: the counts are not calculated)' -ForegroundColor DarkGray; return }
    $now = Get-Steps $lo
    Assert-Equal $now['The model is read'] 'ok|7 beams, 5 load cases'
    Assert-Equal $now['Name your connections, and the template each uses'] 'to do|0 connection(s)'
    # (a step that cannot start yet shows a dash and what it waits for, not "ok")
    Assert-Equal $now['Give each connection its row of values on its template''s tab'] '-|once a connection is named'
    Assert-Equal $now['Set up each template once: how it takes its loads, the results to report'] 'ok|4 template(s)'
    Assert-Equal $now['Choose a connection at each beam end that needs a calc'] '-|once the model is read and a connection is named'
    Assert-Equal $now['Fill in what differs from one beam end to the next'] '-|once a beam end has a connection'
    Assert-Match $now['Mark the load cases that count (Use = Y)'] '^ok\|\d of 5 in use$'
    Assert-Equal $now['Give each force its unit'] '-|once a connection uses a template'
    # two connections named, one with its row; one beam end, whose own value is not typed yet
    Set-Cells $w2 @(@('1 Connections', 'A3', 'LG-1'), @('1 Connections', 'B3', $lug), @('1 Connections', 'A4', 'SB-1'), @('1 Connections', 'B4', $shelf), @($shelf, 'A6', 'SB-1'), @('2 Beam ends', 'I4', 'SB-1'))
    $o = Invoke-CfCli refresh -Workbook $w2 -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $now = Get-Steps (Get-Calculated $w2)
    Assert-Equal $now['Name your connections, and the template each uses'] 'ok|2 connection(s)'
    # (the refresh wrote LG-1's row, with nothing in it yet; SB-1's row has only its name: both are still to fill in)
    Assert-Equal $now['Give each connection its row of values on its template''s tab'] 'to do|2 connection(s) still to fill in'
    Assert-Equal $now['Choose a connection at each beam end that needs a calc'] 'ok|1 connection(s) at beam ends'
    Assert-Equal $now['Fill in what differs from one beam end to the next'] 'to do|1 cell(s) empty'
}

Test 'the counts of the Start tab are formulas every Excel works out: none needs array entry that it does not have, and none uses TRANSPOSE' {
    # (LibreOffice, which calculates them here, takes TRANSPOSE inside a plain formula; Excel before 365 gives #VALUE!)
    $x = Get-SheetXml (Join-Path (Join-Path $dir 'proj-start') 'CalcFlow.xlsx') 'Start'
    Assert-True ($x -notmatch 'TRANSPOSE') 'no TRANSPOSE in a formula of the Start tab'
    $mm = @([regex]::Matches($x, '<f[^>]*>[^<]*MMULT[^<]*</f>') | ForEach-Object { $_.Value })
    Assert-True ($mm.Count -ge 1) 'the count of connections with nothing typed multiplies a matrix'
    foreach ($f in $mm) {
        Assert-Match $f '^<f t="array" ref="H\d+">' 'entered as an array formula of its one cell'
        Assert-Match $f 'MMULT\(--\([^)]*&lt;&gt;&quot;&quot;\),\{1(;1)*\}\)' 'a one for each column, written out'
    }
}

Test 'the Start tab of a workbook with no model has the steps a master has: its link runs Refresh, and nothing asks for a beam end' {
    $m = Join-Path (Join-Path $dir 'central') 'CalcFlow.xlsx'
    $st = [CalcFlow.TemplateBook]::Open($m).Sheet('Start')
    $files = @($st.Cells.Values | Where-Object { $_.IsFormula -and $_.Formula -like 'HYPERLINK(*' -and $_.Formula -notlike 'HYPERLINK("#*' } | ForEach-Object { $_.Formula })
    Assert-Equal ($files -join ' | ') ('HYPERLINK("CalcFlow.cmd","' + [char]0x25B6 + '  Refresh the workbook")') 'a master runs no calc: it has no results to link'
    Assert-Equal (@((Get-Steps ([CalcFlow.Xlsx]::Read($m))).Keys) -join ' | ') 'Name your connections, and the template each uses | Give each connection its row of values on its template''s tab | Set up each template once: how it takes its loads, the results to report | Each template in use reports a result (Use = Y) | Give each force its unit'
}

# ---- the tab names of before
function Edit-ZipText([string]$Path, [string]$Part, [scriptblock]$Change) {
    $zip = [IO.Compression.ZipFile]::Open($Path, [IO.Compression.ZipArchiveMode]::Update)
    try {
        $e = $zip.GetEntry($Part)
        $r = New-Object IO.StreamReader($e.Open(), [Text.Encoding]::UTF8)
        $text = $r.ReadToEnd(); $r.Dispose()
        $e.Delete()
        $w = New-Object IO.StreamWriter($zip.CreateEntry($Part).Open(), (New-Object Text.UTF8Encoding($false)))
        $w.Write((& $Change $text)); $w.Dispose()
    }
    finally { $zip.Dispose() }
}

Test 'a workbook saved under the tab names of before (Model Config, Connection Lib ...) is read as it is, and a refresh writes it under today''s names with everything on it' {
    $p3 = Join-Path $dir 'proj-oldnames'
    $o = Invoke-CfCli new -Out $p3 -Anl $anl -Templates $lib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $w3 = Join-Path $p3 'CalcFlow.xlsx'
    Set-Cells $w3 @(@('1 Connections', 'A3', 'LG-1'), @('1 Connections', 'B3', $lug), @($lug, 'A6', 'LG-1'), @($lug, 'B6', 45), @('2 Beam ends', 'H3', 'LG-1'))
    # as an earlier version left it: the six tabs under the names they had
    $was = [ordered]@{ '2 Beam ends' = 'Model Config'; '1 Connections' = 'Connection Lib'; '3 Load cases' = 'Load Cases'; 'Setup Templates' = 'Templates'; 'Setup Results' = 'Outputs'; 'Setup Sign maps' = 'Sign Maps' }
    Edit-ZipText $w3 'xl/workbook.xml' { param($x) foreach ($k in $was.Keys) { $x = $x.Replace("name=`"$k`"", "name=`"$($was[$k])`"") }; $x }
    $raw = @([CalcFlow.Xlsx]::Read($w3).Sheets | ForEach-Object { $_.Name })
    Assert-True (($raw -contains 'Model Config') -and ($raw -contains 'Templates') -and -not ($raw -contains '2 Beam ends')) ($raw -join ' | ')
    # read as it is: the mark, its row and its beam end are found
    Assert-Equal ([CalcFlow.ProjectBook]::MarkedEnds($w3)) 1
    $o = Invoke-CfCli check -Workbook $w3
    Assert-Equal (& $said $o '*the tabs have the names they had before (Model Config, Connection Lib ...): a refresh gives them today''s (2 Beam ends, 1 Connections ...) and keeps what is on them') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'read     1 connections on 1 templates, 1 beam ends with a connection') 1 ($o -join "`n")
    # a refresh writes the names of today, and keeps what is on the tabs
    $o = Invoke-CfCli refresh -Workbook $w3 -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o "*is not one of CalcFlow's*") 0 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($w3)
    $now = @($b.Sheets | ForEach-Object { $_.Name })
    foreach ($k in $was.Keys) { Assert-True (($now -contains $k) -and -not ($now -contains $was[$k])) "$($was[$k]) is $k now: $($now -join ' | ')" }
    Assert-Equal "$($b.Sheet('1 Connections').Text(2, 0))|$($b.Sheet($lug).Text(5, 0))|$($b.Sheet($lug).Text(5, 1))|$(@($b.TableRows('tblModelConfig') | Where-Object { $_['Beam ID'] -eq '1' })[0]['Connection I'])" 'LG-1|LG-1|45|LG-1'
    $o = Invoke-CfCli check -Workbook $w3
    Assert-Equal (& $said $o '*the names they had before*') 0 ($o -join "`n")
}

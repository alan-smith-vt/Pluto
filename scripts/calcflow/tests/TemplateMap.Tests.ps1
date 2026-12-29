# TemplateMap.Tests.ps1 -- what a template asks for, read from the cells filled yellow (cs\TemplateMap.cs), on three
# made-up templates of different layouts: a batch table under merged headings with two merged cells above it, a table
# of one row a member, and a sheet with a grid of positions, a row of cells under grouped headings and labelled values
# with their units beside them. Every name and number in them is invented for these tests.

$dir = New-TestDir 'templatemap'
$yellow = New-Object CalcFlow.XStyle; $yellow.Fill = 'FFFFFF99'
$pale = New-Object CalcFlow.XStyle; $pale.Fill = 'FFFFF2CC'
$blue = New-Object CalcFlow.XStyle; $blue.Fill = 'FFDDEBF7'
function Put($Sheet, [string]$At, $Value, $Style) {
    $col = 0; $row = 0
    [void][CalcFlow.Xlsx]::ParseRef($At, [ref]$col, [ref]$row)
    if ($Style) { $Sheet.Set($row, $col, (New-Object CalcFlow.XCell $Value, $Style)) } else { $Sheet.Set($row, $col, $Value) }
}
function Fill($Sheet, [string]$From, [string]$To, $Style) {
    $c1 = 0; $r1 = 0; $c2 = 0; $r2 = 0
    [void][CalcFlow.Xlsx]::ParseRef($From, [ref]$c1, [ref]$r1); [void][CalcFlow.Xlsx]::ParseRef($To, [ref]$c2, [ref]$r2)
    for ($r = $r1; $r -le $r2; $r++) { for ($c = $c1; $c -le $c2; $c++) { $Sheet.Set($r, $c, (New-Object CalcFlow.XCell '', $Style)) } }
}
function Merge($Sheet, [string]$Range, $Value, $Style) { $Sheet.Merges.Add($Range); Put $Sheet ($Range -split ':')[0] $Value $Style }

# ---- 1. a batch table: two merged cells to fill, a heading band of three rows, ten rows of yellow cells
$clip = New-Object CalcFlow.XOutSheet 'Clip'
Put $clip 'A1' 'Clip angle batch'
Put $clip 'A3' 'Girder:'; Merge $clip 'B3:C3' 'W12X26' $yellow; Put $clip 'C3' '' $yellow
Put $clip 'A4' 'Post:'; Merge $clip 'B4:C4' 'W8X31' $yellow; Put $clip 'C4' '' $yellow
Merge $clip 'A6:A8' 'Stiffened?'
Merge $clip 'B6:I6' 'End forces from the analysis'
Merge $clip 'B7:B8' 'Beam #'; Merge $clip 'C7:C8' 'Node #'
Put $clip 'D7' 'FX'; Put $clip 'D8' '(kip)'
$k = 0; foreach ($h in "FY`n(kip)", 'FZ (kip)', 'MX (kip-in)', 'MY (kip-in)', 'MZ (kip-in)') { $c = [CalcFlow.Xlsx]::ColName(4 + $k); Merge $clip "${c}7:${c}8" $h; $k++ }
Merge $clip 'J6:K6' 'Checks'; Merge $clip 'J7:J8' 'Shear ratio'; Merge $clip 'K7:K8' 'Bolt ratio'
Fill $clip 'A9' 'I18' $yellow
Put $clip 'A9' 'Yes' $yellow; Put $clip 'B9' 12 $yellow; Put $clip 'C9' 5 $yellow; Put $clip 'D9' -19.05 $yellow; Put $clip 'E9' 0.04 $yellow
foreach ($r in 9..18) {
    Put $clip "J$r" (New-Object CalcFlow.XFormula "IF(B$r=`"`",`"`",ABS(E$r)/Capacities!`$B`$2)", '')
    Put $clip "K$r" (New-Object CalcFlow.XFormula "IF(B$r=`"`",`"`",ABS(D$r)/Capacities!`$B`$3)", '')
}
Put $clip 'I5' 'Largest:'; Put $clip 'J5' (New-Object CalcFlow.XFormula 'MAX(J9:J18)', '0')
$caps = New-Object CalcFlow.XOutSheet 'Capacities'
Put $caps 'A2' 'Shear capacity (kip)'; Put $caps 'B2' 34.5; Put $caps 'A3' 'Bolt capacity (kip)'; Put $caps 'B3' 20
$clipPath = Join-Path $dir 'Clip Batch.xlsx'
[CalcFlow.XlsxWriter]::Write($clipPath, [CalcFlow.XOutSheet[]]@($clip, $caps), $null)

# ---- 2. one row a member, with a governing force
$brace = New-Object CalcFlow.XOutSheet 'Braces'
Put $brace 'F3' 'Worst:'; Put $brace 'G3' (New-Object CalcFlow.XFormula 'MAX(G6:G8)', '0')
$k = 0; foreach ($h in 'Shape', 'Grade', 'Slotted?', 'Span (in)', 'Member #', 'Axial (kip)', 'Ratio') { $c = [CalcFlow.Xlsx]::ColName($k); Merge $brace "${c}4:${c}5" $h; $k++ }
Fill $brace 'A6' 'F8' $pale
Put $brace 'A6' 'HSS4X4X1/4' $pale; Put $brace 'B6' 'A500' $pale; Put $brace 'C6' 'No' $pale; Put $brace 'D6' 60 $pale; Put $brace 'E6' 6 $pale; Put $brace 'F6' 8 $pale
foreach ($r in 6..8) { Put $brace "G$r" (New-Object CalcFlow.XFormula "IF(E$r=`"`",`"`",F$r/50)", '') }
$bracePath = Join-Path $dir 'Brace Batch.xlsx'
[CalcFlow.XlsxWriter]::Write($bracePath, [CalcFlow.XOutSheet[]]@($brace), $null)

# ---- 3. another layout altogether: a grid of positions, a row of cells under grouped headings, values with their
# own labels and units beside them, and the loads on another sheet
$plate = New-Object CalcFlow.XOutSheet 'Pattern'
Merge $plate 'C2:E2' 'Bolt pattern'
Put $plate 'C3' 'Bolt'; Put $plate 'D3' 'u (in)'; Put $plate 'E3' 'v (in)'
foreach ($i in 1..6) { $r = 3 + $i; Put $plate "C$r" "#$i"; Put $plate "D$r" (3 * (($i + 1) % 2)) $yellow; Put $plate "E$r" (4 * [Math]::Floor(($i - 1) / 2)) $yellow }
Merge $plate 'G3:G4' 'Mark'; Merge $plate 'H3:H4' 'Joint'; Merge $plate 'I3:I4' 'Face'
Merge $plate 'J3:K3' 'Clearances'; Put $plate 'J4' 'left (in)'; Put $plate 'K4' 'right (in)'
Put $plate 'G5' 'P-1' $yellow; Put $plate 'H5' 12 $yellow; Put $plate 'I5' 'North' $yellow; Put $plate 'J5' 6 $yellow; Put $plate 'K5' 4.5 $yellow
Put $plate 'G8' 't'; Put $plate 'H8' 0.75 $yellow; Put $plate 'I8' 'in'; Put $plate 'J8' 'Plate thickness'
Put $plate 'G9' 'd'; Put $plate 'H9' 0.875 $yellow; Put $plate 'I9' 'in'; Put $plate 'J9' 'Bolt diameter'
Put $plate 'G10' 'Fy'; Put $plate 'H10' 36 $yellow; Put $plate 'I10' 'ksi'; Put $plate 'J10' 'Yield strength'
Put $plate 'G12' 'Twice t'; Put $plate 'H12' (New-Object CalcFlow.XCell (New-Object CalcFlow.XFormula 'H8*2', '1.5'), $yellow)
Put $plate 'L3' 'Factor'; Put $plate 'M3' 1.25 $blue
$loads = New-Object CalcFlow.XOutSheet 'Loads'
Put $loads 'A1' 'Forces at the joint'
Put $loads 'A2' 'LC'; Put $loads 'B2' 'Fx (kip)'; Put $loads 'C2' 'Fy (kip)'; Put $loads 'D2' 'Mz (kip-ft)'
Fill $loads 'A3' 'D8' $yellow
Put $loads 'E2' 'Ratio'
foreach ($r in 3..8) { Put $loads "E$r" (New-Object CalcFlow.XFormula "IF(A$r=`"`",`"`",ABS(B$r)/(Pattern!`$H`$8*100))", '') }
$platePath = Join-Path $dir 'Plate.xlsx'
[CalcFlow.XlsxWriter]::Write($platePath, [CalcFlow.XOutSheet[]]@($plate, $loads), $null)

$say = { param($m) @($m.Blocks | ForEach-Object { $b = $_; "$($b.Sheet)!$($b.Range) $($b.Shape)$(if ($b.LoadRows) { ' (tool)' })" }) -join ' | ' }
$cols = { param($b) @($b.Columns | ForEach-Object { "$($_.Cells)=$($_.Heading)[$($_.Unit)]>$($_.FilledBy)" }) -join ' | ' }

Test 'a batch table under merged headings: one table of rows the tool writes, each column named across the heading rows; a merged cell counts once' {
    $m = [CalcFlow.TemplateMap]::Read($clipPath)
    Assert-Equal (& $say $m) 'Clip!B3:C3 Cell | Clip!B4:C4 Cell | Clip!A9:I18 Table (tool)'
    Assert-Equal "$($m.Blocks[0].Columns[0].Heading)|$($m.Blocks[0].Columns[0].Example)|$($m.Blocks[0].Columns[0].FilledBy)|$($m.Blocks[0].Columns[0].Notes)" 'Girder|W12X26|Typed per connection|merged cells B3:C3'
    $t = $m.Blocks[2]
    Assert-Equal $t.Rows 10
    Assert-Equal (& $cols $t) 'A9:A18=Stiffened?[]>Typed per beam end | B9:B18=Beam #[]>Beam number | C9:C18=Node #[]>Node | D9:D18=FX (kip)[kip]>Fx | E9:E18=FY (kip)[kip]>Fy | F9:F18=FZ (kip)[kip]>Fz | G9:G18=MX (kip-in)[kip-in]>Mx | H9:H18=MY (kip-in)[kip-in]>My | I9:I18=MZ (kip-in)[kip-in]>Mz'
    Assert-Equal "$($t.Columns[3].Group)|$($t.Columns[8].Group)|$($t.Columns[0].Group)" 'End forces from the analysis|End forces from the analysis|' 'the heading merged over the group; other text higher up is not a heading'
    Assert-Equal $t.Columns[0].Example 'Yes'
    # the capacities a formula reads are not yellow: no input, on either sheet
    Assert-Equal @($m.Blocks | Where-Object { $_.Sheet -eq 'Capacities' }).Count 0
}

Test 'one row a member: the table is the tool''s, a pale yellow counts, an axial force is offered as Fx and said to be a guess' {
    $m = [CalcFlow.TemplateMap]::Read($bracePath)
    Assert-Equal (& $say $m) 'Braces!A6:F8 Table (tool)'
    Assert-Equal (& $cols $m.Blocks[0]) 'A6:A8=Shape[]>Typed per beam end | B6:B8=Grade[]>Typed per beam end | C6:C8=Slotted?[]>Typed per beam end | D6:D8=Span (in)[in]>Typed per beam end | E6:E8=Member #[]>Beam number | F6:F8=Axial (kip)[kip]>Fx'
    Assert-Equal "$($m.Blocks[0].Columns[5].Notes)|$($m.Blocks[0].Columns[5].Group)" 'Fx is a guess from the word axial|' 'the label of the summary cell above is not its heading'
}

Test 'a sheet of another layout: a grid typed for the connection, a row of cells under grouped headings, values with their own labels and units, loads on another sheet' {
    $m = [CalcFlow.TemplateMap]::Read($platePath)
    Assert-Equal (& $say $m) 'Pattern!D4:E9 Table | Pattern!G5:K5 Row of cells | Pattern!H8 Cell | Pattern!H9 Cell | Pattern!H10 Cell | Pattern!H12 Cell | Loads!A3:D8 Table (tool)'
    Assert-Equal (& $cols $m.Blocks[0]) 'D4:D9=u (in)[in]>Typed per connection (a table) | E4:E9=v (in)[in]>Typed per connection (a table)'
    Assert-Equal (& $cols $m.Blocks[1]) 'G5=Mark[]>Typed per connection | H5=Joint[]>Node | I5=Face[]>Typed per connection | J5=left (in)[in]>Typed per connection | K5=right (in)[in]>Typed per connection'
    Assert-Equal $m.Blocks[1].Columns[3].Group 'Clearances'
    Assert-Equal (@($m.Blocks[2..4] | ForEach-Object { $c = $_.Columns[0]; "$($c.Heading)=$($c.Example) $($c.Unit)" }) -join ' | ') 't=0.75 in | d=0.875 in | Fy=36 ksi'
    Assert-Equal (& $cols $m.Blocks[6]) 'A3:A8=LC[]>Load case | B3:B8=Fx (kip)[kip]>Fx | C3:C8=Fy (kip)[kip]>Fy | D3:D8=Mz (kip-ft)[kip-ft]>Mz'
    # a yellow cell that holds a formula is said, and is offered as an input left to the template; a blue cell is
    # listed as a fill not taken
    Assert-Match ($m.Notes -join '; ') 'Pattern: 1 cell\(s\) with the input fill FFFF99 hold a formula; Pattern: of the cells with the input fill that hold a formula, 1 are offered as inputs left to the template \(H12\)'
    Assert-Equal (& $cols $m.Blocks[5]) "H12=Twice t[]>Template's own value"
    $bluefill = @($m.Fills | Where-Object { $_.Fill -eq 'DDEBF7' })[0]
    Assert-Equal "$($bluefill.Cells)|$($bluefill.Input)|$($bluefill.Example)" '1|False|M3'
}

Test 'the input colour is the yellow family, whether typed as a colour, picked from the theme or from the old palette' {
    foreach ($c in 'FFFF00', 'FFFF99', 'FFFFCC', 'FFF2CC', 'FFE699', 'FFC000', 'E6DF9A') { Assert-True ([CalcFlow.TemplateLook]::IsInputColour($c)) $c }
    foreach ($c in 'FFFFFF', 'F2F2F2', 'DDEBF7', 'E2EFDA', 'FCE4D6', 'C6EFCE', 'FFC7CE', 'D9D9D9', '000000', 'FBFBF2', 'EAF3FF') { Assert-True (-not [CalcFlow.TemplateLook]::IsInputColour($c)) $c }
    Assert-Equal ([CalcFlow.TemplateLook]::Tint('FFC000', 0.8)) 'FFF2CC' 'a theme gold made 80% lighter, as Excel does it'
    Assert-Equal ([CalcFlow.TemplateLook]::Tint('FFC000', -0.25)) 'BF9000'
    # a workbook whose yellow comes from the theme with a tint, and from the palette by index
    $styles = '<?xml version="1.0" encoding="UTF-8"?><styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><fills count="4"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>' +
        '<fill><patternFill patternType="solid"><fgColor theme="7" tint="0.79998168889431442"/><bgColor indexed="64"/></patternFill></fill><fill><patternFill patternType="solid"><fgColor indexed="43"/></patternFill></fill></fills>' +
        '<cellXfs count="3"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/><xf numFmtId="0" fontId="0" fillId="2" borderId="0" applyFill="1"/><xf numFmtId="0" fontId="0" fillId="3" borderId="0" applyFill="1"/></cellXfs></styleSheet>'
    $theme = '<?xml version="1.0" encoding="UTF-8"?><a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="T"><a:themeElements><a:clrScheme name="T"><a:dk1><a:sysClr val="windowText" lastClr="000000"/></a:dk1><a:lt1><a:sysClr val="window" lastClr="FFFFFF"/></a:lt1><a:dk2><a:srgbClr val="44546A"/></a:dk2><a:lt2><a:srgbClr val="E7E6E6"/></a:lt2><a:accent1><a:srgbClr val="4472C4"/></a:accent1><a:accent2><a:srgbClr val="ED7D31"/></a:accent2><a:accent3><a:srgbClr val="A5A5A5"/></a:accent3><a:accent4><a:srgbClr val="FFC000"/></a:accent4><a:accent5><a:srgbClr val="5B9BD5"/></a:accent5><a:accent6><a:srgbClr val="70AD47"/></a:accent6><a:hlink><a:srgbClr val="0563C1"/></a:hlink><a:folHlink><a:srgbClr val="954F72"/></a:folHlink></a:clrScheme></a:themeElements></a:theme>'
    $p = Join-Path $dir 'Themed.xlsx'
    New-MiniBook $p ([ordered]@{ 'Calc' = '<sheetData><row r="2"><c r="A2" t="inlineStr"><is><t>Width (in)</t></is></c><c r="B2" s="1"><v>4</v></c></row><row r="3"><c r="A3" t="inlineStr"><is><t>Depth (in)</t></is></c><c r="B3" s="2"/></row><row r="4"><c r="A4" t="inlineStr"><is><t>Plain</t></is></c><c r="B4"><v>1</v></c></row></sheetData>' }) '' @{ 'xl/styles.xml' = $styles; 'xl/theme/theme1.xml' = $theme }
    $m = [CalcFlow.TemplateMap]::Read($p)
    Assert-Equal (@($m.Fills | ForEach-Object { "$($_.Fill):$($_.Input)" }) -join ' ') 'FFF2CC:True FFFF99:True'
    Assert-Equal (@($m.Blocks | ForEach-Object { "$($_.Range)=$($_.Columns[0].Heading)" }) -join ' | ') 'B2=Width (in) | B3=Depth (in)' 'an empty yellow cell is an input too; the plain one is not'
}

Test 'what cannot be seen is not an input: a hidden row, a hidden column, a hidden sheet' {
    $styles = '<?xml version="1.0" encoding="UTF-8"?><styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>' +
        '<fill><patternFill patternType="solid"><fgColor rgb="FFFFFF99"/></patternFill></fill></fills><cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/><xf numFmtId="0" fontId="0" fillId="2" borderId="0" applyFill="1"/></cellXfs></styleSheet>'
    $cell = { param($at, $label) $r = $at.Substring(1); "<row r=`"$r`"$(if ($at -eq 'B4') { ' hidden="1"' })><c r=`"A$r`" t=`"inlineStr`"><is><t>$label</t></is></c><c r=`"B$r`" s=`"1`"><v>1</v></c><c r=`"D$r`" s=`"1`"><v>2</v></c></row>" }
    $shown = '<cols><col min="4" max="4" width="9" hidden="1"/></cols><sheetData>' + (& $cell 'B2' 'Width (in)') + (& $cell 'B3' 'Depth (in)') + (& $cell 'B4' 'Unseen (in)') + '</sheetData>'
    $p = Join-Path $dir 'Hidden.xlsx'
    New-MiniBook $p ([ordered]@{ 'Calc' = $shown; 'Lists (hidden)' = '<sheetData><row r="2"><c r="B2" s="1"><v>5</v></c></row></sheetData>' }) '' @{ 'xl/styles.xml' = $styles }
    $m = [CalcFlow.TemplateMap]::Read($p)
    Assert-Equal (@($m.Blocks | ForEach-Object { "$($_.Sheet)!$($_.Range)=$($_.Columns[0].Heading)" }) -join ' | ') 'Calc!B2=Width (in) | Calc!B3=Depth (in)' 'row 4 and column D are hidden, and so is the sheet Lists'
    Assert-Match ($m.Notes -join '; ') 'Calc: 4 cell\(s\) with the input fill sit in hidden rows or columns and are left out'
    Assert-Match ($m.Notes -join '; ') 'Lists: a hidden sheet, not read'
}

Test 'a first answer is only offered where the heading and the value agree: Beam over a shape is typed, Beam # over a number is the beam' {
    $s = New-Object CalcFlow.XOutSheet 'Calc'
    Put $s 'A2' 'Beam:'; Put $s 'B2' 'W8X31' $yellow
    Put $s 'A3' 'Beam #'; Put $s 'B3' 12 $yellow
    Put $s 'A4' 'Node'; Put $s 'B4' '' $yellow
    Put $s 'A5' 'Fy (ksi)'; Put $s 'B5' 50 $yellow
    Put $s 'A6' 'Fy (kip)'; Put $s 'B6' 3.5 $yellow
    Put $s 'B8' 7 $yellow
    $p = Join-Path $dir 'Answers.xlsx'
    [CalcFlow.XlsxWriter]::Write($p, [CalcFlow.XOutSheet[]]@($s), $null)
    $m = [CalcFlow.TemplateMap]::Read($p)
    Assert-Equal (@($m.Blocks | ForEach-Object { $c = $_.Columns[0]; "$($c.Heading)>$($c.FilledBy)>$($c.Check)" }) -join ' | ') 'Beam>Typed per connection> | Beam #>Beam number>taken from the model by its heading | Node>Node>taken from the model by its heading | Fy (ksi)>Typed per connection> | Fy (kip)>Fy>taken from the model by its heading | >Typed per connection>no heading found: named by its cell'
    Assert-Equal "$($m.Blocks[0].Columns[0].LabelCell) $($m.Blocks[4].Columns[0].LabelCell)" 'A2 A6' 'the cell each heading was read from'
    # the fills of a real library: the yellows are inputs, black and the blues are not
    Assert-Equal (@('FFF2CC', '000000', 'FFF2C9', 'FFEEB9', '4472C4', 'FFFF00', 'B4C7E7' | ForEach-Object { "$_=$([CalcFlow.TemplateLook]::IsInputColour($_))" }) -join ' ') 'FFF2CC=True 000000=False FFF2C9=True FFEEB9=True 4472C4=False FFFF00=True B4C7E7=False'
}

Test 'a library with inputs of another colour: the fill named adds its cells to the yellow ones' {
    $m = [CalcFlow.TemplateMap]::Read($platePath, [string[]]@('#ddebf7'))
    # (it took the place of yellow until 2026-12-09: a library with both lost its yellow inputs)
    Assert-Equal (& $say $m) 'Pattern!M3 Cell | Pattern!D4:E9 Table | Pattern!G5:K5 Row of cells | Pattern!H8 Cell | Pattern!H9 Cell | Pattern!H10 Cell | Pattern!H12 Cell | Loads!A3:D8 Table (tool)'
    Assert-Equal "$($m.Blocks[0].Columns[0].Heading)=$($m.Blocks[0].Columns[0].Example)" 'Factor=1.25'
    Assert-Equal (& $say ([CalcFlow.TemplateMap]::Read($platePath, [string[]]@()))) 'Pattern!D4:E9 Table | Pattern!G5:K5 Row of cells | Pattern!H8 Cell | Pattern!H9 Cell | Pattern!H10 Cell | Pattern!H12 Cell | Loads!A3:D8 Table (tool)' 'with none named: the yellow ones'
    Assert-Throws { [CalcFlow.TemplateMap]::Read($platePath, [string[]]@('yellow')) } 'six hex digits'
    $o = Invoke-CfCli map -Templates $platePath -Out (Join-Path $dir 'out-blue') -InputFill DDEBF7
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like 'found *cell(s) or rows of cells, * list(s) or table(s)*' }).Count -eq 1) ($o -join "`n")
}

Test 'map writes the look at a templates folder: a row per input cell or table column, and every fill found' {
    $out = Join-Path $dir 'out'
    $tdir = Join-Path $dir 'folder'
    New-Item -ItemType Directory -Force -Path $tdir | Out-Null
    foreach ($f in $clipPath, $bracePath, $platePath) { Copy-Item -LiteralPath $f -Destination $tdir }
    $o = Invoke-CfCli map -Templates $tdir -Out $out
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like 'found *Clip Batch.xlsx: 2 cell(s) or rows of cells, 1 list(s) or table(s) (1 written by the tool); 0 cell(s) of other fills not taken' }).Count -eq 1) ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like '*Plate.xlsx: Pattern: 1 cell(s) with the input fill*hold a formula*' }).Count -eq 1) ($o -join "`n")
    $wb = [CalcFlow.Xlsx]::Read((Join-Path $out 'Template_Map.xlsx'))
    $rows = @($wb.TableRows('tblMapInputs'))
    Assert-Equal $rows.Count (6 + (2 + 9) + (2 + 5 + 3 + 1 + 4)) 'brace 6, clip 2 + 9, plate 2 + 5 + 3 + 1 (a formula cell offered) + 4'
    $fx = @($rows | Where-Object { $_['Template'] -eq 'Clip Batch.xlsx' -and $_['Heading'] -eq 'FX (kip)' })[0]
    Assert-Equal "$($fx['Block'])|$($fx['Shape'])|$($fx['Cells'])|$($fx['Under'])|$($fx['Unit'])|$($fx['Filled by'])" 'A9:I18|Table of 10 rows, written by the tool|D9:D18|End forces from the analysis|kip|Fx'
    Assert-Equal @($wb.TableRows('tblMapFills') | Where-Object { $_['Taken as inputs'] -eq 'N' }).Count 1
    # for a library of many templates: a count per template sheet, and the few rows to look at marked
    $sum = @{}; foreach ($r in $wb.TableRows('tblMapTemplates')) { $sum["$($r['Template'])|$($r['Sheet'])"] = "$($r['Single inputs'])/$($r['Tables to type'])/$($r['Tables the tool writes'])/$($r['To look at'])" }
    Assert-Equal "$($sum['Clip Batch.xlsx|Clip']) $($sum['Brace Batch.xlsx|Braces']) $($sum['Plate.xlsx|Pattern']) $($sum['Plate.xlsx|Loads'])" '2/0/1/0 0/0/1/1 9/1/0/1 0/0/1/0'
    Assert-Equal (@($rows | Where-Object { $_['Look at'] } | ForEach-Object { "$($_['Heading']): $($_['Look at'])" }) -join ' | ') 'Axial (kip): a guess | Joint: taken from the model by its heading'
}

# ---- the whole way with templates read from their yellow cells: the tabs, the marks, the beam ends, the calcs
$lib = Join-Path $dir 'library'
New-Item -ItemType Directory -Force -Path $lib | Out-Null
foreach ($f in $clipPath, $bracePath, $platePath) { Copy-Item -LiteralPath $f -Destination $lib }
$proj = Join-Path $dir 'proj'
$fixtureAnl = Join-Path $script:Fixtures 'frame-demo.anl'
$oNew = Invoke-CfCli new -Out $proj -Anl $fixtureAnl -Templates $lib
$newExit = $LASTEXITCODE
$wb = Join-Path $proj 'CalcFlow.xlsx'
function Set-Cells([string]$Path, [object[]]$Cells) { $tmp = $Path + '.tmp'; Save-Cells $Path $tmp $Cells; Move-Item -LiteralPath $tmp -Destination $Path -Force }
$headsOf = { param($book, $tab) $s = $book.Sheet($tab); $h = @(); $n = 1; while ($s.Text(4, $n)) { $h += "$($s.Text(4, $n))<$($s.Text(1, $n))" ; $n++ }; $h -join ' | ' }

Test 'new on templates with yellow cells: a tab holds the cells typed once, then the columns of the table the tool writes with what fills each; its ratios are results, one a row' {
    Assert-Equal $newExit 0 ($oNew -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wb)
    $t = @{}; foreach ($r in $b.TableRows('tblConfigTemplates')) { $t[$r['Template']] = $r }
    Assert-Equal (@($t.Keys | Sort-Object) -join ' ') 'T001 Brace-Batch T002 Clip-Batch T003 Plate'
    $c = $t['T002 Clip-Batch']
    Assert-Equal "$($c['Sheet'])|$($c['Load table at'])|$($c['Load table columns'])|$($c['Max rows'])|$($c['Force unit'])|$($c['Moment unit'])|$($c['Loads'])|$($c['Beam ends tab'])" 'Clip|A9|[Stiffened?], Beam, Node, Fx, Fy, Fz, Mx, My, Mz|10|kip|kip-in|All cases|T002 Clip-Batch ends'
    Assert-Equal $t['T001 Brace-Batch']['Load table columns'] '[Shape], [Grade], [Slotted?], [Span (in)], Beam, Fx'
    Assert-Equal "$($t['T003 Plate']['Sheet'])|$($t['T003 Plate']['Load table columns'])|$($t['T003 Plate']['Beam ends tab'])" 'Loads|LC, Fx, Fy, Mz|' 'the plate is filled in on its Pattern sheet and takes its loads on another'
    # typed once per mark: the two merged cells of the clip, and every cell of the pattern sheet under its own heading
    Assert-Equal (& $headsOf $b 'T002 Clip-Batch') 'Girder<Typed here | Post<Typed here | Stiffened?<Typed per beam end | Beam #<Beam number | Node #<Node | FX (kip)<Fx | FY (kip)<Fy | FZ (kip)<Fz | MX (kip-in)<Mx | MY (kip-in)<My | MZ (kip-in)<Mz'
    # a template whose only yellow cells are its table still shows what it takes: the table's headings, each with what fills it
    Assert-Equal (& $headsOf $b 'T001 Brace-Batch') 'Shape<Typed per beam end | Grade<Typed per beam end | Slotted?<Typed per beam end | Span (in)<Typed per beam end | Member #<Beam number | Axial (kip)<Fx'
    Assert-Match @($b.TableRows('tblHelp') | Where-Object { $_['Tab'] -eq 'T001 Brace-Batch' })[0]['In full'] '^This template is a table of load rows: a connection is ONE copy of it'
    Assert-Match $b.Sheet('T001 Brace-Batch').Text(0, 0) '^One row per connection that uses this template\. The tool writes a row of the template''s table for each beam end'
    Assert-Equal (& $headsOf $b 'T003 Plate') 'Bolt pattern<Typed here | Mark<Typed here | Joint<Node | Face<Typed here | left (in)<Typed here | right (in)<Typed here | t<Typed here | d<Typed here | Fy<Typed here | Twice t<Template''s own value | LC<Load case | Fx (kip)<Fx | Fy (kip)<Fy | Mz (kip-ft)<Mz'
    # a column of the table has its unit and the template's own first value above its heading, like any other
    $bs = $b.Sheet('T001 Brace-Batch')
    Assert-Equal "$($bs.Text(2, 6))|$($bs.Text(3, 6))|$($bs.Text(3, 1))" 'kip|8|HSS4X4X1/4'
    $lc = @($b.TableRows('tblTemplateCells') | Where-Object { $_['Kind'] -eq 'load column' -and $_['Template'] -eq 'T001 Brace-Batch' } | ForEach-Object { "$($_['Column'])@$($_['Cell'])" })
    Assert-Equal ($lc -join ' ') 'Shape@A6 Grade@B6 Slotted?@C6 Span (in)@D6 Member #@E6 Axial (kip)@F6'
    Assert-Equal @($b.TableRows('tblTemplateSheets') | Where-Object { $_['Sheet'] -eq 'Braces' })[0]['Inputs'] '6' 'the columns of its table count as its inputs'
    $block = @($b.TableRows('tblTemplateCells') | Where-Object { $_['Column'] -eq 'Bolt pattern' })[0]
    Assert-Equal "$($block['Sheet'])!$($block['Cell'])|$($block['Kind'])|$($block['Template value'])" 'Pattern!D4:E9|table|0, 0; 3, 0; 0, 4; 3, 4; 0, 8; 3, 8' 'the grid is one cell to type a table in'
    $outs = @($b.TableRows('tblConfigOutputs') | ForEach-Object { "$($_['Template']):$($_['Result'])@$($_['Sheet'])!$($_['Cell']) use=$($_['Use']) check=$($_['Check']) row=$($_['Per row'])" })
    Assert-Equal ($outs -join ' | ') 'T001 Brace-Batch:Ratio@Braces!G6 use=Y check=Ratio row=Y | T002 Clip-Batch:Shear ratio@Clip!J9 use=Y check=Shear ratio row=Y | T002 Clip-Batch:Bolt ratio@Clip!K9 use=Y check=Bolt ratio row=Y | T003 Plate:Ratio@Loads!E3 use=Y check=Ratio row=Y'
    # nothing was guessed from formulas: the capacities the clip's formulas read are on no tab
    Assert-Equal @($b.TableRows('tblTemplateCells') | Where-Object { $_['Sheet'] -eq 'Capacities' }).Count 0
}

$b0 = [CalcFlow.Xlsx]::Read($wb)
$loadsCol = Get-Col $b0 'Setup Templates' 'Loads' 2
$braceRow = @(2..12 | Where-Object { $b0.Sheet('Setup Templates').Text($_, 0) -eq 'T001 Brace-Batch' })[0] + 1
Set-Cells $wb @(
    @('1 Connections', 'A3', 'CL-1'), @('1 Connections', 'B3', 'T002 Clip-Batch'), @('1 Connections', 'A4', 'BR-1'), @('1 Connections', 'B4', 'T001 Brace-Batch'), @('1 Connections', 'A5', 'PL-1'), @('1 Connections', 'B5', 'T003 Plate'),
    @('T002 Clip-Batch', 'A6', 'CL-1'), @('T001 Brace-Batch', 'A6', 'BR-1'), @('T003 Plate', 'A6', 'PL-1'), @('T003 Plate', ((Get-Col $b0 'T003 Plate' 't' 5) + '6'), 1),
    # the clip at beam 2 end I and beam 5 end J, the brace at beam 4 end I, the plate under column 1
    @('2 Beam ends', 'H4', 'CL-1'), @('2 Beam ends', 'I7', 'CL-1'), @('2 Beam ends', 'H6', 'BR-1'), @('2 Beam ends', 'H3', 'PL-1'),
    @('Setup Templates', "$loadsCol$braceRow", 'Largest of each force')
)

Test 'a beam end that calls a connection needs its row of values typed per beam end: check says to refresh, and refresh lists the beam ends' {
    $o = Invoke-CfCli check -Workbook $wb
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Match ($o -join "`n") '\[fix  \] T002 Clip-Batch ends: beam 2, end I calls CL-1 and has no row on this tab: run Refresh, then fill its row in'
    $o = Invoke-CfCli refresh -Workbook $wb -NoWait -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wb)
    Assert-Equal (@($b.TableRows('tblEnds2') | ForEach-Object { "$($_['Beam'])$($_['End'])@$($_['Node'])=$($_['Connection'])" }) -join ' ') '2I@2=CL-1 5J@5=CL-1'
    $e1 = @($b.TableRows('tblEnds1'))
    Assert-Equal "$($e1.Count) $($e1[0]['Beam'])$($e1[0]['End']) $(@($e1[0].Keys | Where-Object { $_ -ne '__row' }) -join ',')" '1 4I Beam,End,Node,Connection,Shape,Grade,Slotted?,Span (in)'
    Assert-Equal ([CalcFlow.XlsxCheck]::Tables($wb) + [CalcFlow.XlsxCheck]::Validations($wb)).Count 0
}

Set-Cells $wb @(
    @('T002 Clip-Batch ends', 'E3', 'Yes'), @('T002 Clip-Batch ends', 'E4', 'No'),
    @('T001 Brace-Batch ends', 'E3', 'HSS4X4X1/4'), @('T001 Brace-Batch ends', 'F3', 'A500'), @('T001 Brace-Batch ends', 'G3', 'No'), @('T001 Brace-Batch ends', 'H3', 60)
)

Test 'check: each row of a table the tool writes carries its beam end''s own values; a refresh keeps what was typed per beam end' {
    $o = Invoke-CfCli refresh -Workbook $wb -NoWait -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (@([CalcFlow.Xlsx]::Read($wb).TableRows('tblEnds2') | ForEach-Object { $_['Stiffened?'] }) -join ' ') 'Yes No'
    $o = Invoke-CfCli check -Workbook $wb
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like 'check *3 of 3 connection calcs are ready: 0 error(s)*' }).Count -eq 1) ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like '*NO_GUARD*' }).Count -eq 0) 'under headings merged over two rows each table column still has its heading as a guard'
    $cases = @([CalcFlow.Csv]::ReadTable((Join-Path $proj 'calcflow/plan/cases.csv')))
    $cell = { param($calc, $row, $at) @($cases | Where-Object { $_['Calc'] -eq $calc -and $_['Row'] -eq "$row" -and $_['Cell'] -eq $at })[0]['Value'] }
    # the clip: two beam ends, three cases each; rows 1 to 3 are beam 2 at node 2, rows 4 to 6 beam 5 at node 5
    Assert-Equal "$(& $cell 'CL-1' 1 'A9') $(& $cell 'CL-1' 1 'B9') $(& $cell 'CL-1' 1 'C9') $(& $cell 'CL-1' 1 'E9') | $(& $cell 'CL-1' 4 'A9') $(& $cell 'CL-1' 4 'B9') $(& $cell 'CL-1' 4 'C9')" 'Yes 2 2 3.731 | No 5 5'
    # the brace: one row a beam end, the largest of each force
    $br = @($cases | Where-Object { $_['Calc'] -eq 'BR-1' })
    Assert-Equal (@($br | Sort-Object { $_['Cell'] } | ForEach-Object { "$($_['Cell'])=$($_['Value'])" }) -join ' ') 'A6=HSS4X4X1/4 B6=A500 C6=No D6=60 E6=4 F6=47.488'
    Assert-Equal (@($br | ForEach-Object { $_['Row'] } | Sort-Object -Unique) -join ',') '1'
    # the plate: its node from the model and the typed thickness on the Pattern sheet, its loads on the Loads sheet
    $plan = @([CalcFlow.Csv]::ReadTable((Join-Path $proj 'calcflow/plan/plan.csv')) | Where-Object { $_['Calc'] -eq 'PL-1' })
    Assert-Equal (@($plan | Sort-Object { $_['Cell'] } | ForEach-Object { "$($_['Sheet'])!$($_['Cell'])=$($_['Value'])" }) -join ' ') 'Pattern!H5=1 Pattern!H8=1'
    Assert-Equal "$(& $cell 'PL-1' 1 'A3') $(& $cell 'PL-1' 1 'B3')" '3 32.224'
}

Test 'a beam end with more than one connection: each template''s tab of beam ends has a row for each of its connections at the end, what was typed stays with its row, and each connection is planned with its own values' {
    $p5 = Join-Path $dir 'proj-two-at-end'
    Copy-Item -LiteralPath $proj -Destination $p5 -Recurse
    $w5 = Join-Path $p5 'CalcFlow.xlsx'
    # beam 2, end I has the clip CL-1: the brace BR-1 as well, a second template at that end ("Connection I (2)", column
    # J). Beam 5, end J has CL-1: a second clip CL-2 as well, the same template twice ("Connection J (2)", column K)
    Set-Cells $w5 @(@('1 Connections', 'A6', 'CL-2'), @('1 Connections', 'B6', 'T002 Clip-Batch'), @('T002 Clip-Batch', 'A7', 'CL-2'),
        @('2 Beam ends', 'J4', 'BR-1'), @('2 Beam ends', 'K7', 'CL-2'))
    $o = Invoke-CfCli check -Workbook $w5
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Match ($o -join "`n") '\[fix  \] T002 Clip-Batch ends: beam 5, end J calls CL-2 and has no row on this tab: run Refresh, then fill its row in'
    Assert-Match ($o -join "`n") '\[fix  \] T001 Brace-Batch ends: beam 2, end I calls BR-1 and has no row on this tab: run Refresh, then fill its row in'
    $o = Invoke-CfCli refresh -Workbook $w5 -NoWait -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($w5)
    Assert-Equal "$($b.Sheet('2 Beam ends').Text(3, 9))|$($b.Sheet('2 Beam ends').Text(6, 10))" 'BR-1|CL-2' 'the second connections are kept where they were typed'
    # a row for each connection of the template at an end; the rows that were there keep what was typed
    Assert-Equal (@($b.TableRows('tblEnds2') | ForEach-Object { "$($_['Beam'])$($_['End'])=$($_['Connection']):$($_['Stiffened?'])" }) -join ' ') '2I=CL-1:Yes 5J=CL-1:No 5J=CL-2:'
    Assert-Equal (@($b.TableRows('tblEnds1') | ForEach-Object { "$($_['Beam'])$($_['End'])=$($_['Connection']):$($_['Shape'])" }) -join ' ') '2I=BR-1: 4I=BR-1:HSS4X4X1/4'
    Set-Cells $w5 @(@('T002 Clip-Batch ends', 'E5', 'Yes'),
        @('T001 Brace-Batch ends', 'E3', 'HSS3X3X1/4'), @('T001 Brace-Batch ends', 'F3', 'A500'), @('T001 Brace-Batch ends', 'G3', 'Yes'), @('T001 Brace-Batch ends', 'H3', 48))
    $o = Invoke-CfCli check -Workbook $w5
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like 'check *4 of 4 connection calcs are ready: 0 error(s)*' }).Count -eq 1) ($o -join "`n")
    # the calcs: a connection of a table template is one calc with a row a beam end; the second connection at an end
    # has an id of its own, the beam end's with its place
    $calcs = @{}
    foreach ($c in [CalcFlow.Csv]::ReadTable((Join-Path $p5 'calcflow/plan/calcs.csv'))) { $calcs[$c['Calc']] = (@($c['Connections'] -split ' ' | Sort-Object) -join ' ') }
    Assert-Equal "$($calcs['CL-1']) | $($calcs['CL-2']) | $($calcs['BR-1'])" 'J2-M2A J5-M5B | J5-M5B.2 | J1-M4A J2-M2A.2'
    $cases = @([CalcFlow.Csv]::ReadTable((Join-Path $p5 'calcflow/plan/cases.csv')))
    $cell = { param($calc, $row, $at) @($cases | Where-Object { $_['Calc'] -eq $calc -and $_['Row'] -eq "$row" -and $_['Cell'] -eq $at })[0]['Value'] }
    # the second clip at beam 5: its own row of the tab of beam ends, not the first clip's
    Assert-Equal "$(& $cell 'CL-2' 1 'A9') $(& $cell 'CL-2' 1 'B9') $(& $cell 'CL-2' 1 'C9') | $(& $cell 'CL-1' 4 'A9') $(& $cell 'CL-1' 4 'B9') $(& $cell 'CL-1' 4 'C9')" 'Yes 5 5 | No 5 5'
    # the brace: a row a beam end, each with what was typed for that beam end
    $br = @($cases | Where-Object { $_['Calc'] -eq 'BR-1' -and $_['Cell'] -like 'A*' } | Sort-Object { [int]$_['Row'] } | ForEach-Object { "$($_['Connection'])=$($_['Value'])" })
    Assert-Equal ($br -join ' ') 'J1-M4A=HSS4X4X1/4 J2-M2A.2=HSS3X3X1/4'
    # a refresh keeps each row with its connection
    $o = Invoke-CfCli refresh -Workbook $w5 -NoWait -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($w5)
    Assert-Equal (@($b.TableRows('tblEnds2') | ForEach-Object { "$($_['Beam'])$($_['End'])=$($_['Connection']):$($_['Stiffened?'])" }) -join ' ') '2I=CL-1:Yes 5J=CL-1:No 5J=CL-2:Yes'
    Assert-Equal (@($b.TableRows('tblEnds1') | ForEach-Object { "$($_['Beam'])$($_['End'])=$($_['Connection']):$($_['Shape'])" }) -join ' ') '2I=BR-1:HSS3X3X1/4 4I=BR-1:HSS4X4X1/4'
    Assert-Equal ([CalcFlow.XlsxCheck]::Tables($w5) + [CalcFlow.XlsxCheck]::Validations($w5)).Count 0
}

Test 'Loads = Largest and smallest of each force: a table gets two rows a beam end, the maxima and the minima, said as MAX and MIN' {
    $p6 = Join-Path $dir 'proj-two-rows'
    Copy-Item -LiteralPath $proj -Destination $p6 -Recurse
    $w6 = Join-Path $p6 'CalcFlow.xlsx'
    Set-Cells $w6 @(, @('Setup Templates', "$loadsCol$braceRow", 'Largest and smallest of each force'))
    $o = Invoke-CfCli check -Workbook $w6
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $d = @([CalcFlow.Csv]::ReadTable((Join-Path $p6 'calcflow/plan/demands.csv')) | Where-Object { $_['Calc'] -eq 'BR-1' })
    Assert-Equal (@($d | ForEach-Object { "$($_['Row']) $($_['LC']) $($_['Mode'])" }) -join ' | ') '1 MAX minmax_envelope | 2 MIN minmax_envelope'
    foreach ($f in 'Fx (kip)', 'Fy (kip)', 'Fz (kip)', 'Mx (kip-in)', 'My (kip-in)', 'Mz (kip-in)') { Assert-True ([double]$d[0][$f] -ge [double]$d[1][$f]) "$f`: the first row holds the largest, the second the smallest" }
    Assert-Match $d[0]['Note'] '^the largest of each force, not concurrent: '
    # the one-row rule on the same project, for comparison: its value of each force is one of the two
    $one = @([CalcFlow.Csv]::ReadTable((Join-Path $proj 'calcflow/plan/demands.csv')) | Where-Object { $_['Calc'] -eq 'BR-1' })
    Assert-Equal "$($one.Count) $($one[0]['LC'])" '1 ENV'
    foreach ($f in 'Fx (kip)', 'Mz (kip-in)') { Assert-True (@([double]$d[0][$f], [double]$d[1][$f]) -contains [double]$one[0][$f]) "$f of the one row is the maximum or the minimum" }
    # a name that is no rule is still said
    Set-Cells $w6 @(, @('Setup Templates', "$loadsCol$braceRow", 'Biggest'))
    $o = Invoke-CfCli check -Workbook $w6
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Match ($o -join "`n") "Loads is Envelope, All cases, Largest of each force or Largest and smallest of each force \(got 'Biggest'\)"
}

Test 'what fills a column of the template''s table is said on its tab: check reads the Source and Unit rows there, and Refresh repeats them on Setup Templates' {
    $p2 = Join-Path $dir 'proj-source'
    Copy-Item -LiteralPath $proj -Destination $p2 -Recurse
    $w2 = Join-Path $p2 'CalcFlow.xlsx'
    $b = [CalcFlow.Xlsx]::Read($w2)
    $fz = Get-Col $b 'T002 Clip-Batch' 'FZ (kip)' 5; $st = Get-Col $b 'T002 Clip-Batch' 'Stiffened?' 5; $nd = Get-Col $b 'T002 Clip-Batch' 'Node #' 5; $fx = Get-Col $b 'T002 Clip-Batch' 'FX (kip)' 5
    # a column left to the template, and the one typed per beam end no longer typed
    Set-Cells $w2 @(@('T002 Clip-Batch', "${fz}2", "Template's own value"), @('T002 Clip-Batch', "${st}2", "Template's own value"))
    $o = Invoke-CfCli check -Workbook $w2
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $cases = @([CalcFlow.Csv]::ReadTable((Join-Path $p2 'calcflow/plan/cases.csv')) | Where-Object { $_['Calc'] -eq 'CL-1' -and $_['Row'] -eq '1' })
    Assert-Equal (@($cases | ForEach-Object { $_['Cell'] } | Sort-Object) -join ' ') 'B9 C9 D9 E9 G9 H9 I9' 'neither A9 (was typed per beam end) nor F9 (Fz) is written'
    # a Source that is not a choice, and a force with no unit: said on the tab, by the column's heading
    Set-Cells $w2 @(@('T002 Clip-Batch', "${nd}2", 'Nonsense'), @('T002 Clip-Batch', "${fx}3", ''))
    $o = Invoke-CfCli check -Workbook $w2
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Match ($o -join "`n") "\[fix  \] T002 Clip-Batch: column 'Node #' is a column of the template's table: its Source is one of Typed per beam end, Typed here, Template's own value, Beam number"
    Assert-Match ($o -join "`n") "\[fix  \] T002 Clip-Batch: column 'FX \(kip\)' takes Fx: give its unit in the Unit row"
    # a refresh keeps the tab's rows and writes them again on Setup Templates; the tab of beam ends is gone with its last column
    Set-Cells $w2 @(@('T002 Clip-Batch', "${nd}2", 'Node'), @('T002 Clip-Batch', "${fx}3", 'kN'))
    $o = Invoke-CfCli refresh -Workbook $w2 -NoWait -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($w2)
    $c = @($b.TableRows('tblConfigTemplates') | Where-Object { $_['Template'] -eq 'T002 Clip-Batch' })[0]
    Assert-Equal "$($c['Load table columns'])|$($c['Force unit'])|$($c['Moment unit'])|$($c['Beam ends tab'])" '-, Beam, Node, Fx, Fy, -, Mx, My, Mz|kN|kip-in|'
    Assert-Equal (& $headsOf $b 'T002 Clip-Batch') "Girder<Typed here | Post<Typed here | Stiffened?<Template's own value | Beam #<Beam number | Node #<Node | FX (kip)<Fx | FY (kip)<Fy | FZ (kip)<Template's own value | MX (kip-in)<Mx | MY (kip-in)<My | MZ (kip-in)<Mz"
    Assert-True ($b.Sheet('T002 Clip-Batch ends') -eq $null) 'no column is typed per beam end any more'
    Assert-Equal ([CalcFlow.XlsxCheck]::Tables($w2) + [CalcFlow.XlsxCheck]::Validations($w2)).Count 0
    # a column turned to typed per beam end: check asks for the refresh that gives it its column on the tab of beam ends
    Set-Cells $w2 @(, @('T001 Brace-Batch', ((Get-Col $b 'T001 Brace-Batch' 'Member #' 5) + '2'), 'Typed per beam end'))
    $o = Invoke-CfCli check -Workbook $w2
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Match ($o -join "`n") "\[fix  \] T001 Brace-Batch ends: template T001 Brace-Batch now has 'Member #' typed per beam end, and this tab has no column for it yet: run Refresh"
}

Test 'a column of the template''s table can be typed once per connection: with Source = Typed here, the connection''s value goes on every row of its table' {
    $p4 = Join-Path $dir 'proj-connection'
    Copy-Item -LiteralPath $proj -Destination $p4 -Recurse
    $w4 = Join-Path $p4 'CalcFlow.xlsx'
    $b = [CalcFlow.Xlsx]::Read($w4)
    $g = Get-Col $b 'T001 Brace-Batch' 'Grade' 5
    # the grade was typed per beam end (A500 at beam 4); now it is the mark's
    Set-Cells $w4 @(@('T001 Brace-Batch', "${g}2", 'Typed here'), @('T001 Brace-Batch', "${g}6", 'A36'))
    $o = Invoke-CfCli check -Workbook $w4
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $br = { @([CalcFlow.Csv]::ReadTable((Join-Path $p4 'calcflow/plan/cases.csv')) | Where-Object { $_['Calc'] -eq 'BR-1' } | Sort-Object { $_['Cell'] } | ForEach-Object { "$($_['Cell'])=$($_['Value'])" }) -join ' ' }
    Assert-Equal (& $br) 'A6=HSS4X4X1/4 B6=A36 C6=No D6=60 E6=4 F6=47.488'
    # a refresh keeps the mark's value, says the column as {Grade} on Setup Templates, and takes it off the tab of beam ends
    $o = Invoke-CfCli refresh -Workbook $w4 -NoWait -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($w4)
    Assert-Equal @($b.TableRows('tblConfigTemplates') | Where-Object { $_['Template'] -eq 'T001 Brace-Batch' })[0]['Load table columns'] '[Shape], {Grade}, [Slotted?], [Span (in)], Beam, Fx'
    $bt = $b.Sheet('T001 Brace-Batch'); $gi = @(1..20 | Where-Object { $bt.Text(4, $_) -eq 'Grade' })[0]
    Assert-Equal "$($bt.Text(1, $gi))|$($bt.Text(5, $gi))|$($bt.Text(5, 0))" 'Typed here|A36|BR-1'
    Assert-Equal (@(@($b.TableRows('tblEnds1'))[0].Keys | Where-Object { $_ -ne '__row' }) -join ',') 'Beam,End,Node,Connection,Shape,Slotted?,Span (in)'
    $o = Invoke-CfCli check -Workbook $w4
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $br) 'A6=HSS4X4X1/4 B6=A36 C6=No D6=60 E6=4 F6=47.488'
    Assert-Equal ([CalcFlow.XlsxCheck]::Tables($w4) + [CalcFlow.XlsxCheck]::Validations($w4)).Count 0
    # left blank for a mark: said, and the cells are left empty
    Set-Cells $w4 @(, @('T001 Brace-Batch', "${g}6", ''))
    $o = Invoke-CfCli check -Workbook $w4
    Assert-Match ($o -join "`n") "T001 Brace-Batch: connection BR-1: 'Grade' is blank, so its cells in the template's table are left empty"
}

Test 'a workbook saved before a tab showed its table: Refresh puts the columns on the tab as the Templates row had them' {
    $p3 = Join-Path $dir 'proj-before'
    Copy-Item -LiteralPath $proj -Destination $p3 -Recurse
    $w3 = Join-Path $p3 'CalcFlow.xlsx'
    $b = [CalcFlow.Xlsx]::Read($w3)
    # as such a workbook is: no table column known on Template Cells, and 'Load table columns' edited by hand
    $kind = Get-Col $b 'Template Cells' 'Kind' 2
    $cs = $b.Sheet('Template Cells'); $edits = @()
    for ($r = 2; $r -lt 80; $r++) { if ($cs.Text($r, 0) -eq 'T002 Clip-Batch' -and $cs.Text($r, 7) -eq 'load column') { $edits += , @('Template Cells', "$kind$($r + 1)", '') } }
    Assert-Equal $edits.Count 9
    $ts = $b.Sheet('Setup Templates'); $tr = @(2..12 | Where-Object { $ts.Text($_, 0) -eq 'T002 Clip-Batch' })[0] + 1
    $edits += , @('Setup Templates', ((Get-Col $b 'Setup Templates' 'Load table columns' 2) + $tr), '[Stiffened?], Beam, Node, Fx, Fy, -, Mx, My, Mz')
    $edits += , @('Setup Templates', ((Get-Col $b 'Setup Templates' 'Moment unit' 2) + $tr), 'kip-ft')
    Set-Cells $w3 $edits
    $o = Invoke-CfCli refresh -Workbook $w3 -NoWait -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($w3)
    Assert-Equal (& $headsOf $b 'T002 Clip-Batch') "Girder<Typed here | Post<Typed here | Stiffened?<Typed per beam end | Beam #<Beam number | Node #<Node | FX (kip)<Fx | FY (kip)<Fy | FZ (kip)<Template's own value | MX (kip-in)<Mx | MY (kip-in)<My | MZ (kip-in)<Mz"
    $cb = $b.Sheet('T002 Clip-Batch'); $mx = @(1..20 | Where-Object { $cb.Text(4, $_) -eq 'MX (kip-in)' })[0]
    Assert-Equal $cb.Text(2, $mx) 'kip-ft' 'the unit the Templates row had'
    Assert-Equal (@($b.TableRows('tblEnds2') | ForEach-Object { $_['Stiffened?'] }) -join ' ') 'Yes No' 'what was typed per beam end is kept'
    $o = Invoke-CfCli check -Workbook $w3
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
}

Test 'calcs: the ratios of every row come back, each beam end with its own' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    $o = Invoke-CfCli calcs -Workbook $wb -Engine libreoffice
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like 'run      3 calc steps: 3 OK, 0 invalid, 0 failed*' }).Count -eq 1) ($o -join "`n")
    $chk = { param($calc) @([CalcFlow.Csv]::ReadTable((Join-Path $proj "calcflow/data/results/${calc}__s1.checks.csv"))) }
    $cl = & $chk 'CL-1'
    $of = { param($rows, $check, $conn) [double]@($rows | Where-Object { $_['Check'] -eq $check -and $_['Connection'] -eq $conn })[0]['Max DCR'] }
    # shear ratio = |Fy| / 34.5, bolt ratio = |Fx| / 20, from the capacities sheet no input was made of
    Assert-Near (& $of $cl 'Shear ratio' 'J2-M2A') (3.731 / 34.5) 1e-9
    Assert-Near (& $of $cl 'Bolt ratio' 'J2-M2A') (37.312 / 20) 1e-9
    Assert-True ((& $of $cl 'Shear ratio' 'J5-M5B') -gt (& $of $cl 'Shear ratio' 'J2-M2A')) 'beam 5 has its own rows'
    Assert-Near ([double]@(& $chk 'BR-1')[0]['Max DCR']) (47.488 / 50) 1e-9
    Assert-Near ([double]@(& $chk 'PL-1')[0]['Max DCR']) (32.224 / (1 * 100)) 1e-9 'the thickness typed for the connection, 1 in place of 0.75'
    # the record of the clip: the rows written, the rest of the ten emptied
    $rec = [CalcFlow.TemplateBook]::Open((Join-Path (Join-Path $proj 'calcflow') @($cl)[0]['Record']))
    $s = $rec.Sheet('Clip')
    Assert-Equal "$($s.Get(8, 0).Value) $($s.Get(8, 1).Value) $($s.Get(11, 0).Value) $($s.Get(11, 1).Value)" 'Yes 2 No 5'
    Assert-True ($s.Get(14, 1) -eq $null -or $s.Get(14, 1).IsEmpty) 'the seventh row is empty'
    # the filled-in copies sit beside the workbook, under the .anl's name, each named by its template and its mark;
    # only workbooks are there (their stamps stay in the work folder)
    $filled = Join-Path $proj 'FilledInCalcs'
    Assert-Equal (@(Get-ChildItem -LiteralPath $filled | ForEach-Object { $_.Name } | Sort-Object) -join ' | ') 'T001 Brace-Batch_BR-1.xlsx | T002 Clip-Batch_CL-1.xlsx | T003 Plate_PL-1.xlsx'
    Assert-True (Test-Path -LiteralPath (Join-Path $proj 'calcflow/records/frame-demo/CL-1/s1.calcflow.json')) 'the stamp of the clip'
}

# ---- a library of more than twenty calc sheets: a template's tab is made when a mark uses it
$big = Join-Path $dir 'big-library'
New-Item -ItemType Directory -Force -Path $big | Out-Null
foreach ($i in 1..22) {
    $s = New-Object CalcFlow.XOutSheet 'Calc'
    Put $s 'A2' 'Width (in)'; Put $s 'B2' $i $yellow
    Put $s 'A3' 'Fx (kip)'; Put $s 'B3' 1 $yellow
    Put $s 'A5' 'Governing DCR'; Put $s 'B5' (New-Object CalcFlow.XFormula 'ABS(B3)/(B2*10)', '0')
    [CalcFlow.XlsxWriter]::Write((Join-Path $big ('T{0:00}.xlsx' -f $i)), [CalcFlow.XOutSheet[]]@($s), $null)
}
# and one more that is nothing but a table of rows the tool writes (the brace table again, under another name)
Copy-Item -LiteralPath $bracePath -Destination (Join-Path $big 'Z Braces.xlsx')
$projBig = Join-Path $dir 'proj-big'
$oBig = Invoke-CfCli new -Out $projBig -Anl $fixtureAnl -Templates $big
$bigExit = $LASTEXITCODE
$wbBig = Join-Path $projBig 'CalcFlow.xlsx'

Test 'a large library: every template is listed, and a tab is made only for the ones a connection uses' {
    Assert-Equal $bigExit 0 ($oBig -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wbBig)
    Assert-Equal @($b.TableRows('tblConfigTemplates')).Count 23
    Assert-Equal (@($b.Sheets | ForEach-Object { $_.Name }) -join '|') 'Start|1 Connections|2 Beam ends|3 Load cases|Setup Templates|Setup Results|Setup Sign maps|Help|Template Sheets|Template Cells'
    Assert-Match @($b.TableRows('tblTemplateSheets'))[4]['Says'] '^A calc of its own, with no tab yet: it is made when a connection on 1 Connections uses template T005 T05\.'
    Assert-True (@($oBig | Where-Object { $_ -like 'sheets *23 sheets in the template workbooks: 0 with a calc tab, 23 whose tab is made when a connection on 1 Connections uses the template*' }).Count -eq 1) ($oBig -join "`n")
    Assert-True (@($oBig | Where-Object { $_ -like 'inputs *23 template workbook(s) read from their coloured cells, 0 with none*' }).Count -eq 1) ($oBig -join "`n")
    # a mark on a template with no tab yet: check says what to do, and Refresh makes the tab
    Set-Cells $wbBig @(@('1 Connections', 'A3', 'M-5'), @('1 Connections', 'B3', 'T005 T05'), @('2 Beam ends', 'H4', 'M-5'))
    $o = Invoke-CfCli check -Workbook $wbBig
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Match ($o -join "`n") '\[fix  \] 1 Connections: connection M-5 uses template T005 T05, which has no tab yet: run Refresh to make it'
    $o = Invoke-CfCli refresh -Workbook $wbBig -NoWait -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wbBig)
    Assert-Equal (@($b.Sheets | ForEach-Object { $_.Name }) -join '|') 'Start|1 Connections|2 Beam ends|3 Load cases|Setup Templates|Setup Results|Setup Sign maps|T005 T05|Help|Template Sheets|Template Cells'
    Assert-Equal (& $headsOf $b 'T005 T05') 'Width (in)<Typed here | Fx (kip)<Fx' 'a lone yellow cell headed Fx takes the force'
    Assert-Equal (@($b.TableRows('tblConfigOutputs') | ForEach-Object { "$($_['Template']):$($_['Result']):$($_['Use'])" }) -join ' ') 'T005 T05:Governing DCR:Y'
    # the mark gets its row, and the calc is ready: one template of the twenty-two in play
    Set-Cells $wbBig @(@('T005 T05', 'A6', 'M-5'), @('T005 T05', ((Get-Col $b 'T005 T05' 'Width (in)' 5) + '6'), 8))
    $o = Invoke-CfCli check -Workbook $wbBig
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like 'check *1 of 1 connection calcs are ready: 0 error(s)*' }).Count -eq 1) ($o -join "`n")
    # a template that is nothing but a table of rows the tool writes: the tab made for it shows the table's headings
    # and what fills each, and says in its first words what it is (it was a tab with the one column Connection)
    Set-Cells $wbBig @(@('1 Connections', 'A4', 'ZB-1'), @('1 Connections', 'B4', 'T023 Z-Braces'))
    $o = Invoke-CfCli refresh -Workbook $wbBig -NoWait -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wbBig)
    Assert-Equal (@($b.Sheets | ForEach-Object { $_.Name }) -join '|') 'Start|1 Connections|2 Beam ends|3 Load cases|Setup Templates|Setup Results|Setup Sign maps|T005 T05|T023 Z-Braces|T023 Z-Braces ends|Help|Template Sheets|Template Cells'
    Assert-Equal (& $headsOf $b 'T023 Z-Braces') 'Shape<Typed per beam end | Grade<Typed per beam end | Slotted?<Typed per beam end | Span (in)<Typed per beam end | Member #<Beam number | Axial (kip)<Fx'
    Assert-Match @($b.TableRows('tblHelp') | Where-Object { $_['Tab'] -eq 'T023 Z-Braces' })[0]['In full'] '^This template is a table of load rows: a connection is ONE copy of it, and the tool writes a row for each beam end that calls the connection'
    Assert-Match @($b.TableRows('tblTemplateSheets') | Where-Object { $_['File'] -eq 'Z Braces.xlsx' })[0]['Says'] 'It is a table of load rows \(from A6, 3 rows\)'
}

Test 'a sheet on which no input is found any more keeps its tab, and the tab says so in its first words; so does the refresh' {
    $el = Join-Path $dir 'pair-library'
    New-Item -ItemType Directory -Force -Path $el | Out-Null
    $pair = { param($fill)
        $sheets = @()
        foreach ($n in 'First', 'Second') {
            $s = New-Object CalcFlow.XOutSheet $n
            $st = $yellow; if ($n -eq 'Second' -and -not $fill) { $st = $null }
            Put $s 'A2' 'Width (in)'; Put $s 'B2' 4 $st
            Put $s 'A3' 'Fx (kip)'; Put $s 'B3' 1 $st
            Put $s 'A5' 'Governing DCR'; Put $s 'B5' (New-Object CalcFlow.XFormula 'ABS(B3)/(B2*10)', '0')
            $sheets += $s
        }
        [CalcFlow.XlsxWriter]::Write((Join-Path $el 'Pair.xlsx'), [CalcFlow.XOutSheet[]]$sheets, $null)
    }
    & $pair $true
    $pp = Join-Path $dir 'proj-pair'
    $o = Invoke-CfCli new -Out $pp -Anl $fixtureAnl -Templates $el
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $w = Join-Path $pp 'CalcFlow.xlsx'
    Assert-Equal (& $headsOf ([CalcFlow.Xlsx]::Read($w)) 'T002 Pair Second') 'Width (in)<Typed here | Fx (kip)<Fx'
    # the second sheet loses its fill in the template
    & $pair $false
    $o = Invoke-CfCli refresh -Workbook $w -NoWait -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Match ($o -join "`n") '\[note \] tab T002 Pair Second: no input was found on sheet Second of Pair\.xlsx \(no cell with the input fill that holds a typed value\), so the tab has no column'
    $b = [CalcFlow.Xlsx]::Read($w)
    Assert-Equal (& $headsOf $b 'T002 Pair Second') ''
    Assert-Match $b.Sheet('T002 Pair Second').Text(0, 0) '^NO INPUT WAS FOUND on this sheet of the template'
    Assert-Equal (& $headsOf $b 'T001 Pair First') 'Width (in)<Typed here | Fx (kip)<Fx'
}

# ---- what a cell still needs, shown by its colour as things are chosen (cs\Needs.cs): every rule's formula is
# calculated by LibreOffice for the first cell of its range, in the finished project and in copies with things missing
Test 'the colours of what is still needed: no rule fires in a finished project, and each fires for the choice it watches' {
    $nd = Join-Path $dir 'needs'
    New-Item -ItemType Directory -Force -Path $nd | Out-Null
    $v0 = Join-Path $nd 'done.xlsx'; $v1 = Join-Path $nd 'missing.xlsx'; $v2 = Join-Path $nd 'no-connection.xlsx'; $v3 = Join-Path $nd 'no-template.xlsx'; $v4 = Join-Path $nd 'no-tab.xlsx'
    Copy-Item -LiteralPath $wb -Destination $v0
    $b = [CalcFlow.Xlsx]::Read($wb)
    Assert-Equal ([CalcFlow.XlsxCheck]::FormatRules($wb)).Count 0
    $folder = @(0..40 | Where-Object { $b.Sheet('Start').Text($_, 0) -eq 'Templates folder' })[0] + 1
    $own = "Template's own value"
    # 1. things missing or misplaced, each at the first cell of a rule's range
    # (the first connection of 1 Connections, which is in the order of the names, is BR-1: named a second time)
    Save-Cells $wb $v1 @(
        @('1 Connections', 'A6', 'BR-1'), @('1 Connections', 'B6', 'T001 Brace-Batch'), @('2 Beam ends', 'H3', 'ZZ-9'),
        @('T002 Clip-Batch', 'B2', $own), @('T002 Clip-Batch', 'D2', 'Typed here'), @('T002 Clip-Batch', 'D6', ''), @('T002 Clip-Batch', 'A6', 'BR-1'), @('T002 Clip-Batch', 'A7', 'BR-1'),
        @('T001 Brace-Batch', 'B2', 'Fx'), @('T001 Brace-Batch', 'B3', ''), @('T001 Brace-Batch', 'F2', 'Typed per beam end'), @('T001 Brace-Batch', 'A6', ''), @('T001 Brace-Batch', 'B6', 'x'), @('T001 Brace-Batch ends', 'E3', ''),
        @('Setup Results', 'B3', 'N'), @('Setup Templates', ((Get-Col $b 'Setup Templates' 'Max rows' 2) + '3'), ''),
        @('3 Load cases', 'D3', 'N'), @('3 Load cases', 'D4', 'N'), @('3 Load cases', 'D5', 'N'), @('3 Load cases', 'D6', 'N'), @('3 Load cases', 'D7', 'N'), @('3 Load cases', 'D8', 'N'), @('3 Load cases', 'D9', 'N'), @('3 Load cases', 'D10', 'N'))
    # 2. a template with no mark named, a template that is not one, a health result with nothing to equal, no templates folder
    Save-Cells $wb $v2 @(@('1 Connections', 'A3', ''), @('1 Connections', 'B3', 'Nope'), @('Setup Results', 'D3', 'health'), @('Setup Results', 'E3', ''), @('Start', "B$folder", ''))
    # 3. a mark with no template
    Save-Cells $wb $v3 @(, @('1 Connections', 'B3', ''))
    # 4. in the large library: a mark whose template has no tab yet
    Save-Cells $wbBig $v4 @(, @('1 Connections', 'B3', 'T007 T07'))
    $got = Get-CfFormatValues @($v0, $v1, $v2, $v3, $v4) $nd
    if ($null -eq $got) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    $odd = @($got | Where-Object { $_.Value -ne 'TRUE' -and $_.Value -ne 'FALSE' } | ForEach-Object { "$($_.File) $($_.Tab)!$($_.Range): '$($_.Value)' from $($_.Formula)" })
    Assert-Equal ($odd -join "`n") '' 'every formula calculates to TRUE or FALSE'
    Assert-True (@($got | Where-Object { $_.File -eq 'done.xlsx' }).Count -ge 30) 'the rules were found'
    # a finished project: nothing is asked for; the only rules that hold are the ones that grey a cell not read
    $on = { param($file) @($got | Where-Object { $_.File -eq $file -and $_.Value -eq 'TRUE' } | ForEach-Object { "$($_.Tab)!$($_.Range) $($_.Formula)" } | Sort-Object) }
    $asks = { param($file) @(& $on $file | Where-Object { $_ -notlike '*<>"Typed here")' }) }
    Assert-Equal ((& $asks 'done.xlsx') -join "`n") ''
    Assert-Equal ((& $on 'done.xlsx') -join "`n") ((@(
        'T001 Brace-Batch!B6:G2000 AND($A6<>"",B$2<>"Typed here")', 'T002 Clip-Batch!D6:L2000 AND($A6<>"",D$2<>"Typed here")', 'T003 Plate!L6:O2000 AND($A6<>"",L$2<>"Typed here")') | Sort-Object) -join "`n")
    Assert-Equal ((& $on 'missing.xlsx') -join "`n") ((@(
        'T001 Brace-Batch ends!E3:H2000 AND($A3<>"",E3="")',
        'T001 Brace-Batch!A6:A2000 AND($A6="",COUNTA($B6:$ZZ6)>0)',
        'T001 Brace-Batch!B3:G3 AND(B3="",OR(B2="Fx",B2="Fy",B2="Fz",B2="Mx",B2="My",B2="Mz"))',
        'T001 Brace-Batch!F2 AND(F2="Typed per beam end",ISERROR(MATCH(F5,INDIRECT("''T001 Brace-Batch ends''!$2:$2"),0)))',
        'T002 Clip-Batch!A6:A2000 AND($A6<>"",COUNTIF($A$6:$A$2000,$A6)>1)',
        'T002 Clip-Batch!A6:A2000 AND($A6<>"",COUNTIFS(INDIRECT("''1 Connections''!$A$3:$A$2000"),$A6,INDIRECT("''1 Connections''!$B$3:$B$2000"),"T002 Clip-Batch")=0)',
        'T002 Clip-Batch!B6:C2000 AND($A6<>"",B$2<>"",B$2<>"Typed here")',
        'T002 Clip-Batch!D6:L2000 AND($A6<>"",D$2="Typed here")',
        'T002 Clip-Batch!D6:L2000 AND($A6<>"",D6="",D$2="Typed here")',
        '1 Connections!A3:A2000 AND($A3<>"",$B3<>"",IFERROR(COUNTIF(INDIRECT("''"&$B3&"''!$A$6:$A$2000"),$A3),1)=0)',
        '1 Connections!A3:A2000 AND($A3<>"",COUNTIF($A$3:$A$2000,$A3)>1)',
        '3 Load cases!D3:D2000 AND($A3<>"",COUNTIF($D$3:$D$2000,"Y*")=0)',
        '2 Beam ends!H3:M2000 AND(H3<>"",COUNTIF(INDIRECT("''1 Connections''!$A$3:$A$2000"),H3)=0)',
        'Setup Results!B3:B2000 AND($A3<>"",COUNTIFS($A$3:$A$2000,$A3,$B$3:$B$2000,"Y*")=0,COUNTIF(INDIRECT("''1 Connections''!$B$3:$B$2000"),$A3)>0)',
        'T003 Plate!L6:O2000 AND($A6<>"",L$2<>"Typed here")',
        'Setup Templates!M3:M2000 AND($K3<>"",M3="")') | Sort-Object) -join "`n")
    # (the row of BR-1, the first connection, on its template's tab turns red with it: BR-1 is no longer a mark of that template)
    $orphan = 'T001 Brace-Batch!A6:A2000 AND($A6<>"",COUNTIFS(INDIRECT("''1 Connections''!$A$3:$A$2000"),$A6,INDIRECT("''1 Connections''!$B$3:$B$2000"),"T001 Brace-Batch")=0)'
    Assert-Equal ((& $asks 'no-connection.xlsx') -join "`n") ((@(
        $orphan,
        '1 Connections!A3:A2000 AND($A3="",$B3<>"")',
        '1 Connections!B3:B2000 AND($B3<>"",COUNTIF(INDIRECT("''Setup Templates''!$A$3:$A$2000"),$B3)=0)',
        '1 Connections!B3:B2000 AND($B3<>"",ISERROR(INDIRECT("''"&$B3&"''!A1")))',
        'Setup Results!E3:E2000 AND(LEFT($B3,1)="Y",$D3="health",E3="")',
        "Start!B$folder B$folder=`"`"") | Sort-Object) -join "`n")
    Assert-Equal ((& $asks 'no-template.xlsx') -join "`n") ((@($orphan, '1 Connections!B3:B2000 AND($A3<>"",$B3="")') | Sort-Object) -join "`n")
    # a template that is on the Setup Templates tab and has no tab of its own yet: the one rule that waits for Refresh
    Assert-Equal (@(& $asks 'no-tab.xlsx' | Where-Object { $_ -like '1 Connections!*' }) -join "`n") '1 Connections!B3:B2000 AND($B3<>"",ISERROR(INDIRECT("''"&$B3&"''!A1")))'
}

Test 'a library with inputs of another colour: the fill is given once, kept on the Start tab, used again by a refresh, and the yellow cells stay inputs' {
    $blueLib = Join-Path $dir 'blue-library'
    New-Item -ItemType Directory -Force -Path $blueLib | Out-Null
    Copy-Item -LiteralPath $platePath -Destination $blueLib
    $pb = Join-Path $dir 'proj-blue'
    $o = Invoke-CfCli new -Out $pb -Anl $fixtureAnl -Templates $blueLib -InputFill ddebf7
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $w = Join-Path $pb 'CalcFlow.xlsx'
    Assert-Equal ([CalcFlow.EngineerWorkbook]::Settings($w))['Input fill'] 'DDEBF7'
    $both = "Factor<Typed here | Bolt pattern<Typed here | Mark<Typed here | Joint<Node | Face<Typed here | left (in)<Typed here | right (in)<Typed here | t<Typed here | d<Typed here | Fy<Typed here | Twice t<Template's own value | LC<Load case | Fx (kip)<Fx | Fy (kip)<Fy | Mz (kip-ft)<Mz"
    Assert-Equal (& $headsOf ([CalcFlow.Xlsx]::Read($w)) 'T001 Plate') $both 'the blue cell, and the yellow ones with it'
    $o = Invoke-CfCli refresh -Workbook $w -NoWait -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $headsOf ([CalcFlow.Xlsx]::Read($w)) 'T001 Plate') $both
    # the fills found are listed beside each sheet, the ones taken as inputs marked
    $found = @([CalcFlow.Xlsx]::Read($w).TableRows('tblTemplateSheets') | Where-Object { $_['Sheet'] -eq 'Pattern' })[0]['Fills found']
    Assert-Match $found '(^|; )DDEBF7 x1 \(inputs\)(;|$)' $found
    Assert-Match $found 'x\d+ \(inputs\); ' 'the yellow ones too'
    $o = Invoke-CfCli new -Out (Join-Path $dir 'proj-bad') -Anl $fixtureAnl -Templates $blueLib -InputFill blue
    Assert-Equal $LASTEXITCODE 2 ($o -join "`n")
    Assert-Match ($o -join "`n") "Input fill: 'blue' is not a fill colour: give it as six hex digits"
}

# ---- a label the template works out (which failure mode governs for the section typed): made-up calcs, one with a
# single result beside such a label, one with such labels as the headings over the ratio columns of a table
$labLib = Join-Path $dir 'label-library'
New-Item -ItemType Directory -Force -Path $labLib | Out-Null
# $Wide: whether the template was saved reading its "wide" texts; $Other: another formula in one heading
function New-LabelTemplates([bool]$Wide, [bool]$Other) {
    $w = 4; if ($Wide) { $w = 8 }
    $pick = { param($a, $b) if ($Wide) { $a } else { $b } }
    $one = New-Object CalcFlow.XOutSheet 'Calc'
    Put $one 'A2' 'Width (in)'; Put $one 'B2' $w $yellow
    Put $one 'A3' 'Fx (kip)'; Put $one 'B3' 1 $yellow
    Put $one 'A5' (New-Object CalcFlow.XFormula 'IF(B2>5,"Wide mode ratio","Narrow mode ratio")', (& $pick 'Wide mode ratio' 'Narrow mode ratio'))
    Put $one 'B5' (New-Object CalcFlow.XFormula 'ABS(B3)/(B2*10)', '0')
    [CalcFlow.XlsxWriter]::Write((Join-Path $labLib 'Mode Calc.xlsx'), [CalcFlow.XOutSheet[]]@($one), $null)
    $t = New-Object CalcFlow.XOutSheet 'Modes'
    Put $t 'G1' 'Width (in)'; Put $t 'H1' $w $yellow
    Put $t 'A5' 'Member #'; Put $t 'B5' 'Axial (kip)'
    Merge $t 'C4:D4' 'Interaction ratios'
    $first = 'IF($H$1>5,"Wide mode","Narrow mode")'; if ($Other) { $first = 'IF($H$1>6,"Wide mode","Narrow mode")' }
    Put $t 'C5' (New-Object CalcFlow.XFormula $first, (& $pick 'Wide mode' 'Narrow mode'))
    Put $t 'D5' (New-Object CalcFlow.XFormula 'IF($H$1>5,"Long mode","Short mode")', (& $pick 'Long mode' 'Short mode'))
    Put $t 'E5' (New-Object CalcFlow.XFormula 'IF($H$1>5,"Stress A (ksi)","Stress B (ksi)")', (& $pick 'Stress A (ksi)' 'Stress B (ksi)'))
    Fill $t 'A6' 'B8' $yellow
    Put $t 'A6' 6 $yellow; Put $t 'B6' 8 $yellow
    foreach ($r in 6..8) {
        Put $t "C$r" (New-Object CalcFlow.XFormula "IF(A$r=`"`",`"`",ABS(B$r)/(`$H`$1*10))", '')
        Put $t "D$r" (New-Object CalcFlow.XFormula "IF(A$r=`"`",`"`",ABS(B$r)/(`$H`$1*20))", '')
        Put $t "E$r" (New-Object CalcFlow.XFormula "IF(A$r=`"`",`"`",ABS(B$r)/`$H`$1)", '')
    }
    [CalcFlow.XlsxWriter]::Write((Join-Path $labLib 'Mode Table.xlsx'), [CalcFlow.XOutSheet[]]@($t), $null)
}
New-LabelTemplates $false $false
$projLab = Join-Path $dir 'proj-labels'
$oLab = Invoke-CfCli new -Out $projLab -Anl $fixtureAnl -Templates $labLib
$labExit = $LASTEXITCODE
$wbLab = Join-Path $projLab 'CalcFlow.xlsx'
$outsOf = { param($file) @([CalcFlow.Xlsx]::Read($file).TableRows('tblConfigOutputs') | ForEach-Object { "$($_['Template']): $($_['Result']) [$($_['Kind']), use=$($_['Use']), check=$($_['Check'])] $($_['Cell']) <- $($_['Label cell']) $($_['Label'])" }) }

Test 'a label the template works out: the result beside it is found and the label is not taken for one; it is called by fixed text or its cell, and guarded by the label''s formula' {
    Assert-Equal $labExit 0 ($oLab -join "`n")
    Assert-Equal ((& $outsOf $wbLab) -join "`n") (@(
        'T001 Mode-Calc: Result B5 [dcr, use=, check=] B5 <- A5 formula: IF(B2>5,"Wide mode ratio","Narrow mode ratio")',
        'T002 Mode-Table: Interaction ratios (C6) [dcr, use=Y, check=Interaction ratios (C6)] C6 <- C5 formula: IF($H$1>5,"Wide mode","Narrow mode")',
        'T002 Mode-Table: Interaction ratios (D6) [dcr, use=Y, check=Interaction ratios (D6)] D6 <- D5 formula: IF($H$1>5,"Long mode","Short mode")',
        'T002 Mode-Table: Result E6 [value, use=, check=] E6 <- E5 formula: IF($H$1>5,"Stress A (ksi)","Stress B (ksi)")') -join "`n")
    Assert-Equal ([CalcFlow.XlsxCheck]::Tables($wbLab) + [CalcFlow.XlsxCheck]::Validations($wbLab) + [CalcFlow.XlsxCheck]::FormatRules($wbLab)).Count 0
}

Test 'such a label holds when the template is saved again reading another text, and fails when its formula changes' {
    Set-Cells $wbLab @(@('1 Connections', 'A3', 'MT-1'), @('1 Connections', 'B3', 'T002 Mode-Table'), @('2 Beam ends', 'H4', 'MT-1'), @('T002 Mode-Table', 'A6', 'MT-1'))
    $o = Invoke-CfCli check -Workbook $wbLab
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    # the same template, saved while it showed the other failure modes: every heading reads otherwise now
    New-LabelTemplates $true $false
    $o = Invoke-CfCli refresh -Workbook $wbLab -NoWait -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Match ((& $outsOf $wbLab) -join "`n") 'T002 Mode-Table: Interaction ratios \(C6\) \[dcr, use=Y, check=Interaction ratios \(C6\)\] C6 <- C5 formula: IF\(\$H\$1>5,"Wide mode","Narrow mode"\)'
    $o = Invoke-CfCli check -Workbook $wbLab
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like '*GUARD*' }).Count -eq 0) ($o -join "`n")
    # the heading's formula is another: the layout is no longer the one the workbook was set up on
    New-LabelTemplates $true $true
    $o = Invoke-CfCli refresh -Workbook $wbLab -NoWait -NoOpen
    $o = Invoke-CfCli check -Workbook $wbLab
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Match ($o -join "`n") 'GUARD_MOVED.*output Modes!C6: its label Modes!C5 is calculated and now holds the formula =IF\(\$H\$1>6,"Wide mode","Narrow mode"\), the library expects =IF\(\$H\$1>5,"Wide mode","Narrow mode"\)'
}

Test 'a result saved under the text its label happened to read: Refresh checks it by the formula from then on and calls it by the fixed text' {
    New-LabelTemplates $false $false
    $pOld = Join-Path $dir 'proj-labels-old'
    $o = Invoke-CfCli new -Out $pOld -Anl $fixtureAnl -Templates $labLib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $wOld = Join-Path $pOld 'CalcFlow.xlsx'
    $b = [CalcFlow.Xlsx]::Read($wOld)
    $os = $b.Sheet('Setup Results'); $row = @(2..12 | Where-Object { $os.Text($_, 0) -eq 'T002 Mode-Table' -and $os.Text($_, 8) -eq 'C6' })[0] + 1
    # as a workbook made before this was: the label is its text, and the result and its check are named by it
    Set-Cells $wOld @(@('Setup Results', ((Get-Col $b 'Setup Results' 'Label' 2) + $row), 'Narrow mode'), @('Setup Results', ((Get-Col $b 'Setup Results' 'Result' 2) + $row), 'Narrow mode'), @('Setup Results', ((Get-Col $b 'Setup Results' 'Check' 2) + $row), 'Narrow mode'))
    $o = Invoke-CfCli refresh -Workbook $wOld -NoWait -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Match ($o -join "`n") "\[note \] Setup Results: T002 Mode-Table, 'Narrow mode': its label in the template is calculated, so it is checked by its formula from now on, and the result is called 'Interaction ratios \(C6\)'"
    Assert-Match ((& $outsOf $wOld) -join "`n") 'T002 Mode-Table: Interaction ratios \(C6\) \[dcr, use=Y, check=Interaction ratios \(C6\)\] C6 <- C5 formula: IF\(\$H\$1>5,"Wide mode","Narrow mode"\)'
}

# ---- one template file with several calc sheets, and two files whose sheets have the same names: each calc sheet is
# a template of its own, told apart by its ID. One sheet's name ends in a space, as a tab's name may.
$twinLib = Join-Path $dir 'twin-library'
New-Item -ItemType Directory -Force -Path $twinLib | Out-Null
foreach ($file in 'Detail A - Size One.xlsx', 'Detail A - Size Two.xlsx') {
    $sheets = @()
    foreach ($n in 'Variant Can Turn ', 'Variant Cannot Turn') {
        $s = New-Object CalcFlow.XOutSheet $n
        Put $s 'R16' 'Lever (in)'; Put $s 'S16' 12 $yellow
        $k = 0; foreach ($h in 'Beam #', 'Node #', 'Fx (kip)', 'Fy (kip)', 'Fz (kip)', 'Mx (kip-in)', 'My (kip-in)', 'Mz (kip-in)') { Put $s ([CalcFlow.Xlsx]::ColName($k) + '30') $h; $k++ }
        Put $s 'I30' 'Ratio'
        Fill $s 'A31' 'H35' $yellow
        Put $s 'A31' 7 $yellow; Put $s 'B31' 3 $yellow; Put $s 'C31' 5 $yellow
        foreach ($r in 31..35) { Put $s "I$r" (New-Object CalcFlow.XFormula "IF(A$r=`"`",`"`",ABS(C$r)/(`$S`$16*10))", '') }
        $sheets += $s
    }
    [CalcFlow.XlsxWriter]::Write((Join-Path $twinLib $file), [CalcFlow.XOutSheet[]]$sheets, $null)
}
$projTwin = Join-Path $dir 'proj-twin'
$oTwin = Invoke-CfCli new -Out $projTwin -Anl $fixtureAnl -Templates $twinLib
$twinExit = $LASTEXITCODE
$wbTwin = Join-Path $projTwin 'CalcFlow.xlsx'
$tplOf = { param($file) @([CalcFlow.Xlsx]::Read($file).TableRows('tblConfigTemplates') | ForEach-Object { "$($_['Template'])=$($_['ID'])/$($_['Short name'])/$($_['File'])/$($_['Sheet'])/$($_['Load table at'])" }) }
$loadHeads = 'Lever (in)<Typed here | Beam #<Beam number | Node #<Node | Fx (kip)<Fx | Fy (kip)<Fy | Fz (kip)<Fz | Mx (kip-in)<Mx | My (kip-in)<My | Mz (kip-in)<Mz'

Test 'each calc sheet of a template file is a template of its own: an ID and a short name, its own inputs, load table and results; a sheet named with a space at its end is found' {
    Assert-Equal $twinExit 0 ($oTwin -join "`n")
    Assert-Equal ((& $tplOf $wbTwin) -join "`n") (@(
        'T001 Variant Can Turn=T001/Variant Can Turn/Detail A - Size One.xlsx/Variant Can Turn/A31',
        'T002 Variant Cannot Turn=T002/Variant Cannot Turn/Detail A - Size One.xlsx/Variant Cannot Turn/A31',
        'T003 Variant Can Turn=T003/Variant Can Turn/Detail A - Size Two.xlsx/Variant Can Turn/A31',
        'T004 Variant Cannot Turn=T004/Variant Cannot Turn/Detail A - Size Two.xlsx/Variant Cannot Turn/A31') -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wbTwin)
    Assert-Equal (@($b.Sheets | ForEach-Object { $_.Name }) -join '|') 'Start|1 Connections|2 Beam ends|3 Load cases|Setup Templates|Setup Results|Setup Sign maps|T001 Variant Can Turn|T002 Variant Cannot Turn|T003 Variant Can Turn|T004 Variant Cannot Turn|Help|Template Sheets|Template Cells'
    # a tab holds its own sheet's input and table, and nothing of the sheet beside it
    foreach ($t in 'T001 Variant Can Turn', 'T002 Variant Cannot Turn', 'T004 Variant Cannot Turn') { Assert-Equal (& $headsOf $b $t) $loadHeads $t }
    # and reads back its own sheet's ratio only; each row says its file
    Assert-Equal (@($b.TableRows('tblConfigOutputs') | ForEach-Object { "$($_['Template'])|$($_['Sheet'])!$($_['Cell'])|$($_['Use'])|$($_['File'])" }) -join "`n") (@(
        'T001 Variant Can Turn|Variant Can Turn!I31|Y|Detail A - Size One.xlsx', 'T002 Variant Cannot Turn|Variant Cannot Turn!I31|Y|Detail A - Size One.xlsx',
        'T003 Variant Can Turn|Variant Can Turn!I31|Y|Detail A - Size Two.xlsx', 'T004 Variant Cannot Turn|Variant Cannot Turn!I31|Y|Detail A - Size Two.xlsx') -join "`n")
    Assert-Equal ([CalcFlow.XlsxCheck]::Tables($wbTwin) + [CalcFlow.XlsxCheck]::Validations($wbTwin) + [CalcFlow.XlsxCheck]::FormatRules($wbTwin)).Count 0
    # the sheet whose name ends in a space is written and read as that sheet
    Set-Cells $wbTwin @(@('1 Connections', 'A3', 'V-1'), @('1 Connections', 'B3', 'T001 Variant Can Turn'), @('2 Beam ends', 'H4', 'V-1'), @('T001 Variant Can Turn', 'A6', 'V-1'), @('T001 Variant Can Turn', 'B6', 14))
    $o = Invoke-CfCli check -Workbook $wbTwin
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like 'check *1 of 1 connection calcs are ready: 0 error(s)*' }).Count -eq 1) ($o -join "`n")
}

Test 'a template is renamed by its Short name: Refresh renames its tab and every row that names it, and keeps what was typed' {
    $b = [CalcFlow.Xlsx]::Read($wbTwin)
    Set-Cells $wbTwin @(, @('Setup Templates', ((Get-Col $b 'Setup Templates' 'Short name' 2) + '3'), 'Size 1 can turn'))
    $o = Invoke-CfCli refresh -Workbook $wbTwin -NoWait -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Match ($o -join "`n") '\[note \] template T001 Variant Can Turn is now T001 Size 1 can turn \(its short name on Setup Templates\): its tab and the rows that name it are renamed'
    Assert-True (@($o | Where-Object { $_ -like "*is not one of CalcFlow's*" }).Count -eq 0) ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wbTwin)
    Assert-Equal (& $tplOf $wbTwin)[0] 'T001 Size 1 can turn=T001/Size 1 can turn/Detail A - Size One.xlsx/Variant Can Turn/A31'
    Assert-True ($b.Sheet('T001 Variant Can Turn') -eq $null) 'the tab has its new name only'
    $s = $b.Sheet('T001 Size 1 can turn')
    Assert-Equal "$($s.Text(5, 0))|$($s.Text(5, 1))" 'V-1|14' 'the connection and its value are on the renamed tab'
    Assert-Equal @($b.TableRows('tblConnectionLib'))[0]['Template'] 'T001 Size 1 can turn'
    Assert-Equal @($b.TableRows('tblConfigOutputs'))[0]['Template'] 'T001 Size 1 can turn'
    $o = Invoke-CfCli check -Workbook $wbTwin
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    # a template added to the folder later takes the next number
    Copy-Item -LiteralPath $bracePath -Destination (Join-Path $twinLib 'Extra Braces.xlsx')
    $o = Invoke-CfCli refresh -Workbook $wbTwin -NoWait -NoOpen
    Assert-Match ($o -join "`n") 'new template: T005 Extra-Braces \(Extra Braces\.xlsx, sheet Braces\)'
    Remove-Item -LiteralPath (Join-Path $twinLib 'Extra Braces.xlsx')
}

# a part of a workbook rewritten as text (to make a workbook as an earlier version left it)
function Edit-ZipText([string]$Path, [string]$Part, [scriptblock]$Change) {
    Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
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

Test 'a workbook from before templates had IDs: Refresh numbers them, keeps each name as its short name, and the tabs and rows follow' {
    $pOld = Join-Path $dir 'proj-twin-old'
    $o = Invoke-CfCli new -Out $pOld -Anl $fixtureAnl -Templates $twinLib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $wOld = Join-Path $pOld 'CalcFlow.xlsx'
    $b = [CalcFlow.Xlsx]::Read($wOld)
    # as it was: tabs and templates named by their sheets (the second file's with a number), no ID, no short name
    $was = [ordered]@{ 'T001 Variant Can Turn' = 'Variant Can Turn'; 'T002 Variant Cannot Turn' = 'Variant Cannot Turn'; 'T003 Variant Can Turn' = 'Variant Can Turn 2'; 'T004 Variant Cannot Turn' = 'Variant Cannot Turn 2' }
    $idc = Get-Col $b 'Setup Templates' 'ID' 2; $snc = Get-Col $b 'Setup Templates' 'Short name' 2
    $edits = @(@('Setup Templates', "${idc}2", 'Was B'), @('Setup Templates', "${snc}2", 'Was C'), @('1 Connections', 'A3', 'V-2'), @('1 Connections', 'B3', 'Variant Cannot Turn 2'), @('2 Beam ends', 'H4', 'V-2'),
        @('T004 Variant Cannot Turn', 'A6', 'V-2'), @('T004 Variant Cannot Turn', 'B6', 9))
    $n = 3; foreach ($k in $was.Keys) { $edits += , @('Setup Templates', "A$n", $was[$k]); $edits += , @('Setup Templates', "$idc$n", ''); $edits += , @('Setup Templates', "$snc$n", ''); $edits += , @('Setup Results', "A$n", $was[$k]); $n++ }
    Set-Cells $wOld $edits
    Edit-ZipText $wOld 'xl/workbook.xml' { param($x) foreach ($k in $was.Keys) { $x = $x.Replace("name=`"$k`"", "name=`"$($was[$k])`"") }; $x }
    Assert-True ([CalcFlow.Xlsx]::Read($wOld).Sheet('Variant Cannot Turn 2') -ne $null) 'the workbook as an earlier version left it'
    $o = Invoke-CfCli refresh -Workbook $wOld -NoWait -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Match ($o -join "`n") '\[note \] 4 template\(s\) were given an ID \(T001 \.\.\.\)'
    Assert-True (@($o | Where-Object { $_ -like "*is not one of CalcFlow's*" }).Count -eq 0) ($o -join "`n")
    Assert-Equal (@(& $tplOf $wOld | ForEach-Object { ($_ -split '/')[0..1] -join '/' }) -join ' | ') 'T001 Variant Can Turn=T001/Variant Can Turn | T002 Variant Cannot Turn=T002/Variant Cannot Turn | T003 Variant Can Turn 2=T003/Variant Can Turn 2 | T004 Variant Cannot Turn 2=T004/Variant Cannot Turn 2'
    $b = [CalcFlow.Xlsx]::Read($wOld)
    Assert-Equal @($b.TableRows('tblConnectionLib'))[0]['Template'] 'T004 Variant Cannot Turn 2'
    $s = $b.Sheet('T004 Variant Cannot Turn 2')
    Assert-Equal "$($s.Text(5, 0))|$($s.Text(5, 1))" 'V-2|9' 'the connection and its value are carried to the tab under its new name'
    Assert-Equal (@($b.TableRows('tblConfigOutputs') | ForEach-Object { $_['Template'] }) -join '|') 'T001 Variant Can Turn|T002 Variant Cannot Turn|T003 Variant Can Turn 2|T004 Variant Cannot Turn 2'
    $o = Invoke-CfCli check -Workbook $wOld
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
}

Test 'what a calculated label reads in a calc comes back with the ratio: in the results, with each check, and as the governing mode of the summary' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    New-LabelTemplates $false $false
    $pm = Join-Path $dir 'proj-mode'
    $o = Invoke-CfCli new -Out $pm -Anl $fixtureAnl -Templates $labLib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $wm = Join-Path $pm 'CalcFlow.xlsx'
    $b = [CalcFlow.Xlsx]::Read($wm)
    # the template was saved reading its narrow modes; the mark's width makes it read the wide ones
    Set-Cells $wm @(@('1 Connections', 'A3', 'MT-1'), @('1 Connections', 'B3', 'T002 Mode-Table'), @('2 Beam ends', 'H4', 'MT-1'), @('T002 Mode-Table', 'A6', 'MT-1'),
        @('T002 Mode-Table', ((Get-Col $b 'T002 Mode-Table' 'Width (in)' 5) + '6'), 8))
    $o = Invoke-CfCli calcs -Workbook $wm -Engine libreoffice
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $work = Join-Path $pm 'calcflow'
    $rows = @([CalcFlow.Csv]::ReadTable((Join-Path $work 'data/results/MT-1__s1.csv')))
    Assert-Equal "$($rows[0]['Mode at Modes!C5'])|$($rows[0]['Mode at Modes!D5'])" 'Wide mode|Long mode' 'every row of the results says what the headings read'
    $chk = @([CalcFlow.Csv]::ReadTable((Join-Path $work 'data/results/MT-1__s1.checks.csv')))
    Assert-Equal (@($chk | ForEach-Object { "$($_['Check'])=$($_['Mode'])" }) -join ' | ') 'Interaction ratios (C6)=Wide mode | Interaction ratios (D6)=Long mode'
    $sum = [CalcFlow.Xlsx]::Read(@(Get-ChildItem -LiteralPath (Join-Path $work 'reports') -Filter 'Design_Summary_*.xlsx')[0].FullName)
    $conn = @($sum.TableRows('tblSummaryConnections') | Where-Object { $_['Connection'] -eq 'MT-1' })[0]
    Assert-Equal "$($conn['Governing Check'])|$($conn['Governing Mode'])" 'Interaction ratios (C6)|Wide mode'
}

# ---- a base plate workbook of three sheets, as such templates are laid out: the plate's data, the anchor checks
# under a table of the model's forces, and a sheet that sets up a plate model from the two (a macro of the real thing
# writes a STAAD file from it). Every name and number is made up.
$plateLib = Join-Path $dir 'plate-library'
New-Item -ItemType Directory -Force -Path $plateLib | Out-Null
$pd = New-Object CalcFlow.XOutSheet 'Plate Data'
Put $pd 'A2' 'Plate width (in)'; Put $pd 'B2' 14 $yellow
Put $pd 'A3' 'Plate depth (in)'; Put $pd 'B3' 14 $yellow
Put $pd 'A4' 'Anchor capacity (kip)'; Put $pd 'B4' 20 $yellow
$ad = New-Object CalcFlow.XOutSheet 'Anchor Design'
$k = 0; foreach ($h in 'Node #', 'L/C', 'FX (kip)', 'FY (kip)', 'FZ (kip)', 'Anchor ratio') { Put $ad ([CalcFlow.Xlsx]::ColName($k) + '4') $h; $k++ }
Fill $ad 'A5' 'E10' $yellow
Put $ad 'A5' 3 $yellow; Put $ad 'B5' 1 $yellow; Put $ad 'C5' 5 $yellow
foreach ($r in 5..10) { Put $ad "F$r" (New-Object CalcFlow.XFormula "IF(A$r=`"`",`"`",ABS(C$r)/'Plate Data'!`$B`$4)", '') }
$ps = New-Object CalcFlow.XOutSheet 'Plate STAAD'
Put $ps 'A2' 'Plate thickness (in)'; Put $ps 'B2' 0.75 $yellow
Put $ps 'A3' 'Loads for the plate'; Put $ps 'B3' 'Largest ratio' $yellow
$pick = New-Object CalcFlow.XValidation; $pick.Sqref = 'B3'; $pick.List = '"Largest ratio,Envelope"'; $pick.Strict = $true
$ps.Validations.Add($pick)
Put $ps 'A5' 'Largest anchor ratio'; Put $ps 'B5' (New-Object CalcFlow.XFormula "MAX('Anchor Design'!F5:F10)", '0')
Put $ps 'A6' 'Width in the model'; Put $ps 'B6' (New-Object CalcFlow.XFormula "'Plate Data'!B2", '14')
$plateBook = Join-Path $plateLib 'Plate Model.xlsx'
[CalcFlow.XlsxWriter]::Write($plateBook, [CalcFlow.XOutSheet[]]@($pd, $ad, $ps), $null)
$projPlate = Join-Path $dir 'proj-plate'
$oPlate = Invoke-CfCli new -Out $projPlate -Anl $fixtureAnl -Templates $plateLib
$plateExit = $LASTEXITCODE
$wbPlate = Join-Path $projPlate 'CalcFlow.xlsx'
$pt = 'T001 Plate-Model'

Test 'a base plate workbook of three sheets is one calc: its tab is the sheet with the table of forces, with the inputs of the plate data and of the model sheet beside it' {
    Assert-Equal $plateExit 0 ($oPlate -join "`n")
    Assert-Equal ((& $tplOf $wbPlate) -join "`n") "$pt=T001/Plate-Model/Plate Model.xlsx/Anchor Design/A5"
    $b = [CalcFlow.Xlsx]::Read($wbPlate)
    $t = @($b.TableRows('tblConfigTemplates'))[0]
    Assert-Equal "$($t['Load table columns'])|$($t['Max rows'])|$($t['Makes a model'])" 'Node, LC, Fx, Fy, Fz|6|' 'not a macro workbook: not taken to make a model'
    Assert-Equal (@((& $headsOf $b $pt) -split ' \| ' | ForEach-Object { ($_ -split '<')[0] }) -join ' | ') 'Plate width (in) | Plate depth (in) | Anchor capacity (kip) | Plate thickness (in) | Loads for the plate | Node # | L/C | FX (kip) | FY (kip) | FZ (kip)'
    $sheets = @{}; foreach ($r in $b.TableRows('tblTemplateSheets')) { $sheets[$r['Sheet']] = $r['On tab'] }
    Assert-Equal "$($sheets['Plate Data'])|$($sheets['Anchor Design'])|$($sheets['Plate STAAD'])" "$pt|$pt|$pt"
    Assert-Equal (@($b.TableRows('tblConfigOutputs') | ForEach-Object { "$($_['Result'])@$($_['Sheet'])!$($_['Cell']) use=$($_['Use'])" }) -join ' | ') 'Anchor ratio@Anchor Design!F5 use=Y | Largest anchor ratio@Plate STAAD!B5 use='
    # the same workbook as a macro workbook, with its sheet named for STAAD: taken to make a model
    $ml = Join-Path $dir 'plate-macro-library'
    New-Item -ItemType Directory -Force -Path $ml | Out-Null
    Copy-Item -LiteralPath $plateBook -Destination (Join-Path $ml 'Plate Model.xlsm')
    $pmac = Join-Path $dir 'proj-plate-macro'
    $o = Invoke-CfCli new -Out $pmac -Anl $fixtureAnl -Templates $ml
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal @([CalcFlow.Xlsx]::Read((Join-Path $pmac 'CalcFlow.xlsx')).TableRows('tblConfigTemplates'))[0]['Makes a model'] 'Y'
}

Test 'the plate workbook is filled in and calculated like any calc: the model sheet''s choices are written, the anchor ratios come back, the filled-in copy is kept' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    $b = [CalcFlow.Xlsx]::Read($wbPlate)
    Set-Cells $wbPlate @(@('1 Connections', 'A3', 'BP-1'), @('1 Connections', 'B3', $pt), @('2 Beam ends', 'H4', 'BP-1'), @($pt, 'A6', 'BP-1'),
        @($pt, ((Get-Col $b $pt 'Plate thickness (in)' 5) + '6'), 1), @($pt, ((Get-Col $b $pt 'Loads for the plate' 5) + '6'), 'Envelope'))
    $o = Invoke-CfCli calcs -Workbook $wbPlate -Engine libreoffice
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $work = Join-Path $projPlate 'calcflow'
    $chk = @([CalcFlow.Csv]::ReadTable((Join-Path $work 'data/results/BP-1__s1.checks.csv')))
    Assert-Equal $chk[0]['Check'] 'Anchor ratio'
    Assert-True ([double]$chk[0]['Max DCR'] -gt 0) 'the anchor ratio of the governing row'
    $copy = Join-Path $projPlate "FilledInCalcs/${pt}_BP-1.xlsx"
    Assert-True (Test-Path -LiteralPath $copy) 'the filled-in copy, which a model would be written from'
    $rec = [CalcFlow.TemplateBook]::Open($copy)
    Assert-Equal "$($rec.Sheet('Plate STAAD').Get(1, 1).Value)|$($rec.Sheet('Plate STAAD').Get(2, 1).Value)" '1|Envelope'
    Assert-Near ([double]$rec.Sheet('Plate STAAD').Get(4, 1).Value) ([double]$chk[0]['Max DCR']) 1e-9 'the model sheet reads the largest anchor ratio of the rows written'
}

Test 'a template a model is written from: all its load rows have to fit its one copy, and it needs no result to read back' {
    $pm = Join-Path $dir 'proj-plate-model'
    Copy-Item -LiteralPath $projPlate -Destination $pm -Recurse
    $wm = Join-Path $pm 'CalcFlow.xlsx'
    $b = [CalcFlow.Xlsx]::Read($wm)
    $mk = Get-Col $b 'Setup Templates' 'Makes a model' 2; $mx = Get-Col $b 'Setup Templates' 'Max rows' 2
    # more rows than the table holds: an ordinary template runs in several fills, this one is refused
    Set-Cells $wm @(, @('Setup Templates', "${mx}3", 2))
    $o = Invoke-CfCli check -Workbook $wm
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Match ($o -join "`n") 'CHUNKS'
    Set-Cells $wm @(, @('Setup Templates', "${mk}3", 'Y'))
    $o = Invoke-CfCli check -Workbook $wm
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Match ($o -join "`n") 'MODEL_ROWS.*makes a model, so all its load rows have to be in one copy: \d+ rows, and its table holds 2'
    # with no result in use it is still filled in, and its copy kept
    Set-Cells $wm @(@('Setup Templates', "${mx}3", 6), @('Setup Results', 'B3', ''), @('Setup Results', 'B4', ''))
    $o = Invoke-CfCli check -Workbook $wm
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like '*has no result with Use = Y*' }).Count -eq 0) ($o -join "`n")
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: the run is skipped)' -ForegroundColor DarkGray; return }
    Remove-Item -LiteralPath (Join-Path $pm 'FilledInCalcs') -Recurse -Force -ErrorAction SilentlyContinue
    $o = Invoke-CfCli calcs -Workbook $wm -Engine libreoffice
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (Test-Path -LiteralPath (Join-Path $pm "FilledInCalcs/${pt}_BP-1.xlsx")) 'a copy to write the model from, though nothing is read back'
}

Test 'the models a project''s calcs write: Run calcs says which wait and the summary lists them, as a made-up .std and its results are put in the folder; the workbook has a Models tab' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    $pm = Join-Path $dir 'proj-plate-model'
    $wm = Join-Path $pm 'CalcFlow.xlsx'
    $models = Join-Path $pm 'FilledInCalcs/STD Models'
    $row = { @([CalcFlow.Xlsx]::Read(@(Get-ChildItem -LiteralPath (Join-Path $pm 'calcflow/reports') -Filter 'Design_Summary_*.xlsx' | Sort-Object LastWriteTime)[-1].FullName).TableRows('tblSummaryModels'))[0] }
    $said = { param($o, $like) @($o | Where-Object { $_ -like $like }).Count }
    # nothing is due, and the model still waits: said on every run
    $o = Invoke-CfCli calcs -Workbook $wm -Engine libreoffice
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (Test-Path -LiteralPath $models) 'the folder the models are saved in is made by the run'
    Assert-Equal (& $said $o 'models   1 calc(s) make a STAAD model, which you write with the template''s macro (the tool does not): 1 waiting, 0 with nothing left to do. The models go in *STD Models') 1 ($o -join "`n")
    Assert-Equal (& $said $o "  BP-1: Open ${pt}_BP-1.xlsx, run its macro, and save the model as ${pt}_BP-1.std in STD Models") 1 ($o -join "`n")
    $r = & $row
    Assert-Equal "$($r['Connection'])|$($r['Calc'])|$($r['Template'])|$($r['Filled-in copy'])|$($r['Model file'])|$($r['.std'])|$($r['.anl'])" "BP-1|BP-1|$pt|${pt}_BP-1.xlsx|${pt}_BP-1.std|Missing|"
    # the model is written (a made-up file stands for the macro's): STAAD is next
    Set-Content -LiteralPath (Join-Path $models "${pt}_BP-1.std") -Value 'STAAD SPACE'
    $o = Invoke-CfCli calcs -Workbook $wm -Engine libreoffice
    Assert-Equal (& $said $o "  BP-1: Run ${pt}_BP-1.std in STAAD *") 1 ($o -join "`n")
    $r = & $row
    Assert-Equal "$($r['.std'])|$($r['.anl'])" 'Up to date|Missing'
    # its results beside it, named as STAAD names them: nothing waits
    Set-Content -LiteralPath (Join-Path $models "${pt}_BP-1.ANL") -Value ' made-up results', '   *********** END OF THE STAAD.Pro RUN ***********'
    $o = Invoke-CfCli calcs -Workbook $wm -Engine libreoffice
    Assert-Equal (& $said $o 'models   1 calc(s) make a STAAD model, which you write with the template''s macro (the tool does not): 0 waiting, 1 with nothing left to do*') 1 ($o -join "`n")
    $r = & $row
    Assert-Equal "$($r['.std'])|$($r['.anl'])|$($r['Next step'])" 'Up to date|Up to date|'
    # the calc runs again (an input of the mark changed): the model is older than the copy it is written from
    $b = [CalcFlow.Xlsx]::Read($wm)
    Set-Cells $wm @(, @($pt, ((Get-Col $b $pt 'Plate thickness (in)' 5) + '6'), 1.25))
    $o = Invoke-CfCli calcs -Workbook $wm -Engine libreoffice
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o "  BP-1: The calc ran again after the model was written: open ${pt}_BP-1.xlsx, run its macro, and save over ${pt}_BP-1.std") 1 ($o -join "`n")
    $r = & $row
    Assert-Equal "$($r['.std'])|$($r['.anl'])" 'Out of date|Out of date'
    # the workbook: Refresh lists the mark's model on a Models tab, beside 1 Connections
    $o = Invoke-CfCli refresh -Workbook $wm
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wm)
    $tabs = @($b.Sheets | ForEach-Object { $_.Name })
    Assert-Equal ($tabs[([Array]::IndexOf($tabs, 'Help') - 1)]) 'Models' 'after the template tabs, before Help'
    $m = @($b.TableRows('tblModels'))
    Assert-Equal $m.Count 1
    Assert-Equal "$($m[0]['Connection'])|$($m[0]['Template'])|$($m[0]['Filled-in copy'])|$($m[0]['Save the model as'])|$($m[0]['Folder'])|$($m[0]['Note'])" "BP-1|$pt|${pt}_BP-1.xlsx|${pt}_BP-1.std|STD Models|"
    Assert-Equal $m[0]['Full path to paste'] "FilledInCalcs\STD Models\${pt}_BP-1.std" 'as it reads before Excel works out where the workbook is'
    $ms = [CalcFlow.TemplateBook]::Open($wm).Sheet('Models')
    Assert-Equal $ms.Get(2, 2).Formula "HYPERLINK(`"FilledInCalcs\${pt}_BP-1.xlsx`",`"${pt}_BP-1.xlsx`")"
    Assert-Match $ms.Get(2, 4).Formula '^IFERROR\(LEFT\(CELL\("filename",\$A\$1\),FIND\("\[",CELL\("filename",\$A\$1\)\)-1\)&"FilledInCalcs\\STD Models\\'
    Assert-Equal $ms.Get(2, 5).Formula 'HYPERLINK("FilledInCalcs\STD Models","STD Models")'
    # a project whose templates make no model has no such tab
    Assert-True ($null -eq [CalcFlow.Xlsx]::Read($wbPlate).Sheet('Models')) 'no Models tab where no template makes a model'
}

Test 'a workbook saved while the plate calc was set up on another of its sheets: Refresh moves the template to the sheet with the table of forces, with its name and what was typed' {
    $po = Join-Path $dir 'proj-plate-old'
    $o = Invoke-CfCli new -Out $po -Anl $fixtureAnl -Templates $plateLib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $wo = Join-Path $po 'CalcFlow.xlsx'
    $b = [CalcFlow.Xlsx]::Read($wo)
    $at = { param($h, $row) (Get-Col $b 'Setup Templates' $h 2) + $row }
    # as it was saved: the template on the model sheet, with no table of forces; a mark with a value typed on its tab.
    # And a second saved row, on the plate data sheet, that nothing was set up on
    Set-Cells $wo @(@('Setup Templates', (& $at 'Sheet' 3), 'Plate STAAD'), @('Setup Templates', (& $at 'Loads' 3), 'Envelope'), @('Setup Templates', (& $at 'Load table at' 3), ''), @('Setup Templates', (& $at 'Load table columns' 3), ''),
        @('Setup Templates', (& $at 'Max rows' 3), ''), @('Setup Templates', (& $at 'Force unit' 3), ''),
        @('Setup Templates', 'A4', 'T002 Data alone'), @('Setup Templates', (& $at 'ID' 4), 'T002'), @('Setup Templates', (& $at 'Short name' 4), 'Data alone'), @('Setup Templates', (& $at 'File' 4), 'Plate Model.xlsx'), @('Setup Templates', (& $at 'Sheet' 4), 'Plate Data'),
        @('1 Connections', 'A3', 'BP-9'), @('1 Connections', 'B3', $pt), @($pt, 'A6', 'BP-9'), @($pt, ((Get-Col $b $pt 'Plate thickness (in)' 5) + '6'), 2))
    $o = Invoke-CfCli refresh -Workbook $wo -NoWait -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Match ($o -join "`n") "\[note \] template $pt`: its calc is now set up on sheet Anchor Design of Plate Model\.xlsx \(the sheet with its table of forces\); it was on sheet Plate STAAD"
    Assert-Match ($o -join "`n") '\[note \] template T002 Data alone \(Plate Model\.xlsx, sheet Plate Data\) is taken off Setup Templates: that sheet is filled in as a part of the calc of sheet Anchor Design'
    Assert-Equal ((& $tplOf $wo) -join "`n") "$pt=T001/Plate-Model/Plate Model.xlsx/Anchor Design/A5"
    $b = [CalcFlow.Xlsx]::Read($wo)
    Assert-Equal @($b.TableRows('tblConfigTemplates'))[0]['Loads'] 'All cases' 'the rule of a table of forces, not the one saved for the sheet without it'
    $s = $b.Sheet($pt); $th = @(1..20 | Where-Object { $s.Text(4, $_) -eq 'Plate thickness (in)' })[0]
    Assert-Equal "$($s.Text(5, 0))|$($s.Text(5, $th))" 'BP-9|2' 'the connection and the value typed for it'
    Assert-Equal @($b.TableRows('tblConnectionLib'))[0]['Template'] $pt
}

# ---- what the first plate templates showed, on two made-up workbooks: a label that sits past hidden columns, a cell
# with the input fill that holds a formula, a line of instructions with a shaded sample cell, and the ratios of a
# table of forces past columns that are typed, blank and hidden. Every name and number is invented.
$seenLib = Join-Path $dir 'seen-library'
New-Item -ItemType Directory -Force -Path $seenLib | Out-Null
$br = New-Object CalcFlow.XOutSheet 'Bracket'
Put $br 'A3' 'Bracket type'; Put $br 'E3' 'Offset (mm)'; Put $br 'F3' 'Angle' $yellow
Put $br 'A4' 'Leg length (in)'; Put $br 'F4' 4 $yellow
Put $br 'A5' 'Depth d1 (in)'; Put $br 'F5' (New-Object CalcFlow.XFormula 'F4*2', '8') $yellow
Put $br 'A7' 'Capacity (kip)'; Put $br 'F7' 30 $yellow
Put $br 'A8' 'Governing ratio'; Put $br 'F8' (New-Object CalcFlow.XFormula '(F5+2)/F7', '0.333333333333333')
Put $br 'A10' 'Fill in the cells shaded like this one:'; Put $br 'B10' 'sample' $yellow
foreach ($c in 2..4) { [void]$br.HiddenCols.Add($c) }
$bracketPath = Join-Path $seenLib 'Bracket Check.xlsx'
[CalcFlow.XlsxWriter]::Write($bracketPath, [CalcFlow.XOutSheet[]]@($br), $null)
$rx = New-Object CalcFlow.XOutSheet 'Reactions'
$k = 0; foreach ($h in 'Node #', 'L/C', 'FX (kip)', 'FY (kip)', 'FZ (kip)', 'Resultant (kip)', 'Edge c1 (in)', 'Edge c2 (in)', 'Width b (in)', 'Depth e (in)') { Put $rx ([CalcFlow.Xlsx]::ColName($k) + '3') $h; $k++ }
Put $rx 'P3' 'Tension ratio'; Put $rx 'Q3' 'Shear ratio'
Fill $rx 'A4' 'E8' $yellow; Fill $rx 'G4' 'J8' $yellow
Put $rx 'A4' 3 $yellow; Put $rx 'B4' 1 $yellow; Put $rx 'C4' 5 $yellow; Put $rx 'D4' 2 $yellow; Put $rx 'E4' 1 $yellow
Put $rx 'G4' 6 $yellow; Put $rx 'H4' 6 $yellow; Put $rx 'I4' 12 $yellow; Put $rx 'J4' 9 $yellow
foreach ($r in 4..8) {
    Put $rx "F$r" (New-Object CalcFlow.XFormula "IF(A$r=`"`",`"`",SQRT(C$r^2+D$r^2+E$r^2))", '')
    Put $rx "O$r" (New-Object CalcFlow.XFormula "ABS(C$r)", '0')
    Put $rx "P$r" (New-Object CalcFlow.XFormula "IF(A$r=`"`",`"`",O$r/40)", '')
    Put $rx "Q$r" (New-Object CalcFlow.XFormula "IF(A$r=`"`",`"`",ABS(D$r)/25)", '')
}
[void]$rx.HiddenCols.Add(14)
$reactPath = Join-Path $seenLib 'Reaction Check.xlsx'
[CalcFlow.XlsxWriter]::Write($reactPath, [CalcFlow.XOutSheet[]]@($rx), $null)
$projSeen = Join-Path $dir 'proj-seen'
$oSeen = Invoke-CfCli new -Out $projSeen -Anl $fixtureAnl -Templates $seenLib
$seenExit = $LASTEXITCODE
$wbSeen = Join-Path $projSeen 'CalcFlow.xlsx'
$bt = 'T001 Bracket-Check'; $rt = 'T002 Reaction-Check'
$seenHeads = "Bracket type<Typed here | Leg length (in)<Typed here | Capacity (kip)<Typed here | Fill in the cells shaded like this one<Typed here | Depth d1 (in)<Template's own value"

Test 'a label is not read from a hidden column; a cell with the input fill that holds a formula is offered, left to the template' {
    $m = [CalcFlow.TemplateMap]::Read($bracketPath)
    Assert-Equal (& $say $m) 'Bracket!F3 Cell | Bracket!F4 Cell | Bracket!F7 Cell | Bracket!B10 Cell | Bracket!F5 Cell'
    Assert-Equal (@($m.Blocks | ForEach-Object { $c = $_.Columns[0]; "$($c.Heading)>$($c.FilledBy)" }) -join ' | ') "Bracket type>Typed per connection | Leg length (in)>Typed per connection | Capacity (kip)>Typed per connection | Fill in the cells shaded like this one>Typed per connection | Depth d1 (in)>Template's own value" 'the text of the hidden column E names nothing'
    Assert-Equal "$($m.Blocks[4].Columns[0].Formula)|$($m.Blocks[4].Columns[0].Example)|$($m.Blocks[4].Columns[0].Check)" '=F4*2|8|'
    Assert-Match ($m.Notes -join '; ') 'Bracket: of the cells with the input fill that hold a formula, 1 are offered as inputs left to the template \(F5\)'
}

Test 'the ratios of a table of forces are found past columns that are typed, blank and hidden' {
    $m = [CalcFlow.TemplateMap]::Read($reactPath)
    Assert-Equal (& $say $m) 'Reactions!A4:E8 Table (tool) | Reactions!G4:J8 Table'
    Assert-Equal (@($m.Blocks[0].Results | ForEach-Object { "$($_.Cells)=$($_.Heading)" }) -join ' | ') 'F4=Resultant (kip) | P4=Tension ratio | Q4=Shear ratio' 'past four typed columns, four blank ones and a hidden one; the hidden column is no result'
}

Test 'new: the formula cell has a column whose Source is the template''s own value, and Template Cells holds its formula; the ratios past the typed columns are results' {
    Assert-Equal $seenExit 0 ($oSeen -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wbSeen)
    Assert-Equal (& $headsOf $b $bt) $seenHeads
    $cell = @($b.TableRows('tblTemplateCells') | Where-Object { $_['Template'] -eq $bt -and $_['Column'] -eq 'Depth d1 (in)' })[0]
    Assert-Equal "$($cell['Cell'])|$($cell['Formula'])|$($cell['Template value'])" 'F5|=F4*2|8'
    Assert-Equal (@($b.TableRows('tblConfigOutputs') | Where-Object { $_['Template'] -eq $rt } | ForEach-Object { "$($_['Result'])@$($_['Cell']) use=$($_['Use'])" }) -join ' | ') 'Resultant (kip)@F4 use= | Tension ratio@P4 use=Y | Shear ratio@Q4 use=Y'
}

Test 'a cell that holds a formula, left to the template, is not written; turned to Typed here, check warns and the value takes the formula''s place in the filled-in copy' {
    $p = Join-Path $dir 'proj-seen-typed'
    Copy-Item -LiteralPath $projSeen -Destination $p -Recurse
    $w = Join-Path $p 'CalcFlow.xlsx'
    $b = [CalcFlow.Xlsx]::Read($w)
    $dc = Get-Col $b $bt 'Depth d1 (in)' 5
    Set-Cells $w @(@('1 Connections', 'A3', 'BK-1'), @('1 Connections', 'B3', $bt), @('2 Beam ends', 'H4', 'BK-1'), @($bt, 'A6', 'BK-1'), @($bt, ((Get-Col $b $bt 'Leg length (in)' 5) + '6'), 5))
    $o = Invoke-CfCli check -Workbook $w
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like '*FORMULA*' }).Count -eq 0) ($o -join "`n")
    $ins = @([CalcFlow.Csv]::ReadTable((Join-Path $p 'calcflow/generated/library/text/inputs.csv')) | Where-Object { $_['Template'] -eq $bt })
    Assert-Equal (@($ins | ForEach-Object { $_['Cell'] } | Sort-Object) -join ',') 'B10,F3,F4,F7' 'the formula cell is no input of the library while it is left to the template'
    # typed: the mark's 13 takes the place of =F4*2
    Set-Cells $w @(@($bt, "${dc}2", 'Typed here'), @($bt, "${dc}6", 13))
    $o = Invoke-CfCli check -Workbook $w
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like '*INPUT_OVER_FORMULA*Bracket!F5 holds a formula (=F4`*2)*takes the formula*' }).Count -eq 1) ($o -join "`n")
    $ins = @([CalcFlow.Csv]::ReadTable((Join-Path $p 'calcflow/generated/library/text/inputs.csv')) | Where-Object { $_['Template'] -eq $bt -and $_['Cell'] -eq 'F5' })
    Assert-Equal $ins[0]['Overwrites'] 'Y'
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: the run is skipped)' -ForegroundColor DarkGray; return }
    $o = Invoke-CfCli calcs -Workbook $w -Engine libreoffice
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    # (no table of load rows: a copy for each beam end that calls the mark, named with it)
    $copy = [CalcFlow.TemplateBook]::Open((Join-Path $p "FilledInCalcs/${bt}_BK-1_J2-M2A.xlsx"))
    $f5 = $copy.Sheet('Bracket').Get(4, 5)
    Assert-Equal "$($f5.IsFormula)|$($f5.Value)" 'False|13'
    Assert-Near ([double]$copy.Sheet('Bracket').Get(7, 5).Value) 0.5 1e-9 'the ratio reads the typed depth: (13 + 2) / 30'
}

Test 'a value written over the first cell of a formula filled down leaves the cells below with their own formula' {
    $s = New-Object CalcFlow.XOutSheet 'S'
    foreach ($r in 1..3) { Put $s "A$r" $r; Put $s "B$r" (New-Object CalcFlow.XFormula "A$r*2", "$($r * 2)") }
    $f = Join-Path $dir 'shared.xlsx'
    [CalcFlow.XlsxWriter]::Write($f, [CalcFlow.XOutSheet[]]@($s), $null)
    # as Excel saves a formula that was filled down: once, in its first cell, and the cells below point at it
    Edit-ZipText $f 'xl/worksheets/sheet1.xml' { param($x)
        $x = $x -replace '<f>A1\*2</f>', '<f t="shared" ref="B1:B3" si="0">A1*2</f>'
        $x -replace '<f>A[23]\*2</f>', '<f t="shared" si="0"/>' }
    $was = [CalcFlow.TemplateBook]::Open($f)
    Assert-Equal "$($was.Sheet('S').Get(0, 1).FormulaKind)|$($was.Sheet('S').Get(2, 1).Formula)" 'shared|A3*2' 'the fixture holds a shared formula'
    $t = Join-Path $dir 'shared-written.xlsx'
    Save-Cells $f $t @(, @('S', 'B1', 7))
    $now = [CalcFlow.TemplateBook]::Open($t)
    $sh = $now.Sheet('S')
    Assert-Equal "$($sh.Get(0, 1).IsFormula)|$($sh.Get(0, 1).Value)|$($sh.Get(1, 1).Formula)|$($sh.Get(1, 1).FormulaKind)|$($sh.Get(2, 1).Formula)" 'False|7|A2*2||A3*2'
}

Test 'a column deleted from a template''s tab stays deleted: its cell joins Left out cells, and clearing it there brings the column back; a changed heading is not a deletion' {
    $p = Join-Path $dir 'proj-seen-cut'
    Copy-Item -LiteralPath $projSeen -Destination $p -Recurse
    $w = Join-Path $p 'CalcFlow.xlsx'
    $b = [CalcFlow.Xlsx]::Read($w)
    $cut = Get-Col $b $bt 'Fill in the cells shaded like this one' 5
    $last = Get-Col $b $bt 'Depth d1 (in)' 5
    # as Excel deletes a column: the one after it moves left
    $s = $b.Sheet($bt); $li = 0; $lr = 0; [void][CalcFlow.Xlsx]::ParseRef("${last}1", [ref]$li, [ref]$lr)
    $edits = @(); foreach ($r in 1..4) { $edits += , @($bt, "$cut$($r + 1)", $s.Text($r, $li)); $edits += , @($bt, "$last$($r + 1)", '') }
    Set-Cells $w $edits
    $o = Invoke-CfCli refresh -Workbook $w
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like "*tab ${bt}: 1 column(s) were deleted from it ('Fill in the cells shaded like this one')*Left out cells*(B10)*" }).Count -eq 1) ($o -join "`n")
    $kept = "Bracket type<Typed here | Leg length (in)<Typed here | Capacity (kip)<Typed here | Depth d1 (in)<Template's own value"
    $b = [CalcFlow.Xlsx]::Read($w)
    Assert-Equal (& $headsOf $b $bt) $kept
    Assert-Equal @($b.TableRows('tblConfigTemplates'))[0]['Left out cells'] 'B10'
    # it stays off, and is not said again
    $o = Invoke-CfCli refresh -Workbook $w
    Assert-True (@($o | Where-Object { $_ -like '*deleted from it*' }).Count -eq 0) ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($w)
    Assert-Equal (& $headsOf $b $bt) $kept
    # cleared from the list: the column is back
    Set-Cells $w @(, @('Setup Templates', ((Get-Col $b 'Setup Templates' 'Left out cells' 2) + '3'), ''))
    $o = Invoke-CfCli refresh -Workbook $w
    $b = [CalcFlow.Xlsx]::Read($w)
    Assert-Equal (& $headsOf $b $bt) $seenHeads
    # a heading that was changed is not a deleted column
    Set-Cells $w @(, @($bt, ((Get-Col $b $bt 'Bracket type' 5) + '5'), 'Bracket kind'))
    $o = Invoke-CfCli refresh -Workbook $w
    Assert-True (@($o | Where-Object { $_ -like "*tab ${bt}: 1 of its column(s) are not on it ('Bracket type')*'Bracket kind'*not a deleted column*" }).Count -eq 1) ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($w)
    Assert-Equal (& $headsOf $b $bt) $seenHeads
    Assert-Equal @($b.TableRows('tblConfigTemplates'))[0]['Left out cells'] ''
}

Test 'a column whose heading is read differently now keeps what was typed: it is known by its cell' {
    $p = Join-Path $dir 'proj-seen-renamed'
    Copy-Item -LiteralPath $projSeen -Destination $p -Recurse
    $w = Join-Path $p 'CalcFlow.xlsx'
    $b = [CalcFlow.Xlsx]::Read($w)
    # the workbook as it was saved while the label was read from the hidden column
    $col = Get-Col $b $bt 'Bracket type' 5
    $cs = $b.Sheet('Template Cells'); $cc = Get-Col $b 'Template Cells' 'Column' 2; $row = 0
    for ($r = 2; $r -lt 40; $r++) { if ($cs.Text($r, 0) -eq $bt -and $cs.Text($r, 1) -eq 'Bracket type') { $row = $r + 1 } }
    Set-Cells $w @(@($bt, "${col}5", 'Offset (mm)'), @('Template Cells', "$cc$row", 'Offset (mm)'), @('1 Connections', 'A3', 'BK-1'), @('1 Connections', 'B3', $bt), @($bt, 'A6', 'BK-1'), @($bt, "${col}6", 'Channel'), @($bt, "${col}2", "Template's own value"))
    $o = Invoke-CfCli refresh -Workbook $w
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like "*tab ${bt}: column 'Offset (mm)' is now 'Bracket type' (cell Bracket!F3*what was typed under it is kept*" }).Count -eq 1) ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($w)
    $col = Get-Col $b $bt 'Bracket type' 5
    $ci = 0; $ri = 0; [void][CalcFlow.Xlsx]::ParseRef("${col}1", [ref]$ci, [ref]$ri)
    Assert-Equal "$($b.Sheet($bt).Text(5, $ci))|$($b.Sheet($bt).Text(1, $ci))" "Channel|Template's own value" 'the connection''s value and the Source chosen under the old heading'
    Assert-True (@($o | Where-Object { $_ -like '*no longer an input*' }).Count -eq 0) ($o -join "`n")
}

Test 'a heading set right by hand, to what the template says for its cell, is the same column: nothing is said to be deleted or changed' {
    $p = Join-Path $dir 'proj-seen-byhand'
    Copy-Item -LiteralPath $projSeen -Destination $p -Recurse
    $w = Join-Path $p 'CalcFlow.xlsx'
    $b = [CalcFlow.Xlsx]::Read($w)
    # the workbook as it was saved while the label was read from the hidden column (Template Cells), with the tab's
    # heading since typed over by the engineer
    $col = Get-Col $b $bt 'Bracket type' 5
    $cs = $b.Sheet('Template Cells'); $cc = Get-Col $b 'Template Cells' 'Column' 2; $row = 0
    for ($r = 2; $r -lt 40; $r++) { if ($cs.Text($r, 0) -eq $bt -and $cs.Text($r, 1) -eq 'Bracket type') { $row = $r + 1 } }
    Set-Cells $w @(@('Template Cells', "$cc$row", 'Offset (mm)'), @('1 Connections', 'A3', 'BK-1'), @('1 Connections', 'B3', $bt), @($bt, 'A6', 'BK-1'), @($bt, "${col}6", 'Channel'))
    $o = Invoke-CfCli refresh -Workbook $w
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like '*deleted*' -or $_ -like '*did not write*' -or $_ -like '*no longer an input*' }).Count -eq 0) ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($w)
    Assert-Equal (& $headsOf $b $bt) $seenHeads
    $ci = 0; $ri = 0; [void][CalcFlow.Xlsx]::ParseRef("$(Get-Col $b $bt 'Bracket type' 5)1", [ref]$ci, [ref]$ri)
    Assert-Equal $b.Sheet($bt).Text(5, $ci) 'Channel'
    Assert-Equal @($b.TableRows('tblConfigTemplates'))[0]['Left out cells'] ''
}

# ---- tables under a title, and results far along a table's rows (every name and number made up)
$titledLib = Join-Path $dir 'titled-library'
New-Item -ItemType Directory -Force -Path $titledLib | Out-Null
$rail = New-Object CalcFlow.XOutSheet 'Rail'
# a title merged over two lists that do not touch: each list is one part of what it names
Merge $rail 'B2:E2' 'Post positions'; Put $rail 'B3' 'u (in)'; Put $rail 'D3' 'v (in)'
Fill $rail 'B4' 'B6' $yellow; Fill $rail 'D4' 'D6' $yellow; Put $rail 'B4' 1.5 $yellow; Put $rail 'D4' 2 $yellow
Put $rail 'A44' 'Governing ratio'; Put $rail 'B44' (New-Object CalcFlow.XFormula 'B4/10', '0.15')
# a title typed in one cell and left to run on over the table
Put $rail 'B9' 'Rail offsets'; Put $rail 'B10' 'a (in)'; Put $rail 'C10' 'b (in)'
Fill $rail 'B11' 'C13' $yellow; Put $rail 'B11' 3 $yellow; Put $rail 'C11' 4 $yellow
# a merged title, a blank row, then the headings; the table begins with a column of numbers
Merge $rail 'A16:C16' 'Clip rows'; Put $rail 'A18' 'No.'; Put $rail 'B18' 's (in)'; Put $rail 'C18' 'g (in)'
foreach ($i in 1..3) { Put $rail "A$(18 + $i)" $i }
Fill $rail 'B19' 'C21' $yellow; Put $rail 'B19' 6 $yellow; Put $rail 'C19' 2.5 $yellow
# a list of one column under a title
Put $rail 'E24' 'Shim stack'; Put $rail 'E25' 't (in)'
Fill $rail 'E26' 'E28' $yellow; Put $rail 'E26' 0.25 $yellow
# no title: named by its headings; and a sentence over a table is no title
Put $rail 'G31' 'p (in)'; Put $rail 'H31' 'q (in)'; Fill $rail 'G32' 'H34' $yellow; Put $rail 'G32' 1 $yellow; Put $rail 'H32' 2 $yellow
Put $rail 'B37' 'Fill in one row for each stiffener. Leave the rest blank.'; Put $rail 'B38' 'w (in)'; Put $rail 'C38' 'h (in)'
Fill $rail 'B39' 'C41' $yellow; Put $rail 'B39' 5 $yellow; Put $rail 'C39' 7 $yellow
$railPath = Join-Path $titledLib 'Rail Check.xlsx'
[CalcFlow.XlsxWriter]::Write($railPath, [CalcFlow.XOutSheet[]]@($rail), $null)
# a table of forces with twenty sub-tables beside it, a blank column between each: the last is 80 columns away
$strip = New-Object CalcFlow.XOutSheet 'Strip'
$k = 0; foreach ($h in 'Node #', 'L/C', 'FX (kip)', 'FY (kip)', 'FZ (kip)') { Put $strip ([CalcFlow.Xlsx]::ColName($k) + '3') $h; $k++ }
Fill $strip 'A4' 'E7' $yellow; Put $strip 'A4' 3 $yellow; Put $strip 'B4' 1 $yellow; Put $strip 'C4' 5 $yellow
foreach ($t in 0..19) {
    $c0 = 6 + 4 * $t; $a = [CalcFlow.Xlsx]::ColName($c0); $b1 = [CalcFlow.Xlsx]::ColName($c0 + 1); $c2 = [CalcFlow.Xlsx]::ColName($c0 + 2)
    Merge $strip "${a}2:${c2}2" "Mode $($t + 1)"
    Put $strip "${a}3" 'Demand'; Put $strip "${b1}3" 'Capacity'; Put $strip "${c2}3" 'Ratio'
    foreach ($r in 4..7) {
        Put $strip "$a$r" (New-Object CalcFlow.XFormula "IF(`$A$r=`"`",`"`",ABS(`$C$r)*$($t + 1))", '')
        Put $strip "$b1$r" (New-Object CalcFlow.XFormula "40+$t", "$(40 + $t)")
        Put $strip "$c2$r" (New-Object CalcFlow.XFormula "IF(`$A$r=`"`",`"`",$a$r/$b1$r)", '')
    }
}
$stripPath = Join-Path $titledLib 'Strip Check.xlsx'
[CalcFlow.XlsxWriter]::Write($stripPath, [CalcFlow.XOutSheet[]]@($strip), $null)
$projTitled = Join-Path $dir 'proj-titled'
$oTitled = Invoke-CfCli new -Out $projTitled -Anl $fixtureAnl -Templates $titledLib
$titledExit = $LASTEXITCODE
$wbTitled = Join-Path $projTitled 'CalcFlow.xlsx'
$rl = 'T001 Rail-Check'; $sp = 'T002 Strip-Check'
$railNames = 'Post positions: u (in) | Post positions: v (in) | Rail offsets | Clip rows | Shim stack: t (in) | p (in), q (in) | w (in), h (in)'

Test 'a table to type is known by its title: a cell merged over it, a title typed in one cell, one with a blank row under it; a list of one column by its title and heading' {
    $m = [CalcFlow.TemplateMap]::Read($railPath)
    Assert-Equal (& $say $m) 'Rail!B4:B6 List | Rail!D4:D6 List | Rail!B11:C13 Table | Rail!B19:C21 Table | Rail!E26:E28 List | Rail!G32:H34 Table | Rail!B39:C41 Table'
    Assert-Equal (@($m.Blocks | ForEach-Object { "$($_.Title)$(if ($_.TitleWider) { ' (wider)' })" }) -join ' | ') 'Post positions (wider) | Post positions (wider) | Rail offsets | Clip rows | Shim stack |  | ' 'no title for a table with nothing over its headings, nor from a sentence'
}

Test 'new: the tab names each table by its title, with its headings where the title names more than the block; the cell''s note says its columns' {
    Assert-Equal $titledExit 0 ($oTitled -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wbTitled)
    Assert-Equal (@((& $headsOf $b $rl) -split ' \| ' | ForEach-Object { ($_ -split '<')[0] }) -join ' | ') $railNames
    $h = [CalcFlow.Harvest]::Run([string[]]@($railPath), $titledLib)
    $tab = @([CalcFlow.ProjectBook]::Sheets($null, $h) | Where-Object { $_.Name -eq $rl })[0]
    $v = @($tab.Validations | Where-Object { $_.PromptTitle -eq 'Rail offsets' -and $_.Sqref -like '*6:*' })[0]
    Assert-Match $v.Prompt '^Template cell B11:C13\. A block of cells, typed here as one table: .* Its columns: a \(in\), b \(in\)\. Rows you do not give'
    Assert-True ($v.Prompt.Length -le 255) "a note of $($v.Prompt.Length) characters"
    Assert-Equal ([CalcFlow.XlsxCheck]::Tables($wbTitled) + [CalcFlow.XlsxCheck]::Validations($wbTitled)).Count 0
}

Test 'the label of a table with a title is the title and its cell (Template Cells), and check guards the table by it; one with no title keeps its first heading' {
    $cells = @{}; foreach ($r in [CalcFlow.Xlsx]::Read($wbTitled).TableRows('tblTemplateCells')) { if ($r['Template'] -eq $rl) { $cells[$r['Column']] = "$($r['Label cell'])=$($r['Label'])" } }
    Assert-Equal $cells['Clip rows'] 'A16=Clip rows' 'a title merged over a column of numbers and the columns to fill'
    Assert-Equal $cells['Rail offsets'] 'B9=Rail offsets' 'a title typed in one cell'
    Assert-Equal "$($cells['Post positions: u (in)']) | $($cells['Post positions: v (in)'])" 'B2=Post positions | B2=Post positions' 'two lists under one title'
    Assert-Equal $cells['Shim stack: t (in)'] 'E24=Shim stack'
    Assert-Equal "$($cells['p (in), q (in)']) | $($cells['w (in), h (in)'])" 'G31=p (in) | B38=w (in)' 'no title: the first column''s heading, as before'
    # the library guards every cell of the block by the title, and the template passes
    $p = Join-Path $dir 'proj-titled-check'
    Copy-Item -LiteralPath $projTitled -Destination $p -Recurse
    $w = Join-Path $p 'CalcFlow.xlsx'
    $b = [CalcFlow.Xlsx]::Read($w)
    Set-Cells $w @(@('1 Connections', 'A3', 'RL-1'), @('1 Connections', 'B3', $rl), @('2 Beam ends', 'H4', 'RL-1'), @($rl, 'A6', 'RL-1'), @($rl, ((Get-Col $b $rl 'Clip rows' 5) + '6'), '6, 2.5; 7, 3'))
    $o = Invoke-CfCli check -Workbook $w
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like '*GUARD*' }).Count -eq 0) ($o -join "`n")
    $ins = @([CalcFlow.Csv]::ReadTable((Join-Path $p 'calcflow/generated/library/text/inputs.csv')) | Where-Object { $_['Template'] -eq $rl -and $_['Cell'] -in 'B19', 'C20' })
    Assert-Equal (@($ins | ForEach-Object { "$($_['Cell']):$($_['GuardCell'])=$($_['GuardText'])" } | Sort-Object) -join ' | ') 'B19:A16=Clip rows | C20:A16=Clip rows'
}

Test 'a workbook saved while a table was named by its headings: the column takes its title and keeps the table typed under it' {
    $p = Join-Path $dir 'proj-titled-old'
    Copy-Item -LiteralPath $projTitled -Destination $p -Recurse
    $w = Join-Path $p 'CalcFlow.xlsx'
    $b = [CalcFlow.Xlsx]::Read($w)
    $col = Get-Col $b $rl 'Rail offsets' 5
    $cs = $b.Sheet('Template Cells'); $cc = Get-Col $b 'Template Cells' 'Column' 2; $row = 0
    for ($r = 2; $r -lt 40; $r++) { if ($cs.Text($r, 0) -eq $rl -and $cs.Text($r, 1) -eq 'Rail offsets') { $row = $r + 1 } }
    Set-Cells $w @(@($rl, "${col}5", 'a (in), b (in)'), @('Template Cells', "$cc$row", 'a (in), b (in)'), @('1 Connections', 'A3', 'RL-1'), @('1 Connections', 'B3', $rl), @($rl, 'A6', 'RL-1'), @($rl, "${col}6", '1, 2; 3, 4'))
    $o = Invoke-CfCli refresh -Workbook $w
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like "*tab ${rl}: column 'a (in), b (in)' is now 'Rail offsets' (cell Rail!B11:C13*" }).Count -eq 1) ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($w)
    $ci = 0; $ri = 0; [void][CalcFlow.Xlsx]::ParseRef("$(Get-Col $b $rl 'Rail offsets' 5)1", [ref]$ci, [ref]$ri)
    Assert-Equal $b.Sheet($rl).Text(5, $ci) '1, 2; 3, 4'
}

Test 'the results of a table are found however far along its rows; sub-tables with the same headings are told apart by their titles' {
    $m = [CalcFlow.TemplateMap]::Read($stripPath)
    $res = @($m.Blocks[0].Results)
    Assert-Equal $res.Count 60 'three columns of each of the twenty sub-tables, a blank column between them'
    Assert-Equal "$($res[-1].Cells)|$($res[-1].Heading)|$($res[-1].Group)" 'CG4|Ratio|Mode 20' 'the last is 80 columns from the table'
    $rows = @([CalcFlow.Xlsx]::Read($wbTitled).TableRows('tblConfigOutputs') | Where-Object { $_['Template'] -eq $sp })
    Assert-Equal $rows.Count 60
    Assert-Equal "$($rows[0]['Result'])@$($rows[0]['Cell']) use=$($rows[0]['Use']) | $($rows[-1]['Result'])@$($rows[-1]['Cell']) use=$($rows[-1]['Use'])" 'Mode 1: Demand@G4 use= | Mode 20: Ratio@CG4 use=Y'
    Assert-Equal (@($rows | Where-Object { $_['Use'] -eq 'Y' } | ForEach-Object { $_['Result'] }) -join ',') (@(1..20 | ForEach-Object { "Mode ${_}: Ratio" }) -join ',') 'each ratio column is a check of its own, named by its sub-table'
}

# ---- the drop-downs of a template (every name and choice made up): a list typed into the validation, one taken
# from a range of another sheet, one from a defined name, one longer than a validation holds, one with a comma in a
# choice, one kept in the sheet's extension block, one worked out from another cell; and a column of a table of rows
$pickLib = Join-Path $dir 'pick-library'
New-Item -ItemType Directory -Force -Path $pickLib | Out-Null
$pk = New-Object CalcFlow.XOutSheet 'Pick'
$k = 2; foreach ($pair in @('Finish', 'Painted'), @('Bolt grade', 'G1'), @('Hole type', 'STD'), @('Shape', 'Shape-01 made up'), @('Detail', 'D1'), @('Edge', 'Sheared, rolled'), @('Coating', 'None')) {
    Put $pk "A$k" $pair[0]; Put $pk "B$k" $pair[1] $yellow; $k++
}
Put $pk 'A10' 'Governing ratio'; Put $pk 'B10' (New-Object CalcFlow.XFormula 'LEN(B2)/100', '0.07')
foreach ($pair in @('B2', '"Painted,Galvanized,Bare"'), @('B3', 'Choices!$A$2:$A$4'), @('B4', 'HoleTypes'), @('B5', 'Choices!$C$2:$C$41'), @('B6', 'INDIRECT($B$4)'), @('B7', 'Choices!$E$2:$E$3')) {
    $v = New-Object CalcFlow.XValidation; $v.Sqref = $pair[0]; $v.List = $pair[1]; $v.Strict = $false; $pk.Validations.Add($v)
}
$ch = New-Object CalcFlow.XOutSheet 'Choices'
Put $ch 'A1' 'Grades'; $k = 2; foreach ($x in 'G1', 'G2', 'G3') { Put $ch "A$k" $x; $k++ }
Put $ch 'B1' 'Holes'; $k = 2; foreach ($x in 'STD', 'OVS', 'SSL', 'LSL') { Put $ch "B$k" $x; $k++ }
Put $ch 'C1' 'Shapes'; foreach ($i in 1..40) { Put $ch "C$($i + 1)" ('Shape-{0:00} made up' -f $i) }
Put $ch 'D1' 'Details of STD'; Put $ch 'D2' 'D1'; Put $ch 'D3' 'D2'
Put $ch 'E1' 'Edges'; Put $ch 'E2' 'Sheared, rolled'; Put $ch 'E3' 'Gas cut'
Put $ch 'F1' 'Coatings'; $k = 2; foreach ($x in 'None', 'Zinc', 'Epoxy') { Put $ch "F$k" $x; $k++ }
$pickNames = New-Object 'System.Collections.Generic.Dictionary[string,string]'
$pickNames['HoleTypes'] = 'Choices!$B$2:$B$5'; $pickNames['STD'] = 'Choices!$D$2:$D$3'
$pickPath = Join-Path $pickLib 'Brace Pick.xlsx'
[CalcFlow.XlsxWriter]::Write($pickPath, [CalcFlow.XOutSheet[]]@($pk, $ch), $pickNames)
# as Excel keeps a validation whose list is on another sheet: in the sheet's extension block, its cells in an element
Edit-ZipText $pickPath 'xl/worksheets/sheet1.xml' { param($x)
    $x -replace '</worksheet>\s*$', ('<extLst><ext uri="{CCE6A557-97BC-4b89-ADB6-D9C93CAAB3DF}" xmlns:x14="http://schemas.microsoft.com/office/spreadsheetml/2009/9/main">' +
        '<x14:dataValidations count="1" xmlns:xm="http://schemas.microsoft.com/office/excel/2006/main"><x14:dataValidation type="list" allowBlank="1" showInputMessage="1" showErrorMessage="1">' +
        '<x14:formula1><xm:f>Choices!$F$2:$F$4</xm:f></x14:formula1><xm:sqref>B8</xm:sqref></x14:dataValidation></x14:dataValidations></ext></extLst></worksheet>') }
# a table of rows the tool writes, with a drop-down on one of its columns
$rp = New-Object CalcFlow.XOutSheet 'Rows'
$k = 0; foreach ($h in 'Node #', 'L/C', 'FX (kip)', 'Stiffened?', 'Ratio') { Put $rp ([CalcFlow.Xlsx]::ColName($k) + '3') $h; $k++ }
Fill $rp 'A4' 'D7' $yellow; Put $rp 'A4' 3 $yellow; Put $rp 'B4' 1 $yellow; Put $rp 'C4' 5 $yellow; Put $rp 'D4' 'Yes' $yellow
foreach ($r in 4..7) { Put $rp "E$r" (New-Object CalcFlow.XFormula "IF(A$r=`"`",`"`",ABS(C$r)/IF(D$r=`"Yes`",40,25))", '') }
$v = New-Object CalcFlow.XValidation; $v.Sqref = 'D4:D7'; $v.List = '"Yes,No"'; $v.Strict = $false; $rp.Validations.Add($v)
[CalcFlow.XlsxWriter]::Write((Join-Path $pickLib 'Row Pick.xlsx'), [CalcFlow.XOutSheet[]]@($rp), $null)
$projPick = Join-Path $dir 'proj-pick'
$oPick = Invoke-CfCli new -Out $projPick -Anl $fixtureAnl -Templates $pickLib
$pickExit = $LASTEXITCODE
$bp = 'T001 Brace-Pick'; $rw = 'T002 Row-Pick'

Test 'a template''s drop-downs are read as their choices: typed, from a range of another sheet, from a defined name, from the extension block; one worked out from another cell is said to depend on it' {
    $b = [CalcFlow.TemplateBook]::Open($pickPath)
    $s = $b.Sheet('Pick')
    $of = { param($row) $dep = $null; $vals = $b.ListOf($s, $s.ValidationAt($row, 1), [ref]$dep); "$($vals -join ',')$(if ($dep) { " <- $dep" })" }
    Assert-Equal (& $of 1) 'Painted,Galvanized,Bare'
    Assert-Equal (& $of 2) 'G1,G2,G3'
    Assert-Equal (& $of 3) 'STD,OVS,SSL,LSL'
    Assert-Equal (@((& $of 4) -split ',').Count) 40
    Assert-Equal (& $of 5) 'D1,D2 <- INDIRECT($B$4)' 'the choices as the template stands (its hole type is STD), and what they hang on'
    Assert-Equal (& $of 6) 'Sheared, rolled,Gas cut'
    Assert-Equal (& $of 7) 'None,Zinc,Epoxy' 'a validation of the extension block is matched to its cell'
}

Test 'the tab of a template has the template''s drop-downs: typed into the validation where they fit, else from the Lists tab; none where the list depends on another cell' {
    Assert-Equal $pickExit 0 ($oPick -join "`n")
    $h = [CalcFlow.Harvest]::Run([string[]]@(Get-ChildItem -LiteralPath $pickLib -Filter '*.xlsx' | Sort-Object Name | ForEach-Object { $_.FullName }), $pickLib)
    $tabs = @{}; foreach ($t in [CalcFlow.ProjectBook]::Sheets($null, $h)) { $tabs[$t.Name] = $t }
    $list = { param($tab, $col) $v = @($tabs[$tab].Validations | Where-Object { $_.PromptTitle -eq $col -and $_.Sqref -match '^[A-Z]+[36]:' })[0]; if ($v) { $v.List } else { '(no note)' } }
    Assert-Equal (& $list $bp 'Finish') '"Painted,Galvanized,Bare"'
    Assert-Equal (& $list $bp 'Bolt grade') '"G1,G2,G3"'
    Assert-Equal (& $list $bp 'Hole type') '"STD,OVS,SSL,LSL"'
    Assert-Equal (& $list $bp 'Shape') "'Lists'!`$A`$3:`$A`$42" 'forty choices are more than a validation holds'
    Assert-Equal (& $list $bp 'Edge') "'Lists'!`$B`$3:`$B`$4" 'a comma in a choice'
    Assert-Equal (& $list $bp 'Coating') '"None,Zinc,Epoxy"'
    Assert-Equal (& $list $bp 'Detail') '' 'no drop-down: its list depends on the hole type'
    $dv = @($tabs[$bp].Validations | Where-Object { $_.PromptTitle -eq 'Detail' -and $_.Sqref -match '^[A-Z]+6:' })[0]
    Assert-Match $dv.Prompt '^Template cell B6\. Type the connection''s value: in the template its list depends on other cells \(INDIRECT\(\$B\$4\)\), so there is no drop-down here\. As the template stands: D1, D2\.'
    Assert-True ($dv.Prompt.Length -le 255) "a note of $($dv.Prompt.Length) characters"
    # the Lists tab: a column a list, under a heading that says who uses it
    $ls = $tabs['Lists']
    Assert-Equal "$($ls.Rows[1][0].Value)|$($ls.Rows[2][0].Value)|$($ls.Rows[41][0].Value)|$($ls.Rows[2][1].Value)|$($ls.Rows[3][1].Value)" "List 1, first used by ${bp}: Shape|Shape-01 made up|Shape-40 made up|Sheared, rolled|Gas cut"
    Assert-Equal @($tabs.Keys | Where-Object { $_ -eq 'Lists' }).Count 1
    # a column of the template's table: on the template's tab (its Source may be Typed here) and on the tab of beam ends
    Assert-Equal (& $list $rw 'Stiffened?') '"Yes,No"'
    Assert-Equal (& $list "$rw ends" 'Stiffened?') '"Yes,No"'
    # the written workbook keeps Excel's rules, and its last tab is the lists
    $wbPick = Join-Path $projPick 'CalcFlow.xlsx'
    Assert-Equal ([CalcFlow.XlsxCheck]::Tables($wbPick) + [CalcFlow.XlsxCheck]::Validations($wbPick)).Count 0
    Assert-Equal @([CalcFlow.Xlsx]::Read($wbPick).Sheets | ForEach-Object { $_.Name })[-1] 'Lists'
    $cells = @([CalcFlow.Xlsx]::Read($wbPick).TableRows('tblTemplateCells') | Where-Object { $_['Template'] -eq $bp -and $_['Column'] -eq 'Bolt grade' })[0]
    Assert-Equal "$($cells['Kind'])|$($cells['List'])" 'list|G1,G2,G3'
}

Test 'a refresh keeps the Lists tab its own; a project with no such list has none' {
    $o = Invoke-CfCli refresh -Workbook (Join-Path $projPick 'CalcFlow.xlsx')
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like "*is not one of CalcFlow's*" }).Count -eq 0) ($o -join "`n")
    Assert-Equal @([CalcFlow.Xlsx]::Read((Join-Path $projPick 'CalcFlow.xlsx')).Sheets | ForEach-Object { $_.Name })[-1] 'Lists'
    Assert-True ($null -eq [CalcFlow.Xlsx]::Read($wbPlate).Sheet('Lists')) 'the plate project''s one list is typed into its validation'
}

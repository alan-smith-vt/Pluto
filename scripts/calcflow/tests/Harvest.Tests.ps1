# Harvest.Tests.ps1 -- the template reader (CalcFlow.TemplateBook, FormulaRefs) and harvest, on the two generic
# templates in fixtures\templates (a weld group tool with one calc per tab, a base plate tool with defined names) and
# on a hand-made workbook that has what they lack: a protected sheet with an unlocked cell, a shared formula, a defined
# name, a blank input and a drop-down.

$dir = New-TestDir 'harvest'
$tdir = Join-Path $script:Fixtures 'templates'
$weld = Join-Path $tdir 'Weld Group Design Tool.xlsx'
$plate = Join-Path $tdir 'Base_Plate_Anchorage.xlsx'

function T([string]$ref, [string]$text) { return "<c r=`"$ref`" t=`"inlineStr`"><is><t>$text</t></is></c>" }

$mini = Join-Path $dir 'mini.xlsx'
$sheet = '<sheetData>' +
    '<row r="1">' + (T 'A1' 'Load (kip)') + '<c r="B1" s="1"/></row>' +
    '<row r="2">' + (T 'A2' 'Span (ft)') + '<c r="B2"><v>20</v></c>' + (T 'D2' 'Opt. factor') + '</row>' +
    '<row r="3">' + (T 'A3' 'Moment') + '<c r="B3"><f>B1*B2/8</f><v>12.5</v></c></row>' +
    '<row r="4">' + (T 'A4' 'Governing DCR') + '<c r="B4"><f>B3/Cap*IF(E2="",1,E2)</f></c></row>' +
    '<row r="5"><c r="A5"><f t="shared" ref="A5:A7" si="0">B2*2</f><v>40</v></c></row>' +
    '<row r="6"><c r="A6"><f t="shared" si="0"/></c></row>' +
    '<row r="7"><c r="A7"><f t="shared" si="0"/></c></row>' +
    '<row r="8">' + (T 'A8' 'Use?') + (T 'B8' 'Y') + '<c r="C8"><f>IF(B8="Y",1,0)</f></c></row>' +
    '<row r="10">' + (T 'C10' 'Capacity') + '<c r="D10"><v>100</v></c></row>' +
    '<row r="20"><c r="A20"><v>1</v></c><c r="B20"><v>2</v></c></row><row r="21"><c r="A21"><v>3</v></c><c r="B21"><v>4</v></c><c r="C21"><f>SUM(A20:B21)</f></c></row>' +
    '</sheetData><sheetProtection sheet="1"/>' +
    '<dataValidations count="1"><dataValidation type="list" sqref="B8"><formula1>"Y,N"</formula1></dataValidation></dataValidations>'
New-MiniXlsx $mini $sheet '<definedName name="Cap">Calc!$D$10</definedName>'

Test 'formula references: cells, ranges, other sheets, names, table columns; strings and function names are not references' {
    $refs = [CalcFlow.FormulaRefs]::Extract('SUM(Sheet2!$A$1:B3)+''My Sheet''!C4+Cap+Tbl[Col]+LOG10(D5)+LEN("A1")')
    $cells = @($refs | Where-Object { -not $_.Name } | ForEach-Object { "{0}!{1}:{2}" -f $_.Sheet, [CalcFlow.Xlsx]::Ref($_.Row1, $_.Col1), [CalcFlow.Xlsx]::Ref($_.Row2, $_.Col2) })
    Assert-Equal ($cells -join ' ') 'Sheet2!A1:B3 My Sheet!C4:C4 !D5:D5'
    $names = @($refs | Where-Object { $_.Name } | ForEach-Object { if ($_.TableColumn) { "$($_.Name)[$($_.TableColumn)]" } else { $_.Name } })
    Assert-Equal ($names -join ' ') 'Cap Tbl[Col]'
    Assert-Equal ([CalcFlow.FormulaRefs]::Shift('B2*$C$3+D$4+"B2"', 2, 1)) 'C4*$C$3+E$4+"B2"'
}

Test 'the template reader: values, formulas (a shared formula shifted to each cell), protection, unlocked cells, names' {
    $b = [CalcFlow.TemplateBook]::Open($mini)
    $s = $b.Sheet('Calc')
    Assert-True $s.Protected 'protected'
    Assert-Equal $s.Get(0, 1).Locked $false 'B1 unlocked'
    Assert-Equal $s.Get(1, 1).Locked $true
    Assert-Equal $s.Get(5, 0).Formula 'B3*2' 'A6 from the shared formula'
    Assert-Equal $s.Get(6, 0).Formula 'B4*2' 'A7 from the shared formula'
    Assert-True ($b.IsReferenced($s, 2, 1)) 'B3 is read (by A6)'
    Assert-True ($b.IsReferenced($s, 9, 3)) 'D10 is read through the name Cap'
    $ts = $null; $r = 0; $c = 0; $err = ''
    Assert-True ($b.Locate('Calc', 'Cap', [ref]$ts, [ref]$r, [ref]$c, [ref]$err)) $err
    Assert-Equal ([CalcFlow.Xlsx]::Ref($r, $c)) 'D10'
    Assert-Equal $b.Sha256.Length 64
}

Test 'harvest of the hand-made workbook: unlocked, read, blank, drop-down and named inputs; the DCR output; no lookup grid' {
    $h = [CalcFlow.Harvest]::Run([string[]]@($mini), $dir)
    $in = @($h.Inputs | ForEach-Object { "{0}:{1}:{2}" -f $_['Cell'], $_['Kind'], $_['GuardText'] })
    Assert-Equal ($in -join ' | ') 'B1:blank:Load (kip) | B2:number:Span (ft) | B8:list:Use? | Cap:number:Capacity | E2:blank:Opt. factor'
    $b2 = @($h.Inputs | Where-Object { $_['Cell'] -eq 'B2' })[0]
    Assert-Equal $b2['Unit'] 'ft'
    Assert-Equal @($h.Inputs | Where-Object { $_['Cell'] -eq 'B8' })[0]['List'] 'Y,N'
    Assert-Match @($h.Inputs | Where-Object { $_['Cell'] -eq 'B1' })[0]['Found'] 'unlocked'
    $out = @($h.Outputs | ForEach-Object { "{0}:{1}:{2}" -f $_['Cell'], $_['Kind'], $_['Output'] })
    Assert-Equal ($out -join ' | ') 'B4:dcr:Governing DCR'
    Assert-Match $h.Templates[0]['Notes'] 'protected sheets: Calc'
    Assert-Equal $h.Templates[0]['File'] 'mini.xlsx'
}

Test "the weld tool's rectangular tab: exactly its 22 inputs, each with its guard label and unit, and its DCR outputs" {
    $h = [CalcFlow.Harvest]::Run([string[]]@($weld), $tdir)
    $rect = @($h.Inputs | Where-Object { $_['Sheet'] -eq 'Rect. Fillet Weld Group' })
    Assert-Equal (($rect | ForEach-Object { $_['Cell'] }) -join ' ') 'B5 F5 B6 F6 B7 F7 B8 F8 B9 F9 B10 F10 B11 F11 B12 F12 B14 D14 G14 B15 D15 G15'
    $f5 = @($rect | Where-Object { $_['Cell'] -eq 'F5' })[0]
    Assert-Equal "$($f5['GuardCell'])|$($f5['GuardText'])|$($f5['Unit'])|$($f5['Example'])" 'D5|FEXX (ksi)|ksi|70'
    $b5 = @($rect | Where-Object { $_['Cell'] -eq 'B5' })[0]
    Assert-Equal "$($b5['Kind'])|$($b5['List'])" 'list|LRFD,ASD'
    Assert-Equal @($rect | Where-Object { $_['Cell'] -eq 'F6' })[0]['Example'] '0.707'
    $dcr = @($h.Outputs | Where-Object { $_['Sheet'] -eq 'Rect. Fillet Weld Group' -and $_['Kind'] -eq 'dcr' })
    Assert-Equal (($dcr | ForEach-Object { "$($_['Cell'])=$($_['Output'])" }) -join ' ') 'F47=DCRweld F48=DCRbase F49=Governing DCR'
    Assert-Equal $h.Templates[0]['Sha256'] ([CalcFlow.SharedFile]::Sha256($weld))
}

Test 'the base plate tool: inputs and outputs by their defined names, and its solver checks as health outputs' {
    $h = [CalcFlow.Harvest]::Run([string[]]@($plate), $tdir)
    $bp = @($h.Inputs | Where-Object { $_['Cell'] -eq 'Bp' })[0]
    Assert-Equal "$($bp['Sheet'])|$($bp['GuardCell'])|$($bp['GuardText'])|$($bp['Unit'])" 'Calc|A5|B (in)|in'
    Assert-Match $bp['Found'] 'named \(B5\)'
    $all = @($h.Outputs | Where-Object { $_['Cell'] -eq 'dcr_all' })[0]
    Assert-Equal "$($all['Kind'])|$($all['Output'])" 'dcr|Governing DCR'
    Assert-Equal (@($h.Outputs | Where-Object { $_['Kind'] -eq 'health' } | ForEach-Object { $_['Cell'] }) -join ' ') 'Converged Singular'
}

Test 'CalcFlow.ps1 harvest writes harvest.xlsx with the drafts as tables in the library columns, and the layout' {
    $exe = (Get-Process -Id $PID).Path
    $out = Join-Path $dir 'harvest.xlsx'
    $o = & $exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $script:CalcFlow 'CalcFlow.ps1') harvest -Templates $tdir -Out $out 2>&1 | ForEach-Object { "$_" }
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $wb = [CalcFlow.Xlsx]::Read($out)
    Assert-Equal (@($wb.TableRows('tblHarvestTemplates') | ForEach-Object { $_['Template'] }) -join ' ') 'Base_Plate_Anchorage Weld-Group-Design-Tool'
    $cols = $wb.Table('tblHarvestInputs').Columns
    for ($i = 0; $i -lt [CalcFlow.LibrarySchema]::InputColumns.Length; $i++) { Assert-Equal $cols[$i] ([CalcFlow.LibrarySchema]::InputColumns[$i]) }
    $lay = @($wb.TableRows('tblHarvestLayouts'))
    Assert-Equal (@($lay | ForEach-Object { $_['File'] }) -join ' ') 'harvest-layout/Base_Plate_Anchorage.xlsx harvest-layout/Weld-Group-Design-Tool.xlsx'
    Assert-True ([int]$lay[1]['Cells'] -gt 1000) 'layout cells'
    $wl = [CalcFlow.Xlsx]::Read((Join-Path $dir 'harvest-layout/Weld-Group-Design-Tool.xlsx'))
    Assert-True ($wl.Sheet('Rect. Fillet Weld Group') -ne $null) 'one layout sheet per template sheet'
    $cells = 0; foreach ($t in $wl.Tables) { $cells += $wl.TableRows($t.Name).Count }
    Assert-Equal $cells ([int]$lay[1]['Cells']) 'the layout holds every cell the index counts'
    Assert-Equal @($wb.Sheets | Where-Object { $_.Name -eq 'Layout' }).Count 0 'no Layout sheet in harvest.xlsx'
    $o = & $exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $script:CalcFlow 'CalcFlow.ps1') harvest -Templates $tdir -Out (Join-Path $script:Repo 'harvest.xlsx') 2>&1 | ForEach-Object { "$_" }
    Assert-Equal $LASTEXITCODE 2 'a harvest written into the repo is refused'
}

Test 'nested folders: a file name used twice takes its folder path as its id; an .xls is listed as skipped, not read' {
    $root = Join-Path $dir 'nested'
    $wg = Join-Path (Join-Path $root 'Welds') 'Group'; $pl = Join-Path $root 'Plates'
    foreach ($sub in $wg, $pl) { New-Item -ItemType Directory -Force -Path $sub | Out-Null }
    $a = Join-Path $wg 'mini.xlsx'; Copy-Item $mini $a
    $b = Join-Path $pl 'mini.xlsx'; Copy-Item $mini $b
    $old = Join-Path $root 'Legacy.xls'; [IO.File]::WriteAllBytes($old, [byte[]](0xD0, 0xCF, 0x11, 0xE0))
    $h = [CalcFlow.Harvest]::Run([string[]]@($b, $a, $old), $root)
    Assert-Equal (@($h.Templates | ForEach-Object { $_['Template'] }) -join ' ') 'Plates-mini Welds-Group-mini'
    Assert-Equal $h.Skipped.Count 1
    Assert-Equal $h.Skipped[0][0] 'Legacy.xls'
    Assert-Match $h.Skipped[0][1] 'save it as \.xlsx'
    Assert-Equal $h.Problems.Count 0
    $out = Join-Path $root 'out/harvest.xlsx'
    [CalcFlow.Harvest]::WriteWorkbook($h, $out) | Out-Null
    Assert-Equal @([CalcFlow.Xlsx]::Read($out).TableRows('tblHarvestSkipped')).Count 1
}

Test 'a layout longer than a sheet holds is split into parts; a layout left from an earlier harvest is removed' {
    # (the cells are listed when the layouts are asked for, as the harvest step asks)
    try { [CalcFlow.Harvest]::Layouts = $true; $h = [CalcFlow.Harvest]::Run([string[]]@($mini), $dir) }
    finally { [CalcFlow.Harvest]::Layouts = $false }
    $out = Join-Path $dir 'split/harvest.xlsx'
    $keep = [CalcFlow.Harvest]::LayoutRowsPerSheet
    try {
        [CalcFlow.Harvest]::LayoutRowsPerSheet = 10
        New-Item -ItemType Directory -Force -Path (Join-Path $dir 'split/harvest-layout') | Out-Null
        $stale = Join-Path $dir 'split/harvest-layout/Gone.xlsx'; [IO.File]::WriteAllText($stale, 'x')
        $written = [CalcFlow.Harvest]::WriteWorkbook($h, $out)
    }
    finally { [CalcFlow.Harvest]::LayoutRowsPerSheet = $keep }
    Assert-Equal $written.Count 2
    Assert-True (-not (Test-Path -LiteralPath $stale)) 'the stale layout is gone'
    $wl = [CalcFlow.Xlsx]::Read($written[1])
    $n = [int]@([CalcFlow.Xlsx]::Read($out).TableRows('tblHarvestLayouts'))[0]['Cells']
    $parts = [int][Math]::Ceiling($n / 10.0)
    Assert-Equal (@($wl.Sheets | ForEach-Object { $_.Name }) -join '|') ((@('Calc') + @(2..$parts | ForEach-Object { "Calc ($_)" })) -join '|')
    $cells = 0; foreach ($t in $wl.Tables) { $c = $wl.TableRows($t.Name).Count; Assert-True ($c -le 10) $t.Name; $cells += $c }
    Assert-Equal $cells $n
}

Test 'the Notes of a template with many notes stop after 20 and count the rest' {
    $rows = '<sheetData>'
    for ($i = 1; $i -le 25; $i++) { $rows += "<row r=`"$i`"><c r=`"A$i`"><f>Ext$i!A1*2</f></c></row>" }
    $rows += '</sheetData>'
    $many = Join-Path $dir 'many.xlsx'
    New-MiniXlsx $many $rows ''
    $notes = [CalcFlow.Harvest]::Run([string[]]@($many), $dir).Templates[0]['Notes']
    Assert-Match $notes "sheet 'Ext20'"
    Assert-True ($notes -notmatch "sheet 'Ext21'") 'the 21st note is not listed'
    Assert-Match $notes 'and 5 more notes like these'
}

# ---- what is read of a template workbook is kept (2026-12-09): a workbook that has not changed is not opened again
# everything a harvest holds, as text that can be compared
function Get-HarvestText($h) {
    $sb = New-Object System.Text.StringBuilder
    foreach ($f in [CalcFlow.Harvest]::KeptFields) {
        [void]$sb.AppendLine("== $f")
        $v = $h.GetType().GetField($f).GetValue($h)
        foreach ($x in $v) {
            if ($x -is [System.Collections.IDictionary]) { [void]$sb.AppendLine((@($x.Keys | ForEach-Object { "$_=$($x[$_])" }) -join "`t")) }
            elseif ($x -is [CalcFlow.LoadTable]) {
                [void]$sb.AppendLine("$($x.Template)|$($x.Sheet)|$($x.At)|$($x.ForceUnit)|$($x.MomentUnit)|$($x.MaxRows)|$($x.Fields -join ',')|" +
                    (@($x.Columns | ForEach-Object { "$($_.Offset)/$($_.Field)/$($_.Heading)/$($_.Unit)/$($_.Example)/$($_.LabelCell)/$($_.List)" }) -join ';'))
            }
            elseif ($x -is [string[]]) { [void]$sb.AppendLine(($x -join "`t")) }
            else { [void]$sb.AppendLine("$x") }
        }
    }
    return $sb.ToString()
}
$keepWas = [CalcFlow.Harvest]::KeepDir
$keep = Join-Path $dir 'kept'
$klib = Join-Path $dir 'kept-library'
New-Item -ItemType Directory -Force -Path $klib | Out-Null
Copy-Item -LiteralPath $weld, $plate, $mini -Destination $klib
$kfiles = [string[]]@(Get-ChildItem -LiteralPath $klib -Filter '*.xlsx' | Sort-Object Name | ForEach-Object { $_.FullName })

Test 'what is kept of a harvest is every field it has: a field added to the class without being kept fails here' {
    # (but for Layout, the row for every cell: a reading that holds it is not kept, and a refresh never asks for it)
    $fields = @([CalcFlow.HarvestResult].GetFields([Reflection.BindingFlags]'Public,Instance') | ForEach-Object { $_.Name } | Where-Object { $_ -ne 'Opened' -and $_ -ne 'FromKept' -and $_ -ne 'Layout' } | Sort-Object)
    Assert-Equal ($fields -join ',') (@([CalcFlow.Harvest]::KeptFields | Sort-Object) -join ',')
    $lt = @([CalcFlow.LoadTable].GetFields([Reflection.BindingFlags]'Public,Instance') | ForEach-Object { $_.Name } | Sort-Object) -join ','
    Assert-Equal $lt 'At,Columns,Fields,ForceUnit,MaxRows,MomentUnit,Sheet,Template' 'a load table as it is kept'
    $lc = @([CalcFlow.LoadColumn].GetFields([Reflection.BindingFlags]'Public,Instance') | ForEach-Object { $_.Name } | Sort-Object) -join ','
    Assert-Equal $lc 'Example,Field,Heading,LabelCell,List,Offset,Unit' 'a column of one'
}

Test 'a workbook that has not changed is not opened again, and what is taken from the kept reading is what a fresh read gives' {
    try {
        [CalcFlow.Harvest]::KeepDir = ''
        $fresh = [CalcFlow.Harvest]::Run($kfiles, $klib)
        Assert-Equal "$($fresh.Opened)/$($fresh.FromKept)" '3/0' 'nothing is kept while no folder is given'
        [CalcFlow.Harvest]::KeepDir = $keep
        $first = [CalcFlow.Harvest]::Run($kfiles, $klib)
        Assert-Equal "$($first.Opened)/$($first.FromKept)" '3/0'
        Assert-Equal @(Get-ChildItem -LiteralPath $keep -Filter '*.bin').Count 3
        $second = [CalcFlow.Harvest]::Run($kfiles, $klib)
        Assert-Equal "$($second.Opened)/$($second.FromKept)" '0/3'
        $a = Get-HarvestText $fresh; $b = Get-HarvestText $second
        Assert-True ($a.Length -gt 5000) 'the harvest holds something to compare'
        Assert-True ($a -ceq $b) 'the kept reading differs from a fresh one'
        Assert-True ((Get-HarvestText $first) -ceq $a) 'and so does the first'
        # the same folder somewhere else: nothing of a reading depends on where the folder is
        $moved = Join-Path $dir 'kept-library-moved'
        Copy-Item -LiteralPath $klib -Destination $moved -Recurse
        $third = [CalcFlow.Harvest]::Run([string[]]@(Get-ChildItem -LiteralPath $moved -Filter '*.xlsx' | Sort-Object Name | ForEach-Object { $_.FullName }), $moved)
        Assert-Equal "$($third.Opened)/$($third.FromKept)" '0/3'
        Assert-True ((Get-HarvestText $third) -ceq $a) 'the same from a copy of the folder'
    }
    finally { [CalcFlow.Harvest]::KeepDir = $keepWas }
}

# ---- a refresh holds no row per cell (2026-12-10): a library of large templates was millions of them, most of a
# refresh's time and memory whether a workbook had changed or not
Test 'a reading lists no cell unless the layouts are asked for; one that lists them is not kept, and takes none that was' {
    $keep2 = Join-Path $dir 'kept-no-cells'
    try {
        [CalcFlow.Harvest]::KeepDir = $keep2
        $h = [CalcFlow.Harvest]::Run($kfiles, $klib)
        Assert-Equal "$($h.Opened)/$($h.FromKept)" '3/0'
        Assert-Equal $h.Layout.Count 0 'no row per cell'
        Assert-Equal ($h.SheetsWithCells('mini') -join '|') 'Calc' 'the sheets that hold anything are known without them'
        Assert-True ($h.SheetsWithCells('Weld-Group-Design-Tool').Count -ge 2) 'of every workbook'
        $bins = @(Get-ChildItem -LiteralPath $keep2 -Filter '*.bin' | ForEach-Object { '{0} {1}' -f $_.Name, $_.Length } | Sort-Object) -join ';'
        Assert-Equal @(Get-ChildItem -LiteralPath $keep2 -Filter '*.bin').Count 3
        try {
            [CalcFlow.Harvest]::Layouts = $true
            $l = [CalcFlow.Harvest]::Run($kfiles, $klib)
        }
        finally { [CalcFlow.Harvest]::Layouts = $false }
        Assert-Equal "$($l.Opened)/$($l.FromKept)" '3/0' 'asked for the cells, every workbook is opened'
        Assert-True ($l.Layout.Count -gt 500) "the cells are listed: $($l.Layout.Count)"
        Assert-Equal (@($l.Layout | Where-Object { $_['Template'] -eq 'mini' } | ForEach-Object { $_['Sheet'] } | Select-Object -Unique) -join '|') ($h.SheetsWithCells('mini') -join '|')
        Assert-Equal (@(Get-ChildItem -LiteralPath $keep2 -Filter '*.bin' | ForEach-Object { '{0} {1}' -f $_.Name, $_.Length } | Sort-Object) -join ';') $bins 'and nothing of it is kept'
        # but for the cells, the two readings are one
        Assert-True ((Get-HarvestText $l) -ceq (Get-HarvestText $h)) 'the rest of a reading is the same either way'
        $again = [CalcFlow.Harvest]::Run($kfiles, $klib)
        Assert-Equal "$($again.Opened)/$($again.FromKept)" '0/3'
        Assert-Equal $again.Layout.Count 0
    }
    finally { [CalcFlow.Harvest]::KeepDir = $keepWas }
}

Test 'the load table a sheet''s headings give is found as the sheet is read, and comes back from a kept reading' {
    $lt = Join-Path $dir 'loads'
    New-Item -ItemType Directory -Force -Path $lt | Out-Null
    $rows = '<sheetData>' +
        '<row r="1">' + (T 'A1' 'Bracket check') + '</row>' +
        '<row r="3">' + (T 'A3' 'Beam') + (T 'B3' 'LC') + (T 'C3' 'Fx (kip)') + (T 'D3' 'Fy (kip)') + (T 'E3' 'Mz (kip-ft)') + (T 'F3' 'Ratio') + '</row>' +
        '<row r="4"><c r="A4"><v>1</v></c><c r="B4"><v>101</v></c><c r="C4"><v>2.5</v></c><c r="D4"><v>1</v></c><c r="E4"><v>4</v></c><c r="F4"><f>C4/10</f><v>0.25</v></c></row>' +
        '<row r="5"><c r="A5"><v>2</v></c><c r="B5"><v>101</v></c><c r="C5"><v>3</v></c><c r="D5"><v>1</v></c><c r="E5"><v>4</v></c><c r="F5"><f>C5/10</f><v>0.3</v></c></row>' +
        '<row r="7">' + (T 'A7' 'Fx') + (T 'B7' 'Fy') + (T 'C7' 'Fz') + '</row>' +
        '<row r="8"><c r="A8"><f>C4*2</f><v>5</v></c><c r="B8"><f>D4*2</f><v>2</v></c><c r="C8"><f>E4*2</f><v>8</v></c></row>' +
        '</sheetData>'
    New-MiniXlsx (Join-Path $lt 'bracket.xlsx') $rows ''
    $files = [string[]]@((Join-Path $lt 'bracket.xlsx'))
    $keep3 = Join-Path $dir 'kept-loads'
    try {
        [CalcFlow.Harvest]::KeepDir = $keep3
        $h = [CalcFlow.Harvest]::Run($files, $lt)
        Assert-Equal "$($h.Opened)/$($h.FromKept)" '1/0'
        Assert-Equal $h.Coloured.Count 0 'read the old way: it has no coloured inputs'
        Assert-Equal $h.Found.Count 1
        $t = [CalcFlow.LoadTable]::Find($h, 'bracket', 'Calc')
        Assert-True ($null -ne $t) 'the table of forces is found'
        # the first row of three forces over typed cells: the one on row 7 stands over formulas and is the template's own
        Assert-Equal "$($t.Template)|$($t.Sheet)|$($t.At)|$($t.Fields -join ',')|$($t.ForceUnit)|$($t.MomentUnit)|$($t.MaxRows)" 'bracket|Calc|A4|Beam,LC,Fx,Fy,Mz|kip|kip-ft|2'
        Assert-Equal (@($t.Columns | ForEach-Object { "$($_.Heading)=$($_.Example)@$($_.LabelCell)" }) -join ';') 'Beam=1@A3;LC=101@B3;Fx (kip)=2.5@C3;Fy (kip)=1@D3;Mz (kip-ft)=4@E3'
        Assert-True ($null -eq [CalcFlow.LoadTable]::Find($h, 'bracket', 'Other')) 'a sheet with none has none'
        $k = [CalcFlow.Harvest]::Run($files, $lt)
        Assert-Equal "$($k.Opened)/$($k.FromKept)" '0/1'
        Assert-True ((Get-HarvestText $k) -ceq (Get-HarvestText $h)) 'the kept reading holds the table as it was found'
        Assert-Equal ([CalcFlow.LoadTable]::Find($k, 'bracket', 'Calc').At) 'A4'
    }
    finally { [CalcFlow.Harvest]::KeepDir = $keepWas }
}

Test 'a workbook that changed is read again, the others are not; another input fill reads them all again; a kept file that is cut short is passed over' {
    try {
        [CalcFlow.Harvest]::KeepDir = $keep
        # one workbook changes: a cell more
        $changed = $sheet.Replace("(T 'C10' 'Capacity')", '').Replace('<row r="10">', '<row r="10"><c r="B10"><v>7</v></c>')
        New-MiniXlsx (Join-Path $klib 'mini.xlsx') $changed '<definedName name="Cap">Calc!$D$10</definedName>'
        $h = [CalcFlow.Harvest]::Run($kfiles, $klib)
        Assert-Equal "$($h.Opened)/$($h.FromKept)" '1/2'
        [CalcFlow.Harvest]::KeepDir = ''
        $fresh = [CalcFlow.Harvest]::Run($kfiles, $klib)
        [CalcFlow.Harvest]::KeepDir = $keep
        Assert-True ((Get-HarvestText $h) -ceq (Get-HarvestText $fresh)) 'two kept and one read: as a fresh read of all three'
        # the input fills are part of what a reading is
        $fillsWas = [CalcFlow.Harvest]::InputFills
        try {
            [CalcFlow.Harvest]::InputFills = New-Object 'System.Collections.Generic.List[string]' (, [string[]]@('DDEBF7'))
            $h = [CalcFlow.Harvest]::Run($kfiles, $klib)
            Assert-Equal "$($h.Opened)/$($h.FromKept)" '3/0'
        }
        finally { [CalcFlow.Harvest]::InputFills = $fillsWas }
        # so is the version of the reader
        $verWas = [CalcFlow.Harvest]::KeepVersion
        try { [CalcFlow.Harvest]::KeepVersion = 'another'; $h = [CalcFlow.Harvest]::Run($kfiles, $klib); Assert-Equal "$($h.Opened)/$($h.FromKept)" '3/0' }
        finally { [CalcFlow.Harvest]::KeepVersion = $verWas }
        # a kept file cut short (a start that was stopped while writing is not one: it writes beside and renames)
        $h = [CalcFlow.Harvest]::Run($kfiles, $klib)
        Assert-Equal "$($h.Opened)/$($h.FromKept)" '0/3'
        foreach ($f in Get-ChildItem -LiteralPath $keep -Filter '*.bin') { $bytes = [IO.File]::ReadAllBytes($f.FullName); [IO.File]::WriteAllBytes($f.FullName, [byte[]]@($bytes[0..([Math]::Min(200, $bytes.Length - 2))])) }
        $h = [CalcFlow.Harvest]::Run($kfiles, $klib)
        Assert-Equal "$($h.Opened)/$($h.FromKept)" '3/0' 'none of them is read back in part'
        Assert-True ((Get-HarvestText $h) -ceq (Get-HarvestText $fresh))
        $h = [CalcFlow.Harvest]::Run($kfiles, $klib)
        Assert-Equal "$($h.Opened)/$($h.FromKept)" '0/3' 'and each is written again, whole'
        Assert-Equal @(Get-ChildItem -LiteralPath $keep -Filter '*.tmp').Count 0 'nothing half-written is left'
    }
    finally { [CalcFlow.Harvest]::KeepDir = $keepWas }
}

# Staad.Tests.ps1 -- STAAD on the models a project's calcs write (cs\Models.cs, the staad verb, Run STAAD on the Start
# tab). No STAAD is here: a made-up program stands for its engine. It is started the way the engine is (the word
# STAAD, the model's name, the options) and writes the results file the engine would, beside the model. The template
# and every number are made up.

$dir = New-TestDir 'staad'
$win = Test-CfWindows

# a program that stands for the engine. Kind: ok (ends normally, a warning), errors (ends, with an error), none
# (writes no results), hang (does not end)
function New-FakeStaad([string]$Name, [string]$Kind) {
    if ($win) {
        $path = Join-Path $dir "$Name.cmd"
        $body = switch ($Kind) {
            'ok' { "(echo  made-up results& echo   **WARNING- a made-up warning& echo    *********** END OF THE STAAD.Pro RUN ***********) > ""%~n2.anl""" }
            'errors' { "(echo  made-up results& echo  **ERROR- a made-up error& echo    *********** END OF THE STAAD.Pro RUN ***********) > ""%~n2.anl""" }
            'none' { 'rem writes nothing' }
            'hang' { 'ping -n 60 127.0.0.1 > nul' }
        }
        [IO.File]::WriteAllText($path, "@echo off`r`n$body`r`n")
    }
    else {
        $path = Join-Path $dir "$Name.sh"
        $body = switch ($Kind) {
            'ok' { 'printf " made-up results\n  **WARNING- a made-up warning\n   *********** END OF THE STAAD.Pro RUN ***********\n" > "${2%.std}.anl"' }
            'errors' { 'printf " made-up results\n **ERROR- a made-up error\n   *********** END OF THE STAAD.Pro RUN ***********\n" > "${2%.std}.anl"' }
            'none' { ': writes nothing' }
            'hang' { 'sleep 60' }
        }
        [IO.File]::WriteAllText($path, "#!/bin/sh`n$body`n")
        & chmod +x $path
    }
    return $path
}

Test 'how a STAAD output ends: its closing line, and its lines of stars with ERROR or WARNING' {
    $f = Join-Path $dir 'a.anl'
    [IO.File]::WriteAllText($f, " PAGE NO. 1`n  **WARNING- one`n ***WARNING - two`n   *********** END OF THE STAAD.Pro RUN ***********`n")
    $v = [CalcFlow.Staad]::Verdict($f)
    Assert-Equal "$($v.Ended)|$($v.Errors)|$($v.Warnings)|$($v.Ok)|$($v.Text)" 'True|0|2|True|ended normally, 0 errors, 2 warnings'
    [IO.File]::WriteAllText($f, " PAGE NO. 1`n **ERROR- the input stops here`n A LINE THAT SAYS ERROR IN PASSING`n")
    $v = [CalcFlow.Staad]::Verdict($f)
    Assert-Equal "$($v.Ok)|$($v.Text)" 'False|did not reach its end, 1 error, 0 warnings'
}

Test 'the engine is found where the Start tab says: the file itself, or a folder it is under; nothing where it is not' {
    $inst = Join-Path $dir 'install/STAAD/SProStaad'
    New-Item -ItemType Directory -Force -Path $inst | Out-Null
    $exe = Join-Path $inst 'SProStaad.exe'
    [IO.File]::WriteAllText($exe, 'not a program')
    Assert-Equal ([CalcFlow.Staad]::Find($exe)) ([IO.Path]::GetFullPath($exe))
    Assert-Equal ([CalcFlow.Staad]::Find((Join-Path $dir 'install'))) ([IO.Path]::GetFullPath($exe)) 'the installation folder is enough'
    Assert-Equal ([CalcFlow.Staad]::Find((Join-Path $dir 'no-such-folder'))) ''
}

Test 'a run is started in the model''s folder with the word STAAD, the model''s name and the options; one that does not end is stopped; one that writes no results or ends with errors is said' {
    $m = Join-Path $dir 'models'
    New-Item -ItemType Directory -Force -Path $m | Out-Null
    $rows = New-Object 'System.Collections.Generic.List[CalcFlow.ModelRow]'
    foreach ($n in 'First model', 'Second') { $r = New-Object CalcFlow.ModelRow; $r.StdName = "$n.std"; $r.Std = Join-Path $m "$n.std"; Set-Content -LiteralPath $r.Std -Value 'STAAD SPACE'; $rows.Add($r) }
    $lines = New-Object 'System.Collections.Generic.List[string]'
    $log = [Action[string]] { param($x) $lines.Add($x) }
    $res = [CalcFlow.Staad]::Run((New-FakeStaad 'engine-ok' 'ok'), '/s', $rows, 30, $log)
    Assert-Equal (@($res | ForEach-Object { "$($_.Ok)|$($_.Message)" }) -join ' ; ') 'True|ended normally, 0 errors, 1 warning ; True|ended normally, 0 errors, 1 warning'
    Assert-True ((Test-Path -LiteralPath (Join-Path $m 'First model.anl')) -and (Test-Path -LiteralPath (Join-Path $m 'Second.anl'))) 'the results are beside each model, a name with a space too'
    Assert-Match $lines[0] '^ok       First model\.std: ended normally, 0 errors, 1 warning \(\d+ s\)$'
    Remove-Item -LiteralPath (Join-Path $m 'First model.anl'), (Join-Path $m 'Second.anl')
    $one = New-Object 'System.Collections.Generic.List[CalcFlow.ModelRow]'; $one.Add($rows[0])
    $res = [CalcFlow.Staad]::Run((New-FakeStaad 'engine-errors' 'errors'), '/s', $one, 30, $null)
    Assert-Equal "$($res[0].Ok)|$($res[0].Message)" 'False|ended normally, 1 error, 0 warnings'
    Remove-Item -LiteralPath (Join-Path $m 'First model.anl')
    $res = [CalcFlow.Staad]::Run((New-FakeStaad 'engine-none' 'none'), '/s', $one, 30, $null)
    Assert-Equal "$($res[0].Ok)|$($res[0].Message)" 'False|STAAD ended and wrote no results (First model.anl is not there)'
    $res = [CalcFlow.Staad]::Run((New-FakeStaad 'engine-hang' 'hang'), '/s', $one, 2, $null)
    Assert-Equal "$($res[0].Ok)|$($res[0].Message)" 'False|STAAD had not ended after 2 seconds and was stopped'
    Assert-True ($res[0].Seconds -lt 20) 'it did not wait for the program'
    $res = [CalcFlow.Staad]::Run((Join-Path $dir 'no-such-engine'), '/s', $one, 5, $null)
    Assert-Match $res[0].Message '^STAAD could not be started \('
}

# ---- through the command line: a one-sheet template of a table of forces, marked as making a model
$lib = Join-Path $dir 'library'
New-Item -ItemType Directory -Force -Path $lib | Out-Null
$y = New-Object CalcFlow.XStyle; $y.Fill = 'FFFFFF99'
$s = New-Object CalcFlow.XOutSheet 'Anchors'
$k = 0; foreach ($h in 'Node #', 'L/C', 'FX (kip)', 'FY (kip)', 'FZ (kip)', 'Anchor ratio') { $s.Set(2, $k, $h); $k++ }
foreach ($r in 3..8) { foreach ($c in 0..4) { $s.Set($r, $c, (New-Object CalcFlow.XCell '', $y)) }; $s.Set($r, 5, (New-Object CalcFlow.XFormula "IF(A$($r + 1)=`"`",`"`",ABS(C$($r + 1))/20)", '')) }
$s.Set(3, 0, (New-Object CalcFlow.XCell 3, $y)); $s.Set(3, 1, (New-Object CalcFlow.XCell 1, $y)); $s.Set(3, 2, (New-Object CalcFlow.XCell 5, $y))
[CalcFlow.XlsxWriter]::Write((Join-Path $lib 'Plate Maker.xlsx'), [CalcFlow.XOutSheet[]]@($s), $null)
$anl = Join-Path $script:Fixtures 'frame-demo.anl'
$proj = Join-Path $dir 'proj'
$wb = Join-Path $proj 'CalcFlow.xlsx'
$t = 'T001 Plate-Maker'
$models = Join-Path $proj 'FilledInCalcs/frame-demo/STD Models'
function Set-StaadCells([object[]]$Cells) { $tmp = $wb + '.tmp'; Save-Cells $wb $tmp $Cells; Move-Item -LiteralPath $tmp -Destination $wb -Force }
# the cell of a setting on the Start tab
function Get-StartCell([string]$Setting) {
    $st = [CalcFlow.Xlsx]::Read($wb).Sheet('Start')
    for ($r = 0; $r -lt 80; $r++) { if ($st.Text($r, 0) -eq $Setting) { return "B$($r + 1)" } }
    throw "no setting '$Setting' on Start"
}
$said = { param($o, $like) @($o | Where-Object { $_ -like $like }).Count }
$modelRows = { @([CalcFlow.Xlsx]::Read(@(Get-ChildItem -LiteralPath (Join-Path $proj 'calcflow/reports') -Filter 'Design_Summary_*.xlsx' | Sort-Object LastWriteTime)[-1].FullName).TableRows('tblSummaryModels')) }

Test 'the Start tab has the three settings of STAAD, Manual to start with; the launcher and its step are written once a template makes a model' {
    $o = Invoke-CfCli new -Out $proj -Anl $anl -Templates $lib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $set = [CalcFlow.EngineerWorkbook]::Settings($wb)
    Assert-Equal "$($set['Run STAAD'])|$($set['STAAD program'])|$($set['STAAD options'])" 'Manual||/s'
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $proj 'Run STAAD.cmd'))) 'the one launcher is the menu'
    $b = [CalcFlow.Xlsx]::Read($wb)
    Set-StaadCells @(@('Connection Lib', 'A3', 'BP-1'), @('Connection Lib', 'B3', $t), @('Connection Lib', 'A4', 'BP-2'), @('Connection Lib', 'B4', $t), @('Model Config', 'H4', 'BP-1'), @('Model Config', 'H5', 'BP-2'),
        @($t, 'A6', 'BP-1'), @($t, 'A7', 'BP-2'), @('Templates', ((Get-Col $b 'Templates' 'Makes a model' 2) + '3'), 'Y'))
    $o = Invoke-CfCli refresh -Workbook $wb
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $proj 'Run STAAD.cmd'))) 'no launcher of its own: it is on the menu'
    $st = [CalcFlow.TemplateBook]::Open($wb).Sheet('Start')
    Assert-True (@($st.Cells.Values | Where-Object { $_.IsFormula -and $_.Formula -like 'HYPERLINK("CalcFlow.cmd"*Run STAAD*' }).Count -eq 1) 'the step that runs STAAD, on the Start tab'
    # the menu lists it once a template makes a model, and its choice runs the staad verb
    $m = @('6', 'Q' | & (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy Bypass -File (Join-Path $script:CalcFlow 'CalcFlow.ps1') menu -Workbook $wb 2>&1 | ForEach-Object { "$_" })
    Assert-Equal (& $said $m '  6  Run STAAD on the plate models*') 2 ($m -join "`n")
    Assert-Equal (& $said $m 'menu     Run STAAD on the plate models: *') 1 ($m -join "`n")
    Assert-Equal ([CalcFlow.XlsxCheck]::Tables($wb) + [CalcFlow.XlsxCheck]::Validations($wb)).Count 0
}

Test 'the staad verb runs STAAD on the model that is written, not on the one that waits for the macro, and the summary says how the run ended' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    $o = Invoke-CfCli staad -Workbook $wb
    Assert-Equal $LASTEXITCODE 2 ($o -join "`n")
    Assert-Equal (& $said $o '*Run calcs first*') 1 ($o -join "`n")
    $o = Invoke-CfCli calcs -Workbook $wb -Engine libreoffice
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'staad *') 0 'Run STAAD is Manual: Run calcs runs no STAAD'
    Assert-Equal (& $said $o 'models   2 calc(s) make a STAAD model, which you write with the template''s macro (the tool does not): 2 waiting*') 1 ($o -join "`n")
    # Run all on the same project: the calcs are done, and the run does not say it is done while models wait for their macro
    $o = Invoke-CfCli all -Workbook $wb -Anl $anl -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o "all      waits for you: 2 STAAD model(s) are not written or not analysed yet*") 1 ($o -join "`n")
    Assert-Equal (& $said $o '         Run all does not write a plate model: open its filled-in calc, run the template''s macro and save the .std where its line says') 1 ($o -join "`n")
    Assert-Equal (& $said $o '         (or set Write models = Automatic on the Start tab, and the run does it).') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      done:*') 0 ($o -join "`n")
    # nothing is written yet: nothing for STAAD to do
    $o = Invoke-CfCli staad -Workbook $wb -StaadProgram (New-FakeStaad 'engine' 'ok')
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'staad    no model waits for STAAD*') 1 ($o -join "`n")
    # the model of BP-1 is written (a made-up file stands for the macro's); no engine is named and none is installed
    Set-Content -LiteralPath (Join-Path $models "${t}_BP-1.std") -Value 'STAAD SPACE'
    if (-not $win) {
        $o = Invoke-CfCli staad -Workbook $wb
        Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
        Assert-Equal (& $said $o "staad    STAAD's engine (SProStaad.exe) was not found*'STAAD program' on the Start tab") 1 ($o -join "`n")
    }
    # the engine named on the Start tab
    Set-StaadCells @(, @('Start', (Get-StartCell 'STAAD program'), (New-FakeStaad 'engine' 'ok')))
    $o = Invoke-CfCli staad -Workbook $wb
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'staad    1 model(s) to analyse: *STAAD "<model>.std" /s') 1 ($o -join "`n")
    Assert-Equal (& $said $o "  ok       ${t}_BP-1.std: ended normally, 0 errors, 1 warning (*") 1 ($o -join "`n")
    Assert-Equal (& $said $o 'staad    1 model(s) analysed: 1 ended well, 0 did not') 1 ($o -join "`n")
    Assert-True (Test-Path -LiteralPath (Join-Path $models "${t}_BP-1.anl")) 'the results beside the model'
    Assert-Equal (& $said $o "  BP-2: Open ${t}_BP-2.xlsx, run its macro, and save the model as ${t}_BP-2.std in STD Models") 1 'the other model still waits for its macro'
    $rows = & $modelRows
    Assert-Equal (@($rows | ForEach-Object { "$($_['Connection']): $($_['.std'])/$($_['.anl'])/$($_['STAAD says'])" }) -join ' ; ') 'BP-1: Up to date/Up to date/ended normally, 0 errors, 1 warning ; BP-2: Missing//'
    # once more: its results are there, so STAAD is not run again
    $o = Invoke-CfCli staad -Workbook $wb
    Assert-Equal (& $said $o 'staad    no model waits for STAAD*') 1 ($o -join "`n")
}

Test 'Run STAAD = Automatic: Run calcs runs STAAD on a model written again since its results; results that end with errors are said, and the exit code says the run did not end well' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    Start-Sleep -Milliseconds 1100
    Set-Content -LiteralPath (Join-Path $models "${t}_BP-1.std") -Value 'STAAD SPACE, written again'
    Set-StaadCells @(@('Start', (Get-StartCell 'Run STAAD'), 'Automatic'), @('Start', (Get-StartCell 'STAAD program'), (New-FakeStaad 'engine-errors' 'errors')), @('Start', (Get-StartCell 'STAAD options'), '/h'))
    $o = Invoke-CfCli calcs -Workbook $wb -Engine libreoffice
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (& $said $o 'staad    1 model(s) to analyse: *STAAD "<model>.std" /h') 1 ($o -join "`n")
    Assert-Equal (& $said $o "  failed   ${t}_BP-1.std: ended normally, 1 error, 0 warnings (*") 1 ($o -join "`n")
    Assert-Equal (& $said $o "  BP-1: STAAD's results (${t}_BP-1.anl) hold 1 error(s): look at the model, write it again, and run it") 1 ($o -join "`n")
    $rows = & $modelRows
    Assert-Equal "$($rows[0]['.anl'])/$($rows[0]['STAAD says'])" 'Up to date/ended normally, 1 error, 0 warnings'
}

Test 'the largest plate stresses of a model are read from its results, kept until the results change, and listed in the summary, centres and corners apart; results with no stress table give none, with a note; results with no plate are a note' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    # the results of BP-1's model: a file laid out by hand as STAAD prints element stresses (PlateStress.Tests.ps1)
    $anlFile = Join-Path $models "${t}_BP-1.anl"
    Copy-Item -LiteralPath (Join-Path $script:Fixtures 'plate-demo.anl') -Destination $anlFile -Force
    (Get-Item -LiteralPath $anlFile).LastWriteTime = Get-Date
    Set-StaadCells @(, @('Start', (Get-StartCell 'Run STAAD'), 'Manual'))
    $csv = Join-Path $proj "calcflow/data/models/${t}_BP-1.stress.csv"
    $o = Invoke-CfCli staad -Workbook $wb
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'stresses 1 model(s): reading the plate stresses of their results') 1 ($o -join "`n")
    Assert-Equal @([CalcFlow.Csv]::ReadTable($csv) | Where-Object { $_['Kind'] -eq 'value' }).Count 16 'eight over the centres and eight over the corners'
    $rows = & $modelRows
    Assert-Equal "$($rows[0]['STAAD says'])|$($rows[0]['Von Mises max, centre (ksi)'])|$($rows[0]['Von Mises max, corner (ksi)'])|$($rows[0]['Next step'])" 'ended normally, 0 errors, 0 warnings|7.25|21.75|' 'the largest of the two faces, over the centres and over the corners, on the Models tab'
    Assert-Equal $rows[0]['Stress check'] 'STAAD printed no maxima' 'the file laid out by hand has none to hold the reading against'
    $book = [CalcFlow.Xlsx]::Read(@(Get-ChildItem -LiteralPath (Join-Path $proj 'calcflow/reports') -Filter 'Design_Summary_*.xlsx' | Sort-Object LastWriteTime)[-1].FullName)
    Assert-Equal (@($book.TableRows('tblSummaryModelStresses') | ForEach-Object { "$($_['Connection']) $($_['Point']) $($_['Quantity'])=$($_['Largest']) $($_['Unit']) el $($_['Element']) $($_['At']) $($_['Face']) LC $($_['Load case'])" -replace '  +', ' ' }) -join "`n") (@(
        'BP-1 Centre Von Mises, top=7.25 ksi el 2 centre top LC 1',
        'BP-1 Centre Von Mises, bottom=7.05 ksi el 2 centre bottom LC 1',
        'BP-1 Centre SMAX=7.4 ksi el 2 centre top LC 1',
        'BP-1 Centre SMIN=-7.2 ksi el 2 centre bottom LC 1',
        'BP-1 Centre TMAX=30 ksi el 1 centre top LC 2',
        'BP-1 Centre MX=0.8 kip-in/in el 2 centre LC 1',
        'BP-1 Centre MY=1.2 kip-in/in el 2 centre LC 1',
        'BP-1 Centre MXY=-0.25 kip-in/in el 1 centre LC 2',
        'BP-1 Corner Von Mises, top=20.9 ksi el 201 joint 6 top LC 2',
        'BP-1 Corner Von Mises, bottom=21.75 ksi el 201 joint 6 bottom LC 2',
        'BP-1 Corner SMAX=19.9 ksi el 1 joint 5 top LC 1',
        'BP-1 Corner SMIN=-22.3 ksi el 201 joint 6 bottom LC 2',
        'BP-1 Corner TMAX=13.6 ksi el 201 joint 6 bottom LC 2',
        'BP-1 Corner MX=-1.85 kip-in/in el 1 joint 5 LC 1',
        'BP-1 Corner MY=-1.1 kip-in/in el 201 joint 6 LC 2',
        'BP-1 Corner MXY=0.14 kip-in/in el 201 joint 6 LC 1') -join "`n")
    # the results have not changed: they are not read again
    $was = (Get-Item -LiteralPath $csv).LastWriteTimeUtc
    $o = Invoke-CfCli staad -Workbook $wb
    Assert-Equal (& $said $o 'stresses *') 0 ($o -join "`n")
    Assert-Equal (Get-Item -LiteralPath $csv).LastWriteTimeUtc $was
    # a file kept before the centres and the corners were told apart (no Point column) is read again
    [IO.File]::WriteAllText($csv, "Kind,Quantity,Value,Unit,Element,Joint,Face,Load Case,Text`r`nvalue,`"Von Mises, top`",20.9,ksi,201,6,top,2,`r`n")
    $o = Invoke-CfCli staad -Workbook $wb
    Assert-Equal (& $said $o 'stresses 1 model(s): reading the plate stresses of their results') 1 ($o -join "`n")
    Assert-Equal @([CalcFlow.Csv]::ReadTable($csv) | Where-Object { $_['Kind'] -eq 'value' -and $_['Point'] }).Count 16
    # a real output as the model's results (the probe's, STAAD.Pro 2025): the reading agrees with STAAD's own maxima
    Start-Sleep -Milliseconds 1100
    Copy-Item -LiteralPath (Join-Path (Join-Path (Join-Path (Join-Path $script:Repo 'scripts') 'lib') 'probes') 'plate-stress-probe.anl') -Destination $anlFile -Force
    (Get-Item -LiteralPath $anlFile).LastWriteTime = Get-Date
    $o = Invoke-CfCli staad -Workbook $wb
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o "  ${t}_BP-1.std: what was read agrees with STAAD's own maxima (5 tables)") 1 ($o -join "`n")
    $rows = & $modelRows
    Assert-Equal "$($rows[0]['STAAD says'])|$($rows[0]['Von Mises max, centre (ksi)'])|$($rows[0]['Von Mises max, corner (ksi)'])|$($rows[0]['Stress check'])|$($rows[0]['Stress note'])|$($rows[0]['Next step'])" "ended normally, 0 errors, 2 warnings|34.34|37.45|agrees with STAAD's own maxima (5 tables)||"
    # the Overview tab has the plate models' lines: how many, how many wait, the largest von Mises of each point, the check
    $over = @([CalcFlow.Xlsx]::Read(@(Get-ChildItem -LiteralPath (Join-Path $proj 'calcflow/reports') -Filter 'Design_Summary_*.xlsx' | Sort-Object LastWriteTime)[-1].FullName).TableRows('tblSummaryOverview') | Where-Object { $_['Part'] -eq 'Plate models' })
    Assert-Equal (@($over | ForEach-Object { "$($_['What'])=$($_['Value'])" }) -join ' ; ') "Models written from calcs=2 ; Waiting=1 ; Largest von Mises, centre (ksi)=34.34 ; Largest von Mises, corner (ksi)=37.45 ; Readings that agree with STAAD's own maxima=1 ; Readings that differ from them=0"
    Assert-Equal $over[2]['Where'] "BP-1: ${t}_BP-1.std, element 3, top face, case 1"
    Assert-Equal $over[3]['Where'] "BP-1: ${t}_BP-1.std, element 1 at joint 2, bottom face, case 1"
    # results that print no element stresses: none is listed, a note says so, and the model does not wait
    Start-Sleep -Milliseconds 1100
    $text = [IO.File]::ReadAllText((Join-Path $script:Fixtures 'plate-demo.anl'))
    [IO.File]::WriteAllText($anlFile, $text.Substring(0, $text.IndexOf('PRINT ELEMENT STRESSES ALL')) + "FINISH`r`n`r`n             *********** END OF THE STAAD.Pro RUN ***********`r`n")
    $o = Invoke-CfCli staad -Workbook $wb
    Assert-Equal (& $said $o "  ${t}_BP-1.std: the model prints no element stresses*no plate stress is reported") 1 ($o -join "`n")
    Assert-Equal (& $said $o '  BP-1: Its results give no plate stress*') 0 ($o -join "`n")
    $rows = & $modelRows
    Assert-Equal "$($rows[0]['Von Mises max, centre (ksi)'])|$($rows[0]['Von Mises max, corner (ksi)'])|$($rows[0]['Stress check'])|$($rows[0]['Next step'])" '|||'
    Assert-Match $rows[0]['Stress note'] '^the model prints no element stresses .* no plate stress is reported$'
    # results with no shell elements at all (a model that is no plate model): a note, and nothing waits for it
    Start-Sleep -Milliseconds 1100
    [IO.File]::WriteAllText($anlFile, " made-up results`r`n   *********** END OF THE STAAD.Pro RUN ***********`r`n")
    $o = Invoke-CfCli staad -Workbook $wb
    Assert-Equal (& $said $o "  ${t}_BP-1.std: the file has no shell elements*") 1 ($o -join "`n")
    Assert-Equal (& $said $o '  BP-1: Its results give no plate stress*') 0 ($o -join "`n")
    $rows = & $modelRows
    Assert-Equal "$($rows[0]['Von Mises max, centre (ksi)'])|$($rows[0]['Next step'])" '|'
    Assert-Match $rows[0]['Stress note'] '^the file has no shell elements .* it is not a plate model, or its input is not echoed$'
}

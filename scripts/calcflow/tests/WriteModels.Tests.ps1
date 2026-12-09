# WriteModels.Tests.ps1 -- the STAAD models of a project written by the tool (Write models = Automatic on the Start
# tab; ..\ModelWrite.ps1, the Write-Models stage, cs\Win32.cs MacroWatcher). The stage itself drives Excel and a
# template's macro, which are not here: a made-up program stands for them (-ModelWriter), given the filled-in copy and
# the model's path as the macro's Save As window would be. What is tested is everything around it: which models are
# due, the order (the calcs, the models, STAAD), a model that is not written left as it was, the logs, the settings.
# The window watcher has a test of its own at the end, on Windows and only when asked for (it opens real windows).
# The template and every number are made up.

. (Join-Path $script:CalcFlow 'ModelWrite.ps1')
$dir = New-TestDir 'writemodels'
$win = Test-CfWindows

# a program that stands for Excel and the macro: <program> <filled-in copy> <model>. Kind: ok (writes the model),
# none (writes nothing), fail (writes part of it and ends with exit code 3)
function New-FakeWriter([string]$Name, [string]$Kind) {
    if ($win) {
        $path = Join-Path $dir "$Name.cmd"
        $body = switch ($Kind) {
            'ok' { '(echo STAAD SPACE& echo * written from %~nx1& echo FINISH) > %2' }
            'none' { 'rem writes nothing' }
            'fail' { "(echo STAAD SPACE) > %2`r`nexit /b 3" }
        }
        [IO.File]::WriteAllText($path, "@echo off`r`n$body`r`n")
    }
    else {
        $path = Join-Path $dir "$Name.sh"
        $body = switch ($Kind) {
            'ok' { 'printf "STAAD SPACE\n* written from %s\nFINISH\n" "$(basename "$1")" > "$2"' }
            'none' { ': writes nothing' }
            'fail' { "printf 'STAAD SPACE\n' > `"`$2`"`nexit 3" }
        }
        [IO.File]::WriteAllText($path, "#!/bin/sh`n$body`n")
        & chmod +x $path
    }
    return $path
}
function New-FakeStaad([string]$Name) {
    if ($win) { $path = Join-Path $dir "$Name.cmd"; [IO.File]::WriteAllText($path, "@echo off`r`n(echo  made-up results& echo    *********** END OF THE STAAD.Pro RUN ***********) > ""%~n2.anl""`r`n") }
    else { $path = Join-Path $dir "$Name.sh"; [IO.File]::WriteAllText($path, "#!/bin/sh`nprintf "" made-up results\n   *********** END OF THE STAAD.Pro RUN ***********\n"" > ""`${2%.std}.anl""`n"); & chmod +x $path }
    return $path
}

Test 'a model is either written or left as it was: one that is there is set aside, and put back when the writer fails, writes nothing, or writes it empty' {
    $d = Join-Path $dir 'step'
    New-Item -ItemType Directory -Force -Path $d | Out-Null
    $std = Join-Path $d 'models/A.std'; $log = Join-Path $d 'logs/A.macro.log'
    # nothing there yet: written
    $r = Invoke-CfModelWrite -Std $std -LogPath $log -What ' (a test)' -Write { param($lines) [IO.File]::WriteAllText($std, 'first'); $lines.Add('  the writer said this') }
    Assert-Equal "$($r.Ok)|$($r.Message)|$([IO.File]::ReadAllText($std))" 'True||first'
    $text = [IO.File]::ReadAllText($log)
    Assert-Match $text 'writing .*A\.std \(a test\)'
    Assert-True ($text.Contains('the writer said this') -and $text.TrimEnd().EndsWith('written')) $text
    # one is there: set aside, and gone once the new one is written
    $r = Invoke-CfModelWrite -Std $std -LogPath $log -Write { param($lines) if (Test-Path -LiteralPath $std) { throw 'the old model was still in the way' }; [IO.File]::WriteAllText($std, 'second') }
    Assert-Equal "$($r.Ok)|$([IO.File]::ReadAllText($std))|$(Test-Path -LiteralPath ($std + '.before'))" 'True|second|False'
    # the writer fails after writing part of it: the old one is back
    $r = Invoke-CfModelWrite -Std $std -LogPath $log -Write { param($lines) [IO.File]::WriteAllText($std, 'half'); throw 'a window was not answered' }
    Assert-Equal "$($r.Ok)|$($r.Message)|$([IO.File]::ReadAllText($std))|$(Test-Path -LiteralPath ($std + '.before'))" 'False|a window was not answered|second|False'
    $text = [IO.File]::ReadAllText($log)
    Assert-True ($text.Contains('the model that was there is set aside') -and $text.Contains('the model that was there is put back') -and $text.Contains('not written: a window was not answered')) $text
    # the writer writes nothing, or an empty file
    $r = Invoke-CfModelWrite -Std $std -LogPath $log -Write { param($lines) }
    Assert-Equal "$($r.Ok)|$([IO.File]::ReadAllText($std))" 'False|second'
    Assert-Match $r.Message '^no model was written at '
    $r = Invoke-CfModelWrite -Std $std -LogPath $log -Write { param($lines) [IO.File]::WriteAllText($std, '') }
    Assert-Equal "$($r.Ok)|$($r.Message)|$([IO.File]::ReadAllText($std))" 'False|the model was written empty|second'
    # the writer saves under another name: the log names what appeared in the folder
    $r = Invoke-CfModelWrite -Std $std -LogPath $log -Write { param($lines) [IO.File]::WriteAllText($std + '.txt', 'a model under another name') }
    Assert-Equal "$($r.Ok)|$([IO.File]::ReadAllText($std))" 'False|second'
    Assert-True ([IO.File]::ReadAllText($log).Contains("written in the model's folder during this: A.std.txt")) ([IO.File]::ReadAllText($log))
    # nothing was there and the writer fails: nothing is left
    $new = Join-Path $d 'models/B.std'
    $r = Invoke-CfModelWrite -Std $new -LogPath (Join-Path $d 'logs/B.macro.log') -Write { param($lines) [IO.File]::WriteAllText($new, 'half'); throw 'stopped' }
    Assert-Equal "$($r.Ok)|$(Test-Path -LiteralPath $new)" 'False|False'
}

Test 'which macro: the one named on the Setup Templates tab, else the one macro the workbook''s buttons call; several, or none, is said with what to do' {
    Assert-Equal ((@("'My Book.xlsm'!Module1.WriteModel", 'WriteModel', '[0]!WriteModel', ' Book.xlsm!Sheet1.Go ') | ForEach-Object { Get-CfMacroName $_ }) -join ' | ') 'Module1.WriteModel | WriteModel | WriteModel | Sheet1.Go'
    # a made-up workbook: sheets with shapes (a macro assigned, or none) and command buttons
    function New-Sheet([string]$Name, [object[]]$Shapes, [object[]]$Buttons) {
        $ws = [pscustomobject]@{ Name = $Name; CodeName = ($Name -replace ' ', ''); Shapes = $Shapes; Controls = $Buttons }
        $ws | Add-Member -MemberType ScriptMethod -Name OLEObjects -Value { return $this.Controls }
        return $ws
    }
    $shape = { param($n, $a) [pscustomobject]@{ Name = $n; OnAction = $a } }
    $one = [pscustomobject]@{ Name = 'Plate.xlsm'; Worksheets = @((New-Sheet 'Data' @((& $shape 'Picture 1' '')) @()), (New-Sheet 'STAAD Model' @((& $shape 'Button 3' "'Plate.xlsm'!WriteModel"), (& $shape 'Button 4' 'WriteModel')) @())) }
    $p = Select-CfModelMacro -Workbook $one
    Assert-Equal "$($p.Name)|$($p.Sheet)|$($p.Why)" "WriteModel|STAAD Model|the button 'Button 3' on sheet 'STAAD Model'"
    $two = [pscustomobject]@{ Name = 'Plate.xlsm'; Worksheets = @((New-Sheet 'Data' @((& $shape 'Button 1' 'ClearInputs')) @()), (New-Sheet 'STAAD Model' @((& $shape 'Button 3' 'WriteModel')) @([pscustomobject]@{ Name = 'CommandButton1'; progID = 'Forms.CommandButton.1' }))) }
    Assert-Throws { Select-CfModelMacro -Workbook $two } "^3 macros are on buttons of Plate\.xlsm: ClearInputs, STAADModel\.CommandButton1_Click, WriteModel\. Give the one that writes the model as 'Model macro' on the Setup Templates tab\.$"
    $p = Select-CfModelMacro -Workbook $two -Macro 'WriteModel'
    Assert-Equal "$($p.Name)|$($p.Sheet)|$($p.Why)" "WriteModel|STAAD Model|'Model macro' on the Setup Templates tab"
    $p = Select-CfModelMacro -Workbook $two -Macro 'Module9.NotOnAButton'
    Assert-Equal "$($p.Name)|$($p.Sheet)" 'Module9.NotOnAButton|' 'a macro no button calls is run as named, on the sheet the workbook opens on'
    $none = [pscustomobject]@{ Name = 'Plain.xlsx'; Worksheets = @((New-Sheet 'Data' @() @())) }
    Assert-Throws { Select-CfModelMacro -Workbook $none } "^no button with a macro was found in Plain\.xlsx: give the macro's name as 'Model macro' on the Setup Templates tab$"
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
$logs = Join-Path $proj 'calcflow/data/models'
function Set-Cells([object[]]$Cells) { $tmp = $wb + '.tmp'; Save-Cells $wb $tmp $Cells; Move-Item -LiteralPath $tmp -Destination $wb -Force }
function Get-StartCell([string]$Setting) {
    $st = [CalcFlow.Xlsx]::Read($wb).Sheet('Start')
    for ($r = 0; $r -lt 80; $r++) { if ($st.Text($r, 0) -eq $Setting) { return "B$($r + 1)" } }
    throw "no setting '$Setting' on Start"
}
$said = { param($o, $like) @($o | Where-Object { $_ -like $like }).Count }
$at = { param($o, $like) $i = 0; foreach ($l in $o) { if ($l -like $like) { return $i }; $i++ }; return -1 }
$modelRows = { @([CalcFlow.Xlsx]::Read(@(Get-ChildItem -LiteralPath (Join-Path $proj 'calcflow/reports') -Filter 'Design_Summary_*.xlsx' | Sort-Object LastWriteTime)[-1].FullName).TableRows('tblSummaryModels')) }
$ok = New-FakeWriter 'writer-ok' 'ok'

Test 'the Start tab has Write models, Manual to start with; the Setup Templates tab has Model macro, and what is typed there reaches the model' {
    $o = Invoke-CfCli new -Out $proj -Anl $anl -Templates $lib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal ([CalcFlow.EngineerWorkbook]::Settings($wb)['Write models']) 'Manual'
    $b = [CalcFlow.Xlsx]::Read($wb)
    $mm = Get-Col $b 'Setup Templates' 'Model macro' 2
    $heads = @(0..40 | ForEach-Object { $b.Sheet('Setup Templates').Text(1, $_).Trim() })
    Assert-Equal ([Array]::IndexOf($heads, 'Model macro')) ([Array]::IndexOf($heads, 'Makes a model') + 1) 'beside Makes a model'
    Set-Cells @(@('1 Connections', 'A3', 'BP-1'), @('1 Connections', 'B3', $t), @('1 Connections', 'A4', 'BP-2'), @('1 Connections', 'B4', $t), @('2 Beam ends', 'H4', 'BP-1'), @('2 Beam ends', 'H5', 'BP-2'),
        @($t, 'A6', 'BP-1'), @($t, 'A7', 'BP-2'), @('Setup Templates', ((Get-Col $b 'Setup Templates' 'Makes a model' 2) + '3'), 'Y'), @('Setup Templates', ($mm + '3'), 'Module1.WriteModel'))
    $o = Invoke-CfCli refresh -Workbook $wb
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wb)
    $heads = @(0..40 | ForEach-Object { $b.Sheet('Setup Templates').Text(1, $_).Trim() })
    Assert-Equal $b.Sheet('Setup Templates').Text(2, [Array]::IndexOf($heads, 'Model macro')) 'Module1.WriteModel' 'a refresh keeps it'
    Assert-Equal ([CalcFlow.EngineerWorkbook]::Settings($wb)['Write models']) 'Manual'
    Assert-Equal ([CalcFlow.XlsxCheck]::Tables($wb) + [CalcFlow.XlsxCheck]::Validations($wb)).Count 0
    $o = Invoke-CfCli check -Workbook $wb
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $set = [CalcFlow.PlanSet]::Load((Join-Path $proj 'calcflow/plan'))
    $libNow = [CalcFlow.Library]::Load($set.Source('library'))
    Assert-Equal (@([CalcFlow.Models]::Build($set, $libNow, (Join-Path $proj 'calcflow'), $set.DefaultRev, $false) | ForEach-Object { "$($_.Mark)=$($_.Macro)" }) -join ' ') 'BP-1=Module1.WriteModel BP-2=Module1.WriteModel'
}

Test 'Manual: Run calcs writes no model, and its line says the models are yours to write' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    $o = Invoke-CfCli calcs -Workbook $wb -Engine libreoffice -ModelWriter $ok
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'models   2 calc(s) make a STAAD model, which you write with the template''s macro (the tool does not): 2 waiting*') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'models   * model(s) to write*') 0 ($o -join "`n")
    Assert-Equal @(Get-ChildItem -LiteralPath $models -Filter '*.std' -ErrorAction SilentlyContinue).Count 0
}

Test 'Automatic: the models that wait are written from their filled-in copies after the calcs and before STAAD; each has its log; one that is written is not written again' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    Set-Cells @(@('Start', (Get-StartCell 'Write models'), 'Automatic'), @('Start', (Get-StartCell 'Run STAAD'), 'Automatic'), @('Start', (Get-StartCell 'STAAD program'), (New-FakeStaad 'engine')))
    $o = Invoke-CfCli calcs -Workbook $wb -Engine libreoffice -ModelWriter $ok
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $iw = & $at $o 'models   2 model(s) to write from their filled-in copies*'; $is = & $at $o 'staad    2 model(s) to analyse:*'; $ir = & $at $o 'run      *'
    Assert-True ($ir -ge 0 -and $iw -gt $ir -and $is -gt $iw) "the calcs ($ir), then the models ($iw), then STAAD ($is)`n$($o -join "`n")"
    Assert-Equal (& $said $o "  written  ${t}_BP-?.std") 2 ($o -join "`n")
    Assert-Equal (& $said $o 'models   2 model(s): 2 written, 0 not') 1 ($o -join "`n")
    foreach ($mark in 'BP-1', 'BP-2') {
        $text = [IO.File]::ReadAllText((Join-Path $models "${t}_$mark.std"))
        Assert-Match $text "written from $([regex]::Escape("${t}_$mark"))\.xlsx" 'the writer was given the connection''s own filled-in copy and the model''s own place'
        $log = [IO.File]::ReadAllText((Join-Path $logs "${t}_$mark.macro.log"))
        Assert-True ($log.Contains("${t}_$mark.std") -and $log.TrimEnd().EndsWith('written')) $log
    }
    $rows = & $modelRows
    Assert-Equal (@($rows | ForEach-Object { "$($_['Connection']): $($_['.std'])/$($_['.anl'])/$($_['Next step'])" }) -join ' ; ') 'BP-1: Up to date/Up to date/ ; BP-2: Up to date/Up to date/'
    Assert-Equal (& $said $o 'models   2 calc(s) make a STAAD model, which the tool writes by running the template''s macro (Write models = Automatic; one it could not write is yours): 0 waiting*') 1 ($o -join "`n")
    # again: nothing waits
    $was = (Get-Item -LiteralPath (Join-Path $models "${t}_BP-1.std")).LastWriteTimeUtc
    $o = Invoke-CfCli calcs -Workbook $wb -Engine libreoffice -ModelWriter $ok
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'models   no model waits to be written*') 1 ($o -join "`n")
    Assert-Equal (Get-Item -LiteralPath (Join-Path $models "${t}_BP-1.std")).LastWriteTimeUtc $was
}

Test 'a model that could not be written is left as it was: the one that was there is back, the line says why and where the log is, the others go on, and the run ends with 1' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    # BP-1's model is older than its calc: it waits to be written again. BP-2's is current.
    $std = Join-Path $models "${t}_BP-1.std"
    [IO.File]::WriteAllText($std, "STAAD SPACE`n* the model as it was`n")
    (Get-Item -LiteralPath $std).LastWriteTime = (Get-Date).AddDays(-2)
    $two = (Get-Item -LiteralPath (Join-Path $models "${t}_BP-2.std")).LastWriteTimeUtc
    $o = Invoke-CfCli calcs -Workbook $wb -Engine libreoffice -ModelWriter (New-FakeWriter 'writer-fail' 'fail')
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (& $said $o 'models   1 model(s) to write from their filled-in copies*') 1 ($o -join "`n")
    Assert-Equal (& $said $o "  failed   ${t}_BP-1.std: the writer ended with exit code 3") 1 ($o -join "`n")
    Assert-Equal (& $said $o "           It is as it was: write it by hand with the template's macro. What the macro showed is in *${t}_BP-1.macro.log") 1 ($o -join "`n")
    Assert-Equal (& $said $o 'models   1 model(s): 0 written, 1 not') 1 ($o -join "`n")
    Assert-Equal ([IO.File]::ReadAllText($std)) "STAAD SPACE`n* the model as it was`n" 'the model that was there is back, not the half the writer left'
    Assert-True (-not (Test-Path -LiteralPath ($std + '.before'))) 'nothing is left aside'
    $log = [IO.File]::ReadAllText((Join-Path $logs "${t}_BP-1.macro.log"))
    Assert-True ($log.Contains('the model that was there is put back') -and $log.Contains('not written: the writer ended with exit code 3')) $log
    Assert-Equal (Get-Item -LiteralPath (Join-Path $models "${t}_BP-2.std")).LastWriteTimeUtc $two 'the model that was current is not touched'
    $rows = & $modelRows
    Assert-Match $rows[0]['Next step'] '^The calc ran again after the model was written: open .* run its macro, and save over ' 'the manual step stays'
    # a writer that writes nothing
    $o = Invoke-CfCli calcs -Workbook $wb -Engine libreoffice -ModelWriter (New-FakeWriter 'writer-none' 'none')
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (& $said $o "  failed   ${t}_BP-1.std: no model was written at *${t}_BP-1.std") 1 ($o -join "`n")
    # and one that writes it: the run is whole again, and STAAD runs on the new model
    $o = Invoke-CfCli calcs -Workbook $wb -Engine libreoffice -ModelWriter $ok
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o "  written  ${t}_BP-1.std") 1 ($o -join "`n")
    Assert-Equal (& $said $o 'staad    1 model(s) to analyse:*') 1 ($o -join "`n")
    $rows = & $modelRows
    Assert-Equal "$($rows[0]['.std'])/$($rows[0]['.anl'])/$($rows[0]['Next step'])" 'Up to date/Up to date/'
}

Test 'Run all hands the choice on, and says of a model the tool could not write that it has its reason and its log' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    $std = Join-Path $models "${t}_BP-2.std"
    (Get-Item -LiteralPath $std).LastWriteTime = (Get-Date).AddDays(-2)
    $o = Invoke-CfCli all -Workbook $wb -Anl $anl -Engine libreoffice -NoOpen -ModelWriter (New-FakeWriter 'writer-none-2' 'none')
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (& $said $o "  failed   ${t}_BP-2.std: no model was written at *") 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      stopped: the lines above say what to fix. Then run Run all again.') 1 ($o -join "`n")
    $o = Invoke-CfCli all -Workbook $wb -Anl $anl -Engine libreoffice -NoOpen -ModelWriter $ok
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'all      done:*') 1 ($o -join "`n")
}

Test 'on a machine without Excel the choice is said, and the models are left to be written by hand' {
    if ($win -and ($null -ne [Type]::GetTypeFromProgID('Excel.Application'))) { Write-Host '        (Excel is here: skipped)' -ForegroundColor DarkGray; return }
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    $std = Join-Path $models "${t}_BP-2.std"
    (Get-Item -LiteralPath $std).LastWriteTime = (Get-Date).AddDays(-2)
    $o = Invoke-CfCli calcs -Workbook $wb -Engine libreoffice
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o '`[note `] Write models = Automatic needs Excel on this machine: 1 model(s) are left for you to write with the template''s macro') 1 ($o -join "`n")
}

# ---- the window watcher, against real windows: Windows only, and only when asked for (CALCFLOW_UI_TESTS=1), since
# it opens a Save As window and a message on the desktop for a few seconds. A second PowerShell stands for Excel and
# the macro: it shows a Save As window, writes the file under the name it is given back, and shows a message.
Test 'the watcher types the model''s path into a Save As window, presses Save, and presses the one button of the message after it (Windows, on request)' {
    if (-not $win -or $env:CALCFLOW_UI_TESTS -ne '1') { Write-Host '        (opens real windows: run on Windows with CALCFLOW_UI_TESTS=1)' -ForegroundColor DarkGray; return }
    $d = Join-Path $dir 'watcher'
    New-Item -ItemType Directory -Force -Path $d | Out-Null
    $target = Join-Path $d 'made by the watcher.std'
    if (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target -Force }
    $macro = Join-Path $d 'macro.ps1'
    [IO.File]::WriteAllText($macro, @'
Add-Type -AssemblyName System.Windows.Forms
$owner = New-Object System.Windows.Forms.Form
$owner.TopMost = $true
$dlg = New-Object System.Windows.Forms.SaveFileDialog
$dlg.Title = 'Save As'
$dlg.Filter = 'STAAD files (*.std)|*.std'
$dlg.FileName = 'model.std'
if ($dlg.ShowDialog($owner) -eq [System.Windows.Forms.DialogResult]::OK) {
    [IO.File]::WriteAllText($dlg.FileName, "STAAD SPACE`r`nFINISH`r`n")
    [void][System.Windows.Forms.MessageBox]::Show($owner, 'The model was saved.', 'Made-up macro')
}
'@)
    $exe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $p = Start-Process -FilePath $exe -ArgumentList @('-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-File', "`"$macro`"") -PassThru
    $w = New-Object CalcFlow.MacroWatcher -ArgumentList @([int]$p.Id, $target)
    $w.MaxSeconds = 60
    $w.Armed = $true
    $w.Start()
    $ended = $p.WaitForExit(60000)
    $w.Stop()
    if (-not $ended) { try { $p.Kill() } catch { } }
    Assert-True $ended ("the made-up macro did not end:`n" + ($w.Log -join "`n"))
    Assert-Equal "$($w.Aborted)|$($w.FileWindows)|$($w.Messages)" 'False|1|1' ($w.Log -join "`n")
    Assert-True (Test-Path -LiteralPath $target) ($w.Log -join "`n")
    Assert-True (@($w.Log | Where-Object { $_ -like "*message 'Made-up macro': `"The model was saved.`", pressed 'OK'" }).Count -eq 1) ($w.Log -join "`n")
}

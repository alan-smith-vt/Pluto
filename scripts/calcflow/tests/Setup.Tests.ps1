# Setup.Tests.ps1 -- a master workbook and the projects set up from it (CalcFlow.ps1 master, setup; Setup.cmd).
# The master is a CalcFlow.xlsx with no model, in a central folder: the templates, the connection marks and their
# inputs are set up there once. Setup.cmd, copied into a project's folder, gives the folder its frame workbook (the one
# that is there, or one written from the STAAD model, the .std, that is there), a copy of the master, and every
# launcher. A master can also be made from a project's workbook, without that project's model. The frame workbooks are
# Pluto's (scripts\frame\Build-Frame.ps1), which writes nothing inside the repo, so everything is in a temporary
# folder outside it; workbooks are copied to the tests' own folder for the checks of the run. Every name and number
# is made up.

$dir = New-TestDir 'setup'
$win = Test-CfWindows
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('calcflow-setup-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
$central = Join-Path $tmp 'central'
$lib = Join-Path $tmp 'library'
New-Item -ItemType Directory -Force -Path $central, $lib | Out-Null
$anl = Join-Path $script:Fixtures 'frame-demo.anl'
$master = Join-Path $central 'CalcFlow.xlsx'

# a one-sheet template
$y = New-Object CalcFlow.XStyle; $y.Fill = 'FFFFFF99'
$s = New-Object CalcFlow.XOutSheet 'Check'
$s.Set(1, 0, 'Capacity (kip)'); $s.Set(1, 1, (New-Object CalcFlow.XCell 30, $y))
$s.Set(2, 0, 'Demand (kip)'); $s.Set(2, 1, (New-Object CalcFlow.XCell 12, $y))
$s.Set(3, 0, 'Governing ratio'); $s.Set(3, 1, (New-Object CalcFlow.XFormula 'B3/B2', '0.4'))
[CalcFlow.XlsxWriter]::Write((Join-Path $lib 'Tie Check.xlsx'), [CalcFlow.XOutSheet[]]@($s), $null)

$said = { param($o, $like) @($o | Where-Object { $_ -like $like }).Count }
function Set-Cells([string]$File, [object[]]$Cells) { $t = $File + '.tmp'; Save-Cells $File $t $Cells; Move-Item -LiteralPath $t -Destination $File -Force }
function Get-StartCell([string]$Book, [string]$Setting) {
    $st = [CalcFlow.Xlsx]::Read($Book).Sheet('Start')
    for ($r = 0; $r -lt 80; $r++) { if ($st.Text($r, 0) -eq $Setting) { return "B$($r + 1)" } }
    throw "no setting '$Setting' on Start"
}
function Invoke-Frame {
    $exe = (Get-Process -Id $PID).Path
    return @(& $exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path (Join-Path (Join-Path $script:Repo 'scripts') 'frame') 'Build-Frame.ps1') @args 2>&1 | ForEach-Object { "$_" })
}
$portal = @'
STAAD SPACE
UNIT INCHES KIP
JOINT COORDINATES
1 0 0 0; 2 0 144 0; 3 240 144 0; 4 240 0 0
MEMBER INCIDENCES
1 1 2; 2 2 3; 3 3 4
DEFINE MATERIAL START
ISOTROPIC STEEL
E 29000
POISSON 0.3
DENSITY 0.000283
ALPHA 6.5e-06
DAMP 0.03
END DEFINE MATERIAL
MEMBER PROPERTY AMERICAN
1 TO 3 PRIS YD 12 ZD 8
CONSTANTS
MATERIAL STEEL ALL
SUPPORTS
1 4 FIXED
LOAD 1 LOADTYPE Dead TITLE DL
MEMBER LOAD
2 UNI GY -0.1
PERFORM ANALYSIS
PRINT MEMBER FORCES ALL
PRINT SUPPORT REACTIONS
FINISH
'@

Test 'master writes a workbook with no model, its launchers, and Setup.cmd with the paths of the tool, the master and the templates folder' {
    $o = Invoke-CfCli master -Out $central -Templates $lib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (Test-Path -LiteralPath $master) 'the master'
    Assert-Equal @([CalcFlow.Xlsx]::Read($master).TableRows('tblModelConfig') | Where-Object { $_['Beam ID'] }).Count 0 'it has no model'
    $set = [CalcFlow.EngineerWorkbook]::Settings($master)
    Assert-Equal "$($set['Templates folder'])|$($set['Frame workbook'])" "$lib|"
    $cmd = [IO.File]::ReadAllText((Join-Path $central 'Setup.cmd'))
    Assert-Match $cmd 'CalcFlow\.ps1" setup -Out "%~dp0\." -Master "'
    Assert-True ($cmd.Contains('-Master "' + $master + '" -Templates "' + $lib + '"')) $cmd
    Assert-Match $cmd "`r`npause`r`n$"
    Assert-Equal (@(Get-ChildItem -LiteralPath $central -Filter '*.cmd' | ForEach-Object { $_.Name } | Sort-Object) -join ' | ') 'CalcFlow.cmd | Setup.cmd' 'the master''s folder: Setup, and the menu'
    Assert-Equal (& $said $o '*copy Setup.cmd into the project''s folder and double-click it there.') 1 ($o -join "`n")
    # again, on the master that is there: it is kept, and Setup.cmd is written again
    Remove-Item -LiteralPath (Join-Path $central 'Setup.cmd')
    $was = [CalcFlow.SharedFile]::Sha256($master)
    $o = Invoke-CfCli master -Out $central -Templates $lib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'kept     *CalcFlow.xlsx: the master is yours once written*') 1 ($o -join "`n")
    Assert-Equal ([CalcFlow.SharedFile]::Sha256($master)) $was
    Assert-True (Test-Path -LiteralPath (Join-Path $central 'Setup.cmd'))
}

Test 'a master kept current: Refresh on a workbook with no model keeps what is set up in it' {
    # a mark and its inputs, set up in the master once for every project
    Set-Cells $master @(@('1 Connections', 'A3', 'TC-1'), @('1 Connections', 'B3', 'T001 Tie-Check'), @('T001 Tie-Check', 'A6', 'TC-1'), @('T001 Tie-Check', 'B6', 45))
    $o = Invoke-CfCli refresh -Workbook $master -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'No model has been read yet*2 Beam ends and 3 Load cases stay as they are.') 1 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($master)
    Assert-Equal "$($b.Sheet('1 Connections').Text(2, 0))|$($b.Sheet('1 Connections').Text(2, 1))|$($b.Sheet('T001 Tie-Check').Text(5, 0))|$($b.Sheet('T001 Tie-Check').Text(5, 1))" 'TC-1|T001 Tie-Check|TC-1|45'
    Assert-Equal ([CalcFlow.XlsxCheck]::Tables($master) + [CalcFlow.XlsxCheck]::Validations($master)).Count 0
}

function Set-Std([string]$Path) { [IO.File]::WriteAllText($Path, ($portal -replace "`r?`n", "`r`n")) }
if ($win) { $engine = Join-Path $tmp 'engine.cmd'; [IO.File]::WriteAllText($engine, "@echo off`r`ncopy /y ""$anl"" ""%~n2.anl"" > nul`r`n") }
else { $engine = Join-Path $tmp 'engine.sh'; [IO.File]::WriteAllText($engine, "#!/bin/sh`ncp ""$anl"" ""`${2%.std}.anl""`n"); & chmod +x $engine }

Test 'Setup in a folder with the project''s STAAD model: the frame workbook is written from it under the model''s own name and the model left as it is; a copy of the master names the workbook; the launchers; Run all then writes nothing' {
    $proj = Join-Path $tmp 'Pipe Rack'
    New-Item -ItemType Directory -Force -Path $proj | Out-Null
    $std = Join-Path $proj 'Pipe Rack.std'
    Set-Std $std
    $was = [CalcFlow.SharedFile]::Sha256($std)
    $o = Invoke-CfCli setup -Out (Join-Path $proj '.') -Master $master -Templates $lib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'frame    none is here: writing it from the STAAD model Pipe Rack.std, which is left as it is') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'frame    Pipe Rack.xlsx: the model from here on. Pipe Rack.std is left as it is until the workbook changes.') 1 ($o -join "`n")
    Assert-Equal (& $said $o '         Run all then asks before it writes Pipe Rack.std from the workbook, every time, and keeps a dated copy of a model the tool did not write.') 1 ($o -join "`n")
    foreach ($f in 'Pipe Rack.xlsx', 'CalcFlow.xlsx', 'CalcFlow.cmd') { Assert-True (Test-Path -LiteralPath (Join-Path $proj $f)) "$f in the project's folder" }
    # one launcher in the folder: the menu. The frame workbook has none of its own, and its Start sheet's link opens the menu
    Assert-Equal (@(Get-ChildItem -LiteralPath $proj -Filter '*.cmd' | ForEach-Object { $_.Name }) -join ' | ') 'CalcFlow.cmd'
    Assert-Equal (& $said $o '*no launcher written: the Start sheet''s link opens CalcFlow.cmd*') 1 ($o -join "`n")
    $fs = [CalcFlow.TemplateBook]::Open((Join-Path $proj 'Pipe Rack.xlsx')).Sheet('Start')
    Assert-Equal @($fs.Cells.Values | Where-Object { $_.IsFormula -and $_.Formula -like 'HYPERLINK("CalcFlow.cmd"*' }).Count 1 'the frame workbook links to the project''s menu'
    Assert-True ([CalcFlow.Flow]::IsFrameWorkbook((Join-Path $proj 'Pipe Rack.xlsx'))) 'it is a frame workbook'
    Assert-Equal ([CalcFlow.Flow]::FrameBase((Join-Path $proj 'Pipe Rack.xlsx'))) (Join-Path $proj 'Pipe Rack') 'its .std is the model itself'
    Assert-Equal ([CalcFlow.SharedFile]::Sha256($std)) $was 'the STAAD model is not touched'
    $wb = Join-Path $proj 'CalcFlow.xlsx'
    $set = [CalcFlow.EngineerWorkbook]::Settings($wb)
    Assert-Equal "$($set['Frame workbook'])|$($set['Templates folder'])" "Pipe Rack.xlsx|$lib"
    $b = [CalcFlow.Xlsx]::Read($wb)
    Assert-Equal "$($b.Sheet('1 Connections').Text(2, 0))|$($b.Sheet('T001 Tie-Check').Text(5, 1))" 'TC-1|45' 'the master''s connections and their inputs are in the project'
    Assert-Equal ([CalcFlow.XlsxCheck]::Tables($wb) + [CalcFlow.XlsxCheck]::Validations($wb)).Count 0
    Assert-Equal ([CalcFlow.EngineerWorkbook]::Settings($master)['Frame workbook']) '' 'the master is not changed'
    Assert-Equal (& $said $o 'next     1. Open Pipe Rack.xlsx and finish the model there*') 1 ($o -join "`n")
    Copy-Item -LiteralPath $wb -Destination (Join-Path $dir 'CalcFlow from master.xlsx') -Force
    # again: nothing that is there is written over
    $h1 = [CalcFlow.SharedFile]::Sha256($wb); $h2 = [CalcFlow.SharedFile]::Sha256((Join-Path $proj 'Pipe Rack.xlsx'))
    $o = Invoke-CfCli setup -Out $proj -Master $master -Templates $lib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'frame    Pipe Rack.xlsx: named on CalcFlow.xlsx''s Start tab') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'kept     *CalcFlow.xlsx: it is yours once written, and is never written over') 1 ($o -join "`n")
    Assert-Equal "$([CalcFlow.SharedFile]::Sha256($wb))|$([CalcFlow.SharedFile]::Sha256((Join-Path $proj 'Pipe Rack.xlsx')))" "$h1|$h2"
    # Run all from there: the workbook was read from the model, so the two are one: nothing is written, and STAAD runs
    # on the model as the engineer left it
    $o = Invoke-CfCli all -Workbook $wb -NoOpen -StaadProgram $engine
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'all      the STAAD model: Pipe Rack.std and Pipe Rack.xlsx are one model, nothing to write') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      STAAD: analysing Pipe Rack.std (it has no results yet):*') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      waits for you: no beam end has a connection yet.') 1 ($o -join "`n")
    Assert-Equal ([CalcFlow.SharedFile]::Sha256($std)) $was 'the STAAD model the project started from is still as it was'
    Assert-Equal @(Get-ChildItem -LiteralPath $proj -Filter '*.std').Count 1 'no other .std is written'
}

Test 'the menu, what CalcFlow.cmd runs: a project lists Run all, Refresh, Check, the STAAD model and the 3D view, and Enter alone is Run all; a master lists Refresh only' {
    $proj = Join-Path $tmp 'Pipe Rack'
    $wb = Join-Path $proj 'CalcFlow.xlsx'
    $exe = (Get-Process -Id $PID).Path
    # (the keys as typed into its window, one a line)
    $menu = { param($keys, $book) @($keys | & $exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $script:CalcFlow 'CalcFlow.ps1') menu -Workbook $book -NoOpen -StaadProgram $engine 2>&1 | ForEach-Object { "$_" }) }
    $o = & $menu @('3', 'x', 'Q') $wb
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    foreach ($line in '  1  Run all*', '  2  Refresh the workbook*', '  3  Check only*', '  4  Write the STAAD model*writes the .std from Pipe Rack.xlsx*', '  5  View the model in 3D*', '  Q  Quit') {
        Assert-Equal (& $said $o $line) 3 ($o -join "`n")      # shown at the start, after the step, and after the wrong key
    }
    Assert-Equal (& $said $o '  6  *') 0 'no template of this project makes a model'
    Assert-Equal (& $said $o '"x" is not on the menu.') 1 ($o -join "`n")
    # (Check closes with its own block, and the menu adds nothing under it)
    Assert-Equal (& $said $o ' STOPPED: 1 thing(s) to fix in CalcFlow.xlsx') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'menu     Check only: *') 0 ($o -join "`n")
    # Enter alone takes the first choice, Run all
    $o = & $menu @('', 'Q') $wb
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'all      waits for you: no beam end has a connection yet.') 1 ($o -join "`n")
    Assert-Equal (& $said $o ' WAITING FOR YOU: no beam end has a connection yet') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'menu     Run all: *') 0 ($o -join "`n")
    # 4: the frame workbook's own runner writes the STAAD model (here the two are one model still: nothing to write)
    $o = & $menu @('4', 'Q') $wb
    Assert-Equal (& $said $o 'menu     Write the STAAD model: ended without an error.') 1 ($o -join "`n")
    Assert-Equal @(Get-ChildItem -LiteralPath $proj -Filter '*.std').Count 1 'no other .std is written'
    # a workbook with no model: Refresh only, and Enter alone runs it
    $o = & $menu @('', 'Q') $master
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o '  1  Run all*') 0 ($o -join "`n")
    Assert-Equal (& $said $o '  2  Refresh the workbook*') 2 ($o -join "`n")
    Assert-Equal (& $said $o '  a workbook with no model (a master)*') 2 ($o -join "`n")
    Assert-Equal (& $said $o ' DONE   everything you had filled in is carried over') 1 ($o -join "`n")
    Assert-Equal "$([CalcFlow.Xlsx]::Read($master).Sheet('1 Connections').Text(2, 0))" 'TC-1' 'what is set up in the master is kept'
}

Test 'after a change in the frame workbook the model is written over only on a yes, every time: with no one to ask nothing is written; on a yes the model as it was is kept as a dated copy, once' {
    $proj = Join-Path $tmp 'Pipe Rack'
    $wb = Join-Path $proj 'CalcFlow.xlsx'; $std = Join-Path $proj 'Pipe Rack.std'; $frame = Join-Path $proj 'Pipe Rack.xlsx'
    $was = [CalcFlow.SharedFile]::Sha256($std)
    $copies = { @(Get-ChildItem -LiteralPath $proj -Filter 'Pipe Rack (before *).std') }
    # the row of the workbook's STAAD run sheet that prints the member forces
    $run = [CalcFlow.Xlsx]::Read($frame).Sheet('STAAD run')
    $at = ''
    for ($r = 0; $r -lt 40 -and -not $at; $r++) { for ($c = 0; $c -lt 12; $c++) { if ($run.Text($r, $c) -eq 'PRINT MEMBER FORCES ALL') { $at = [CalcFlow.Xlsx]::Ref($r, $c) } } }
    Assert-True ($at.Length -gt 0) 'the prints of the model are on the STAAD run sheet'
    Set-Cells $frame @(, @('STAAD run', $at, 'PRINT MEMBER FORCES LIST 1 TO 3'))
    $o = Invoke-CfCli all -Workbook $wb -NoOpen -StaadProgram $engine
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'all      the STAAD model: writing Pipe Rack.std from Pipe Rack.xlsx (the frame workbook has changed since it was written)') 1 ($o -join "`n")
    Assert-Equal (& $said $o '         This puts the workbook''s model in the place of Pipe Rack.std, in the tool''s own writing of it. The model as it is now is kept beside it as a dated copy.') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      waits for you: writing over Pipe Rack.std needs your yes, and there is no window here to ask in.') 1 ($o -join "`n")
    Assert-Equal (& $said $o '         Run all asks in its own window (CalcFlow.cmd); from a script, add -OverwriteModel.') 1 ($o -join "`n")
    Assert-Equal (& $said $o '*`[ask*') 0 'the runner''s own line about the question is not shown twice'
    Assert-Equal (& $said $o 'all      STAAD*') 0 'the run stops there'
    Assert-Equal ([CalcFlow.SharedFile]::Sha256($std)) $was 'nothing is written without a yes'
    Assert-Equal (& $copies).Count 0
    # yes: the model as it was is kept, then written over; STAAD runs on the new model
    $o = Invoke-CfCli all -Workbook $wb -NoOpen -StaadProgram $engine -OverwriteModel
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o '*Pipe Rack (before *).std: the model as it was') 1 ($o -join "`n")
    $kept = & $copies
    Assert-Equal $kept.Count 1
    Assert-Equal ([CalcFlow.SharedFile]::Sha256($kept[0].FullName)) $was 'the copy is the model as the engineer left it'
    Assert-Match $kept[0].Name '^Pipe Rack \(before \d{4}-\d{2}-\d{2} \d{6}\)\.std$'
    Assert-True ([IO.File]::ReadAllText($std).Contains('PRINT MEMBER FORCES LIST 1 TO 3')) 'the model is the workbook''s now'
    Assert-Equal (& $said $o 'all      STAAD: analysing Pipe Rack.std (its results are older than the model):*') 1 ($o -join "`n")
    # nothing changed since: nothing to write, nothing asked
    $o = Invoke-CfCli all -Workbook $wb -NoOpen -StaadProgram $engine
    Assert-Equal (& $said $o 'all      the STAAD model: Pipe Rack.std and Pipe Rack.xlsx are one model, nothing to write') 1 ($o -join "`n")
    # a second change is asked again; the .std is the tool's own now, so no second copy is kept
    Set-Cells $frame @(, @('STAAD run', $at, 'PRINT MEMBER FORCES ALL'))
    $t0 = [CalcFlow.SharedFile]::Sha256($std)
    $o = Invoke-CfCli all -Workbook $wb -NoOpen -StaadProgram $engine
    Assert-Equal (& $said $o '         This puts the workbook''s model in the place of Pipe Rack.std, in the tool''s own writing of it.') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      waits for you: writing over Pipe Rack.std needs your yes, and there is no window here to ask in.') 1 ($o -join "`n")
    Assert-Equal ([CalcFlow.SharedFile]::Sha256($std)) $t0
    $o = Invoke-CfCli all -Workbook $wb -NoOpen -StaadProgram $engine -OverwriteModel
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True ([IO.File]::ReadAllText($std).Contains('PRINT MEMBER FORCES ALL')) ($o -join "`n")
    Assert-Equal (& $copies).Count 1 'one copy: of the model the tool did not write'
    # the dated copy is not the project's model: Setup still finds one
    Assert-Equal ((@([CalcFlow.Flow]::StdModels($proj)) | ForEach-Object { [IO.Path]::GetFileName($_) }) -join ', ') 'Pipe Rack.std'
    Assert-Equal "$([CalcFlow.Flow]::IsKeptCopy('a (before 2026-12-07 101500).std'))|$([CalcFlow.Flow]::IsKeptCopy('a (before lunch).std'))|$([CalcFlow.Flow]::IsKeptCopy('before.std'))" 'True|False|False'
}

Test 'Setup stops on a folder with neither a STAAD model nor a frame workbook, and on one with several models: nothing is set up' {
    $proj = Join-Path $tmp 'proj-empty'
    $o = Invoke-CfCli setup -Out $proj -Master $master -Templates $lib
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (& $said $o 'stopped  no STAAD model (.std) and no frame workbook is in this folder.') 1 ($o -join "`n")
    Assert-Equal (& $said $o '         Setup starts from the project''s STAAD model: put its .std here (or its frame workbook), then run Setup again.') 1 ($o -join "`n")
    Assert-Equal @(Get-ChildItem -LiteralPath $proj).Count 0 'no blank workbook, no copy of the master'
    Set-Std (Join-Path $proj 'north.std'); Set-Std (Join-Path $proj 'south.STD')
    $o = Invoke-CfCli setup -Out $proj -Master $master -Templates $lib
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (& $said $o 'stopped  2 STAAD models are in this folder: north.std, south.STD.') 1 ($o -join "`n")
    Assert-Equal @(Get-ChildItem -LiteralPath $proj).Count 2
}

Test 'Setup in a folder that has its frame workbook: it is taken as it is, with no launcher of its own written; the project''s menu is the launcher' {
    $proj = Join-Path $tmp 'proj-b'
    New-Item -ItemType Directory -Force -Path $proj, (Join-Path $tmp 'src') | Out-Null
    Set-Std (Join-Path $tmp 'src/portal.std')
    $o = Invoke-Frame -In (Join-Path $tmp 'src/portal.std') -Xlsx -Out (Join-Path $proj 'rack')
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Get-ChildItem -LiteralPath $proj -Filter '*.cmd' | Remove-Item
    $was = [CalcFlow.SharedFile]::Sha256((Join-Path $proj 'rack.xlsx'))
    $o = Invoke-CfCli setup -Out $proj -Master $master -Templates $lib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'frame    rack.xlsx: the frame workbook of this folder, left as it is') 1 ($o -join "`n")
    Assert-Equal ([CalcFlow.SharedFile]::Sha256((Join-Path $proj 'rack.xlsx'))) $was 'the frame workbook is not touched'
    Assert-Equal (@(Get-ChildItem -LiteralPath $proj -Filter '*.cmd' | ForEach-Object { $_.Name }) -join ' | ') 'CalcFlow.cmd' 'no launcher is written for the frame workbook'
    Assert-Equal ([CalcFlow.EngineerWorkbook]::Settings((Join-Path $proj 'CalcFlow.xlsx'))['Frame workbook']) 'rack.xlsx'
    Assert-Equal @([CalcFlow.Flow]::FrameWorkbooks($proj)).Count 1 'no other workbook beside it'
}

Test 'a project from the master keeps its connections through its first model: Run all reads the model, refreshes the workbook, and stops for the beam ends' {
    $proj = Join-Path $tmp 'proj-b'
    $wb = Join-Path $proj 'CalcFlow.xlsx'
    $o = Invoke-CfCli all -Workbook $wb -NoOpen -StaadProgram $engine
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'all      the STAAD model: writing rack.std from rack.xlsx (it is not written yet)') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      the workbook: Refresh (* thing(s) changed since it was set up)') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      waits for you: no beam end has a connection yet.') 1 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wb)
    Assert-True (@($b.TableRows('tblModelConfig') | Where-Object { $_['Beam ID'] }).Count -gt 0) '2 Beam ends has the model''s beams now'
    Assert-Equal "$($b.Sheet('1 Connections').Text(2, 0))|$($b.Sheet('T001 Tie-Check').Text(5, 0))|$($b.Sheet('T001 Tie-Check').Text(5, 1))" 'TC-1|TC-1|45' 'the connections set up in the master are still there'
    Assert-Equal ([CalcFlow.EngineerWorkbook]::Settings($wb)['Frame workbook']) 'rack.xlsx'
    Copy-Item -LiteralPath $wb -Destination (Join-Path $dir 'CalcFlow with its first model.xlsx') -Force
}

Test 'Setup stops on a folder with several frame workbooks and names them; a workbook that is not a frame workbook is not one' {
    $proj = Join-Path $tmp 'proj-c'
    New-Item -ItemType Directory -Force -Path $proj | Out-Null
    Copy-Item -LiteralPath (Join-Path $tmp 'proj-b/rack.xlsx') -Destination (Join-Path $proj 'rack north.xlsx')
    Copy-Item -LiteralPath (Join-Path $tmp 'proj-b/rack.xlsx') -Destination (Join-Path $proj 'rack south.xlsx')
    Copy-Item -LiteralPath (Join-Path $lib 'Tie Check.xlsx') -Destination (Join-Path $proj 'a calc.xlsx')
    Assert-Equal (@([CalcFlow.Flow]::FrameWorkbooks($proj) | ForEach-Object { [IO.Path]::GetFileName($_) }) -join ' | ') 'rack north.xlsx | rack south.xlsx'
    $o = Invoke-CfCli setup -Out $proj -Master $master -Templates $lib
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (& $said $o 'stopped  2 frame workbooks are in this folder: rack north.xlsx, rack south.xlsx.') 1 ($o -join "`n")
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $proj 'CalcFlow.xlsx'))) 'nothing is set up'
}

# ---- the frame workbook deleted, to be written again from a STAAD model (2026-12-09): Setup took the name on the
# Start tab on trust, wrote nothing, and said the project was set up.
# a project set up from the master on a STAAD model of this name
function New-SetUp([string]$Name, [string]$Model) {
    $p = Join-Path $tmp $Name
    New-Item -ItemType Directory -Force -Path $p | Out-Null
    Set-Std (Join-Path $p "$Model.std")
    $o = Invoke-CfCli setup -Out $p -Master $master -Templates $lib
    if ($LASTEXITCODE -ne 0) { throw ($o -join "`n") }
    return $p
}
# Setup as its user sees it: the working lines not shown
function Invoke-SetupShown([string]$Folder) {
    $was = $env:CALCFLOW_DETAIL
    [Environment]::SetEnvironmentVariable('CALCFLOW_DETAIL', $null)
    try { return @(Invoke-CfCli setup -Out $Folder -Master $master -Templates $lib) } finally { $env:CALCFLOW_DETAIL = $was }
}
function Get-SetupCopies([string]$Folder) { return @(Get-ChildItem -LiteralPath (Join-Path $Folder 'calcflow/backups') -Filter 'CalcFlow (before setup *).xlsx' -ErrorAction SilentlyContinue) }

Test 'the frame workbook deleted, its STAAD model still the one in the folder: Setup writes the workbook again and says the named one was gone; CalcFlow.xlsx, which names it already, is not touched' {
    $proj = New-SetUp 'again-same' 'rack'
    $wb = Join-Path $proj 'CalcFlow.xlsx'
    $h = [CalcFlow.SharedFile]::Sha256($wb)
    Remove-Item -LiteralPath (Join-Path $proj 'rack.xlsx')
    $o = Invoke-SetupShown $proj
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $k = [Array]::IndexOf([string[]]$o, '  1  Frame workbook    written  rack.xlsx from rack.std')
    Assert-True ($k -gt 0) ($o -join "`n")
    Assert-Equal $o[$k + 1] "       - rack.xlsx, the frame workbook CalcFlow.xlsx's Start tab names, is not in this folder."
    Assert-Equal @($o | Where-Object { $_ -eq '  2  CalcFlow.xlsx     kept: it is yours once written, and is never written over' }).Count 1 ($o -join "`n")
    Assert-Equal @($o | Where-Object { $_ -eq ' DONE   the project is set up' }).Count 1 ($o -join "`n")
    Assert-True ([CalcFlow.Flow]::IsFrameWorkbook((Join-Path $proj 'rack.xlsx'))) 'the frame workbook is there again'
    Assert-Equal ([CalcFlow.SharedFile]::Sha256($wb)) $h 'the name is the one the Start tab has: nothing to change'
    Assert-Equal (Get-SetupCopies $proj).Count 0
    # and once it is there, Setup is as it was: the name on the Start tab, nothing written
    $h2 = [CalcFlow.SharedFile]::Sha256((Join-Path $proj 'rack.xlsx'))
    $o = Invoke-CfCli setup -Out $proj -Master $master -Templates $lib
    Assert-Equal (& $said $o 'frame    rack.xlsx: named on CalcFlow.xlsx''s Start tab') 1 ($o -join "`n")
    Assert-Equal ([CalcFlow.SharedFile]::Sha256((Join-Path $proj 'rack.xlsx'))) $h2
}

Test 'the frame workbook deleted and a model of another name in the folder: the workbook is written from it, the one cell of the Start tab that names it follows, the workbook as it was is kept, and Run all starts from the new model' {
    $proj = New-SetUp 'again-renamed' 'rack'
    $wb = Join-Path $proj 'CalcFlow.xlsx'
    Remove-Item -LiteralPath (Join-Path $proj 'rack.xlsx')
    Move-Item -LiteralPath (Join-Path $proj 'rack.std') -Destination (Join-Path $proj 'tower.std')
    $before = [CalcFlow.Xlsx]::Read($wb)
    $o = Invoke-SetupShown $proj
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $k = [Array]::IndexOf([string[]]$o, '  1  Frame workbook    written  tower.xlsx from tower.std')
    Assert-True ($k -gt 0) ($o -join "`n")
    Assert-Equal $o[$k + 1] "       - rack.xlsx, the frame workbook CalcFlow.xlsx's Start tab names, is not in this folder."
    $k = [Array]::IndexOf([string[]]$o, '  2  CalcFlow.xlsx     kept, with "Frame workbook" on its Start tab now tower.xlsx')
    Assert-True ($k -gt 0) ($o -join "`n")
    Assert-Equal ($o[$k + 1].Replace('/', '\')) '       - It was rack.xlsx. The workbook as it was is in calcflow\backups.'
    Assert-Equal @($o | Where-Object { $_ -eq '   1. Open tower.xlsx and finish the model there.' }).Count 1 ($o -join "`n")
    Assert-True ([CalcFlow.Flow]::IsFrameWorkbook((Join-Path $proj 'tower.xlsx')))
    # one cell of the workbook changed, and the workbook as it was is kept
    $kept = Get-SetupCopies $proj
    Assert-Equal $kept.Count 1
    Assert-Equal "$([CalcFlow.EngineerWorkbook]::Settings($kept[0].FullName)['Frame workbook']) -> $([CalcFlow.EngineerWorkbook]::Settings($wb)['Frame workbook'])" 'rack.xlsx -> tower.xlsx'
    $after = [CalcFlow.Xlsx]::Read($wb)
    Assert-Equal (@($after.Sheets | ForEach-Object { $_.Name }) -join '|') (@($before.Sheets | ForEach-Object { $_.Name }) -join '|')
    $cell = Get-StartCell $wb 'Frame workbook'
    $differ = @()
    foreach ($s in $before.Sheets) { $t = $after.Sheet($s.Name); foreach ($r in 0..80) { foreach ($c in 0..25) { if ($s.Text($r, $c) -ne $t.Text($r, $c)) { $differ += "$($s.Name)!$([CalcFlow.Xlsx]::Ref($r, $c))" } } } }
    Assert-Equal ($differ -join ', ') "Start!$cell" 'nothing else of the workbook is changed'
    Assert-Equal ([CalcFlow.XlsxCheck]::Tables($wb) + [CalcFlow.XlsxCheck]::Validations($wb)).Count 0
    Copy-Item -LiteralPath $wb -Destination (Join-Path $dir 'CalcFlow after setup again.xlsx') -Force
    # Run all goes on from the new workbook: its model is analysed and read
    $o = Invoke-CfCli all -Workbook $wb -NoOpen -StaadProgram $engine
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'all      the STAAD model: tower.std and tower.xlsx are one model, nothing to write') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      STAAD: analysing tower.std (it has no results yet):*') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      waits for you: no beam end has a connection yet.') 1 ($o -join "`n")
}

Test 'the frame workbook deleted and two models in the folder: Setup stops, names them, says which was the deleted workbook''s, and writes nothing' {
    $proj = New-SetUp 'again-two' 'rack'
    $wb = Join-Path $proj 'CalcFlow.xlsx'
    $h = [CalcFlow.SharedFile]::Sha256($wb)
    Remove-Item -LiteralPath (Join-Path $proj 'rack.xlsx')
    Set-Std (Join-Path $proj 'tower.std')
    $o = Invoke-SetupShown $proj
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    $k = [Array]::IndexOf([string[]]$o, ' STOPPED: 2 STAAD models are in this folder')
    Assert-True ($k -gt 0) ($o -join "`n")
    Assert-Equal (@($o[($k + 2)..($k + 8)]) -join "`n") (@(
        ' rack.std, tower.std',
        ' Setup cannot tell which one the frame workbook is to be written from.',
        " rack.xlsx, the frame workbook CalcFlow.xlsx's Start tab names, is not in this folder. rack.std was its",
        ' model.',
        ' What to do',
        '   1. Keep that one here and move the others out of the folder.',
        '   2. Then run Setup again.') -join "`n")
    Assert-Equal @([CalcFlow.Flow]::FrameWorkbooks($proj)).Count 0 'no frame workbook is written'
    Assert-Equal ([CalcFlow.SharedFile]::Sha256($wb)) $h
    Assert-Equal (Get-SetupCopies $proj).Count 0
    # with no model at all it says the same of the workbook that is gone
    Remove-Item -LiteralPath (Join-Path $proj 'tower.std'), (Join-Path $proj 'rack.std')
    $o = Invoke-SetupShown $proj
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal @($o | Where-Object { $_ -eq ' STOPPED: no STAAD model (.std) and no frame workbook is in this folder' }).Count 1 ($o -join "`n")
    Assert-Equal @($o | Where-Object { $_ -eq " rack.xlsx, the frame workbook CalcFlow.xlsx's Start tab names, is not in this folder." }).Count 1 ($o -join "`n")
}

Test 'the frame workbook deleted and another frame workbook put in the folder: it is taken as it is, and the Start tab names it' {
    $proj = New-SetUp 'again-other' 'rack'
    $wb = Join-Path $proj 'CalcFlow.xlsx'
    Remove-Item -LiteralPath (Join-Path $proj 'rack.xlsx')
    Copy-Item -LiteralPath (Join-Path $tmp 'proj-b/rack.xlsx') -Destination (Join-Path $proj 'frame two.xlsx')
    $was = [CalcFlow.SharedFile]::Sha256((Join-Path $proj 'frame two.xlsx'))
    $o = Invoke-CfCli setup -Out $proj -Master $master -Templates $lib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o "frame    rack.xlsx, the frame workbook CalcFlow.xlsx's Start tab names, is not in this folder.") 1 ($o -join "`n")
    Assert-Equal (& $said $o 'frame    frame two.xlsx: the frame workbook of this folder, left as it is') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'changed  CalcFlow.xlsx: "Frame workbook" on its Start tab is now frame two.xlsx (it was rack.xlsx). The workbook as it was: *') 1 ($o -join "`n")
    Assert-Equal ([CalcFlow.EngineerWorkbook]::Settings($wb)['Frame workbook']) 'frame two.xlsx'
    Assert-Equal ([CalcFlow.SharedFile]::Sha256((Join-Path $proj 'frame two.xlsx'))) $was 'the frame workbook is not touched'
    Assert-Equal (Get-SetupCopies $proj).Count 1
}

Test 'CalcFlow.xlsx open in Excel when its Start tab is to follow: the frame workbook is written, the workbook is left, and Setup says what to type; a setting the Start tab has not is refused' {
    $proj = New-SetUp 'again-open' 'rack'
    $wb = Join-Path $proj 'CalcFlow.xlsx'
    $h = [CalcFlow.SharedFile]::Sha256($wb)
    Remove-Item -LiteralPath (Join-Path $proj 'rack.xlsx')
    Move-Item -LiteralPath (Join-Path $proj 'rack.std') -Destination (Join-Path $proj 'tower.std')
    # (as Excel holds a workbook: it can be read, not written)
    $held = [IO.File]::Open($wb, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
    try { $o = Invoke-SetupShown $proj } finally { $held.Dispose() }
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal @($o | Where-Object { $_ -eq '  1  Frame workbook    written  tower.xlsx from tower.std' }).Count 1 ($o -join "`n")
    $k = [Array]::IndexOf([string[]]$o, '  2  CalcFlow.xlsx     kept; "Frame workbook" on its Start tab still says rack.xlsx')
    Assert-True ($k -gt 0) ($o -join "`n")
    Assert-Equal $o[$k + 1] '       - It could not be changed to tower.xlsx: CalcFlow.xlsx is open in Excel.'
    $k = [Array]::IndexOf([string[]]$o, "   1. Type tower.xlsx in `"Frame workbook`" on CalcFlow.xlsx's Start tab (it still says rack.xlsx), and")
    Assert-True ($k -gt 0) ($o -join "`n")
    Assert-Equal $o[$k + 1] '      save: Run all starts from it.'
    Assert-Equal ([CalcFlow.SharedFile]::Sha256($wb)) $h 'the workbook is as it was'
    Assert-Equal (Get-SetupCopies $proj).Count 0
    # Setup again with the workbook closed: the frame workbook is the one in the folder now, and the cell follows
    $o = Invoke-CfCli setup -Out $proj -Master $master -Templates $lib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'frame    tower.xlsx: the frame workbook of this folder, left as it is') 1 ($o -join "`n")
    Assert-Equal ([CalcFlow.EngineerWorkbook]::Settings($wb)['Frame workbook']) 'tower.xlsx'
    Assert-Equal (Get-SetupCopies $proj).Count 1
    $h = [CalcFlow.SharedFile]::Sha256($wb)
    $refused = $null
    try { [void][CalcFlow.EngineerWorkbook]::SetSetting($wb, 'No such setting', 'x') } catch { $refused = $_.Exception.InnerException.Message }
    Assert-Equal $refused "CalcFlow.xlsx has no 'No such setting' setting on its Start tab"
    Assert-Equal ([CalcFlow.SharedFile]::Sha256($wb)) $h 'and nothing is written'
    Assert-Equal (Get-SetupCopies $proj).Count 1
}

Test 'a master in which a template has cells left out: Setup writes the project''s workbook, the tab without those cells and the setting with it' {
    # (2026-12-09: Setup stopped with "XlsxWriter: table tblSchedule28 needs a text heading in B5". A cell left out is
    # kept in Template Cells with no column name, for the next refresh to compare; Setup, which builds the workbook
    # from the master without reading the templates again, made a column of it.)
    $c2 = Join-Path $tmp 'central-left'
    $m2 = Join-Path $c2 'CalcFlow.xlsx'
    $o = Invoke-CfCli master -Out $c2 -Templates $lib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($m2)
    Set-Cells $m2 @(@('1 Connections', 'A3', 'TC-1'), @('1 Connections', 'B3', 'T001 Tie-Check'), @('Setup Templates', ((Get-Col $b 'Setup Templates' 'Left out cells' 2) + '3'), 'B2'))
    $o = Invoke-CfCli refresh -Workbook $m2 -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($m2)
    $heads = { param($book) $s = $book.Sheet('T001 Tie-Check'); (@(0..6 | ForEach-Object { $s.Text(4, $_) } | Where-Object { $_ }) -join ' | ') }
    Assert-Equal (& $heads $b) 'Connection | Demand (kip)' 'the master''s tab is without the cell left out'
    $left = @($b.TableRows('tblTemplateCells') | Where-Object { $_['Kind'] -eq 'left out' })
    Assert-Equal "$($left.Count) [$($left[0]['Column'])] $($left[0]['Cell'])" '1 [] B2' 'and Template Cells keeps it, with no column name'
    $proj = Join-Path $tmp 'proj-left'
    New-Item -ItemType Directory -Force -Path $proj | Out-Null
    Set-Std (Join-Path $proj 'rack.std')
    $o = Invoke-CfCli setup -Out $proj -Master $m2 -Templates $lib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o '*XlsxWriter*') 0 ($o -join "`n")
    $wb = Join-Path $proj 'CalcFlow.xlsx'
    $p = [CalcFlow.Xlsx]::Read($wb)
    Assert-Equal (& $heads $p) 'Connection | Demand (kip)' 'the project''s tab is the master''s'
    Assert-Equal @($p.TableRows('tblConfigTemplates'))[0]['Left out cells'] 'B2'
    Assert-Equal (@($p.TableRows('tblTemplateCells') | ForEach-Object { "$($_['Kind'])=$($_['Column'])" }) -join ' | ') (@($b.TableRows('tblTemplateCells') | ForEach-Object { "$($_['Kind'])=$($_['Column'])" }) -join ' | ') 'Template Cells is carried as it is'
    Assert-Equal $p.Sheet('T001 Tie-Check').Text(5, 0) 'TC-1'
    Assert-Equal ([CalcFlow.XlsxCheck]::Tables($wb) + [CalcFlow.XlsxCheck]::Validations($wb)).Count 0
    Copy-Item -LiteralPath $wb -Destination (Join-Path $dir 'CalcFlow from master left out.xlsx') -Force
}

Test 'with no master, Setup makes the workbook from the templates folder; in the master''s own folder it refuses; a master that is gone is said' {
    $proj = Join-Path $tmp 'proj-d'
    New-Item -ItemType Directory -Force -Path $proj | Out-Null
    Set-Std (Join-Path $proj 'frame.std')
    $o = Invoke-CfCli setup -Out $proj -Templates $lib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'written  *CalcFlow.xlsx: made from the templates folder (no master was given), with "Frame workbook" = frame.xlsx') 1 ($o -join "`n")
    $set = [CalcFlow.EngineerWorkbook]::Settings((Join-Path $proj 'CalcFlow.xlsx'))
    Assert-Equal "$($set['Frame workbook'])|$($set['Templates folder'])" "frame.xlsx|$lib"
    Assert-Equal ([CalcFlow.Xlsx]::Read((Join-Path $proj 'CalcFlow.xlsx')).Sheet('1 Connections').Text(2, 0)) '' 'no master: no connections'
    $o = Invoke-CfCli setup -Out $central -Master $master -Templates $lib
    Assert-Equal $LASTEXITCODE 2 ($o -join "`n")
    Assert-Equal (& $said $o 'This is the master''s own folder: copy Setup.cmd into a project''s folder and run it there.') 1 ($o -join "`n")
    Assert-Equal @([CalcFlow.Flow]::FrameWorkbooks($central)).Count 0 'no frame workbook was made beside the master'
    $o = Invoke-CfCli setup -Out (Join-Path $tmp 'proj-e') -Master (Join-Path $tmp 'gone/CalcFlow.xlsx') -Templates $lib
    Assert-Equal $LASTEXITCODE 2 ($o -join "`n")
    Assert-Equal (& $said $o 'The master workbook is not there: *') 1 ($o -join "`n")
    $o = Invoke-CfCli setup -Out (Join-Path $tmp 'proj-e')
    Assert-Equal $LASTEXITCODE 2 ($o -join "`n")
    Assert-Equal (& $said $o 'setup needs -Master <the master CalcFlow.xlsx> or -Templates <the templates folder>.') 1 ($o -join "`n")
}

Test 'a master made from a project''s workbook has everything set up in it and nothing of its model; a project from it gets no connection from the other project''s beams' {
    # the project of the test above, with a connection chosen at a beam end and a choice on 3 Load cases
    $from = Join-Path $tmp 'proj-b/CalcFlow.xlsx'
    $b = [CalcFlow.Xlsx]::Read($from)
    Set-Cells $from @(@('2 Beam ends', 'H3', 'TC-1'), @('2 Beam ends', 'H4', 'TC-1'), @('3 Load cases', ((Get-Col $b '3 Load cases' 'Load sets' 2) + '3'), 'LRFD'))
    Assert-Equal ([CalcFlow.ProjectBook]::MarkedEnds($from)) 2
    $was = [CalcFlow.SharedFile]::Sha256($from)
    $central2 = Join-Path $tmp 'central-2'
    $o = Invoke-CfCli master -Out $central2 -From $from
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o '`[note `] * beam(s) of the project''s model are left behind (2 beam end(s) had a connection): 2 Beam ends is filled from each project''s own model') 1 ($o -join "`n")
    Assert-Equal (& $said $o '`[note `] * load case(s) of the project''s model are left behind: 3 Load cases is filled from each project''s own model') 1 ($o -join "`n")
    Assert-Equal ([CalcFlow.SharedFile]::Sha256($from)) $was 'the project''s workbook is not changed'
    $m2 = Join-Path $central2 'CalcFlow.xlsx'
    $mb = [CalcFlow.Xlsx]::Read($m2)
    Assert-Equal @($mb.TableRows('tblModelConfig') | Where-Object { $_['Beam ID'] }).Count 0 'no beam of the project'
    Assert-Equal @($mb.TableRows('tblConfigCases') | Where-Object { $_['LC'] }).Count 0 'no load case of the project'
    Assert-Equal "$($mb.Sheet('1 Connections').Text(2, 0))|$($mb.Sheet('1 Connections').Text(2, 1))|$($mb.Sheet('T001 Tie-Check').Text(5, 0))|$($mb.Sheet('T001 Tie-Check').Text(5, 1))" 'TC-1|T001 Tie-Check|TC-1|45' 'the connections and their inputs'
    $set = [CalcFlow.EngineerWorkbook]::Settings($m2)
    Assert-Equal "$($set['Frame workbook'])|$($set['Anl file'])|$($set['Templates folder'])" "||$lib" 'no model is named; the templates folder is the project''s'
    Assert-Equal ([CalcFlow.ProjectBook]::MarkedEnds($m2)) 0
    Assert-Equal ([CalcFlow.XlsxCheck]::Tables($m2) + [CalcFlow.XlsxCheck]::Validations($m2)).Count 0
    $cmd = [IO.File]::ReadAllText((Join-Path $central2 'Setup.cmd'))
    Assert-True ($cmd.Contains('-Master "' + $m2 + '" -Templates "' + $lib + '"')) $cmd
    Copy-Item -LiteralPath $m2 -Destination (Join-Path $dir 'CalcFlow master from a project.xlsx') -Force
    # a project from that master, on a model whose beams have the same numbers: no beam end has a connection
    $proj = Join-Path $tmp 'proj-f'
    New-Item -ItemType Directory -Force -Path $proj | Out-Null
    Set-Std (Join-Path $proj 'rack.std')
    $o = Invoke-CfCli setup -Out $proj -Master $m2
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $o = Invoke-CfCli all -Workbook (Join-Path $proj 'CalcFlow.xlsx') -NoOpen -StaadProgram $engine
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'all      waits for you: no beam end has a connection yet.') 1 ($o -join "`n")
    $pb = [CalcFlow.Xlsx]::Read((Join-Path $proj 'CalcFlow.xlsx'))
    Assert-True (@($pb.TableRows('tblModelConfig') | Where-Object { $_['Beam ID'] }).Count -gt 0) 'the new model''s beams'
    Assert-Equal "$([CalcFlow.ProjectBook]::MarkedEnds((Join-Path $proj 'CalcFlow.xlsx')))|$($pb.Sheet('1 Connections').Text(2, 0))" '0|TC-1' 'the connection is there to choose, and is on no beam'
    # a master that is there is not written over from a project's workbook
    $o = Invoke-CfCli master -Out $central2 -From $from
    Assert-Equal $LASTEXITCODE 2 ($o -join "`n")
    Assert-Equal (& $said $o '*CalcFlow.xlsx exists: the master is yours once written and is never written over. To make it again from a project''s workbook, move it away first.') 1 ($o -join "`n")
}

# ---- a folder the tool cannot write in. Made here as a path under a file: no folder can be made there, on any system.
Test 'a folder that cannot be written in is said as that, with the system''s reason and what to do; one that can is left clean' {
    $good = Join-Path $tmp 'writable'
    New-Item -ItemType Directory -Force -Path $good | Out-Null
    Assert-Equal ([CalcFlow.SharedFile]::CannotWriteIn($good)) ''
    Assert-Equal @(Get-ChildItem -LiteralPath $good -Force).Count 0 'the file it tried with is gone'
    # a folder that is not there yet is made, as the run would make it
    $fresh = Join-Path $tmp 'not there yet'
    Assert-Equal ([CalcFlow.SharedFile]::CannotWriteIn($fresh)) ''
    Assert-True (Test-Path -LiteralPath $fresh -PathType Container)
    $blocker = Join-Path $tmp 'a file.txt'
    [IO.File]::WriteAllText($blocker, 'x')
    $bad = Join-Path $blocker 'master'
    $why = [CalcFlow.SharedFile]::CannotWriteIn($bad)
    Assert-True $why.StartsWith("Cannot write in ${bad}: the system would not make a file there (") $why
    Assert-True $why.Contains('Give another folder') $why
    # the words that go with each of the system's answers. "Could not find file ...tmp" is what a guarded folder gives
    $w = [CalcFlow.SharedFile]::Refused($good, (New-Object IO.FileNotFoundException "Could not find file '$good\~pr-12345678.tmp'."))
    Assert-True ($w.Contains("(Could not find file '$good\~pr-12345678.tmp'.)") -and $w.Contains('Nothing is missing: the folder is there, and the file named is the one that was being made.')) $w
    Assert-True ($w.Contains('a folder that programs are kept from changing') -and $w.Contains('It may have another cause.') -and $w.Contains('or have PowerShell allowed to write in this one')) $w
    Assert-Match ([CalcFlow.SharedFile]::Refused($good, (New-Object UnauthorizedAccessException 'Access to the path is denied.'))) 'You may not have the right to write there'
    Assert-Match ([CalcFlow.SharedFile]::Refused($good, (New-Object IO.PathTooLongException 'The specified path is too long.'))) 'give a folder with a shorter path'
    # a workbook, a record and a text written there say the same, not an error about a temp file
    $s = New-Object CalcFlow.XOutSheet 'One'; $s.Set(0, 0, 'x')
    Assert-Throws { [CalcFlow.XlsxWriter]::Write((Join-Path $bad 'Book.xlsx'), [CalcFlow.XOutSheet[]]@($s), $null) } 'Cannot write in .*the system would not make a file there'
    Assert-Throws { [CalcFlow.SharedFile]::WriteAllText((Join-Path $bad 'note.txt'), 'x') } 'Cannot write in '
}

Test 'master, master -From, setup and new try their folder first: one that cannot be written in stops them before the templates are read' {
    $blocker = Join-Path $tmp 'a file.txt'
    [IO.File]::WriteAllText($blocker, 'x')
    $bad = Join-Path $blocker 'out'
    $runs = @(
        @('master', '-Out', $bad, '-Templates', $lib),
        @('master', '-Out', $bad, '-From', $master),
        @('setup', '-Out', $bad, '-Templates', $lib),
        @('new', '-Out', $bad, '-Anl', $anl, '-Templates', $lib))
    foreach ($a in $runs) {
        $o = Invoke-CfCli @a
        $what = ($a[0..2] -join ' ') + "`n" + ($o -join "`n")
        Assert-Equal $LASTEXITCODE 2 $what
        Assert-Equal (& $said $o "Cannot write in ${bad}: the system would not make a file there (*") 1 $what
        Assert-Equal (& $said $o 'learned *') 0 $what
        Assert-Equal (& $said $o '*Exception calling*') 0 $what
    }
    Assert-Equal ([IO.File]::ReadAllText($blocker)) 'x'
}

# ---- a master whose template has a table of load rows: a cell typed once per mark, and a column of the table typed
# per beam end. The master holds the mark and what is typed per mark; what is typed per beam end needs a model, and is
# filled in the project. Nothing differs between the two workbooks, and the project runs to the end.
$lib2 = Join-Path $tmp 'library-batch'
$central3 = Join-Path $tmp 'central-batch'
New-Item -ItemType Directory -Force -Path $lib2 | Out-Null
$s2 = New-Object CalcFlow.XOutSheet 'Angles'
$s2.Set(0, 0, 'Angle batch')
$s2.Set(2, 0, 'Grade:'); $s2.Set(2, 1, (New-Object CalcFlow.XCell 'A36', $y))
$k = 0; foreach ($h in 'Stiffened?', 'Beam #', 'Node #', 'FX (kip)', 'FY (kip)', 'Shear ratio') { $s2.Set(5, $k, $h); $k++ }
foreach ($r in 6..11) { foreach ($c in 0..4) { $s2.Set($r, $c, (New-Object CalcFlow.XCell '', $y)) }; $s2.Set($r, 5, (New-Object CalcFlow.XFormula "IF(B$($r + 1)=`"`",`"`",ABS(E$($r + 1))/30)", '')) }
$s2.Set(6, 0, (New-Object CalcFlow.XCell 'Yes', $y)); $s2.Set(6, 1, (New-Object CalcFlow.XCell 12, $y)); $s2.Set(6, 2, (New-Object CalcFlow.XCell 5, $y)); $s2.Set(6, 3, (New-Object CalcFlow.XCell 3, $y)); $s2.Set(6, 4, (New-Object CalcFlow.XCell 9, $y))
# (two of its cells have a drop-down)
$v = New-Object CalcFlow.XValidation; $v.Sqref = 'B3'; $v.List = '"A36,A572"'; $v.Strict = $false; $s2.Validations.Add($v)
$v = New-Object CalcFlow.XValidation; $v.Sqref = 'A7:A12'; $v.List = '"Yes,No"'; $v.Strict = $false; $s2.Validations.Add($v)
[CalcFlow.XlsxWriter]::Write((Join-Path $lib2 'Angle Batch.xlsx'), [CalcFlow.XOutSheet[]]@($s2), $null)

# the cells of a tab as text, and the drop-downs and cell notes of a tab as its file holds them
function Get-TabText($Book, [string]$Tab) {
    $s = $Book.Sheet($Tab)
    return (@(0..($s.Rows.Count - 1) | ForEach-Object { $r = $_; (@(0..40 | ForEach-Object { $s.Text($r, $_) }) -join '|').TrimEnd('|') }) -join "`n").TrimEnd()
}
function Get-TabLists([string]$File, [string]$Tab) {
    $names = @([CalcFlow.Xlsx]::Read($File).Sheets | ForEach-Object { $_.Name })
    $zip = [IO.Compression.ZipFile]::OpenRead($File)
    try { $r = New-Object IO.StreamReader ($zip.GetEntry("xl/worksheets/sheet$([Array]::IndexOf($names, $Tab) + 1).xml").Open()); $x = $r.ReadToEnd(); $r.Dispose() }
    finally { $zip.Dispose() }
    # (a file a cell was written into closes its empty elements with a blank before the slash, and holds a quote in
    # a list as the character itself: the same thing)
    return ([regex]::Match($x, '<dataValidations.*</dataValidations>').Value -replace '\s+/>', '/>' -replace '&quot;', '"')
}

Test 'a master lists a template''s inputs as any workbook does: typed here, or per beam end; what is per beam end waits for a model' {
    $o = Invoke-CfCli master -Out $central3 -Templates $lib2
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $m3 = Join-Path $central3 'CalcFlow.xlsx'
    $b = [CalcFlow.Xlsx]::Read($m3)
    $t = 'T001 Angle-Batch'
    $tab = $b.Sheet($t)
    Assert-True ($tab -ne $null) (@($b.Sheets | ForEach-Object { $_.Name }) -join ' | ')
    # (row 5 holds the headings, row 2 the Source of each)
    $heads = @(1..9 | Where-Object { $tab.Text(4, $_) } | ForEach-Object { "$($tab.Text(4, $_))<$($tab.Text(1, $_))" })
    Assert-Equal ($heads -join ' | ') 'Grade<Typed here | Stiffened?<Typed per beam end | Beam #<Beam number | Node #<Node | FX (kip)<Fx | FY (kip)<Fy'
    $ends = $b.Sheet("$t ends")
    Assert-True ($ends -ne $null) 'the tab of beam ends is there, with its column and no row yet'
    Assert-Equal @($b.TableRows('tblEnds1')).Count 0
    # the mark and what is typed per mark, set up in the master
    Set-Cells $m3 @(@('1 Connections', 'A3', 'AB-1'), @('1 Connections', 'B3', $t), @($t, 'A6', 'AB-1'), @($t, ((Get-Col $b $t 'Grade' 5) + '6'), 'A572'))
}

Test 'Setup writes the project''s workbook from the master: tab for tab and cell for cell the master''s, drop-downs and cell notes included, with its template tabs hidden from the start; the master shows them all' {
    $m3 = Join-Path $central3 'CalcFlow.xlsx'
    $t = 'T001 Angle-Batch'
    $proj = Join-Path $tmp 'proj-tabs'
    New-Item -ItemType Directory -Force -Path $proj | Out-Null
    Set-Std (Join-Path $proj 'tabs.std')
    $was = [CalcFlow.SharedFile]::Sha256($m3)
    $o = Invoke-CfCli setup -Out $proj -Master $m3 -Templates $lib2
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'written  *CalcFlow.xlsx: from the master as it is saved now (*), with "Frame workbook" = tabs.xlsx') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'tabs     0 template tab(s) shown, 1 in the workbook and hidden: no beam end calls their connections*') 1 ($o -join "`n")
    Assert-Equal (& $said $o '`[note `]*') 0 ($o -join "`n")
    Assert-Equal ([CalcFlow.SharedFile]::Sha256($m3)) $was 'the master is not changed'
    $wb = Join-Path $proj 'CalcFlow.xlsx'
    Copy-Item -LiteralPath $wb -Destination (Join-Path $dir 'CalcFlow from master, tabs hidden.xlsx') -Force
    Copy-Item -LiteralPath $m3 -Destination (Join-Path $dir 'CalcFlow master with a connection.xlsx') -Force
    $m = [CalcFlow.Xlsx]::Read($m3, 300); $p = [CalcFlow.Xlsx]::Read($wb, 300)
    Assert-Equal (@($p.Sheets | ForEach-Object { $_.Name }) -join ' | ') (@($m.Sheets | ForEach-Object { $_.Name }) -join ' | ') 'the same tabs, in the same order'
    Assert-Equal (@($m.Sheets | Where-Object { $_.Hidden } | ForEach-Object { $_.Name }) -join ' | ') '2 Beam ends | 3 Load cases | Template Cells' 'the master shows its set-up tabs and every template tab; the model''s tabs and the tool''s own are hidden'
    Assert-Equal (@($p.Sheets | Where-Object { $_.Hidden } | ForEach-Object { $_.Name }) -join ' | ') "Setup Templates | Setup Results | Setup Sign maps | $t | $t ends | Template Sheets | Template Cells" 'the project holds the set-up tabs, the unused template''s tabs and the tool''s own hidden'
    foreach ($s in $m.Sheets) {
        if ($s.Name -eq 'Start') { continue }
        Assert-Equal (Get-TabText $p $s.Name) (Get-TabText $m $s.Name) "the cells of $($s.Name)"
        Assert-Equal (Get-TabLists $wb $s.Name) (Get-TabLists $m3 $s.Name) "the drop-downs and cell notes of $($s.Name)"
    }
    Assert-True ((Get-TabLists $wb $t) -like '*A36,A572*' -and (Get-TabLists $wb "$t ends") -like '*Yes,No*') 'the template''s drop-downs are on its tabs'
    # Start: the master's settings, with the frame workbook named; the template is not listed there while its tab is hidden
    $ms = [CalcFlow.EngineerWorkbook]::Settings($m3); $ps = [CalcFlow.EngineerWorkbook]::Settings($wb)
    Assert-Equal "$($ms['Set-up tabs'])|$($ps['Set-up tabs'])" 'Shown|Hidden' 'set up in the master, so hidden in the project'
    # (and the master it was set up from, which a master does not have: the menu takes the set-up again from there)
    Assert-Equal $ps['Master workbook'] ([IO.Path]::GetFullPath($m3))
    Assert-True (-not $ms.ContainsKey('Master workbook')) 'a master names no master'
    Assert-Equal (@($ps.Keys | Where-Object { $_ -ne 'Master workbook' } | Sort-Object | ForEach-Object { "$_=$($ps[$_])" }) -join "`n") (@($ms.Keys | Sort-Object | ForEach-Object { if ($_ -eq 'Frame workbook') { "$_=tabs.xlsx" } elseif ($_ -eq 'Set-up tabs') { "$_=Hidden" } else { "$_=$($ms[$_])" } }) -join "`n")
    Assert-Equal ([CalcFlow.XlsxCheck]::Tables($wb) + [CalcFlow.XlsxCheck]::Validations($wb)).Count 0
}

Test 'a project from that master runs to the end: the connection and its value come with it, the beam ends are listed once the connection is chosen, their own values are typed in the project and reach the calc' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    $m3 = Join-Path $central3 'CalcFlow.xlsx'
    $t = 'T001 Angle-Batch'
    $proj = Join-Path $tmp 'proj-batch'
    New-Item -ItemType Directory -Force -Path $proj | Out-Null
    Set-Std (Join-Path $proj 'batch.std')
    $o = Invoke-CfCli setup -Out $proj -Master $m3 -Templates $lib2
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $wb = Join-Path $proj 'CalcFlow.xlsx'
    # the first run: the model is read; no beam end has a connection yet
    $o = Invoke-CfCli all -Workbook $wb -Engine libreoffice -NoOpen -StaadProgram $engine
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'all      waits for you: no beam end has a connection yet.') 1 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wb)
    Assert-Equal "$($b.Sheet('1 Connections').Text(2, 0))|$($b.Sheet($t).Text(5, 0))|$($b.Sheet($t).Text(5, [Array]::IndexOf(@(0..9 | ForEach-Object { $b.Sheet($t).Text(4, $_) }), 'Grade')))" 'AB-1|AB-1|A572' 'the master''s connection and its value'
    # the mark chosen at two beam ends
    Set-Cells $wb @(@('2 Beam ends', 'H4', 'AB-1'), @('2 Beam ends', 'I7', 'AB-1'))
    # Run all lists the two beam ends itself (no Refresh by hand), and waits once for their rows
    $o = Invoke-CfCli all -Workbook $wb -Engine libreoffice -NoOpen -StaadProgram $engine
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $b = [CalcFlow.Xlsx]::Read($wb)
    Assert-Equal (@($b.TableRows('tblEnds1') | ForEach-Object { "$($_['Beam'])$($_['End'])=$($_['Connection'])" }) -join ' ') '2I=AB-1 5J=AB-1' ($o -join "`n")
    Assert-Equal (& $said $o "*$t ends: 2 beam end(s) that call a connection of this template have no row yet: 2 I, 5 J") 1 ($o -join "`n")
    Assert-Equal (& $said $o "all      waits for you: tab '$t ends' now lists 2 beam end(s) with nothing typed yet in Stiffened?.") 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      the calcs:*') 0 'no calc is run before the rows could be filled in'
    Assert-Equal (& $said $o '*run Refresh*') 0 ($o -join "`n")
    # run again with the rows left as they are: it goes on, and says what a blank does
    $o = Invoke-CfCli all -Workbook $wb -Engine libreoffice -NoOpen -StaadProgram $engine
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'all      waits for you: tab*') 0 ($o -join "`n")
    Assert-Equal (& $said $o "*beam 2, end I: 'Stiffened?' is blank, so its cell in the template is left empty") 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      done:*') 1 ($o -join "`n")
    # what is typed per beam end, typed in the project
    $st = Get-Col $b "$t ends" 'Stiffened?' 2
    Set-Cells $wb @(@("$t ends", "${st}3", 'Yes'), @("$t ends", "${st}4", 'No'))
    $o = Invoke-CfCli all -Workbook $wb -Engine libreoffice -NoOpen -StaadProgram $engine
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'all      waits for you: tab*') 0 ($o -join "`n")
    Assert-Equal (& $said $o 'all      done:*') 1 ($o -join "`n")
    $cases = @([CalcFlow.Csv]::ReadTable((Join-Path $proj 'calcflow/plan/cases.csv')) | Where-Object { $_['Calc'] -eq 'AB-1' })
    $cell = { param($row, $at) @($cases | Where-Object { $_['Row'] -eq "$row" -and $_['Cell'] -eq $at })[0]['Value'] }
    $rows = @($cases | ForEach-Object { [int]$_['Row'] } | Sort-Object -Unique)
    Assert-True ($rows.Count -ge 2) ($cases | ForEach-Object { "$($_['Row']) $($_['Cell'])=$($_['Value'])" } | Out-String)
    Assert-Equal "$(& $cell $rows[0] 'A7') $(& $cell $rows[0] 'B7') | $(& $cell $rows[-1] 'A7') $(& $cell $rows[-1] 'B7')" 'Yes 2 | No 5'
    $plan = @([CalcFlow.Csv]::ReadTable((Join-Path $proj 'calcflow/plan/plan.csv')) | Where-Object { $_['Calc'] -eq 'AB-1' })
    Assert-Equal (@($plan | ForEach-Object { "$($_['Cell'])=$($_['Value'])" }) -join ' ') 'B3=A572' 'the value typed once for the connection, in the master'
    Assert-True (@(Get-ChildItem -LiteralPath (Join-Path $proj 'calcflow/reports') -Filter 'Design_Summary_*.xlsx').Count -ge 1) 'the summary'
}

Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue

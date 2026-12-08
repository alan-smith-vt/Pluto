# Flow.Tests.ps1 -- Run all (CalcFlow.ps1 all, cs\Flow.cs): each step is done when it is due, and the run stops where
# the engineer is needed. The frame workbook is Pluto's (scripts\frame\Build-Frame.ps1), made here from a made-up
# portal frame. A made-up program stands for STAAD's engine: it writes the fixture's frame-demo.anl as the model's
# results. The project is in a temporary folder outside the repo, because the frame runner writes no output inside
# it; the workbook is copied to the tests' own folder at the end, so the checks of the run see it. Every number is
# made up.

$dir = New-TestDir 'flow'
$win = Test-CfWindows
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('calcflow-flow-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
$anl = Join-Path $script:Fixtures 'frame-demo.anl'

$portal = @'
STAAD SPACE
START JOB INFORMATION
ENGINEER DATE 01-Jan-26
END JOB INFORMATION
INPUT WIDTH 79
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

function Set-Text([string]$Path, [string]$Text) { [IO.File]::WriteAllText($Path, ($Text -replace "`r?`n", "`r`n")) }

Test 'what a .std prints is counted after its analysis: member forces, support reactions, a cut command word, PRINT ANALYSIS RESULTS; a global print is not the members'' own' {
    $f = Join-Path $dir 'a.std'
    Set-Text $f "STAAD SPACE`nPRINT MEMBER FORCES ALL`nPERFORM ANALYSIS`nPRINT JOINT DISPLACEMENTS LIST ALL`nFINISH`n"
    $p = [CalcFlow.Flow]::Prints($f)
    Assert-Equal "$($p.Analysis)|$($p.MemberForces)|$($p.Reactions)|$($p.GlobalForces)" 'True|False|False|False' 'a print before the analysis has nothing to print'
    $m = @([CalcFlow.Flow]::Missing($p, $true))
    Assert-Equal $m.Count 2
    Assert-Match $m[0] '^no member forces are printed, and the beam end forces are read from them\. On the frame workbook''s STAAD run sheet add a row: Action = PRINT, Text = PRINT MEMBER FORCES ALL$'
    Assert-Match $m[1] 'Text = PRINT SUPPORT REACTIONS$'
    Assert-Equal @([CalcFlow.Flow]::Missing($p, $false)).Count 1 'support reactions are asked for only when a template in use takes them'
    Set-Text $f "STAAD SPACE`nPDELTA 30 ANALYSIS SMALLDELTA`n* PRINT SUPPORT REACTIONS`nPRI MEM FOR LIST 1 TO 3`nprint supp reac`nFINISH`n"
    $p = [CalcFlow.Flow]::Prints($f)
    Assert-Equal "$($p.Analysis)|$($p.MemberForces)|$($p.Reactions)" 'True|True|True'
    Assert-Equal @([CalcFlow.Flow]::Missing($p, $true)).Count 0
    Set-Text $f "STAAD SPACE`nPERFORM ANALYSIS PRINT STATICS CHECK`nPRINT MEMBER FORCES GLOBAL ALL`nFINISH`n"
    $p = [CalcFlow.Flow]::Prints($f)
    Assert-Equal "$($p.MemberForces)|$($p.GlobalForces)" 'False|True'
    Assert-Match @([CalcFlow.Flow]::Missing($p, $false))[0] 'in the members'' own axes \(PRINT MEMBER FORCES GLOBAL is not what the calcs take\)'
    Set-Text $f "STAAD SPACE`nPERFORM ANALYSIS`nPRINT ANALYSIS RESULTS`nFINISH`n"
    $p = [CalcFlow.Flow]::Prints($f)
    Assert-Equal "$($p.MemberForces)|$($p.Reactions)" 'True|True'
    Set-Text $f "STAAD SPACE`nPRINT MEMBER FORCES ALL`nFINISH`n"
    Assert-Match @([CalcFlow.Flow]::Missing([CalcFlow.Flow]::Prints($f), $false))[0] '^the model has no analysis command'
}

Test 'STAAD is due on a model with no results, or older ones; its results are found whatever the case of their name' {
    $d = Join-Path $dir 'due'
    New-Item -ItemType Directory -Force -Path $d | Out-Null
    $std = Join-Path $d 'Frame A.std'
    Set-Text $std 'STAAD SPACE'
    Assert-Equal ([CalcFlow.Flow]::StaadDue($std)) 'it has no results yet'
    $a = Join-Path $d 'Frame A.ANL'
    Set-Text $a 'results'
    [IO.File]::SetLastWriteTimeUtc($std, [DateTime]::UtcNow.AddMinutes(-10))
    Assert-Equal ([CalcFlow.Flow]::StaadDue($std)) ''
    Assert-Equal ([IO.Path]::GetFileName([CalcFlow.Flow]::AnlOf($std))) 'Frame A.ANL'
    [IO.File]::SetLastWriteTimeUtc($a, [DateTime]::UtcNow.AddMinutes(-20))
    Assert-Equal ([CalcFlow.Flow]::StaadDue($std)) 'its results are older than the model'
}

Test 'a STAAD run that leaves the results as they were is said to have written none, though they are newer than the model' {
    $d = Join-Path $dir 'same'
    New-Item -ItemType Directory -Force -Path $d | Out-Null
    $r = New-Object CalcFlow.ModelRow; $r.StdName = 'M.std'; $r.Std = Join-Path $d 'M.std'
    Set-Text $r.Std 'STAAD SPACE'
    [IO.File]::SetLastWriteTimeUtc($r.Std, [DateTime]::UtcNow.AddMinutes(-10))
    Set-Text (Join-Path $d 'M.anl') "   *********** END OF THE STAAD.Pro RUN ***********`n"
    [IO.File]::SetLastWriteTimeUtc((Join-Path $d 'M.anl'), [DateTime]::UtcNow.AddMinutes(-5))
    $none = Join-Path $dir 'engine-none'
    if ($win) { $none += '.cmd'; [IO.File]::WriteAllText($none, "@echo off`r`nrem writes nothing`r`n") }
    else { $none += '.sh'; [IO.File]::WriteAllText($none, "#!/bin/sh`n: writes nothing`n"); & chmod +x $none }
    $rows = New-Object 'System.Collections.Generic.List[CalcFlow.ModelRow]'; $rows.Add($r)
    $res = [CalcFlow.Staad]::Run($none, '/s', $rows, 30, $null)
    Assert-Equal "$($res[0].Ok)|$($res[0].Message)" 'False|STAAD ended and wrote no results (M.anl is as it was before the run)'
}

Test 'the frame workbook''s outputs go where its own launcher writes them: its name, or the name the launcher gives' {
    $d = Join-Path $dir 'base'
    New-Item -ItemType Directory -Force -Path $d | Out-Null
    $x = Join-Path $d 'Pipe Rack.xlsx'
    Assert-Equal ([CalcFlow.Flow]::FrameBase($x)) (Join-Path $d 'Pipe Rack')
    [IO.File]::WriteAllText((Join-Path $d 'Pipe Rack - std.cmd'), "@echo off`r`n""powershell.exe"" -File ""x\Build-Frame.ps1"" -In ""%~dp0Pipe Rack.xlsx"" -Out ""%~dp0Pipe Rack_edit"" -Std`r`n")
    Assert-Equal ([CalcFlow.Flow]::FrameBase($x)) (Join-Path $d 'Pipe Rack_edit')
    # the frame workbook's one launcher of today, its menu, says the name the same way
    $d2 = Join-Path $dir 'base2'
    New-Item -ItemType Directory -Force -Path $d2 | Out-Null
    $x2 = Join-Path $d2 'Pipe Rack.xlsx'
    [IO.File]::WriteAllText((Join-Path $d2 'Pipe Rack.cmd'), "@echo off`r`nrem Pluto: the menu`r`n""powershell.exe"" -File ""x\Build-Frame.ps1"" -In ""%~dp0Pipe Rack.xlsx"" -Out ""%~dp0Pipe Rack_two"" -Menu`r`n")
    Assert-Equal ([CalcFlow.Flow]::FrameBase($x2)) (Join-Path $d2 'Pipe Rack_two')
}

Test 'what a refresh did not settle is kept, so the same notes do not start another; nothing left clears it' {
    $p = Join-Path $dir 'left'
    Assert-Equal ([CalcFlow.Flow]::Left($p)).Count 0
    [CalcFlow.Flow]::Leave($p, [string[]]@('template A is on the Templates tab but not in the templates folder', ' '))
    $l = [CalcFlow.Flow]::Left($p)
    Assert-Equal "$($l.Count)|$($l.Contains('template A is on the Templates tab but not in the templates folder'))" '1|True'
    [CalcFlow.Flow]::Leave($p, $null)
    Assert-Equal ([CalcFlow.Flow]::Left($p)).Count 0
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $p 'calcflow/data/flow-left.txt')))
}

# ---- through the command line: a frame workbook, a one-sheet template, a project with no model yet
$proj = Join-Path $tmp 'proj'
$lib = Join-Path $tmp 'library'
New-Item -ItemType Directory -Force -Path $proj, $lib, (Join-Path $tmp 'src') | Out-Null
$y = New-Object CalcFlow.XStyle; $y.Fill = 'FFFFFF99'
$s = New-Object CalcFlow.XOutSheet 'Check'
$s.Set(1, 0, 'Capacity (kip)'); $s.Set(1, 1, (New-Object CalcFlow.XCell 30, $y))
$s.Set(2, 0, 'Demand (kip)'); $s.Set(2, 1, (New-Object CalcFlow.XCell 12, $y))
$s.Set(3, 0, 'Governing ratio'); $s.Set(3, 1, (New-Object CalcFlow.XFormula 'B3/B2', '0.4'))
[CalcFlow.XlsxWriter]::Write((Join-Path $lib 'Tie Check.xlsx'), [CalcFlow.XOutSheet[]]@($s), $null)
$wb = Join-Path $proj 'CalcFlow.xlsx'
$frame = Join-Path $proj 'rack.xlsx'
$std = Join-Path $proj 'rack.std'
$log = Join-Path $tmp 'engine.log'
# the engine's stand-in: a line in its log for each run, and the fixture's output as the model's results
if ($win) {
    $engine = Join-Path $tmp 'engine.cmd'
    [IO.File]::WriteAllText($engine, "@echo off`r`necho %2>> ""$log""`r`ncopy /y ""$anl"" ""%~n2.anl"" > nul`r`n")
}
else {
    $engine = Join-Path $tmp 'engine.sh'
    [IO.File]::WriteAllText($engine, "#!/bin/sh`necho ""`$2"" >> ""$log""`ncp ""$anl"" ""`${2%.std}.anl""`n")
    & chmod +x $engine
}
$runs = { if (Test-Path -LiteralPath $log) { return @(Get-Content -LiteralPath $log).Count }; return 0 }
$said = { param($o, $like) @($o | Where-Object { $_ -like $like }).Count }
function Set-Cells([string]$File, [object[]]$Cells) { $t = $File + '.tmp'; Save-Cells $File $t $Cells; Move-Item -LiteralPath $t -Destination $File -Force }
function Get-StartCell([string]$Setting) {
    $st = [CalcFlow.Xlsx]::Read($wb).Sheet('Start')
    for ($r = 0; $r -lt 80; $r++) { if ($st.Text($r, 0) -eq $Setting) { return "B$($r + 1)" } }
    throw "no setting '$Setting' on Start"
}
function Invoke-Frame {
    $exe = (Get-Process -Id $PID).Path
    return @(& $exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path (Join-Path (Join-Path $script:Repo 'scripts') 'frame') 'Build-Frame.ps1') @args 2>&1 | ForEach-Object { "$_" })
}

Test 'the Start tab names the frame workbook and has Run all at the top of its steps; the launcher runs the all verb' {
    $o = Invoke-CfCli new -Out $proj -Templates $lib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $set = [CalcFlow.EngineerWorkbook]::Settings($wb)
    Assert-True $set.ContainsKey('Frame workbook') 'the setting is on the Start tab'
    Assert-Equal "$($set['Frame workbook'])|$($set['Anl file'])" '|'
    # one launcher, the menu: Run all is its first choice, and the first link of the Start tab opens it
    Assert-Equal (@(Get-ChildItem -LiteralPath $proj -Filter '*.cmd' | ForEach-Object { $_.Name }) -join ' | ') 'CalcFlow.cmd'
    $cmd = [IO.File]::ReadAllText((Join-Path $proj 'CalcFlow.cmd'))
    Assert-Match $cmd 'CalcFlow\.ps1" menu -Workbook "%~dp0CalcFlow\.xlsx"'
    $st = [CalcFlow.TemplateBook]::Open($wb).Sheet('Start')
    $links = @($st.Cells.Values | Where-Object { $_.IsFormula -and $_.Formula -like 'HYPERLINK(*' } | ForEach-Object { $_.Formula })
    Assert-Match $links[0] '^HYPERLINK\("CalcFlow\.cmd",".*Run all"\)$' 'Run all is the first link of the tab'
    Assert-Equal @($links | Where-Object { $_ -notlike 'HYPERLINK("CalcFlow.cmd"*' -and $_ -notlike 'HYPERLINK("#*' }).Count 0 'every link to a file opens the menu'
    Assert-Equal ([CalcFlow.XlsxCheck]::Tables($wb) + [CalcFlow.XlsxCheck]::Validations($wb)).Count 0
}

Test 'with no frame workbook and no .anl named, Run all says what to give; a frame workbook that is not there is said' {
    $o = Invoke-CfCli all -Workbook $wb
    Assert-Equal $LASTEXITCODE 2 ($o -join "`n")
    Assert-Equal (& $said $o 'Run all has no model to start from: on the Start tab give "Frame workbook"*') 1 ($o -join "`n")
    Set-Cells $wb @(, @('Start', (Get-StartCell 'Frame workbook'), 'rack.xlsx'))
    $o = Invoke-CfCli all -Workbook $wb
    Assert-Equal $LASTEXITCODE 2 ($o -join "`n")
    Assert-Equal (& $said $o 'The frame workbook is not there:*rack.xlsx*') 1 ($o -join "`n")
}

Test 'the first run writes the .std from the frame workbook, runs STAAD, reads the results, refreshes the workbook, and stops for the connections' {
    Set-Text (Join-Path $tmp 'src/portal.std') $portal
    $o = Invoke-Frame -In (Join-Path $tmp 'src/portal.std') -Xlsx -Out (Join-Path $proj 'rack')
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (Test-Path -LiteralPath $frame) 'the frame workbook'
    Set-Cells $wb @(, @('Start', (Get-StartCell 'STAAD program'), $engine))
    $o = Invoke-CfCli all -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'all      the STAAD model: writing rack.std from rack.xlsx (it is not written yet)') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      STAAD: analysing rack.std (it has no results yet):*') 1 ($o -join "`n")
    Assert-Equal (& $said $o '  STAAD ended normally, 0 errors, * warning* s)') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      the results: reading rack.anl (no results have been read for this workbook yet)') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      the workbook: Refresh config (* thing(s) changed since it was set up)') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      waits for you: no beam end has a connection yet.') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      the calcs:*') 0 'no calc is run while no beam end has a connection'
    # no summary is written in the middle of the process (one file, written once, with the calcs): the stop says where
    # STAAD's member checks are meanwhile
    Assert-Equal (& $said $o "         STAAD's member checks are in Model_Data.xlsx meanwhile (tab Code Check); the summary lists them once the calcs have run.") 1 ($o -join "`n")
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $proj 'calcflow/reports'))) 'no summary before the calcs'
    Assert-Equal (& $runs) 1 'STAAD ran once'
    foreach ($f in 'rack.std', 'rack.anl', 'Model_Data.xlsx') { Assert-True (Test-Path -LiteralPath (Join-Path $proj $f)) "$f is beside the workbooks" }
    Assert-Equal @(Get-ChildItem -LiteralPath (Join-Path $proj 'calcflow/backups') -Filter 'CalcFlow (before refresh *).xlsx').Count 1 'the workbook as it was is kept, in calcflow\backups'
    Assert-Equal @(Get-ChildItem -LiteralPath $proj -Filter 'CalcFlow (before refresh *).xlsx').Count 0 'and not in the project''s folder'
    $beams = @([CalcFlow.Xlsx]::Read($wb).TableRows('tblModelConfig') | Where-Object { $_['Beam ID'] })
    Assert-True ($beams.Count -gt 0) 'Model Config lists the model''s beams'
    Assert-Equal ([CalcFlow.EngineerWorkbook]::Settings($wb)['Frame workbook']) 'rack.xlsx' 'the refresh keeps the setting'
}

Test 'the second run, with a connection chosen, brings its template''s tab up, does none of the other steps that are done and runs the calcs; a third finds nothing due' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    Set-Cells $wb @(@('Connection Lib', 'A3', 'TC-1'), @('Connection Lib', 'B3', 'T001 Tie-Check'), @('Model Config', 'H4', 'TC-1'), @('T001 Tie-Check', 'A6', 'TC-1'))
    $t0 = [IO.File]::GetLastWriteTimeUtc($std)
    $o = Invoke-CfCli all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'all      the STAAD model: rack.std and rack.xlsx are one model, nothing to write') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      STAAD: rack.std has its results, not older than it (ended normally,*') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      the results: rack.anl is the one read last, unchanged') 1 ($o -join "`n")
    # (the template's tab was in the workbook, hidden: the run's own refresh shows it)
    Assert-Equal (& $said $o 'all      the workbook: Refresh config (1 thing(s) changed since it was set up)') 1 ($o -join "`n")
    Assert-Equal (& $said $o '*tab T001 Tie-Check is hidden, and connection TC-1 is chosen at a beam end') 1 ($o -join "`n")
    Assert-True (-not [CalcFlow.Xlsx]::Read($wb).Sheet('T001 Tie-Check').Hidden) 'the tab is shown'
    Assert-Equal (& $said $o 'all      the calcs: Check, then Run calcs (1 beam end(s) have a connection)') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'run      1 calc steps: 1 OK,*') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      done:*') 1 ($o -join "`n")
    Assert-Equal (& $runs) 1 'STAAD did not run again'
    Assert-Equal ([IO.File]::GetLastWriteTimeUtc($std)) $t0 'the .std was not written again'
    Assert-Equal @(Get-ChildItem -LiteralPath (Join-Path $proj 'calcflow/backups') -Filter 'CalcFlow (before refresh *).xlsx').Count 2 'one refresh more, for the tab'
    Assert-True (@(Get-ChildItem -LiteralPath (Join-Path $proj 'calcflow/reports') -Filter 'Design_Summary_*.xlsx').Count -ge 1) 'the summary'
    $o = Invoke-CfCli all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'all      * writing *') 0 ($o -join "`n")
    Assert-Equal (& $said $o 'all      * analysing *') 0 ($o -join "`n")
    Assert-Equal (& $said $o 'all      * reading *') 0 ($o -join "`n")
    Assert-Equal (& $said $o 'run      every calc step is up to date*') 1 ($o -join "`n")
    Assert-Equal (& $runs) 1
}

Test 'a frame workbook saved again with the same model gives the same .std: it is left as it is, and STAAD does not run again' {
    $t0 = [IO.File]::GetLastWriteTimeUtc($std)
    # (a cell the model does not read: the workbook's bytes change, its model does not)
    Set-Cells $frame @(, @('Start', 'K90', 'a note'))
    $o = Invoke-CfCli all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal (& $said $o 'all      the STAAD model: writing rack.std from rack.xlsx (the frame workbook has changed since it was written)') 1 ($o -join "`n")
    Assert-Equal (& $said $o '*rack.std: unchanged, left as it is') 1 ($o -join "`n")
    Assert-Equal ([IO.File]::GetLastWriteTimeUtc($std)) $t0
    Assert-Equal (& $said $o 'all      STAAD: rack.std has its results,*') 1 ($o -join "`n")
    Assert-Equal (& $runs) 1
}

Test 'a model that does not print the member forces stops the run before STAAD, with the row to add; the row back, STAAD runs again and the run goes on' {
    Set-Cells $frame @(@('STAAD run', 'F2', 'PRINT JOINT DISPLACEMENTS LIST ALL'), @('STAAD run', 'B3', ''), @('STAAD run', 'F3', ''))
    # (the model changed, so its .std is written over: only on a yes, which a run with no window has to be given)
    $t0 = [CalcFlow.SharedFile]::Sha256($std)
    $o = Invoke-CfCli all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'all      waits for you: writing over rack.std needs your yes, and there is no window here to ask in.') 1 ($o -join "`n")
    Assert-Equal ([CalcFlow.SharedFile]::Sha256($std)) $t0 'nothing is written without a yes'
    $o = Invoke-CfCli all -Workbook $wb -Engine libreoffice -NoOpen -OverwriteModel
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      stopped: the results of rack.std would not hold what CalcFlow reads. STAAD was not run.') 1 ($o -join "`n")
    Assert-Equal (& $said $o '`[fix  `] no member forces are printed, and the beam end forces are read from them. On the frame workbook''s STAAD run sheet add a row: Action = PRINT, Text = PRINT MEMBER FORCES ALL') 1 ($o -join "`n")
    Assert-Equal (& $runs) 1 'STAAD was not run on it'
    Set-Cells $frame @(@('STAAD run', 'F2', 'PRINT MEMBER FORCES ALL'), @('STAAD run', 'B3', 'PRINT'), @('STAAD run', 'F3', 'PRINT SUPPORT REACTIONS'))
    $o = Invoke-CfCli all -Workbook $wb -Engine libreoffice -NoOpen -OverwriteModel
    if ([CalcFlow.LibreOffice]::Find()) { Assert-Equal $LASTEXITCODE 0 ($o -join "`n") }
    Assert-Equal (& $said $o 'all      STAAD: analysing rack.std (its results are older than the model):*') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      the results: rack.anl is the one read last, unchanged') 1 'the same results again are not read again'
    Assert-Equal (& $runs) 2
}

Test 'a .std edited outside the frame workbook is written over only on a yes, and is kept first as a dated copy' {
    [IO.File]::AppendAllText($std, "* edited in STAAD`r`n")
    $o = Invoke-CfCli all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'all      the STAAD model: writing rack.std from rack.xlsx (it was changed since it was written)') 1 ($o -join "`n")
    Assert-Equal (& $said $o '         This puts the workbook''s model in the place of rack.std, in the tool''s own writing of it. The model as it is now is kept beside it as a dated copy.') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      waits for you: writing over rack.std needs your yes, and there is no window here to ask in.') 1 ($o -join "`n")
    Assert-True ([IO.File]::ReadAllText($std).Contains('* edited in STAAD')) 'the edited file is as it was'
    Assert-Equal @(Get-ChildItem -LiteralPath $proj -Filter 'rack (before *).std').Count 0
    Assert-Equal (& $runs) 2
    $o = Invoke-CfCli all -Workbook $wb -Engine libreoffice -NoOpen -OverwriteModel
    if ([CalcFlow.LibreOffice]::Find()) { Assert-Equal $LASTEXITCODE 0 ($o -join "`n") }
    $kept = @(Get-ChildItem -LiteralPath $proj -Filter 'rack (before *).std')
    Assert-Equal $kept.Count 1 ($o -join "`n")
    Assert-True ([IO.File]::ReadAllText($kept[0].FullName).Contains('* edited in STAAD')) 'the copy is the edited model'
    Assert-True (-not [IO.File]::ReadAllText($std).Contains('* edited in STAAD')) 'the .std is the workbook''s model again'
    Assert-Equal (& $said $o 'all      STAAD: analysing rack.std (its results are older than the model):*') 1 ($o -join "`n")
    Assert-Equal (& $runs) 3
}

Test 'STAAD''s results with an error stop the run; an engine that is not found is said with where to give it' {
    Remove-Item -LiteralPath $std
    $bad = Join-Path $tmp 'engine-errors'
    if ($win) { $bad += '.cmd'; [IO.File]::WriteAllText($bad, "@echo off`r`n(echo  made-up results& echo  **ERROR- a made-up error& echo    *********** END OF THE STAAD.Pro RUN ***********) > ""%~n2.anl""`r`n") }
    else { $bad += '.sh'; [IO.File]::WriteAllText($bad, "#!/bin/sh`nprintf "" made-up results\n **ERROR- a made-up error\n   *********** END OF THE STAAD.Pro RUN ***********\n"" > ""`${2%.std}.anl""`n"); & chmod +x $bad }
    $o = Invoke-CfCli all -Workbook $wb -Engine libreoffice -NoOpen -StaadProgram $bad
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      stopped: STAAD ended normally, 1 error, 0 warnings (* s).') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      the results:*') 0 'results with an error are not read'
    # the results are there now, with their error: the next run does not run STAAD again, and stops on them
    $o = Invoke-CfCli all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      stopped: the results of rack.std did not end well: ended normally, 1 error, 0 warnings.') 1 ($o -join "`n")
    Remove-Item -LiteralPath (Join-Path $proj 'rack.anl')
    $o = Invoke-CfCli all -Workbook $wb -Engine libreoffice -NoOpen -StaadProgram (Join-Path $tmp 'no-such-engine')
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      stopped: STAAD is to run on rack.std (it has no results yet), and its engine was not found.') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'staad    STAAD''s engine is not at *no-such-engine*') 1 ($o -join "`n")
}

Test 'the engine is taken from the environment variable the frame workbook''s own launcher reads, when the Start tab names none' {
    Set-Cells $wb @(, @('Start', (Get-StartCell 'STAAD program'), ''))
    $env:PLUTO_STAAD = $engine
    try { $o = Invoke-CfCli all -Workbook $wb -Engine libreoffice -NoOpen }
    finally { Remove-Item Env:PLUTO_STAAD -ErrorAction SilentlyContinue }
    if ([CalcFlow.LibreOffice]::Find()) { Assert-Equal $LASTEXITCODE 0 ($o -join "`n") }
    Assert-Equal (& $said $o 'all      STAAD: analysing rack.std (it has no results yet):*') 1 ($o -join "`n")
    Assert-Equal (& $runs) 4
}

Test 'with no frame workbook named, Run all starts from the Anl file and does the rest the same way' {
    $p2 = Join-Path $tmp 'proj2'
    $o = Invoke-CfCli new -Out $p2 -Templates $lib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $w2 = Join-Path $p2 'CalcFlow.xlsx'
    Copy-Item -LiteralPath $anl -Destination (Join-Path $p2 'frame-demo.anl')
    $st = [CalcFlow.Xlsx]::Read($w2).Sheet('Start')
    $row = @(0..60 | Where-Object { $st.Text($_, 0) -eq 'Anl file' })[0] + 1
    Set-Cells $w2 @(, @('Start', "B$row", 'frame-demo.anl'))
    $o = Invoke-CfCli all -Workbook $w2 -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (& $said $o 'all      the model: no frame workbook is named on the Start tab; starting from *frame-demo.anl') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      * STAAD*') 0 'no STAAD without a frame workbook'
    Assert-Equal (& $said $o 'all      the results: reading frame-demo.anl (no results have been read for this workbook yet)') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      waits for you: no beam end has a connection yet.') 1 ($o -join "`n")
    $o = Invoke-CfCli all -Workbook $w2 -NoOpen
    Assert-Equal (& $said $o 'all      the results: frame-demo.anl is the one read last, unchanged') 1 ($o -join "`n")
    Assert-Equal (& $said $o 'all      the workbook: it holds the model and the templates as they are') 1 ($o -join "`n")
}

# the workbook as the runs left it, where the checks of the test run look
Copy-Item -LiteralPath $wb -Destination (Join-Path $dir 'CalcFlow.xlsx') -Force
Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue

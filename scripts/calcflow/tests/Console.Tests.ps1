# Console.Tests.ps1 -- what a run shows on the screen (2026-12-09): a title, one line a step, and one closing block
# that says how it ended and what to do: DONE, WAITING FOR YOU, or STOPPED with each problem as where it is, what is
# wrong and how to fix it. The working lines of each step go to a log file under calcflow\logs, and to the screen as
# well with -Detail. The other test files read the working lines, so they run with them shown; here they are not.
# Every name and number is made up.

$dir = New-TestDir 'console'
$anl = Join-Path $script:Fixtures 'frame-demo.anl'
$lib = Join-Path $dir 'library'
New-Item -ItemType Directory -Force -Path $lib | Out-Null
$y = New-Object CalcFlow.XStyle; $y.Fill = 'FFFFFF99'
$s = New-Object CalcFlow.XOutSheet 'Check'
$s.Set(1, 0, 'Capacity (kip)'); $s.Set(1, 1, (New-Object CalcFlow.XCell 30, $y))
$s.Set(2, 0, 'Demand (kip)'); $s.Set(2, 1, (New-Object CalcFlow.XCell 12, $y))
$s.Set(3, 0, 'Governing ratio'); $s.Set(3, 1, (New-Object CalcFlow.XFormula 'B3/B2', '0.4'))
[CalcFlow.XlsxWriter]::Write((Join-Path $lib 'Tie Check.xlsx'), [CalcFlow.XOutSheet[]]@($s), $null)
$proj = Join-Path $dir 'proj'
$wb = Join-Path $proj 'CalcFlow.xlsx'
$tie = 'T001 Tie-Check'
function Set-Cells([string]$File, [object[]]$Cells) { $t = $File + '.tmp'; Save-Cells $File $t $Cells; Move-Item -LiteralPath $t -Destination $File -Force }
# CalcFlow.ps1 as its user sees it: the working lines not shown
function Invoke-CfShown {
    $was = $env:CALCFLOW_DETAIL
    [Environment]::SetEnvironmentVariable('CALCFLOW_DETAIL', $null)
    try { return @(Invoke-CfCli @args) } finally { $env:CALCFLOW_DETAIL = $was }
}
# the lines of a run from its closing block on, and the lines before it
function Get-Closing($Lines) { $k = [Array]::IndexOf([string[]]$Lines, ('-' * 62)); if ($k -lt 0) { return @() }; return @($Lines[$k..($Lines.Count - 1)]) }
function Get-Steps($Lines) { return @($Lines | Where-Object { $_ -match '^ {1,2}\d+  \S' }) }
$new = Invoke-CfCli new -Out $proj -Anl $anl -Templates $lib

Test 'Run all that waits: a title, a line a step, and a closing block with what to do; none of the working lines' {
    Assert-Equal $LASTEXITCODE 0 ($new -join "`n")
    Copy-Item -LiteralPath $anl -Destination (Join-Path $proj 'frame-demo.anl')
    $st = [CalcFlow.Xlsx]::Read($wb).Sheet('Start')
    $row = @(0..60 | Where-Object { $st.Text($_, 0) -eq 'Anl file' })[0] + 1
    Set-Cells $wb @(, @('Start', "B$row", 'frame-demo.anl'))
    $o = Invoke-CfShown all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal $o[0] ('=' * 62)
    Assert-Match $o[1] '^ CalcFlow  -  Run all +proj   \d{1,2} [A-Z][a-z]{2} \d\d:\d\d$'
    Assert-Equal $o[2] ('=' * 62)
    Assert-Equal ((Get-Steps $o) -join "`n") (@(
        '  1  Model             results from frame-demo.anl',
        '  2  Read results      up to date',
        '  3  Workbook          up to date',
        '  4  Your part         WAITING',
        '  5  Calcs             not started') -join "`n")
    $c = Get-Closing $o
    Assert-Equal (@($c | Select-Object -First 3) -join "`n") (@(('-' * 62), ' WAITING FOR YOU: no beam end has a connection yet', ('-' * 62)) -join "`n")
    Assert-Equal (@($c | Where-Object { $_ -match '^ What to do$|^   \d\. ' }) -join "`n") (@(
        ' What to do',
        '   1. Open CalcFlow.xlsx. On 1 Connections, name each connection and choose its template.',
        '   2. On 2 Beam ends, choose a connection at each beam end that needs a calc (Connection I, Connection',
        '   3. On 3 Load cases, mark the cases that count (Use = Y).',
        '   4. Save, then run Run all again. It carries on from here.') -join "`n")
    Assert-Match $c[-1] '^ Full log: calcflow[\\/]logs[\\/]run all \d{4}-\d\d-\d\d \d{6}\.txt$'
    # nothing of the steps' own lines is on the screen: they are in the log
    Assert-Equal @($o | Where-Object { $_ -like 'all  *' -or $_ -like '`[note `]*' -or $_ -like 'learned *' -or $_ -like 'workbook *' }).Count 0 ($o -join "`n")
    $log = @(Get-ChildItem -LiteralPath (Join-Path $proj 'calcflow/logs') -Filter 'run all *.txt')
    Assert-Equal $log.Count 1
    $text = [IO.File]::ReadAllText($log[0].FullName)
    Assert-Match $text 'all      waits for you: no beam end has a connection yet\.'
    Assert-Match $text ' WAITING FOR YOU: no beam end has a connection yet' 'the block is in the log too'
}

Test 'a connection new on 1 Connections: the refresh writes its row, and Run all waits once for it, listing with it what check would stop on' {
    # a connection named and chosen at a beam end, with no row on its template's tab; a name that is on no tab at another
    Set-Cells $wb @(@('1 Connections', 'A3', 'TC-1'), @('1 Connections', 'B3', $tie), @('2 Beam ends', 'H3', 'TC-1'), @('2 Beam ends', 'H4', 'XX-9'))
    $o = Invoke-CfShown all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal ((Get-Steps $o | Select-Object -First 5) -join "`n") (@(
        '  1  Model             results from frame-demo.anl',
        '  2  Read results      up to date',
        '  3  Workbook          refreshed',
        '  4  Your part         WAITING',
        '  5  Calcs             not started') -join "`n")
    Assert-Equal @($o | Where-Object { $_ -eq "       - tab ${tie}: a row is added for connection TC-1 (named on 1 Connections, with no row here" }).Count 1 ($o -join "`n")
    $c = Get-Closing $o
    Assert-Equal (@($c | Select-Object -Skip 1 -First 9) -join "`n") (@(
        ' WAITING FOR YOU: the rows just listed have nothing typed yet',
        ('-' * 62),
        ' Check would also stop on 1 thing(s), listed after the rows to fill.',
        "  1  Tab $tie",
        '     A row was written for connection TC-1: nothing is typed in it yet.',
        "     Fix: Fill in its values. A cell left blank keeps the template's own value.",
        '  2  Tab 2 Beam ends, beam 2, end I',
        "     Connection 'XX-9' is not on the 1 Connections tab.",
        '     Fix: Choose a connection from the list in the cell, or add this one to 1 Connections.') -join "`n")
    # the row is on the tab, under the connection's name
    Assert-Equal ([CalcFlow.Xlsx]::Read($wb).Sheet($tie).Text(5, 0)) 'TC-1'
}

Test 'Run all that stops on a mistake: the problem as where it is, what is wrong and how to fix it' {
    # run again with the wrong name still there: the row is not waited for twice, and check stops on the name
    $o = Invoke-CfShown all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal ((Get-Steps $o) -join "`n") (@(
        '  1  Model             results from frame-demo.anl',
        '  2  Read results      up to date',
        '  3  Workbook          up to date',
        '  4  Check             1 PROBLEM(S)',
        '  1  Tab 2 Beam ends, beam 2, end I') -join "`n")
    $c = Get-Closing $o
    Assert-Equal (@($c | Select-Object -Skip 1 -First 7) -join "`n") (@(
        ' STOPPED: 1 thing(s) to fix in CalcFlow.xlsx',
        ('-' * 62),
        '  1  Tab 2 Beam ends, beam 2, end I',
        "     Connection 'XX-9' is not on the 1 Connections tab.",
        '     Fix: Choose a connection from the list in the cell, or add this one to 1 Connections.',
        ' What to do',
        '   1. Fix each, save, and run Run all again.') -join "`n")
}

Test 'Run all to the end: the check, the calcs with each beam end, the summary, and DONE with the count; the next run finds the calcs up to date' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    Set-Cells $wb @(, @('2 Beam ends', 'H4', ''))
    $o = Invoke-CfShown all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $steps = Get-Steps $o
    # (nothing of the model's forces goes into this made-up check, and check says so under its line)
    Assert-True (@($o | Where-Object { $_ -like "       ! ${tie}: no column of this template takes a force of the model, so its calcs run on what is*" }).Count -eq 1) ($o -join "`n")
    Assert-Equal (@($steps | Select-Object -First 4) -join "`n") (@(
        '  1  Model             results from frame-demo.anl',
        '  2  Read results      up to date',
        '  3  Workbook          up to date',
        '  4  Check             ok   1 connection(s), 1 beam end(s), 1 calc(s) ready') -join "`n")
    Assert-Match $steps[4] '^  5  Calcs             1 run   \d+\.\d s$'
    Assert-Equal $steps[5] '  6  Summary           written  Design_Summary.xlsx'
    Assert-Equal @($o | Where-Object { $_ -eq '       ok       TC-1         beam 1, end I      ratio 0.40' }).Count 1 ($o -join "`n")
    $c = Get-Closing $o
    Assert-Equal $c[1] ' DONE   1 connection(s) ok'
    Assert-Equal $c[3] ' Summary: Design_Summary.xlsx' 'the latest, beside the workbook'
    $proj = Split-Path $wb -Parent
    Assert-True (Test-Path -LiteralPath (Join-Path $proj 'Design_Summary.xlsx')) 'the latest summary is beside the workbook'
    Assert-Equal @(Get-ChildItem -LiteralPath (Join-Path $proj 'calcflow/reports') -Filter 'Design_Summary_*.xlsx').Count 1 'and the day''s copy is kept in reports'
    $note = Join-Path $proj 'calcflow/What is in this folder.txt'
    Assert-True (Test-Path -LiteralPath $note) 'the work folder says what is in it'
    $said = [IO.File]::ReadAllText($note)
    foreach ($w in 'Keep:', 'backups   CalcFlow.xlsx as it was before each refresh; the newest 20 are kept.', 'May be deleted at any time', 'logs      every line of each run.', 'Design_Summary.xlsx') { Assert-True ($said -like "*$w*") "the folder note does not say '$w'" }
    Assert-Match $c[4] '^ Full log: calcflow[\\/]logs[\\/]run all '
    $o = Invoke-CfShown all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal @(Get-Steps $o)[4] '  5  Calcs             up to date'
    Assert-Equal (Get-Closing $o)[1] ' DONE   1 connection(s) ok'
}

Test 'with -Detail the working lines are on the screen as well, between the step lines' {
    $o = Invoke-CfShown all -Workbook $wb -Engine libreoffice -NoOpen -Detail
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like 'all      the workbook: it holds the model and the templates as they are' }).Count -eq 1) ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like 'check    1 of 1 connection calcs are ready*' }).Count -eq 1) ($o -join "`n")
    Assert-Equal @(Get-Steps $o).Count 6
}

Test 'Check and Refresh on their own have the same title and closing block' {
    $o = Invoke-CfShown check -Workbook $wb
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Match $o[1] '^ CalcFlow  -  Check +proj   '
    Assert-Equal ((Get-Steps $o) -join "`n") '  1  Check             ok   1 connection(s), 1 beam end(s), 1 calc(s) ready'
    Assert-Equal (Get-Closing $o)[1] ' DONE   1 of 1 connection calc(s) are ready to run'
    Set-Cells $wb @(, @('2 Beam ends', 'H4', 'XX-9'))
    $o = Invoke-CfShown check -Workbook $wb
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal (Get-Closing $o)[1] ' STOPPED: 1 thing(s) to fix in CalcFlow.xlsx'
    Assert-Equal @($o | Where-Object { $_ -eq '   1. Fix each, save, and run it again.' }).Count 1 ($o -join "`n")
    Set-Cells $wb @(, @('2 Beam ends', 'H4', ''))
    $o = Invoke-CfShown refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Match $o[1] '^ CalcFlow  -  Refresh +proj   '
    Assert-Equal ((Get-Steps $o) -join "`n") '  1  Workbook          refreshed'
    $c = Get-Closing $o
    Assert-Equal $c[1] ' DONE   everything you had filled in is carried over'
    Assert-Match ($c -join "`n") ' The workbook as it was: CalcFlow \(before refresh [^)]+\)\.xlsx, in calcflow\\backups\.'
    Assert-Match $c[-1] '^ Full log: calcflow[\\/]logs[\\/]refresh '
}

Test 'a refresh that could not carry something says so in its closing block, and what it lost' {
    Set-Cells $wb @(, @('1 Connections', 'F3', 'ask the checker'))
    $o = Invoke-CfShown refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 3 ($o -join "`n")
    Assert-Equal ((Get-Steps $o) | Select-Object -First 1) '  1  Workbook          refreshed, NOT EVERYTHING CARRIED'
    $c = Get-Closing $o
    Assert-Equal $c[1] ' STOPPED: 1 thing(s) you had typed are not in the refreshed CalcFlow.xlsx'
    Assert-True (@($c | Where-Object { $_ -like '     1 cell(s) typed beside a table: 1 Connections!F3 (ask the checker).*' }).Count -eq 1) ($c -join "`n")
}

Test 'a connection taken off its beam end: the run says its calc is no longer in the workbook, its filled-in copy goes to No longer used, and the summary lists what is left' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    Set-Cells $wb @(, @('2 Beam ends', 'H4', 'TC-1'))
    $o = Invoke-CfShown all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal (Get-Closing $o)[1] ' DONE   2 connection(s) ok'
    $filled = Join-Path $proj 'FilledInCalcs'
    $both = @(Get-ChildItem -LiteralPath $filled -Filter '*.xlsx' | ForEach-Object { $_.Name } | Sort-Object)
    Assert-Equal $both.Count 2 ($both -join ', ')
    $second = @($both | Where-Object { $_ -like '*M2A*' })[0]
    Assert-True ([bool]$second) ($both -join ', ')
    Set-Cells $wb @(, @('2 Beam ends', 'H4', ''))
    $o = Invoke-CfShown all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $k = [Array]::IndexOf([string[]]$o, "       - no longer in the workbook, and out of the summary: beam 2, end I ($tie). Their filled-in")
    Assert-True ($k -gt 0) ($o -join "`n")
    Assert-Equal $o[$k + 1] '         copies are in FilledInCalcs\No longer used.'
    Assert-Equal (Get-Closing $o)[1] ' DONE   1 connection(s) ok'
    Assert-Equal (@(Get-ChildItem -LiteralPath $filled -Filter '*.xlsx' | ForEach-Object { $_.Name }) -join ', ') (@($both | Where-Object { $_ -ne $second }) -join ', ') 'the folder holds what the summary reports'
    Assert-True (Test-Path -LiteralPath (Join-Path (Join-Path $filled 'No longer used') $second)) 'the copy is kept, apart'
    $state = @([CalcFlow.Csv]::ReadTable((Join-Path $proj 'calcflow/data/calc-state.csv')) | ForEach-Object { $_['Calc'] })
    Assert-Equal ($state -join ',') 'J1-M1A' 'its run is out of the records'
    $rows = @([CalcFlow.Xlsx]::Read((Join-Path $proj 'Design_Summary.xlsx')).TableRows('tblSummaryConnections'))
    Assert-Equal (@($rows | ForEach-Object { "$($_['Connection']) $($_['Beam']) $($_['End'])" }) -join ' | ') 'TC-1 1 I'
    # said once: the next run has nothing to say of it; chosen again, the calc runs again
    $o = Invoke-CfShown all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal @($o | Where-Object { $_ -like '*no longer in the workbook*' }).Count 0 ($o -join "`n")
    Assert-Equal ([CalcFlow.RegisterSchema]::IdWords('J4-M3B') + ' / ' + [CalcFlow.RegisterSchema]::IdWords('CLIP-1')) 'beam 3, end J / CLIP-1'
}

Test 'the copies of the workbook from before a refresh: the newest 20 are kept, the older ones cleared away, and the refresh says how many' {
    $keep = Join-Path $proj 'calcflow/backups'
    $have = @(Get-ChildItem -LiteralPath $keep -Filter 'CalcFlow (before refresh *).xlsx')
    Assert-True ($have.Count -ge 1 -and $have.Count -le 12) "the runs above left $($have.Count)"
    $want = 23 - $have.Count          # with the copy of the refresh below: 24
    for ($i = 1; $i -le $want; $i++) {
        $f = Join-Path $keep ('CalcFlow (before refresh 2026-01-{0:00} 080000).xlsx' -f $i)
        Copy-Item -LiteralPath $have[0].FullName -Destination $f
        (Get-Item -LiteralPath $f).LastWriteTimeUtc = New-Object datetime @(2026, 1, $i, 8, 0, 0, [DateTimeKind]::Utc)
    }
    [IO.File]::WriteAllText((Join-Path $keep 'my notes.txt'), 'kept')
    $o = Invoke-CfShown refresh -Workbook $wb -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal @($o | Where-Object { $_ -eq ' 4 of the older copies there cleared away: the newest 20 are kept.' }).Count 1 ($o -join "`n")
    $left = @(Get-ChildItem -LiteralPath $keep -Filter 'CalcFlow (before refresh *).xlsx' | ForEach-Object { $_.Name })
    Assert-Equal $left.Count 20
    foreach ($d in 1..4) { Assert-True ($left -notcontains ('CalcFlow (before refresh 2026-01-{0:00} 080000).xlsx' -f $d)) "the copy of day $d is still there" }
    Assert-True ($left -contains 'CalcFlow (before refresh 2026-01-05 080000).xlsx') 'the fifth oldest is kept'
    Assert-True (Test-Path -LiteralPath (Join-Path $keep 'my notes.txt')) 'nothing else in the folder is touched'
    # at 20 or fewer nothing goes, and nothing is said
    Remove-Item -LiteralPath (Join-Path $keep 'CalcFlow (before refresh 2026-01-05 080000).xlsx')
    $o = Invoke-CfShown refresh -Workbook $wb -NoOpen
    Assert-Equal @($o | Where-Object { $_ -like '*cleared away*' }).Count 0 ($o -join "`n")
    Assert-Equal @(Get-ChildItem -LiteralPath $keep -Filter 'CalcFlow (before refresh *).xlsx').Count 20
}

Test 'a message of check taken apart: the place before the first colon, the fix after the next, a fix known for a message that has none' {
    $p = { param($tab, $m) ([CalcFlow.Said]::Parts($tab, $m) -join ' | ') }
    Assert-Equal (& $p '2 Beam ends' "beam 4, end I: connection 'GUS-l' is not on the 1 Connections tab") "Tab 2 Beam ends, beam 4, end I | Connection 'GUS-l' is not on the 1 Connections tab. | Choose a connection from the list in the cell, or add this one to 1 Connections."
    Assert-Equal (& $p 'T003 Gusset-Check' "column 'Axial force' takes Fx: give its unit in the Unit row (kip, lbf, kN; kip-in, kip-ft, kN-m ...)") "Tab T003 Gusset-Check | Column 'Axial force' takes Fx. | Give its unit in the Unit row (kip, lbf, kN; kip-in, kip-ft, kN-m ...)."
    Assert-Equal (& $p '1 Connections' 'connection SP-1 has no template: choose one in the Template column') 'Tab 1 Connections | Connection SP-1 has no template. | Choose one in the Template column.'
    Assert-Equal (& $p 'Setup Templates' "template T001 Tie-Check: no sign map 'UP' on the Setup Sign maps tab") "Tab Setup Templates, template T001 Tie-Check | No sign map 'UP' on the Setup Sign maps tab. | "
    Assert-Equal (& $p '2 Beam ends' 'beam 99 is not in the model (renumbered or removed?), but has connection WELD-A at end I') 'Tab 2 Beam ends | Beam 99 is not in the model (renumbered or removed?), but has connection WELD-A at end I. | Give the connection to the right beam on 2 Beam ends, then clear this row.'
    Assert-Equal (& $p 'T001 Tie-Check' ('connection TC-1 has no row on this tab: add one (1 Connections says it uses this template)' + [CalcFlow.Said]::HiddenNote)) 'Tab T001 Tie-Check (the tab is hidden: in Excel, right-click a tab and choose Unhide) | Connection TC-1 has no row on this tab. | Add one (1 Connections says it uses this template).'
    Assert-Equal (& $p '3 Load cases' 'no load case has Use = Y') 'Tab 3 Load cases | No load case has Use = Y. | On 3 Load cases, put Y in Use for the cases that count.'
    # the plan's: the ones an engineer meets, in the workbook's words
    $q = [CalcFlow.Said]::PlanParts('T001 Tie-Check', 'OUTPUT_NOT_FORMULA', 'output Check!B11 holds no formula: it is not a result')
    Assert-Equal "$($q[0]) | $($q[2])" 'Tab Setup Results, template T001 Tie-Check | Correct the result''s Cell and Label cell on Setup Results, as the template has them now.'
    Assert-Match $q[1] '^A result''s cell holds no formula in the template now \(output Check!B11 holds no formula: it is not a result\)\.'
    $q = [CalcFlow.Said]::PlanParts('', 'LIBRARY', "tblInputs row 9: T002 Clip-Batch Clip!G9: load:Mx is a moment, the cell's unit kip is not")
    Assert-Equal "$($q[0]) | $($q[1])" "A template's tab, the Unit row | A column's unit does not fit what fills it (T002 Clip-Batch Clip!G9: load:Mx is a moment, the cell's unit kip is not)."
}

Test 'copies kept the way before, in a folder of their model: Run all says that each calc ran once more, where its copy is kept now, and that the folder from before is left' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    # the layout before 2026-12-09: FilledInCalcs\<model>\<copy>
    $filled = Join-Path $proj 'FilledInCalcs'
    $old = Join-Path $filled 'frame-demo'
    $statePath = Join-Path $proj 'calcflow/data/calc-state.csv'
    $st = [CalcFlow.CalcStateStore]::Load($statePath)
    New-Item -ItemType Directory -Force -Path $old | Out-Null
    $names = @()
    foreach ($x in @($st.ByKey.Values)) {
        $name = [IO.Path]::GetFileName(($x.Records -replace '\\', '/'))
        Move-Item -LiteralPath (Join-Path $filled $name) -Destination (Join-Path $old $name)
        $x.Records = ('..', 'FilledInCalcs', 'frame-demo', $name) -join [IO.Path]::DirectorySeparatorChar
        $names += $name
    }
    $st.Save($statePath)
    Assert-Equal $names.Count 1
    $o = Invoke-CfShown all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Match @(Get-Steps $o)[4] '^  5  Calcs             1 run   \d+\.\d s$'
    $k = [Array]::IndexOf([string[]]$o, '       - 1 calc step(s) ran once more: each filled-in copy is now kept in FilledInCalcs itself, and the plate')
    Assert-True ($k -gt 0) ($o -join "`n")
    Assert-Equal ($o[$k + 1].Replace('/', '\')) '         models in FilledInCalcs\STD Models. The copies from before are left as they were, in'
    Assert-Equal ($o[$k + 2].Replace('/', '\')) '         FilledInCalcs\frame-demo: delete that folder when you like.'
    Assert-Equal (Get-Closing $o)[1] ' DONE   1 connection(s) ok'
    Assert-True (Test-Path -LiteralPath (Join-Path $filled $names[0])) 'the copy is written again, in FilledInCalcs itself'
    Assert-True (Test-Path -LiteralPath (Join-Path $old $names[0])) 'the one from before is left where it was'
    # said once: the next run finds the calc up to date
    $o = Invoke-CfShown all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal @(Get-Steps $o)[4] '  5  Calcs             up to date'
    Assert-Equal @($o | Where-Object { $_ -like '*ran once more*' }).Count 0 ($o -join "`n")
}

Test 'the model under a new name: a copy of the model before that cannot be moved stops the run; once it can, the copies go to Earlier and the run says so' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    $filled = Join-Path $proj 'FilledInCalcs'
    $name = @(Get-ChildItem -LiteralPath $filled -Filter '*.xlsx')[0].Name
    Assert-Equal @(Get-ChildItem -LiteralPath (Join-Path $filled 'No longer used') -Filter '*.xlsx').Count 1 'the copy of the calc taken out above'
    Copy-Item -LiteralPath (Join-Path $proj 'frame-demo.anl') -Destination (Join-Path $proj 'frame-two.anl')
    $st = [CalcFlow.Xlsx]::Read($wb).Sheet('Start')
    $row = @(0..60 | Where-Object { $st.Text($_, 0) -eq 'Anl file' })[0] + 1
    Set-Cells $wb @(, @('Start', "B$row", 'frame-two.anl'))
    # (a file where the folder Earlier would be made: no copy can go there)
    Set-Content -LiteralPath (Join-Path $filled 'Earlier') -Value 'in the way'
    $o = Invoke-CfShown all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    $c = Get-Closing $o
    Assert-Equal $c[1] ' STOPPED: 1 file(s) of the model before could not be set aside, so nothing was calculated'
    Assert-Equal $c[3] ' The model has a new name. Its calcs are written in FilledInCalcs, and those of the model before go to'
    Assert-Equal $c[4] ' FilledInCalcs\Earlier first.'
    Assert-Equal $c[5] "  1  $name"
    Assert-Match $c[6] '^     could not be moved: \S'
    Assert-Equal (@($c | Where-Object { $_ -match '^ What to do$|^   \d\. ' }) -join "`n") (@(
        ' What to do',
        '   1. Close each file that is open, then run it again.',
        '   2. Or move them out of FilledInCalcs yourself, to wherever you keep them.') -join "`n")
    Assert-True (@($c | Where-Object { $_ -like "*$name*" }).Count -ge 1) ($c -join "`n")
    Assert-True (@($c | Where-Object { $_ -like '*Close it if it is open (in Excel, in STAAD or in a PDF viewer).*' }).Count -ge 1) ($c -join "`n")
    Assert-True (Test-Path -LiteralPath (Join-Path $filled $name)) 'the copy is where it was'
    Remove-Item -LiteralPath (Join-Path $filled 'Earlier')
    $o = Invoke-CfShown all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $k = [Array]::IndexOf([string[]]$o, '       - The model has a new name: the 1 filled-in calc(s) of model frame-demo are now in')
    Assert-True ($k -gt 0) ($o -join "`n")
    Assert-Equal ($o[$k + 1].Replace('/', '\')) '         FilledInCalcs\Earlier\frame-demo.'
    Assert-Equal (Get-Closing $o)[1] ' DONE   1 connection(s) ok'
    Assert-True (Test-Path -LiteralPath (Join-Path $filled "Earlier/frame-demo/$name")) 'the copy of the model before'
    Assert-True (Test-Path -LiteralPath (Join-Path $filled $name)) 'the copy of the model in use'
    Assert-Equal @(Get-ChildItem -LiteralPath (Join-Path $filled 'Earlier/frame-demo/No longer used') -Filter '*.xlsx').Count 1 'the copy taken out during the model before goes with it'
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $filled 'No longer used')))
    Assert-True (Test-Path -LiteralPath (Join-Path $filled 'frame-demo')) 'the folder kept the way before is still left alone'
    $rev = @([CalcFlow.Csv]::ReadTable((Join-Path $proj 'calcflow/data/calc-state.csv')) | ForEach-Object { $_['Rev'] }) -join ','
    Assert-Equal $rev 'frame-two'
}

Test 'Print PDFs: the result tab of each filled-in calc goes to FilledInCalcs\PDF; the next print finds it up to date and clears a PDF that is no tab''s; a calc that runs again loses its PDF; the menu has it' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    $filled = Join-Path $proj 'FilledInCalcs'
    $pdfDir = Join-Path $filled 'PDF'
    $base = @(Get-ChildItem -LiteralPath $filled -Filter '*.xlsx')[0].BaseName
    $pdf = Join-Path $pdfDir "$base.pdf"
    $o = Invoke-CfShown pdf -Workbook $wb -Engine libreoffice
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal $o[0] ('=' * 62)
    Assert-Match $o[1] '^ CalcFlow  -  Print PDFs +proj   \d{1,2} [A-Z][a-z]{2} \d\d:\d\d$'
    $steps = Get-Steps $o
    Assert-Equal $steps[0] '  1  Filled-in calcs   1 tab(s) of 1 calc(s): 1 to print, 0 up to date'
    Assert-Match $steps[1] '^  2  Print             1 printed   \d+\.\d s$'
    $c = Get-Closing $o
    Assert-Equal $c[1] ' DONE   1 PDF(s) printed, 0 up to date'
    Assert-Equal $c[3] ' PDFs: FilledInCalcs\PDF'
    Assert-Match $c[4] '^ Full log: calcflow[\\/]logs[\\/]print pdfs \d{4}-\d\d-\d\d \d{6}\.txt$'
    Assert-Equal (@(Get-ChildItem -LiteralPath $pdfDir | ForEach-Object { $_.Name }) -join '|') "$base.pdf" 'named as the filled-in copy: its template and its connection'
    Assert-Equal ([Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($pdf), 0, 5)) '%PDF-'
    # the next print: nothing to do. A PDF named after the copy that is no tab's of it goes; a file of the engineer's stays
    Set-Content -LiteralPath (Join-Path $pdfDir "$base - Old tab.pdf") -Value 'x'; Set-Content -LiteralPath (Join-Path $pdfDir 'my notes.pdf') -Value 'x'
    $o = Invoke-CfShown pdf -Workbook $wb -Engine libreoffice
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal ((Get-Steps $o) -join "`n") (@('  1  Filled-in calcs   1 tab(s) of 1 calc(s): 0 to print, 1 up to date', '  2  Print             up to date') -join "`n")
    Assert-Equal (Get-Closing $o)[1] ' DONE   0 PDF(s) printed, 1 up to date'
    Assert-Equal (@(Get-ChildItem -LiteralPath $pdfDir | ForEach-Object { $_.Name } | Sort-Object) -join '|') (@("$base.pdf", 'my notes.pdf' | Sort-Object) -join '|')
    # the menu lists it, and its choice runs the same step with its own closing block
    $m = @('8', 'Q' | & (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy Bypass -File (Join-Path $script:CalcFlow 'CalcFlow.ps1') menu -Workbook $wb -Engine libreoffice 2>&1 | ForEach-Object { "$_" })
    Assert-Equal @($m | Where-Object { $_ -match '^  8  Print the calcs to PDF +each result tab of the filled-in calcs, into FilledInCalcs\\PDF$' }).Count 2 ($m -join "`n")
    Assert-Equal @($m | Where-Object { $_ -eq ' DONE   0 PDF(s) printed, 1 up to date' }).Count 1 ($m -join "`n")
    Assert-Equal @($m | Where-Object { $_ -like 'menu     Print the calcs to PDF:*' }).Count 0 'the step''s own block says how it ended'
    # a value typed for the connection: its calc runs again, and the PDF of the calc as it was is gone at once
    $t = [CalcFlow.Xlsx]::Read($wb).Sheet($tie)
    $row = @(0..20 | Where-Object { $t.Text($_, 0) -eq 'TC-1' })[0]
    $col = -1
    foreach ($r in 0..$row) { foreach ($k in 0..12) { if ($t.Text($r, $k) -eq 'Demand (kip)') { $col = $k } } }
    Assert-True ($col -gt 0) 'the tab has the column'
    Set-Cells $wb @(, @($tie, ([CalcFlow.Xlsx]::ColName($col) + ($row + 1)), 15))
    $o = Invoke-CfShown all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal @($o | Where-Object { $_ -eq '       ok       TC-1         beam 1, end I      ratio 0.50' }).Count 1 ($o -join "`n")
    Assert-True (-not (Test-Path -LiteralPath $pdf)) 'no PDF of the calc as it was before'
    Assert-True (Test-Path -LiteralPath (Join-Path $pdfDir 'my notes.pdf'))
    $o = Invoke-CfShown pdf -Workbook $wb -Engine libreoffice
    Assert-Equal (Get-Closing $o)[1] ' DONE   1 PDF(s) printed, 0 up to date'
    Assert-True (Test-Path -LiteralPath $pdf)
}

Test 'Print PDFs before any calc has run: it waits, and says to run Run all' {
    $none = Join-Path $dir 'proj-none'
    $o = Invoke-CfCli new -Out $none -Anl $anl -Templates $lib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $o = Invoke-CfShown pdf -Workbook (Join-Path $none 'CalcFlow.xlsx')
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Equal @(Get-Steps $o)[0] '  1  Filled-in calcs   none yet'
    $c = Get-Closing $o
    Assert-Equal $c[1] ' WAITING FOR YOU: no calc has run yet'
    Assert-Equal (@($c | Where-Object { $_ -match '^   \d\. ' }) -join "`n") "   1. Run Run all: a PDF is printed from a calc's filled-in copy."
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $none 'FilledInCalcs'))) 'nothing is made'
}

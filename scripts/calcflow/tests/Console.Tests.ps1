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
    Assert-Match $steps[5] '^  6  Summary           written  Design_Summary_\d{4}-\d\d-\d\d\.xlsx$'
    Assert-Equal @($o | Where-Object { $_ -eq '       ok       TC-1         J1-M1A       ratio 0.40' }).Count 1 ($o -join "`n")
    $c = Get-Closing $o
    Assert-Equal $c[1] ' DONE   1 beam end(s) ok'
    Assert-Match $c[3] '^ Summary: calcflow[\\/]reports[\\/]Design_Summary_\d{4}-\d\d-\d\d\.xlsx$'
    Assert-Match $c[4] '^ Full log: calcflow[\\/]logs[\\/]run all '
    $o = Invoke-CfShown all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal @(Get-Steps $o)[4] '  5  Calcs             up to date'
    Assert-Equal (Get-Closing $o)[1] ' DONE   1 beam end(s) ok'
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

<#
.SYNOPSIS
  CalcFlow: set up, plan and run the connection calcs from one STAAD analysis package (vault/calcflow/CalcFlow map.md).

.DESCRIPTION
  The front door (2026-11-24) is a workbook, and one launcher beside it: "CalcFlow.cmd", a numbered menu that runs the
  verbs for you (2026-12-08; the Start tab's links open it).
    menu            what CalcFlow.cmd runs: -Workbook <CalcFlow.xlsx>. It asks for a number until Q, and Enter alone
                    takes the first:
                      1  Run all                         all
                      2  Refresh the workbook            refresh
                      3  Check only                      check
                      4  Write the STAAD model           the frame workbook's runner, -Std (asks before it writes over)
                      5  View the model in 3D            the frame workbook's runner, -View
                      6  Run STAAD on the plate models   staad (listed when a template makes a model)
                    4 and 5 are listed when the Start tab names a frame workbook. A workbook with no model (a master)
                    has Refresh the workbook only. Each choice is a process of its own in the same window, so its
                    report shows and its questions are asked there; then the menu comes back.
  What a run shows (2026-12-09): all, setup, refresh and check print a title, one line a step with how it ended
  (up to date, done, refreshed, WAITING, STOPPED), and one closing block: DONE, WAITING FOR YOU with what to do, or
  STOPPED with each problem as where it is, what is wrong and how to fix it. The working lines of each step (what
  was read, what was kept, every note) go to <project>\calcflow\logs\<run> <date time>.txt, and to the screen as well
  with -Detail. The other verbs print their lines as they come.
    all             every step that is due, in order, stopping where the engineer is needed (cs\Flow.cs has the
                    rules): -Workbook <CalcFlow.xlsx>. The menu's first choice.
                    With "Frame workbook" on the Start tab (Pluto's frame workbook, the .xlsx the model is kept in):
                    its .std is written when the workbook changed (scripts\frame\Build-Frame.ps1 -Std, a process of
                    its own), checked for the prints CalcFlow reads, and analysed by STAAD when its results are
                    missing or older. Without one it starts from the "Anl file" setting (or -Anl). Then post-process
                    when the results are new, refresh when the model or the templates differ from the workbook,
                    and calcs. It stops, with exit code 0, while no beam end has a connection: that is the engineer's.
                    A .std that is there is written over only on a yes, asked in the window every time (a model the
                    tool did not write is kept first as "<name> (before <date time>).std"); -OverwriteModel says yes
                    beforehand, and with no window to ask in the run stops there, with exit code 0.
    master          the master workbook, once, in a central folder: -Out <central folder> -Templates <folder>
                    -> CalcFlow.xlsx with no model (the templates, the connections and their inputs, the settings
                    do not depend on a model: set them up there, once, and keep it current with its Refresh)
                    and Setup.cmd beside it, which holds the paths of this tool, the master and the templates folder.
                    Run again on a master that is there, it writes Setup.cmd and the launchers again.
                    -From <a project's CalcFlow.xlsx> [-Templates <folder>]: the master is made from that workbook
                    as it was last saved, with everything set up in it and without its model (the beams of 2 Beam
                    ends and their connections, the values typed per beam end and the load cases are left behind:
                    they are kept by number and would land on another model's beams). The project's is not changed.
    setup           a project's folder set up, by Setup.cmd copied into it: -Out <project folder> [-Master <the master
                    CalcFlow.xlsx>] [-Templates <folder>]. Nothing that is there is written over.
                    1. the frame workbook: the one in the folder; none there, it is written from the STAAD model
                       (.std) that is in the folder, under the model's own name (scripts\frame\Build-Frame.ps1 -In
                       <name>.std -Xlsx -Out <name>: <name>.xlsx, the model itself left as it is until the workbook
                       changes); several workbooks or models, or neither, it stops and says;
                    2. CalcFlow.xlsx: written from the master with "Frame workbook" set, its template tabs hidden until
                       a connection of theirs is in use (later changes to the master do not reach it); with no master,
                       made from -Templates as new makes it;
                    3. the one launcher, CalcFlow.cmd (the menu). The frame workbook gets none of its own in a
                       CalcFlow project: its Start sheet's link opens CalcFlow.cmd (-MenuLauncher).
    new             the engineer's workbook and its launchers, once: -Out <project folder> [-Anl <file>]
                    [-Templates <folder>] [-InputFill <colour>: the fill of the cells to fill in when it is not yellow]
                    -> CalcFlow.xlsx: Start (the steps as link cells, the settings), 2 Beam ends (one row per beam of
                    the .anl, a connection at each end), 1 Connections (their names), 3 Load cases, Setup Templates,
                    a tab per template found in -Templates (one row per connection, one column per input), Setup Results,
                    Setup Sign maps; and the launcher "CalcFlow.cmd" (the menu)
    check           reads the saved workbook and the model and lists what is missing or does not fit, tab by tab:
                    -Workbook <CalcFlow.xlsx>. Writes the calc library text, a register and the plan under
                    <workbook folder>\calcflow\ (all generated). Nothing is calculated.
    calcs           check, then run and summary on the plan: -Workbook <CalcFlow.xlsx> [-Engine ...]
                    With "Write models" = Automatic on the Start tab (or -WriteModels Automatic), the run also writes
                    the STAAD models that wait, each by its template's own macro run on the calc's filled-in copy
                    (stages\Write-Models.ps1: an Excel of its own, macros on for it only; the macro's Save As window
                    and its one-button messages are answered, anything else is not: that model is left as it was, with
                    a log in calcflow\data\models). [-ModelSeconds 300]: how long one macro may take. Needs Excel.
    staad           STAAD on the models that are written and have no results yet, or older ones (a template that
                    makes a model; cs\Models.cs), then the summary: -Workbook <CalcFlow.xlsx>
                    [-StaadProgram <SProStaad.exe>] [-StaadOptions /s] [-StaadSeconds 1800]. The launcher
                    The menu's 6 runs it. The run of the calcs does the same when Run STAAD on the Start tab is Automatic.
    post-process    reads the STAAD .anl and tabulates it: -Workbook <CalcFlow.xlsx> [-Anl <file>] [-NoOpen]
                    The .anl is -Anl, else the workbook's "Anl file" setting, else you are asked for it (a file dialog).
                    -> the analysis package in <workbook folder>\calcflow\package\<anl name>\ and Model_Data.xlsx
                    beside the workbook (members, joints, supports, load cases, all end forces, enveloped end forces),
                    opened when done. Model_Data.xlsx is generated: every run writes it again.
    refresh         the workbook written again around the model and the templates folder as they are now, with
                    everything filled in carried over: -Workbook <CalcFlow.xlsx> [-Templates <folder>] [-NoWait]
                    [-NoOpen]. For a template added to the folder or changed, new beams or load cases in the model, or
                    Input cells / Result cells given on the Setup Templates tab. The workbook as it was is kept beside it
                    ("CalcFlow (before refresh <date>).xlsx"). Excel must have closed the workbook: the step waits for
                    that (-NoWait: it refuses instead), and opens the workbook again when done.
                    post-process and check say when a refresh is due.
    launchers       the launchers again (their path to this script is the one at write time): -Workbook <CalcFlow.xlsx>
    map             a look at what each template asks for, read from the cells filled yellow: -Templates <folder>
                    -Out <folder> [-InputFill <colour>,<colour>: the fill of the cells to fill in when it is not
                    yellow, six hex digits each as the Fills tab lists them] -> Template_Map.xlsx (tab Inputs found: one row per input cell, or per column of a
                    list or table, with its heading and who would fill it; tab Fills: every fill colour found, and
                    whether it is taken as inputs). Reads only: the same reading builds a template's tab in new and refresh.
    excel-check     for a workbook Excel opened with "Repaired Records: Table from /xl/tables/...": lists what in its
                    tables breaks a rule Excel has for them (a heading over 255 characters, two headings alike, a
                    heading that is not text ...) or in a conditional format's formula: -Workbook <any .xlsx> [-Repaired <the copy saved from Excel after
                    its repair>]. With -Repaired it also lists what Excel changed, heading by heading. Reads only.
  The verbs underneath, in the order a project uses them (only run calculates: with Excel where it is installed, else
  LibreOffice):
    harvest         learn each calc template's layout once: -Templates <folder or .xlsx files> [-Out harvest.xlsx]
                    -> harvest.xlsx with the drafted calc-library rows (Templates, Inputs, Outputs: inputs with their
                    guard labels and units, DCR / status / solver-check outputs) and every cell of every template
    library-new     a new calc library workbook: -Library <folder> [-Harvest harvest.xlsx] [-FromText]
                    (seeded with harvest's drafts, or rebuilt from the library's exported text)
    library-export  the edited library workbook -> its canonical text (text\*.csv), which the tool runs from:
                    -Library <folder>
    register-new    a new connection register from a package: -Package <folder> -Library <folder> -Out <register.xlsx>
    plan            the dry run: -Package <folder> -Library <folder> -Register <register.xlsx> [-Templates <folder>]
                    -Out <folder>. Every cell of every calc resolved (plan.csv, cases.csv, demands.csv, calcs.csv) and
                    every gap named (problems.csv), and plan-manifest.txt (the sources it was made from)
    run             calculates the plan's due calcs: -Plan <folder> [-Work <folder>] [-Rev R03] [-Engine auto|excel|
                    libreoffice] [-All] [-Calc <ids>] [-Visible] [-KeepRun]. Due: never run, failed, inputs changed,
                    a record missing, or a new revision (carried forward when its inputs are unchanged). Writes
                    FilledInCalcs\<rev>\ beside the work folder (the filled-in copy that governs each check, named by
                    its template and connection; its stamp is records\<rev>\<calc>\s<step>....calcflow.json in the work folder),
                    data\results\, data\calc-state.csv, then the summary. Refuses a plan whose sources changed.
    summary         reports\Design_Summary_<date>.xlsx from the plan and the last runs (cs\Summary.cs: an Overview,
                    the connections, STAAD's member code checks as read from the frame .anl, the plate models):
                    -Plan <folder>
                    [-Work <folder>] [-Register <register.xlsx>] [-Rev R03]
  -Work defaults to the plan folder's parent, -Rev to the package folder's name.
  The package itself comes from Export-AnlFrame.ps1 (a STAAD .anl -> the package).
  Exit code 0 = done with no errors; 1 = errors were listed, or a calc failed or was invalid (the files are still
  written so they can be read); 2 = bad arguments. Windows PowerShell 5.1 or PowerShell 7.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\calcflow\CalcFlow.ps1 new -Out "<project dir>"
  powershell -ExecutionPolicy Bypass -File scripts\calcflow\CalcFlow.ps1 harvest -Templates "<templates folder>" -Out "<project dir>\calcflow\harvest.xlsx"
  powershell -ExecutionPolicy Bypass -File scripts\calcflow\CalcFlow.ps1 plan -Package "<project dir>\calcflow\package\MODEL-A\R03" -Library "<library folder>" -Register "<project dir>\Connection_Register.xlsx" -Out "<project dir>\calcflow\plan"
  powershell -ExecutionPolicy Bypass -File scripts\calcflow\CalcFlow.ps1 run -Plan "<project dir>\calcflow\plan"
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory, Position = 0)][ValidateSet('all', 'menu', 'master', 'setup', 'new', 'post-process', 'refresh', 'launchers', 'check', 'calcs', 'excel-check', 'map', 'harvest', 'library-new', 'library-export', 'register-new', 'plan', 'run', 'summary', 'staad')][string]$Verb,
    [string[]]$Templates,
    [string]$Library,
    [string]$Harvest,
    [string]$Package,
    [string]$Register,
    [string]$Out,
    [switch]$FromText,
    [string]$Plan,
    [string]$Work,
    [string]$Rev,
    [ValidateSet('auto', 'excel', 'libreoffice')][string]$Engine = 'auto',
    [switch]$All,
    [string[]]$Calc,
    [switch]$Visible,
    [switch]$KeepRun,
    [string]$Workbook,
    [string]$Master,
    [string]$From,
    [string]$Anl,
    [switch]$NoOpen,
    [switch]$NoWait,
    [string]$Repaired,
    [string[]]$InputFill,
    [ValidateSet('Manual', 'Automatic')][string]$RunStaad = 'Manual',
    [string]$StaadProgram,
    [string]$StaadOptions,
    [int]$StaadSeconds = 1800,
    [ValidateSet('Manual', 'Automatic')][string]$WriteModels = 'Manual',
    [int]$ModelSeconds = 300,
    # for the tests: a program run in place of Excel and the macro, as  <program> "<filled-in copy>" "<model>.std"
    [string]$ModelWriter,
    # all: yes, beforehand, to writing the frame workbook's model over its .std (Run all asks in its window otherwise)
    [switch]$OverwriteModel,
    # all, setup, refresh, check: the working lines on the screen too (they are in the log file either way)
    [switch]$Detail
)
$ErrorActionPreference = 'Stop'

# ---- the console (2026-12-09) --------------------------------------------------------------------------------------
# Run all, Setup, Refresh and Check show a title, one line a step and one closing block that says how it ended and what
# to do. The working lines every step prints (what was read, what was kept, each note) go to a log file under
# <project>\calcflow\logs, and to the screen as well with -Detail. Every other verb shows its lines as it always did.
#   Write-Host      as every working line of this script calls it, is the function below: the line goes to the log,
#                   and to the screen when the working lines are shown.
#   Write-CfShow    a line of the layout: always on the screen, and in the log.
#   Start-CfRun     the title, and the log opened (the lines printed before the project's folder was known go in).
#   Write-CfStep    one line a step: its number, its name, how it ended; Write-CfSub a line of detail under it.
#   Close-Cf        the closing block: DONE, WAITING FOR YOU or STOPPED, each problem as where, what, how to fix.
# A verb that Run all runs as a process of its own (post-process, refresh, calcs, run) is a step of it: the environment
# tells it so. It shows no title and no closing block, writes to the same log, numbers its step lines on from Run
# all's, and leaves how it ended in a file for Run all to close with.
$script:CfLaid = @('all', 'setup', 'refresh', 'check') -contains $Verb
$script:CfStepOf = "$env:CALCFLOW_STEP"
$script:CfLogFile = ''
if ($script:CfStepOf) { $script:CfLogFile = "$env:CALCFLOW_LOG" }
$script:CfShowAll = [bool]$Detail -or ($env:CALCFLOW_DETAIL -eq '1') -or (-not $script:CfLaid -and -not $script:CfStepOf)
$script:CfPending = New-Object System.Collections.Generic.List[string]
$script:CfStepNo = 0
if ($script:CfStepOf -and "$env:CALCFLOW_STEPNO" -match '^\d+$') { $script:CfStepNo = [int]$env:CALCFLOW_STEPNO }
$script:CfRule = 62

function Add-CfLog([string]$Text) {
    if ($script:CfLogFile) { try { [IO.File]::AppendAllText($script:CfLogFile, $Text + "`r`n") } catch { } }
    elseif ($script:CfLaid -and $script:CfPending.Count -lt 5000) { $script:CfPending.Add($Text) }
}

function Write-Host {
    param([Parameter(Position = 0)][object]$Object = '', [ConsoleColor]$ForegroundColor, [switch]$NoNewline)
    Add-CfLog ([string]$Object)
    if (-not $script:CfShowAll) { return }
    if ($PSBoundParameters.ContainsKey('ForegroundColor')) { Microsoft.PowerShell.Utility\Write-Host $Object -ForegroundColor $ForegroundColor -NoNewline:$NoNewline }
    else { Microsoft.PowerShell.Utility\Write-Host $Object -NoNewline:$NoNewline }
}

function Write-CfShow([string]$Text, [string]$Color) {
    Add-CfLog $Text
    if ($Color) { Microsoft.PowerShell.Utility\Write-Host $Text -ForegroundColor $Color } else { Microsoft.PowerShell.Utility\Write-Host $Text }
}

# The log of a run opened in the project's folder: the lines printed so far go in first.
function Open-CfLog {
    if ($script:CfStepOf -or -not $script:CfLaid -or $script:CfLogFile -or -not $script:CfDir) { return }
    try {
        $logs = Join-Path (Join-Path $script:CfDir 'calcflow') 'logs'
        [void][IO.Directory]::CreateDirectory($logs)
        $stem = '{0} {1}' -f $script:CfWhat.ToLowerInvariant(), $script:CfStamp.ToString('yyyy-MM-dd HHmmss')
        $script:CfLogFile = Join-Path $logs ($stem + '.txt')
        # (a second run within the second has a log of its own)
        for ($n = 2; (Test-Path -LiteralPath $script:CfLogFile); $n++) { $script:CfLogFile = Join-Path $logs ('{0} {1}.txt' -f $stem, $n) }
        [IO.File]::WriteAllText($script:CfLogFile, ("CalcFlow, {0}, {1}`r`n{2}`r`n`r`n" -f $script:CfWhat, $script:CfStamp.ToString('yyyy-MM-dd HH:mm:ss'), $script:CfDir))
        foreach ($l in $script:CfPending) { [IO.File]::AppendAllText($script:CfLogFile, $l + "`r`n") }
    }
    catch { $script:CfLogFile = '' }
    $script:CfPending.Clear()
    $env:CALCFLOW_LOG = $script:CfLogFile
    try { [CalcFlow.EngineerWorkbook]::FolderNote($script:CfDir) } catch { }
}

# The title of a run and its log, for a verb run on its own. Dir: the project's folder; What: the run's name.
# LogLater: the log is opened by Open-CfLog, once the run has something of its own in the folder (a Setup that
# stops before it writes anything leaves the folder as it found it).
function Start-CfRun([string]$Dir, [string]$What, [switch]$LogLater) {
    $script:CfDir = $Dir
    if ($script:CfStepOf -or -not $script:CfLaid) { return }
    $stamp = Get-Date
    $script:CfWhat = $What; $script:CfStamp = $stamp
    if (-not $LogLater) { Open-CfLog }
    # the steps this run starts as processes of their own write to the same log, and leave how they ended here
    $env:CALCFLOW_LOG = $script:CfLogFile
    $env:CALCFLOW_STEP = $Verb
    $env:CALCFLOW_OUTCOME = Join-Path (Join-Path (Join-Path $Dir 'calcflow') 'data') 'outcome.json'
    if ($script:CfShowAll) { $env:CALCFLOW_DETAIL = '1' }
    $left = ' CalcFlow  -  {0}' -f $What
    $right = '{0}   {1}' -f (Split-Path -Leaf $Dir), $stamp.ToString('d MMM HH:mm', [Globalization.CultureInfo]::InvariantCulture)
    Write-CfShow ('=' * $script:CfRule) 'DarkGray'
    Write-CfShow ($left + (' ' * [Math]::Max(2, $script:CfRule - $left.Length - $right.Length)) + $right) 'White'
    Write-CfShow ('=' * $script:CfRule) 'DarkGray'
}

# One line a step. Kind says the colour: ok (done now), same (nothing to do), wait, stop, off (not reached).
function Write-CfStep([string]$Name, [string]$Outcome, [string]$Kind, [string[]]$Subs) {
    if (-not $script:CfLaid -and -not $script:CfStepOf) { return }
    $script:CfStepNo++
    $env:CALCFLOW_STEPNO = "$($script:CfStepNo)"
    $color = 'Gray'
    switch ($Kind) { 'ok' { $color = 'Green' } 'same' { $color = 'DarkGray' } 'wait' { $color = 'Yellow' } 'stop' { $color = 'Red' } 'off' { $color = 'DarkGray' } }
    $head = ' {0,2}  {1}' -f $script:CfStepNo, $Name.PadRight(18)
    Add-CfLog ($head + $Outcome)
    Microsoft.PowerShell.Utility\Write-Host $head -NoNewline
    Microsoft.PowerShell.Utility\Write-Host $Outcome -ForegroundColor $color
    # (what a step has to say under its line repeats its working lines: with those on the screen it is said once)
    if (-not $script:CfShowAll) { foreach ($t in @($Subs)) { if ($t) { Write-CfSub $t } } }
}

# a line of detail under the step just written; Mark: - (said), ! (to look at), or a word such as ok, over
function Write-CfSub([string]$Text, [string]$Mark = '-', [string]$Color = 'Gray', [switch]$Raw) {
    if (-not $script:CfLaid -and -not $script:CfStepOf) { return }
    $lead = '       {0} ' -f $Mark
    if ($Raw) { Write-CfShow ($lead + $Text) $Color; return }
    $width = 110 - $lead.Length
    $first = $true
    foreach ($line in (Split-CfText $Text $width)) {
        if ($first) { Write-CfShow ($lead + $line) $Color } else { Write-CfShow ((' ' * $lead.Length) + $line) $Color }
        $first = $false
    }
}

# a sentence broken into lines of a width, at its spaces
function Split-CfText([string]$Text, [int]$Width) {
    $lines = @()
    $line = ''
    foreach ($w in ("$Text" -split '\s+')) {
        if (-not $w) { continue }
        if ($line.Length -gt 0 -and ($line.Length + 1 + $w.Length) -gt $Width) { $lines += $line; $line = $w }
        elseif ($line.Length -gt 0) { $line = "$line $w" }
        else { $line = $w }
    }
    if ($line) { $lines += $line }
    return , $lines
}

# The name of a file for the screen: the folder is said once, in the title. Inside the project: from its folder.
function Get-CfShort([string]$Path, [string]$Dir) {
    if (-not $Path) { return '' }
    if ($Dir -and $Path.StartsWith($Dir, [StringComparison]::OrdinalIgnoreCase)) { return $Path.Substring($Dir.Length).TrimStart('\', '/') }
    return [IO.Path]::GetFileName($Path)
}

# How a run ends. Kind: done, waiting, stopped. Head: said beside the word. Lines: plain lines under it. Items: the
# things to fix, each @{ Where; What; Fix }. Do: what to do, numbered. A step of Run all leaves it all in a file.
function Close-Cf([string]$Kind, [string]$Head, [string[]]$Lines, $Items, [string[]]$Do, [string]$Color) {
    if ($script:CfStepOf) {
        if ($env:CALCFLOW_OUTCOME) {
            try {
                [void][IO.Directory]::CreateDirectory((Split-Path -Parent $env:CALCFLOW_OUTCOME))
                $o = @{ kind = $Kind; head = $Head; lines = @($Lines | Where-Object { $_ }); items = @($Items | Where-Object { $_ }); do = @($Do | Where-Object { $_ }); color = $Color }
                if ($script:CfExtra) { foreach ($k in $script:CfExtra.Keys) { $o[$k] = $script:CfExtra[$k] } }
                [IO.File]::WriteAllText($env:CALCFLOW_OUTCOME, ($o | ConvertTo-Json -Depth 4))
            }
            catch { }
        }
        return
    }
    if (-not $script:CfLaid) { return }
    $word = 'DONE'; $c = 'Green'
    if ($Kind -eq 'waiting') { $word = 'WAITING FOR YOU'; $c = 'Yellow' }
    elseif ($Kind -eq 'stopped') { $word = 'STOPPED'; $c = 'Red' }
    elseif ($Kind -eq 'part') { $word = 'DONE IN PART'; $c = 'Yellow' }
    if ($Color) { $c = $Color }
    $lead = ' ' + $word
    if ($Head) { if ($Kind -eq 'done') { $lead += '   ' } else { $lead += ': ' } }
    Write-CfShow ('-' * $script:CfRule) 'DarkGray'
    $first = $true
    $headLines = @(Split-CfText $Head (100 - $lead.Length))
    if ($headLines.Count -eq 0) { $headLines = @('') }
    foreach ($line in $headLines) { if ($first) { Write-CfShow ($lead + $line) $c } else { Write-CfShow ((' ' * $lead.Length) + $line) $c }; $first = $false }
    Write-CfShow ('-' * $script:CfRule) 'DarkGray'
    foreach ($l in @($Lines)) { if ($l) { foreach ($line in (Split-CfText $l 104)) { Write-CfShow (' ' + $line) } } }
    $n = 0
    foreach ($it in @($Items)) {
        if (-not $it) { continue }
        $n++
        $lead = ' {0,2}  ' -f $n
        $pad = ' ' * $lead.Length
        Write-CfShow ($lead + [string]$it.Where) 'White'
        foreach ($line in (Split-CfText ([string]$it.What) 98)) { Write-CfShow ($pad + $line) }
        if ($it.Fix) {
            $first = $true
            foreach ($line in (Split-CfText ([string]$it.Fix) 92)) { if ($first) { Write-CfShow ($pad + 'Fix: ' + $line) 'Cyan' } else { Write-CfShow ($pad + '     ' + $line) 'Cyan' }; $first = $false }
        }
    }
    $steps = @($Do | Where-Object { $_ })
    if ($steps.Count -gt 0) {
        Write-CfShow ' What to do' 'White'
        $k = 0
        foreach ($d in $steps) {
            $k++
            $first = $true
            foreach ($line in (Split-CfText $d 96)) { if ($first) { Write-CfShow ('   {0}. {1}' -f $k, $line) } else { Write-CfShow ('      ' + $line) }; $first = $false }
        }
    }
    if ($script:CfLogFile) { Write-CfShow (' Full log: {0}' -f (Get-CfShort $script:CfLogFile $script:CfDir)) 'DarkGray' }
}

# how the step that was just run as a process of its own ended, as it left it (null: it left nothing)
function Read-CfOutcome {
    $f = $env:CALCFLOW_OUTCOME
    if (-not $f -or -not (Test-Path -LiteralPath $f)) { return $null }
    try { $o = [IO.File]::ReadAllText($f) | ConvertFrom-Json } catch { $o = $null }
    try { [IO.File]::Delete($f) } catch { }
    return $o
}

# the lines of a step's outcome as the closing block takes them
function Get-CfItems($Outcome) {
    $items = @()
    if ($Outcome -and $Outcome.items) { foreach ($i in @($Outcome.items)) { $items += @{ Where = [string]$i.Where; What = [string]$i.What; Fix = [string]$i.Fix } } }
    return , $items
}
. (Join-Path $PSScriptRoot 'Import-CalcFlow.ps1')
. (Join-Path $PSScriptRoot 'Stage.ps1')
. (Join-Path $PSScriptRoot 'ModelWrite.ps1')
Import-CalcFlowEngine
# a bar for each long step, drawn only on a console (cs\Progress.cs); an error closes the bar's line before it is said
[CalcFlow.Progress]::Auto()
trap { try { [CalcFlow.Progress]::Close() } catch { }; break }

function Get-CfFull([string]$Path) { return $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path) }

function Stop-CfArgs([string]$Message) {
    # (a run that cannot start says so on the screen whatever is shown of its working lines)
    # As a step of Run all: left for Run all to close with. On its own: the closing block, or, with the working
    # lines shown, the line as it always was (said once either way).
    if ($script:CfStepOf) { Close-Cf 'stopped' '' @($Message) $null $null }
    elseif ($script:CfLaid -and -not $script:CfShowAll) { Close-Cf 'stopped' '' @($Message) $null $null; exit 2 }
    Write-Host $Message -ForegroundColor Red
    exit 2
}

# project data (packages, registers, plans, harvests of real templates) never lands in the repo; the tests' own
# output folder (gitignored) is the exception
function Assert-CfOutsideRepo([string]$Path) {
    $repo = (Resolve-Path -LiteralPath (Join-Path (Join-Path $PSScriptRoot '..') '..')).Path.TrimEnd('\', '/')
    $testsOut = (Join-Path (Join-Path $PSScriptRoot 'tests') 'out')
    $sep = [IO.Path]::DirectorySeparatorChar
    $inRepo = $Path.StartsWith($repo + $sep, [StringComparison]::OrdinalIgnoreCase) -or $Path -eq $repo
    $inTests = $Path.StartsWith($testsOut + $sep, [StringComparison]::OrdinalIgnoreCase) -or $Path -eq $testsOut
    if ($inRepo -and -not $inTests) { Stop-CfArgs "This is project data: write it outside the repo (got $Path)." }
}

function Need([string]$Name, $Value) { if (-not $Value) { Stop-CfArgs "$Verb needs -$Name." } }

# The folder a verb writes into is tried before its long steps (the templates read, the model read): a file is made
# in it as a workbook's is, and removed. A folder the system will not let the tool write in stops the run here, with
# the system's own reason and what to do, in place of an error about a temp file after the reading is done.
function Assert-CfWritable([string]$Folder) {
    $why = [CalcFlow.SharedFile]::CannotWriteIn($Folder)
    if ($why) { Stop-CfArgs $why }
}

function Show-CfProblems($Problems, [string]$Indent = '') {
    foreach ($p in $Problems) {
        $color = if ($p.Severity -eq 'Error') { 'Red' } else { 'Yellow' }
        $tag = if ($p.Severity -eq 'Error') { '[error]' } else { '[warn ]' }
        Write-Host ("{0}{1} {2}" -f $Indent, $tag, ($p.ToString().Substring($p.Severity.Length + 1))) -ForegroundColor $color
    }
}

# the plan, the library and the work folder of run / summary (the plan's manifest says where its sources are)
function Open-CfPlan {
    Need 'Plan' $Plan
    $planDir = Get-CfFull $Plan
    if (-not (Test-Path -LiteralPath (Join-Path $planDir 'calcs.csv'))) { Stop-CfArgs "Not a plan folder (no calcs.csv): $planDir" }
    $set = [CalcFlow.PlanSet]::Load($planDir)
    $workDir = if ($Work) { Get-CfFull $Work } else { Split-Path -Parent $planDir }
    Assert-CfOutsideRepo $workDir
    $libDir = $set.Source('library')
    if (-not $libDir) { Stop-CfArgs "The plan has no plan-manifest.txt (made before CalcFlow ran calcs): run plan again." }
    $lib = [CalcFlow.Library]::Load($libDir)
    if ($lib.ErrorCount -gt 0) { Show-CfProblems $lib.Problems; Stop-CfArgs "The calc library has errors: fix them, run library-export, plan, then run." }
    $r = if ($Rev) { $Rev } else { $set.DefaultRev }
    return [pscustomobject]@{ Dir = $planDir; Set = $set; Work = $workDir; Library = $lib; Rev = $r }
}

# the STAAD models of the calcs whose template makes one: what waits for each, in words. The tool writes no such
# model: the engineer does, with the template's macro, and the line says so (the first wording, "are written from
# these calcs", read as if the run had written them).
function Show-CfModels($Sum) {
    if ($Sum.Models.Count -eq 0) { return }
    $wait = @($Sum.Models | Where-Object { $_.Waiting })
    $who = "which you write with the template's macro (the tool does not)"
    if ($WriteModels -eq 'Automatic') { $who = "which the tool writes by running the template's macro (Write models = Automatic; one it could not write is yours)" }
    Write-Host ("models   {0} calc(s) make a STAAD model, {4}: {1} waiting, {2} with nothing left to do. The models go in {3}" -f $Sum.Models.Count, $wait.Count, ($Sum.Models.Count - $wait.Count), $Sum.ModelsDir, $who)
    $n = 0
    foreach ($m in $wait) {
        $n++
        if ($n -gt 20) { Write-Host ("  ... and {0} more: the Models tab of the summary lists every one" -f ($wait.Count - 20)) -ForegroundColor Yellow; break }
        $who = $m.Mark
        if ($m.Calc -ne $m.Mark) { $who = "$($m.Mark) ($($m.Calc))" }
        Write-Host ("  {0}: {1}" -f $who, $m.Next) -ForegroundColor Yellow
    }
}

# The models that wait to be written (the calc ran; its model is missing, or older than the calc), each written from
# its filled-in copy by the template's own macro: the Write-Models stage, in an Excel of its own. A model that is not
# written is left as it was, with why and a log; the count of those is returned. -ModelWriter (the tests): a program
# in place of Excel and the macro.
function Invoke-CfWriteModels($P) {
    $rows = [CalcFlow.Models]::Build($P.Set, $P.Library, $P.Work, $P.Rev, $true)
    $todo = @($rows | Where-Object { $_.NeedsWriting })
    if ($todo.Count -eq 0) {
        if ($rows.Count -gt 0) { Write-Host 'models   no model waits to be written: each is written, or its calc has not run yet' -ForegroundColor Green }
        return 0
    }
    $failed = New-Object System.Collections.Generic.List[object]
    $doneNames = New-Object System.Collections.Generic.List[string]
    if ($ModelWriter) {
        Write-Host ("models   {0} model(s) to write from their filled-in copies, by {1} in place of the template's macro" -f $todo.Count, $ModelWriter)
        foreach ($m in $todo) {
            $copy = $m.Copy; $std = $m.Std
            $r = Invoke-CfModelWrite -Std $std -LogPath ([CalcFlow.Models]::MacroLog($P.Work, $m)) -What (" from {0}, by {1}" -f [IO.Path]::GetFileName($copy), $ModelWriter) -Write {
                param($lines)
                $o = & $ModelWriter $copy $std 2>&1
                foreach ($l in @($o)) { $lines.Add("  $l") }
                if ($LASTEXITCODE -ne 0) { throw "the writer ended with exit code $LASTEXITCODE" }
            }
            if ($r.Ok) { $doneNames.Add($m.StdName) } else { $failed.Add([pscustomobject]@{ Name = $m.StdName; Message = $r.Message; Log = $r.Log }) }
        }
    }
    else {
        $excel = (Test-CfWindows) -and ($null -ne [Type]::GetTypeFromProgID('Excel.Application'))
        if (-not $excel) {
            Write-Host ("[note ] Write models = Automatic needs Excel on this machine: {0} model(s) are left for you to write with the template's macro" -f $todo.Count) -ForegroundColor Yellow
            return 0
        }
        Write-Host ("models   {0} model(s) to write from their filled-in copies, each by its template's macro, in an Excel of its own (its windows are answered for you)" -f $todo.Count)
        $list = @($todo | ForEach-Object { @{ Copy = $_.Copy; Std = $_.Std; Macro = $_.Macro; Log = [CalcFlow.Models]::MacroLog($P.Work, $_) } })
        $onStep = { param($st) if ($st) { [CalcFlow.Progress]::Hide(); Write-Host "  $st"; [CalcFlow.Progress]::Unhide() } }
        $r = Invoke-CfStage -Name 'Write-Models' -Plan @{ Models = $list; SecondsPerModel = $ModelSeconds } -WorkDir (Join-Path $P.Work 'run') -TimeoutSeconds ($todo.Count * ($ModelSeconds + 90) + 180) -OnStep $onStep
        $said = @{}
        if ($r.Result) {
            foreach ($n in @($r.Result.Done)) { if ($n) { $doneNames.Add([string]$n); $said[[string]$n] = $true } }
            foreach ($f in @($r.Result.Failed)) { if ($f) { $failed.Add([pscustomobject]@{ Name = [string]$f.Name; Message = [string]$f.Message; Log = [string]$f.Log }); $said[[string]$f.Name] = $true } }
        }
        # (a stage that was stopped, or fell over, says nothing of the models it did not reach)
        $why = 'the step ended before this model'
        if ($r.Killed) { $why = "Excel stopped answering while $($r.Step), and was stopped" }
        elseif ($r.Result -and $r.Result.Message) { $why = [string]$r.Result.Message }
        foreach ($m in $todo) { if (-not $said.ContainsKey($m.StdName)) { $failed.Add([pscustomobject]@{ Name = $m.StdName; Message = $why; Log = [CalcFlow.Models]::MacroLog($P.Work, $m) }) } }
    }
    foreach ($n in $doneNames) { Write-Host "  written  $n" -ForegroundColor Green }
    foreach ($f in $failed) {
        Write-Host ("  failed   {0}: {1}" -f $f.Name, $f.Message) -ForegroundColor Red
        Write-Host ("           It is as it was: write it by hand with the template's macro. What the macro showed is in {0}" -f $f.Log) -ForegroundColor Red
    }
    $color = 'Green'
    if ($failed.Count -gt 0) { $color = 'Red' }
    Write-Host ("models   {0} model(s): {1} written, {2} not" -f $todo.Count, $doneNames.Count, $failed.Count) -ForegroundColor $color
    return $failed.Count
}

# STAAD's engine and what follows the model's name: the command line, else the Start tab (Settings; null: no workbook
# to read), else for the engine the environment variable the frame workbook's own Run STAAD launcher reads
function Get-CfStaadChoice($Settings) {
    $prog = $StaadProgram
    $opts = $StaadOptions
    if ($Settings) {
        if (-not $prog -and $Settings.ContainsKey([CalcFlow.EngineerWorkbook]::StaadProgramSetting)) { $prog = $Settings[[CalcFlow.EngineerWorkbook]::StaadProgramSetting] }
        if (-not $opts -and $Settings.ContainsKey([CalcFlow.EngineerWorkbook]::StaadOptionsSetting)) { $opts = $Settings[[CalcFlow.EngineerWorkbook]::StaadOptionsSetting] }
    }
    if (-not $prog) { $prog = [Environment]::GetEnvironmentVariable([CalcFlow.Flow]::StaadVariable) }
    if (-not $opts) { $opts = '/s' }
    return [pscustomobject]@{ Program = "$prog".Trim(); Options = "$opts".Trim() }
}

function Show-CfNoEngine([string]$Program) {
    if ($Program) { Write-Host "staad    STAAD's engine is not at '$Program' ('$([CalcFlow.EngineerWorkbook]::StaadProgramSetting)' on the Start tab, or the environment variable $([CalcFlow.Flow]::StaadVariable)): give the full path of $([CalcFlow.Staad]::Engine)" -ForegroundColor Red }
    else { Write-Host "staad    STAAD's engine ($([CalcFlow.Staad]::Engine)) was not found under Program Files\Bentley\Engineering: give its full path as '$([CalcFlow.EngineerWorkbook]::StaadProgramSetting)' on the Start tab" -ForegroundColor Red }
}

# Run all: a line for each step, said before it is done (or that it is not due)
function Write-CfAll([string]$Text, [string]$Color) {
    Write-Host ''
    if ($Color) { Write-Host "all      $Text" -ForegroundColor $Color } else { Write-Host "all      $Text" }
}

# STAAD on the models that are written and wait for it (Models.cs); the count of runs that did not end well.
# Settings: the Start tab's, where the command line gave none (null: no workbook to read).
function Invoke-CfStaad($P, $Settings) {
    $choice = Get-CfStaadChoice $Settings
    $prog = $choice.Program
    $opts = $choice.Options
    $rows = [CalcFlow.Models]::Build($P.Set, $P.Library, $P.Work, $P.Rev, $true)
    if ($rows.Count -eq 0) { Write-Host "staad    no calc of this project writes a STAAD model ('Makes a model' on the Setup Templates tab)"; return 0 }
    $todo = New-Object 'System.Collections.Generic.List[CalcFlow.ModelRow]'
    foreach ($m in $rows) { if ($m.NeedsStaad) { $todo.Add($m) } }
    if ($todo.Count -eq 0) { Write-Host 'staad    no model waits for STAAD: each is either not written yet, or has its results' -ForegroundColor Green; return 0 }
    $engine = [CalcFlow.Staad]::Find($prog)
    if (-not $engine) {
        Show-CfNoEngine $prog
        Write-Host ("         {0} model(s) wait for STAAD" -f $todo.Count) -ForegroundColor Red
        return $todo.Count
    }
    Write-Host ("staad    {0} model(s) to analyse: ""{1}"" STAAD ""<model>.std"" {2}" -f $todo.Count, $engine, $opts)
    $log = [Action[string]] { param($m) [CalcFlow.Progress]::Hide(); Write-Host "  $m"; [CalcFlow.Progress]::Unhide() }
    $res = [CalcFlow.Staad]::Run($engine, $opts, $todo, $StaadSeconds, $log)
    $bad = 0
    foreach ($r in $res) { if (-not $r.Ok) { $bad++ } }
    $color = 'Green'
    if ($bad -gt 0) { $color = 'Red' }
    Write-Host ("staad    {0} model(s) analysed: {1} ended well, {2} did not" -f $res.Count, ($res.Count - $bad), $bad) -ForegroundColor $color
    return $bad
}

# The largest plate results of each model whose results are there and ended well. They are read from the model's
# .anl by the Pluto lib's plate reader (AnlPlateReader: the original plate parsers) and kept in
# data\models\<model>.stress.csv; a model is read again only when its .anl is newer than that file.
# What a model prints is what is listed: the largest over the element centres, over the corners, both, or none
# (a note). What was read is held against the maxima STAAD prints under each table (Stress check). A model that
# cannot be read (a joint given twice ...) is a problem (the model waits: Next step); results with no shell
# elements at all are a note, since a model that is no plate model has nothing to wait for.
function Update-CfModelStress($P) {
    $todo = @([CalcFlow.Models]::Build($P.Set, $P.Library, $P.Work, $P.Rev, $false) | Where-Object { [CalcFlow.Models]::StressDue($P.Work, $_) })
    if ($todo.Count -eq 0) { return }
    Write-Host ("stresses {0} model(s): reading the plate stresses of their results" -f $todo.Count)
    $values = New-Object 'System.Collections.Generic.List[string[]]'
    $problems = New-Object 'System.Collections.Generic.List[string]'
    $notes = New-Object 'System.Collections.Generic.List[string]'
    $inv = [Globalization.CultureInfo]::InvariantCulture
    foreach ($m in $todo) {
        $values.Clear(); $problems.Clear(); $notes.Clear()
        $check = ''
        try {
            Import-PlutoLib
            $r = [AnlPlateReader]::Read($m.Anl)
            foreach ($x in $r.Largest) {
                $values.Add([string[]]@($x.Point, $x.Quantity, $x.Value.ToString('R', $inv), $x.Unit, $x.Element.ToString($inv), $x.Joint.ToString($inv), $x.Face, $x.LoadCase.ToString($inv)))
            }
            foreach ($x in $r.Problems) { if ($r.PlateModel) { $problems.Add($x) } else { $notes.Add($x) } }
            foreach ($x in $r.Notes) { $notes.Add($x) }
            if ($r.Largest.Count -gt 0) {
                $tables = '{0} table' -f $r.TablesChecked
                if ($r.TablesChecked -ne 1) { $tables += 's' }
                if ($r.TablesChecked -eq 0) { $check = 'STAAD printed no maxima' }
                elseif ($r.TablesAgree -eq $r.TablesChecked) { $check = "agrees with STAAD's own maxima ($tables)" }
                else { $check = 'differs: see Stress note' }
            }
        }
        catch { $problems.Add("the file could not be read: $($_.Exception.Message)") }
        [CalcFlow.Models]::WriteStress($P.Work, $m, $values, $problems, $notes, $check)
        foreach ($x in $problems) { Write-Host ("  {0}: {1}" -f $m.StdName, $x) -ForegroundColor Yellow }
        $color = 'Yellow'
        if ($check -notlike 'differs*') { $color = 'Gray' }
        foreach ($x in $notes) { Write-Host ("  {0}: {1}" -f $m.StdName, $x) -ForegroundColor $color }
        if ($check) { Write-Host ("  {0}: what was read {1}" -f $m.StdName, $check) }
    }
}

function Write-CfSummary($P) {
    $regPath = if ($Register) { Get-CfFull $Register } else { $P.Set.Source('register') }
    if (-not $regPath -or -not (Test-Path -LiteralPath $regPath)) { Stop-CfArgs "No register to summarise against ($regPath): give -Register." }
    $reg = [CalcFlow.Register]::Load($regPath)
    Update-CfModelStress $P
    $sum = [CalcFlow.Summary]::Build($P.Set, $P.Library, $reg, $P.Work, $P.Rev)
    $path = [CalcFlow.Summary]::Write($sum, (Join-Path $P.Work 'reports'), $P.Dir)
    $script:CfSummaryPath = $path
    # the same beside the engineer's workbook, under one name: the one to open (the dated one is the day's record)
    $latest = [CalcFlow.Summary]::WriteLatest($sum, $P.Dir)
    $script:CfSummaryLatest = $latest
    if ($latest) { $script:CfSummaryPath = $latest }
    Write-Host ("summary  {0}: {1} beam ends -- {2} OK, {3} over the limit, {4} invalid, {5} failed, {6} not run, {7} gaps / blocked, {8} excluded" -f $path, $sum.Connections.Count,
        $sum.Count('OK'), $sum.Count('Over limit'), $sum.Count('Invalid'), $sum.Count('Failed'), $sum.Count('Not run'), ($sum.Count('Gaps') + $sum.Count('Blocked')), $sum.Count('Excluded')) -ForegroundColor Green
    if ($latest) { Write-Host ("         the latest is {0}, beside the workbook (the dated copy above is the day's record)" -f [CalcFlow.Summary]::LatestName) }
    elseif (Test-Path -LiteralPath (Join-Path (Split-Path -Parent $P.Work) ([CalcFlow.EngineerWorkbook]::FileName))) {
        Write-Host ("[note ] {0} beside the workbook is open in Excel and was not written over: this run's summary is the dated one above. Close it and run again to bring it up to date." -f [CalcFlow.Summary]::LatestName) -ForegroundColor Yellow
    }
    # the members: STAAD's own code checks of the model (cs\MemberChecks.cs); they do not change the exit code
    $m = $sum.Members
    if ($m.Any) {
        $worst = ''
        if (-not [double]::IsNaN($m.MaxRatio)) { $worst = '; largest ratio {0} (member {1})' -f $m.MaxRatio.ToString('0.###', [Globalization.CultureInfo]::InvariantCulture), $m.MaxMember }
        $color = 'Green'
        if ($m.Fail -gt 0) { $color = 'Red' }
        Write-Host ("members  {0} of the model, by STAAD's code check: {1} PASS, {2} FAIL, {3} not designed, {4} not checked{5}" -f $m.Members.Count, $m.Pass, $m.Fail, $m.NotDesigned, $m.NotChecked, $worst) -ForegroundColor $color
    }
    Show-CfModels $sum
    return $sum
}

# the engine: Excel (through the Recalc-Workbooks stage, a Windows PowerShell 5.1 child) or LibreOffice
function New-CfEngine([string]$WorkDir) {
    $excel = $false
    if (Test-CfWindows) { $excel = $null -ne [Type]::GetTypeFromProgID('Excel.Application') }
    $why = ''
    $pick = [CalcFlow.Engines]::Pick($Engine, $excel, [ref]$why)
    if (-not $pick) { Stop-CfArgs $why }
    $runDir = Join-Path $WorkDir 'run'
    if ($pick -eq 'libreoffice') {
        return New-Object CalcFlow.LibreOfficeEngine -ArgumentList @([CalcFlow.LibreOffice]::Find(), (Join-Path $runDir 'libreoffice-profile'))
    }
    $ver = ''
    try { $ver = ((Get-ItemProperty -LiteralPath 'Registry::HKEY_CLASSES_ROOT\Excel.Application\CurVer').'(default)') -replace '^Excel\.Application\.', '' } catch { }
    $script:StageDir = $runDir
    $recalc = [Action[System.Collections.Generic.IList[string], string]] {
        param($files, $outDir)
        # (the stage says which workbook it is on: the bar of the run follows it inside the batch)
        $onStep = {
            param($st)
            if ($st -match '^calculating .+ \((\d+) of (\d+)\)$') { [CalcFlow.Progress]::Peek('run', [int]$Matches[1] - 1, ('Excel: calculating {0} of {1}' -f $Matches[1], $Matches[2])) }
            elseif ($st) { [CalcFlow.Progress]::Note('run', "Excel: $st") }
        }
        $r = Invoke-CfStage -Name 'Recalc-Workbooks' -Plan @{ Files = @($files); OutDir = $outDir; Visible = [bool]$Visible; SecondsPerFile = 300 } -WorkDir $script:StageDir -TimeoutSeconds 900 -OnStep $onStep
        if ($r.Killed) { throw "Excel stopped answering while $($r.Step); it was stopped" }
        if (-not $r.Result -or -not $r.Result.Ok) {
            $msg = "exit code $($r.ExitCode)"
            if ($r.Result -and $r.Result.Message) { $msg = $r.Result.Message }
            throw "Excel could not calculate the batch: $msg"
        }
        [CalcFlow.Progress]::Hide()
        foreach ($f in @($r.Result.Failed)) { if ($f) { Write-Host ("  [error] Excel: {0}: {1}" -f $f.File, $f.Message) -ForegroundColor Red } }
        [CalcFlow.Progress]::Unhide()
    }
    # One Excel for 200 workbooks (2026-12-09; it was 50, and each batch is a process of its own that starts Excel).
    # A larger batch is safe as the stage is watched: it gives a deadline before each workbook, and what Excel saved
    # before it stopped answering is read all the same (CalcRunner.Run). It is not all of a run at once because a
    # calc's result is kept when its batch is read back: a run that is closed half-way keeps the batches it finished.
    return New-Object CalcFlow.DelegateEngine -ArgumentList @('Excel', $ver, [CalcFlow.Engines]::ExcelBatch, $recalc)
}

# the .anl to read, picked in a file dialog (Windows, an interactive run); $null when none was picked
function Select-CfAnl([string]$StartDir) {
    if (-not (Test-CfWindows) -or -not [Environment]::UserInteractive) { return $null }
    Add-Type -AssemblyName System.Windows.Forms
    $d = New-Object System.Windows.Forms.OpenFileDialog
    $d.Title = 'CalcFlow: choose the STAAD analysis output (.anl)'
    $d.Filter = 'STAAD analysis output (*.anl)|*.anl|All files (*.*)|*.*'
    $d.InitialDirectory = $StartDir
    # an owner that stays on top, so the dialog does not open behind the console window
    $owner = New-Object System.Windows.Forms.Form
    $owner.TopMost = $true
    $picked = $null
    try { if ($d.ShowDialog($owner) -eq [System.Windows.Forms.DialogResult]::OK) { $picked = $d.FileName } }
    finally { $owner.Dispose(); $d.Dispose() }
    return $picked
}

# the template workbooks under a folder (or the files given), Excel's lock files left out
function Get-CfTemplateFiles([string[]]$From) {
    $files = New-Object System.Collections.Generic.List[string]
    foreach ($t in $From) {
        $full = Get-CfFull $t
        if (Test-Path -LiteralPath $full -PathType Container) {
            $patterns = '*.xlsx', '*.xlsm', '*.xltx', '*.xltm', '*.xls', '*.xlsb', '*.xlt'
            foreach ($f in Get-ChildItem -LiteralPath $full -Recurse -File -Include $patterns | Where-Object { $_.Name -notlike '~$*' } | Sort-Object FullName) { $files.Add($f.FullName) }
        }
        elseif (Test-Path -LiteralPath $full -PathType Leaf) { $files.Add($full) }
        else { Stop-CfArgs "No such template file or folder: $t" }
    }
    return , $files.ToArray()
}

# reads an .anl into the package folder of a project (<project>\calcflow\package\<anl name>) and notes it as the
# project's current model; exits 1 when the analysis output has errors. Returns the package.
function Read-CfAnl([string]$AnlPath, [string]$ProjectDir) {
    if (-not (Test-Path -LiteralPath $AnlPath -PathType Leaf)) { Stop-CfArgs "No such .anl: $AnlPath" }
    Import-PlutoLib
    Write-Host ''
    Write-Host "reading  $AnlPath"
    # (the reader says its passes on the console itself: where the working lines are not shown, they go to the log)
    $m = $null
    if ($script:CfShowAll) { $m = [AnlFrameReader]::Read($AnlPath) }
    else {
        $out0 = [Console]::Out
        $cap = New-Object IO.StringWriter
        try { [Console]::SetOut($cap); $m = [AnlFrameReader]::Read($AnlPath) }
        finally { [Console]::SetOut($out0) }
        foreach ($l in ($cap.ToString() -split "`r?`n")) { if ($l.Trim()) { Add-CfLog $l.TrimEnd() } }
    }
    foreach ($p in $m.Problems) {
        $color = if ($p.Severity -eq 'Error') { 'Red' } else { 'Yellow' }
        $tag = if ($p.Severity -eq 'Error') { '[error]' } else { '[warn ]' }
        Write-Host ("{0} {1}: {2}" -f $tag, $p.Code, $p.Message) -ForegroundColor $color
    }
    if ($m.ErrorCount -gt 0) {
        Write-Host ("not written: the analysis output has {0} error(s). Nothing was changed." -f $m.ErrorCount) -ForegroundColor Red
        Close-Cf 'stopped' '' @($m.Problems | Where-Object { $_.Severity -eq 'Error' } | Select-Object -First 6 | ForEach-Object { "$($_.Message)" }) $null $null
        exit 1
    }
    $script:CfReadNotes = @($m.Problems | Where-Object { $_.Severity -ne 'Error' } | ForEach-Object { "$($_.Message)" })
    $work = Join-Path $ProjectDir 'calcflow'
    $name = [IO.Path]::GetFileNameWithoutExtension($AnlPath)
    $pkgDir = Join-Path (Join-Path $work 'package') $name
    [void][FramePackageWriter]::Write($m, $pkgDir)
    [IO.File]::WriteAllText((Join-Path $work 'current-package.txt'), $name)
    return [CalcFlow.AnalysisPackage]::Load($pkgDir)
}

# the template workbooks of -Templates learned (new, master, setup): what each asks for and gives
function Read-CfTemplates {
    $tdir = Get-CfFull $Templates[0]
    $tfiles = Get-CfTemplateFiles $Templates
    if ($tfiles.Count -eq 0) { Stop-CfArgs "No template workbooks found in $tdir." }
    Set-CfInputFills $InputFill
    $h = [CalcFlow.Harvest]::Run([string[]]$tfiles, $tdir)
    foreach ($k in $h.Skipped) { Write-Host ("[skip ] {0}: {1}" -f $k[0], $k[1]) -ForegroundColor Yellow }
    foreach ($p in $h.Problems) { Write-Host "[error] $p" -ForegroundColor Red }
    Write-Host ("learned  {0} template workbook(s): {1} inputs, {2} results" -f $h.Templates.Count, $h.Inputs.Count, $h.Outputs.Count)
    Show-CfColoured $h
    return $h
}

# the frame workbook's runner (scripts\frame\Build-Frame.ps1) as a process of its own, its report shown; its exit code
function Invoke-CfFrame {
    $exe = (Get-Process -Id $PID).Path
    $runner = Join-Path (Join-Path (Split-Path -Parent $PSScriptRoot) 'frame') 'Build-Frame.ps1'
    # (its report only: redirected, it is plain lines. Its error stream is left to the console, as Windows PowerShell
    # 5.1 turns a redirected error line of a program into an error of this script)
    $o = & $exe -NoProfile -ExecutionPolicy Bypass -File $runner @args
    $code = $LASTEXITCODE
    # (its last RESULT line, for a caller that needs more than the exit code; its own question line is the caller's to word)
    $script:CfFrameResult = $null
    $script:CfFrameLines = @()
    foreach ($l in @($o)) {
        $line = "$l"
        $script:CfFrameLines += $line.Trim()
        if ($line -like 'RESULT *') { try { $script:CfFrameResult = $line.Substring(7) | ConvertFrom-Json } catch { } }
        if (-not $line.Trim() -or $line -match '^\[(step|load|ask)\s*\]' -or $line -like 'RESULT *') { continue }
        Write-Host "  $line"
    }
    return $code
}

# A yes or no asked in the window: $true, $false, or $null when there is no window to ask in (input or output taken
# by another program, as in a script or a test).
function Read-CfYes([string]$Title, [string]$Text, [string]$Yes, [string]$No) {
    if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected) { return $null }
    $choices = [Management.Automation.Host.ChoiceDescription[]]@(
        (New-Object Management.Automation.Host.ChoiceDescription '&Yes', $Yes),
        (New-Object Management.Automation.Host.ChoiceDescription '&No', $No))
    try { return ($Host.UI.PromptForChoice($Title, $Text, $choices, 1) -eq 0) } catch { return $null }
}

# the project's current model (the last .anl post-processed); stops when there is none
function Get-CfCurrentPackage([string]$ProjectDir) {
    $work = Join-Path $ProjectDir 'calcflow'
    $ptr = Join-Path $work 'current-package.txt'
    if (-not (Test-Path -LiteralPath $ptr)) { Stop-CfArgs 'No model has been read for this workbook yet: run Run all first (it reads the model''s results).' }
    $pkgDir = Join-Path (Join-Path $work 'package') ([IO.File]::ReadAllText($ptr).Trim())
    return [CalcFlow.AnalysisPackage]::Load($pkgDir)
}

# the templates folder of a workbook: -Templates, else its "Templates folder" setting ('' when neither is given)
# the fills that mark the cells to fill in, when it is not yellow: checked here, then used by every harvest of the run
function Set-CfInputFills([string[]]$Fills) {
    try { $set = [CalcFlow.TemplateLook]::Colours([string[]]@($Fills | Where-Object { $_ })) }
    catch { Stop-CfArgs ("Input fill: " + $_.Exception.InnerException.Message) }
    [CalcFlow.Harvest]::InputFills = New-Object 'System.Collections.Generic.List[string]' (, [string[]]@($set))
}

# how each template's inputs were found: from its coloured cells, or guessed from its formulas when it has none
function Show-CfColoured($H) {
    $n = $H.Coloured.Count
    $guessed = @($H.Templates | Where-Object { -not $H.Coloured.Contains($_['Template']) } | ForEach-Object { $_['File'] })
    Write-Host ("inputs   {0} template workbook(s) read from their coloured cells, {1} with none: guessed from their formulas" -f $n, $guessed.Count)
    if ($n -gt 0 -and $guessed.Count -gt 0) {
        $more = ''
        if ($guessed.Count -gt 8) { $more = ' ...' }
        Write-Host ("[note ] no cell with the input fill in: {0}{1}. Its inputs are guessed; if it uses another colour, give it as Input fill on the Start tab." -f (($guessed | Select-Object -First 8) -join ', '), $more) -ForegroundColor Yellow
    }
}

function Get-CfTemplatesDir([string]$Wb) {
    if ($Templates) { return (Get-CfFull $Templates[0]) }
    $set = [CalcFlow.EngineerWorkbook]::Settings($Wb)
    if ($set.ContainsKey([CalcFlow.EngineerWorkbook]::TemplatesSetting)) { return $set[[CalcFlow.EngineerWorkbook]::TemplatesSetting] }
    return ''
}

# what changed since the workbook was set up (a template added or changed, beams or load cases new in the model):
# said as notes that end with what to do. Returns how many.
function Get-CfDrift([string]$Wb, $Pkg) {
    $tdir = Get-CfTemplatesDir $Wb
    $files = $null
    if ($tdir -and (Test-Path -LiteralPath $tdir -PathType Container)) { $files = [string[]](Get-CfTemplateFiles @($tdir)) }
    return , @([CalcFlow.ProjectBook]::Drift($Wb, $Pkg, $tdir, $files))
}

# how many template tabs the workbook shows and holds hidden (a project's workbook shows those in use)
function Show-CfTabs([string]$Wb) {
    $line = [CalcFlow.ProjectBook]::TabsLine($Wb)
    if ($line) { Write-Host "tabs     $line" }
}

function Show-CfDrift([string]$Wb, $Pkg) {
    $notes = Get-CfDrift $Wb $Pkg
    foreach ($n in $notes) { Write-Host "[note ] $n" -ForegroundColor Yellow }
    if ($notes.Count -gt 0) { Write-Host '         Refresh (the menu''s 2, and Run all by itself) brings the workbook up to date and keeps what you have filled in.' -ForegroundColor Yellow }
    return $notes.Count
}

# What Check's pass over the workbook would stop on, as the closing block lists a problem, and nothing printed: for
# a stop of Run all that comes before Check, so that the engineer fixes it all in one go. None when it cannot be run.
function Get-CfOpenProblems([string]$Wb, $Pkg) {
    $items = @()
    try {
        $set = [CalcFlow.EngineerWorkbook]::Settings($Wb)
        $tdir = ''
        if ($set.ContainsKey([CalcFlow.EngineerWorkbook]::TemplatesSetting)) { $tdir = $set[[CalcFlow.EngineerWorkbook]::TemplatesSetting] }
        if (-not $tdir) { return , $items }
        $limit = ''
        if ($set.ContainsKey([CalcFlow.EngineerWorkbook]::LimitSetting)) { $limit = $set[[CalcFlow.EngineerWorkbook]::LimitSetting] }
        $x = [CalcFlow.ProjectBook]::Expand($Wb, $Pkg, (Join-Path (Join-Path (Split-Path -Parent $Wb) 'calcflow') 'generated'), $limit, $tdir)
        foreach ($p in @($x.Problems | Where-Object { $_[0] -eq 'Error' })) {
            Add-CfLog ("[fix  ] {0}: {1}" -f $p[1], $p[2])
            $q = [CalcFlow.Said]::Parts($p[1], $p[2])
            $items += @{ Where = $q[0]; What = $q[1]; Fix = $q[2] }
        }
    }
    catch { $items = @() }
    finally { try { [CalcFlow.Progress]::End('expand') } catch { } }
    return , $items
}

# check: the saved workbook -> library text, register and plan under <project>\calcflow; $true when nothing is wrong
function Invoke-CfCheck([string]$Wb) {
    $dir = Split-Path -Parent $Wb
    Assert-CfOutsideRepo $dir
    $work = Join-Path $dir 'calcflow'
    $set = [CalcFlow.EngineerWorkbook]::Settings($Wb)
    $tdir = ''
    if ($Templates) { $tdir = Get-CfFull $Templates[0] }
    elseif ($set.ContainsKey([CalcFlow.EngineerWorkbook]::TemplatesSetting)) { $tdir = $set[[CalcFlow.EngineerWorkbook]::TemplatesSetting] }
    if (-not $tdir) { Stop-CfArgs 'Start tab: give the "Templates folder" setting (the folder that holds the calc template workbooks).' }
    $limit = ''
    if ($set.ContainsKey([CalcFlow.EngineerWorkbook]::LimitSetting)) { $limit = $set[[CalcFlow.EngineerWorkbook]::LimitSetting] }
    # ---- a workbook with no model (a master): its set-up is checked, and nothing is planned (2026-12-09: Check
    # answered "run Run all first" there, and a mistake in the master was found in each project made from it)
    $isProject = [CalcFlow.EngineerWorkbook]::IsProject($set) -or (Test-Path -LiteralPath (Join-Path $work 'current-package.txt'))
    if (-not $isProject) {
        Write-Host ''
        Write-Host ("workbook {0}" -f $Wb)
        Write-Host 'model    none: this is a master. Its set-up is checked; nothing is planned or calculated.'
        $x = [CalcFlow.ProjectBook]::Expand($Wb, $null, (Join-Path $work 'generated'), $limit, $tdir)
        foreach ($p in $x.Problems) {
            $color = if ($p[0] -eq 'Error') { 'Red' } else { 'Yellow' }
            $tag = if ($p[0] -eq 'Error') { '[fix  ]' } else { '[note ]' }
            Write-Host ("{0} {1}: {2}" -f $tag, $p[1], $p[2]) -ForegroundColor $color
        }
        Write-Host ("read     {0} connections on {1} templates" -f $x.Marks, $x.Templates)
        $notes = @($x.Problems | Where-Object { $_[0] -ne 'Error' } | ForEach-Object { "{0}: {1}" -f $_[1], $_[2] })
        if ($x.ErrorCount -gt 0) {
            Write-Host ("check    {0} thing(s) to fix in the workbook. Fix them, save, and check again." -f $x.ErrorCount) -ForegroundColor Red
            Write-CfStep 'Check' ("{0} PROBLEM(S)" -f $x.ErrorCount) 'stop'
            $items = @($x.Problems | Where-Object { $_[0] -eq 'Error' } | ForEach-Object { $q = [CalcFlow.Said]::Parts($_[1], $_[2]); @{ Where = $q[0]; What = $q[1]; Fix = $q[2] } })
            Close-Cf 'stopped' ("{0} thing(s) to fix in {1}" -f $x.ErrorCount, [IO.Path]::GetFileName($Wb)) $null $items @('Fix each, save, and run it again.')
            return $false
        }
        Write-Host ("check    the set-up of {0} connection(s) on {1} template(s) is ready for a project" -f $x.Marks, $x.Templates) -ForegroundColor Green
        Write-CfStep 'Check' ("ok   {0} connection(s) on {1} template(s)" -f $x.Marks, $x.Templates) 'ok'
        if (-not $script:CfShowAll) { foreach ($t in ($notes | Select-Object -First 4)) { Write-CfSub $t '!' 'Yellow' } }
        Close-Cf 'done' ("the set-up of {0} connection(s) is ready for a project" -f $x.Marks) @('Nothing was calculated: a master has no model. A project is set up from it with Setup.cmd.') $null $null
        return $true
    }
    $pkg = Get-CfCurrentPackage $dir
    Write-Host ''
    Write-Host ("workbook {0}" -f $Wb)
    Write-Host ("model    {0} ({1})" -f $pkg.Folder, $pkg.Source)
    [void](Show-CfDrift $Wb $pkg)
    $x = [CalcFlow.ProjectBook]::Expand($Wb, $pkg, (Join-Path $work 'generated'), $limit, $tdir)
    foreach ($p in $x.Problems) {
        $color = if ($p[0] -eq 'Error') { 'Red' } else { 'Yellow' }
        $tag = if ($p[0] -eq 'Error') { '[fix  ]' } else { '[note ]' }
        Write-Host ("{0} {1}: {2}" -f $tag, $p[1], $p[2]) -ForegroundColor $color
    }
    Write-Host ("read     {0} connections on {1} templates, {2} beam ends with a connection" -f $x.Marks, $x.Templates, $x.Connections)
    $wbShort = [IO.Path]::GetFileName($Wb)
    $rerun = 'Fix each, save, and run it again.'
    if ($script:CfStepOf -eq 'all') { $rerun = 'Fix each, save, and run Run all again.' }
    if ($x.ErrorCount -gt 0) {
        Write-Host ("check    {0} thing(s) to fix in the workbook. Fix them, save, and check again." -f $x.ErrorCount) -ForegroundColor Red
        Write-CfStep 'Check' ("{0} PROBLEM(S)" -f $x.ErrorCount) 'stop'
        $items = @($x.Problems | Where-Object { $_[0] -eq 'Error' } | ForEach-Object { $q = [CalcFlow.Said]::Parts($_[1], $_[2]); @{ Where = $q[0]; What = $q[1]; Fix = $q[2] } })
        Close-Cf 'stopped' ("{0} thing(s) to fix in {1}" -f $x.ErrorCount, $wbShort) $null $items @($rerun)
        return $false
    }
    $lib = [CalcFlow.Library]::Load($x.LibraryFolder)
    $reg = [CalcFlow.Register]::Load($x.RegisterPath)
    $res = [CalcFlow.Planner]::Run($pkg, $lib, $reg, $tdir)
    $planDir = Join-Path $work 'plan'
    [void]$res.Write($planDir)
    [CalcFlow.PlanManifest]::Write($planDir, $pkg, $lib, $reg, $tdir)
    Show-CfProblems $res.Problems
    $ready = @($res.Calcs | Where-Object { $_.Status -eq 'Ready' }).Count
    $color = if ($res.ErrorCount -gt 0) { 'Red' } else { 'Green' }
    Write-Host ("check    {0} of {1} connection calcs are ready: {2} error(s), {3} warning(s). Details in {4}" -f $ready, $res.Calcs.Count, $res.ErrorCount, $res.WarningCount, $planDir) -ForegroundColor $color
    # the layout: one line for the check, what to look at under it, and the problems in the closing block
    $notes = @($x.Problems | Where-Object { $_[0] -ne 'Error' } | ForEach-Object { "{0}: {1}" -f $_[1], $_[2] }) + @($res.Problems | Where-Object { $_.Severity -ne 'Error' } | ForEach-Object { "$($_.Message)" })
    if ($res.ErrorCount -gt 0) {
        $items = @($res.Problems | Where-Object { $_.Severity -eq 'Error' } | ForEach-Object { $q = [CalcFlow.Said]::PlanParts($_.Calc, $_.Code, $_.Message); @{ Where = $q[0]; What = $q[1]; Fix = $q[2] } })
        # the calcs that are ready run all the same (2026-12-09: one template file that was gone stopped three calcs
        # that had nothing to do with it); the run then ends on the ones that could not start. Check alone runs nothing.
        if ($Verb -ne 'check' -and $ready -gt 0) {
            Write-Host ("check    the {0} calc(s) that are ready run all the same; the run ends on what could not start" -f $ready) -ForegroundColor Yellow
            Write-CfStep 'Check' ("{0} PROBLEM(S)   {1} of {2} calc(s) are ready and run all the same" -f $res.ErrorCount, $ready, $res.Calcs.Count) 'wait'
            if (-not $script:CfShowAll) {
                foreach ($it in ($items | Select-Object -First 4)) { Write-CfSub ("{0}: {1}" -f $it.Where, $it.What) 'x' 'Red' }
                if ($items.Count -gt 4) { Write-CfSub ("and {0} more, in the closing block" -f ($items.Count - 4)) 'x' 'Red' }
            }
            return $true
        }
        Write-CfStep 'Check' ("{0} PROBLEM(S)" -f $res.ErrorCount) 'stop'
        Close-Cf 'stopped' ("{0} thing(s) stand in the way of the calcs" -f $res.ErrorCount) $null $items @($rerun)
        return $false
    }
    Write-CfStep 'Check' ("ok   {0} connection(s), {1} beam end(s), {2} calc(s) ready" -f $x.Marks, $x.Connections, $ready) 'ok'
    if (-not $script:CfShowAll) {
        foreach ($t in ($notes | Select-Object -First 4)) { Write-CfSub $t '!' 'Yellow' }
        if ($notes.Count -gt 4) { Write-CfSub ("and {0} more notes, in the log" -f ($notes.Count - 4)) '!' 'Yellow' }
    }
    if ($Verb -eq 'check') { Close-Cf 'done' ("{0} of {1} connection calc(s) are ready to run" -f $ready, $res.Calcs.Count) @('Nothing was calculated: Run all runs them.') $null $null }
    return $true
}

# The calcs of a plan that are due, run: Run calcs and Run all come here in the same process (2026-12-09; the run was a
# process of its own, started by the check that made its plan), and the verb `run` on a plan folder. It ends the
# process with the run's exit code. What it reads of the switches (-Plan, -Work, -Engine, -RunStaad ...) is the
# script's own, which Run calcs sets from the workbook's Start tab before it comes here.
function Invoke-CfRunVerb {
    $P = Open-CfPlan
    $stale = [CalcFlow.PlanManifest]::Stale($P.Dir)
    if ($stale.Count -gt 0) {
        foreach ($w in $stale) { Write-Host "[stale] $w" -ForegroundColor Red }
        Stop-CfArgs 'The plan is out of date: run plan again, then run.'
    }
    $tdir = if ($Templates) { Get-CfFull $Templates[0] } else { $P.Set.Source('templates') }
    $eng = New-CfEngine $P.Work
    $jobs = [CalcFlow.CalcJob]::FromPlan($P.Set, $P.Library, $tdir)
    $runner = New-Object CalcFlow.CalcRunner -ArgumentList @($P.Work, $P.Rev, $P.Set.Source('package'))
    $runner.KeepRunFolder = [bool]$KeepRun
    # (a line printed while the bar of the run is up goes above it)
    $runner.Log = [Action[string]] { param($m) [CalcFlow.Progress]::Hide(); Write-Host "  $m"; [CalcFlow.Progress]::Unhide() }
    $calcs = New-Object 'System.Collections.Generic.List[string]'
    foreach ($c in @($Calc)) { if ($c) { $calcs.Add($c) } }
    $due = $runner.Due($jobs, [bool]$All, $calcs)
    Write-Host ''
    Write-Host ("plan     {0}: {1} calc steps ready, {2} due (rev {3})" -f $P.Dir, $jobs.Count, $due.Count, $P.Rev)
    foreach ($g in @($due | Group-Object Due)) { Write-Host ("         {0}: {1}" -f $g.Name, $g.Count) -ForegroundColor DarkGray }
    Write-Host ("engine   {0} {1}" -f $eng.Name, $eng.Version)
    $bad = 0
    $ran = @{}
    foreach ($j in $due) { $ran[$j.Key] = $true }
    if ($due.Count -gt 0) {
        $s = $runner.Run($eng, $due)
        foreach ($m in $s.Messages) { Write-Host "  [error] $m" -ForegroundColor Red }
        $color = if ($s.Failed -gt 0 -or $s.Invalid -gt 0) { 'Red' } else { 'Green' }
        Write-Host ("run      {0} calc steps: {1} OK, {2} invalid, {3} failed, {4} carried forward; {5} cases in {6} workbooks ({7:0.0} s)" -f $s.Jobs, $s.Ok, $s.Invalid, $s.Failed, $s.Carried, $s.Cases, $s.Evaluations, $s.Seconds) -ForegroundColor $color
        $bad = $s.Failed + $s.Invalid
    }
    # A step that came out invalid is not run again while its inputs are the same: it is still invalid, and the
    # run says so every time, in place of "up to date" (2026-12-09: a second Run all read as done).
    $standing = @($runner.Standing($jobs) | Where-Object { -not $ran.ContainsKey($_.Key) })
    if ($standing.Count -gt 0) {
        Write-Host ("run      {0} calc step(s) stand as they ended in an earlier run, their inputs unchanged since:" -f $standing.Count) -ForegroundColor Red
        foreach ($x in $standing) { Write-Host ("  {0,-8} {1} step {2} ({3}): {4}" -f $x.Result.ToLowerInvariant(), $x.Calc, $x.Step, $x.Template, $x.Message) -ForegroundColor Red }
        $bad += $standing.Count
    }
    elseif ($due.Count -eq 0) { Write-Host 'run      every calc step is up to date' -ForegroundColor Green }
    # (Run STAAD = Automatic: the models that are written and wait for STAAD are analysed before the summary)
    # (Write models = Automatic: the models that wait are written by their templates' macros, before STAAD)
    if ($WriteModels -eq 'Automatic') { $bad += (Invoke-CfWriteModels $P) }
    if ($RunStaad -eq 'Automatic') { $bad += (Invoke-CfStaad $P $null) }
    # the calcs the workbook no longer has (a connection taken off its beam end): out of the records, their
    # filled-in copies set aside, and said, so that what is beside the summary is what it reports
    $calcIds = New-Object 'System.Collections.Generic.List[string]'
    foreach ($c in $P.Set.Calcs) { $calcIds.Add([string]$c['Calc']) }
    $retired = @($runner.Retire($calcIds))
    if ($retired.Count -gt 0) {
        Write-Host ("retired  {0} calc(s) are no longer in the workbook: {1}" -f $retired.Count, ($retired -join ', ')) -ForegroundColor Yellow
        Write-Host ("         They are out of the summary, and their filled-in copies are in {0}\{1}\{2}." -f [CalcFlow.CalcRunner]::FilledFolder, $P.Rev, [CalcFlow.CalcRunner]::RetiredFolder) -ForegroundColor Yellow
    }
    $sum = Write-CfSummary $P
    # the layout: the calcs in one line, the beam ends under it (the ones to look at first), then the summary
    if ($due.Count -gt 0) {
        $kind = 'ok'
        if ($s.Failed + $s.Invalid -gt 0) { $kind = 'stop' }
        $kept = $jobs.Count - $due.Count
        $text = "{0} run" -f $s.Jobs
        if ($s.Ok -ne $s.Jobs) { $text = "{0} of {1} came out" -f $s.Ok, $s.Jobs }
        if ($kept -gt 0) { $text += ", {0} up to date" -f $kept }
        Write-CfStep 'Calcs' ("{0}   {1:0.0} s" -f $text, $s.Seconds) $kind
    }
    else { Write-CfStep 'Calcs' 'up to date' 'same' }
    if ($retired.Count -gt 0) {
        Write-CfSub ("no longer in the workbook, and out of the summary: {0}. Their filled-in copies are in {1}\{2}\{3}." -f ($retired -join ', '), [CalcFlow.CalcRunner]::FilledFolder, $P.Rev, [CalcFlow.CalcRunner]::RetiredFolder) '-' 'Yellow'
    }
    $rank = @('Failed', 'Invalid', 'Over limit', 'Gaps', 'Blocked', 'Not run', 'OK')
    $withCalc = @($sum.Connections | Where-Object { $_.Status -ne 'Excluded' } | Sort-Object @{ Expression = { [Array]::IndexOf($rank, $_.Status) } }, @{ Expression = { if ([double]::IsNaN($_.Max)) { 0 } else { $_.Max } }; Descending = $true })
    $shown = 0
    foreach ($c in $withCalc) {
        if ($shown -ge 12) { break }
        $word = 'ok'; $col = 'Gray'
        switch ($c.Status) { 'Over limit' { $word = 'over'; $col = 'Yellow' } 'Invalid' { $word = 'invalid'; $col = 'Red' } 'Failed' { $word = 'failed'; $col = 'Red' } 'Not run' { $word = 'not run'; $col = 'Yellow' } 'Gaps' { $word = 'gaps'; $col = 'Red' } 'Blocked' { $word = 'blocked'; $col = 'Red' } }
        $ratio = ''
        if (-not [double]::IsNaN($c.Max)) { $ratio = 'ratio ' + $c.Max.ToString('0.00', [Globalization.CultureInfo]::InvariantCulture) }
        $at = [CalcFlow.Summary]::EndWords($c.Conn)
        $line = '{0,-12} {1,-18} {2}' -f $c.Conn.Type, $at, $ratio
        if ($c.Status -ne 'OK' -and $c.Status -ne 'Over limit' -and $c.Why) { $line = '{0,-12} {1,-18} {2}' -f $c.Conn.Type, $at, $c.Why }
        if ($line.Length -gt 98) { $line = $line.Substring(0, 95) + '...' }
        Write-CfSub $line.TrimEnd() $word.PadRight(8) $col -Raw
        $shown++
    }
    if ($withCalc.Count -gt $shown) { Write-CfSub ("and {0} more beam end(s), in the summary" -f ($withCalc.Count - $shown)) }
    if ($sum.Models.Count -gt 0) {
        $wait = @($sum.Models | Where-Object { $_.Waiting }).Count
        $mk = 'ok'; if ($wait -gt 0) { $mk = 'wait' }
        Write-CfStep 'Plate models' ("{0} model(s), {1} waiting" -f $sum.Models.Count, $wait) $mk
    }
    $sumShort = Get-CfShort $script:CfSummaryPath (Split-Path -Parent $P.Work)
    Write-CfStep 'Summary' ("written  {0}" -f [IO.Path]::GetFileName($script:CfSummaryPath)) 'ok'
    # (for Run all: whether a calc ran, and where the summary to open is)
    $script:CfExtra = @{ ran = 0; summary = "$($script:CfSummaryLatest)" }
    if ($due.Count -gt 0) { $script:CfExtra.ran = $s.Jobs }
    $parts = @(('{0} beam end(s) ok' -f $sum.Count('OK')))
    foreach ($st in 'Over limit', 'Invalid', 'Failed', 'Not run') {
        $n = $sum.Count($st)
        if ($n -gt 0) { $words = @{ 'Over limit' = 'over the limit'; 'Invalid' = 'invalid'; 'Failed' = 'failed'; 'Not run' = 'not run' }; $parts += ('{0} {1}' -f $n, $words[$st]) }
    }
    $gaps = $sum.Count('Gaps') + $sum.Count('Blocked')
    if ($gaps -gt 0) { $parts += "$gaps waiting on a fix" }
    $head = $parts -join ', '
    $tail = @(("Summary: {0}" -f $sumShort))
    # the calcs that could not start: the plan's errors (the others ran; Check let the run go on)
    $stuck = @($P.Set.Problems | Where-Object { $_['Severity'] -eq 'Error' })
    $stuckItems = @($stuck | ForEach-Object { $q = [CalcFlow.Said]::PlanParts([string]$_['Calc'], [string]$_['Code'], [string]$_['Message']); @{ Where = $q[0]; What = $q[1]; Fix = $q[2] } })
    $notReady = @($P.Set.Calcs | Where-Object { [string]$_['Status'] -ne 'Ready' }).Count
    if ($stuck.Count -gt 0) { Write-Host ("blocked  {0} calc(s) could not start: {1} thing(s) stand in their way (the plan's errors, above the run)" -f $notReady, $stuck.Count) -ForegroundColor Red }
    if ($bad -gt 0) {
        $items = @($runner.Standing($jobs) | ForEach-Object { $w = [CalcFlow.RegisterSchema]::IdWords($_.Calc); if ($w -eq $_.Calc) { $w = "Calc $w" } else { $w = $w.Substring(0, 1).ToUpperInvariant() + $w.Substring(1) }; @{ Where = ("{0}, step {1} ({2})" -f $w, $_.Step, $_.Template); What = ("{0}: {1}" -f $_.Result.ToLowerInvariant(), $_.Message); Fix = '' } })
        $do = @('Open the filled-in copy the summary names for each (tab Calcs), put right what the template cannot work out, then run it again.')
        if ($stuck.Count -gt 0) { $do += 'Fix what stands in the way of the calcs that could not start, save, and run it again.' }
        Close-Cf 'stopped' ("{0} calc(s) did not come out; {1}" -f $bad, $head) $tail ($items + $stuckItems) $do
        exit 1
    }
    if ($stuck.Count -gt 0) {
        Close-Cf 'part' ("{0} calc(s) could not start; {1}" -f $notReady, $head) $tail $stuckItems @('Fix each, save, and run it again. What has run is kept: only what changed is calculated.')
        exit 1
    }
    $c2 = ''
    if ($sum.Count('Over limit') -gt 0) { $c2 = 'Yellow' }
    if ($sum.Count('Invalid') + $sum.Count('Failed') + $gaps -gt 0) { $c2 = 'Red' }
    Close-Cf 'done' $head $tail $null $null $c2
    exit 0
}

switch ($Verb) {
    'all' {
        Need 'Workbook' $Workbook
        $wb = Get-CfFull $Workbook
        if (-not (Test-Path -LiteralPath $wb)) { Stop-CfArgs "No such workbook: $wb" }
        $dir = Split-Path -Parent $wb
        Assert-CfOutsideRepo $dir
        Start-CfRun $dir 'Run all'
        $wbName = [IO.Path]::GetFileName($wb)
        $again = 'Save, then run Run all again. It carries on from here.'
        $exe = (Get-Process -Id $PID).Path
        $set = [CalcFlow.EngineerWorkbook]::Settings($wb)
        $frameKey = [CalcFlow.EngineerWorkbook]::FrameSetting
        $anlKey = [CalcFlow.EngineerWorkbook]::AnlSetting
        $frame = ''
        if ($set.ContainsKey($frameKey)) { $frame = "$($set[$frameKey])".Trim() }
        $anlPath = ''
        if ($frame) {
            $fwb = $frame
            if (-not [IO.Path]::IsPathRooted($fwb)) { $fwb = Join-Path $dir $fwb }
            if (-not (Test-Path -LiteralPath $fwb -PathType Leaf)) { Stop-CfArgs "The frame workbook is not there: $fwb (Start tab, `"$frameKey`")." }
            $fname = [IO.Path]::GetFileName($fwb)
            $base = [CalcFlow.Flow]::FrameBase($fwb)
            $std = $base + '.std'
            $stdName = [IO.Path]::GetFileName($std)
            if ([CalcFlow.SharedFile]::IsLocked($fwb)) { Write-Host ("[note ] {0} is open in Excel: the model is read as it was last saved." -f $fname) -ForegroundColor Yellow }

            # ---- the STAAD model, written by the frame workbook's own runner when the workbook changed
            $why = [CalcFlow.Flow]::StdDue($fwb, $base)
            if ($why) {
                Write-CfAll ("the STAAD model: writing {0} from {1} ({2})" -f $stdName, $fname, $why) 'Cyan'
                $force = @()
                if ($OverwriteModel) { $force = @('-Force') }
                $code = Invoke-CfFrame -In $fwb -Out $base -Std @force
                if ($code -eq 3) {
                    # a .std that is there is written over only on a yes, every time (the runner wrote nothing)
                    $copy = $script:CfFrameResult -and $script:CfFrameResult.copy
                    $text = "This puts the workbook's model in the place of {0}, in the tool's own writing of it." -f $stdName
                    if ($copy) { $text += ' The model as it is now is kept beside it as a dated copy.' }
                    Write-Host "         $text"
                    $yes = Read-CfYes ("Write over {0}?" -f $stdName) $text ("Write {0} from {1}" -f $stdName, $fname) 'Keep the .std as it is: Run all stops here'
                    if ($yes) { $code = Invoke-CfFrame -In $fwb -Out $base -Std -Force }
                    elseif ($null -eq $yes) {
                        Write-CfAll ("waits for you: writing over {0} needs your yes, and there is no window here to ask in." -f $stdName) 'Yellow'
                        Write-Host '         Run all asks in its own window (CalcFlow.cmd); from a script, add -OverwriteModel.'
                        Write-CfStep 'STAAD model' 'WAITING' 'wait'
                        Close-Cf 'waiting' ("writing over {0} needs your yes" -f $stdName) @($text, 'There is no window here to ask in.') $null @('Run Run all from CalcFlow.cmd: it asks in its own window. From a script, add -OverwriteModel.')
                        exit 0
                    }
                    else {
                        Write-CfAll ("waits for you: {0} was not written over, at your word. It is not the workbook's model as it is saved now." -f $stdName) 'Yellow'
                        Write-Host ("         Run Run all again and answer yes, or take the change back out of {0}." -f $fname)
                        Write-CfStep 'STAAD model' 'WAITING' 'wait'
                        Close-Cf 'waiting' ("{0} was not written over, at your word" -f $stdName) @(("It is not the model as {0} holds it now, so nothing further was run." -f $fname)) $null @(("Run Run all again and answer yes, or take the change back out of {0}." -f $fname))
                        exit 0
                    }
                }
                if ($code -ne 0) {
                    Write-CfAll ("stopped: {0} was not written. The lines above name what the frame workbook has to change." -f $stdName) 'Red'
                    Write-Host '         Then run Run all again.'
                    Write-CfStep 'STAAD model' 'STOPPED' 'stop'
                    # what the frame workbook's runner refused, as it said it
                    $refused = @($script:CfFrameLines | Where-Object { $_ -match '^\[(refuse|error)\s*\]' } | ForEach-Object { ($_ -replace '^\[\w+\s*\]\s*', '') })
                    Close-Cf 'stopped' ("{0} was not written from {1}" -f $stdName, $fname) $refused $null @(("Change that in {0}, save it, then run Run all again." -f $fname))
                    exit 1
                }
                Write-CfStep 'STAAD model' ("written  {0} from {1}" -f $stdName, $fname) 'ok'
            }
            else {
                Write-CfAll ("the STAAD model: {0} and {1} are one model, nothing to write" -f $stdName, $fname)
                Write-CfStep 'STAAD model' 'up to date' 'same'
            }

            # ---- what it prints: a model whose results would not hold what is read is not run
            $missing = @([CalcFlow.Flow]::Missing([CalcFlow.Flow]::Prints($std), [CalcFlow.ProjectBook]::TakesReactions($wb)))
            if ($missing.Count -gt 0) {
                Write-CfAll ("stopped: the results of {0} would not hold what CalcFlow reads. STAAD was not run." -f $stdName) 'Red'
                foreach ($m in $missing) { Write-Host "[fix  ] $m" -ForegroundColor Red }
                Write-Host ("         Save {0}, then run Run all again." -f $fname)
                Write-CfStep 'STAAD analysis' 'STOPPED' 'stop'
                Close-Cf 'stopped' ("the results of {0} would not hold what CalcFlow reads, so STAAD was not run" -f $stdName) $null @($missing | ForEach-Object { @{ Where = $fname; What = "$_"; Fix = '' } }) @(("Save {0}, then run Run all again." -f $fname))
                exit 1
            }

            # ---- STAAD, when the results are missing or older than the model
            $why = [CalcFlow.Flow]::StaadDue($std)
            if ($why) {
                $choice = Get-CfStaadChoice $set
                # (not $engine: that is the -Engine option of this script, which takes three words only)
                $staadExe = [CalcFlow.Staad]::Find($choice.Program)
                if (-not $staadExe) {
                    Write-CfAll ("stopped: STAAD is to run on {0} ({1}), and its engine was not found." -f $stdName, $why) 'Red'
                    Show-CfNoEngine $choice.Program
                    Write-Host ("         Or run {0} in STAAD.Pro yourself; then run Run all again." -f $std)
                    Write-CfStep 'STAAD analysis' 'STOPPED' 'stop'
                    $where = "Tab Start (under Settings), '$([CalcFlow.EngineerWorkbook]::StaadProgramSetting)'"
                    $what = "STAAD is to run on $stdName ($why), and its engine ($([CalcFlow.Staad]::Engine)) was not found."
                    if ($choice.Program) { $what = "STAAD is to run on $stdName ($why), and its engine is not at '$($choice.Program)'." }
                    Close-Cf 'stopped' 'STAAD was not found' $null @(@{ Where = $where; What = $what; Fix = "Give the full path of $([CalcFlow.Staad]::Engine) there (it is in the STAAD\SProStaad folder of the installation). Or run $stdName in STAAD.Pro yourself." }) @(("Save {0}, then run Run all again." -f $wbName))
                    exit 1
                }
                Write-CfAll ("STAAD: analysing {0} ({1}): ""{2}"" STAAD ""{0}"" {3}" -f $stdName, $why, $staadExe, $choice.Options) 'Cyan'
                $rows = New-Object 'System.Collections.Generic.List[CalcFlow.ModelRow]'
                $row = New-Object CalcFlow.ModelRow
                $row.Std = $std; $row.StdName = $stdName
                $rows.Add($row)
                $r = ([CalcFlow.Staad]::Run($staadExe, $choice.Options, $rows, $StaadSeconds, $null))[0]
                $how = $r.Message
                if (-not $how.StartsWith('STAAD')) { $how = "STAAD $how" }
                if (-not $r.Ok) {
                    Write-CfAll ("stopped: {0} ({1:0} s)." -f $how, $r.Seconds) 'Red'
                    if ($row.Anl) { Write-Host ("         See {0}: its lines of stars with ERROR say what STAAD stopped on." -f $row.Anl) -ForegroundColor Red }
                    Write-Host ("         Fix the model in {0}, save, then run Run all again." -f $fname)
                    Write-CfStep 'STAAD analysis' 'STOPPED' 'stop'
                    $see = @()
                    if ($row.Anl) { $see = @(("See {0}: its lines of stars with ERROR say what STAAD stopped on." -f [IO.Path]::GetFileName($row.Anl))) }
                    Close-Cf 'stopped' $how $see $null @(("Fix the model in {0}, save, then run Run all again." -f $fname))
                    exit 1
                }
                Write-Host ("  {0} ({1:0} s)" -f $how, $r.Seconds) -ForegroundColor Green
                Write-CfStep 'STAAD analysis' ("done  {0:0} s" -f $r.Seconds) 'ok' @($how)
            }
            else {
                $v = [CalcFlow.Staad]::Verdict([CalcFlow.Flow]::AnlOf($std))
                if (-not $v.Ok) {
                    Write-CfAll ("stopped: the results of {0} did not end well: {1}." -f $stdName, $v.Text) 'Red'
                    Write-Host ("         See {0}: its lines of stars with ERROR say what STAAD stopped on." -f [CalcFlow.Flow]::AnlOf($std)) -ForegroundColor Red
                    Write-Host ("         Fix the model in {0}, save, then run Run all again." -f $fname)
                    Write-CfStep 'STAAD analysis' 'STOPPED' 'stop'
                    Close-Cf 'stopped' ("the results of {0} did not end well: {1}" -f $stdName, $v.Text) @(("See {0}: its lines of stars with ERROR say what STAAD stopped on." -f [IO.Path]::GetFileName([CalcFlow.Flow]::AnlOf($std)))) $null @(("Fix the model in {0}, save, then run Run all again." -f $fname))
                    exit 1
                }
                Write-CfAll ("STAAD: {0} has its results, not older than it ({1})" -f $stdName, $v.Text)
                Write-CfStep 'STAAD analysis' 'up to date' 'same'
            }
            $anlPath = [CalcFlow.Flow]::AnlOf($std)
        }
        else {
            if ($Anl) { $anlPath = Get-CfFull $Anl }
            elseif ($set.ContainsKey($anlKey) -and "$($set[$anlKey])".Trim()) {
                $anlPath = "$($set[$anlKey])".Trim()
                if (-not [IO.Path]::IsPathRooted($anlPath)) { $anlPath = Join-Path $dir $anlPath }
            }
            if (-not $anlPath) { Stop-CfArgs "Run all has no model to start from: on the Start tab give `"$frameKey`" (the frame workbook the model is kept in) or `"$anlKey`" (a STAAD .anl), save, and run it again." }
            if (-not (Test-Path -LiteralPath $anlPath -PathType Leaf)) { Stop-CfArgs "No such .anl: $anlPath (Start tab, `"$anlKey`")." }
            Write-CfAll ("the model: no frame workbook is named on the Start tab; starting from {0}" -f $anlPath)
            Write-CfStep 'Model' ("results from {0}" -f [IO.Path]::GetFileName($anlPath)) 'same'
        }

        # ---- the results read, when they are new
        $anlName = [IO.Path]::GetFileName($anlPath)
        $why = [CalcFlow.Flow]::ReadDue($dir, $anlPath)
        $readNow = [bool]$why
        if ($why) {
            Write-CfAll ("the results: reading {0} ({1})" -f $anlName, $why) 'Cyan'
            & $exe -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath post-process -Workbook $wb -Anl $anlPath -NoOpen
            if ($LASTEXITCODE -ne 0) {
                Write-CfAll ("stopped: {0} could not be read. The lines above say why; fix the model, then run Run all again." -f $anlName) 'Red'
                Write-CfStep 'Read results' 'STOPPED' 'stop'
                $o = Read-CfOutcome
                $why2 = @()
                if ($o -and $o.lines) { $why2 = @($o.lines) }
                Close-Cf 'stopped' ("{0} could not be read" -f $anlName) $why2 (Get-CfItems $o) @('Fix the model, run STAAD on it again, then run Run all again.')
                exit 1
            }
            $o = Read-CfOutcome
            $subs = @()
            if ($o -and $o.lines) { $subs = @($o.lines) }
            Write-CfStep 'Read results' ("read  {0}" -f $anlName) 'ok' $subs
        }
        else {
            Write-CfAll ("the results: {0} is the one read last, unchanged" -f $anlName)
            Write-CfStep 'Read results' 'up to date' 'same'
        }

        # ---- the workbook brought up to date, when the model or the templates differ from it
        $pkg = Get-CfCurrentPackage $dir
        $notes = Get-CfDrift $wb $pkg
        $left = [CalcFlow.Flow]::Left($dir)
        $fresh = @($notes | Where-Object { -not $left.Contains("$_".Trim()) })
        # (a refresh has Excel close the workbook: the run opens it again where it ends)
        $refreshed = $false
        $reopen = { if ($refreshed -and -not $NoOpen -and (Test-CfWindows) -and [Environment]::UserInteractive) { Invoke-Item -LiteralPath $wb } }
        # (the cells typed per beam end that are blank now: what is blank only after the refresh was listed by it)
        $blankWas = New-Object 'System.Collections.Generic.HashSet[string]'
        $toFill = @()
        # (the rows of the template tabs that name a connection and hold nothing else: the ones the refresh adds, for
        # a connection new on 1 Connections, are the engineer's to fill before anything is calculated on them)
        $emptyWas = New-Object 'System.Collections.Generic.HashSet[string]'
        $newRows = @()
        if ($fresh.Count -gt 0) {
            foreach ($b in [CalcFlow.ProjectBook]::BlankEndCells($wb)) { [void]$blankWas.Add($b) }
            foreach ($b in [CalcFlow.ProjectBook]::EmptyRows($wb)) { [void]$emptyWas.Add($b) }
            Write-CfAll ("the workbook: Refresh ({0} thing(s) changed since it was set up)" -f $notes.Count) 'Cyan'
            # (the reading of the results has just listed them)
            if (-not $readNow) { foreach ($n in $notes) { Write-Host "[note ] $n" -ForegroundColor Yellow } }
            & $exe -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath refresh -Workbook $wb -NoOpen
            $refreshCode = $LASTEXITCODE
            $o = Read-CfOutcome
            $subs = @()
            if ($o -and $o.lines) { $subs = @($o.lines) }
            if ($refreshCode -eq 3) {
                # the workbook is refreshed, and something typed is not in it: the engineer looks before anything is calculated
                Write-CfAll 'stopped: the refresh could not carry everything you had typed (the lines marked [lost ] above).' 'Red'
                Write-Host '         Look at them, and type again what still matters (the workbook as it was is kept in calcflow\backups).' -ForegroundColor Red
                Write-Host '         Then run Run all again: it carries on from here.' -ForegroundColor Red
                Write-CfStep 'Workbook' 'refreshed, NOT EVERYTHING CARRIED' 'stop' $subs
                Close-Cf 'stopped' ("the refresh could not carry everything you had typed in {0}" -f $wbName) $null (Get-CfItems $o) @('Look at each, and type again what still matters. The workbook as it was is kept in calcflow\backups.', 'Then run Run all again. It carries on from here.')
                if (-not $NoOpen -and (Test-CfWindows) -and [Environment]::UserInteractive) { Invoke-Item -LiteralPath $wb }
                exit 1
            }
            if ($refreshCode -ne 0) {
                Write-CfAll 'stopped: the workbook was not refreshed (the lines above say why). Then run Run all again.' 'Red'
                Write-CfStep 'Workbook' 'STOPPED' 'stop'
                $why2 = @()
                if ($o -and $o.lines) { $why2 = @($o.lines) }
                Close-Cf 'stopped' ("{0} was not refreshed" -f $wbName) $why2 (Get-CfItems $o) @('Then run Run all again.')
                exit 1
            }
            Write-CfStep 'Workbook' 'refreshed' 'ok' $subs
            $refreshed = $true
            $toFill = @([CalcFlow.ProjectBook]::BlankEndCells($wb) | Where-Object { -not $blankWas.Contains($_) })
            $newRows = @([CalcFlow.ProjectBook]::EmptyRows($wb) | Where-Object { -not $emptyWas.Contains($_) })
            $after = Get-CfDrift $wb $pkg
            [CalcFlow.Flow]::Leave($dir, [string[]]@($after))
            foreach ($n in $after) { Write-Host "[note ] the refresh did not settle: $n" -ForegroundColor Yellow }
        }
        else {
            if ($notes.Count -eq 0) { [CalcFlow.Flow]::Leave($dir, $null); Write-CfAll 'the workbook: it holds the model and the templates as they are'; Write-CfStep 'Workbook' 'up to date' 'same' }
            else {
                Write-CfAll ("the workbook: not refreshed again for {0} thing(s) the last refresh did not settle" -f $notes.Count)
                foreach ($n in $notes) { Write-Host "[note ] $n" -ForegroundColor Yellow }
                Write-CfStep 'Workbook' ("not refreshed again: {0} thing(s) the last refresh did not settle" -f $notes.Count) 'wait' @($notes | Select-Object -First 6)
            }
        }

        # ---- the engineer's part: a connection at the beam ends
        $ends = [CalcFlow.ProjectBook]::MarkedEnds($wb)
        if ($ends -eq 0) {
            Write-CfAll 'waits for you: no beam end has a connection yet.' 'Yellow'
            Write-Host ("         In {0}: name your connections on 1 Connections and fill in their rows on the template tabs," -f [IO.Path]::GetFileName($wb))
            Write-Host '         choose one at the beam ends on 2 Beam ends (Connection I, Connection J), and mark the load cases on 3 Load cases.'
            $tabsLine = [CalcFlow.ProjectBook]::TabsLine($wb)
            if ($tabsLine) {
                Write-Host ("         Its template tabs: {0}." -f $tabsLine)
                Write-Host '         A tab comes up at the next Run all once one of its connections is chosen at a beam end, or is new on 1 Connections and needs its row.'
            }
            Write-Host '         Save, then run Run all again: it carries on from here.'
            # (no summary is written here: it is written once, with the calcs. Where the members are meanwhile:)
            $members = [CalcFlow.MemberChecks]::Load($pkg.Folder).Any
            if ($members) { Write-Host ("         STAAD's member checks are in {0} meanwhile (tab Code Check); the summary lists them once the calcs have run." -f [CalcFlow.ModelData]::FileName) }
            Write-CfStep 'Your part' 'WAITING' 'wait'
            Write-CfStep 'Calcs' 'not started' 'off'
            $say = @()
            if ($tabsLine) { $say += 'A template''s tab comes up at the next Run all, once one of its connections is chosen at a beam end or is new on 1 Connections.' }
            if ($members) { $say += ("STAAD's member checks are in {0} meanwhile (tab Code Check)." -f [CalcFlow.ModelData]::FileName) }
            Close-Cf 'waiting' 'no beam end has a connection yet' $say $null @(
                ("Open {0}. On 1 Connections, name each connection and choose its template." -f $wbName),
                'On 2 Beam ends, choose a connection at each beam end that needs a calc (Connection I, Connection J).',
                'On 3 Load cases, mark the cases that count (Use = Y).',
                $again)
            if (-not $NoOpen -and (Test-CfWindows) -and [Environment]::UserInteractive) { Invoke-Item -LiteralPath $wb }
            exit 0
        }

        # ---- the engineer's part: what is typed per beam end, on the rows this run's refresh has just listed (once:
        # the next run goes on with what is there, and a cell left blank leaves the template's cell empty)
        if ($toFill.Count -gt 0 -or $newRows.Count -gt 0) {
            $rowTabs = @($newRows | Group-Object { ("$_" -split '\|')[0] })
            foreach ($g in $rowTabs) {
                $names = @($g.Group | ForEach-Object { ("$_" -split '\|')[1] })
                Write-CfAll ("waits for you: tab '{0}' now has a row for connection {1}, with nothing typed in it yet." -f $g.Name, ($names -join ', ')) 'Yellow'
            }
            $byTab = @($toFill | Group-Object { ("$_" -split '\|')[0] })
            foreach ($g in $byTab) {
                $n = @($g.Group | ForEach-Object { $p = "$_" -split '\|'; $p[1] + '|' + $p[2] } | Sort-Object -Unique).Count
                $cols = @($g.Group | ForEach-Object { ("$_" -split '\|')[3] } | Sort-Object -Unique)
                Write-CfAll ("waits for you: tab '{0}' now lists {1} beam end(s) with nothing typed yet in {2}." -f $g.Name, $n, ($cols -join ', ')) 'Yellow'
            }
            Write-Host ("         In {0}: fill in those rows (a cell left blank leaves the template's cell empty)." -f [IO.Path]::GetFileName($wb))
            Write-Host '         Save, then run Run all again: it carries on from here.'
            Write-CfStep 'Your part' 'WAITING' 'wait'
            Write-CfStep 'Calcs' 'not started' 'off'
            # each tab: the connections whose row was just written, then its columns and the beam ends whose cells are empty
            $what = @()
            foreach ($g in $rowTabs) {
                $names = @($g.Group | ForEach-Object { ("$_" -split '\|')[1] })
                $what += @{ Where = ("Tab {0}" -f $g.Name); What = ("A row was written for connection {0}: nothing is typed in it yet." -f ($names -join ', ')); Fix = 'Fill in its values. A cell left blank keeps the template''s own value.' }
            }
            foreach ($g in $byTab) {
                $cols = @($g.Group | ForEach-Object { ("$_" -split '\|')[3] } | Sort-Object -Unique)
                $rows = @($g.Group | ForEach-Object { $p = "$_" -split '\|'; 'beam {0}, end {1}' -f $p[1], $p[2] } | Select-Object -Unique)
                $list = ($rows | Select-Object -First 8) -join '; '
                if ($rows.Count -gt 8) { $list += ("; and {0} more" -f ($rows.Count - 8)) }
                $what += @{ Where = ("Tab {0}, column {1}" -f $g.Name, ($cols -join ', ')); What = ("Nothing is typed yet for: {0}." -f $list); Fix = '' }
            }
            # and what Check would stop on next, so that it is all put right in one go
            $also = @(Get-CfOpenProblems $wb $pkg)
            $say = @()
            if ($also.Count -gt 0) { $say = @(("Check would also stop on {0} thing(s), listed after the rows to fill." -f $also.Count)) }
            $head = 'the rows just listed have nothing typed yet'
            if ($newRows.Count -eq 0) { $head = 'the beam ends just listed have nothing typed yet' }
            Close-Cf 'waiting' $head $say ($what + $also) @(
                ("Open {0} and fill in those cells. Leave one blank only if the template's cell should stay as it is." -f $wbName),
                $again)
            if (-not $NoOpen -and (Test-CfWindows) -and [Environment]::UserInteractive) { Invoke-Item -LiteralPath $wb }
            exit 0
        }

        # ---- check, the calcs, the models' STAAD when it is Automatic, the summary
        Write-CfAll ("the calcs: Check, then Run calcs ({0} beam end(s) have a connection)" -f $ends) 'Cyan'
        $pass = @()
        if ($PSBoundParameters.ContainsKey('RunStaad')) { $pass += @('-RunStaad', $RunStaad) }
        if ($StaadProgram) { $pass += @('-StaadProgram', $StaadProgram) }
        if ($StaadOptions) { $pass += @('-StaadOptions', $StaadOptions) }
        if ($PSBoundParameters.ContainsKey('StaadSeconds')) { $pass += @('-StaadSeconds', "$StaadSeconds") }
        if ($PSBoundParameters.ContainsKey('WriteModels')) { $pass += @('-WriteModels', $WriteModels) }
        if ($PSBoundParameters.ContainsKey('ModelSeconds')) { $pass += @('-ModelSeconds', "$ModelSeconds") }
        if ($ModelWriter) { $pass += @('-ModelWriter', $ModelWriter) }
        & $exe -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath calcs -Workbook $wb -Engine $Engine @pass
        $code = $LASTEXITCODE
        # the models that still wait (a template that makes a STAAD model): writing one is the engineer's, with the
        # template's macro, so a run that leaves some waiting is not said to be done
        $waiting = 0
        if ($code -eq 0) {
            try {
                $work = Join-Path $dir 'calcflow'
                $planSet = [CalcFlow.PlanSet]::Load((Join-Path $work 'plan'))
                $waiting = @([CalcFlow.Models]::Build($planSet, [CalcFlow.Library]::Load($planSet.Source('library')), $work, $planSet.DefaultRev, $false) | Where-Object { $_.Waiting }).Count
            }
            catch { $waiting = 0 }
        }
        $o = Read-CfOutcome
        if ($code -ne 0) {
            Write-CfAll 'stopped: the lines above say what to fix. Then run Run all again.' 'Red'
            $head = 'the calcs did not all run'
            $lines2 = @(); $do2 = @('Then save and run Run all again.')
            if ($o) { if ($o.head) { $head = [string]$o.head }; if ($o.lines) { $lines2 = @($o.lines) }; if ($o.do) { $do2 = @($o.do) } }
            # (a run that did what it could, with calcs that could not start, is not said to have stopped)
            $kind2 = 'stopped'
            if ($o -and "$($o.kind)" -eq 'part') { $kind2 = 'part'; $do2 = @($do2 | ForEach-Object { "$_" -replace 'run it again', 'run Run all again' }) }
            Close-Cf $kind2 $head $lines2 (Get-CfItems $o) $do2
            if ($kind2 -eq 'part' -and $o.summary -and [int]$o.ran -gt 0 -and -not $NoOpen -and (Test-CfWindows) -and [Environment]::UserInteractive -and (Test-Path -LiteralPath "$($o.summary)")) {
                Invoke-Item -LiteralPath "$($o.summary)"
            }
        }
        elseif ($waiting -gt 0) {
            Write-CfAll ("waits for you: {0} STAAD model(s) are not written or not analysed yet (the 'models' lines above say what each needs)." -f $waiting) 'Yellow'
            $k = [CalcFlow.EngineerWorkbook]::WriteModelsSetting
            if ($WriteModels -eq 'Automatic' -or ($set.ContainsKey($k) -and "$($set[$k])".Trim() -like 'auto*')) {
                Write-Host '         A model the tool could not write has its reason and its log above: open its filled-in calc, run the template''s macro and save the .std where its line says.'
            }
            else {
                Write-Host '         Run all does not write a plate model: open its filled-in calc, run the template''s macro and save the .std where its line says'
                Write-Host '         (or set Write models = Automatic on the Start tab, and the run does it).'
            }
            Write-Host '         Then run Run all again: with Run STAAD = Automatic on the Start tab it analyses them and reads their stresses.'
            $lines2 = @()
            if ($o -and $o.lines) { $lines2 = @($o.lines) }
            Close-Cf 'waiting' ("{0} STAAD model(s) are not written or not analysed yet" -f $waiting) $lines2 $null @(
                'For a model that is not written: open its filled-in calc (the Models tab says which), run the template''s macro and save the .std where the tab says. Or set Write models = Automatic on the Start tab.',
                'Then run Run all again. With Run STAAD = Automatic on the Start tab it analyses them and reads their stresses.')
        }
        else {
            Write-CfAll 'done: every step that was due is done. The summary is in calcflow\reports.' 'Green'
            $head = 'every step that was due is done'
            $lines2 = @(); $c2 = ''
            if ($o) { if ($o.head) { $head = [string]$o.head }; if ($o.lines) { $lines2 = @($o.lines) }; if ($o.color) { $c2 = [string]$o.color } }
            Close-Cf 'done' $head $lines2 $null $null $c2
            # the results opened, when this run calculated something (not when everything was up to date)
            if ($o -and $o.summary -and [int]$o.ran -gt 0 -and -not $NoOpen -and (Test-CfWindows) -and [Environment]::UserInteractive -and (Test-Path -LiteralPath "$($o.summary)")) {
                Invoke-Item -LiteralPath "$($o.summary)"
            }
        }
        & $reopen
        exit $code
    }
    'master' {
        Need 'Out' $Out
        if (-not $From) { Need 'Templates' $Templates }
        $folder = [IO.Path]::GetFullPath((Get-CfFull $Out)).TrimEnd('\', '/')
        Assert-CfOutsideRepo $folder
        $script = Join-Path $PSScriptRoot 'CalcFlow.ps1'
        $wb = Join-Path $folder ([CalcFlow.EngineerWorkbook]::FileName)
        # -From: a project's workbook to make the master from; its templates folder and input fill, where none is given
        $source = ''
        if ($From) {
            $source = [IO.Path]::GetFullPath((Get-CfFull $From))
            if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { Stop-CfArgs "No such workbook: $source (-From takes a project's CalcFlow.xlsx)." }
            if ($source -eq $wb) { Stop-CfArgs "-From is the master itself: give a project's CalcFlow.xlsx." }
            if (Test-Path -LiteralPath $wb) { Stop-CfArgs "$wb exists: the master is yours once written and is never written over. To make it again from a project's workbook, move it away first." }
            $was = [CalcFlow.EngineerWorkbook]::Settings($source)
            $k = [CalcFlow.EngineerWorkbook]::TemplatesSetting
            if (-not $Templates -and $was.ContainsKey($k) -and "$($was[$k])".Trim()) { $Templates = @("$($was[$k])".Trim()) }
            $k = [CalcFlow.EngineerWorkbook]::FillSetting
            if (-not $InputFill -and $was.ContainsKey($k) -and "$($was[$k])".Trim()) { $InputFill = @("$($was[$k])".Trim()) }
        }
        $tdir = ''
        if ($Templates) { $tdir = Get-CfFull $Templates[0] }
        $there = $tdir -and (Test-Path -LiteralPath $tdir -PathType Container)
        if (-not $there -and -not $From) { Stop-CfArgs "The templates folder is not there: $tdir" }
        Assert-CfWritable $folder
        if (Test-Path -LiteralPath $wb) {
            Write-Host ("kept     {0}: the master is yours once written. Its Refresh brings it up to date with the templates folder." -f $wb)
            foreach ($f in [CalcFlow.EngineerWorkbook]::WriteLaunchers($folder, $script)) { Write-Host "written  $f" -ForegroundColor Green }
        }
        elseif ($From) {
            Write-Host "from     $source (as it was last saved; it is not changed)"
            $h = $null
            if ($there) { $h = Read-CfTemplates }
            else { Write-Host ("[note ] the templates folder is not there ({0}): the template tabs are taken as the project has them" -f $tdir) -ForegroundColor Yellow }
            $notes = New-Object 'System.Collections.Generic.List[string]'
            $files = [CalcFlow.EngineerWorkbook]::MasterFrom($source, $folder, $script, $h, $tdir, $notes)
            foreach ($n in $notes) { Write-Host "[note ] $n" -ForegroundColor Yellow }
            $line = [CalcFlow.ProjectBook]::SheetsLine($wb); if ($line) { Write-Host "sheets   $line" }
            foreach ($f in $files) { Write-Host "written  $f" -ForegroundColor Green }
            Write-Host '         The master holds what was set up in the project (templates, results, connections and their inputs, settings), without its model.'
        }
        else {
            $h = Read-CfTemplates
            $files = [CalcFlow.EngineerWorkbook]::WriteNew($folder, $script, $null, $h, $tdir)
            $line = [CalcFlow.ProjectBook]::SheetsLine($wb); if ($line) { Write-Host "sheets   $line" }
            foreach ($f in $files) { Write-Host "written  $f" -ForegroundColor Green }
        }
        $setup = [CalcFlow.EngineerWorkbook]::WriteSetup($folder, $script, $wb, $tdir)
        Write-Host "written  $setup" -ForegroundColor Green
        Write-Host ''
        if ($From) {
            Write-Host 'next     1. Open the master and look over what it carried from the project: the Setup Templates and Setup Results tabs, the'
            Write-Host '            connections on 1 Connections and their rows on the template tabs, the settings on Start. It has'
            Write-Host '            no model: 2 Beam ends, 3 Load cases and the beam-end tabs are filled in each project.'
        }
        else {
            Write-Host 'next     1. Open the master and set up what every project shares: the Setup Templates and Setup Results tabs, the connection'
            Write-Host '            connections on 1 Connections and their rows on the template tabs, the settings on Start. It has no model:'
            Write-Host '            2 Beam ends, 3 Load cases and the beam-end tabs are filled in each project.'
        }
        Write-Host ("         2. For a project: copy {0} into the project's folder and double-click it there." -f [CalcFlow.EngineerWorkbook]::SetupLauncher)
        Write-Host '            A project takes the master as it is saved then; later changes to the master do not reach it.'
        exit 0
    }
    'setup' {
        Need 'Out' $Out
        $folder = [IO.Path]::GetFullPath((Get-CfFull $Out)).TrimEnd('\', '/')
        Assert-CfOutsideRepo $folder
        $script = Join-Path $PSScriptRoot 'CalcFlow.ps1'
        $name = [CalcFlow.EngineerWorkbook]::FileName
        $wb = Join-Path $folder $name
        $frameKey = [CalcFlow.EngineerWorkbook]::FrameSetting
        $masterPath = ''
        if ($Master) {
            $masterPath = [IO.Path]::GetFullPath((Get-CfFull $Master))
            if ([IO.Path]::GetDirectoryName($masterPath).TrimEnd('\', '/') -eq $folder) {
                Stop-CfArgs ("This is the master's own folder: copy {0} into a project's folder and run it there." -f [CalcFlow.EngineerWorkbook]::SetupLauncher)
            }
            if (-not (Test-Path -LiteralPath $wb) -and -not (Test-Path -LiteralPath $masterPath -PathType Leaf)) {
                Stop-CfArgs ("The master workbook is not there: $masterPath. Make it again (CalcFlow.ps1 master -Out <its folder> -Templates <folder>), or set this folder up without one: CalcFlow.ps1 setup -Out <this folder> -Templates <folder>.")
            }
        }
        elseif (-not $Templates -and -not (Test-Path -LiteralPath $wb)) { Stop-CfArgs 'setup needs -Master <the master CalcFlow.xlsx> or -Templates <the templates folder>.' }
        Assert-CfWritable $folder
        if (-not (Test-Path -LiteralPath $folder -PathType Container)) { New-Item -ItemType Directory -Force -Path $folder | Out-Null }
        Start-CfRun $folder 'Setup' -LogLater
        Write-Host ''
        Write-Host "folder   $folder"
        $setupAgain = 'Then run Setup again.'

        # ---- 1. the frame workbook: the one that is here, else written from the STAAD model that is here
        $named = ''
        if (Test-Path -LiteralPath $wb) {
            $set = [CalcFlow.EngineerWorkbook]::Settings($wb)
            if ($set.ContainsKey($frameKey)) { $named = "$($set[$frameKey])".Trim() }
        }
        $frames = @([CalcFlow.Flow]::FrameWorkbooks($folder))
        $frameName = ''
        if ($named) {
            $frameName = $named
            Write-Host ("frame    {0}: named on {1}'s Start tab" -f $named, $name)
            Write-CfStep 'Frame workbook' ("{0}, named on {1}'s Start tab" -f $named, $name) 'same'
        }
        elseif ($frames.Count -gt 1) {
            Write-Host ("stopped  {0} frame workbooks are in this folder: {1}." -f $frames.Count, ((@($frames | ForEach-Object { [IO.Path]::GetFileName($_) })) -join ', ')) -ForegroundColor Red
            Write-Host '         Setup cannot tell which one the project is. Keep one here (move the others), then run Setup again.' -ForegroundColor Red
            Write-CfStep 'Frame workbook' 'STOPPED' 'stop'
            Close-Cf 'stopped' ("{0} frame workbooks are in this folder" -f $frames.Count) @(((@($frames | ForEach-Object { [IO.Path]::GetFileName($_) })) -join ', '), 'Setup cannot tell which one the project is.') $null @('Keep one here and move the others.', $setupAgain)
            exit 1
        }
        elseif ($frames.Count -eq 1) {
            $frameName = [IO.Path]::GetFileName($frames[0])
            Write-Host ("frame    {0}: the frame workbook of this folder, left as it is" -f $frameName)
            Write-CfStep 'Frame workbook' ("{0}, left as it is" -f $frameName) 'same'
        }
        else {
            # no frame workbook yet: it is written from the project's STAAD model, and the model stays as it is
            $stds = @([CalcFlow.Flow]::StdModels($folder))
            if ($stds.Count -eq 0) {
                Write-Host 'stopped  no STAAD model (.std) and no frame workbook is in this folder.' -ForegroundColor Red
                Write-Host '         Setup starts from the project''s STAAD model: put its .std here (or its frame workbook), then run Setup again.' -ForegroundColor Red
                Write-CfStep 'Frame workbook' 'STOPPED' 'stop'
                Close-Cf 'stopped' 'no STAAD model (.std) and no frame workbook is in this folder' @('Setup starts from the project''s STAAD model.') $null @('Put the project''s .std in this folder (or its frame workbook).', $setupAgain)
                exit 1
            }
            if ($stds.Count -gt 1) {
                Write-Host ("stopped  {0} STAAD models are in this folder: {1}." -f $stds.Count, ((@($stds | ForEach-Object { [IO.Path]::GetFileName($_) })) -join ', ')) -ForegroundColor Red
                Write-Host '         Setup cannot tell which one the project is. Keep one here (move the others), then run Setup again.' -ForegroundColor Red
                Write-CfStep 'Frame workbook' 'STOPPED' 'stop'
                Close-Cf 'stopped' ("{0} STAAD models are in this folder" -f $stds.Count) @(((@($stds | ForEach-Object { [IO.Path]::GetFileName($_) })) -join ', '), 'Setup cannot tell which one the project is.') $null @('Keep one here and move the others.', $setupAgain)
                exit 1
            }
            $stdName = [IO.Path]::GetFileName($stds[0])
            Write-Host ("frame    none is here: writing it from the STAAD model {0}, which is left as it is" -f $stdName)
            # under the model's own name: <name>.std gives <name>.xlsx, whose .std is the model itself
            $ownBase = Join-Path $folder ([IO.Path]::GetFileNameWithoutExtension($stds[0]))
            if (Test-Path -LiteralPath $ownBase -PathType Container) {
                Write-Host ("stopped  a folder named {0} is here, where the frame workbook's files would be named. Rename one of the two, then run Setup again." -f [IO.Path]::GetFileName($ownBase)) -ForegroundColor Red
                Write-CfStep 'Frame workbook' 'STOPPED' 'stop'
                Close-Cf 'stopped' ("a folder named {0} is here, where the frame workbook's files would be named" -f [IO.Path]::GetFileName($ownBase)) $null $null @('Rename the folder or the model.', $setupAgain)
                exit 1
            }
            if ((Invoke-CfFrame -In $stds[0] -Xlsx -Out $ownBase -MenuLauncher ([CalcFlow.EngineerWorkbook]::MenuLauncher)) -ne 0) {
                Write-Host ("stopped  the frame workbook was not written from {0}: the lines above say what in the model it cannot take." -f $stdName) -ForegroundColor Red
                Write-CfStep 'Frame workbook' 'STOPPED' 'stop'
                $refused = @($script:CfFrameLines | Where-Object { $_ -match '^\[(refuse|error)\s*\]' } | ForEach-Object { ($_ -replace '^\[\w+\s*\]\s*', '') })
                Close-Cf 'stopped' ("the frame workbook was not written from {0}" -f $stdName) (@('The model holds something the frame workbook cannot take exactly:') + $refused) $null @(("Change that in {0} (in STAAD.Pro), or tell the tool's maintainer what it stopped on." -f $stdName), $setupAgain)
                exit 1
            }
            $made = @([CalcFlow.Flow]::FrameWorkbooks($folder))
            if ($made.Count -ne 1) {
                Write-Host ("stopped  the frame workbook written from {0} was not found in this folder." -f $stdName) -ForegroundColor Red
                Write-CfStep 'Frame workbook' 'STOPPED' 'stop'
                Close-Cf 'stopped' ("the frame workbook written from {0} was not found in this folder" -f $stdName) $null $null $null
                exit 1
            }
            $frameName = [IO.Path]::GetFileName($made[0])
            Write-CfStep 'Frame workbook' ("written  {0} from {1}" -f $frameName, $stdName) 'ok' @(("{0} is the model from here on. {1} is left as it is until the workbook changes; Run all then asks before it writes it." -f $frameName, $stdName))
            Write-Host ("frame    {0}: the model from here on. {1} is left as it is until the workbook changes." -f $frameName, $stdName)
            Write-Host ("         Run all then asks before it writes {0} from the workbook, every time, and keeps a dated copy of a model the tool did not write." -f $stdName)
        }
        Open-CfLog       # (the folder has its frame workbook: from here on Setup writes in it)
        # (a frame workbook needs no launcher of its own here: CalcFlow.cmd writes its STAAD model and shows it in 3D.
        # One brought into the folder keeps the launchers it came with, and its Start sheet's links as they are.)
        $framePath = $frameName
        if ($framePath -and -not [IO.Path]::IsPathRooted($framePath)) { $framePath = Join-Path $folder $framePath }
        if ($framePath -and -not (Test-Path -LiteralPath $framePath -PathType Leaf)) { Write-Host ("[note ] {0} is not there: Run all will say so. Put the frame workbook here, or correct the setting." -f $framePath) -ForegroundColor Yellow }

        # ---- 2. CalcFlow.xlsx: written from the master, never over one that is here
        if (Test-Path -LiteralPath $wb) {
            Write-Host ("kept     {0}: it is yours once written, and is never written over" -f $wb)
            Write-CfStep $name 'kept: it is yours once written, and is never written over' 'same'
            if (-not $named -and $frameName) { Write-Host ("[note ] its `"{0}`" setting (Start tab) is blank: type {1} there, and Run all starts from it." -f $frameKey, $frameName) -ForegroundColor Yellow }
        }
        elseif ($masterPath) {
            $copyNotes = New-Object 'System.Collections.Generic.List[string]'
            try { [void][CalcFlow.EngineerWorkbook]::CopyFromMaster($masterPath, $folder, $frameName, $copyNotes) }
            catch {
                $why = $_.Exception.Message
                if ($_.Exception.InnerException) { $why = $_.Exception.InnerException.Message }
                Write-Host "stopped  $why" -ForegroundColor Red
                Write-CfStep $name 'STOPPED' 'stop'
                Close-Cf 'stopped' ("{0} was not written from the master" -f $name) @($why) $null @($setupAgain)
                exit 1
            }
            foreach ($n in $copyNotes) { Write-Host "[note ] $n" -ForegroundColor Yellow }
            Write-Host ("written  {0}: from the master as it is saved now ({1}), with `"{2}`" = {3}" -f $wb, $masterPath, $frameKey, $frameName) -ForegroundColor Green
            Show-CfTabs $wb
            Write-CfStep $name 'written from the master, as it is saved now' 'ok' (@(("master: {0}" -f $masterPath)) + @($copyNotes | Select-Object -First 6))
        }
        else {
            $tdir = Get-CfFull $Templates[0]
            $h = Read-CfTemplates
            [void][CalcFlow.EngineerWorkbook]::WriteNew($folder, $script, $null, $h, $tdir, $frameName)
            Write-Host ("written  {0}: made from the templates folder (no master was given), with `"{1}`" = {2}" -f $wb, $frameKey, $frameName) -ForegroundColor Green
            Write-CfStep $name 'written from the templates folder (no master was given)' 'ok'
        }

        # ---- 3. the launchers
        foreach ($f in [CalcFlow.EngineerWorkbook]::WriteLaunchers($folder, $script)) { Write-Host "written  $f" -ForegroundColor Green }
        Write-CfStep 'Launcher' ("written  {0}" -f [CalcFlow.EngineerWorkbook]::MenuLauncher) 'ok'
        # ---- 4. what to do next
        Write-Host ''
        Write-Host ("next     1. Open {0} and finish the model there." -f $frameName)
        Write-Host ("         2. Double-click {0} and press Enter for Run all (or click the link on {1}'s Start tab): it writes the STAAD model," -f [CalcFlow.EngineerWorkbook]::MenuLauncher, $name)
        Write-Host '            runs STAAD, reads the results, brings the workbook up to date, and stops for you to choose a connection at the beam ends.'
        Write-Host '         3. Choose them on 2 Beam ends, mark the load cases, and run Run all again: it carries on to the calcs.'
        Close-Cf 'done' 'the project is set up' $null $null @(
            ("Open {0} and finish the model there." -f $frameName),
            ("Double-click {0} and press Enter for Run all. It writes the STAAD model, runs STAAD, reads the results, and stops for you to choose a connection at the beam ends." -f [CalcFlow.EngineerWorkbook]::MenuLauncher),
            'Choose them on 2 Beam ends, mark the load cases on 3 Load cases, and run Run all again. It carries on to the calcs.')
        exit 0
    }
    'new' {
        Need 'Out' $Out
        $folder = Get-CfFull $Out
        Assert-CfOutsideRepo $folder
        $wb = Join-Path $folder ([CalcFlow.EngineerWorkbook]::FileName)
        if (Test-Path -LiteralPath $wb) { Stop-CfArgs "$wb exists: the workbook is yours once written and is never overwritten." }
        Assert-CfWritable $folder
        $pkg = $null; $h = $null; $tdir = ''
        if ($Anl) { $pkg = Read-CfAnl (Get-CfFull $Anl) $folder }
        if ($Templates) {
            $tdir = Get-CfFull $Templates[0]
            $h = Read-CfTemplates
        }
        $files = [CalcFlow.EngineerWorkbook]::WriteNew($folder, (Join-Path $PSScriptRoot 'CalcFlow.ps1'), $pkg, $h, $tdir)
        if ($h) { $line = [CalcFlow.ProjectBook]::SheetsLine($wb); if ($line) { Write-Host "sheets   $line" } }
        Show-CfTabs $wb
        foreach ($f in $files) { Write-Host "written  $f" -ForegroundColor Green }
        if ($pkg) {
            $md = [CalcFlow.ModelData]::Write($pkg, $folder)
            Write-Host ("written  {0}" -f $md.Path) -ForegroundColor Green
        }
        else { Write-Host 'No -Anl given: 2 Beam ends is empty. Post-process an .anl, then copy the beams from Model_Data.xlsx (tab Members).' -ForegroundColor Yellow }
        if (-not $h) { Write-Host 'No -Templates given: there are no schedule tabs yet.' -ForegroundColor Yellow }
        Write-Host 'Open the workbook: its Start tab has the steps.'
        exit 0
    }
    'check' {
        Need 'Workbook' $Workbook
        $wb = Get-CfFull $Workbook
        if (-not (Test-Path -LiteralPath $wb)) { Stop-CfArgs "No such workbook: $wb" }
        Assert-CfOutsideRepo (Split-Path -Parent $wb)
        Start-CfRun (Split-Path -Parent $wb) 'Check'
        if (Invoke-CfCheck $wb) { exit 0 }
        exit 1
    }
    'calcs' {
        Need 'Workbook' $Workbook
        $wb = Get-CfFull $Workbook
        if (-not (Test-Path -LiteralPath $wb)) { Stop-CfArgs "No such workbook: $wb" }
        if (-not (Invoke-CfCheck $wb)) { exit 1 }
        $work = Join-Path (Split-Path -Parent $wb) 'calcflow'
        # the run does not read the workbook: what the Start tab says of STAAD and of the models goes with it, as the
        # switches it reads (a switch given on the command line comes first)
        $set = [CalcFlow.EngineerWorkbook]::Settings($wb)
        $k = [CalcFlow.EngineerWorkbook]::RunStaadSetting
        if ($RunStaad -ne 'Automatic' -and $set.ContainsKey($k) -and "$($set[$k])".Trim() -like 'auto*') { $script:RunStaad = 'Automatic' }
        $k = [CalcFlow.EngineerWorkbook]::StaadProgramSetting
        if (-not $StaadProgram -and $set.ContainsKey($k) -and "$($set[$k])".Trim()) { $script:StaadProgram = "$($set[$k])".Trim() }
        $k = [CalcFlow.EngineerWorkbook]::StaadOptionsSetting
        if (-not $StaadOptions -and $set.ContainsKey($k) -and "$($set[$k])".Trim()) { $script:StaadOptions = "$($set[$k])".Trim() }
        $k = [CalcFlow.EngineerWorkbook]::WriteModelsSetting
        if ($WriteModels -ne 'Automatic' -and $set.ContainsKey($k) -and "$($set[$k])".Trim() -like 'auto*') { $script:WriteModels = 'Automatic' }
        $script:Plan = Join-Path $work 'plan'
        $script:Work = $work
        Invoke-CfRunVerb
    }
    'staad' {
        Need 'Workbook' $Workbook
        $wb = Get-CfFull $Workbook
        if (-not (Test-Path -LiteralPath $wb)) { Stop-CfArgs "No such workbook: $wb" }
        $Work = Join-Path (Split-Path -Parent $wb) 'calcflow'
        $Plan = Join-Path $Work 'plan'
        if (-not (Test-Path -LiteralPath (Join-Path $Plan 'calcs.csv'))) { Stop-CfArgs "Nothing has been run yet for $wb. Run all first: a model is written from a calc's filled-in copy." }
        $P = Open-CfPlan
        foreach ($w in [CalcFlow.PlanManifest]::Stale($P.Dir)) { Write-Host "[stale] $w (the models are those of the last run of the calcs)" -ForegroundColor Yellow }
        $start = [CalcFlow.EngineerWorkbook]::Settings($wb)
        $k = [CalcFlow.EngineerWorkbook]::WriteModelsSetting
        if ($start.ContainsKey($k) -and "$($start[$k])".Trim() -like 'auto*') { $WriteModels = 'Automatic' }
        $bad = Invoke-CfStaad $P $start
        [void](Write-CfSummary $P)
        if ($bad -gt 0) { exit 1 }
        exit 0
    }
    'refresh' {
        Need 'Workbook' $Workbook
        $wb = Get-CfFull $Workbook
        if (-not (Test-Path -LiteralPath $wb)) { Stop-CfArgs "No such workbook: $wb" }
        $dir = Split-Path -Parent $wb
        Assert-CfOutsideRepo $dir
        Start-CfRun $dir 'Refresh'
        $wbName = [IO.Path]::GetFileName($wb)
        # the workbook is rewritten, so Excel must have closed it: wait for that (the step is started from inside it)
        if ([CalcFlow.SharedFile]::IsLocked($wb)) {
            if ($NoWait) { Stop-CfArgs "$([IO.Path]::GetFileName($wb)) is open in Excel: save and close it, then refresh." }
            # (said on the screen whatever is shown of the working lines: it is the engineer who has to act)
            Write-CfShow ''
            Write-CfShow ("{0} is open in Excel." -f [IO.Path]::GetFileName($wb)) 'Yellow'
            Write-CfShow 'SAVE it and CLOSE it now: the refresh starts when it is closed, and opens it again when it is done.' 'Yellow'
            $waited = 0
            while ([CalcFlow.SharedFile]::IsLocked($wb)) {
                Start-Sleep -Seconds 1
                $waited++
                if ($waited -ge 900) { Stop-CfArgs 'The workbook was still open after 15 minutes: nothing was changed. Close it and run Refresh again.' }
            }
            Start-Sleep -Seconds 1
        }
        $tdir = Get-CfTemplatesDir $wb
        $h = $null
        if ($tdir) {
            if (-not (Test-Path -LiteralPath $tdir -PathType Container)) { Stop-CfArgs "The templates folder is not there: $tdir (Start tab, `"Templates folder`")." }
            $tfiles = Get-CfTemplateFiles @($tdir)
            if ($tfiles.Count -gt 0) {
                $fills = $InputFill
                if (-not $fills) {
                    $set = [CalcFlow.EngineerWorkbook]::Settings($wb)
                    if ($set.ContainsKey([CalcFlow.EngineerWorkbook]::FillSetting)) { $fills = @($set[[CalcFlow.EngineerWorkbook]::FillSetting]) }
                }
                Set-CfInputFills $fills
                $h = [CalcFlow.Harvest]::Run([string[]]$tfiles, $tdir)
                foreach ($k in $h.Skipped) { Write-Host ("[skip ] {0}: {1}" -f $k[0], $k[1]) -ForegroundColor Yellow }
                foreach ($p in $h.Problems) { Write-Host "[error] $p" -ForegroundColor Red }
                Write-Host ("learned  {0} template workbook(s): {1} inputs, {2} results" -f $h.Templates.Count, $h.Inputs.Count, $h.Outputs.Count)
                if ($h.FromKept -gt 0) { Write-Host ("         {0} opened and read, {1} unchanged since they were last read" -f $h.Opened, $h.FromKept) }
                Show-CfColoured $h
            }
        }
        else { Write-Host 'No templates folder is given (Start tab): the template tabs stay as they are.' -ForegroundColor Yellow }
        $pkg = $null
        if (Test-Path -LiteralPath (Join-Path (Join-Path $dir 'calcflow') 'current-package.txt')) { $pkg = Get-CfCurrentPackage $dir }
        else { Write-Host 'No model has been read yet (Run all reads it): 2 Beam ends and 3 Load cases stay as they are.' -ForegroundColor Yellow }
        # -Master: the set-up is taken from the master again (how each template is set up, and the connections this
        # project does not have); what the project has of its own stays
        if ($Master) {
            $masterPath = [IO.Path]::GetFullPath((Get-CfFull $Master))
            if (-not (Test-Path -LiteralPath $masterPath -PathType Leaf)) { Stop-CfArgs "No such master workbook: $masterPath (Start tab, `"Master workbook`")." }
            Write-Host ("master   {0}: its set-up is taken again, and the connections this project does not have" -f $masterPath)
            try { $res = [CalcFlow.EngineerWorkbook]::TakeSetup($wb, $masterPath, (Join-Path $PSScriptRoot 'CalcFlow.ps1'), $pkg, $h, $tdir) }
            catch { $m = $_.Exception.Message; if ($_.Exception.InnerException) { $m = $_.Exception.InnerException.Message }; Stop-CfArgs $m }
        }
        else { $res = [CalcFlow.EngineerWorkbook]::Refresh($wb, (Join-Path $PSScriptRoot 'CalcFlow.ps1'), $pkg, $h, $tdir) }
        $said = @($res.Said); $lost = @($res.Lost)
        foreach ($n in $said) { Write-Host "[note ] $n" -ForegroundColor Yellow }
        foreach ($n in $lost) { Write-Host "[lost ] $n" -ForegroundColor Red }
        # the templates that could not be read are said with the notes: the workbook was written without them
        $unread = @()
        if ($h) { $unread = @($h.Problems | ForEach-Object { "could not be read: $_" }) + @($h.Skipped | ForEach-Object { "passed over: {0} ({1})" -f $_[0], $_[1] }) }
        Write-Host ("kept     {0} (the workbook as it was)" -f $res.Backup)
        if ($res.Cleared -gt 0) { Write-Host ("         {0} of the older copies cleared away: the newest {1} are kept" -f $res.Cleared, [CalcFlow.EngineerWorkbook]::KeptBackups) }
        $line = [CalcFlow.ProjectBook]::SheetsLine($res.Workbook)
        if ($line) { Write-Host "sheets   $line" }
        Show-CfTabs $res.Workbook
        # what the refresh says of its own work: the notes counted are its own, the lines marked [note ] just above
        $counted = ''
        if ($said.Count -gt 0) { $counted = ' ({0} note(s) above)' -f $said.Count }
        if ($lost.Count -eq 0) { Write-Host ("written  {0}: everything you had filled in is carried over{1}" -f $res.Workbook, $counted) -ForegroundColor Green }
        else {
            Write-Host ("written  {0}: {1} thing(s) you had typed are NOT in it: the line(s) marked [lost ] above say which{2}." -f $res.Workbook, $lost.Count, $counted) -ForegroundColor Red
            Write-Host ("         They are in the workbook as it was: {0}, in {1}." -f [IO.Path]::GetFileName($res.Backup), (Split-Path -Parent $res.Backup)) -ForegroundColor Red
        }
        # the layout: what the refresh says of its work, each note a line under its step
        $subs = @($unread) + @($said)
        $shown = @($subs | Select-Object -First 8)
        if ($subs.Count -gt 8) { $shown += ("and {0} more, in the log" -f ($subs.Count - 8)) }
        $tabsNow = [CalcFlow.ProjectBook]::TabsLine($res.Workbook)
        $items = @($lost | ForEach-Object { @{ Where = $wbName; What = "$_"; Fix = '' } })
        if ($lost.Count -gt 0) {
            if (-not $script:CfStepOf) { Write-CfStep 'Workbook' 'refreshed, NOT EVERYTHING CARRIED' 'stop' $shown }
            Close-Cf 'stopped' ("{0} thing(s) you had typed are not in the refreshed {1}" -f $lost.Count, $wbName) $shown $items @(
                ("Look at each, and type again what still matters. The workbook as it was is {0}, in calcflow\backups." -f [IO.Path]::GetFileName($res.Backup)))
        }
        else {
            $outcome = 'refreshed'
            if ($unread.Count -gt 0) { $outcome = ("refreshed, {0} template file(s) not read" -f $unread.Count) }
            if (-not $script:CfStepOf) { Write-CfStep 'Workbook' $outcome 'ok' $shown }
            $tail = @()
            if ($tabsNow) { $tail += ("Template tabs: {0}." -f $tabsNow) }
            $tail += ("The workbook as it was: {0}, in calcflow\backups." -f [IO.Path]::GetFileName($res.Backup))
            if ($res.Cleared -gt 0) { $tail += ("{0} of the older copies there cleared away: the newest {1} are kept." -f $res.Cleared, [CalcFlow.EngineerWorkbook]::KeptBackups) }
            $c2 = ''
            if ($unread.Count -gt 0) { $c2 = 'Yellow' }
            if ($script:CfStepOf) { Close-Cf 'done' '' $shown $null $null }
            else { Close-Cf 'done' 'everything you had filled in is carried over' $tail $null $null $c2 }
        }
        if (-not $NoOpen -and (Test-CfWindows) -and [Environment]::UserInteractive) { Invoke-Item -LiteralPath $res.Workbook }
        # 3: written, and something typed was not carried (Run all stops on it; the menu says it)
        if ($lost.Count -gt 0) { exit 3 }
        exit 0
    }
    'map' {
        Need 'Templates' $Templates
        Need 'Out' $Out
        $folder = Get-CfFull $Out
        Assert-CfOutsideRepo $folder
        $tdir = Get-CfFull $Templates[0]
        $tfiles = Get-CfTemplateFiles $Templates
        if ($tfiles.Count -eq 0) { Stop-CfArgs "No template workbooks found in $tdir." }
        $found = New-Object 'System.Collections.Generic.List[System.Collections.Generic.KeyValuePair[string,CalcFlow.TemplateMapResult]]'
        $bad = 0
        foreach ($f in $tfiles) {
            $rel = $f
            if ($f.StartsWith($tdir, [StringComparison]::OrdinalIgnoreCase)) { $rel = $f.Substring($tdir.Length).TrimStart('\', '/').Replace('\', '/') }
            try { $m = [CalcFlow.TemplateMap]::Read($f, [string[]]$InputFill) }
            catch {
                $why = $_.Exception.Message
                if ($_.Exception.InnerException) { $why = $_.Exception.InnerException.Message }
                Write-Host ("[error] {0}: {1}" -f $rel, $why) -ForegroundColor Red
                $bad++
                continue
            }
            $found.Add((New-Object 'System.Collections.Generic.KeyValuePair[string,CalcFlow.TemplateMapResult]' $rel, $m))
            $cells = @($m.Blocks | Where-Object { $_.Rows -eq 1 }).Count
            $tables = @($m.Blocks | Where-Object { $_.Rows -gt 1 })
            $other = @($m.Fills | Where-Object { -not $_.Input } | ForEach-Object { $_.Cells } | Measure-Object -Sum).Sum
            Write-Host ("found    {0}: {1} cell(s) or rows of cells, {2} list(s) or table(s) ({3} written by the tool); {4} cell(s) of other fills not taken" -f $rel, $cells, $tables.Count, @($tables | Where-Object { $_.LoadRows }).Count, [int]$other)
            foreach ($n in $m.Notes) { Write-Host ("[note ] {0}: {1}" -f $rel, $n) -ForegroundColor Yellow }
        }
        if (-not (Test-Path -LiteralPath $folder)) { New-Item -ItemType Directory -Force -Path $folder | Out-Null }
        $path = Join-Path $folder 'Template_Map.xlsx'
        [CalcFlow.XlsxWriter]::Write($path, [CalcFlow.XOutSheet[]]@([CalcFlow.TemplateMap]::Sheets($found)), $null)
        Write-Host "written  $path" -ForegroundColor Green
        if ($bad -gt 0) { exit 1 }
        exit 0
    }
    'excel-check' {
        Need 'Workbook' $Workbook
        $wb = Get-CfFull $Workbook
        if (-not (Test-Path -LiteralPath $wb)) { Stop-CfArgs "No such workbook: $wb" }
        Write-Host ("workbook {0}" -f $wb)
        $found = @([CalcFlow.XlsxCheck]::Tables($wb)) + @([CalcFlow.XlsxCheck]::Validations($wb)) + @([CalcFlow.XlsxCheck]::FormatRules($wb))
        foreach ($line in $found) { Write-Host ("[fix  ] {0}" -f $line) -ForegroundColor Red }
        if ($found.Count -eq 0) { Write-Host 'tables   nothing in them, or in the drop-downs and cell notes, breaks a rule of Excel that this check knows' -ForegroundColor Green }
        else { Write-Host ("tables   {0} thing(s) Excel repairs or removes on opening" -f $found.Count) -ForegroundColor Red }
        if ($Repaired) {
            $rp = Get-CfFull $Repaired
            if (-not (Test-Path -LiteralPath $rp)) { Stop-CfArgs "No such workbook: $rp" }
            $changed = @([CalcFlow.XlsxCheck]::Changed($wb, $rp))
            foreach ($line in $changed) { Write-Host ("[excel] {0}" -f $line) -ForegroundColor Yellow }
            Write-Host ("repaired {0} change(s) by Excel in the tables of {1}" -f $changed.Count, $rp)
        }
        if ($found.Count -gt 0) { exit 1 }
        exit 0
    }
    'menu' {
        Need 'Workbook' $Workbook
        $wb = Get-CfFull $Workbook
        if (-not (Test-Path -LiteralPath $wb)) { Stop-CfArgs "No such workbook: $wb" }
        $dir = Split-Path -Parent $wb
        $exe = (Get-Process -Id $PID).Path
        $runner = Join-Path (Join-Path (Split-Path -Parent $PSScriptRoot) 'frame') 'Build-Frame.ps1'
        $piped = $false
        try { $piped = [Console]::IsInputRedirected } catch { }
        # what the menu was given goes to every step
        $pass = @()
        if ($PSBoundParameters.ContainsKey('Engine')) { $pass += @('-Engine', $Engine) }
        if ($PSBoundParameters.ContainsKey('RunStaad')) { $pass += @('-RunStaad', $RunStaad) }
        if ($StaadProgram) { $pass += @('-StaadProgram', $StaadProgram) }
        if ($StaadOptions) { $pass += @('-StaadOptions', $StaadOptions) }
        if ($PSBoundParameters.ContainsKey('StaadSeconds')) { $pass += @('-StaadSeconds', "$StaadSeconds") }
        if ($PSBoundParameters.ContainsKey('WriteModels')) { $pass += @('-WriteModels', $WriteModels) }
        if ($PSBoundParameters.ContainsKey('ModelSeconds')) { $pass += @('-ModelSeconds', "$ModelSeconds") }
        if ($ModelWriter) { $pass += @('-ModelWriter', $ModelWriter) }
        if ($NoOpen) { $pass += '-NoOpen' }
        if ($OverwriteModel) { $pass += '-OverwriteModel' }
        while ($true) {
            # what the workbook is, as it is saved now: a project's (tied to a model) or a master's; its frame workbook;
            # whether a template of it makes a STAAD model
            $set = [CalcFlow.EngineerWorkbook]::Settings($wb)
            $project = [CalcFlow.EngineerWorkbook]::IsProject($set) -or (Test-Path -LiteralPath (Join-Path (Join-Path $dir 'calcflow') 'current-package.txt'))
            $frameKey = [CalcFlow.EngineerWorkbook]::FrameSetting
            $fwb = ''
            if ($set.ContainsKey($frameKey)) { $fwb = "$($set[$frameKey])".Trim() }
            if ($fwb -and -not [IO.Path]::IsPathRooted($fwb)) { $fwb = Join-Path $dir $fwb }
            $models = $false
            try { $models = $null -ne [CalcFlow.Xlsx]::Read($wb, 2).Sheet([CalcFlow.ProjectBook]::ModelsTab) } catch { $models = $false }
            # key, name, what it does, the step (a verb of this tool, or the frame workbook's runner with a switch)
            $items = @()
            if ($project) {
                $items += , @('1', 'Run all', 'every step that is due, from the model to the summary', 'verb', 'all')
                $items += , @('2', 'Refresh the workbook', 'rebuilds it around the model and the templates, keeping what you filled in', 'verb', 'refresh')
                $items += , @('3', 'Check only', 'lists what is missing or does not fit; calculates nothing', 'verb', 'check')
                if ($fwb) {
                    $items += , @('4', 'Write the STAAD model', ('writes the .std from {0} (asks before it writes over one)' -f [IO.Path]::GetFileName($fwb)), 'frame', '-Std')
                    $items += , @('5', 'View the model in 3D', 'writes the Pluto files and opens the viewer with them', 'frame', '-View')
                }
                if ($models) { $items += , @('6', 'Run STAAD on the plate models', 'analyses each model that is written and has no results yet', 'verb', 'staad') }
                # (a project set up from a master: its set-up can be taken again, with the connections it lacks)
                $masterKey = [CalcFlow.EngineerWorkbook]::MasterSetting
                $mwb = ''
                if ($set.ContainsKey($masterKey)) { $mwb = "$($set[$masterKey])".Trim() }
                if ($mwb) { $items += , @('7', 'Take the master''s set-up', 'how each template is set up, and the connections this project lacks; yours stay', 'master', $mwb) }
            }
            else {
                $items += , @('2', 'Refresh the workbook', 'rebuilds it around the templates folder, keeping what you set up', 'verb', 'refresh')
                $items += , @('3', 'Check the set-up', 'lists what is missing or does not fit, before a project is made from it', 'verb', 'check')
            }
            Write-Host ''
            Write-Host ('CalcFlow  ' + [IO.Path]::GetFileName($dir)) -ForegroundColor White
            Write-Host ('  in  ' + $dir) -ForegroundColor DarkGray
            if (-not $project) { Write-Host '  a workbook with no model (a master): its projects are set up with Setup.cmd' -ForegroundColor DarkGray }
            Write-Host ''
            foreach ($it in $items) {
                Write-Host ('  {0}  ' -f $it[0]) -NoNewline -ForegroundColor Cyan
                Write-Host ('{0,-30}' -f $it[1]) -NoNewline -ForegroundColor White
                Write-Host $it[2] -ForegroundColor DarkGray
            }
            Write-Host '  Q  ' -NoNewline -ForegroundColor Cyan
            Write-Host 'Quit' -ForegroundColor White
            Write-Host ''
            Write-Host ('Type a number, then Enter (Enter alone: {0}, {1}): ' -f $items[0][0], $items[0][1]) -NoNewline
            $answer = [Console]::In.ReadLine()
            if ($null -eq $answer) { Write-Host ''; break }      # the input ended: no one to choose
            if ($piped) { Write-Host $answer }                    # (a piped answer does not show by itself)
            $answer = $answer.Trim()
            if ($answer -match '^(q|quit|exit)$') { break }
            if (-not $answer) { $answer = $items[0][0] }
            $pick = $null
            foreach ($it in $items) { if ($it[0] -eq $answer) { $pick = $it } }
            if (-not $pick) { Write-Host ('"{0}" is not on the menu.' -f $answer) -ForegroundColor Yellow; continue }
            Write-Host ''
            Write-Host ('{0}  {1}' -f $pick[0], $pick[1]) -ForegroundColor White
            # the step takes this window: its report shows as it comes, and it asks its own questions here
            $code = 1
            try {
                if ($pick[3] -eq 'verb') { $stepArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath, $pick[4], '-Workbook', $wb) + $pass }
                elseif ($pick[3] -eq 'master') {
                    $stepArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath, 'refresh', '-Workbook', $wb, '-Master', $pick[4])
                    if ($NoOpen) { $stepArgs += '-NoOpen' }
                }
                else {
                    if (-not (Test-Path -LiteralPath $fwb -PathType Leaf)) { throw ("the frame workbook is not there: {0} (Start tab, `"{1}`")" -f $fwb, $frameKey) }
                    $stepArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $runner, '-In', $fwb, '-Out', [CalcFlow.Flow]::FrameBase($fwb), $pick[4])
                    if ($NoOpen -and $pick[4] -eq '-View') { $stepArgs += '-NoOpen' }
                }
                if ($piped) { $null | & $exe @stepArgs } else { & $exe @stepArgs }
                $code = $LASTEXITCODE
            }
            catch { Write-Host ('The step did not start: {0}' -f $_.Exception.Message) -ForegroundColor Red }
            Write-Host ''
            # how the step ended, by its exit code; what it did is in its own lines, above. Run all, Refresh and Check
            # close with a block of their own that says it (DONE, WAITING FOR YOU, STOPPED): nothing is added to that.
            if ((($pick[3] -eq 'verb' -and @('all', 'refresh', 'check') -contains $pick[4]) -or $pick[3] -eq 'master') -and $null -ne $code) { }
            elseif ($code -eq 0) { Write-Host ('menu     {0}: ended without an error.' -f $pick[1]) -ForegroundColor Green }
            elseif ($code -eq 3 -and $pick[3] -eq 'frame') { Write-Host ('menu     {0}: nothing written. It needs your yes, and there was no window to ask in.' -f $pick[1]) -ForegroundColor Yellow }
            elseif ($code -eq 3 -and $pick[4] -eq 'refresh') { Write-Host ('menu     {0}: written, but not everything you had typed is in it. Its lines marked [lost ] say what.' -f $pick[1]) -ForegroundColor Red }
            else { Write-Host ('menu     {0}: stopped (exit code {1}). Its lines above say why.' -f $pick[1], $code) -ForegroundColor Red }
            if (-not $piped) {
                Write-Host 'Press Enter to go back to the menu. ' -NoNewline -ForegroundColor DarkGray
                if ($null -eq [Console]::In.ReadLine()) { break }
            }
        }
        exit 0
    }
    'launchers' {
        Need 'Workbook' $Workbook
        $wb = Get-CfFull $Workbook
        if (-not (Test-Path -LiteralPath $wb)) { Stop-CfArgs "No such workbook: $wb" }
        foreach ($f in [CalcFlow.EngineerWorkbook]::WriteLaunchers((Split-Path -Parent $wb), (Join-Path $PSScriptRoot 'CalcFlow.ps1'))) { Write-Host "written  $f" -ForegroundColor Green }
        exit 0
    }
    'post-process' {
        Need 'Workbook' $Workbook
        $wb = Get-CfFull $Workbook
        if (-not (Test-Path -LiteralPath $wb)) { Stop-CfArgs "No such workbook: $wb (CalcFlow.ps1 new -Out <folder> writes one)" }
        $dir = Split-Path -Parent $wb
        Assert-CfOutsideRepo $dir
        $anlPath = ''
        if ($Anl) { $anlPath = Get-CfFull $Anl }
        else {
            $set = [CalcFlow.EngineerWorkbook]::Settings($wb)
            $named = ''
            if ($set.ContainsKey([CalcFlow.EngineerWorkbook]::AnlSetting)) { $named = $set[[CalcFlow.EngineerWorkbook]::AnlSetting] }
            if ($named) {
                # a name without a folder is beside the workbook
                $anlPath = if ([IO.Path]::IsPathRooted($named)) { $named } else { Join-Path $dir $named }
            }
            else {
                Write-Host 'Choose the STAAD analysis output (.anl) in the dialog ...'
                $anlPath = Select-CfAnl $dir
                if (-not $anlPath) { Stop-CfArgs "No .anl was chosen. Give one in the dialog, in the workbook's `"Anl file`" setting (Start tab), or with -Anl." }
            }
        }
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $pkg = Read-CfAnl $anlPath $dir
        $pkgDir = $pkg.Folder
        $res = [CalcFlow.ModelData]::Write($pkg, $dir)
        Write-Host ("model    {0} members, {1} joints, {2} load cases, {3} end-force rows ({4:0.0} s)" -f $res.Members, $res.Joints, $res.Cases, $res.EndForceRows, $sw.Elapsed.TotalSeconds)
        Write-Host "package  $pkgDir"
        $also = @()
        if ($res.ReactionRows -gt 0) { $also += "$($res.ReactionRows) support reactions" }
        if ($res.DisplacementRows -gt 0) { $also += "$($res.DisplacementRows) joint displacements" }
        if ($res.CodeCheckRows -gt 0) { $also += "$($res.CodeCheckRows) code check results" }
        if ($res.MemberInfoRows -gt 0) { $also += "member information" }
        if ($res.MemberPropertyRows -gt 0) { $also += "member properties" }
        if ($res.SectionDisplacementRows -gt 0) { $also += "$($res.SectionDisplacementRows) section displacement rows" }
        if ($also.Count -gt 0) { Write-Host ("         with {0}" -f ($also -join ', ')) }
        [void](Show-CfDrift $wb $pkg)
        Write-Host ("written  {0}" -f $res.Path) -ForegroundColor Green
        if ($res.ForceSheets -gt 1) { Write-Host ("         All End Forces is on {0} tabs (a tab holds {1:n0} rows)" -f $res.ForceSheets, [CalcFlow.ModelData]::RowsPerSheet) }
        if ($res.NotRead.Count -gt 0) { Write-Host ("         not read yet (listed on the About tab): {0}" -f ($res.NotRead -join '; ')) -ForegroundColor Yellow }
        if ([IO.Path]::GetFileName($res.Path) -ne [CalcFlow.ModelData]::FileName) { Write-Host ("         {0} is open in Excel, so this run wrote a numbered copy." -f [CalcFlow.ModelData]::FileName) -ForegroundColor Yellow }
        # (for Run all, under its step: what was read, and what the reader has to say of it)
        $read = @(("{0} members, {1} joints, {2} load cases; tabulated in {3}" -f $res.Members, $res.Joints, $res.Cases, [IO.Path]::GetFileName($res.Path)))
        $rn = @($script:CfReadNotes)
        foreach ($t in ($rn | Select-Object -First 4)) { $read += "note: $t" }
        if ($rn.Count -gt 4) { $read += ("and {0} more notes on the results, in the log" -f ($rn.Count - 4)) }
        Close-Cf 'done' '' $read $null $null
        if (-not $NoOpen -and (Test-CfWindows) -and [Environment]::UserInteractive) { Invoke-Item -LiteralPath $res.Path }
        exit 0
    }
    'harvest' {
        Need 'Templates' $Templates
        $files = New-Object System.Collections.Generic.List[string]
        $root = ''
        foreach ($t in $Templates) {
            $full = Get-CfFull $t
            if (Test-Path -LiteralPath $full -PathType Container) {
                if (-not $root) { $root = $full }
                $patterns = '*.xlsx', '*.xlsm', '*.xltx', '*.xltm', '*.xls', '*.xlsb', '*.xlt'
                foreach ($f in Get-ChildItem -LiteralPath $full -Recurse -File -Include $patterns | Where-Object { $_.Name -notlike '~$*' } | Sort-Object FullName) { $files.Add($f.FullName) }
            }
            elseif (Test-Path -LiteralPath $full -PathType Leaf) { $files.Add($full) }
            else { Stop-CfArgs "No such template file or folder: $t" }
        }
        if ($files.Count -eq 0) { Stop-CfArgs 'No .xlsx templates found.' }
        $outPath = if ($Out) { Get-CfFull $Out } else { Get-CfFull 'harvest.xlsx' }
        Assert-CfOutsideRepo $outPath
        $r = [CalcFlow.Harvest]::Run([string[]]$files.ToArray(), $root)
        foreach ($t in $r.Templates) { Write-Host ("template {0}  ({1})" -f $t['Template'], $t['File']); Write-Host ("         {0}" -f $t['Notes']) -ForegroundColor DarkGray }
        foreach ($k in $r.Skipped) { Write-Host ("[skip ] {0}: {1}" -f $k[0], $k[1]) -ForegroundColor Yellow }
        foreach ($p in $r.Problems) { Write-Host "[error] $p" -ForegroundColor Red }
        $written = [CalcFlow.Harvest]::WriteWorkbook($r, $outPath)
        Write-Host ("harvest  {0}: {1} templates, {2} inputs, {3} outputs" -f $outPath, $r.Templates.Count, $r.Inputs.Count, $r.Outputs.Count) -ForegroundColor Green
        Write-Host ("layouts  {0} cells in {1} workbook(s) in {2}" -f $r.Layout.Count, ($written.Count - 1), (Join-Path (Split-Path -Parent $outPath) 'harvest-layout'))
        if ($r.Problems.Count -gt 0) { exit 1 }
        exit 0
    }
    'library-new' {
        Need 'Library' $Library
        $folder = Get-CfFull $Library
        Assert-CfOutsideRepo $folder
        $wb = Join-Path $folder ([CalcFlow.Library]::WorkbookName)
        if (Test-Path -LiteralPath $wb) { Stop-CfArgs "$wb exists: the library workbook is edited in Excel and never overwritten." }
        $rows = New-Object 'System.Collections.Generic.Dictionary[string,System.Collections.Generic.List[System.Collections.Generic.Dictionary[string,string]]]' ([StringComparer]::OrdinalIgnoreCase)
        if ($FromText) {
            $text = Join-Path $folder ([CalcFlow.Library]::TextFolder)
            if (-not (Test-Path -LiteralPath $text)) { Stop-CfArgs "No exported text in $text." }
            foreach ($t in [CalcFlow.LibrarySchema]::Tables) { $rows[$t.Name] = [CalcFlow.Csv]::ReadTable((Join-Path $text $t.File)) }
        }
        if ($Harvest) {
            $h = [CalcFlow.Xlsx]::Read((Get-CfFull $Harvest))
            foreach ($pair in @(@('tblTemplates', 'tblHarvestTemplates'), @('tblInputs', 'tblHarvestInputs'), @('tblOutputs', 'tblHarvestOutputs'))) {
                $got = $h.TableRows($pair[1])
                if ($null -eq $got) { Stop-CfArgs "$Harvest has no table $($pair[1]) (is it a harvest.xlsx?)" }
                foreach ($x in $got) { [void]$x.Remove('__row') }
                if (-not $rows.ContainsKey($pair[0])) { $rows[$pair[0]] = New-Object 'System.Collections.Generic.List[System.Collections.Generic.Dictionary[string,string]]' }
                $rows[$pair[0]].AddRange($got)
            }
        }
        if (-not (Test-Path -LiteralPath $folder)) { New-Item -ItemType Directory -Path $folder | Out-Null }
        [CalcFlow.Library]::WriteWorkbook($wb, $rows)
        Write-Host "library  $wb" -ForegroundColor Green
        Write-Host '         edit it in Excel (bindings, types, steps, frames, parameters, sections), save, then run library-export'
        exit 0
    }
    'library-export' {
        Need 'Library' $Library
        $folder = Get-CfFull $Library
        $wb = if ($folder -like '*.xlsx') { $folder } else { Join-Path $folder ([CalcFlow.Library]::WorkbookName) }
        if (-not (Test-Path -LiteralPath $wb)) { Stop-CfArgs "No library workbook $wb." }
        $lib = [CalcFlow.Library]::Export($wb)
        Write-Host ("exported {0} -> {1}" -f $wb, (Join-Path $lib.Folder ([CalcFlow.Library]::TextFolder))) -ForegroundColor Green
        Write-Host ("         {0} templates, {1} types, {2} frames, {3} sections" -f $lib.Templates.Count, $lib.Types.Count, $lib.Frames.Count, $lib.Sections.Count)
        foreach ($p in $lib.Problems) {
            $color = if ($p.Severity -eq 'Error') { 'Red' } else { 'Yellow' }
            Write-Host ("[{0}] {1}" -f $(if ($p.Severity -eq 'Error') { 'error' } else { 'warn ' }), $p.ToString().Substring($p.Severity.Length + 1)) -ForegroundColor $color
        }
        if ($lib.ErrorCount -gt 0) { exit 1 }
        exit 0
    }
    'register-new' {
        Need 'Package' $Package; Need 'Out' $Out
        $outPath = Get-CfFull $Out
        Assert-CfOutsideRepo $outPath
        $pkg = [CalcFlow.AnalysisPackage]::Load((Get-CfFull $Package))
        $lib = $null
        if ($Library) { $lib = [CalcFlow.Library]::Load((Get-CfFull $Library)) }
        [CalcFlow.Register]::WriteNew($outPath, $pkg, $lib)
        Write-Host ("register {0}: {1} member ends at {2} joints, {3} load cases" -f $outPath, $pkg.Ends.Count, $pkg.Joints.Count, $pkg.Cases.Count) -ForegroundColor Green
        Write-Host '         give each connection that needs a calc its Type (and check Support), save, then run plan'
        exit 0
    }
    'plan' {
        Need 'Package' $Package; Need 'Library' $Library; Need 'Register' $Register; Need 'Out' $Out
        $outPath = Get-CfFull $Out
        Assert-CfOutsideRepo $outPath
        $pkg = [CalcFlow.AnalysisPackage]::Load((Get-CfFull $Package))
        $lib = [CalcFlow.Library]::Load((Get-CfFull $Library))
        $reg = [CalcFlow.Register]::Load((Get-CfFull $Register))
        $tdir = if ($Templates) { Get-CfFull $Templates[0] } elseif ($reg.Setting('Templates', '')) { Get-CfFull ($reg.Setting('Templates', '')) } else { Join-Path $lib.Folder 'templates' }
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $res = [CalcFlow.Planner]::Run($pkg, $lib, $reg, $tdir)
        $files = $res.Write($outPath)
        [CalcFlow.PlanManifest]::Write($outPath, $pkg, $lib, $reg, $tdir)
        Write-Host ''
        Write-Host ("package  {0} ({1})" -f $pkg.Folder, $pkg.Source)
        Write-Host ("library  {0}: {1} templates, {2} types" -f $lib.Folder, $lib.Templates.Count, $lib.Types.Count)
        Write-Host ("register {0}: {1} rows" -f $reg.Path, $reg.Connections.Count)
        Write-Host ("plan     {0} calcs ({1} ready), {2} cells, {3} demand rows, {4} per-case cells ({5:0.0} s)" -f $res.Calcs.Count, @($res.Calcs | Where-Object { $_.Status -eq 'Ready' }).Count, $res.Cells.Count, $res.Demands.Count, $res.CaseCells.Count, $sw.Elapsed.TotalSeconds)
        Show-CfProblems $res.Problems
        $color = if ($res.ErrorCount -gt 0) { 'Red' } else { 'Green' }
        Write-Host ("written  {0}: {1} errors, {2} warnings" -f $outPath, $res.ErrorCount, $res.WarningCount) -ForegroundColor $color
        if ($res.ErrorCount -gt 0) { exit 1 }
        exit 0
    }
    'run' { Invoke-CfRunVerb }
    'summary' {
        $P = Open-CfPlan
        $stale = [CalcFlow.PlanManifest]::Stale($P.Dir)
        foreach ($w in $stale) { Write-Host "[stale] $w (the summary shows the plan as it was)" -ForegroundColor Yellow }
        $sum = Write-CfSummary $P
        if (($sum.Count('Failed') + $sum.Count('Invalid')) -gt 0) { exit 1 }
        exit 0
    }
}

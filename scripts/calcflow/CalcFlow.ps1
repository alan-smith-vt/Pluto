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
                      5  View the model in 3D            the frame workbook's runner, -View (the viewer then follows the
                                                         workbook: every save shows there, until Enter)
                      6  Run STAAD on the plate models   staad (listed when a template makes a model)
                      7  Take the master's set-up        refresh -Master (listed when the Start tab names the master)
                      8  Print the calcs to PDF          pdf
                    4 and 5 are listed when the Start tab names a frame workbook. A workbook with no model (a master)
                    has Refresh the workbook and Check the set-up. Each choice is a process of its own in the same window, so its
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
                    (New-Master.cmd beside this script asks for the two folders and runs it)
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
                    On a workbook with no model (a master) it checks the set-up alone, and writes nothing.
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
    pdf             the filled-in calcs printed to PDF: -Workbook <CalcFlow.xlsx> [-Engine auto|excel|libreoffice]
                    [-All]. For each calc the project uses whose template reports a result, each tab of its filled-in
                    copy that holds one, a PDF of its own in FilledInCalcs\PDF\, named as the copy (and the tab,
                    where a copy has more than one), as the template prints it. Only what is missing or older than
                    its copy is printed (-All: every one). A calc that did not come out is not printed. The menu's
                    8 runs it. A PDF is removed when its calc is written again (cs\Pdfs.cs, cs\Run.cs).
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
                    -Master <the master's CalcFlow.xlsx>: a project's refresh that also takes the set-up from its
                    master again (each template's row on Setup Templates, the Source and Unit rows of its tab, what
                    its results say, the sign maps) and the connections the project does not have, each with its
                    row of values. What the project has of its own stays as it is. The master is not changed.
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
                    FilledInCalcs\ beside the work folder (the filled-in copy that governs each check, named by
                    its template and connection; its stamp is records\<rev>\<calc>\s<step>....calcflow.json in the work folder),
                    data\results\, data\calc-state.csv, then the summary. Before the first run on a newly named
                    model the copies of the model before go to FilledInCalcs\Earlier\<its name>\. Refuses a plan
                    whose sources changed.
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
    [Parameter(Mandatory, Position = 0)][ValidateSet('all', 'menu', 'master', 'setup', 'new', 'post-process', 'refresh', 'launchers', 'check', 'calcs', 'pdf', 'excel-check', 'map', 'harvest', 'library-new', 'library-export', 'register-new', 'plan', 'run', 'summary', 'staad')][string]$Verb,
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

# ---- the console: a title, a line a step, a closing block; the working lines in a log (Console.ps1)
. (Join-Path $PSScriptRoot 'Console.ps1')
. (Join-Path $PSScriptRoot 'Import-CalcFlow.ps1')
. (Join-Path $PSScriptRoot 'Stage.ps1')
. (Join-Path $PSScriptRoot 'ModelWrite.ps1')
Import-CalcFlowEngine
# a bar for each long step, drawn only on a console (cs\Progress.cs); an error closes the bar's line before it is said
[CalcFlow.Progress]::Auto()
trap { try { [CalcFlow.Progress]::Close() } catch { }; break }
# ---- what the verbs are made of (Steps.ps1; PdfPrint.ps1 for the PDFs)
. (Join-Path $PSScriptRoot 'Steps.ps1')
. (Join-Path $PSScriptRoot 'PdfPrint.ps1')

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
        Write-CfAll ("the calcs: Check, then Run calcs ({0} connection(s) at beam ends)" -f $ends) 'Cyan'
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
        # The workbook the Start tab names may be gone: deleted, to be written again from a new STAAD model (2026-12-09:
        # Setup took the name on trust, wrote nothing and said the project was set up). It is then found as on a first
        # Setup, and the Start tab is brought to name it (step 2).
        $goneNote = ''
        if ($named) {
            $np = $named
            if (-not [IO.Path]::IsPathRooted($np)) { $np = Join-Path $folder $np }
            if (-not (Test-Path -LiteralPath $np -PathType Leaf)) {
                $goneNote = "{0}, the frame workbook {1}'s Start tab names, is not in this folder." -f $named, $name
                Write-Host ("frame    {0}" -f $goneNote) -ForegroundColor Yellow
            }
        }
        $frames = @([CalcFlow.Flow]::FrameWorkbooks($folder))
        $frameName = ''
        if ($named -and -not $goneNote) {
            $frameName = $named
            Write-Host ("frame    {0}: named on {1}'s Start tab" -f $named, $name)
            Write-CfStep 'Frame workbook' ("{0}, named on {1}'s Start tab" -f $named, $name) 'same'
        }
        elseif ($frames.Count -gt 1) {
            Write-Host ("stopped  {0} frame workbooks are in this folder: {1}." -f $frames.Count, ((@($frames | ForEach-Object { [IO.Path]::GetFileName($_) })) -join ', ')) -ForegroundColor Red
            Write-Host '         Setup cannot tell which one the project is. Keep one here (move the others), then run Setup again.' -ForegroundColor Red
            Write-CfStep 'Frame workbook' 'STOPPED' 'stop'
            Close-Cf 'stopped' ("{0} frame workbooks are in this folder" -f $frames.Count) @(((@($frames | ForEach-Object { [IO.Path]::GetFileName($_) })) -join ', '), 'Setup cannot tell which one the project is.', $goneNote) $null @('Keep one here and move the others.', $setupAgain)
            exit 1
        }
        elseif ($frames.Count -eq 1) {
            $frameName = [IO.Path]::GetFileName($frames[0])
            Write-Host ("frame    {0}: the frame workbook of this folder, left as it is" -f $frameName)
            Write-CfStep 'Frame workbook' ("{0}, left as it is" -f $frameName) 'same' @($goneNote)
        }
        else {
            # no frame workbook yet: it is written from the project's STAAD model, and the model stays as it is
            $stds = @([CalcFlow.Flow]::StdModels($folder))
            if ($stds.Count -eq 0) {
                Write-Host 'stopped  no STAAD model (.std) and no frame workbook is in this folder.' -ForegroundColor Red
                Write-Host '         Setup starts from the project''s STAAD model: put its .std here (or its frame workbook), then run Setup again.' -ForegroundColor Red
                Write-CfStep 'Frame workbook' 'STOPPED' 'stop'
                Close-Cf 'stopped' 'no STAAD model (.std) and no frame workbook is in this folder' @('Setup starts from the project''s STAAD model.', $goneNote) $null @('Put the project''s .std in this folder (or its frame workbook).', $setupAgain)
                exit 1
            }
            if ($stds.Count -gt 1) {
                Write-Host ("stopped  {0} STAAD models are in this folder: {1}." -f $stds.Count, ((@($stds | ForEach-Object { [IO.Path]::GetFileName($_) })) -join ', ')) -ForegroundColor Red
                Write-Host '         Setup cannot tell which one the project is. Keep one here (move the others), then run Setup again.' -ForegroundColor Red
                Write-CfStep 'Frame workbook' 'STOPPED' 'stop'
                # (with the named workbook gone, one of them may be its own model: said, and still the engineer's to choose)
                $was = ''
                if ($goneNote) {
                    $old = @($stds | Where-Object { [IO.Path]::GetFileNameWithoutExtension($_) -eq [IO.Path]::GetFileNameWithoutExtension($named) })
                    $was = $goneNote
                    if ($old.Count -eq 1) { $was = "{0} {1} was its model." -f $goneNote, [IO.Path]::GetFileName($old[0]) }
                    Write-Host ("         {0}" -f $was) -ForegroundColor Red
                }
                Close-Cf 'stopped' ("{0} STAAD models are in this folder" -f $stds.Count) @(((@($stds | ForEach-Object { [IO.Path]::GetFileName($_) })) -join ', '), 'Setup cannot tell which one the frame workbook is to be written from.', $was) $null @('Keep that one here and move the others out of the folder.', $setupAgain)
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
            Write-CfStep 'Frame workbook' ("written  {0} from {1}" -f $frameName, $stdName) 'ok' @($goneNote, ("{0} is the model from here on. {1} is left as it is until the workbook changes; Run all then asks before it writes it." -f $frameName, $stdName))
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
        $typeIt = ''
        if (Test-Path -LiteralPath $wb) {
            Write-Host ("kept     {0}: it is yours once written, and is never written over" -f $wb)
            if ($goneNote -and $frameName -and $frameName -ne $named) {
                # the frame workbook has another name than the one that is gone: the Start tab's one cell follows (the
                # engineer's choice, 2026-12-09), and the workbook as it was is kept
                try {
                    if ([CalcFlow.SharedFile]::IsLocked($wb)) { throw (New-Object IO.IOException ("{0} is open in Excel" -f $name)) }
                    $kept = [CalcFlow.EngineerWorkbook]::SetSetting($wb, $frameKey, $frameName)
                    Write-Host ("changed  {0}: `"{1}`" on its Start tab is now {2} (it was {3}). The workbook as it was: {4}" -f $name, $frameKey, $frameName, $named, $kept) -ForegroundColor Green
                    Write-CfStep $name ("kept, with `"{0}`" on its Start tab now {1}" -f $frameKey, $frameName) 'ok' @(("It was {0}. The workbook as it was is in calcflow\{1}." -f $named, [CalcFlow.EngineerWorkbook]::BackupFolder))
                }
                catch {
                    $why = $_.Exception.Message
                    if ($_.Exception.InnerException) { $why = $_.Exception.InnerException.Message }
                    $typeIt = "Type {0} in `"{1}`" on {2}'s Start tab (it still says {3}), and save: Run all starts from it." -f $frameName, $frameKey, $name, $named
                    Write-Host ("[note ] `"{0}`" on the Start tab of {1} could not be changed to {2} ({3})." -f $frameKey, $name, $frameName, $why) -ForegroundColor Yellow
                    Write-Host "         $typeIt" -ForegroundColor Yellow
                    Write-CfStep $name ("kept; `"{0}`" on its Start tab still says {1}" -f $frameKey, $named) 'wait' @(("It could not be changed to {0}: {1}." -f $frameName, $why))
                }
            }
            else { Write-CfStep $name 'kept: it is yours once written, and is never written over' 'same' }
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
                # (a refusal of the tool's own writer is a fault of the tool: running Setup again does not help, and
                # nothing in the engineer's files is wrong. 2026-12-09: the block said only "Then run Setup again.")
                $do = @('Close the master if it is open in Excel, look at what it says above, then run Setup again.')
                if ($why -like 'XlsxWriter:*') { $do = @('This is a fault in the tool, not in your files: running Setup again will stop the same way. Send the line above to the tool''s maintainer.') }
                Close-Cf 'stopped' ("{0} was not written from the master" -f $name) @($why) $null $do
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
            $typeIt,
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
    'pdf' {
        Need 'Workbook' $Workbook
        $wb = Get-CfFull $Workbook
        if (-not (Test-Path -LiteralPath $wb)) { Stop-CfArgs "No such workbook: $wb" }
        Assert-CfOutsideRepo (Split-Path -Parent $wb)
        Start-CfRun (Split-Path -Parent $wb) 'Print PDFs'
        $Work = Join-Path (Split-Path -Parent $wb) 'calcflow'
        $Plan = Join-Path $Work 'plan'
        if (-not (Test-Path -LiteralPath (Join-Path $Plan 'calcs.csv'))) {
            Write-CfStep 'Filled-in calcs' 'none yet' 'wait'
            Close-Cf 'waiting' 'no calc has run yet' $null $null @('Run Run all: a PDF is printed from a calc''s filled-in copy.')
            exit 1
        }
        $P = Open-CfPlan
        exit (Invoke-CfPdf $P)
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
        # how long the two halves of a refresh take, for the log (2026-12-10: a slow refresh is then read off it)
        $tookRead = 0.0; $tookBook = 0.0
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
                $clock = [Diagnostics.Stopwatch]::StartNew()
                $h = [CalcFlow.Harvest]::Run([string[]]$tfiles, $tdir)
                $tookRead = $clock.Elapsed.TotalSeconds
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
        $clock = [Diagnostics.Stopwatch]::StartNew()
        if ($Master) {
            $masterPath = [IO.Path]::GetFullPath((Get-CfFull $Master))
            if (-not (Test-Path -LiteralPath $masterPath -PathType Leaf)) { Stop-CfArgs "No such master workbook: $masterPath (Start tab, `"Master workbook`")." }
            Write-Host ("master   {0}: its set-up is taken again, and the connections this project does not have" -f $masterPath)
            try { $res = [CalcFlow.EngineerWorkbook]::TakeSetup($wb, $masterPath, (Join-Path $PSScriptRoot 'CalcFlow.ps1'), $pkg, $h, $tdir) }
            catch { $m = $_.Exception.Message; if ($_.Exception.InnerException) { $m = $_.Exception.InnerException.Message }; Stop-CfArgs $m }
        }
        else { $res = [CalcFlow.EngineerWorkbook]::Refresh($wb, (Join-Path $PSScriptRoot 'CalcFlow.ps1'), $pkg, $h, $tdir) }
        $tookBook = $clock.Elapsed.TotalSeconds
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
        $readOf = ''
        if ($h) { $readOf = ' ({0} opened and read, {1} as they were last read)' -f $h.Opened, $h.FromKept }
        Write-Host ("time     the templates {0} s{1}, the workbook {2} s" -f $tookRead.ToString('0.0', [Globalization.CultureInfo]::InvariantCulture), $readOf, $tookBook.ToString('0.0', [Globalization.CultureInfo]::InvariantCulture))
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
                    $items += , @('5', 'View the model in 3D', 'opens the viewer with it; each save of the frame workbook then shows there', 'frame', '-View')
                }
                if ($models) { $items += , @('6', 'Run STAAD on the plate models', 'analyses each model that is written and has no results yet', 'verb', 'staad') }
                # (a project set up from a master: its set-up can be taken again, with the connections it lacks)
                $masterKey = [CalcFlow.EngineerWorkbook]::MasterSetting
                $mwb = ''
                if ($set.ContainsKey($masterKey)) { $mwb = "$($set[$masterKey])".Trim() }
                if ($mwb) { $items += , @('7', 'Take the master''s set-up', 'how each template is set up, and the connections this project lacks; yours stay', 'master', $mwb) }
                $items += , @('8', 'Print the calcs to PDF', ('each result tab of the filled-in calcs, into {0}\{1}' -f [CalcFlow.CalcRunner]::FilledFolder, [CalcFlow.Pdfs]::Folder), 'verb', 'pdf')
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
            if ((($pick[3] -eq 'verb' -and @('all', 'refresh', 'check', 'pdf') -contains $pick[4]) -or $pick[3] -eq 'master') -and $null -ne $code) { }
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
        # (this step lists every cell of every template, in harvest-layout: the reading is asked for them)
        [CalcFlow.Harvest]::Layouts = $true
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

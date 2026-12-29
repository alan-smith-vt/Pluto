# Steps.ps1 -- what the verbs of CalcFlow.ps1 are made of: the checks of its arguments, the plan and the engine, the
# models and STAAD, the summary, reading the results and the templates, Check, and the run of the calcs.
# Functions only, dot-sourced by CalcFlow.ps1 into its own scope after the engine is loaded: they read the script's
# switches ($Engine, $Templates, $RunStaad ...) as they did when they were part of that file. Divided from
# CalcFlow.ps1 on 2026-12-09 with nothing changed. $PSScriptRoot here is the same folder; none of these starts
# CalcFlow.ps1 again (the arms of its switch do, by $PSCommandPath, and stay there).
# Windows PowerShell 5.1 syntax.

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
    # (the copies kept the way before 2026-12-09, a folder for each model: their steps run once more, and they stay)
    $before = @($runner.KeptBefore($due))
    $again = @($due | Where-Object { $_.Due -eq [CalcFlow.CalcRunner]::MovedDue }).Count
    # (a connection or a template renamed since its calcs ran: the copies under the name of before are set aside,
    # and the steps run once more, so that each copy is named as the workbook names its connection)
    $renamed = @($due | Where-Object { $_.Due -eq [CalcFlow.CalcRunner]::RenamedDue }).Count
    $oldNamed = @($runner.AsideRenamed($due))
    if ($oldNamed.Count -gt 0) { Write-Host ("renamed  {0} filled-in copy(ies) under the name of before: moved to {1}\{2}" -f $oldNamed.Count, [CalcFlow.CalcRunner]::FilledFolder, [CalcFlow.CalcRunner]::RetiredFolder) -ForegroundColor DarkGray }
    $aside = @()
    if ($due.Count -gt 0) {
        $s = $runner.Run($eng, $due)
        # A newly named model: the copies of the model before go to a folder of their own first. One that cannot
        # be moved (open in Excel or in STAAD) stops the run before a calc is written over it.
        $aside = @($s.Aside)
        foreach ($m in $aside) { Write-Host "moved    $m" -ForegroundColor DarkGray }
        if ($s.Stuck.Count -gt 0) {
            foreach ($m in $s.Stuck) { Write-Host ("  [error] not moved: {0} ({1})" -f $m[0], $m[1]) -ForegroundColor Red }
            $where = '{0}\{1}' -f [CalcFlow.CalcRunner]::FilledFolder, [CalcFlow.CalcRunner]::EarlierFolder
            $items = @()
            for ($i = 0; $i -lt $s.Stuck.Count -and $i -lt 8; $i++) { $items += @{ Where = $s.Stuck[$i][0]; What = 'could not be moved: ' + $s.Stuck[$i][1]; Fix = 'Close it if it is open (in Excel, in STAAD or in a PDF viewer).' } }
            Close-Cf 'stopped' ("{0} file(s) of the model before could not be set aside, so nothing was calculated" -f $s.Stuck.Count) @("The model has a new name. Its calcs are written in $([CalcFlow.CalcRunner]::FilledFolder), and those of the model before go to $where first.") $items @('Close each file that is open, then run it again.', "Or move them out of $([CalcFlow.CalcRunner]::FilledFolder) yourself, to wherever you keep them.")
            exit 1
        }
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
        Write-Host ("         They are out of the summary, and their filled-in copies are in {0}\{1}." -f [CalcFlow.CalcRunner]::FilledFolder, [CalcFlow.CalcRunner]::RetiredFolder) -ForegroundColor Yellow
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
    foreach ($m in $aside) { Write-CfSub ("The model has a new name: {0}." -f $m) }
    if ($again -gt 0) {
        $t = "{0} calc step(s) ran once more: each filled-in copy is now kept in {1} itself, and the plate models in {1}\{2}." -f $again, [CalcFlow.CalcRunner]::FilledFolder, [CalcFlow.Models]::Folder
        if ($before.Count -gt 0) { $t += " The copies from before are left as they were, in {0}: delete that folder when you like." -f ($before -join ', ') }
        Write-CfSub $t
    }
    if ($renamed -gt 0) {
        $t = "{0} calc step(s) ran once more under the new name of their connection or template." -f $renamed
        if ($oldNamed.Count -gt 0) { $t += " The copies under the name of before are in {0}\{1}." -f [CalcFlow.CalcRunner]::FilledFolder, [CalcFlow.CalcRunner]::RetiredFolder }
        Write-CfSub $t
    }
    if ($retired.Count -gt 0) {
        Write-CfSub ("no longer in the workbook, and out of the summary: {0}. Their filled-in copies are in {1}\{2}." -f ($retired -join ', '), [CalcFlow.CalcRunner]::FilledFolder, [CalcFlow.CalcRunner]::RetiredFolder) '-' 'Yellow'
    }
    $rank = @('Failed', 'Invalid', 'Over limit', 'Gaps', 'Blocked', 'Not run', 'OK')
    $withCalc = @($sum.Connections | Where-Object { $_.Status -ne 'Excluded' } | Sort-Object @{ Expression = { [Array]::IndexOf($rank, $_.Status) } }, @{ Expression = { if ([double]::IsNaN($_.Max)) { 0 } else { $_.Max } }; Descending = $true })
    $shown = 0
    # (the names in a column as wide as the longest of those shown: 12 characters, more for a name that tells what
    # is joined, the check and which one)
    $nameWide = 12
    foreach ($c in @($withCalc | Select-Object -First 12)) { if ("$($c.Conn.Type)".Length -gt $nameWide) { $nameWide = [Math]::Min("$($c.Conn.Type)".Length, 28) } }
    $form = '{0,-' + $nameWide + '} {1,-18} {2}'
    foreach ($c in $withCalc) {
        if ($shown -ge 12) { break }
        $word = 'ok'; $col = 'Gray'
        switch ($c.Status) { 'Over limit' { $word = 'over'; $col = 'Yellow' } 'Invalid' { $word = 'invalid'; $col = 'Red' } 'Failed' { $word = 'failed'; $col = 'Red' } 'Not run' { $word = 'not run'; $col = 'Yellow' } 'Gaps' { $word = 'gaps'; $col = 'Red' } 'Blocked' { $word = 'blocked'; $col = 'Red' } }
        $ratio = ''
        if (-not [double]::IsNaN($c.Max)) { $ratio = 'ratio ' + $c.Max.ToString('0.00', [Globalization.CultureInfo]::InvariantCulture) }
        $at = [CalcFlow.Summary]::EndWords($c.Conn)
        $line = $form -f $c.Conn.Type, $at, $ratio
        if ($c.Status -ne 'OK' -and $c.Status -ne 'Over limit' -and $c.Why) { $line = $form -f $c.Conn.Type, $at, $c.Why }
        if ($line.Length -gt 98) { $line = $line.Substring(0, 95) + '...' }
        Write-CfSub $line.TrimEnd() $word.PadRight(8) $col -Raw
        $shown++
    }
    if ($withCalc.Count -gt $shown) { Write-CfSub ("and {0} more connection(s), in the summary" -f ($withCalc.Count - $shown)) }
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
    # (a row is a connection at a beam end: an end with a weld and an anchorage check counts twice; 2026-12-09)
    $parts = @(('{0} connection(s) ok' -f $sum.Count('OK')))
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

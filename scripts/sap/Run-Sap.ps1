# The SAP2000 runner: everything outside the duct / survey workflows that drives SAP goes through here,
# including every Python tool (pythonTools\sap\sap_cli.py calls this script; Python never touches the OAPI).
# Windows PowerShell 5.1. Steps run in this order, each only when its switch is given:
#
#   attach   the running SAP2000, or start one (-NewInstance: always a second SAP, closed at the end
#            unless -KeepOpen; a SAP this script started is closed at the end unless -KeepOpen)
#   open     -Open <.s2k|.sdb>: OpenFile; an imported .s2k is saved beside it as .sdb (-NoSaveSdb: not).
#            -Stamp: a .s2k stamped for another SAP version is opened as a re-stamped copy (SapSession.OpenStamped)
#   axes     -AreaAxes <tsv>: local 1 of every area object, global direction cosines
#   run      -Run: RunAnalysis on the file SAP holds (it saves it). -RunOnCopy <sdb>: save AS that copy
#            first and run every case there (the opened file is never written; "auto" = <export base>.sdb).
#            -RunIfNeeded: only when a case has no results (alone: on the held file; with -RunOnCopy: on the copy)
#   tables   -Tables "<name>;<name>" -TablesOut <s2k>: input tables read back (display precision), to echo
#            what an import produced
#   results  -Results <s2k>: result tables at full precision, objects under their SAP names
#   export   -Export <base> (or an existing folder: <folder>\<model name>): analysis mesh -> <base>.model.s2k + <base>.labels.csv, results ->
#            <base>.results.s2k (-NoResults: geometry only; -FinalOnly: staged cases' last step only),
#            then SapToPluto -> <base>.bin + <base>.features.json (-NoViewerFile: stop at the .s2k;
#            -Cylindrical: add Translation R / T)
#   test     -SelfTest <dir>: 20 ft beam, 10 kip at midspan -> V 5 kip, M 50 kip-ft
#
# -Detail: the report for a person with its working lines on the screen as well.
#
# The console report (scripts\lib\Console.ps1; vault\arms\runner-console.md) has two forms:
#   tidy    for a person at a console (2026-12-30): a title, one numbered line a step (SAP2000, the file opened, the
#           analysis, each file written) with SAP's warnings at the end, and a closing block, DONE or STOPPED. With
#           -Export the working lines go to <base>.build.log.
#   plain   for a program reading the output (redirected or piped: Build-Frame.ps1 -Open and every Python tool read
#           this one), as it always was: every line of progress starts with "[step]"; the last line is
#           "RESULT {json}" (machine-readable); an error ends the run with exit code 1 and no RESULT line.
#   powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File scripts\sap\Run-Sap.ps1 -Open X.s2k -Run -Results results.s2k
param(
    [string]$Open,
    [switch]$NoSaveSdb,
    [switch]$Stamp,
    [switch]$NewInstance,
    [switch]$KeepOpen,
    [string]$AreaAxes,
    [switch]$Run,
    [string]$RunOnCopy,
    [switch]$RunIfNeeded,
    [string]$Tables,
    [string]$TablesOut,
    [string]$Results,
    [string]$Export,
    [switch]$NoResults,
    [switch]$FinalOnly,
    [switch]$NoViewerFile,
    [switch]$Cylindrical,
    [string]$ModelId,
    [string]$SelfTest,
    [string]$SapDir,
    [switch]$Detail
)
$ErrorActionPreference = "Stop"
# the console report (scripts\lib\Console.ps1): Say, Write-Step, Result, Fail. For a program nothing changes: the
# layout's calls do nothing in the plain form
. (Join-Path (Join-Path (Split-Path -Parent $PSScriptRoot) "lib") "Console.ps1")
if ($Detail) { $script:ShowWork = $true; $env:PLUTO_DETAIL = "1" }
$script:NoteTitle = "SAP2000"
function Innermost($err) { $e = $err.Exception; while ($e.InnerException) { $e = $e.InnerException }; return $e.Message }
function Full([string]$p) { [IO.Path]::GetFullPath($p) }
# the run's name (its title): what it is asked to do
$what = @()
if ($SelfTest) { $what += "self test" }
if ($Open) { $what += "open" }
if ($Run -or $RunOnCopy -or $RunIfNeeded) { $what += "analysis" }
if ($Tables) { $what += "tables" }
if ($Results) { $what += "results" }
if ($Export) { $what += "export" }
Start-Run ("SAP2000" + $(if ($what.Count) { ": " + ($what -join ", ") } else { "" })) $(if ($Open) { [IO.Path]::GetDirectoryName((Full $Open)) } else { (Get-Location).Path }) ""
# SAP's API, and SAP itself, attached to or started. For a person a failure is the block STOPPED; for a program it
# runs bare, and an error is the error it always was
$out = [ordered]@{}
if ($script:Tidy) {
    try {
        Begin-Step "SAP2000"
        Write-Wait "SAP2000 ..."
        . (Join-Path $PSScriptRoot "Import-SapApi.ps1")
        if ($NewInstance) { $sap = [SapSession]::NewInstance($SapExe) } else { $sap = [SapSession]::AttachOrStart($SapExe, $false) }
        Clear-Wait
    } catch { Fail (Innermost $_) }
}
else {
    . (Join-Path $PSScriptRoot "Import-SapApi.ps1")
    if ($NewInstance) { $sap = [SapSession]::NewInstance($SapExe) } else { $sap = [SapSession]::AttachOrStart($SapExe, $false) }
}
$out.version = $sap.Version()
$out.started = $sap.Started
Say "sap" ("SAP2000 {0} ({1})" -f $out.version, $(if ($sap.Started) { "started $SapExe" } else { "attached to the running instance" }))
Write-Step "SAP2000" ("{0}, {1}" -f $out.version, $(if ($sap.Started) { "started for this run" } else { "the running instance" })) "ok"
# the steps, and SAP closed at their end whatever happens (what they set stays theirs: only $out is read afterwards)
function Invoke-Steps {
try {
    if ($SelfTest) {
        $null = New-Item -ItemType Directory -Force $SelfTest
        $s2k = Join-Path (Full $SelfTest) "beam.s2k"
        [SapSession]::WriteTestBeamS2k($s2k, $out.version, 20.0, 10.0)
        $Open = $s2k; $Run = $true; $Results = Join-Path (Full $SelfTest) "results.s2k"
    }
    if ($Open) {
        Begin-Step "Model"
        Write-Wait "SAP2000 is opening the file ..."
        $stampLine = ""
        if ($Stamp) {
            $out.held = $sap.OpenStamped((Full $Open), -not $NoSaveSdb)
            if ($sap.Restamped) { $out.restamped = $sap.Restamped; Say "stamp" ("{0}: imported as a copy stamped for this SAP ({1})" -f (Full $Open), $sap.Restamped); $stampLine = "imported as a copy stamped for this SAP ({0})" -f $sap.Restamped }
        } else { $out.held = $sap.Open((Full $Open), -not $NoSaveSdb) }
        Clear-Wait
        $c = $sap.Counts()
        $out.counts = @{ joints = $c[0]; areas = $c[1]; frames = $c[2]; links = $c[3] }
        $out.groups = @($sap.Groups())
        Say "open" ("{0}  ({1} joints, {2} areas, {3} frames, {4} links; groups {5})  ({6:0}s)" -f $out.held, $c[0], $c[1], $c[2], $c[3], ($out.groups -join ", "), $sap.OpenSeconds)
        Write-Step "Model" ("open  {0}: {1} joints, {2} areas, {3} frames, {4} links" -f [IO.Path]::GetFileName($out.held), $c[0], $c[1], $c[2], $c[3]) "ok" @($stampLine, ("groups: " + ($out.groups -join ", ")))
    }
    $held = $sap.ModelPath()
    if (-not $held) { throw "SAP holds no model: pass -Open <file>." }
    $out.units = $sap.Units()
    $base = $null
    if ($Export) {
        $base = Full $Export
        if (Test-Path $base -PathType Container) { $base = Join-Path $base ([IO.Path]::GetFileNameWithoutExtension($held) -replace ' ', '_') }
        $null = New-Item -ItemType Directory -Force (Split-Path $base)
        Open-RunLog $base                         # (the working lines' log, beside what -Export writes)
    }
    if ($RunOnCopy -eq "auto") {
        if (-not $base) { throw "-RunOnCopy auto needs -Export." }
        $RunOnCopy = "$base.sdb"
    }
    if ($AreaAxes) {
        $n = $sap.WriteAreaLocal1((Full $AreaAxes))
        Say "axes" "$n areas -> $AreaAxes"
        Write-Step "Area axes" ("written  {0}: local 1 of {1} areas" -f [IO.Path]::GetFileName($AreaAxes), $n) "ok"
    }
    if ($RunIfNeeded) { $needRun = -not $sap.AllCasesFinished() } else { $needRun = $Run -or [bool]$RunOnCopy }
    if ($needRun) {
        Begin-Step "Analysis"
        Write-Wait "SAP2000 is running the analysis ..."
        if ($RunOnCopy) { $ran = $sap.RunOnCopy((Full $RunOnCopy)); Clear-Wait; Say "run" $ran; Write-Step "Analysis" ("run on a copy  " + $ran) "ok" }
        else { $secs = $sap.Run(); Clear-Wait; Say "run" ("cases {0}  ({1:0.0}s)" -f ($sap.LoadCases() -join ", "), $secs); Write-Step "Analysis" ("run  {0:0} s: cases {1}" -f $secs, ($sap.LoadCases() -join ", ")) "ok" }
    }
    elseif ($RunIfNeeded) { Write-Step "Analysis" "up to date: every case has its results" "same" }
    $out.cases = @($sap.LoadCases())
    if ($Tables) {
        if (-not $TablesOut) { throw "-Tables needs -TablesOut <s2k>." }
        $counts = $sap.WriteTablesS2k((Full $TablesOut), ($Tables -split ";"))
        Say "tables" ("{0}  ({1})" -f $TablesOut, (($counts.Keys | ForEach-Object { "$_ $($counts[$_])" }) -join ", "))
        Write-Step "Tables" ("written  {0}" -f [IO.Path]::GetFileName($TablesOut)) "ok" @((($counts.Keys | ForEach-Object { "$_ $($counts[$_])" }) -join ", "))
    }
    if ($Results) {
        $counts = $sap.WriteResultsS2k((Full $Results), $null, [bool]$FinalOnly, "Run-Sap.ps1")
        Say "results" ("{0}  ({1})" -f $Results, (($counts.Keys | ForEach-Object { "$_ $($counts[$_])" }) -join ", "))
        Write-Step "Results" ("written  {0}" -f [IO.Path]::GetFileName($Results)) "ok" @((($counts.Keys | ForEach-Object { "$_ $($counts[$_])" }) -join ", "))
        $out.results = Full $Results
    }
    if ($Export) {
        Begin-Step "Export"
        $mesh = [SapExport]::BuildMesh($sap)
        Say "mesh" $mesh.Summary()
        $modelS2k = "$base.model.s2k"
        [IO.File]::WriteAllText($modelS2k, [SapExport]::ModelS2k($sap, $mesh))
        [IO.File]::WriteAllText("$base.labels.csv", [SapExport]::LabelsCsv($mesh))
        $resS2k = $null
        if (-not $NoResults) {
            $resS2k = "$base.results.s2k"
            $counts = $sap.WriteResultsS2k($resS2k, $mesh, [bool]$FinalOnly, "Run-Sap.ps1 -Export")
            Say "results" ((($counts.Keys | ForEach-Object { "$_ $($counts[$_])" }) -join ", ") + ("  ({0} MB)" -f [int]((Get-Item $resS2k).Length / 1MB)))
        }
        $out.model = $modelS2k; $out.resultsS2k = $resS2k
        Write-Step "Export" ("written  {0}{1}" -f [IO.Path]::GetFileName($modelS2k), $(if ($resS2k) { " + " + [IO.Path]::GetFileName($resS2k) } else { "" })) "ok" @([string]$mesh.Summary())
        if (-not $NoViewerFile) {
            if (-not $ModelId) { $ModelId = "sap/" + ([IO.Path]::GetFileNameWithoutExtension($held) -replace ' ', '_') }
            . (Join-Path (Split-Path $PSScriptRoot) "lib\Config.ps1")
            $r = [SapToPluto]::Export($modelS2k, $resS2k, $base, $ModelId, [bool]$Cylindrical)
            foreach ($line in ($r.Summary() -split "`r?`n")) { if ($line.Trim()) { Say "export" $line } }
            $out.bin = "$base.bin"; $out.features = "$base.features.json"
            Write-Step "Viewer files" ("written  {0} + {1}" -f [IO.Path]::GetFileName($out.bin), [IO.Path]::GetFileName($out.features)) "ok"
        }
    }
    if ($SelfTest) {
        $v = 0.0; $m = 0.0
        foreach ($l in (Get-Content $Results)) {
            if ($l -match "^\s+Frame=\S+ .*\sV2=(\S+)\s.*\sM3=(\S+)") {
                $v = [Math]::Max($v, [Math]::Abs([double]::Parse($Matches[1], [Globalization.CultureInfo]::InvariantCulture)))
                $m = [Math]::Max($m, [Math]::Abs([double]::Parse($Matches[2], [Globalization.CultureInfo]::InvariantCulture)))
            }
        }
        $out.selfTest = ([Math]::Abs($v - 5) -lt 1e-6) -and ([Math]::Abs($m - 50) -lt 1e-6)
        Say "test" ("max |V2| {0} kip, max |M3| {1} kip-ft (expected 5, 50): {2}" -f $v, $m, $(if ($out.selfTest) { "OK" } else { "FAILED" }))
        Write-Step "Self test" ("max |V2| {0} kip, max |M3| {1} kip-ft (expected 5, 50): {2}" -f $v, $m, $(if ($out.selfTest) { "OK" } else { "FAILED" })) $(if ($out.selfTest) { "ok" } else { "stop" })
        if (-not $out.selfTest) { throw "self test failed" }
    }
    foreach ($w in $sap.Warnings) { Say "warn" $w }
    if (@($sap.Warnings).Count -gt 0) { Write-Step "Warnings" ("{0} from SAP2000" -f @($sap.Warnings).Count) "wait" }
} finally {
    Clear-Wait
    if (-not $KeepOpen) { $sap.Close() }
}
}
# for a person a failure is the block STOPPED (SAP closed first, by the steps' own end); for a program the steps run
# bare, and an error is the error it always was (no RESULT line, exit code 1)
if ($script:Tidy) { try { Invoke-Steps } catch { Fail (Innermost $_) } }
else { Invoke-Steps }
if ($KeepOpen) { Add-Tell "SAP2000 is left open with the model." }
Result (ConvertTo-Json $out -Compress -Depth 4) "SAP2000 done"

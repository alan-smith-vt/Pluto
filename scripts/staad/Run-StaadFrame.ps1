# The STAAD.Pro frame runner: a STAAD frame model's output file (.anl) -> a Pluto viewer model, <base>.bin +
# <base>.features.json, through StaadToPluto (scripts\arms\StaadToPluto.cs: AnlFrameReader + RawViewerWriter +
# FeaturesSidecar). Windows PowerShell 5.1; no Python, no STAAD.Pro needed. vault\arms\staad-frame-to-viewer.md.
# Steps, in this order:
#
#   check    -Anl must exist; the output base must lie OUTSIDE this repo -- project outputs never land in Pluto, so an
#            output inside it (the default beside an .anl kept in the repo included) is refused before anything loads
#   load     the C# batch: scripts\lib\Config.ps1 (one Add-Type of scripts\lib + scripts\arms)
#   export   StaadToPluto: the members (STAAD's local axes, BETA turned; releases; offsets across the member), their
#            sections (SAP's section library by name, else fitted to STAAD's PRINT MEMBER PROPERTIES, PRIS as given),
#            the supports (sidecar items the viewer draws as support symbols). Per load case, what the file printed:
#            member end forces (the force inside the member at each end), joint displacements (the deformed shape),
#            support reactions (they colour the support symbols) and code check ratios. A CHECK CODE under a LOAD LIST
#            of one case goes into that case; any other is an entry of its own (each member's governing ratio and
#            case). A model the reader cannot hold exactly is refused, every problem named. A previous
#            <base>.features.json is merged: colour / visibility edits, hand-made groups and section cuts survive.
#
# What to print in the .std for a full view: PRINT MEMBER PROPERTIES (sections without SAP's library), PRINT MEMBER
# FORCES, PRINT JOINT DISPLACEMENTS, PRINT SUPPORT REACTIONS, and for code ratios per case one LOAD LIST <case> +
# CHECK CODE per case (a CHECK CODE under several cases prints only each member's governing one).
#
# -Out <base>: writes <base>.bin + <base>.features.json. Default: beside the .anl, same name with spaces ->
#   underscores. An existing folder, or any path ending in \ or /, means <folder>\<name>; a trailing .bin is dropped.
# -ModelId: id written to the binary and the sidecar (default staad/<name>).
# -SapLibrary: SAP2000's section library folder (default: the newest SAP2000 installed, ...\Property Libraries\Sections).
#
# -Detail: the report for a person with its working lines on the screen as well.
#
# The console report (scripts\lib\Console.ps1; vault\arms\runner-console.md) has two forms:
#   tidy    for a person at a console (2026-12-30): a title, one numbered line a step (STAAD's output read, the viewer
#           files) with its warnings under it, and a closing block, DONE or STOPPED, with the notes and what to do
#           next. The working lines go to <base>.build.log, and to the screen as well with -Detail.
#   plain   for a program reading the output (redirected or piped), as it always was: every line of progress starts
#           with "[step]"; the last line is "RESULT {json}" (machine-readable: bin, features, load cases, counts,
#           warnings, notes); a file that is not there or cannot be held ends the run with an error and exit code 1.
# Open the .bin TOGETHER with the .features.json in the viewer (drop both files, or
# viewer\index.html?bin=<url>&features=<url>): the groups and the support symbols live in the sidecar.
#   powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File scripts\staad\Run-StaadFrame.ps1 -Anl "<project dir>\frame.anl" -Out "<project dir>\viewer\frame"
param(
    [Parameter(Mandatory = $true)][string]$Anl,
    [string]$Out,
    [string]$ModelId,
    [string]$SapLibrary,
    [switch]$Detail
)
$ErrorActionPreference = "Stop"
# the console report (scripts\lib\Console.ps1): Say, Write-Step, Result, Fail
. (Join-Path (Join-Path (Split-Path -Parent $PSScriptRoot) "lib") "Console.ps1")
if ($Detail) { $script:ShowWork = $true; $env:PLUTO_DETAIL = "1" }
$script:NoteTitle = "reading STAAD's output"
function Innermost($err) { $e = $err.Exception; while ($e.InnerException) { $e = $e.InnerException }; return $e.Message }
# a file that is not there, an output inside the repo: for a person the word STOPPED and why; for a program the error
# it always was
function Stop-Here([string]$msg) { if ($script:Tidy) { Fail $msg } else { throw $msg } }

# ---- check: arguments and the output location, before the C# batch loads ----
if (-not (Test-Path -LiteralPath $Anl -PathType Leaf)) { Stop-Here "Run-StaadFrame: .anl not found: $Anl" }
$anlPath = (Resolve-Path -LiteralPath $Anl).ProviderPath
$libPath = $null
if ($SapLibrary) {
    if (-not (Test-Path -LiteralPath $SapLibrary -PathType Container)) { Stop-Here "Run-StaadFrame: -SapLibrary is not a folder: $SapLibrary" }
    $libPath = (Resolve-Path -LiteralPath $SapLibrary).ProviderPath
}
$jobName = [IO.Path]::GetFileNameWithoutExtension($anlPath) -replace ' ', '_'
if ($Out) {
    $outBase = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out)
    # a folder: one that exists, or any -Out ending in a separator (a new folder, created below)
    if (($Out -match '[\\/]$') -or (Test-Path -LiteralPath $outBase -PathType Container)) { $outBase = [IO.Path]::Combine($outBase, $jobName) }
    elseif ($outBase -match '\.bin$') { $outBase = $outBase.Substring(0, $outBase.Length - 4) }
} else {
    $outBase = [IO.Path]::Combine([IO.Path]::GetDirectoryName($anlPath), $jobName)
}
$outBase = [IO.Path]::GetFullPath($outBase)
$repoRoot = (Resolve-Path -LiteralPath (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))).ProviderPath.TrimEnd('\', '/')
$inRepo = $outBase.Equals($repoRoot, [StringComparison]::OrdinalIgnoreCase) -or $outBase.StartsWith($repoRoot + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)
if ($inRepo) {
    Stop-Here ("Run-StaadFrame: refusing to write {0}.bin inside the Pluto repo ({1}): project outputs never land in Pluto. Pass -Out <project dir>\<name>." -f $outBase, $repoRoot)
}
if (-not $ModelId) { $ModelId = "staad/" + $jobName }
$outDir = [IO.Path]::GetDirectoryName($outBase)
if ($outDir) { $null = [IO.Directory]::CreateDirectory($outDir) }   # literal path ([ ] are not wildcards here)
Set-ReportDirs $outBase $anlPath
Start-Run "STAAD's results" $outDir $outBase
Say "check" ("{0} -> {1}.bin + .features.json (model id {2})" -f $anlPath, $outBase, $ModelId)

# ---- load: the C# batch ----
$sw = [Diagnostics.Stopwatch]::StartNew()
Write-Wait "compiling Pluto's code ..."
if ($env:PLUTO_DLL) { Add-Type -Path $env:PLUTO_DLL; Say "load" ("{0} (PLUTO_DLL: a prebuilt assembly, for development)" -f $env:PLUTO_DLL) }
else {
    . (Join-Path (Join-Path (Split-Path -Parent $PSScriptRoot) "lib") "Config.ps1")
    Say "load" ("scripts\lib + scripts\arms compiled ({0:0.0}s)" -f $sw.Elapsed.TotalSeconds)
}
Clear-Wait

# ---- export ----
$sw.Reset(); $sw.Start()
Begin-Step "STAAD output"
if ($script:Tidy -and $script:Laid) {
    # for a person: the reader draws its progress on the console itself, a bar per section; a wait is said in its
    # place, and what else it prints goes with the working lines. A failure is the block STOPPED, what the reader
    # could not hold as its list
    $conOut = [Console]::Out; $conErr = [Console]::Error
    Write-Wait "reading STAAD's output ..."
    $conTook = New-Object IO.StringWriter; [Console]::SetOut($conTook); [Console]::SetError($conTook)
    try {
        try { $r = [StaadToPluto]::Export($anlPath, $outBase, $ModelId, $libPath) }
        finally {
            [Console]::SetOut($conOut); [Console]::SetError($conErr)
            Clear-Wait
            foreach ($l in ($conTook.ToString() -split "[`r`n]+")) { if ($l.Trim() -and $l -notmatch '^\s*\[[# ]*\]') { Say "read" $l.Trim() } }
        }
    } catch {
        $msg = (Innermost $_) -replace '^StaadToPluto: ', ''
        if ($msg -match '^(.*?\(\d+ error\(s\)\)): (.*)$') { $head = $Matches[1]; foreach ($it in ($Matches[2] -split ' \| ')) { Hold-Item $it }; Fail ($head + ", listed below") }
        Fail $msg
    }
}
else { $r = [StaadToPluto]::Export($anlPath, $outBase, $ModelId, $libPath) }      # (for a program: as it always ran)
foreach ($line in ($r.Summary() -split "`r?`n")) { if ($line.Trim()) { Say "export" $line } }
Say "export" ("done ({0:0.0}s)" -f $sw.Elapsed.TotalSeconds)
foreach ($n in $r.Notes) { Say "note" $n }
foreach ($w in $r.Warnings) { Say "warn" $w }
# the steps: what STAAD's output gave (its warnings under it), the viewer's files
Write-StepFrom "STAAD output" "read" ((@($r.Summary() -split "`r?`n") | Where-Object { $_ -notmatch '^\s*(bin|features)\s+->' }) -join "`n") "ok"
Write-Step "Viewer files" ("written  {0} + {1}" -f [IO.Path]::GetFileName($r.BinPath), [IO.Path]::GetFileName($r.SidecarPath)) "ok"
Say "open" ("{0} TOGETHER with {1} in the viewer (drop both, or index.html?bin=<url>&features=<url>): the groups and the support symbols live in the .features.json" -f $r.BinPath, $r.SidecarPath)
Add-Next ("Open {0} TOGETHER with {1} in Pluto's viewer (viewer\index.html: Choose files, both at once)." -f [IO.Path]::GetFileName($r.BinPath), [IO.Path]::GetFileName($r.SidecarPath))
Result ($r.ToJson()) "2 files written" (", {0:0.0} s" -f $sw.Elapsed.TotalSeconds)

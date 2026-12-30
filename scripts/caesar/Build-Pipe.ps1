# The pipe model runner: one pipe model in, the files you choose out. Windows PowerShell 5.1; no Python, no CAESAR
# II needed.
#   in    -In <file> (alias -Config):
#           .xlsx       a pipe model workbook (PipeWorkbook: written by -Xlsx or -NewWorkbook, edited in Excel; the
#                       report lists every edit against the model it was written from)
#           .toml       a parametric config (PipeBuilder: runs, bends, branches, components, supports by type or DOF,
#                       ties, SIFs, temperatures / delta T, pressures, forces, imposed displacements, uniform loads,
#                       wind; every key: scripts\caesar\examples\pipe-example.toml)
#           .cii        an existing CAESAR II job (CaesarPipeImport: everything the model does not edit -- hangers,
#                       nozzles, allowables, node names, offsets, units, options -- is carried as written; every
#                       import checks that writing it back gives the source identically, and says so)
#           .pipe.json  a model saved with -Json
#   out   -Cii      <base>.cii, the CAESAR II neutral file (+ <base>.nodes.csv for a .toml: node numbers by position).
#                   The default for a .toml when no output is chosen. Never written over the input file. What it holds
#                   that no CAESAR-written file has shown yet (a restraint code from CAESAR's documentation) is listed
#                   as "[notice ]" lines: check those in CAESAR after the import. An existing <base>.cii is replaced
#                   only when this runner wrote it, or it is the model's own source, or nothing would change in it;
#                   otherwise (CAESAR or someone changed it) -Force is needed. The report says whether the model is
#                   the one you previewed ("[review ]"). The model's checks follow ("[checks ]": the errors CAESAR's
#                   error checker stops on and the warnings, as the viewer's Checks panel lists them).
#         -Xlsx     <base>.xlsx, the model as a workbook to edit (never written over the input), with its launcher beside
#                   it that the Start sheet links to: "<base>.cmd", this runner's menu (-Menu); -NewWorkbook and
#                   -Refresh write it too (PipeWorkbookRun). One launcher is written, where there were two until
#                   2026-12-29 ("<base> - preview.cmd" and "<base> - cii.cmd"): those are neither written nor deleted.
#                   A file of the menu's name that this runner did not write is left as it is, and said.
#                   An existing <base>.xlsx this runner wrote and nobody has saved since (the stamp says so) is
#                   replaced; one with edits asks first ("Overwrite the workbook?", Keep by default), the old one kept
#                   as <base>.xlsx.bak. With no one to ask (-NonInteractive), the run stops: -Force replaces it (with
#                   the .bak), -Out writes elsewhere.
#         -Json     <base>.pipe.json, the whole model (PipeModelJson; exact)
#         -Preview  <base>.bin + <base>.features.json for the viewer, built from the model in memory (what
#                   Run-Caesar.ps1 makes of the .cii): look before CAESAR does. Written to temporary names and moved
#                   into place, so a viewer reloading them never sees half a file.
#         -View     -Preview's two files, then Pluto's viewer with that model loaded. A page opened as a file may not
#                   read the files beside it, so this runner serves them, to this machine only: the repo's viewer\
#                   folder and the model's two files at http://localhost:<a free port>/ (System.Net.HttpListener), the
#                   default browser opened at index.html?bin=model/<base>.bin&features=model/<base>.features.json.
#                   It serves until Enter is pressed in its window, then stops; the viewer's Reload and Auto-reload
#                   work while it serves. With a pipe workbook (-In <name>.xlsx) it follows the workbook meanwhile:
#                   every save writes the viewer's two files again (those two only: no .cii or workbook), and the
#                   viewer, opened with Auto-reload on (&auto=1 in its address), reads them again by itself. A save
#                   that does not build is said in this window; the viewer keeps the model of the last save that did.
#                   Where the listener cannot start (access denied, the port taken) it says so in one line, opens
#                   viewer\index.html as a file and the model's folder, and says which two files to choose there.
#                   Not with -Watch (it follows the workbook itself). The frame workbook's -View, the same code
#                   (scripts\lib\WorkbookRun.ps1).
#                   -NoOpen: nothing is opened (no browser, no folder); the address is said, and served all the same.
#                   For a test: -ViewSeconds <n> stops serving after n seconds (with no window to press Enter in, 60
#                   by default) and -ViewPort <n> takes that port, not a free one.
#                     ... -File scripts\caesar\Build-Pipe.ps1 -In "<project dir>\line.xlsx" -View
#         -Compare <file>  the model against another (.cii, .toml, .xlsx or .pipe.json) by meaning: elements, node
#                   positions (CAESAR's rules), restraints, SIFs, loads, carried data -- e.g. CAESAR's own re-export
#   -Menu           -In <x>.xlsx: the workbook's menu, what its launcher "<x>.cmd" runs. It asks for a number until Q:
#                     1  Write the CAESAR II file             -Cii -Preview
#                     2  Write the viewer files               -Preview
#                     3  View the model in 3D                 -View
#                     4  CAESAR's results                     Run-Caesar.ps1 -Neutral <base>.cii -Menu: the results'
#                                                             own menu (their viewer files, the viewer, their list)
#                     Q  Quit
#                   (laid out as CalcFlow's menu: each choice with what it does; a step closes with its own block,
#                   and the menu waits for Enter before it comes back)
#                   Each choice is this runner again in a process of its own, with that step's switches and the menu's
#                   -In and -Out (and -ModelId, -Force, -NoOpen, -ViewSeconds, -ViewPort when given): its report shows
#                   in the window, and the menu says how it ended (its exit code) and comes back. Q, or the end of a
#                   piped input, ends the menu with exit code 0. With the output piped, RESULT {"kind":"menu" ...}
#                   lists the steps run and their exit codes.
#   -Launchers      -In <x>.xlsx: the workbook's launcher (its menu) written again, the workbook itself left as it is
#                   (a folder that moved, a launcher deleted).
#   -Watch          keep running: rebuild the chosen outputs (default -Preview) every time the input is saved; an
#                   input that does not build is reported and the last good outputs stay. Ctrl+C stops.
#   -NewWorkbook    start a model: -Out <base> gets <base>.xlsx, a small template (two legs, a bend, two anchors and a
#                   rest) to edit; with -Seed, the CAESAR job's settings (English units only); an existing workbook
#                   as for -Xlsx
#   -Refresh        -In <workbook>.xlsx only: the workbook in this version's layout, written over itself. It is read
#                   first (edits included; a workbook that does not read is left as it was) and then replaced in one
#                   step, the previous file kept beside it as <workbook>.xlsx.bak. What was typed stays as typed:
#                   formulas (live node numbers, worked-out deltas), entries such as a bend radius "LR", blanks, your
#                   own columns (after Pluto's) and sheets (values and formulas); formatting of your own is only in
#                   the .bak. Its launcher is written again too (a workbook of before 2026-12-29 gets the menu).
#   -Seed <.cii>    a .toml model (or -NewWorkbook) takes that CAESAR job's settings: VERSION lines, UNITS (English
#                   only), execution options, first allowables block
#   -Set "a=1;b=2"  overrides [parameters] of a .toml
#   -Force          replace a .cii this runner did not write (see -Cii), or a workbook with edits (see -Xlsx)
#   -Out <base>     default beside the input, same name with spaces -> underscores; an existing folder or a path
#                   ending in \ or / means <folder>\<name>; a trailing .cii / .xlsx is dropped. Outputs inside this
#                   repo are refused: project outputs never land in Pluto.
#   -ModelId        the viewer model id with -Preview (default pipe/<name>)
#   -Detail         the tidy report with its working lines on the screen as well (they are in the log either way)
# Beside the outputs, <base>.build.json records what was written from what (file and model fingerprints): it is how
# the runner knows its own .cii and the model you previewed.
#
# The console report (scripts\lib\Console.ps1) has two forms:
#   tidy    for a person at a console, laid out as CalcFlow's is (2026-12-30): a title; one numbered line a step (the
#           input read, each file written, the checks, the viewer) with its warnings under it; and a closing block,
#           DONE or STOPPED, with what is wrong item by item (a workbook's cells), the notes, and what to do next. The
#           working lines (those of the plain form) go to <base>.build.log beside the outputs, and to the screen as
#           well with -Detail. A save built again (-Watch, -View) is a short block of its own.
#   plain   for a program reading the output (redirected or piped): one line per message, "[step   ] text", and a last
#           line "RESULT {json}" ({"error": "..."} with exit code 1 when the input does not build or a file cannot be
#           written; with -Watch, one RESULT line per build)
# PLUTO_CONSOLE=plain or =tidy forces one.
#   powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File scripts\caesar\Build-Pipe.ps1 -In "<project dir>\line.toml" -Out "<project dir>\line" -Preview
#   powershell.exe ... -File scripts\caesar\Build-Pipe.ps1 -In "<project dir>\job.cii" -Xlsx            (then edit job.xlsx in Excel)
#   powershell.exe ... -File scripts\caesar\Build-Pipe.ps1 -In "<project dir>\job.xlsx" -Out "<project dir>\job_v2" -Preview -Watch
#   powershell.exe ... -File scripts\caesar\Build-Pipe.ps1 -In "<project dir>\job.xlsx" -Out "<project dir>\job_v2" -Cii
#   powershell.exe ... -File scripts\caesar\Build-Pipe.ps1 -NewWorkbook -Out "<project dir>\new_line"
#   powershell.exe ... -File scripts\caesar\Build-Pipe.ps1 -In "<project dir>\job.xlsx" -Refresh            (the latest layout, in place)
param(
    [Alias('Config')][string]$In,
    [string]$Out,
    [string]$Set,
    [switch]$Cii,
    [switch]$Xlsx,
    [switch]$Json,
    [switch]$Preview,
    [string]$Compare,
    [switch]$Watch,
    [switch]$NewWorkbook,
    [switch]$Refresh,
    [string]$Seed,
    [switch]$Force,
    [string]$ModelId,
    [switch]$Launchers,
    [switch]$Menu,
    [switch]$View,
    [switch]$NoOpen,
    [int]$ViewSeconds = 0,
    [int]$ViewPort = 0,
    [switch]$Detail
)
$ErrorActionPreference = "Stop"
# the console report (scripts\lib\Console.ps1): Say, Lines, Head, Result, Summary, Fail, Q; this runner's own steps
. (Join-Path (Join-Path (Split-Path -Parent $PSScriptRoot) "lib") "Console.ps1")
# what the workbook runners share (scripts\lib\WorkbookRun.ps1): Write-Menu, Run-Menu, Show-Viewer
. (Join-Path (Join-Path (Split-Path -Parent $PSScriptRoot) "lib") "WorkbookRun.ps1")
$script:MenuWhat = "CAESAR II, the 3D viewer"
if ($Detail) { $script:ShowWork = $true; $env:PLUTO_DETAIL = "1" }
$script:NoteTitle = "in the .cii, to check in CAESAR after the import"
$script:Tags["checks"] = @("checks", "", "checks"); $script:Tags["review"] = @("review", "", "checks")
$script:Tags["preview"] = @("preview", "", "out"); $script:Tags["open"] = @("open", "", "out")
function Full([string]$p) { return (Resolve-Path -LiteralPath $p).ProviderPath }
function Sha([byte[]]$b) { $h = [Security.Cryptography.SHA256]::Create(); try { return (($h.ComputeHash($b) | ForEach-Object { $_.ToString("x2") }) -join "") } finally { $h.Dispose() } }
function FileSha([string]$p) { $fs = New-Object IO.FileStream($p, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete)); try { $h = [Security.Cryptography.SHA256]::Create(); return (($h.ComputeHash($fs) | ForEach-Object { $_.ToString("x2") }) -join "") } finally { $fs.Dispose() } }

# an existing workbook may be replaced when this runner wrote it and nobody has saved it since (the stamp's xlsx part
# holds its fingerprint); otherwise writing it again would lose the edits made in it, so ask first, the old one kept as
# <name>.xlsx.bak. With no one to ask (-NonInteractive, input redirected), -Force replaces it and -Out writes elsewhere.
# Returns "write", "backup" (keep the old one as .bak, then write), "force" (the same, by -Force: the caller says so,
# with $script:workbookWhy) or "keep". It writes nothing to the output: a caller captures its value
function Confirm-Workbook([string]$file, [string]$stamp) {
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { return "write" }
    $st = $null
    if ($stamp -and (Test-Path -LiteralPath $stamp -PathType Leaf)) { try { $st = Get-Content -LiteralPath $stamp -Raw | ConvertFrom-Json } catch { } }
    if ($st -and $st.xlsx -and $st.xlsx.sha256 -eq (FileSha $file)) { return "write" }
    $saved = (Get-Item -LiteralPath $file).LastWriteTime.ToString("yyyy-MM-dd HH:mm")
    $why = $(if ($st -and $st.xlsx) { "was saved after this runner wrote it" } else { "was not written by this runner" }) + " (last saved " + $saved + ")"
    $bak = [IO.Path]::GetFileName($file) + ".bak"
    if ($Force) { $script:workbookWhy = $why; return "force" }
    $c = -1
    if (-not [Console]::IsInputRedirected) {
        $choices = [Management.Automation.Host.ChoiceDescription[]]@(
            (New-Object Management.Automation.Host.ChoiceDescription "&Overwrite", ("Write the new workbook; the old one is kept as " + $bak)),
            (New-Object Management.Automation.Host.ChoiceDescription "&Keep", "Keep the workbook as it is: nothing is written over it"))
        $ask = "{0} {1}. Overwriting it loses the edits made in it; the old one is kept as {2}." -f $file, $why, $bak
        try { $c = $Host.UI.PromptForChoice("Overwrite the workbook?", $ask, $choices, 1) } catch { $c = -1 }
    }
    if ($c -eq 0) { return "backup" }
    if ($c -eq 1) { return "keep" }
    throw ("{0} {1}: overwriting it would lose the edits made in it. Run without -NonInteractive to be asked, add -Force to replace it (the old one is kept as {2}), or write elsewhere with -Out." -f $file, $why, $bak)
}

# the stamp's xlsx part: the fingerprint of the workbook just written, so the next run knows whether anyone saved it since
function Set-StampXlsx([string]$file, [string]$stamp, [string]$format, [string]$when) {
    $o = $null
    if (Test-Path -LiteralPath $stamp -PathType Leaf) { try { $o = Get-Content -LiteralPath $stamp -Raw | ConvertFrom-Json } catch { } }
    if (-not $o) { $o = New-Object PSObject -Property @{ format = $format } }
    $part = New-Object PSObject -Property @{ sha256 = (FileSha $file); written = $when }
    if ($o.PSObject.Properties["xlsx"]) { $o.xlsx = $part } else { $o | Add-Member -NotePropertyName xlsx -NotePropertyValue $part }
    [IO.File]::WriteAllText($stamp, (ConvertTo-Json -InputObject $o -Depth 6 -Compress), (New-Object Text.UTF8Encoding($false)))
}

# ---- check: arguments and the output location, before the C# batch loads ----
if ($NewWorkbook) {
    if ($In) { Fail "Build-Pipe: -NewWorkbook starts a model from the template: give -Out <base>, not -In" }
    if (-not $Out) { Fail "Build-Pipe: -NewWorkbook needs -Out <project dir>\<name> (the workbook is <name>.xlsx)" }
    if ($Cii -or $Json -or $Preview -or $Xlsx -or $Compare -or $Watch -or $Set -or $Menu -or $View -or $Launchers) { Fail "Build-Pipe: -NewWorkbook writes the workbook only; edit it, then run -In <name>.xlsx" }
    $kind = "new"; $inPath = $null; $jobName = ([IO.Path]::GetFileName(($Out.TrimEnd('\', '/') -replace '\.xlsx$', ''))) -replace ' ', '_'
} else {
    if (-not $In) { Fail "Build-Pipe: give -In <.xlsx | .toml | .cii | .pipe.json>, or -NewWorkbook -Out <base>" }
    if (-not (Test-Path -LiteralPath $In -PathType Leaf)) { Fail "Build-Pipe: input not found: $In" }
    $inPath = Full $In
    $ext = [IO.Path]::GetExtension($inPath).ToLowerInvariant()
    if ($inPath.ToLowerInvariant().EndsWith(".pipe.json")) { $kind = "json" }
    elseif ($ext -eq ".toml") { $kind = "toml" }
    elseif ($ext -eq ".cii") { $kind = "cii" }
    elseif ($ext -eq ".xlsx") { $kind = "xlsx" }
    else { Fail ("Build-Pipe: {0}: give a .xlsx workbook, a .toml config, a CAESAR .cii or a .pipe.json model" -f $inPath) }
    if ($Set -and $kind -ne "toml") { Fail "Build-Pipe: -Set overrides [parameters] of a .toml config" }
    if ($Seed -and $kind -ne "toml") { Fail "Build-Pipe: -Seed gives a new (.toml or -NewWorkbook) model a CAESAR job's settings; a .cii, .xlsx or .pipe.json has its own" }
    $jobName = ([IO.Path]::GetFileName($inPath) -replace '\.pipe\.json$', '' -replace '\.[^.]+$', '') -replace ' ', '_'
}
if ($Menu) {
    if ($kind -ne "xlsx") { Fail "Build-Pipe: -Menu takes -In <pipe workbook>.xlsx" }
    if ($Cii -or $Xlsx -or $Json -or $Preview -or $View -or $Watch -or $Compare -or $Refresh -or $Launchers -or $Seed) { Fail "Build-Pipe: -Menu is the workbook's menu, and its choices are the steps: give it -In <workbook>.xlsx (and -Out) only" }
}
if ($Launchers) {
    if ($kind -ne "xlsx") { Fail "Build-Pipe: -Launchers takes -In <pipe workbook>.xlsx" }
    if ($Out -or $Cii -or $Xlsx -or $Json -or $Preview -or $View -or $Watch -or $Compare -or $Refresh -or $Seed) { Fail "Build-Pipe: -Launchers writes the workbook's launcher again and nothing else" }
}
if ($View) {
    if ($NewWorkbook -or $Refresh) { Fail "Build-Pipe: -View shows a model it builds: not with -NewWorkbook or -Refresh" }
    if ($Watch) { Fail "Build-Pipe: -View is not for -Watch: it follows the workbook itself while it serves the viewer (every save rebuilds the viewer's files). Leave -Watch out." }
    if ($ViewSeconds -lt 0 -or $ViewPort -lt 0 -or $ViewPort -gt 65535) { Fail "Build-Pipe: -ViewSeconds is a number of seconds, and -ViewPort a port (1 to 65535)" }
    $Preview = $true
}
if ($Refresh) {
    if ($kind -ne "xlsx") { Fail "Build-Pipe: -Refresh rewrites a workbook in this version's layout: give -In <workbook>.xlsx" }
    if ($Out -or $Cii -or $Json -or $Preview -or $Xlsx -or $Compare -or $Watch -or $Seed) { Fail "Build-Pipe: -Refresh writes the workbook over itself and nothing else; run the other outputs from the refreshed workbook" }
}
if ($Seed -and -not (Test-Path -LiteralPath $Seed -PathType Leaf)) { Fail "Build-Pipe: seed not found: $Seed" }
if ($Compare -and -not (Test-Path -LiteralPath $Compare -PathType Leaf)) { Fail "Build-Pipe: -Compare file not found: $Compare" }
if (-not ($Cii -or $Json -or $Preview -or $Compare -or $Xlsx) -and $kind -eq "toml") { $Cii = $true }   # a config builds a .cii unless told otherwise
if ($Watch -and -not ($Cii -or $Json -or $Preview -or $Xlsx)) { $Preview = $true }                        # watching: the preview, unless told otherwise
if ($Out) {
    $outBase = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out)
    # a folder: one that exists, or any -Out ending in a separator (a new folder, created below)
    if (($Out -match '[\\/]$') -or (Test-Path -LiteralPath $outBase -PathType Container)) { $outBase = [IO.Path]::Combine($outBase, $jobName) }
    elseif ($outBase -match '\.(cii|xlsx)$') { $outBase = $outBase.Substring(0, $outBase.LastIndexOf('.')) }
} else {
    $outBase = [IO.Path]::Combine([IO.Path]::GetDirectoryName($inPath), $jobName)
}
$outBase = [IO.Path]::GetFullPath($outBase)
$ciiFile = $outBase + ".cii"; $csvFile = $outBase + ".nodes.csv"; $jsonFile = $outBase + ".pipe.json"; $xlsxFile = $outBase + ".xlsx"; $stampFile = $outBase + ".build.json"
$binFile = $outBase + ".bin"; $scFile = $outBase + ".features.json"                          # the viewer's two files
if ($Refresh) { $outBase = $inPath.Substring(0, $inPath.Length - 5); $xlsxFile = $inPath }   # in place
$repoRoot = (Resolve-Path -LiteralPath (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))).ProviderPath.TrimEnd('\', '/')
if ($Cii -or $Json -or $Preview -or $Xlsx -or $NewWorkbook -or $Refresh -or $Menu -or $Launchers) {
    $inRepo = $outBase.Equals($repoRoot, [StringComparison]::OrdinalIgnoreCase) -or $outBase.StartsWith($repoRoot + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)
    if ($inRepo) { Fail ("Build-Pipe: refusing to write {0}.* inside the Pluto repo ({1}): project outputs never land in Pluto. Pass -Out <project dir>\<name>." -f $outBase, $repoRoot) }
    foreach ($pair in @(@($Cii, $ciiFile, "-Cii"), @($Json, $jsonFile, "-Json"), @($Xlsx, $xlsxFile, "-Xlsx"))) {
        if ($pair[0] -and $inPath -and $pair[1].Equals($inPath, [StringComparison]::OrdinalIgnoreCase)) { Fail ("Build-Pipe: {0} would write over the input {1}; pass -Out <another name>" -f $pair[2], $inPath) }
    }
    $outDir = [IO.Path]::GetDirectoryName($outBase)
    if ($outDir) { $null = [IO.Directory]::CreateDirectory($outDir) }   # literal path ([ ] are not wildcards here)
}
if (-not $ModelId) { $ModelId = "pipe/" + $jobName }

# ---- -Menu: the workbook's menu. Each choice is this runner again, in a process of its own (so nothing loads here) ----
if ($Menu) {
    $menuSteps = @(
        @("1", "Write the CAESAR II file", @("-Cii", "-Preview"), ("{0}.cii for CAESAR II, and the viewer files with it" -f [IO.Path]::GetFileName($outBase))),
        @("2", "Write the viewer files", @("-Preview"), ("{0}.bin and .features.json, for Pluto's viewer" -f [IO.Path]::GetFileName($outBase))),
        @("3", "View the model in 3D", @("-View"), "opens the viewer with it; each save then shows there"),
        # (CAESAR's results of the .cii this workbook writes: Run-Caesar.ps1's own menu, which keeps their list)
        @("4", "CAESAR's results", $null, ("once CAESAR has run {0}: its output in the viewer" -f [IO.Path]::GetFileName($ciiFile)), $null))
    # what the menu was given goes to every step
    $more = @()
    if ($PSBoundParameters.ContainsKey("ModelId")) { $more += @("-ModelId", $ModelId) }
    if ($Force) { $more += "-Force" }
    if ($NoOpen) { $more += "-NoOpen" }
    if ($ViewSeconds -gt 0) { $more += @("-ViewSeconds", [string]$ViewSeconds) }
    if ($ViewPort -gt 0) { $more += @("-ViewPort", [string]$ViewPort) }
    if ($Detail) { $more += "-Detail" }
    $resArgs = @("-Neutral", $ciiFile, "-Menu")
    if ($NoOpen) { $resArgs += "-NoOpen" }
    if ($ViewSeconds -gt 0) { $resArgs += @("-ViewSeconds", [string]$ViewSeconds) }
    if ($ViewPort -gt 0) { $resArgs += @("-ViewPort", [string]$ViewPort) }
    if ($Detail) { $resArgs += "-Detail" }
    $menuSteps[3][4] = @{ Script = [IO.Path]::Combine($PSScriptRoot, "Run-Caesar.ps1"); Args = $resArgs; Menu = $true }
    Run-Menu $PSCommandPath $menuSteps $more $null
    if (-not $script:Tidy) { Write-Output ("RESULT {""kind"":""menu"",""xlsx"":" + (Q $inPath) + ",""steps"":[" + ($script:menuRan -join ",") + "]}") }
    exit 0
}

$outs = @()
if ($NewWorkbook) { $outs += $xlsxFile }
if ($Launchers) { $outs += ([IO.Path]::Combine([IO.Path]::GetDirectoryName($xlsxFile), [IO.Path]::GetFileNameWithoutExtension($xlsxFile) + ".cmd") + " (the workbook's menu)") }
if ($Refresh) { $outs += ($xlsxFile + " (over itself; the previous file kept as .bak)") }
if ($Cii) { $outs += $ciiFile }
if ($Xlsx) { $outs += $xlsxFile }
if ($Json) { $outs += $jsonFile }
if ($Preview) { $outs += ($outBase + ".bin + .features.json (model id " + $ModelId + ")" + $(if ($View) { ", shown in Pluto's viewer" } else { "" })) }
Set-ReportDirs $outBase $inPath
# the run's name (its title), and its log: <base>.build.log beside what it writes. A run that writes no file keeps no
# log, so its working lines are shown
$what = @()
if ($NewWorkbook) { $what += "New workbook" }
if ($Refresh) { $what += "Refresh the workbook" }
if ($Launchers) { $what += "Launcher" }
if ($Xlsx) { $what += "Workbook" }
if ($Cii) { $what += "CAESAR II file" }
if ($Json) { $what += "Model file" }
if ($View) { $what += "3D viewer" } elseif ($Preview) { $what += "Viewer files" }
if ($Compare) { $what += "Compare" }
if ($what.Count -eq 0) { $what += "Check" }
$writes = [bool]($Cii -or $Json -or $Preview -or $Xlsx -or $NewWorkbook -or $Refresh)
Start-Run ($what -join ", ") ([IO.Path]::GetDirectoryName($outBase)) $(if ($writes) { $outBase } else { "" }) -ShowWork:(-not $writes -and -not $Launchers)
if ($kind -eq "xlsx") { $script:FixDo = @("Correct that in {0}, save it, then run this again." -f [IO.Path]::GetFileName($inPath)) }
Say "check" ("{0} ({1}) -> {2}" -f $(if ($inPath) { $inPath } else { "the template" }), $kind, $(if ($outs.Count) { $outs -join ", " } else { "no files (a report only)" }))
if ($Set) { Say "check" ("-Set {0}" -f $Set) }

# ---- load: the C# batch ----
$sw = [Diagnostics.Stopwatch]::StartNew()
Write-Wait "compiling Pluto's code ..."
if ($env:PLUTO_DLL) { Add-Type -Path $env:PLUTO_DLL; Say "load" ("{0} (PLUTO_DLL: a prebuilt assembly, for development)" -f $env:PLUTO_DLL) }
else {
    . (Join-Path (Join-Path (Split-Path -Parent $PSScriptRoot) "lib") "Config.ps1")
    Say "load" ("scripts\lib + scripts\arms compiled ({0:0.0}s)" -f $sw.Elapsed.TotalSeconds)
}
Clear-Wait

# ---- -NewWorkbook: the template, written once ----
if ($NewWorkbook) {
    try {
        Begin-Step "Workbook"
        $xlsxName = [IO.Path]::GetFileName($xlsxFile); $bakLine = ""
        $go = Confirm-Workbook $xlsxFile $stampFile
        if ($go -eq "force") { Say "warn" ("-Force: replacing {0}, which {1}" -f $xlsxFile, $script:workbookWhy); $go = "backup" }
        if ($go -eq "keep") { Say "keep" ("{0}: kept as it is; nothing written" -f $xlsxFile); Write-Step "Workbook" ("kept as it is: {0}" -f $xlsxName) "same"; Result ("{""kind"":""new"",""xlsx"":null,""kept"":" + (Q $xlsxFile) + "}") "nothing written"; exit 0 }
        if ($go -eq "backup") { [IO.File]::Copy($xlsxFile, $xlsxFile + ".bak", $true); Say "write" ("{0}.bak: the workbook as it was" -f $xlsxFile); $bakLine = "the workbook as it was: {0}.bak" -f $xlsxName }
        $model = [PipeWorkbook]::Template()
        $seedText = $null
        if ($Seed) { $seedText = [CaesarPipeImport]::ApplySeed($model, (Full $Seed), $true); Say "seed" $seedText }
        $run = [PipeWorkbookRun]::For($xlsxFile, $repoRoot, $null)
        [PipeWorkbook]::Write($model, $xlsxFile, "the Pluto template" + $(if ($Seed) { " + seed " + [IO.Path]::GetFileName($Seed) } else { "" }), $run)
        Set-StampXlsx $xlsxFile $stampFile "pluto-pipe-build" ([DateTime]::UtcNow.ToString("yyyy-MM-ddTHH:mm:ssZ"))
        Say "write" ("{0}: a {1}-element template to edit in Excel; then Build-Pipe.ps1 -In ""{0}"" -Preview" -f $xlsxFile, $model.Elements.Count)
        Write-Step "Workbook" ("written  {0}: a {1}-element template" -f $xlsxName, $model.Elements.Count) "ok" @($seedText, $bakLine)
        Add-Next ("Open {0} in Excel and make it your line: its Start sheet says how." -f $xlsxName)
        Write-Menu $run
        Result ("{""kind"":""new"",""xlsx"":" + (Q $xlsxFile) + ",""seed"":" + (Q $seedText) + "}") "the template workbook written"
        exit 0
    } catch {
        Note-Problems $_
        $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }
        Fail $e.Message
    }
}

# ---- -Launchers: the workbook's launcher (its menu) again, the workbook itself left as it is ----
if ($Launchers) {
    try {
        $run = [PipeWorkbookRun]::For($inPath, $repoRoot, $null)
        Write-Menu $run
        Result ("{""kind"":""launchers"",""xlsx"":" + (Q $inPath) + ",""launcher"":" + (Q $script:menuFile) + ",""menu"":" + (Q $run.MenuCmd) + "}") $(if ($script:menuFile) { "the menu's launcher written" } else { "no launcher written" })
        exit 0
    } catch {
        Note-Problems $_
        $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }
        Fail $e.Message
    }
}

# ---- -Refresh: the workbook read (edits and all), then written over itself in this version's layout ----
if ($Refresh) {
    try {
        Begin-Step "Workbook"
        $wb = [PipeWorkbook]::Read($inPath)
        Lines "read" $wb.Summary()
        foreach ($w in $wb.Warnings) { Say "warn" $w }
        $source = $wb.SourceName; if (-not $source) { $source = [IO.Path]::GetFileName($inPath) }
        $run = [PipeWorkbookRun]::For($xlsxFile, $repoRoot, $null)
        $tmp = $xlsxFile + ".refresh.tmp"
        $notes = New-Object 'System.Collections.Generic.List[string]'
        [IO.File]::WriteAllBytes($tmp, [PipeWorkbook]::RefreshBytes($inPath, $wb, $source, $run, $notes))
        foreach ($n in $notes) { Say "keep" $n }
        $bak = $xlsxFile + ".bak"
        try { [IO.File]::Replace($tmp, $xlsxFile, $bak) }
        catch { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue; throw ("cannot replace {0} ({1}). Close it in Excel and run again." -f $xlsxFile, $_.Exception.Message) }
        Say "write" ("{0}: refreshed to this version's layout ({1} elements); the previous file is {2}" -f $xlsxFile, $wb.Model.Elements.Count, $bak)
        Write-Step "Workbook" ("refreshed  {0} to this version's layout ({1} elements)" -f [IO.Path]::GetFileName($xlsxFile), $wb.Model.Elements.Count) "ok" (@($notes) + @("the previous file is kept: {0}" -f [IO.Path]::GetFileName($bak)))
        Write-Menu $run
        Result ("{""kind"":""refresh"",""xlsx"":" + (Q $xlsxFile) + ",""backup"":" + (Q $bak) + ",""elements"":" + $wb.Model.Elements.Count + "}") "the workbook refreshed"
        exit 0
    } catch {
        Note-Problems $_
        $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }
        Fail $e.Message
    }
}

function Model-Of([string]$path) {
    $p = $path.ToLowerInvariant()
    if ($p.EndsWith(".pipe.json")) { return [PipeModelJson]::Read([IO.File]::ReadAllText($path)) }
    if ($p.EndsWith(".toml")) { return ([PipeBuilder]::Build($path, $null)).Model }
    if ($p.EndsWith(".xlsx")) { return ([PipeWorkbook]::Read($path)).Model }
    return ([CaesarPipeImport]::FromCii($path)).Model
}

function Read-Stamp {
    if (-not (Test-Path -LiteralPath $stampFile -PathType Leaf)) { return $null }
    try { return (Get-Content -LiteralPath $stampFile -Raw | ConvertFrom-Json) } catch { return $null }
}

function Write-Stamp($cii, $preview) {
    $o = Read-Stamp
    $cj = "null"; $pj = "null"; $xj = "null"
    if ($o -and $o.xlsx) { $xj = (ConvertTo-Json -InputObject $o.xlsx -Compress) }
    if ($cii) { $cj = $cii } elseif ($o -and $o.cii) { $cj = (ConvertTo-Json -InputObject $o.cii -Compress) }
    if ($preview) { $pj = $preview } elseif ($o -and $o.preview) { $pj = (ConvertTo-Json -InputObject $o.preview -Compress) }
    $text = "{""format"":""pluto-pipe-build"",""cii"":" + $cj + ",""preview"":" + $pj + ",""xlsx"":" + $xj + "}"
    [IO.File]::WriteAllText($stampFile, $text, (New-Object Text.UTF8Encoding($false)))
}

# an existing .cii may be replaced when this runner wrote it, when it is the model's own source (the base), or when
# nothing in it would change; otherwise it was changed outside (CAESAR, a person) and -Force is needed
function Check-Target($model, $base) {
    if (-not (Test-Path -LiteralPath $ciiFile -PathType Leaf)) { return }
    $st = Read-Stamp
    if ($st -and $st.cii -and $st.cii.sha256 -eq (FileSha $ciiFile)) { return }
    try { $target = ([CaesarPipeImport]::FromCii($ciiFile)).Model } catch { if ($Force) { Say "warn" ("-Force: replacing {0}, which does not read as a neutral file" -f $ciiFile); return }; throw ("{0} exists and does not read as a neutral file: -Force replaces it" -f $ciiFile) }
    $c = [CaesarCompare]::Compare($target, [IO.Path]::GetFileName($ciiFile), $model, "this model", 0.01)
    if ($c.Differences -eq 0) { return }
    if ($base) { $b = [CaesarCompare]::Compare($base, "the base", $target, "it", 0.01); if ($b.Differences -eq 0) { return } }
    if ($Force) { Say "warn" ("-Force: replacing {0}, changed outside this runner ({1} difference(s) from this model)" -f $ciiFile, $c.Differences); return }
    Lines "target" $c.Summary(5)
    foreach ($l in @(($c.Summary(5) -split "`r?`n") | Select-Object -Skip 1)) { if ($l -notmatch ':\s*$') { Hold-Item $l } }
    throw ("{0} was changed since this runner wrote it (by CAESAR or by hand) and differs from this model in {1} way(s), listed above. Make the workbook again from it (-In {2} -Xlsx), write elsewhere (-Out), or -Force to replace it." -f $ciiFile, $c.Differences, [IO.Path]::GetFileName($ciiFile))
}

# ---- -View: Pluto's viewer with the model just written (scripts\lib\WorkbookRun.ps1: Show-Viewer) ----
# A pipe workbook is followed while its viewer is served: a save of it writes the two files again (Update-View), and
# the viewer is opened with Auto-reload on, so the model shown follows the workbook.

# The viewer's two files written again from the workbook as it was just saved, while the viewer is served. Only
# those two: what else this run was asked for (-Cii, -Xlsx, -Json, -Compare) was done once, before the viewer opened,
# and a save does not do it again. A save that does not build leaves the files of the last one that did, and says why
# here. Sets $script:viewBuilt (whether it built); its lines go to the report, as a build's do (so nothing is
# returned: what a function returns here would take those lines with it).
function Update-View {
    $was = @{ Cii = $Cii; Xlsx = $Xlsx; Json = $Json; Compare = $Compare }
    $script:Cii = $false; $script:Xlsx = $false; $script:Json = $false; $script:Compare = $null
    $script:viewUpdate = $true
    $script:viewBuilt = $false
    try { Build-Once; $script:viewBuilt = $true }
    catch {
        $msg = Innermost $_
        if (-not (Stop-Build $_ $msg "The viewer keeps the model of the last save that built. Correct the workbook and save it again.")) {
            Say "error" $msg
            Say "view" "The viewer keeps the model of the last save that built. Correct the workbook and save it again."
        }
    }
    finally {
        $script:viewUpdate = $false
        $script:Cii = $was.Cii; $script:Xlsx = $was.Xlsx; $script:Json = $was.Json; $script:Compare = $was.Compare
    }
}

# ---- one build: read the input, write the chosen outputs; throws on an input that does not build ----
function Build-Once {
    $script:sw.Reset(); $script:sw.Start()
    # (the input as it is when it is read: -View holds the workbook against this, and a save since is built again)
    if (-not $script:viewUpdate) { $script:builtFrom = Input-State }
    Reset-Report
    if ($script:TellFirst) { Add-Tell $script:TellFirst; $script:TellFirst = $null }
    $all = [Diagnostics.Stopwatch]::StartNew()
    # the input's step: what was read, its warnings under it
    $inStep = @{ xlsx = "Workbook"; toml = "Config"; cii = "CAESAR job"; json = "Model file" }[$kind]
    Begin-Step $inStep
    # the workbook question first, before any file is written
    $xlsxGo = $(if ($Xlsx) { Confirm-Workbook $xlsxFile $stampFile } else { $null })
    if ($xlsxGo -eq "force") { Say "warn" ("-Force: replacing {0}, which {1}" -f $xlsxFile, $script:workbookWhy); $xlsxGo = "backup" }
    $r = @{ build = "null"; seed = $null; compare = "null"; notices = @(); preview = "null"; review = $null; checks = $null }
    $base = $null; $csv = $null
    $script:buildWarnings = New-Object System.Collections.Generic.List[string]   # the build's warnings, for the preview's Checks panel
    if ($kind -eq "toml") {
        $b = [PipeBuilder]::Build($inPath, $Set)
        $model = $b.Model
        Lines "build" $b.Summary()
        foreach ($w in $b.Warnings) { Say "warn" $w; $script:buildWarnings.Add($w) }
        $r.build = $b.ToJson()
        $csv = $b.NodesCsv()
        if ($Seed) { $r.seed = [CaesarPipeImport]::ApplySeed($model, (Full $Seed), $true); Say "seed" $r.seed }
        Write-StepFrom $inStep "built" $b.Summary() "ok"
        if ($r.seed) { Write-Sub $r.seed }
    } elseif ($kind -eq "cii") {
        $imp = [CaesarPipeImport]::FromCii($inPath)
        $model = $imp.Model
        $base = ([CaesarPipeImport]::FromCii($inPath)).Model
        Lines "import" $imp.Summary()
        foreach ($w in $imp.Warnings) { Say "warn" ("reader: " + $w); $script:buildWarnings.Add("reader: " + $w) }
        $r.build = $imp.ToJson()
        Write-StepFrom $inStep "read" $imp.Summary() "ok"
    } elseif ($kind -eq "xlsx") {
        $wb = [PipeWorkbook]::Read($inPath)
        $model = $wb.Model
        $base = $wb.Base
        Lines "read" $wb.Summary()
        foreach ($w in $wb.Warnings) { Say "warn" $w; $script:buildWarnings.Add($w) }
        $r.build = $wb.ToJson()
        Write-StepFrom $inStep "read" $wb.Summary() "ok"
    } else {
        $model = [PipeModelJson]::Read([IO.File]::ReadAllText($inPath))
        Say "read" ("{0}: {1} elements, {2} restraints" -f $inPath, $model.Elements.Count, $model.Restraints.Count)
        Write-Step $inStep ("read  {0}: {1} elements, {2} restraints" -f [IO.Path]::GetFileName($inPath), $model.Elements.Count, $model.Restraints.Count) "ok"
    }
    $modelHash = [PipeWorkbook]::Hash($model)
    $inSha = FileSha $inPath
    $now = [DateTime]::UtcNow.ToString("yyyy-MM-ddTHH:mm:ssZ")
    if ($Cii) {
        Begin-Step "CAESAR II file"
        Check-Target $model $base
        $bytes = [CaesarNeutralWriter]::ToBytes($model)
        [IO.File]::WriteAllBytes($ciiFile, $bytes)
        Say "write" ("{0} ({1:0.0}s): import it in CAESAR II (File > Import > CAESAR II Neutral File)" -f $ciiFile, $script:sw.Elapsed.TotalSeconds)
        if ($csv) { [IO.File]::WriteAllText($csvFile, $csv, (New-Object Text.UTF8Encoding($false))); Say "write" ("{0}: node numbers by run and position" -f $csvFile) }
        Write-Step "CAESAR II file" ("written  {0}" -f [IO.Path]::GetFileName($ciiFile)) "ok" @($(if ($csv) { "node numbers by run and position: {0}" -f [IO.Path]::GetFileName($csvFile) } else { "" }))
        Add-Next ("In CAESAR II: File > Import > CAESAR II Neutral File, then {0}." -f [IO.Path]::GetFileName($ciiFile))
        $r.notices = @([CaesarNeutralWriter]::Notices($model))
        foreach ($n in $r.notices) { Say "notice" $n }
        # the checks the preview's Checks panel lists, so the direct path catches what CAESAR's error checker would stop on
        $cmW = [CaesarNeutralReader]::ParseText([CaesarNeutralWriter]::ToText($model))
        $gW = $null
        try { $gW = [CaesarGeometry]::Build($cmW) } catch { }
        $checks = [PipeReview]::Check($model, $gW, $cmW)
        $nErr = 0; $nWarn = 0
        foreach ($c in $checks) {
            if ($c.Level -eq "error" -or $c.Level -eq "warning") {
                Say "checks" ($c.Level + ": " + $c.Text) $(if ($c.Level -eq "error") { "31" } else { "33" })
                if ($c.Level -eq "error") { $nErr++; Hold-Sub ("error: " + $c.Text) "!" "Red" } else { $nWarn++; Hold-Sub $c.Text "!" "Yellow" }
            }
        }
        $r.checks = [PipeReview]::Summary($checks)
        Say "checks" $r.checks
        # (what CAESAR's error checker would stop on, and its warnings: the .cii is written either way)
        Write-Step "Checks" $r.checks $(if ($nErr -gt 0) { "stop" } elseif ($nWarn -gt 0) { "wait" } else { "ok" })
        $st = Read-Stamp
        if ($st -and $st.preview -and $st.preview.model) {
            $when = $st.preview.written
            if ($when -is [DateTime]) { $when = $when.ToUniversalTime().ToString("yyyy-MM-dd HH:mm:ss") + " UTC" } else { $when = ([string]$when).Replace("T", " ").Replace("Z", " UTC") }
            if ($st.preview.model -eq $modelHash) { $r.review = "the model is the one previewed at " + $when }
            else { $r.review = "the model CHANGED since the preview of " + $when + ": preview it again before CAESAR imports it" }
        } else { $r.review = "no preview of this model was made (-Preview shows it in the viewer first)" }
        if (-not $Preview) { Say "review" $r.review $(if ($r.review -like "*CHANGED*") { "33" } else { "" }); Add-Tell ($r.review.Substring(0, 1).ToUpperInvariant() + $r.review.Substring(1) + ".") }
        Write-Stamp ("{""sha256"":" + (Q (Sha $bytes)) + ",""model"":" + (Q $modelHash) + ",""input"":" + (Q $inPath) + ",""inputSha256"":" + (Q $inSha) + ",""written"":" + (Q $now) + "}") $null
    }
    if ($Xlsx -and $xlsxGo -eq "keep") { Say "keep" ("{0}: kept as it is; nothing written over it" -f $xlsxFile); Write-Step "Workbook" ("kept as it is: nothing written over {0}" -f [IO.Path]::GetFileName($xlsxFile)) "same" }
    elseif ($Xlsx) {
        Begin-Step "Workbook"
        $bakLine = ""
        if ($xlsxGo -eq "backup") { [IO.File]::Copy($xlsxFile, $xlsxFile + ".bak", $true); Say "write" ("{0}.bak: the workbook as it was" -f $xlsxFile); $bakLine = "the workbook as it was: {0}.bak" -f [IO.Path]::GetFileName($xlsxFile) }
        $run = [PipeWorkbookRun]::For($xlsxFile, $repoRoot, $inPath)
        [PipeWorkbook]::Write($model, $xlsxFile, [IO.Path]::GetFileName($inPath), $run)
        Set-StampXlsx $xlsxFile $stampFile "pluto-pipe-build" $now
        Say "write" ("{0}: the model as a workbook to edit (open it on its Start sheet)" -f $xlsxFile)
        Write-Step "Workbook" ("written  {0}" -f [IO.Path]::GetFileName($xlsxFile)) "ok" @($bakLine)
        Add-Next ("Open {0} in Excel, on its Start sheet, and edit the model there." -f [IO.Path]::GetFileName($xlsxFile))
        Write-Menu $run
    }
    if ($Json) {
        [IO.File]::WriteAllText($jsonFile, [PipeModelJson]::Write($model), (New-Object Text.UTF8Encoding($false)))
        Say "write" ("{0}: the whole model" -f $jsonFile)
        Write-Step "Model file" ("written  {0}" -f [IO.Path]::GetFileName($jsonFile)) "ok"
    }
    if ($Compare) {
        $cmpPath = Full $Compare
        $other = Model-Of $cmpPath
        $c = [CaesarCompare]::Compare($model, [IO.Path]::GetFileName($inPath), $other, [IO.Path]::GetFileName($cmpPath), 0.01)
        Lines "compare" $c.Summary(25)
        Write-StepFrom "Compare" "" $c.Summary(25) $(if ($c.Differences -gt 0) { "wait" } else { "ok" }) 12
        $r.compare = $c.ToJson()
    }
    if ($Preview) {
        # the model as CAESAR would read it, exported to temporary names (the sidecar's own groups merged in), then moved
        Begin-Step "Viewer files"
        $script:sw.Reset(); $script:sw.Start()
        $tmp = $outBase + ".~new"
        $sidecar = $outBase + ".features.json"
        if (Test-Path -LiteralPath $sidecar -PathType Leaf) { Copy-Item -LiteralPath $sidecar -Destination ($tmp + ".features.json") -Force }
        $cm = [CaesarNeutralReader]::ParseText([CaesarNeutralWriter]::ToText($model))
        # the viewer's confirmation step: the model itself (properties, loads, checks), where it came from, and this
        # build's own messages for the Checks panel
        $pv = New-Object CaesarPreview
        $pv.Model = $model
        $pv.SourceJson = [PipeSidecar]::SourceOf($inPath, $kind, $modelHash)
        foreach ($w in $script:buildWarnings) { $pv.AddMessage("warning", "build", $w) }
        $p = [CaesarToPluto]::Export($cm, ($outBase + ".cii"), $null, $tmp, $ModelId, (New-Object CaesarOptions), $pv)
        Move-Item -LiteralPath ($tmp + ".bin") -Destination ($outBase + ".bin") -Force
        Move-Item -LiteralPath ($tmp + ".features.json") -Destination $sidecar -Force
        # the exporter's headline, for a person; its line-by-line account for the log and for a program
        $headline = (@(($p.Summary() -split "`r?`n") | Where-Object { $_.Trim() })[0]) -replace '^\s*CaesarToPluto:\s*', ''
        if ($script:Tidy -and -not $script:Laid) {
            Say "write" ("{0}.bin + .features.json: the viewer preview ({1:0.0}s): {2}" -f $outBase, $script:sw.Elapsed.TotalSeconds, $headline)
        }
        else {
            Lines "preview" ($p.Summary() -replace [regex]::Escape($tmp), $outBase)
            Say "preview" ("done ({0:0.0}s)" -f $script:sw.Elapsed.TotalSeconds)
        }
        foreach ($w in $p.Warnings) { Say "warn" $w }
        Write-Step "Viewer files" ("written  {0} + {1}" -f [IO.Path]::GetFileName($binFile), [IO.Path]::GetFileName($scFile)) "ok" @($headline)
        if (-not $View) {
            Say "open" ("{0}.bin TOGETHER with {0}.features.json in the viewer (drop both, or index.html?bin=<url>&features=<url>); Auto-reload follows every rebuild" -f $outBase)
            if ($env:PLUTO_MENU -eq "1") { Add-Next "To see the model: the menu's choice 3 opens Pluto's viewer with it." }
            elseif (-not $Watch) { Add-Next "To see the model: run this again with -View, which opens Pluto's viewer with it." }
        }
        $r.preview = $p.ToJson().Replace((ConvertTo-Json -InputObject $tmp -Compress).Trim('"'), (ConvertTo-Json -InputObject $outBase -Compress).Trim('"'))
        Write-Stamp $null ("{""model"":" + (Q $modelHash) + ",""input"":" + (Q $inPath) + ",""inputSha256"":" + (Q $inSha) + ",""written"":" + (Q $now) + "}")
        if ($Cii) { Say "review" "the .cii and this preview show the same model" ; $r.review = "the .cii and the preview are the same model"; Add-Tell "The .cii and the viewer files show the same model." }
    }
    # the viewer last: every file is written by now, and it stays until Enter (its time is not the build's)
    $took = $all.Elapsed.TotalSeconds
    # (an update of the viewer's files, made while the viewer is served, opens no viewer of its own)
    if ($script:viewUpdate) { $script:viewModel = $modelHash }                 # (what the viewer's files now hold)
    else { $script:viewJson = "null"; $script:viewModel = $null }
    if ($View -and -not $script:viewUpdate) {
        Show-Viewer
        # the model the files hold when the viewer closes: the last save that built, where there was one
        if ($script:viewModel) { $modelHash = $script:viewModel }
    }
    $res = "RESULT {""input"":" + (Q $inPath) + ",""kind"":" + (Q $kind) + ",""model"":" + (Q $modelHash)
    $res += ",""cii"":" + $(if ($Cii) { Q $ciiFile } else { "null" })
    $res += ",""nodes"":" + $(if ($Cii -and $csv) { Q $csvFile } else { "null" })
    $res += ",""xlsx"":" + $(if ($Xlsx -and $xlsxGo -ne "keep") { Q $xlsxFile } else { "null" })
    $res += ",""json"":" + $(if ($Json) { Q $jsonFile } else { "null" })
    $res += ",""review"":" + (Q $r.review)
    $res += ",""notices"":[" + (($r.notices | ForEach-Object { Q $_ }) -join ",") + "]"
    $res += ",""checks"":" + (Q $r.checks)
    $res += ",""seed"":" + (Q $r.seed) + ",""build"":" + $r.build + ",""compare"":" + $r.compare + ",""preview"":" + $r.preview + ",""view"":" + $script:viewJson + "}"
    # the summary: the files written (the preview is two), then the tally
    $nOut = 0
    if ($Cii) { $nOut += 1; if ($csv) { $nOut += 1 } }
    if ($Xlsx -and $xlsxGo -ne "keep") { $nOut += 1 }
    if ($Json) { $nOut += 1 }
    if ($Preview) { $nOut += 2 }
    $first = $(if ($nOut -eq 0) { $(if ($Xlsx) { "nothing written" } else { "a report only: no file asked for" }) } else { "{0} file{1} written" -f $nOut, $(if ($nOut -eq 1) { "" } else { "s" }) })
    Result ($res.Substring(7)) $first (", {0:0.0} s" -f $took)
}

function Innermost($err) { $e = $err.Exception; while ($e.InnerException) { $e = $e.InnerException }; return $e.Message }

if (-not $Watch) {
    try { Build-Once } catch { Note-Problems $_; Fail (Innermost $_) }
    exit 0
}

# ---- -Watch: rebuild on every save; a save that does not build leaves the last good outputs ----
Say "watch" ("watching {0}: every save rebuilds {1} (Ctrl+C stops)" -f $inPath, ($outs -join ", "))
# (laid out: the first build in full, said to be watched; each save after it a short block of its own)
$script:TellFirst = "Watching {0}: each save builds again. Ctrl+C stops." -f [IO.Path]::GetFileName($inPath)
$builds = 0
$last = $null
while ($true) {
    $fi = New-Object IO.FileInfo($inPath)
    $sig = if ($fi.Exists) { "{0}|{1}" -f $fi.LastWriteTimeUtc.Ticks, $fi.Length } else { "gone" }
    if ($sig -ne $last -and $sig -ne "gone") {
        Start-Sleep -Milliseconds 600          # let the save finish: the size and time must hold still
        $fi.Refresh()
        $sig2 = "{0}|{1}" -f $fi.LastWriteTimeUtc.Ticks, $fi.Length
        if ($sig2 -eq $sig) {
            $last = $sig
            Say "watch" ("{0} -- {1} saved, rebuilding" -f [DateTime]::Now.ToString("HH:mm:ss"), [IO.Path]::GetFileName($inPath))
            if ($builds -gt 0) { Start-Rebuild ("{0}  {1} saved" -f [DateTime]::Now.ToString("HH:mm:ss"), [IO.Path]::GetFileName($inPath)) }
            $builds++
            try { Build-Once }
            catch {
                $msg = Innermost $_
                if (-not (Stop-Build $_ $msg "The last good outputs stay. Correct the input and save it again.")) {
                    Say "error" $msg
                    Say "watch" "the last good outputs stay; fix the input and save again"
                }
                if (-not $script:Tidy) { Write-Output ("RESULT {""error"":" + (Q $msg) + "}") }
            }
        }
    }
    Start-Sleep -Milliseconds 1000
}

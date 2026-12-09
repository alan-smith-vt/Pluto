# The frame model runner (SAP2000 frame models: piping, ducting and steel as frames, with links, loads and cases).
# Windows PowerShell 5.1; no Python, no SAP2000 needed (except -Open, which runs scripts\sap\Run-Sap.ps1 in a
# process of its own). vault/arms/frame-workbook.md.
#   in    -In <file>:
#           .s2k / .$2k   a SAP2000 text file (File > Export > SAP2000 .s2k). Read losslessly (FrameS2k): everything
#                         the model does not edit -- areas, design data, analysis options -- is carried as written,
#                         and every import checks that writing it back gives the source byte for byte, and says so
#           .xlsx         a frame workbook (FrameWorkbook): its rows applied to the model it was written from
#           .frame.json   a model saved with -Json
#           .cii / .toml / .pipe.json / a CAESAR workbook .xlsx
#                         a CAESAR II model: seeds the structural check model of the pipe (PipeToFrame;
#                         vault/format/pipe-to-frame.md), the same pipe, loads and supports as frames, links and loads,
#                         for member forces and support reactions. Outputs default to <name>_sap.*; edit the seeded
#                         model in its frame workbook (-Xlsx). Materials come from the CAESAR workbook's Materials sheet
#                         (Pluto's defaults otherwise, with a warning). What the check model cannot hold yet refuses it,
#                         each item on a [refuse] line. Bends take B31J's flexibility (1.3 / h), as CAESAR does for
#                         B31.1-2020 and later; -AppendixD takes the older codes' 1.65 / h (CAESAR with B31J off)
#           .std          a STAAD.Pro input file: one this runner wrote (-Std), edited in STAAD or not, or a model made
#                         in STAAD, read into a frame model (StdToFrame; vault/format/frame-to-staad.md). STAAD's
#                         commands are the model; the comments -Std writes give back SAP's labels and names. A later
#                         UNIT's numbers are converted to the first UNIT's. The commands after the analysis (LOAD LIST,
#                         PRINT, design parameters, CHECK CODE) are the model's STAAD design (StaadDesign;
#                         vault/arms/staad-design.md): a member's parameters on its Frames row, the sets, the rows by
#                         list and the run on the workbook's STAAD sheets, with STAAD's load numbers. -Std writes
#                         them again, the .s2k leaves them out. Exact or refused: a command the
#                         frame model cannot hold refuses it, each on a [refuse] line. The read
#                         checks that the model written back with -Std is the file's, object by object, to the digits
#                         the file gives (STAAD.Pro's own save keeps 6), and says so. A table shape picked in STAAD
#                         (no SAP row in the comment above it; TABLE ST, or STAAD 2025's TABLE 'HSS Rectangle' ST
#                         'HSS24X12X.750', T from a W, LD / SD double angles) is read from SAP's section library (its
#                         newest AISC file; -SapLibrary below) and comes back as SAP's catalog section; a single angle
#                         turned from STAAD's principal axes to SAP's legs. STAAD's PRIS YD ZD / PRIS YD come back with
#                         STAAD's own numbers. Outputs default to <name>_std.*, never over the model it was written from
#   out   -S2k      <base>.s2k for SAP2000 (File > Import > SAP2000 .s2k). Never written over the input file. An
#                   existing <base>.s2k is replaced only when this runner wrote it (the stamp, <base>.build.json, says
#                   so), when it is the model's own source, or when nothing in it would change; else -Force.
#                   Catalog sections (FromFile=Yes) are checked against SAP's section library on this machine
#                   (FrameSapLibrary; -SapLibrary <folder> names it, else <Program Files>\Computers and Structures\
#                   SAP2000 <version>\Property Libraries\Sections): a file SAP's library has gets its full path here,
#                   a file or shape it has not refuses the .s2k (SAP would make the section a General one of all ones).
#         -Xlsx     <base>.xlsx, the frame workbook, and its launcher "<base>.cmd" beside it: the menu (-Menu below),
#                   which the Start sheet's one link opens. (-MenuLauncher below: a host project's menu in its place.)
#                   A frame SAP's automatic mesh joins to joints on its span is split there first (FrameMesh), as
#                   SAP's analysis meshes it: the pieces keep its section,
#                   insertion point, offsets, releases at its ends, loads, groups and STAAD design values; [split]
#                   lines name them, and every output of the run takes them. So each Frames row is one STAAD member.
#                   -In <name>.xlsx -Xlsx -Out <new> does it for a workbook that got a joint on a frame's span since.
#                   An existing <base>.xlsx this runner wrote and nobody has saved since (the stamp says so) is
#                   replaced; one with edits asks first ("Overwrite the workbook?", Keep by default), the old one kept
#                   as <base>.xlsx.bak. With no one to ask (-NonInteractive), the run stops: -Force replaces it (with
#                   the .bak), -Out writes elsewhere.
#         -Std      <base>.std for STAAD.Pro (FrameStd; vault/format/frame-to-staad.md): Y up, a BETA per member, STAAD's
#                   table for W shapes, exact properties for the rest, patterns as reference loads and cases as primary
#                   loads; after the analysis the model's STAAD design (the Frames rows' design values and the
#                   workbook's STAAD sets / parameters / run sheets), else Pluto's prints, and STAAD's load numbers
#                   where the STAAD loads sheet gives them.
#                   Exact or refused: what STAAD cannot hold exactly (a nonlinear link, a partly rigid end zone,
#                   an angle's product of inertia ...) refuses the file, every item named on a [refuse] line; what
#                   leaving out cannot change (modal cases, envelopes) is a [notice]. An existing <base>.std is never
#                   written over without a yes (Confirm-Std): left as it is when nothing in it would change, or when it
#                   is this very model already (the .std the workbook was read from, <name>.std -Xlsx -Out <name>);
#                   otherwise asked in the window, every time. With no window to ask in (a script, output captured)
#                   nothing is written and the run ends with exit code 3 and RESULT {"needsYes":true ...}; -Force says
#                   yes beforehand. A .std this runner did not write itself (the model the workbook was read from, one
#                   STAAD saved its edits into) is kept first as "<base> (before <date time>).std".
#         -Json     <base>.frame.json, the whole model (FrameModelJson; exact)
#         -Preview  <base>.bin + <base>.features.json for the Pluto viewer, drawn from the very document -S2k writes
#                   (SapToPluto): frames with their sections, local axis angles, offsets and releases; supports,
#                   links, loads by pattern / case / combination, per-frame properties; the build's notes in Checks.
#                   A previous sidecar's user layer (colours, cuts, hand-made groups) is kept. -ModelId names it
#                   (default sap/<name>).
#         -View     -Preview's two files, then Pluto's viewer with that model loaded. A page opened as a file may not
#                   read the files beside it, so this runner serves them, to this machine only: the repo's viewer\
#                   folder and the model's two files at http://localhost:<a free port>/ (System.Net.HttpListener), the
#                   default browser opened at index.html?bin=model/<base>.bin&features=model/<base>.features.json.
#                   It serves until Enter is pressed in its window, then stops; the viewer's Reload and Auto-reload
#                   work while it serves. With a frame workbook (-In <name>.xlsx) it follows the workbook meanwhile:
#                   every save writes the viewer's two files again (those two only: no .s2k, .std or workbook), and
#                   the viewer, opened with Auto-reload on (&auto=1 in its address), reads them again by itself. A
#                   save that does not build is said in this window; the viewer keeps the model of the last save
#                   that did. Where the listener cannot start (access denied, the port taken) it says so
#                   in one line, opens viewer\index.html as a file and the model's folder, and says which two files
#                   to choose there. Not with -Watch (it follows the workbook itself).
#                   -NoOpen: nothing is opened (no browser, no folder); the address is said, and served all the same.
#                   For a test: -ViewSeconds <n> stops serving after n seconds (with no window to press Enter in, 60
#                   by default) and -ViewPort <n> takes that port, not a free one.
#                     ... -File scripts\frame\Build-Frame.ps1 -In "<project dir>\rack.xlsx" -View
#   -Menu           -In <x>.xlsx: the workbook's menu, what its launcher "<x>.cmd" runs. It asks for a number until Q:
#                     1  Write the STAAD model (.std)         -Std
#                     2  Write it and run STAAD               -Std -RunStaad
#                     3  Write the SAP2000 file (.s2k)        -S2k -Preview
#                     4  Write it and open SAP2000            -S2k -Preview -Open
#                     5  Write the viewer files               -Preview
#                     6  Write them and open the 3D viewer    -View
#                     Q  Quit
#                   Each choice is this runner again in a process of its own, with that step's switches and the menu's
#                   -In and -Out (and -SapLibrary, -ModelId, -Staad..., -Force, -NoOpen, -ViewSeconds, -ViewPort when
#                   given): its report shows in the window, its questions (-Std's "Write over <name>.std?") are asked
#                   there, and the menu says how it ended (its exit code) and comes back. Q, or the end of a piped
#                   input, ends the menu with exit code 0. With the output piped, RESULT {"kind":"menu" ...} lists the
#                   steps run and their exit codes.
#   -MenuLauncher <file>  with -Xlsx, -NewWorkbook, -Refresh or -Launchers, for a host project that has a menu of its
#                   own (CalcFlow: -MenuLauncher CalcFlow.cmd): no launcher is written, and the Start sheet's one link
#                   opens that file (a name beside the workbook, or a path from its folder). The host's menu calls
#                   -Std, -View and the rest itself. The workbook's Refresh command carries the switch.
#   -Open           (with -S2k; production machine) imports the .s2k in a SAP2000 of its own: scripts\sap\Run-Sap.ps1
#                   -Open <s2k> -Stamp -NewInstance -KeepOpen in a separate PowerShell (the SAP controller), stamped for
#                   that SAP's version and saved beside it as .sdb; SAP's joint, frame and link counts are compared with
#                   the model's. Not with -Watch.
#   -RunStaad       (with -Std, which it turns on; production machine) runs STAAD.Pro's analysis on the .std just
#                   written and waits for it: "<SProStaad.exe>" STAAD "<base>.std" /s in the model's folder, STAAD's
#                   engine as Bentley documents it (StaadEngine; no STAAD.Pro window is driven, the engine's own log
#                   window shows the run and closes at its end). Then how the run ended, read from <base>.anl: STAAD's
#                   closing line, and its lines of stars with ERROR or WARNING, counted and shown. A run that did not
#                   start, did not end in time, wrote no results or has an error is this runner's error. Not with
#                   -Watch. The engine is looked for under <Program Files>\Bentley\Engineering\STAAD.Pro* (the
#                   newest); elsewhere, -StaadProgram <its path, or a folder it is under> or the environment variable
#                   PLUTO_STAAD names it. -StaadOptions: what follows the model's name (default /s).
#                   -StaadSeconds: how long a run may take before it is stopped (default 1800).
#                     ... -File scripts\frame\Build-Frame.ps1 -In "<project dir>\rack.xlsx" -Std -RunStaad
#   -Merge <master> with -In <SAP's .s2k> or -In <a .std>: the file's model, with what its program has no place for
#                   taken from the master (the frame workbook or .frame.json the file was written from; FrameMerge):
#                   from an .s2k the master's STAAD design (its frames' values by label) and STAAD load / envelope
#                   numbers (by name); from a .std
#                   the master's SAP-only tables (design, preferences, mass, functions, grids ...) for the objects still
#                   there, and its load cases and combinations STAAD has no place for (modal, response spectrum ...).
#                   Each item carried or not on a [merge] line. To update the master itself: -Out <master> -Xlsx.
#   -NewDesign      with -Xlsx or -Std, for a model with no STAAD design (one from SAP): a starter. Set 1 (AISC UNIFIED
#                   2016, LRFD, the model's units), Pluto's prints and CHECK CODE ALL, on the workbook's STAAD sets
#                   and STAAD run sheets (-Xlsx) or in this .std only (-Std). Each frame's parameters are then typed
#                   on its Frames row. A model that has a design keeps it.
#                     ... -File scripts\frame\Build-Frame.ps1 -In "<project dir>\rack.s2k" -Xlsx -NewDesign
#   -Watch          with an .xlsx: every save rebuilds the outputs (-Preview when none is given); Ctrl+C stops
#   -NewWorkbook    -Out <name>.xlsx: an empty workbook (-Units "Kip, in, F" by default, -SapVersion 22.0.0) and its
#                   menu's launcher; an existing workbook as for -Xlsx
#   -Force          replace a .s2k, .std or workbook changed since this runner wrote it (see -S2k, -Std, -Xlsx)
#   -Refresh        -In <x>.xlsx: the workbook in this version's layout, written over itself with every typed cell
#                   kept (the previous file stays as <x>.xlsx.bak), and its menu's launcher again
#   -Launchers      -In <x>.xlsx: the workbook's launcher "<x>.cmd" (its menu) written again beside it, the workbook
#                   itself untouched (a workbook brought into a folder without it, or a repo that moved). Its outputs
#                   take the workbook's name. CalcFlow's Setup uses it for a frame workbook that has none; with
#                   -MenuLauncher it writes nothing (the link in a workbook is changed by -Refresh -MenuLauncher).
#                   One launcher is written, where there were five until 2026-12-08 ("<x> - preview.cmd", "- s2k.cmd",
#                   "- open in SAP.cmd", "- std.cmd", "- run STAAD.cmd"): those are never written again and never
#                   deleted, so the ones in a folder stay until they are removed by hand. A "<x>.cmd" this runner did
#                   not write is left as it is, with a warning.
#   -Out <base>     default beside the input, same name with spaces -> underscores ("<name>_edit" for a workbook beside
#                   the <name>.s2k it was made from); an existing folder or a path ending in \ or / means
#                   <folder>\<name>; a trailing .s2k or .xlsx is dropped. Outputs inside this repo are refused.
#   -Probe <folder>      writes probe-v22.s2k and probe-v26.s2k (the same probe stamped for SAP 22.0.0 and 26.3.0):
#                        one or more of every .s2k table and field the frame model writes that no SAP export here has
#                        shown yet (FrameProbe). Import the one matching your SAP (File > Import > SAP2000 .s2k; if
#                        Help > About shows another version, edit the Version on the file's PROGRAM CONTROL line to
#                        it), then File > Export > SAP2000 .s2k with every table, to <folder>\probe.sap-export.s2k.
#   -StdProbe <folder>   writes staad-probe.s2k and staad-probe.std (FrameStdProbe): one small model, every part
#                        analysable, for SAP2000 and STAAD.Pro alike. Run both (-SapVersion stamps the .s2k, default
#                        22.0.0) and compare SAP's joint displacements and reactions with STAAD's .anl: it confirms the
#                        BETA sign, gradient signs, spring units, inclined supports and offsets (vault/format/frame-to-staad.md).
#   -ProbeCheck <export> compares SAP's export with the probe it came from (-ProbeFile, default probe-v22.s2k beside
#                        the export) field by field and writes <export>.check.md: what SAP kept, changed, dropped or
#                        added, and the tables it wrote that the probe did not.
# The console report (scripts\lib\Console.ps1) has two forms of the same messages:
#   tidy    for a person at a console: a short head, file names for paths (their folder said once), each message wrapped
#           under its tag, the notices gathered in a block per phase (one said twice shows once), colour by severity
#           where the console takes it (NO_COLOR turns it off), and a one-line summary at the end
#   plain   for a program reading the output (redirected or piped): one line per message, "[step   ] text", and a last
#           line "RESULT {json}" ({"error": "..."} with exit code 1)
# PLUTO_CONSOLE=plain or =tidy forces one.
#   powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File scripts\frame\Build-Frame.ps1 -In "<project dir>\rack.s2k" -Xlsx
#   powershell.exe ... -File scripts\frame\Build-Frame.ps1 -In "<project dir>\rack.xlsx" -Preview -Watch
#   powershell.exe ... -File scripts\frame\Build-Frame.ps1 -In "<project dir>\rack.xlsx" -S2k -Preview
#   powershell.exe ... -File scripts\frame\Build-Frame.ps1 -In "<project dir>\rack.xlsx" -Std
#   powershell.exe ... -File scripts\frame\Build-Frame.ps1 -In "<project dir>\rack.xlsx" -View
#   powershell.exe ... -File scripts\frame\Build-Frame.ps1 -In "<project dir>\rack.xlsx" -Menu
#   powershell.exe ... -File scripts\frame\Build-Frame.ps1 -In "<project dir>\job.xlsx" -Xlsx -S2k -Preview   (a CAESAR workbook: job_sap.*)
#   powershell.exe ... -File scripts\frame\Build-Frame.ps1 -In "<project dir>\rack.std" -Xlsx -S2k   (a .std from -Std: rack_std.*)
#   powershell.exe ... -File scripts\frame\Build-Frame.ps1 -NewWorkbook -Out "<project dir>\duct.xlsx" -Units "lb, in, F"
#   powershell.exe ... -File scripts\frame\Build-Frame.ps1 -Probe "<project dir>\probe"
#   powershell.exe ... -File scripts\frame\Build-Frame.ps1 -ProbeCheck "<project dir>\probe\probe.sap-export.s2k"
param(
    [string]$In,
    [string]$Out,
    [switch]$S2k,
    [switch]$Std,
    [switch]$Xlsx,
    [switch]$Json,
    [switch]$Preview,
    [switch]$Watch,
    [switch]$Open,
    [switch]$NewWorkbook,
    [switch]$Refresh,
    [switch]$Launchers,
    [switch]$Menu,
    [string]$MenuLauncher,
    [switch]$View,
    [switch]$NoOpen,
    [int]$ViewSeconds = 0,
    [int]$ViewPort = 0,
    [string]$Units,
    [string]$SapVersion,
    [string]$SapLibrary,
    [string]$ModelId,
    [switch]$Force,
    [switch]$AppendixD,
    [string]$Probe,
    [string]$StdProbe,
    [string]$ProbeCheck,
    [string]$ProbeFile,
    [string]$Merge,
    [switch]$NewDesign,
    [switch]$RunStaad,
    [string]$StaadProgram,
    [string]$StaadOptions,
    [int]$StaadSeconds = 1800
)
$ErrorActionPreference = "Stop"
# the console report (scripts\lib\Console.ps1): Say, Lines, Head, Result, Summary, Fail, Q; this runner's notice phases
. (Join-Path (Join-Path (Split-Path -Parent $PSScriptRoot) "lib") "Console.ps1")
$script:NotePhases = @(@("std read", "reading the .std"), @("std", "writing the .std"), @("design", "the STAAD design"), @("check model", "seeding the check model"))
function Full([string]$p) { return (Resolve-Path -LiteralPath $p).ProviderPath }
# every input is opened shared: Excel keeps an open workbook locked for writing, and a plain OpenRead / ReadAllBytes
# asks for that lock too, so it fails while the workbook is open (the live preview's whole use)
# a workbook's own kind: the format text its hidden _pluto sheet starts with, found in the package's XML parts
function XlsxHas([string]$p, [string]$needle) {
    Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
    $fs = OpenShared $p
    try {
        $z = New-Object IO.Compression.ZipArchive($fs, [IO.Compression.ZipArchiveMode]::Read)
        try {
            foreach ($e in $z.Entries) {
                if ($e.FullName -notlike "xl/*.xml" -and $e.FullName -notlike "xl/worksheets/*.xml") { continue }
                $sr = New-Object IO.StreamReader($e.Open())
                try { if ($sr.ReadToEnd().Contains($needle)) { return $true } } finally { $sr.Dispose() }
            }
            return $false
        } finally { $z.Dispose() }
    } catch { return $false } finally { $fs.Dispose() }
}
function OpenShared([string]$p) { return New-Object IO.FileStream($p, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete)) }
function FileSha([string]$p) { $fs = OpenShared $p; try { $h = [Security.Cryptography.SHA256]::Create(); try { return (($h.ComputeHash($fs) | ForEach-Object { $_.ToString("x2") }) -join "") } finally { $h.Dispose() } } finally { $fs.Dispose() } }
function ReadShared([string]$p) { $fs = OpenShared $p; try { $ms = New-Object IO.MemoryStream; $fs.CopyTo($ms); return ,$ms.ToArray() } finally { $fs.Dispose() } }
function ReadSharedText([string]$p) { $fs = OpenShared $p; try { $sr = New-Object IO.StreamReader($fs, $true); try { return $sr.ReadToEnd() } finally { $sr.Dispose() } } finally { $fs.Dispose() } }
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
# the workbook's menu ("<name>.cmd"), written beside it and said on one line. With -MenuLauncher (a host project's own
# menu) none is written. A file of that name this runner did not write is left as it is. $script:menuFile: the file
# written, or $null. The five launchers of before 2026-12-08 are neither written nor deleted.
function Write-Menu($run) {
    $script:menuFile = $null
    if (-not $run.OwnMenu) { Say "menu" ("no launcher written: the Start sheet's link opens {0}, the project's own menu (-MenuLauncher)" -f $run.MenuCmd); return }
    if ($run.ForeignMenu()) {
        Say "warn" ("{0} is not this runner's writing (another file of the menu's name): it is left as it is, and the menu is not written. Rename it, then run -Launchers" -f [IO.Path]::Combine($run.Folder, $run.MenuCmd))
        return
    }
    $script:menuFile = @($run.WriteLaunchers())[0]
    Say "write" ("{0}: the workbook's menu (STAAD, SAP2000, the 3D viewer); double-click it, or use the Start sheet's link" -f $script:menuFile)
}
function Innermost($err) { $e = $err.Exception; while ($e.InnerException) { $e = $e.InnerException }; return $e.Message }
# a build's error with the step it came from when it is not one of Pluto's own (which name their sheet and cell)
$script:step = ""
function BuildError($err)
{
    $e = $err.Exception; while ($e.InnerException) { $e = $e.InnerException }
    if ($e -is [InvalidOperationException] -or -not $script:step) { return $e.Message }
    return ("{0} ({1}: an unexpected error, not a check; the workbook's other problems are reported once it is fixed)" -f $e.Message, $script:step)
}
$repoRoot = (Resolve-Path -LiteralPath (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))).ProviderPath.TrimEnd('\', '/')
function InRepo([string]$p) { return $p.Equals($repoRoot, [StringComparison]::OrdinalIgnoreCase) -or $p.StartsWith($repoRoot + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase) }

# ---- check: arguments and the output location, before the C# batch loads ----
$modes = @($In, $Probe, $StdProbe, $ProbeCheck) | Where-Object { $_ }
if (($Menu -or $View) -and -not $In) { Fail "Build-Frame: -Menu takes -In <frame workbook>.xlsx, and -View takes -In <the model>" }
if ($MenuLauncher) {
    # a host project's own menu, as the Start sheet links to it: a file name beside the workbook, or a path
    if (-not ($Xlsx -or $NewWorkbook -or $Refresh -or $Launchers)) { Fail "Build-Frame: -MenuLauncher goes with -Xlsx, -NewWorkbook, -Refresh or -Launchers: it names the menu the workbook's Start sheet links to" }
    $MenuLauncher = $MenuLauncher.Trim()
    if ($MenuLauncher.Length -eq 0 -or $MenuLauncher.IndexOfAny([char[]]@([char]34, [char]60, [char]62, [char]124, [char]42, [char]63)) -ge 0) { Fail "Build-Frame: -MenuLauncher takes the file name of the host project's menu, as the Start sheet links to it (-MenuLauncher CalcFlow.cmd)" }
}
if ($NewWorkbook) {
    if ($modes.Count -ne 0 -or -not $Out) { Fail "Build-Frame: -NewWorkbook takes -Out <name>.xlsx (and -Units, -SapVersion) only" }
} elseif ($modes.Count -ne 1) { Fail "Build-Frame: give one of -In <.s2k | .xlsx | .frame.json | .std | .cii | .toml | .pipe.json>, -NewWorkbook -Out <name>.xlsx, -Probe <folder>, -StdProbe <folder>, -ProbeCheck <SAP's export .s2k>" }
if ($Probe) {
    $dir = [IO.Path]::GetFullPath($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Probe))
    if (InRepo $dir) { Fail ("Build-Frame: refusing to write the probe inside the Pluto repo ({0}); pass -Probe <project dir>\probe" -f $repoRoot) }
    $null = [IO.Directory]::CreateDirectory($dir)
}
if ($StdProbe) {
    $sdir = [IO.Path]::GetFullPath($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($StdProbe))
    if (InRepo $sdir) { Fail ("Build-Frame: refusing to write the STAAD probe inside the Pluto repo ({0}); pass -StdProbe <project dir>\staad-probe" -f $repoRoot) }
    $null = [IO.Directory]::CreateDirectory($sdir)
}
if ($ProbeCheck) {
    if (-not (Test-Path -LiteralPath $ProbeCheck -PathType Leaf)) { Fail "Build-Frame: SAP's export not found: $ProbeCheck" }
    $exportPath = Full $ProbeCheck
    if ($ProbeFile) {
        if (-not (Test-Path -LiteralPath $ProbeFile -PathType Leaf)) { Fail "Build-Frame: probe not found: $ProbeFile" }
        $probePath = Full $ProbeFile
    } else {
        $probePath = [IO.Path]::Combine([IO.Path]::GetDirectoryName($exportPath), "probe-v22.s2k")
        if (-not (Test-Path -LiteralPath $probePath -PathType Leaf)) { Fail ("Build-Frame: no probe-v22.s2k beside {0}: pass -ProbeFile <the probe you imported>" -f $exportPath) }
    }
}
$kind = $null; $inPath = $null
if ($In) {
    if (-not (Test-Path -LiteralPath $In -PathType Leaf)) { Fail "Build-Frame: input not found: $In" }
    $inPath = Full $In
    $ext = [IO.Path]::GetExtension($inPath).ToLowerInvariant()
    if ($inPath.ToLowerInvariant().EndsWith(".frame.json")) { $kind = "json" }
    elseif ($inPath.ToLowerInvariant().EndsWith(".pipe.json") -or $ext -eq ".cii" -or $ext -eq ".toml") { $kind = "pipe" }
    elseif ($ext -eq ".s2k" -or $ext -eq ".`$2k") { $kind = "s2k" }
    elseif ($ext -eq ".std") { $kind = "std" }
    elseif ($ext -eq ".xlsx") { $kind = $(if (XlsxHas $inPath "pluto-pipe-workbook") { "pipe" } else { "xlsx" }) }
    else { Fail ("Build-Frame: {0}: give a SAP2000 .s2k (or .`$2k), a frame workbook .xlsx, a .frame.json model, a STAAD .std, or a CAESAR model (.cii, .toml, .pipe.json, its workbook) to seed one" -f $inPath) }
    if ($Refresh -and $kind -ne "xlsx") { Fail "Build-Frame: -Refresh takes -In <frame workbook>.xlsx" }
    if ($Launchers -and $kind -ne "xlsx") { Fail "Build-Frame: -Launchers takes -In <frame workbook>.xlsx" }
    if ($Launchers -and (InRepo ([IO.Path]::GetDirectoryName($inPath)))) { Fail ("Build-Frame: refusing to write launchers inside the Pluto repo ({0}): a project's workbook is kept outside it" -f $repoRoot) }
    if ($Menu -and $kind -ne "xlsx") { Fail "Build-Frame: -Menu takes -In <frame workbook>.xlsx" }
    if ($Menu -and ($S2k -or $Std -or $Xlsx -or $Json -or $Preview -or $View -or $Watch -or $Open -or $RunStaad -or $Refresh -or $Launchers -or $Merge -or $NewDesign)) { Fail "Build-Frame: -Menu is the workbook's menu, and its choices are the steps: give it -In <frame workbook>.xlsx (and -Out) only" }
    if ($View -and ($Refresh -or $Launchers)) { Fail "Build-Frame: -View shows a model it builds: not with -Refresh or -Launchers" }
    if ($View -and $Watch) { Fail "Build-Frame: -View is not for -Watch: it follows the workbook itself while it serves the viewer (every save rebuilds the viewer's files). Leave -Watch out." }
    if ($View -and ($ViewSeconds -lt 0 -or $ViewPort -lt 0 -or $ViewPort -gt 65535)) { Fail "Build-Frame: -ViewSeconds is a number of seconds, and -ViewPort a port (1 to 65535)" }
    if ($View) { $Preview = $true }
    if ($Watch -and $kind -ne "xlsx") { Fail "Build-Frame: -Watch follows a frame workbook: -In <name>.xlsx (a CAESAR model seeds once: -In <job> -Xlsx, then watch that workbook)" }
    if ($Watch -and -not ($S2k -or $Std -or $Json -or $Preview)) { $Preview = $true }
    if ($Open -and $Watch) { Fail "Build-Frame: -Open is not for -Watch (it would start SAP on every save)" }
    if ($Open) { $S2k = $true }
    if ($RunStaad -and $Watch) { Fail "Build-Frame: -RunStaad is not for -Watch (it would run STAAD on every save)" }
    if ($RunStaad -and $StaadSeconds -lt 1) { Fail "Build-Frame: -StaadSeconds is how long a STAAD run may take, in seconds: 1 or more" }
    if ($RunStaad) { $Std = $true }
    if ($NewDesign -and -not ($Xlsx -or $Std)) { Fail "Build-Frame: -NewDesign goes with -Xlsx (the starter in the workbook's STAAD sheets) or -Std (in that .std only)" }
    if ($Merge) {
        if ($kind -ne "s2k" -and $kind -ne "std") { Fail "Build-Frame: -Merge takes -In <SAP's .s2k> or -In <a .std>: the file whose model wins, the master filling in what its program has no place for" }
        if (-not (Test-Path -LiteralPath $Merge -PathType Leaf)) { Fail "Build-Frame: -Merge: master not found: $Merge" }
        $mergePath = Full $Merge
        if (-not ($mergePath.ToLowerInvariant().EndsWith(".xlsx") -or $mergePath.ToLowerInvariant().EndsWith(".frame.json"))) { Fail "Build-Frame: -Merge takes the master: a frame workbook (.xlsx) or a .frame.json" }
    }
}
$jobName = $null
if ($inPath) { $jobName = ([IO.Path]::GetFileName($inPath) -replace '\.(frame|pipe)\.json$', '' -replace '\.[^.]+$', '') -replace ' ', '_' }
if ($kind -eq "pipe") { $jobName = $jobName + "_sap" }   # the check model beside its CAESAR job, never over it
if ($kind -eq "std") { $jobName = $jobName + "_std" }    # STAAD's model beside the one its .std was written from, never over it
if ($Out) {
    $outBase = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out)
    if (($Out -match '[\\/]$') -or (Test-Path -LiteralPath $outBase -PathType Container)) { $outBase = [IO.Path]::Combine($outBase, $(if ($jobName) { $jobName } else { "frame" })) }
    elseif ($outBase -match '\.(s2k|xlsx)$') { $outBase = $outBase.Substring(0, $outBase.LastIndexOf('.')) }
} elseif ($inPath) {
    $outBase = [IO.Path]::Combine([IO.Path]::GetDirectoryName($inPath), $jobName)
    # a workbook beside an .s2k of its name that this runner did not write (SAP's export it was made from) writes
    # <name>_edit.*, so the SAP job is never written over
    if ($kind -eq "xlsx" -and (Test-Path -LiteralPath ($outBase + ".s2k") -PathType Leaf)) {
        $mine = $false
        try { $st0 = Get-Content -LiteralPath ($outBase + ".build.json") -Raw | ConvertFrom-Json; $mine = $st0.s2k -and $st0.s2k.sha256 -eq (FileSha ($outBase + ".s2k")) } catch { }
        if (-not $mine) { $outBase = $outBase + "_edit" }
    }
}
if ($outBase) {
    $outBase = [IO.Path]::GetFullPath($outBase)
    $s2kFile = $outBase + ".s2k"; $stdFile = $outBase + ".std"; $jsonFile = $outBase + ".frame.json"; $binFile = $outBase + ".bin"; $scFile = $outBase + ".features.json"; $stampFile = $outBase + ".build.json"
    $xlsxFile = $(if ($NewWorkbook -or $Xlsx) { $outBase + ".xlsx" } else { $inPath })
}
if ($S2k -or $Std -or $Json -or $Preview -or $Xlsx -or $NewWorkbook -or $Menu) {
    if (InRepo $outBase) { Fail ("Build-Frame: refusing to write {0}.* inside the Pluto repo ({1}): project outputs never land in Pluto. Pass -Out <project dir>\<name>." -f $outBase, $repoRoot) }
    foreach ($pair in @(@($S2k, $s2kFile, "-S2k"), @($Std, $stdFile, "-Std"), @($Json, $jsonFile, "-Json"), @($Xlsx, ($outBase + ".xlsx"), "-Xlsx"))) {
        if ($pair[0] -and $inPath -and $pair[1].Equals($inPath, [StringComparison]::OrdinalIgnoreCase)) { Fail ("Build-Frame: {0} would write over the input {1}; pass -Out <another name>" -f $pair[2], $inPath) }
    }
    $outDir = [IO.Path]::GetDirectoryName($outBase)
    if ($outDir) { $null = [IO.Directory]::CreateDirectory($outDir) }
}
$outs = @(); if ($S2k) { $outs += $s2kFile }; if ($Std) { $outs += $stdFile }; if ($Xlsx) { $outs += ($outBase + ".xlsx") }; if ($Json) { $outs += $jsonFile }; if ($Preview) { $outs += $binFile; $outs += $scFile }
if ($inPath) { Set-ReportDirs $outBase $inPath }
if ($inPath -and -not $Refresh -and -not $Menu) {
    if ($script:Tidy) {
        $kinds = @{ s2k = "a SAP2000 .s2k"; xlsx = "a frame workbook"; json = "a .frame.json model"; std = "a STAAD .std"; pipe = "a CAESAR model" }
        $names = @($outs | ForEach-Object { [IO.Path]::GetFileName($_) })
        $title = "Build-Frame  {0} ({1})  ->  {2}" -f [IO.Path]::GetFileName($inPath), $kinds[$kind], $(if ($names.Count) { $names -join ", " } else { "a report only" })
        Head $title (Folder-Lines $outBase $inPath)
    }
    else { Say "check" ("{0} ({1}) -> {2}" -f $inPath, $kind, $(if ($outs.Count) { $outs -join ", " } else { "no files (a report only)" })) }
}

# ---- -Menu: the workbook's menu. Each choice is this runner again, in a process of its own (so nothing loads here) ----
if ($Menu) {
    $menuSteps = @(
        @("1", "Write the STAAD model (.std)", @("-Std")),
        @("2", "Write it and run STAAD", @("-Std", "-RunStaad")),
        @("3", "Write the SAP2000 file (.s2k)", @("-S2k", "-Preview")),
        @("4", "Write it and open SAP2000", @("-S2k", "-Preview", "-Open")),
        @("5", "Write the viewer files", @("-Preview")),
        @("6", "Write them and open the 3D viewer", @("-View")))
    # what the menu was given goes to every step
    $more = @()
    if ($SapLibrary) { $more += @("-SapLibrary", $SapLibrary) }
    if ($ModelId) { $more += @("-ModelId", $ModelId) }
    if ($StaadProgram) { $more += @("-StaadProgram", $StaadProgram) }
    if ($StaadOptions) { $more += @("-StaadOptions", $StaadOptions) }
    if ($PSBoundParameters.ContainsKey("StaadSeconds")) { $more += @("-StaadSeconds", [string]$StaadSeconds) }
    if ($Force) { $more += "-Force" }
    if ($NoOpen) { $more += "-NoOpen" }
    if ($ViewSeconds -gt 0) { $more += @("-ViewSeconds", [string]$ViewSeconds) }
    if ($ViewPort -gt 0) { $more += @("-ViewPort", [string]$ViewPort) }
    $ps = (Get-Process -Id $PID).Path
    $piped = $false
    try { $piped = [Console]::IsInputRedirected } catch { }
    $ran = @()
    while ($true) {
        Write-Host ""
        Write-Host (Paint ("Pluto  {0}" -f [IO.Path]::GetFileName($inPath)) "1")
        Write-Host ("  in    " + [IO.Path]::GetDirectoryName($inPath))
        Write-Host ""
        foreach ($m in $menuSteps) { Write-Host ("  {0}  {1}" -f $m[0], $m[1]) }
        Write-Host "  Q  Quit"
        Write-Host ""
        Write-Host -NoNewline "Choose 1 to 6, or Q, then Enter: "
        $answer = [Console]::In.ReadLine()
        if ($null -eq $answer) { Write-Host ""; break }       # the input ended: no one to choose
        if ($piped) { Write-Host $answer }                     # (a piped answer does not show by itself)
        $answer = $answer.Trim()
        if ($answer -match '^(q|quit|exit)$') { break }
        $pick = $null
        foreach ($m in $menuSteps) { if ($m[0] -eq $answer) { $pick = $m } }
        if (-not $pick) { if ($answer) { Write-Host (Paint ("""{0}"" is not on the menu." -f $answer) "33") }; continue }
        Write-Host ""
        Write-Host (Paint ("{0}  {1}" -f $pick[0], $pick[1]) "1")
        $stepArgs = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", $PSCommandPath, "-In", $inPath, "-Out", $outBase) + $pick[2] + $more
        # the step takes this window: its report shows as it comes, and it asks its own questions here. With the
        # menu's input piped there is no one to ask, and the step gets an input that has ended
        $code = 1
        try {
            if ($piped) { $null | & $ps @stepArgs } else { & $ps @stepArgs }
            $code = $LASTEXITCODE
        } catch { Write-Host (Paint ("The step did not start: {0}" -f $_.Exception.Message) "31") }
        $ran += ("{""choice"":" + (Q $pick[0]) + ",""code"":" + $code + "}")
        Write-Host ""
        # how the step ended, by its exit code; what it did is in its own report, above
        if ($code -eq 0) { Write-Host (Paint ("Finished without an error: {0}." -f $pick[1]) "32") }
        elseif ($code -eq 3) { Write-Host (Paint ("Not written: {0} needs your yes, and there is no window to ask in." -f [IO.Path]::GetFileName($stdFile)) "33") }
        else { Write-Host (Paint ("Stopped with an error (exit code {1}): {0}. Its lines above say why." -f $pick[1], $code) "31") }
    }
    if (-not $script:Tidy) { Write-Output ("RESULT {""kind"":""menu"",""xlsx"":" + (Q $inPath) + ",""steps"":[" + ($ran -join ",") + "]}") }
    exit 0
}

# ---- load: the C# batch ----
$sw = [Diagnostics.Stopwatch]::StartNew()
if ($env:PLUTO_DLL) { Add-Type -Path $env:PLUTO_DLL; Say "load" ("{0} (PLUTO_DLL: a prebuilt assembly, for development)" -f $env:PLUTO_DLL) }
else {
    . (Join-Path (Join-Path (Split-Path -Parent $PSScriptRoot) "lib") "Config.ps1")
    Say "load" ("scripts\lib + scripts\arms compiled ({0:0.0}s)" -f $sw.Elapsed.TotalSeconds)
}

# ---- -Probe, -ProbeCheck ----
try {
    if ($Probe) {
        $v22 = [IO.Path]::Combine($dir, "probe-v22.s2k"); $v26 = [IO.Path]::Combine($dir, "probe-v26.s2k")
        [FrameProbe]::Write($v22, "22.0.0")
        [FrameProbe]::Write($v26, "26.3.0")
        Say "write" ("{0} and {1}: import the one for your SAP version, then export it again as {2}" -f $v22, $v26, [IO.Path]::Combine($dir, "probe.sap-export.s2k"))
        Result ("{""kind"":""probe"",""files"":[" + (Q $v22) + "," + (Q $v26) + "]}") "the two probe files written"
        exit 0
    }
    if ($StdProbe) {
        $pnotes = New-Object 'System.Collections.Generic.List[string]'
        $files = [FrameStdProbe]::Write($sdir, $(if ($SapVersion) { $SapVersion } else { "22.0.0" }), $pnotes)
        foreach ($n in $pnotes) { Say "notice" ("std: " + $n) }
        Say "write" ("{0}: import it in SAP2000 (edit its Version to Help > About's if SAP asks), run all cases, export joint displacements and reactions" -f $files[0])
        Say "write" ("{0}: open it in STAAD.Pro and run it; its .anl holds the same results" -f $files[1])
        Result ("{""kind"":""stdprobe"",""files"":[" + (Q $files[0]) + "," + (Q $files[1]) + "]}") "the STAAD probe's two files written"
        exit 0
    }
    if ($ProbeCheck) {
        $lines = [FrameProbe]::Check($probePath, $exportPath)
        $report = $exportPath + ".check.md"
        [IO.File]::WriteAllText($report, ([string]::Join("`n", $lines.ToArray()) + "`n"), (New-Object Text.UTF8Encoding($false)))
        Say "check" $lines[2]
        Say "write" ("{0}: the field-by-field report" -f $report)
        Result ("{""kind"":""probecheck"",""report"":" + (Q $report) + "}") "the report written"
        exit 0
    }
} catch { Fail (Innermost $_) }

# ---- -NewWorkbook: an empty model's workbook, written once ----
if ($NewWorkbook) {
    try {
        $go = Confirm-Workbook $xlsxFile $stampFile
        if ($go -eq "force") { Say "warn" ("-Force: replacing {0}, which {1}" -f $xlsxFile, $script:workbookWhy); $go = "backup" }
        if ($go -eq "keep") { Say "keep" ("{0}: kept as it is; nothing written" -f $xlsxFile); Result ("{""kind"":""new"",""xlsx"":null,""kept"":" + (Q $xlsxFile) + "}") "nothing written"; exit 0 }
        if ($go -eq "backup") { [IO.File]::Copy($xlsxFile, $xlsxFile + ".bak", $true); Say "write" ("{0}.bak: the workbook as it was" -f $xlsxFile) }
        $model = [FrameWorkbook]::Template($Units, $SapVersion)
        $run = [FrameWorkbookRun]::For($xlsxFile, $repoRoot, $null, $MenuLauncher)
        [FrameWorkbook]::Write($model, $xlsxFile, "a new model", $run)
        Set-StampXlsx $xlsxFile $stampFile "pluto-frame-build" ([DateTime]::UtcNow.ToString("yyyy-MM-ddTHH:mm:ssZ"))
        Say "write" ("{0}: an empty frame model ({1}) to edit in Excel; then Build-Frame.ps1 -In ""{0}"" -View" -f $xlsxFile, $model.Units)
        Write-Menu $run
        Result ("{""kind"":""new"",""xlsx"":" + (Q $xlsxFile) + ",""units"":" + (Q $model.Units) + ",""launcher"":" + (Q $script:menuFile) + ",""menu"":" + (Q $run.MenuCmd) + "}") "an empty workbook written"
        exit 0
    } catch { Fail (Innermost $_) }
}

# ---- -Launchers: the workbook's launcher (its menu) again, the workbook itself left as it is ----
if ($Launchers) {
    try {
        $run = [FrameWorkbookRun]::For($inPath, $repoRoot, $null, $MenuLauncher)
        Write-Menu $run
        # (the workbook is not opened here, so its Start sheet's link stays as it was written)
        if (-not $run.OwnMenu) { Say "menu" ("the workbook is untouched: its Start sheet's link is as it was written. -Refresh -MenuLauncher ""{0}"" points it at {0}" -f $run.MenuCmd) }
        Result ("{""kind"":""launchers"",""xlsx"":" + (Q $inPath) + ",""launcher"":" + (Q $script:menuFile) + ",""menu"":" + (Q $run.MenuCmd) + "}") $(if ($script:menuFile) { "the menu's launcher written" } else { "no launcher written" })
        exit 0
    } catch { Fail (Innermost $_) }
}

# ---- -Refresh: the workbook read (edits and all), then written over itself in this version's layout ----
if ($Refresh) {
    try {
        # the layout comes from the hidden base and the typed cells, so a workbook whose sheets do not build (yet)
        # refreshes too: its problems are said, and its new checks then show where they are
        try {
            $wb = [FrameWorkbook]::Read($inPath)
            Say "read" $wb.Summary()
            foreach ($w in $wb.Warnings) { Say "warn" $w }
        } catch {
            Say "warn" ("the sheets do not build yet, refreshed all the same (fix them in the refreshed workbook): {0}" -f (Innermost $_))
            $wb = [FrameWorkbook]::ReadBase($inPath)
        }
        $source = $wb.SourceName; if (-not $source) { $source = [IO.Path]::GetFileName($inPath) }
        $run = [FrameWorkbookRun]::For($inPath, $repoRoot, $null, $MenuLauncher)
        $tmp = $inPath + ".refresh.tmp"
        $notes = New-Object 'System.Collections.Generic.List[string]'
        [IO.File]::WriteAllBytes($tmp, [FrameWorkbook]::RefreshBytes($inPath, $wb, $source, $run, $notes))
        foreach ($n in $notes) { Say "keep" $n }
        $bak = $inPath + ".bak"
        try { [IO.File]::Replace($tmp, $inPath, $bak) }
        catch { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue; throw ("cannot replace {0} ({1}). Close it in Excel and run again." -f $inPath, $_.Exception.Message) }
        Say "write" ("{0}: refreshed to this version's layout; the previous file is {1}" -f $inPath, $bak)
        Write-Menu $run
        Result ("{""kind"":""refresh"",""xlsx"":" + (Q $inPath) + ",""backup"":" + (Q $bak) + ",""launcher"":" + (Q $script:menuFile) + ",""menu"":" + (Q $run.MenuCmd) + "}") "the workbook refreshed"
        exit 0
    } catch { Fail (Innermost $_) }
}

function Read-Stamp {
    if (-not (Test-Path -LiteralPath $stampFile -PathType Leaf)) { return $null }
    try { return (Get-Content -LiteralPath $stampFile -Raw | ConvertFrom-Json) } catch { return $null }
}

function Write-Stamp($s2kPart, $previewPart, $stdPart) {
    $o = Read-Stamp
    $sj = "null"; $pj = "null"; $tj = "null"; $xj = "null"
    if ($o -and $o.xlsx) { $xj = (ConvertTo-Json -InputObject $o.xlsx -Compress) }
    if ($s2kPart) { $sj = $s2kPart } elseif ($o -and $o.s2k) { $sj = (ConvertTo-Json -InputObject $o.s2k -Compress) }
    if ($previewPart) { $pj = $previewPart } elseif ($o -and $o.preview) { $pj = (ConvertTo-Json -InputObject $o.preview -Compress) }
    if ($stdPart) { $tj = $stdPart } elseif ($o -and $o.std) { $tj = (ConvertTo-Json -InputObject $o.std -Compress) }
    [IO.File]::WriteAllText($stampFile, "{""format"":""pluto-frame-build"",""s2k"":" + $sj + ",""preview"":" + $pj + ",""std"":" + $tj + ",""xlsx"":" + $xj + "}", (New-Object Text.UTF8Encoding($false)))
}

# an existing .s2k may be replaced when this runner wrote it, when it is the model's own source, or when nothing in it
# would change; otherwise it was changed outside (SAP, a person) and -Force is needed
function Check-Target([byte[]]$bytes, $model) {
    if (-not (Test-Path -LiteralPath $s2kFile -PathType Leaf)) { return }
    $st = Read-Stamp
    if ($st -and $st.s2k -and $st.s2k.sha256 -eq (FileSha $s2kFile)) { return }
    $old = ReadShared $s2kFile
    if ([S2kDoc]::SameBytes($old, $bytes)) { return }
    if ($model.Source -and [S2kDoc]::SameBytes($old, $model.Source.ToBytes())) { return }
    if ($Force) { Say "warn" ("-Force: replacing {0}, changed outside this runner" -f $s2kFile); return }
    $a = [Text.Encoding]::GetEncoding(28591).GetString($old) -split "`r?`n"; $b = [Text.Encoding]::GetEncoding(28591).GetString($bytes) -split "`r?`n"
    $only = @(Compare-Object -ReferenceObject $a -DifferenceObject $b | Where-Object { $_.InputObject.Trim().Length -gt 0 } | Select-Object -First 6)
    foreach ($d in $only) { Say "target" ("{0} {1}" -f $(if ($d.SideIndicator -eq "<=") { "only in the file:" } else { "only in this model:" }), $d.InputObject.Trim()) }
    throw ("{0} was changed since this runner wrote it (by SAP or by hand); the first differences are listed above. Make the workbook again from it (-In {1} -Xlsx), write elsewhere (-Out), or -Force to replace it." -f $s2kFile, [IO.Path]::GetFileName($s2kFile))
}

# An existing .std is never written over without a yes. Returns "write", "same" (nothing to write: the same bytes, or
# the file is this very model already -- the stamp says the .std on disk was read into, or written as, this model) or
# "keep" (the answer was no). $script:stdCopy: the .std there is not this runner's own writing (the model a workbook
# was read from; one STAAD saved its edits into), so it is kept as a dated copy before it is replaced.
# Asked in the window, every time; -Force says yes beforehand. With no window to ask in (input or output redirected,
# as when another script shows this runner's lines) it throws with $script:needsYes set: the run ends with exit code
# 3 and RESULT {"needsYes":true ...}, nothing written, and the caller asks.
function Confirm-Std([byte[]]$bytes, [string]$hash) {
    $script:stdCopy = $false; $script:needsYes = $false
    if (-not (Test-Path -LiteralPath $stdFile -PathType Leaf)) { return "write" }
    $old = ReadShared $stdFile
    if ([S2kDoc]::SameBytes($old, $bytes)) { return "same" }
    $st = Read-Stamp
    $stamped = $st -and $st.std -and $st.std.sha256 -eq (FileSha $stdFile)
    if ($stamped -and $st.std.model -eq $hash) { return "same" }
    $own = $stamped -and -not ($st.std.PSObject.Properties["own"] -and $st.std.own -eq $false)
    $script:stdCopy = -not $own
    $name = [IO.Path]::GetFileName($stdFile)
    $what = $(if ($own) { "{0} was written from the workbook before, and the workbook has changed since." -f $name }
              elseif ($stamped) { "{0} is the model the workbook was read from, and the workbook has changed since." -f $name }
              else { "{0} was not written by this tool, or was changed since (STAAD.Pro saves its edits into it)." -f $name })
    $kept = $(if ($own) { "" } else { " The model as it is now is kept beside it as a dated copy." })
    if ($Force) {
        if (-not $own) { Say "warn" ("-Force: writing over {0}, which this runner did not write" -f $stdFile) }
        return "write"
    }
    $c = -1
    if (-not [Console]::IsInputRedirected -and -not [Console]::IsOutputRedirected) {
        $choices = [Management.Automation.Host.ChoiceDescription[]]@(
            (New-Object Management.Automation.Host.ChoiceDescription "&Write over it", ("Write the workbook's model as " + $name)),
            (New-Object Management.Automation.Host.ChoiceDescription "&Keep it", "Keep the .std as it is: nothing is written"))
        $ask = "{0} Writing it puts the workbook's model in its place, in this tool's own writing of it.{1}" -f $what, $kept
        try { $c = $Host.UI.PromptForChoice(("Write over {0}?" -f $name), $ask, $choices, 1) } catch { $c = -1 }
    }
    if ($c -eq 0) { return "write" }
    if ($c -eq 1) { return "keep" }
    $script:needsYes = $true
    throw (New-Object InvalidOperationException(("{0} Writing over it needs your yes: run this in a window to be asked, or say yes beforehand with -Force.{1}" -f $what, $kept)))
}

# ---- -View: Pluto's viewer with the model just written ----
# A page opened as a file may not read the files beside it, so the viewer and the model are served to this machine
# only: http://localhost:<port>/ gives the repo's viewer\ folder, and /model/<name> the model's two files (no other
# file of the model's folder). The viewer loads them from its address (index.html?bin=...&features=...) and can
# read them again (Reload, Auto-reload: a HEAD for each file's time and size).
# A frame workbook is followed while its viewer is served (2026-12-09): a save of it writes the two files again
# (Update-View), and the viewer is opened with Auto-reload on, so the model shown follows the workbook.

# the state of the input file that a save changes: its time and size ("" when it is not there)
function Input-State {
    $fi = New-Object IO.FileInfo($inPath)
    if (-not $fi.Exists) { return "" }
    return ("{0}|{1}" -f $fi.LastWriteTimeUtc.Ticks, $fi.Length)
}

# The viewer's two files written again from the workbook as it was just saved, while the viewer is served. Only
# those two: what else this run was asked for (-S2k, -Std, -Xlsx, -Json, STAAD, SAP) was written once, before the
# viewer opened, and a save does not write it again. A save that does not build leaves the files of the last one
# that did, and says why here. Sets $script:viewBuilt (whether it built); its lines go to the report, as a build's do
# (so nothing is returned: what a function returns here would take those lines with it).
function Update-View {
    $was = @{ S2k = $S2k; Std = $Std; Xlsx = $Xlsx; Json = $Json; RunStaad = $RunStaad; Open = $Open; Outs = $outs }
    $script:S2k = $false; $script:Std = $false; $script:Xlsx = $false; $script:Json = $false; $script:RunStaad = $false; $script:Open = $false
    $script:outs = @($binFile, $scFile)
    $script:viewUpdate = $true
    $script:viewBuilt = $false
    try { Build-Once; $script:viewBuilt = $true }
    catch {
        Say "error" (BuildError $_)
        Say "view" "The viewer keeps the model of the last save that built. Correct the workbook and save it again."
    }
    finally {
        $script:viewUpdate = $false
        $script:S2k = $was.S2k; $script:Std = $was.Std; $script:Xlsx = $was.Xlsx; $script:Json = $was.Json; $script:RunStaad = $was.RunStaad; $script:Open = $was.Open
        $script:outs = $was.Outs
    }
}

# a port nothing listens on
function Free-Port {
    $l = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0)
    $l.Start()
    try { return ([Net.IPEndPoint]$l.LocalEndpoint).Port } finally { $l.Stop() }
}

# the listener, started: on -ViewPort, else on a free port (three tries: another program may take the port between the
# look and the start). Sets $script:served (the listener) and $script:servedPort; throws when none starts.
# (Not $script:viewPort: PowerShell's names take no account of capitals, and that is the -ViewPort parameter.)
function Start-ViewListener {
    $script:served = $null; $script:servedPort = 0
    $last = $null
    for ($try = 0; $try -lt 3; $try++) {
        $port = $(if ($ViewPort -gt 0) { $ViewPort } else { Free-Port })
        $l = New-Object Net.HttpListener
        try {
            $l.Prefixes.Add(("http://localhost:{0}/" -f $port))
            $l.Start()
            $script:served = $l; $script:servedPort = $port
            return
        } catch {
            $last = $_
            try { $l.Close() } catch { }
            if ($ViewPort -gt 0) { break }
        }
    }
    throw $last
}

# one request answered: GET or HEAD of a viewer file or of one of the model's two; anything else is not found
function Answer-View($context, [string]$viewerDir, $modelFiles) {
    $req = $context.Request; $res = $context.Response
    try {
        # the path as the browser sent it (a name with a % in it stays exact), without its query
        $path = $req.RawUrl
        if (-not $path -or -not $path.StartsWith("/")) { $path = $req.Url.AbsolutePath }
        $at = $path.IndexOf('?'); if ($at -ge 0) { $path = $path.Substring(0, $at) }
        $path = [Uri]::UnescapeDataString($path)
        if ($path -eq "/") { $path = "/index.html" }
        $file = $null
        if ($modelFiles.ContainsKey($path)) { $file = $modelFiles[$path] }
        elseif (-not $path.StartsWith("/model/")) {
            $sep = [IO.Path]::DirectorySeparatorChar
            $full = [IO.Path]::GetFullPath([IO.Path]::Combine($viewerDir, $path.TrimStart('/').Replace('/', $sep)))
            if ($full.StartsWith($viewerDir + $sep, [StringComparison]::OrdinalIgnoreCase)) { $file = $full }
        }
        if ($req.HttpMethod -ne "GET" -and $req.HttpMethod -ne "HEAD") { $res.StatusCode = 405 }
        elseif (-not $file -or -not (Test-Path -LiteralPath $file -PathType Leaf)) { $res.StatusCode = 404 }
        else {
            $types = @{ ".html" = "text/html; charset=utf-8"; ".js" = "text/javascript; charset=utf-8"; ".css" = "text/css; charset=utf-8"; ".json" = "application/json" }
            $type = $types[[IO.Path]::GetExtension($file).ToLowerInvariant()]
            $res.ContentType = $(if ($type) { $type } else { "application/octet-stream" })
            # never from the browser's cache: the model is written again, and so is the viewer
            $res.Headers["Cache-Control"] = "no-store"
            $info = New-Object IO.FileInfo($file)
            $res.Headers["Last-Modified"] = $info.LastWriteTimeUtc.ToString("r")
            if ($req.HttpMethod -eq "HEAD") { $res.ContentLength64 = $info.Length }
            else {
                $bytes = ReadShared $file
                $res.ContentLength64 = $bytes.Length
                $res.OutputStream.Write($bytes, 0, $bytes.Length)
            }
        }
    } catch { try { $res.StatusCode = 500 } catch { } }
    finally { try { $res.Close() } catch { } }
}

# The viewer shown, then served until Enter (-ViewSeconds: until then; with no window to press Enter in, 60 s).
# Where the listener does not start: the viewer opened as a file, the model's folder opened, the two files named.
# -NoOpen opens nothing. Sets $script:viewJson, the RESULT's "view" part; its lines go to the report (not captured)
function Show-Viewer {
    $viewerDir = [IO.Path]::Combine($repoRoot, "viewer")
    $index = [IO.Path]::Combine($viewerDir, "index.html")
    if (-not (Test-Path -LiteralPath $index -PathType Leaf)) { throw (New-Object InvalidOperationException(("Pluto's viewer is not at {0}; the viewer files are written" -f $index))) }
    $folder = [IO.Path]::GetDirectoryName($binFile)
    $binName = [IO.Path]::GetFileName($binFile); $scName = [IO.Path]::GetFileName($scFile)
    $why = ""
    try { Start-ViewListener } catch { $why = Innermost $_ }
    if (-not $script:served) {
        Say "view" ("The viewer cannot be served on this machine ({0}): {1}." -f $why, $(if ($NoOpen) { "open it as a file, " + $index } else { "it is opened as a file" })) "33"
        if (-not $NoOpen) {
            foreach ($target in @($index, $folder)) { try { Start-Process -FilePath $target } catch { Say "view" ("{0} did not open: open it yourself" -f $target) "33" } }
        }
        Say "view" ("In the viewer, Choose files... and pick {0} and {1} together, in the model's folder: {2}" -f $binName, $scName, $folder)
        $script:viewJson = "{""served"":false,""url"":null,""why"":" + (Q $why) + ",""viewer"":" + (Q $index) + "}"
        return
    }
    $listener = $script:served
    try {
        # the viewer reads its address once (bin=model/<name>), then asks for that: the name is escaped for both
        $modelFiles = @{ ("/model/" + $binName) = $binFile; ("/model/" + $scName) = $scFile }
        $url = "http://localhost:{0}/index.html?bin=model/{1}&features=model/{2}" -f $script:servedPort, [Uri]::EscapeDataString([Uri]::EscapeDataString($binName)), [Uri]::EscapeDataString([Uri]::EscapeDataString($scName))
        # a frame workbook is followed while this serves: the viewer opens with Auto-reload on
        $follow = ($kind -eq "xlsx")
        if ($follow) { $url += "&auto=1" }
        Say "view" ("Pluto's viewer with {0}: {1}" -f $binName, $url)
        if (-not $NoOpen) { try { Start-Process -FilePath $url } catch { Say "view" ("No browser opened ({0}): open the address above yourself." -f (Innermost $_)) "33" } }
        $window = $false
        try { $window = -not [Console]::IsInputRedirected } catch { }
        $limit = $ViewSeconds
        if ($limit -le 0 -and -not $window) { $limit = 60 }
        if ($limit -gt 0) { Say "view" ("This run serves it for {0} s, then stops." -f $limit) }
        else { Say "view" "This window serves it: press Enter here to stop. (The viewer keeps what it shows, and can no longer reload.)" }
        if ($follow) { Say "view" ("It follows {0}: save the workbook, and the viewer shows the model as saved a few seconds later." -f [IO.Path]::GetFileName($inPath)) }
        # (keys typed before this line are not an answer to it)
        if ($window) { try { while ([Console]::KeyAvailable) { $null = [Console]::ReadKey($true) } } catch { } }
        $clock = [Diagnostics.Stopwatch]::StartNew(); $answered = 0
        # the workbook as the model shown was built from; a state seen that differs, and since when (a save must hold
        # still before it is read: Excel writes the file in steps)
        $built = $script:builtFrom; $seen = $null; $seenAt = 0.0; $looked = 0.0; $updates = 0
        $next = $listener.GetContextAsync()
        while ($true) {
            $ready = $false
            try { $ready = $next.Wait(200) } catch { break }      # the listener ended
            if ($ready) { Answer-View $next.Result $viewerDir $modelFiles; $answered++; $next = $listener.GetContextAsync() }
            if ($limit -gt 0 -and $clock.Elapsed.TotalSeconds -ge $limit) { break }
            if ($follow -and ($clock.Elapsed.TotalSeconds - $looked) -ge 0.5) {
                $looked = $clock.Elapsed.TotalSeconds
                $state = Input-State
                if (-not $state -or $state -eq $built) { $seen = $null }
                elseif ($state -ne $seen) { $seen = $state; $seenAt = $looked }
                elseif (($looked - $seenAt) -ge 0.6) {
                    $built = $state; $seen = $null
                    Say "view" ("{0} -- {1} saved: the viewer's files are written again" -f [DateTime]::Now.ToString("HH:mm:ss"), [IO.Path]::GetFileName($inPath))
                    Update-View
                    if ($script:viewBuilt) { $updates++ }
                }
            }
            if ($window) {
                $enter = $false
                try { while ([Console]::KeyAvailable) { if ([Console]::ReadKey($true).Key -eq [ConsoleKey]::Enter) { $enter = $true } } }
                catch { $window = $false; if ($limit -le 0) { $limit = [int]$clock.Elapsed.TotalSeconds + 60 } }      # no keys to read after all
                if ($enter) { break }
            }
        }
        Say "view" ("No longer served ({0} request{1} answered{2})." -f $answered, $(if ($answered -eq 1) { "" } else { "s" }), $(if ($updates -gt 0) { "; the viewer's files written again {0} time{1}" -f $updates, $(if ($updates -eq 1) { "" } else { "s" }) } else { "" }))
        $script:viewJson = "{""served"":true,""url"":" + (Q $url) + ",""port"":" + $script:servedPort + ",""requests"":" + $answered + ",""follows"":" + $(if ($follow) { "true" } else { "false" }) + ",""updates"":" + $updates + "}"
    } finally {
        try { $listener.Stop() } catch { }
        try { $listener.Close() } catch { }
        $script:served = $null
    }
}

function Build-Once {
    $script:step = "reading " + [IO.Path]::GetFileName($inPath)
    $script:sw.Reset(); $script:sw.Start()
    # (the input as it is when it is read: -View holds the workbook against this, and a save since is built again)
    if (-not $script:viewUpdate) { $script:builtFrom = Input-State }
    Reset-Report
    $now = [DateTime]::UtcNow.ToString("yyyy-MM-ddTHH:mm:ssZ")
    # the workbook question first, before any file is written
    $xlsxGo = $(if ($Xlsx) { Confirm-Workbook ($outBase + ".xlsx") $stampFile } else { $null })
    if ($xlsxGo -eq "force") { Say "warn" ("-Force: replacing {0}, which {1}" -f ($outBase + ".xlsx"), $script:workbookWhy); $xlsxGo = "backup" }
    $inSha = FileSha $inPath
    $identical = $null
    $warnings = @()
    $menuJson = ""
    if ($kind -eq "s2k") {
        $bytes = ReadShared $inPath
        $doc = [S2kDoc]::Parse($bytes)
        $model = [FrameS2k]::Read($doc)
        $identical = [S2kDoc]::SameBytes($bytes, [FrameS2k]::ToBytes($model))
        if ($identical) { Say "read" ("{0}: read losslessly (written back byte for byte)" -f $inPath) }
        else { Say "warn" ("{0}: written back, it is NOT the same bytes; outputs keep the model, check them before use" -f $inPath) }
    } elseif ($kind -eq "pipe") {
        $script:step = "seeding the check model from " + [IO.Path]::GetFileName($inPath)
        $rw = New-Object 'System.Collections.Generic.List[string]'
        $pipe = [PipeToFrame]::LoadPipe($inPath, $rw)
        foreach ($w in $rw) { Say "warn" $w; $warnings += $w }
        Say "read" ("{0}: a CAESAR model, {1} elements, {2} restraints, {3} hangers" -f $inPath, $pipe.Elements.Count, $pipe.Restraints.Count, $pipe.Hangers.Count)
        $sw2 = New-Object 'System.Collections.Generic.List[string]'; $sn2 = New-Object 'System.Collections.Generic.List[string]'
        [PipeToFrame]::AppendixD = [bool]$AppendixD
        try { $model = [PipeToFrame]::Build($pipe, $(if ($SapVersion) { $SapVersion } else { "22.0.0" }), $sw2, $sn2) }
        catch {
            $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }
            if ($e -isnot [PipeToFrameRefusal]) { throw }
            foreach ($i in $e.Items) { Say "refuse" $i }
            throw (New-Object InvalidOperationException(("the check model cannot hold the {0} item(s) above yet; nothing is written" -f $e.Items.Count)))
        }
        foreach ($w in $sw2) { Say "warn" ("check model: " + $w); $warnings += ("check model: " + $w) }
        foreach ($n in $sn2) { Say "notice" ("check model: " + $n) }
        Say "seed" ("the structural check model of the pipe (seeded once: edit it in its frame workbook, -Xlsx)")
    } elseif ($kind -eq "std") {
        $script:step = "reading the STAAD .std " + [IO.Path]::GetFileName($inPath)
        $rn = New-Object 'System.Collections.Generic.List[string]'
        # a TABLE ST shape picked in STAAD (no SAP row in the file) is read from SAP's section library
        if ($SapLibrary -and -not (Test-Path -LiteralPath $SapLibrary -PathType Container)) { throw (New-Object InvalidOperationException(("-SapLibrary {0}: no such folder" -f $SapLibrary))) }
        $stdLib = $(if ($SapLibrary) { [IO.Path]::GetFullPath($SapLibrary) } else { $null })
        try { $model = [StdToFrame]::Read($inPath, $SapVersion, $rn, $stdLib) }
        catch {
            $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }
            if ($e -isnot [StdToFrameRefusal]) { throw }
            foreach ($i in $e.Items) { Say "refuse" $i }
            throw (New-Object InvalidOperationException(("the frame model cannot hold the {0} item(s) above exactly; nothing is written" -f $e.Items.Count)))
        }
        # the check: the model written back as a .std is the file's model, object by object, to the file's digits
        $back = $null
        try { $back = [FrameStd]::ToText($model, [IO.Path]::GetFileName($inPath), (New-Object 'System.Collections.Generic.List[string]')) }
        catch {
            $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }
            if ($e -isnot [FrameStdRefusal]) { throw }
            Say "warn" ("written back as a .std, the model is refused: " + ($e.Items -join " | "))
        }
        $diff = $(if ($null -ne $back) { [StdToFrame]::Differences($inPath, $back, 6) } else { $null })
        $identical = ($null -ne $back) -and ($null -eq $diff)
        if ($identical) { Say "read" ("{0}: read exactly (written back with -Std, the model is the file's, object by object, to its digits)" -f $inPath) }
        else {
            foreach ($d in @($diff)) { if ($d) { Say "warn" ("written back: " + $d) } }
            Say "warn" ("{0}: written back with -Std, the model is NOT the file's (the first differences are listed above); check the outputs before use" -f $inPath)
        }
        foreach ($n in $rn) { Say "notice" ("std read: " + $n) }
    } elseif ($kind -eq "xlsx") {
        $wb = [FrameWorkbook]::Read($inPath)
        $model = $wb.Model
        Say "read" ("{0}: {1}" -f $inPath, $wb.Summary())
        foreach ($w in $wb.Warnings) { Say "warn" $w; $warnings += $w }
    } else {
        $model = [FrameModelJson]::Read((ReadSharedText $inPath))
        Say "read" ("{0}: the frame model" -f $inPath)
    }
    if ($Merge) {
        # the file's model wins; the master (the workbook it was written from) fills in what that program has no place for
        $script:step = "merging the master " + [IO.Path]::GetFileName($mergePath)
        $master = $(if ($mergePath.ToLowerInvariant().EndsWith(".xlsx")) { ([FrameWorkbook]::Read($mergePath)).Model } else { [FrameModelJson]::Read((ReadSharedText $mergePath)) })
        [void][StaadDesign]::Adopt($master, $null)
        $mn = New-Object 'System.Collections.Generic.List[string]'
        $model = [FrameMerge]::Merge($model, $master, $kind, $mn)
        foreach ($n in $mn) { Say "merge" ($n -replace '^merge: ', '') }
        Say "merge" ("{0} with {1}: the file's model, the master's {2} added" -f [IO.Path]::GetFileName($inPath), [IO.Path]::GetFileName($mergePath), $(if ($kind -eq "s2k") { "STAAD data" } else { "SAP-only data" }))
    }
    # STAAD's design (StaadDesign) rides in the model: a frame's parameters on the frame, the sets, rows by list and run
    # in tables of Pluto's own. An older model's STAAD commands, carried as written, are read into it
    $an = New-Object 'System.Collections.Generic.List[string]'
    if ([StaadDesign]::Adopt($model, $an)) { foreach ($n in $an) { Say "notice" ("design: " + $n) } }
    # a design workbook of the day before this layout (<model>.design.xlsx) is no longer read: say so, once per run
    $oldDesign = $(if ($kind -eq "xlsx") { [IO.Path]::Combine([IO.Path]::GetDirectoryName($inPath), [IO.Path]::GetFileNameWithoutExtension($inPath) + ".design.xlsx") } else { $null })
    if ($Std -and $oldDesign -and (Test-Path -LiteralPath $oldDesign -PathType Leaf)) {
        Say "warn" ("{0} is no longer read: the STAAD design is in the workbook itself (the Frames rows' STAAD block, and the STAAD sets / parameters / run sheets). Make the workbook again from its .std (-In <x>.std -Xlsx), or type the design there" -f $oldDesign)
        $warnings += "an older .design.xlsx beside the workbook is not read"
    }
    if ($NewDesign) {
        # a starter for a model with none (one from SAP): set 1, Pluto's prints and CHECK CODE ALL
        if (-not ([StaadDesign]::Of($model)).Empty -or [StaadDesign]::HasMembers($model)) { Say "notice" "-NewDesign: the model has a STAAD design already, which is kept" }
        else {
            $starter = [StaadDesign]::Template($model, [FrameStd]::StaadUnits($model))
            [void]$starter.Store($model)
            Say "design" ("a starter STAAD design: set 1 (AISC UNIFIED 2016, LRFD, {0}), Pluto's prints and CHECK CODE ALL{1}" -f $starter.Units, $(if ($Xlsx) { "; type each frame's parameters on its Frames row" } else { " (this run only: -Xlsx keeps it in a workbook)" }))
        }
    }
    if ($Xlsx) {
        # a workbook says what SAP analyses: a frame SAP's automatic mesh joins to joints on its span is split there
        # (FrameMesh), the pieces keeping its section, insertion point and the rest; every output of this run takes them
        $script:step = "splitting frames at the joints SAP's automatic mesh joins them to"
        $split = New-Object 'System.Collections.Generic.Dictionary[string,System.Collections.Generic.List[string]]'
        $unsplit = New-Object 'System.Collections.Generic.Dictionary[string,string]'
        $held = New-Object 'System.Collections.Generic.List[string]'
        $model = [FrameMesh]::SplitAtJoints($model, $split, $unsplit, $held)
        foreach ($k in $split.Keys) { Say "split" ("frame {0} into {1}, at the joint(s) SAP's automatic mesh joins it to (SAP analyses it so already)" -f $k, ($split[$k] -join " ")) }
        foreach ($k in $unsplit.Keys) { Say "warn" ("frame {0}: SAP's automatic mesh joins it to joints along its length, and it is not split: {1}" -f $k, $unsplit[$k]); $warnings += ("frame " + $k + " not split") }
        if ($held.Count -gt 0) { Say "warn" ("split at joints held to ground, so the frames are held there, in SAP as in the workbook: {0}. A seeded support point meant to sit on the steel is still held: free it on the Joints sheet" -f ($held -join "; ")) }
    }
    $counts = "{0} joints, {1} frames, {2} sections, {3} materials, {4} link properties, {5} links, {6} groups, {7} load patterns, {8} loads, {9} cases, {10} combinations; units {11}" -f `
        $model.Joints.Count, $model.Frames.Count, $model.Sections.Count, $model.Materials.Count, $model.LinkProps.Count, $model.Links.Count, $model.Groups.Count, `
        $model.Patterns.Count, $model.Loads.Count, $model.Cases.Count, $model.Combos.Count, $model.Units
    if ($script:Tidy) {
        # the counts that are not zero
        $has = @()
        foreach ($c in @(@($model.Joints.Count, "joint"), @($model.Frames.Count, "frame"), @($model.Sections.Count, "section"), @($model.Materials.Count, "material"), @($model.LinkProps.Count, "link property"),
                         @($model.Links.Count, "link"), @($model.Groups.Count, "group"), @($model.Patterns.Count, "load pattern"), @($model.Loads.Count, "load"), @($model.Cases.Count, "case"), @($model.Combos.Count, "combination"))) {
            if ($c[0] -gt 0) { $has += ("{0} {1}" -f $c[0], $(if ($c[0] -eq 1) { $c[1] } elseif ($c[1].EndsWith("y")) { $c[1].Substring(0, $c[1].Length - 1) + "ies" } else { $c[1] + "s" })) }
        }
        Say "model" (($has -join ", ") + "; units " + $model.Units)
    }
    else { Say "model" $counts }
    $notes = New-Object 'System.Collections.Generic.List[string]'
    if ($S2k) {
        # catalog sections: their library files, as SAP will look for them (a missing one becomes a section of all ones)
        $script:step = "checking catalog sections against SAP's section library"
        $lib = $(if ($SapLibrary) { [IO.Path]::GetFullPath($SapLibrary) } else { [FrameSapLibrary]::Folder($model.Version) })
        if ($SapLibrary -and -not (Test-Path -LiteralPath $lib -PathType Container)) { throw (New-Object InvalidOperationException(("-SapLibrary {0}: no such folder" -f $SapLibrary))) }
        $libRefused = [FrameSapLibrary]::Check($model, $lib, $notes)
        if ($libRefused.Count -gt 0) {
            foreach ($i in $libRefused) { Say "refuse" $i }
            throw (New-Object InvalidOperationException(("SAP: the {0} catalog section(s) above would not come into SAP as written; {1} is not written" -f $libRefused.Count, $s2kFile)))
        }
    }
    $hash = [FrameModelJson]::Hash($model)
    $script:step = "writing the .s2k"
    $doc = [FrameS2k]::ToDoc($model, $notes)
    foreach ($n in $notes) { Say "notice" $n }
    # STAAD's own commands and load numbers (the workbook's STAAD sheets) are for -Std: SAP gets none of them
    $staadRows = [StaadCarry]::StripForSap($doc)
    if ($staadRows -gt 0 -and ($S2k -or $Open)) { Say "notice" ("the model's STAAD data ({0} rows: its design, and its load and envelope numbers) is for -Std only: the .s2k leaves it out" -f $staadRows) }

    if ($S2k) {
        $bytes = $doc.ToBytes()
        Check-Target $bytes $model
        [IO.File]::WriteAllBytes($s2kFile, $bytes)
        Say "write" ("{0}: for SAP2000 (File > Import > SAP2000 .s2k)" -f $s2kFile)
        Write-Stamp ("{""sha256"":" + (Q (FileSha $s2kFile)) + ",""model"":" + (Q $hash) + ",""input"":" + (Q $inPath) + ",""inputSha256"":" + (Q $inSha) + ",""written"":" + (Q $now) + "}") $null
    }
    $stdNotes = New-Object 'System.Collections.Generic.List[string]'
    $stdGo = ""
    if ($Std) {
        $script:step = "writing the STAAD .std"
        try { $text = [FrameStd]::ToText($model, [IO.Path]::GetFileName($inPath), $stdNotes) }
        catch {
            $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }
            if ($e -isnot [FrameStdRefusal]) { throw }
            foreach ($i in $e.Items) { Say "refuse" $i }
            throw (New-Object InvalidOperationException(("STAAD: the {0} item(s) above cannot be written exactly; {1} is not written" -f $e.Items.Count, $stdFile)))
        }
        foreach ($n in $stdNotes) { Say "notice" ("std: " + $n) }
        $bytes = (New-Object Text.UTF8Encoding($false)).GetBytes($text)
        $stdGo = Confirm-Std $bytes $hash
        # a .std that would not change is left as it is: its time says when the model last changed, and that is what
        # tells whether the results beside it (.anl) are still its own (CalcFlow's Run all runs STAAD by it)
        if ($stdGo -eq "same") {
            Say "write" ("{0}: unchanged, left as it is" -f $stdFile)
            # (the stamp follows the workbook as it is saved now; whether the file is this runner's own writing stays as it was)
            $st1 = Read-Stamp
            $ownNow = -not ($st1 -and $st1.std -and $st1.std.PSObject.Properties["own"] -and $st1.std.own -eq $false -and $st1.std.sha256 -eq (FileSha $stdFile))
            Write-Stamp $null $null ("{""sha256"":" + (Q (FileSha $stdFile)) + ",""model"":" + (Q $hash) + ",""input"":" + (Q $inPath) + ",""inputSha256"":" + (Q $inSha) + ",""written"":" + (Q $now) + ",""own"":" + $(if ($ownNow) { "true" } else { "false" }) + "}")
        }
        elseif ($stdGo -eq "keep") {
            Say "keep" ("{0}: kept as it is, at your word. The workbook's changes are not in it" -f $stdFile)
        }
        else {
            if ($script:stdCopy) {
                $copy = [IO.Path]::Combine([IO.Path]::GetDirectoryName($stdFile), ([IO.Path]::GetFileNameWithoutExtension($stdFile) + " (before " + [DateTime]::Now.ToString("yyyy-MM-dd HHmmss") + ").std"))
                [IO.File]::Copy($stdFile, $copy, $true)
                Say "write" ("{0}: the model as it was" -f $copy)
            }
            [IO.File]::WriteAllBytes($stdFile, $bytes)
            Say "write" ("{0}: for STAAD.Pro (File > Open)" -f $stdFile)
            Write-Stamp $null $null ("{""sha256"":" + (Q (FileSha $stdFile)) + ",""model"":" + (Q $hash) + ",""input"":" + (Q $inPath) + ",""inputSha256"":" + (Q $inSha) + ",""written"":" + (Q $now) + ",""own"":true}")
        }
    }
    if ($Open) {
        # the SAP controller in a process of its own (its Add-Type batch holds SAP2000v1.dll), on a SAP of its own
        $runSap = [IO.Path]::Combine($repoRoot, "scripts", "sap", "Run-Sap.ps1")
        $ps = [IO.Path]::Combine($env:SystemRoot, "System32", "WindowsPowerShell", "v1.0", "powershell.exe")
        Say "open" ("SAP2000: importing {0} in a SAP of its own ..." -f $s2kFile)
        $lines = @(& $ps -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $runSap -Open $s2kFile -Stamp -NewInstance -KeepOpen 2>&1 | ForEach-Object { "$_" })
        foreach ($l in $lines) { if ($l -notlike "RESULT *") { if ($script:Tidy) { Line "sap" $l "" "90" } else { Write-Output ("   sap: " + $l) } } }
        $last = $lines | Where-Object { $_ -like "RESULT *" } | Select-Object -Last 1
        if (-not $last) { throw "SAP2000: Run-Sap.ps1 gave no result (see its lines above)" }
        $sr = $last.Substring(7) | ConvertFrom-Json
        if ($sr.error) { throw ("SAP2000: " + $sr.error) }
        $want = @{ joints = $model.Joints.Count; frames = $model.Frames.Count; links = $model.Links.Count }
        $miss = @($want.Keys | Where-Object { $sr.counts.$_ -ne $want[$_] } | ForEach-Object { "{0}: SAP {1}, the model {2}" -f $_, $sr.counts.$_, $want[$_] })
        if ($miss.Count -gt 0) { Say "warn" ("SAP2000 holds other counts than the model: {0}. A table SAP did not read? Check its import log." -f ($miss -join "; ")) }
        else { Say "open" ("SAP2000 {0} holds the model ({1} joints, {2} frames, {3} links): {4}" -f $sr.version, $want.joints, $want.frames, $want.links, $sr.held) }
    }
    if ($Xlsx -and $xlsxGo -eq "keep") { Say "keep" ("{0}: kept as it is; nothing written over it" -f ($outBase + ".xlsx")) }
    elseif ($Xlsx) {
        $xf = $outBase + ".xlsx"
        if ($xlsxGo -eq "backup") { [IO.File]::Copy($xf, $xf + ".bak", $true); Say "write" ("{0}.bak: the workbook as it was" -f $xf) }
        $run = [FrameWorkbookRun]::For($xf, $repoRoot, $inPath, $MenuLauncher)
        [FrameWorkbook]::Write($model, $xf, [IO.Path]::GetFileName($inPath), $run)
        Set-StampXlsx $xf $stampFile "pluto-frame-build" $now
        Say "write" ("{0}: the frame workbook" -f $xf)
        # read from <base>.std itself (-In <name>.std -Xlsx -Out <name>): the workbook and that .std are one model. The
        # stamp says so, so that -Std leaves the .std alone until the workbook's model changes, and then asks.
        if ($kind -eq "std" -and -not $Std -and [string]::Equals($inPath, $stdFile, [StringComparison]::OrdinalIgnoreCase)) {
            Write-Stamp $null $null ("{""sha256"":" + (Q $inSha) + ",""model"":" + (Q $hash) + ",""input"":" + (Q $xf) + ",""inputSha256"":" + (Q (FileSha $xf)) + ",""written"":" + (Q $now) + ",""own"":false}")
            Say "notice" ("{0} is this workbook's model as it stands: it is left alone until the workbook changes, and is then written over only on a yes" -f [IO.Path]::GetFileName($stdFile))
        }
        Write-Menu $run
        $menuJson = ",""launcher"":" + (Q $script:menuFile) + ",""menu"":" + (Q $run.MenuCmd)
    }
    if ($Json) {
        [IO.File]::WriteAllText($jsonFile, [FrameModelJson]::Write($model), (New-Object Text.UTF8Encoding($false)))
        Say "write" ("{0}: the whole model" -f $jsonFile)
    }
    if ($Preview) {
        $script:step = "building the viewer preview"
        # the very document -S2k writes, exported to temporary names (the sidecar's user layer merged in), then moved
        $tmp = $outBase + ".~new"
        if (Test-Path -LiteralPath $scFile -PathType Leaf) { Copy-Item -LiteralPath $scFile -Destination ($tmp + ".features.json") -Force }
        $pv = New-Object FramePreview
        $pv.SourceJson = [PipeSidecar]::SourceOf($inPath, $kind, $hash)
        if ($identical -eq $false -and $kind -eq "std") { $null = $pv.AddMessage("warning", "std-not-identical", "Written back with -Std, the model is not the .std's: check the outputs before use") }
        elseif ($identical -eq $false) { $null = $pv.AddMessage("warning", "s2k-not-identical", "Written back, the .s2k is not the source byte for byte: check the outputs before use") }
        foreach ($w in $warnings) { $null = $pv.AddMessage("warning", "workbook", $w) }
        foreach ($n in $notes) { $null = $pv.AddMessage("notice", "s2k-write", $n) }
        $mid = $(if ($ModelId) { $ModelId } else { "sap/" + [IO.Path]::GetFileName($outBase) })
        $outlines = [IO.Path]::ChangeExtension($inPath, ".outlines.txt")
        try {
            $px = [SapToPluto]::Export($doc, $null, $outlines, $tmp, $mid, $false, $pv)
            Move-Item -LiteralPath ($tmp + ".bin") -Destination $binFile -Force
            Move-Item -LiteralPath ($tmp + ".features.json") -Destination $scFile -Force
        } finally {
            # a preview that failed leaves no temporary files (the last good preview stays)
            foreach ($f in @(($tmp + ".bin"), ($tmp + ".features.json"))) { if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue } }
        }
        foreach ($w in $px.Warnings) { Say "warn" $w }
        Say "write" ("{0} + .features.json: the viewer preview ({1} supports, {2} links, {3} loads; {4} frames released, {5} turned; {6:0.0}s)" -f `
            $binFile, $px.Supports, $px.Links, $px.Loads, $px.FramesReleased, $px.FramesTurned, $script:sw.Elapsed.TotalSeconds)
        Write-Stamp $null ("{""model"":" + (Q $hash) + ",""input"":" + (Q $inPath) + ",""inputSha256"":" + (Q $inSha) + ",""written"":" + (Q $now) + "}")
    }
    $staadJson = "null"; $staadTail = ""
    if ($RunStaad -and $stdGo -eq "keep") { Say "staad" "STAAD is not run: the model was not written" }
    elseif ($RunStaad) {
        # STAAD's engine on the .std just written, waited for (StaadEngine); every other output is written by now
        $script:step = "running STAAD"
        $prog = $(if ($StaadProgram) { $StaadProgram } else { $env:PLUTO_STAAD })
        $engine = [StaadEngine]::Find($prog)
        if (-not $engine) {
            $where = $(if ($prog) { "is not at {0}" -f $prog } else { "was not found under <Program Files>\Bentley\Engineering\STAAD.Pro*" })
            throw (New-Object InvalidOperationException(("STAAD's engine ({0}) {1}: pass -StaadProgram <its full path, or a folder it is under>, or set the environment variable PLUTO_STAAD to it. {2} is written: it can be run in STAAD.Pro itself." -f [StaadEngine]::Program, $where, $stdFile)))
        }
        $opts = $(if ($StaadOptions) { $StaadOptions } else { [StaadEngine]::DefaultOptions })
        Say "staad" ("running STAAD.Pro's analysis: ""{0}"" {1} (its own window shows the run; stopped if not ended after {2}) ..." -f $engine, [StaadEngine]::Arguments($stdFile, $opts), [StaadEngine]::Span($StaadSeconds))
        $sr = [StaadEngine]::Run($engine, $opts, $stdFile, $StaadSeconds)
        $v = $sr.Verdict
        if ($v) {
            $shown = 8
            foreach ($l in @($v.ErrorLines | Select-Object -First $shown)) { Say "staad" ("  " + $l) "31" }
            if ($v.Errors -gt $shown) { Say "staad" ("  ... and {0} more error line(s) in the .anl" -f ($v.Errors - $shown)) "31" }
            foreach ($l in @($v.WarningLines | Select-Object -First $shown)) { Say "staad" ("  " + $l) "33" }
            if ($v.Warnings -gt $shown) { Say "staad" ("  ... and {0} more warning line(s) in the .anl" -f ($v.Warnings - $shown)) "33" }
        }
        if (-not $sr.Ok) {
            $at = $(if ($sr.Anl) { " See {0}." -f $sr.Anl } else { "" })
            $how = $(if ($sr.Message.StartsWith("STAAD")) { $sr.Message } else { "STAAD " + $sr.Message })
            throw (New-Object InvalidOperationException(("{0} ({1:0} s).{2} {3} is written." -f $how, $sr.Seconds, $at, $stdFile)))
        }
        Say "staad" ("STAAD {0} ({1:0} s): {2}" -f $sr.Message, $sr.Seconds, $sr.Anl) "32"
        Say "staad" ("its results in Pluto's viewer: scripts\staad\Run-StaadFrame.ps1 -Anl ""{0}""" -f $sr.Anl)
        $staadJson = "{""ok"":true,""ended"":true,""errors"":" + $v.Errors + ",""warnings"":" + $v.Warnings + ",""anl"":" + (Q $sr.Anl) + ",""program"":" + (Q $engine) + ",""seconds"":" + ([Math]::Round($sr.Seconds, 1)).ToString([Globalization.CultureInfo]::InvariantCulture) + "}"
        $staadTail = "; STAAD " + $sr.Message
    }
    # the viewer last: every file is written by now, and it stays until Enter (its time is not the build's)
    $script:sw.Stop()
    $took = $script:sw.Elapsed.TotalSeconds          # (a save while the viewer is served builds again, on the same clock)
    # (an update of the viewer's files, made while the viewer is served, opens no viewer of its own)
    if ($script:viewUpdate) { $script:viewModel = $hash; $script:viewCounts = $counts }       # (what the viewer's files now hold)
    else { $script:viewJson = "null"; $script:viewModel = $null }
    if ($View -and -not $script:viewUpdate) {
        $script:step = "showing the viewer"; Show-Viewer
        # the model the files hold when the viewer closes: the last save that built, where there was one
        if ($script:viewModel) { $hash = $script:viewModel; $counts = $script:viewCounts }
    }
    $res = "RESULT {""input"":" + (Q $inPath) + ",""kind"":" + (Q $kind) + ",""model"":" + (Q $hash)
    $res += ",""identical"":" + $(if ($identical -eq $null) { "null" } elseif ($identical) { "true" } else { "false" })
    $res += ",""s2k"":" + $(if ($S2k) { Q $s2kFile } else { "null" }) + ",""std"":" + $(if ($Std) { Q $stdFile } else { "null" }) + ",""xlsx"":" + $(if ($Xlsx -and $xlsxGo -ne "keep") { Q ($outBase + ".xlsx") } else { "null" }) + ",""json"":" + $(if ($Json) { Q $jsonFile } else { "null" })
    $res += ",""bin"":" + $(if ($Preview) { Q $binFile } else { "null" }) + ",""sidecar"":" + $(if ($Preview) { Q $scFile } else { "null" })
    $res += ",""staad"":" + $staadJson + ",""view"":" + $script:viewJson + $menuJson
    $res += ",""notices"":" + ($notes.Count + $stdNotes.Count) + ",""counts"":" + (Q $counts) + "}"
    $nOut = $outs.Count - $(if ($Xlsx -and $xlsxGo -eq "keep") { 1 } else { 0 })
    $first = $(if ($outs.Count -eq 0) { "a report only: no file asked for" } elseif ($nOut -eq 0) { "nothing written" } else { "{0} file{1} written" -f $nOut, $(if ($nOut -eq 1) { "" } else { "s" }) })
    Result ($res.Substring(7)) $first ((", {0:0.0} s" -f $took) + $staadTail)
}

if (-not $Watch) {
    try { Build-Once }
    catch {
        if ($script:needsYes) {
            # nothing was written: the caller asks, and runs this again with -Force on a yes
            $msg = Innermost $_
            Say "ask" $msg
            if ($script:Tidy) { Flush-Notes } else { Write-Output ("RESULT {""needsYes"":true,""std"":" + (Q $stdFile) + ",""copy"":" + $(if ($script:stdCopy) { "true" } else { "false" }) + ",""why"":" + (Q $msg) + "}") }
            exit 3
        }
        Fail (BuildError $_)
    }
    exit 0
}

# ---- -Watch: rebuild on every save; a save that does not build leaves the last good outputs ----
Say "watch" ("watching {0}: every save rebuilds {1} (Ctrl+C stops)" -f $inPath, ($outs -join ", "))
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
            try { Build-Once }
            catch {
                $msg = BuildError $_
                Say "error" $msg
                Say "watch" "the last good outputs stay; fix the input and save again"
                if (-not $script:Tidy) { Write-Output ("RESULT {""error"":" + (Q $msg) + "}") }
            }
        }
    }
    Start-Sleep -Milliseconds 1000
}

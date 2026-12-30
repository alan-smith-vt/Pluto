# The CAESAR II runner: a CAESAR II neutral file (.cii) [+ CAESAR's output workbooks] -> a Pluto viewer model,
# <base>.bin + <base>.features.json, through CaesarToPluto (scripts\arms\CaesarToPluto.cs: CaesarNeutralReader +
# CaesarGeometry + CaesarResults + RawViewerWriter + FeaturesSidecar). Windows PowerShell 5.1; no Python, no
# CAESAR II needed. Steps, in this order:
#
#   check    -Neutral must exist (each -Results file too); the output base must lie OUTSIDE this repo -- project
#            outputs never land in Pluto, so an output inside it (the default beside a .cii kept in the repo
#            included) is refused before anything loads
#   load     the C# batch: scripts\lib\Config.ps1 (one Add-Type of scripts\lib + scripts\arms)
#   results  -Results <xlsx|csv|xls|xlsb> [<another> ...]: CAESAR's output reports, one per tab (displacements,
#            restraint summary, local element forces, code stresses; other tabs are listed as skipped). An .xlsx or
#            .csv is read directly, also while it is open in Excel. An .xls (Excel 97-2003) or .xlsb goes through
#            Excel first: opened read-only with macros, events and prompts off, saved as a temporary .xlsx under
#            %TEMP%, which is deleted after the export (needs Excel on the machine; otherwise save the workbook as
#            .xlsx).
#            Several files are read as one (2026-12-30: results appended), in the order given: the load cases of
#            each add up, and a table for a case in a later file takes the place of an earlier file's (an analysis
#            exported again). A case number two files define differently is a warning. Give them after -Results
#            with spaces between: -Results "a.xlsx" "b.xlsx".
#   export   CaesarToPluto: the whole pipe (bends as chords, reducers and valve bow-ties tapered, display sizes for
#            flanges / rigids / expansion joints) + sidecar groups (pipe sizes, components, line numbers, SIF /
#            tees, one node group per restraint combination) + the sidecar "supports" items the viewer draws as
#            support symbols. With results: per load case, displacements (contours and the deformed shape),
#            local element forces and code stresses on the beams, and the restraint loads at each support node
#            (they colour the support symbols). Without -Results, or when no report tab is recognised, the
#            export is geometry only. A previous <base>.features.json is merged: colour / visibility edits,
#            hand-made groups and supports, and section cuts survive a re-export.
#   view     -View: then Pluto's viewer with that model loaded, as Build-Pipe.ps1 -View shows a workbook's
#            (scripts\lib\WorkbookRun.ps1): served to this machine only at http://localhost:<a free port>/ until
#            Enter is pressed in its window. Meanwhile it follows the .cii and the results files: when one is saved
#            again (CAESAR's output exported again), the viewer's files are written again and the viewer, opened
#            with Auto-reload on, shows them. -NoOpen, -ViewSeconds <n>, -ViewPort <n>: as Build-Pipe.ps1's.
#
# -Menu     the results' menu, what the launcher runs. It asks for a number until Q:
#             1  Write the viewer files      with the results files in its list
#             2  View the results in 3D      the same, then the viewer (-View)
#             3  Add a results file          picked from the workbooks beside the .cii, or its path typed or dragged
#                                            onto the window; it joins the list, and the viewer files are written
#             4  Start the list again        the list emptied
#           The list is kept beside the outputs, in <base>.results.json (names as from the .cii's folder, so the
#           folder can move as a whole). Each choice is this runner again in a process of its own.
# -Launcher writes "<job> - results.cmd" beside the .cii: double-clicked, it opens the menu. A file of that name that
#           is not Pluto's is left as it is.
#           With -Menu or -Launcher the outputs are <job>_results.* by default, not <job>.*: a pipe workbook of the
#           job's name writes its own preview as <job>.bin, and the two would write over each other.
#
# -Out <base>: writes <base>.bin + <base>.features.json. Default: beside the .cii, same name with spaces ->
#   underscores. An existing folder, or any path ending in \ or /, means <folder>\<name>; a trailing .bin is dropped.
# -ModelId: id written to the binary and the sidecar (default caesar/<name>).
# -ArcStepDeg: bend chord step in degrees (default 7.5, kept within 0.5 .. 45).
# -Detail: the report for a person with its working lines on the screen as well.
#
# The console report (scripts\lib\Console.ps1; vault\arms\runner-console.md) has two forms:
#   tidy    for a person at a console: a title, one numbered line a step (the job, the results, the viewer files,
#           the viewer) with its warnings under it, and a closing block, DONE or STOPPED, with what to do next. The
#           working lines go to <base>.build.log, and to the screen as well with -Detail.
#   plain   for a program reading the output (redirected or piped), as it always was: every line of progress
#           starts with "[step]"; the last line is "RESULT {json}" (machine-readable: bin, features, load cases,
#           counts, warnings); an input that is not there or cannot be read ends the run with an error and exit
#           code 1.
# Open the .bin TOGETHER with the .features.json in the viewer (-View does; or drop both files, or
# viewer\index.html?bin=<url>&features=<url>): the groups and the support symbols live in the sidecar.
#   powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File scripts\caesar\Run-Caesar.ps1 -Neutral "<project dir>\job.cii" -Results "<project dir>\job.xlsx" -Out "<project dir>\viewer\job"
#   powershell.exe ... -File scripts\caesar\Run-Caesar.ps1 -Neutral "<project dir>\job.cii" -Results "<project dir>\job.xlsx" -View
#   powershell.exe ... -File scripts\caesar\Run-Caesar.ps1 -Neutral "<project dir>\job.cii" -Launcher      (then double-click "job - results.cmd")
# (no word is taken by its place: what follows -Results without a name is another results file, not -Out)
[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(Mandatory = $true)][string]$Neutral,
    [string[]]$Results,
    [string]$Out,
    [string]$ModelId,
    [double]$ArcStepDeg = 7.5,
    [switch]$View,
    [switch]$NoOpen,
    [int]$ViewSeconds = 0,
    [int]$ViewPort = 0,
    [switch]$Menu,
    [switch]$Launcher,
    [switch]$Detail,
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$MoreResults
)
$ErrorActionPreference = "Stop"
# the console report (scripts\lib\Console.ps1): Say, Write-Step, Result, Fail; the menu's parts and the viewer
# (scripts\lib\WorkbookRun.ps1)
. (Join-Path (Join-Path (Split-Path -Parent $PSScriptRoot) "lib") "Console.ps1")
. (Join-Path (Join-Path (Split-Path -Parent $PSScriptRoot) "lib") "WorkbookRun.ps1")
if ($Detail) { $script:ShowWork = $true; $env:PLUTO_DETAIL = "1" }
$script:NoteTitle = "the results"
function Innermost($err) { $e = $err.Exception; while ($e.InnerException) { $e = $e.InnerException }; return $e.Message }
# an input that is not there, a switch that does not fit: for a person the word STOPPED and why; for a program the
# error it always was
function Stop-Here([string]$msg) { if ($script:Tidy) { Fail $msg } else { throw $msg } }

# An .xls / .xlsb -> a temporary .xlsx through Excel (late-bound COM): read-only, no macros, no events, no
# prompts; every COM object released and Excel quit, also on failure (a half-written copy is removed).
function Convert-WorkbookToXlsx([string]$path) {
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ("pluto-caesar-" + [Guid]::NewGuid().ToString("N") + ".xlsx")   # %TEMP%
    $xl = $null; $books = $null; $wb = $null
    try {
        try { $xl = New-Object -ComObject Excel.Application }
        catch { throw ("Run-Caesar: {0} needs Excel to be read (an .xls / .xlsb workbook) and Excel did not start ({1}). Save it as .xlsx and pass that." -f $path, $_.Exception.Message) }
        $xl.Visible = $false
        $xl.DisplayAlerts = $false
        $xl.EnableEvents = $false
        $xl.AutomationSecurity = 3              # msoAutomationSecurityForceDisable: no macro runs
        $books = $xl.Workbooks
        $wb = $books.Open($path, 0, $true)      # UpdateLinks 0, ReadOnly
        $wb.SaveAs($tmp, 51)                    # 51 = xlOpenXMLWorkbook (.xlsx)
        $wb.Close($false)
    } catch {
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
        throw
    } finally {
        $com = [Runtime.InteropServices.Marshal]
        if ($wb) { [void]$com::FinalReleaseComObject($wb) }
        if ($books) { [void]$com::FinalReleaseComObject($books) }
        if ($xl) { $xl.Quit(); [void]$com::FinalReleaseComObject($xl) }
        $wb = $null; $books = $null; $xl = $null
        [GC]::Collect(); [GC]::WaitForPendingFinalizers()
    }
    return $tmp
}

# ---- check: arguments and the output location, before the C# batch loads ----
if (-not (Test-Path -LiteralPath $Neutral -PathType Leaf)) {
    if ($Menu) { Stop-Here ("Run-Caesar: there is no {0} yet. Write it first (the workbook's menu, choice 1), run it in CAESAR II, and send its output reports to Excel: then this shows them." -f [IO.Path]::GetFileName($Neutral)) }
    Stop-Here "Run-Caesar: neutral file not found: $Neutral"
}
$ciiPath = (Resolve-Path -LiteralPath $Neutral).ProviderPath
$ciiDir = [IO.Path]::GetDirectoryName($ciiPath)
# the results files: -Results and what follows it (a program started with -File gives a list as separate words)
$resultFiles = @()
foreach ($f in (@($Results) + @($MoreResults))) {
    if (-not $f) { continue }
    if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { Stop-Here "Run-Caesar: results file not found: $f" }
    $resultFiles += (Resolve-Path -LiteralPath $f).ProviderPath
}
$resultsPath = $(if ($resultFiles.Count -gt 0) { $resultFiles -join "|" } else { $null })
if (($Menu -or $Launcher) -and $resultFiles.Count -gt 0) { Stop-Here "Run-Caesar: -Menu and -Launcher take the job (-Neutral) only: the menu keeps the list of its results files, and its choice 3 adds one" }
if ($Menu -and ($View -or $Launcher)) { Stop-Here "Run-Caesar: -Menu is the results' menu, and its choices are the steps: give it -Neutral (and -Out) only" }
if ($View -and ($ViewSeconds -lt 0 -or $ViewPort -lt 0 -or $ViewPort -gt 65535)) { Stop-Here "Run-Caesar: -ViewSeconds is a number of seconds, and -ViewPort a port (1 to 65535)" }
$jobName = [IO.Path]::GetFileNameWithoutExtension($ciiPath) -replace ' ', '_'
# (the launcher's and the menu's outputs are the job's results, apart from a pipe workbook's preview of that name)
$baseName = $(if ($Menu -or $Launcher) { $jobName + "_results" } else { $jobName })
if ($Out) {
    $outBase = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out)
    # a folder: one that exists, or any -Out ending in a separator (a new folder, created below)
    if (($Out -match '[\\/]$') -or (Test-Path -LiteralPath $outBase -PathType Container)) { $outBase = [IO.Path]::Combine($outBase, $baseName) }
    elseif ($outBase -match '\.bin$') { $outBase = $outBase.Substring(0, $outBase.Length - 4) }
} else {
    $outBase = [IO.Path]::Combine($ciiDir, $baseName)
}
$outBase = [IO.Path]::GetFullPath($outBase)
$repoRoot = (Resolve-Path -LiteralPath (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))).ProviderPath.TrimEnd('\', '/')
$inRepo = $outBase.Equals($repoRoot, [StringComparison]::OrdinalIgnoreCase) -or $outBase.StartsWith($repoRoot + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)
if ($inRepo) {
    Stop-Here ("Run-Caesar: refusing to write {0}.bin inside the Pluto repo ({1}): project outputs never land in Pluto. Pass -Out <project dir>\<name>." -f $outBase, $repoRoot)
}
if (-not $ModelId) { $ModelId = "caesar/" + $jobName }
$binFile = $outBase + ".bin"; $scFile = $outBase + ".features.json"; $listFile = $outBase + ".results.json"
# what the shared viewer code reads: the input it names, and the files it follows while it serves
$inPath = $ciiPath; $kind = "cii"
Set-ReportDirs $outBase $ciiPath

# ---- -Launcher: "<job> - results.cmd" beside the .cii, which opens the menu ----
if ($Launcher) {
    $cmdName = [IO.Path]::GetFileNameWithoutExtension($ciiPath) + " - results.cmd"
    $cmdFile = [IO.Path]::Combine($ciiDir, $cmdName)
    Start-Run "Results launcher" $ciiDir ""
    $foreign = $false
    if (Test-Path -LiteralPath $cmdFile -PathType Leaf) { try { $foreign = ([IO.File]::ReadAllText($cmdFile, [Text.Encoding]::Default)).IndexOf("rem Pluto:", [StringComparison]::OrdinalIgnoreCase) -lt 0 } catch { $foreign = $true } }
    if ($foreign) {
        Say "warn" ("{0} is not Pluto's writing (another file of the launcher's name): it is left as it is. Rename it, then run -Launcher again" -f $cmdFile)
        Write-Step "Launcher" ("not written: {0} is another file of that name" -f $cmdName) "wait"
        Result ("{""kind"":""launcher"",""neutral"":" + (Q $ciiPath) + ",""launcher"":null}") "no launcher written"
        exit 0
    }
    # inside quotes on a batch line only % is special; on an echo / title / rem line the shell's operators too
    $bat = { param($t) $t.Replace("%", "%%") }
    $echo = { param($t) ($t.Replace("%", "%%") -replace '([\^&<>|])', '^$1') }
    $ciiName = [IO.Path]::GetFileName($ciiPath)
    # (the outputs beside the launcher, so the folder can move as a whole; a place given with -Out, as given)
    $outArg = $(if ($Out) { & $bat $outBase } else { "%~dp0" + (& $bat $baseName) })
    $text = "@echo off`n" +
            "rem Pluto: CAESAR's results of " + (& $echo $ciiName) + ", the job beside this file, in the 3D viewer.`n" +
            "rem Written by Run-Caesar.ps1 -Launcher (run it again to write this file again).`n" +
            "title Pluto - " + (& $echo ([IO.Path]::GetFileNameWithoutExtension($ciiPath))) + " results`n" +
            """%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"" -NoProfile -ExecutionPolicy Bypass -File """ + (& $bat $PSCommandPath) +
            """ -Neutral ""%~dp0" + (& $bat $ciiName) + """ -Out """ + $outArg + """ -Menu`n" +
            "if not %errorlevel%==0 pause`n"
    [IO.File]::WriteAllText($cmdFile, $text.Replace("`n", "`r`n"), [Text.Encoding]::Default)
    Say "write" ("{0}: the results' menu of {1} (the viewer files, the 3D viewer, its results files); double-click it" -f $cmdFile, $ciiName)
    Write-Step "Launcher" ("written  {0}" -f $cmdName) "ok"
    Add-Next ("In CAESAR II, send the job's output reports to Excel (displacements, restraint summary, local element forces, stresses) and save the workbook beside {0}." -f $ciiName)
    Add-Next ("Double-click {0}: its choice 3 adds that workbook, and its choice 2 shows the results in the viewer." -f $cmdName)
    Result ("{""kind"":""launcher"",""neutral"":" + (Q $ciiPath) + ",""launcher"":" + (Q $cmdFile) + "}") "the results' launcher written"
    exit 0
}

# ---- -Menu: the results' menu. Each choice is this runner again, in a process of its own (so nothing loads here) ----
# the job's results files, kept beside the outputs: names as from the .cii's folder where they are under it
function Read-ResultsList {
    $list = @()
    if (Test-Path -LiteralPath $listFile -PathType Leaf) {
        try { $o = Get-Content -LiteralPath $listFile -Raw | ConvertFrom-Json; foreach ($f in @($o.results)) { if ($f) { $list += $(if ([IO.Path]::IsPathRooted($f)) { [string]$f } else { [IO.Path]::Combine($ciiDir, [string]$f) }) } } } catch { }
    }
    return ,$list
}
function Write-ResultsList($list) {
    $sep = [string][IO.Path]::DirectorySeparatorChar
    $names = @($list | ForEach-Object { if ($_.StartsWith($ciiDir + $sep, [StringComparison]::OrdinalIgnoreCase)) { $_.Substring($ciiDir.Length + 1) } else { $_ } })
    $json = "{""format"":""pluto-caesar-results"",""neutral"":" + (Q ([IO.Path]::GetFileName($ciiPath))) + ",""results"":[" + (($names | ForEach-Object { Q $_ }) -join ",") + "]}"
    $dir = [IO.Path]::GetDirectoryName($listFile); if ($dir) { $null = [IO.Directory]::CreateDirectory($dir) }
    [IO.File]::WriteAllText($listFile, $json, (New-Object Text.UTF8Encoding($false)))
}
# a workbook of Pluto's own (a pipe or frame workbook: its hidden sheet _pluto) is not CAESAR's output
function Test-PlutoWorkbook([string]$path) {
    if ([IO.Path]::GetExtension($path) -ine ".xlsx") { return $false }
    try {
        Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
        $fs = New-Object IO.FileStream($path, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
        try {
            $zip = New-Object IO.Compression.ZipArchive($fs, [IO.Compression.ZipArchiveMode]::Read)
            $e = $zip.GetEntry("xl/workbook.xml")
            if (-not $e) { return $false }
            $sr = New-Object IO.StreamReader($e.Open())
            try { return ($sr.ReadToEnd() -match 'name="_pluto"') } finally { $sr.Dispose() }
        } finally { $fs.Dispose() }
    } catch { return $false }
}
# the workbooks beside the .cii that could be CAESAR's output and are not in the list yet, the newest first
function Find-ResultsFiles($list) {
    $have = @{}; foreach ($f in $list) { $have[$f.ToLowerInvariant()] = $true }
    $found = @()
    foreach ($fi in (Get-ChildItem -LiteralPath $ciiDir -File | Sort-Object LastWriteTime -Descending)) {
        if (@(".xlsx", ".xls", ".xlsb", ".csv") -notcontains $fi.Extension.ToLowerInvariant()) { continue }
        if ($fi.Name.StartsWith("~$") -or $fi.Name.ToLowerInvariant().EndsWith(".nodes.csv")) { continue }
        if ($have.ContainsKey($fi.FullName.ToLowerInvariant())) { continue }
        if (Test-PlutoWorkbook $fi.FullName) { continue }
        $found += $fi
    }
    return ,@($found | Select-Object -First 9)
}
if ($Menu) {
    $piped = $false
    try { $piped = [Console]::IsInputRedirected } catch { }
    $hue = (-not $env:NO_COLOR)
    $env:PLUTO_MENU = "1"
    $ran = @()
    $baseLeaf = [IO.Path]::GetFileName($outBase)
    # what the menu was given goes to every step
    $more = @("-Out", $outBase)
    if ($PSBoundParameters.ContainsKey("ModelId")) { $more += @("-ModelId", $ModelId) }
    if ($PSBoundParameters.ContainsKey("ArcStepDeg")) { $more += @("-ArcStepDeg", $ArcStepDeg.ToString([Globalization.CultureInfo]::InvariantCulture)) }
    if ($NoOpen) { $more += "-NoOpen" }
    if ($ViewSeconds -gt 0) { $more += @("-ViewSeconds", [string]$ViewSeconds) }
    if ($ViewPort -gt 0) { $more += @("-ViewPort", [string]$ViewPort) }
    if ($Detail) { $more += "-Detail" }
    while ($true) {
        $list = Read-ResultsList
        $gone = @($list | Where-Object { -not (Test-Path -LiteralPath $_ -PathType Leaf) })
        $names = @($list | ForEach-Object { [IO.Path]::GetFileName($_) + $(if ($gone -contains $_) { " (NOT FOUND)" } else { "" }) })
        $with = $(if ($list.Count -eq 0) { "geometry only: no results file yet" } elseif ($list.Count -eq 1) { "with the results of " + $names[0] } else { "with the results of {0} files" -f $list.Count })
        $steps = @(
            @("1", "Write the viewer files", $null, ("{0}.bin and .features.json, {1}" -f $baseLeaf, $with)),
            @("2", "View the results in 3D", $null, "opens the viewer with them; results exported again then show there"),
            @("3", "Add a results file", $null, "a workbook of CAESAR's output reports for this job"))
        if ($list.Count -gt 0) { $steps += , @("4", "Start the list again", $null, "forgets the results files in the list") }
        Write-MenuHead ([IO.Path]::GetFileName($ciiPath) + "  -  CAESAR's results") $ciiDir @(
            $(if ($list.Count -eq 0) { "results  none yet: choice 3 adds CAESAR's output workbook" } else { "results  " + ($names -join ", ") }))
        Write-MenuItems $steps
        $answer = Read-MenuAnswer ("Type a number (1 to {0}) or Q, then Enter: " -f $steps[$steps.Count - 1][0]) $piped
        if ($null -eq $answer) { break }
        if ($answer -match '^(q|quit|exit)$') { break }
        $pick = $null
        foreach ($m in $steps) { if ($m[0] -eq $answer) { $pick = $m } }
        if (-not $pick) { if ($answer) { Write-Host (Paint ("""{0}"" is not on the menu." -f $answer) "33") }; continue }
        $build = $false
        if ($pick[0] -eq "4") {
            Write-ResultsList @()
            Write-Host (Paint "The list is empty: the model is geometry only until a results file is added (choice 3)." "33")
            continue
        }
        if ($pick[0] -eq "3") {
            $found = Find-ResultsFiles $list
            Write-Host ""
            if ($found.Count -gt 0) {
                Write-Host ("Workbooks beside {0} that are not in the list:" -f [IO.Path]::GetFileName($ciiPath))
                for ($i = 0; $i -lt $found.Count; $i++) {
                    $line = "  {0}  {1,-34} {2}" -f ($i + 1), $found[$i].Name, $found[$i].LastWriteTime.ToString("d MMM HH:mm", [Globalization.CultureInfo]::InvariantCulture)
                    if ($hue) { Write-Host ("  {0}  " -f ($i + 1)) -NoNewline -ForegroundColor Cyan; Write-Host ("{0,-34} " -f $found[$i].Name) -NoNewline -ForegroundColor White; Write-Host $found[$i].LastWriteTime.ToString("d MMM HH:mm", [Globalization.CultureInfo]::InvariantCulture) -ForegroundColor DarkGray }
                    else { Write-Host $line.TrimEnd() }
                }
            } else { Write-Host ("No other workbook is beside {0}." -f [IO.Path]::GetFileName($ciiPath)) }
            Write-Host ""
            $typed = Read-MenuAnswer $(if ($found.Count -gt 0) { "Type its number, or the path of a file (drag it onto this window), then Enter (Enter alone: back): " } else { "Type the path of CAESAR's output workbook (drag it onto this window), then Enter (Enter alone: back): " }) $piped
            if ($null -eq $typed) { break }
            if (-not $typed) { continue }
            $file = $null
            if ($typed -match '^\d+$' -and [int]$typed -ge 1 -and [int]$typed -le $found.Count) { $file = $found[[int]$typed - 1].FullName }
            else {
                $p = $typed.Trim().Trim('"')
                if (-not [IO.Path]::IsPathRooted($p)) { $p = [IO.Path]::Combine($ciiDir, $p) }
                if (Test-Path -LiteralPath $p -PathType Leaf) { $file = (Resolve-Path -LiteralPath $p).ProviderPath }
                else { Write-Host (Paint ("No such file: {0}" -f $p) "33"); continue }
            }
            if (@($list | Where-Object { $_ -ieq $file }).Count -gt 0) { Write-Host (Paint ("{0} is in the list already." -f [IO.Path]::GetFileName($file)) "33"); continue }
            $list = @($list) + @($file)
            Write-ResultsList $list
            Write-Host (Paint ("Added {0}: the viewer files are written with it now." -f [IO.Path]::GetFileName($file)) "32")
            $build = $true
        }
        # the step: this runner with the job, the list's files and, for choice 2, the viewer
        $stepArgs = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", $PSCommandPath, "-Neutral", $ciiPath) + $more
        if ($pick[0] -eq "2") { $stepArgs += "-View" }
        $use = @($list | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf })
        if ($gone.Count -gt 0) { Write-Host (Paint ("Not found, and left out: {0}. Choice 4 starts the list again." -f (($gone | ForEach-Object { [IO.Path]::GetFileName($_) }) -join ", ")) "33") }
        if ($use.Count -gt 0) { $stepArgs += "-Results"; $stepArgs += $use }
        Invoke-MenuStep $stepArgs $pick[1] $piped $null
        $ran += ("{""choice"":" + (Q $pick[0]) + ",""code"":" + $script:menuCode + "}")
        if (-not $piped) { if (-not (Wait-MenuEnter)) { break } }
    }
    if (-not $script:Tidy) { Write-Output ("RESULT {""kind"":""menu"",""neutral"":" + (Q $ciiPath) + ",""steps"":[" + ($ran -join ",") + "]}") }
    exit 0
}

$outDir = [IO.Path]::GetDirectoryName($outBase)
if ($outDir) { $null = [IO.Directory]::CreateDirectory($outDir) }   # literal path ([ ] are not wildcards here)
Start-Run ($(if ($resultsPath) { "CAESAR's results" } else { "CAESAR model" }) + $(if ($View) { ", 3D viewer" } else { "" })) $outDir $outBase
Say "check" ("{0} -> {1}.bin + .features.json (model id {2})" -f $ciiPath, $outBase, $ModelId)
if (-not $resultsPath) { Say "check" "no -Results: geometry only (pass CAESAR's output workbook for displacements, forces, stresses and restraint loads)" }

# ---- load: the C# batch ----
$sw = [Diagnostics.Stopwatch]::StartNew()
Write-Wait "compiling Pluto's code ..."
if ($env:PLUTO_DLL) { Add-Type -Path $env:PLUTO_DLL; Say "load" ("{0} (PLUTO_DLL: a prebuilt assembly, for development)" -f $env:PLUTO_DLL) }
else {
    . (Join-Path (Join-Path (Split-Path -Parent $PSScriptRoot) "lib") "Config.ps1")
    Say "load" ("scripts\lib + scripts\arms compiled ({0:0.0}s)" -f $sw.Elapsed.TotalSeconds)
}
Clear-Wait

# ---- -View: the files the viewer follows while it serves, and the viewer's files written again when one is saved ----
$script:FollowFiles = @($ciiPath) + $resultFiles
$script:FollowName = $(if ($resultFiles.Count -gt 0) { "{0} and its results file{1}" -f [IO.Path]::GetFileName($ciiPath), $(if ($resultFiles.Count -eq 1) { "" } else { "s" }) } else { [IO.Path]::GetFileName($ciiPath) })
function Update-View {
    $script:viewUpdate = $true
    $script:viewBuilt = $false
    try { Build-Once; $script:viewBuilt = $true }
    catch {
        $msg = Innermost $_
        if (-not (Stop-Build $_ $msg "The viewer keeps the model of the last export that ended well.")) {
            Say "error" $msg
            Say "view" "The viewer keeps the model of the last export that ended well."
        }
    }
    finally { $script:viewUpdate = $false }
}

# ---- one export: the results read (an .xls / .xlsb through Excel first), the viewer's two files written ----
function Build-Once {
    if (-not $script:viewUpdate) { $script:builtFrom = Input-State }
    Reset-Report
    $all = [Diagnostics.Stopwatch]::StartNew()
    # ---- results: what kind of file each is (magic bytes, so a renamed file is still read right) ----
    Begin-Step $(if ($resultsPath) { "Results" } else { "CAESAR job" })
    $readFiles = @(); $temps = @(); $kinds = @()
    try {
        foreach ($rf in $resultFiles) {
            $head = New-Object byte[] 4
            $fs = [IO.File]::Open($rf, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]'ReadWrite, Delete')
            try { $n = $fs.Read($head, 0, 4) } finally { $fs.Dispose() }
            $isXls = ($n -ge 4) -and ($head[0] -eq 0xD0) -and ($head[1] -eq 0xCF) -and ($head[2] -eq 0x11) -and ($head[3] -eq 0xE0)
            $isZip = ($n -ge 2) -and ($head[0] -eq 0x50) -and ($head[1] -eq 0x4B)
            $isXlsb = $isZip -and ([IO.Path]::GetExtension($rf) -ieq '.xlsb')
            if ($isXls -or $isXlsb) {
                $script:sw.Reset(); $script:sw.Start()
                Say "results" ("{0}: {1} workbook, converting through Excel (read-only, macros off)" -f $rf, $(if ($isXls) { "an Excel 97-2003" } else { "a binary" }))
                Write-Wait "Excel is converting the workbook ..."
                $tmp = Convert-WorkbookToXlsx $rf
                Clear-Wait
                $temps += $tmp; $readFiles += $tmp
                Say "results" ("converted to a temporary .xlsx ({0:0.0}s), deleted after the export" -f $script:sw.Elapsed.TotalSeconds)
                $kinds += ("{0}: {1} workbook, read through Excel" -f [IO.Path]::GetFileName($rf), $(if ($isXls) { "an Excel 97-2003" } else { "a binary" }))
            } else {
                Say "results" ("{0}: {1}, read directly" -f $rf, $(if ($isZip) { "an .xlsx workbook" } else { "text (CSV)" }))
                $readFiles += $rf
            }
        }
        # ---- export ----
        $script:sw.Reset(); $script:sw.Start()
        $opt = New-Object CaesarOptions
        $opt.ArcStepDeg = $ArcStepDeg
        $r = [CaesarToPluto]::Export($ciiPath, $(if ($readFiles.Count -gt 0) { $readFiles -join "|" } else { $null }), $outBase, $ModelId, $opt)
    } finally {
        foreach ($t in $temps) { if (Test-Path -LiteralPath $t) { Remove-Item -LiteralPath $t -Force -ErrorAction SilentlyContinue } }
    }
    if ($temps.Count -gt 0) { $r.ResultsPath = $resultsPath }          # report the workbooks given, not the temporary copies
    foreach ($line in ($r.Summary() -split "`r?`n")) { if ($line.Trim()) { Say "export" $line } }
    Say "export" ("done ({0:0.0}s)" -f $script:sw.Elapsed.TotalSeconds)
    if ($script:Tidy -and $script:Laid) {
        # the steps: the job, the results with what they gave (their warnings under them), the viewer's files
        Write-Step "CAESAR job" ("read  {0}: CAESAR II {1}, {2} elements, length {3}, up {4}" -f [IO.Path]::GetFileName($ciiPath), $r.CaesarVersion.ToString([Globalization.CultureInfo]::InvariantCulture), $r.Elements, $r.LengthUnit, $r.UpAxis) "ok"
        foreach ($w in $r.Warnings) { if ($w.StartsWith("results: ")) { Say "warn" $w } }
        if ($resultsPath) {
            $names = $(if ($resultFiles.Count -eq 1) { [IO.Path]::GetFileName($resultFiles[0]) } else { "{0} files" -f $resultFiles.Count })
            if ($r.ResultsRead) {
                Write-Step "Results" ("read  {0}: {1} load case(s), {2} table(s)" -f $names, $r.LoadCaseNames.Count, $r.TablesRead.Count) "ok" (@(
                    ("load cases: " + ($r.LoadCaseNames -join ", ")),
                    ("displacements {0}, element forces {1}, stresses {2}, restraint loads {3} case(s)" -f $r.DispCases, $r.ForceCases, $r.StressCases, $r.RestraintCases)) +
                    @($r.ResultsFiles) + @($kinds) + $(if ($r.TablesSkipped.Count -gt 0) { @("{0} tab(s) not used: see the log" -f $r.TablesSkipped.Count) } else { @() }))
            }
            else { Write-Step "Results" ("no load case found in {0}: the model is geometry only" -f $names) "wait" @($kinds) }
        }
        foreach ($w in $r.Warnings) { if (-not $w.StartsWith("results: ")) { Say "warn" $w } }
        Write-Step "Viewer files" ("written  {0} + {1}" -f [IO.Path]::GetFileName($r.BinPath), [IO.Path]::GetFileName($r.SidecarPath)) "ok" @(
            ("{0} nodes, {1} beams{2}" -f $r.Nodes, $r.Beams, $(if ($r.ResultsRead) { "; {0} load case(s) to choose in the viewer" -f $r.LoadCaseNames.Count } else { "; geometry only" })))
    }
    else { foreach ($w in $r.Warnings) { Say "warn" $w } }
    if (-not $View) {
        Say "open" ("{0} TOGETHER with {1} in the viewer (drop both, or index.html?bin=<url>&features=<url>): the groups and the support symbols live in the .features.json" -f $r.BinPath, $r.SidecarPath)
        if ($env:PLUTO_MENU -eq "1") { Add-Next "To see it: the menu's choice 2 opens Pluto's viewer with it." }
        else { Add-Next "To see it: run this again with -View, which opens Pluto's viewer with it." }
    }
    if (-not $resultsPath) { Add-Tell "No results file was given: the model is geometry only." }
    $took = $all.Elapsed.TotalSeconds
    if ($View -and -not $script:viewUpdate) { Show-Viewer }
    Result ($r.ToJson()) "2 files written" (", {0:0.0} s" -f $took)
}

# for a person a failure is the block STOPPED; for a program the build runs bare, and an error is the error it always
# was (no RESULT line, exit code 1)
if ($script:Tidy) {
    try { Build-Once }
    catch { Fail ((Innermost $_) -replace '^(CaesarToPluto|CaesarResults|CaesarWorkbook): ', '') }
}
else { Build-Once }

# The runners' console report (Build-Frame.ps1, Build-Pipe.ps1; Run-Caesar.ps1, Run-StaadFrame.ps1 and Run-Sap.ps1 since
# 2026-12-30). Dot-source it at the top of a runner:
#   . (Join-Path (Join-Path (Split-Path -Parent $PSScriptRoot) "lib") "Console.ps1")
# Windows PowerShell 5.1; nothing here needs the C# batch. The report has two forms:
#   plain   for a program reading the output (redirected or piped): one line per message, "[step   ] text", and a last
#           line "RESULT {json}" ({"error": "..."} with exit code 1). CalcFlow and the tests read this form: it is a
#           contract, and nothing below changes it.
#   tidy    for a person at a console. Since 2026-12-30 it is laid out as CalcFlow's console is
#           (scripts\calcflow\Console.ps1 on the CalcFlow branch), so that the tools read alike:
#             ==============================================================
#              Pluto  -  CAESAR II file                 proj   30 Dec 09:12        the title (Start-Run)
#             ==============================================================
#               1  Workbook          read  line.xlsx: 125 elements, 3 edits        one line a step (Write-Step)
#                    - element 30-40: DX 24 -> 30                                  what it has to say (Write-Sub;
#                    ! a warning of that step                                      "!" marks what to look at)
#               2  CAESAR II file    written  line.cii
#             --------------------------------------------------------------
#              DONE   2 files written, 1 warning (above), 1.2 s                    the closing block (Close-Run):
#             --------------------------------------------------------------      DONE, WAITING FOR YOU or STOPPED,
#               1  Elements row 8 (E7)                                             each problem as where and what,
#                  the bend radius must be positive ...                            then what to do, numbered
#              What to do
#                1. In CAESAR II: File > Import > CAESAR II Neutral File, then line.cii.
#              Full log: line.build.log
#           The working lines (every message of the plain form) go to the log, "<base>.build.log" beside the outputs,
#           and to the screen as well with -Detail (or PLUTO_DETAIL=1). A run that is not laid out (a probe) shows
#           its working lines as before 2026-12-30: each message wrapped under its tag, a one-line summary.
# PLUTO_CONSOLE=plain or =tidy forces one. NO_COLOR turns the colours off.
#   Say <step> <text> [colour]   a working line. Laid out: to the log; "warn" also waits as a "!" line for the step that
#                                is written next, "refuse" for the closing block's list, "notice" for its notes
#   Lines <step> <text>          a working line of several lines, each said
#   Start-Run <what> <dir> <logBase>   the title; the log opened at <logBase>.build.log (none: -ShowWork shows the
#                                working lines instead). From here on the run is laid out
#   Open-RunLog <logBase>        the log opened later, by a runner that learns where its files go as it runs
#   Begin-Step <name>            the step in hand, for the line a failure writes ("<name>  STOPPED")
#   Write-Step <name> <outcome> <kind> [subs]   one line a step; kind: ok, same (nothing to do), wait, stop, off
#   Write-Sub <text> [mark] [colour]            a line under the step just written
#   Write-StepFrom <name> <verb> <summary> <kind>   a step from a reader's summary of several lines
#   Hold-Sub <text> / Hold-Item <text>          a line for the step written next; an item for the list of a stop
#   Note-Problems <error>        a workbook's problems (WbProblems), kept for the list of a stop
#   Write-Wait <text> / Clear-Wait              a wait said on the line and taken off again (the C# batch compiling)
#   Add-Tell <line> / Add-Next <what to do>     lines for the closing block of a run that ends well
#   Result <json> <first> [tail] the end of a run: RESULT {json}, or the closing block "DONE   <first>, 3 notes, no
#                                warnings<tail>"
#   Fail <message> [do]          the error: RESULT {"error": ...}, or the closing block STOPPED; exit 1
#   Stop-Run <message> [do]      the closing block STOPPED alone; Stop-Build <error> <message> <do>: the same for a
#                                save that does not build while the run goes on (watching, the viewer served)
#   Close-Run <kind> <head> <lines> <items> <do>   the closing block itself (kind: done, waiting, stopped, part). Its
#                                "What to do" is said as given: a command there keeps its full paths
#   Start-Rebuild <text>         a build made again while the run goes on (a save): a short block, no rules
# A runner sets: $script:Dirs (the folders left off paths), $script:NotePhases (a notice's "phase: " prefixes and their
# titles), $script:NoteTitle (the title of the others), and adds its own steps to $script:Tags (tag, colour, section).

# (no progress bar of a cmdlet over the report: PowerShell 7 draws one for a file copied, across the step being written)
$ProgressPreference = "SilentlyContinue"
$script:Tidy = $false; $script:Ansi = $false; $script:Wide = 100
if ($env:PLUTO_CONSOLE -eq "tidy") { $script:Tidy = $true }
elseif ($env:PLUTO_CONSOLE -ne "plain") { try { $script:Tidy = -not [Console]::IsOutputRedirected } catch { } }
if ($script:Tidy) {
    try { $script:Ansi = ([bool]$Host.UI.SupportsVirtualTerminal) -and (-not $env:NO_COLOR) } catch { }
    try { $cw = [Console]::WindowWidth; if ($cw -ge 60) { $script:Wide = [Math]::Min($cw - 1, 118) } } catch { }
}
$script:Notes = New-Object 'System.Collections.Generic.List[string]'       # notices waiting for their block
$script:Shown = New-Object 'System.Collections.Generic.HashSet[string]'    # notices shown in this run
$script:Tally = @{ }                                                         # messages by step, for the summary
$script:LastTag = ""; $script:LastSection = ""; $script:Dirs = @()
$script:NotePhases = @(); $script:NoteTitle = "the model"
# (PowerShell's names take no account of capitals, and a runner's parameters are script variables too: none of these
# may be a parameter's name. The working lines' switch is the runners' -Detail, so its state here is ShowWork.)
# the layout's state: whether the run is laid out; the working lines shown too; the log (and the lines said before it
# opened); the step count and the step in hand; a build made again (a short block); the lines waiting for their step
# (mark, text, colour), for the closing block's list (refused items, a workbook's problems), its notes, its plain
# lines and its "What to do"
$script:Laid = $false; $script:ShowWork = ($env:PLUTO_DETAIL -eq "1"); $script:Hue = (-not $env:NO_COLOR)
$script:LogFile = ""; $script:LogWait = New-Object 'System.Collections.Generic.List[string]'
$script:StepNo = 0; $script:Doing = ""; $script:Compact = $false; $script:Rule = 62; $script:RunDir = ""; $script:Waiting = 0; $script:RunWhat = ""
$script:Pend = New-Object System.Collections.ArrayList
$script:Refused = New-Object 'System.Collections.Generic.List[string]'
$script:Problems = $null; $script:StopDo = @(); $script:FixDo = @(); $script:CompactHint = ""
$script:NoteList = New-Object 'System.Collections.Generic.List[string]'
$script:CloseLines = New-Object 'System.Collections.Generic.List[string]'
$script:CloseDo = New-Object 'System.Collections.Generic.List[string]'
# a step's tag, colour (ANSI) and section; a blank line parts two sections. A step not here is its own tag, in "work"
$script:Tags = @{ notice = @("notes", "", "notes"); warn = @("warn", "33", "alert"); refuse = @("refuse", "31", "alert"); error = @("error", "31", "end");
                  write = @("wrote", "32", "out"); keep = @("kept", "32", "out"); done = @("done", "32", "end") }

function Q([string]$s) { if ([string]::IsNullOrEmpty($s)) { return "null" } return (ConvertTo-Json -InputObject $s -Compress) }

function Paint([string]$s, [string]$code) {
    if ($script:Ansi -and $code -and $s.Trim().Length -gt 0) { return (([string][char]27) + "[" + $code + "m" + $s + ([string][char]27) + "[0m") }
    return $s
}

# words wrapped at a width (a word longer than it stays whole)
function Wrap([string]$text, [int]$width) {
    $out = New-Object 'System.Collections.Generic.List[string]'
    foreach ($para in ($text -split "`r?`n")) {
        $line = ""
        foreach ($w in ($para -split ' ')) {
            if ($line.Length -eq 0) { $line = $w }
            elseif (($line.Length + 1 + $w.Length) -le $width) { $line = $line + " " + $w }
            else { $out.Add($line); $line = $w }
        }
        $out.Add($line)
    }
    return ,$out.ToArray()
}

# the run's own folders taken off a path: a file is said by its name, its folder once in the head
function Short([string]$t) { foreach ($d in $script:Dirs) { if ($d) { $t = $t.Replace($d, "") } }; return $t }

# one message under its tag: the tag once for a run of the same, the text wrapped at the text column
function Line([string]$step, [string]$text, [string]$bullet, [string]$textColor) {
    $name = $step; $color = ""; $section = "work"
    $info = $script:Tags[$step]
    if ($info) { $name = $info[0]; $color = $info[1]; $section = $info[2] }
    if ($script:LastSection -and $section -ne $script:LastSection) { Write-Output "" }
    $script:LastSection = $section
    $pad = 9
    # a line's own indent stays on its wrapped lines (a summary's "  - item" rows)
    $own = $text.Length - $text.TrimStart().Length
    $lines = Wrap ($text.TrimStart()) ($script:Wide - $pad - $bullet.Length - $own)
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $head = ""
        if ($i -eq 0 -and $name -ne $script:LastTag) { $head = $name }
        if ($i -eq 0) { Write-Output ((Paint ($head.PadRight($pad)) $color) + (" " * $own) + (Paint $bullet $textColor) + (Paint ($lines[$i]) $textColor)) }
        else { Write-Output ((" " * ($pad + $own + $bullet.Length)) + (Paint ($lines[$i]) $textColor)) }
    }
    $script:LastTag = $name
}

# the waiting notices as a block per phase (a "phase: " prefix names it: $script:NotePhases), each a wrapped bullet
function Flush-Notes {
    if ($script:Notes.Count -eq 0) { return }
    $order = New-Object 'System.Collections.Generic.List[string]'; $by = @{ }; $titles = @{ "" = $script:NoteTitle }
    foreach ($ph in $script:NotePhases) { $titles[$ph[0]] = $ph[1] }
    foreach ($n in $script:Notes) {
        $phase = ""; $text = $n
        foreach ($ph in $script:NotePhases) { if ($n.StartsWith($ph[0] + ": ")) { $phase = $ph[0]; $text = $n.Substring($ph[0].Length + 2) } }
        if (-not $script:Shown.Add($text)) { continue }
        if (-not $by.ContainsKey($phase)) { $by[$phase] = New-Object 'System.Collections.Generic.List[string]'; $order.Add($phase) }
        $by[$phase].Add($text)
    }
    $script:Notes.Clear()
    foreach ($phase in $order) {
        $script:LastTag = ""
        Line "notice" ("{0} ({1})" -f $titles[$phase], $by[$phase].Count) "" ""
        foreach ($text in $by[$phase]) { Line "notice" (Short $text) "- " "90" }
        $script:Tally["notes"] = $by[$phase].Count + [int]$script:Tally["notes"]
    }
}

function Say([string]$step, [string]$text, [string]$color) {
    if (-not $script:Tidy) { Write-Output ("[{0}] {1}" -f $step.PadRight(7), $text); return }
    if ($script:Laid) {
        # a working line of a run that is laid out: to the log; what a step or the closing block has to show waits
        Add-Log ("[{0}] {1}" -f $step.PadRight(7), $text)
        $script:Tally[$step] = 1 + [int]$script:Tally[$step]
        if ($step -eq "warn") { [void]$script:Pend.Add(@("!", $text, "Yellow")) }
        elseif ($step -eq "refuse") { $script:Refused.Add($text) }
        elseif ($step -eq "notice" -or $step -eq "note") { $script:NoteList.Add($text) }
        if ($script:ShowWork) { Write-Work $step $text }
        return
    }
    if ($step -eq "notice") { $script:Notes.Add($text); return }
    $script:Tally[$step] = 1 + [int]$script:Tally[$step]
    Flush-Notes
    $text = Short $text
    if ($step -eq "write" -or $step -eq "keep") {
        # "<file>: what it is" as two columns
        $at = $text.IndexOf(": ")
        if ($at -gt 0 -and $at -lt 40) { $text = $text.Substring(0, $at).PadRight(20) + "  " + $text.Substring($at + 2) }
    }
    Line $step $text "" $color
}

# a message of several lines (a reader's summary), each said under the step
function Lines([string]$step, [string]$text) { foreach ($line in ($text -split "`r?`n")) { if ($line.Trim()) { Say $step $line } } }

# the end of a run: RESULT {json} for a program; for a person the closing block, "DONE   <first>, 3 notes, no
# warnings<tail>" with the lines and the "What to do" the run gathered (not laid out: a one-line summary, the waiting
# notices shown first, so that it counts them)
function Result([string]$json, [string]$first, [string]$tail) {
    if (-not $script:Tidy) { Write-Output ("RESULT " + $json); return }
    if ($script:Laid) {
        $color = $(if ([int]$script:Tally["warn"] -gt 0) { "Yellow" } else { "" })
        Close-Run "done" ((Summary $first) + $tail) $script:CloseLines.ToArray() $null $script:CloseDo.ToArray() $color
        return
    }
    Flush-Notes
    Line "done" ((Summary $first) + $tail) "" ""
}

# "2 files written, 3 notes, no warnings"
function Summary([string]$first) {
    $parts = @()
    if ($first) { $parts += $first }
    $w = [int]$script:Tally["warn"]; $n = [int]$script:Tally["notes"]
    if ($script:Laid) { $n = @($script:NoteList | Select-Object -Unique).Count }
    if ($n -gt 0) { $parts += ("{0} note{1}" -f $n, $(if ($n -eq 1) { "" } else { "s" })) }
    $parts += $(if ($w -eq 0) { "no warnings" } else { "{0} warning{1} ({2})" -f $w, $(if ($w -eq 1) { "" } else { "s" }), $(if ($script:Compact) { "in the log" } else { "above" }) })
    return ($parts -join ", ")
}

# a run starts again (-Watch, a save while the viewer is served): its tally, the notices it has shown, its steps
function Reset-Report {
    $script:Tally = @{ }; $script:Shown.Clear()
    $script:StepNo = 0; $script:Doing = ""; $script:Pend.Clear(); $script:Refused.Clear(); $script:Problems = $null
    $script:NoteList.Clear(); $script:CloseLines.Clear(); $script:CloseDo.Clear()
}

function Fail([string]$msg, [string[]]$do) {
    if ($script:Tidy -and $script:Laid) { Add-Log ("[error  ] " + $msg); Stop-Run $msg $do; exit 1 }
    if ($script:Tidy) {
        # before the title (the switches do not go together, the input is not there): the word, and why
        Flush-Notes
        $lead = " STOPPED: "; $first = $true
        foreach ($line in (Wrap ($msg -replace '^(Build|Run)-[A-Za-z]+: ', '') ([Math]::Max(30, $script:Wide - $lead.Length)))) {
            $out = $(if ($first) { $lead + $line } else { (" " * $lead.Length) + $line })
            if ($script:Hue) { Write-Host $out -ForegroundColor Red } else { Write-Host $out }
            $first = $false
        }
        exit 1
    }
    Say "error" $msg
    Write-Output ("RESULT {""error"":" + (Q $msg) + "}")
    exit 1
}

# ---- the layout (2026-12-30): CalcFlow's console, for a person ------------------------------------------------------

# a line for the log: the log's file once it is open, else kept until it is (a run with no log keeps none)
function Add-Log([string]$text) {
    if (-not $script:Tidy) { return }
    if ($script:LogFile) { try { [IO.File]::AppendAllText($script:LogFile, $text + "`r`n") } catch { } }
    elseif ($script:LogWait.Count -lt 5000) { $script:LogWait.Add($text) }
}

# a line of the layout: on the screen, and in the log
function Write-Show([string]$text, [string]$color) {
    Clear-Wait
    Add-Log $text
    if ($color -and $script:Hue) { Write-Host $text -ForegroundColor $color } else { Write-Host $text }
}

# a working line on the screen (-Detail), under the steps: its tag, its text wrapped; what to look at in colour
function Write-Work([string]$step, [string]$text) {
    $color = "DarkGray"
    if ($step -eq "warn") { $color = "Yellow" } elseif ($step -eq "refuse" -or $step -eq "error") { $color = "Red" }
    $lead = "       " + $step.PadRight(8)
    $first = $true
    foreach ($line in (Wrap (Short $text).TrimEnd() ([Math]::Max(30, $script:Wide - $lead.Length)))) {
        $out = $(if ($first) { $lead + $line } else { (" " * $lead.Length) + $line })
        if ($script:Hue) { Write-Host $out -ForegroundColor $color } else { Write-Host $out }
        $first = $false
    }
}

# The title of a run, and its log. what: the run's name; dir: the folder its files are in (its last part is said);
# logBase: the log is <logBase>.build.log, written anew by each run (none: no log is kept). -ShowWork: the working
# lines go to the screen as well, for a run that has no log to hold them.
function Start-Run([string]$what, [string]$dir, [string]$logBase, [switch]$ShowWork) {
    if (-not $script:Tidy) { return }
    $script:Laid = $true; $script:RunDir = $dir
    if ($ShowWork) { $script:ShowWork = $true }
    $stamp = Get-Date
    $script:RunWhat = $what
    if ($logBase) { Open-RunLog $logBase }
    $left = " Pluto  -  {0}" -f $what
    $leaf = $(if ($dir) { [IO.Path]::GetFileName($dir.TrimEnd('\', '/')) } else { "" })
    $right = "{0}   {1}" -f $leaf, $stamp.ToString("d MMM HH:mm", [Globalization.CultureInfo]::InvariantCulture)
    $script:Rule = [Math]::Max(62, [Math]::Min($script:Wide, $left.Length + 3 + $right.Length))
    Write-Show ("=" * $script:Rule) "DarkGray"
    Write-Show ($left + (" " * [Math]::Max(2, $script:Rule - $left.Length - $right.Length)) + $right) "White"
    Write-Show ("=" * $script:Rule) "DarkGray"
}

# The run's log opened at <logBase>.build.log, the lines said so far going in first: by Start-Run, or later by a runner
# that knows where its files go only once it has opened its model (Run-Sap.ps1 -Export).
function Open-RunLog([string]$logBase) {
    if (-not ($script:Tidy -and $script:Laid) -or -not $logBase -or $script:LogFile) { return }
    try {
        $file = $logBase + ".build.log"
        [IO.File]::WriteAllText($file, ("Pluto, {0}, {1}`r`n{2}`r`n`r`n" -f $script:RunWhat, (Get-Date).ToString("yyyy-MM-dd HH:mm:ss"), [IO.Path]::GetDirectoryName($logBase)))
        foreach ($l in $script:LogWait) { [IO.File]::AppendAllText($file, $l + "`r`n") }
        $script:LogFile = $file
        $script:LogWait.Clear()
    } catch { $script:LogFile = "" }
}

# the step in hand: a failure writes its line as "<name>  STOPPED"
function Begin-Step([string]$name) { $script:Doing = $name }

# One line a step. kind says the colour: ok (done now), same (nothing to do), wait, stop, off (not reached). Under it,
# subs, then the lines that waited for it (warnings). With the working lines on the screen, those say it already.
function Write-Step([string]$name, [string]$outcome, [string]$kind, [string[]]$subs) {
    $script:Doing = ""
    if (-not ($script:Tidy -and $script:Laid)) { $script:Pend.Clear(); return }
    $script:StepNo++
    $color = "Gray"
    switch ($kind) { "ok" { $color = "Green" } "same" { $color = "DarkGray" } "wait" { $color = "Yellow" } "stop" { $color = "Red" } "off" { $color = "DarkGray" } }
    $head = " {0,2}  {1}" -f $script:StepNo, $name.PadRight(18)
    $lines = Wrap (Short $outcome) ([Math]::Max(30, $script:Wide - $head.Length))      # (an array as it is: @() would hold it as one)
    Clear-Wait
    Add-Log ($head + $lines[0])
    if ($script:Hue) { Write-Host $head -NoNewline; Write-Host $lines[0] -ForegroundColor $color } else { Write-Host ($head + $lines[0]) }
    for ($i = 1; $i -lt $lines.Count; $i++) { Write-Show ((" " * $head.Length) + $lines[$i]) $color }
    if ($script:Compact -and -not $script:ShowWork) {
        # a build made again says its steps only, and how much there is to look at (a stop: what stopped it)
        if ($kind -eq "stop") { foreach ($p in $script:Pend) { Write-Sub $p[1] $p[0] $p[2] } }
        elseif ($script:Pend.Count -gt 0) { Write-Sub ("{0} to look at: see the log{1}" -f $script:Pend.Count, $script:CompactHint) "!" "Yellow" }
    }
    elseif (-not $script:ShowWork) {
        foreach ($t in @($subs)) { if ($t) { Write-Sub $t } }
        $shown = 0
        foreach ($p in $script:Pend) { if ($shown -lt 8) { Write-Sub $p[1] $p[0] $p[2] }; $shown++ }
        if ($shown -gt 8) { Write-Sub ("and {0} more: see the log" -f ($shown - 8)) "!" "Yellow" }
    }
    $script:Pend.Clear()
}

# a line under the step just written; mark: - (said), ! (to look at). A text that starts with spaces is a line of the
# one before it (a list under its heading): it keeps them, and has no mark
function Write-Sub([string]$text, [string]$mark = "-", [string]$color = "Gray") {
    if (-not ($script:Tidy -and $script:Laid)) { return }
    $text = (Short $text).TrimEnd()
    $own = $text.Length - $text.TrimStart().Length
    if ($own -gt 0) { $mark = " " }
    $lead = ("       {0} " -f $mark) + (" " * [Math]::Min($own, 8))
    $first = $true
    foreach ($line in (Wrap $text.TrimStart() ([Math]::Max(30, $script:Wide - $lead.Length)))) {
        if ($first) { Write-Show ($lead + $line) $color } else { Write-Show ((" " * $lead.Length) + $line) $color }
        $first = $false
    }
}

# A step from a reader's summary of several lines: the first is its outcome ("<verb>  <line>", a class name before it
# left off), the others the lines under it, the first `most` of them.
function Write-StepFrom([string]$name, [string]$verb, [string]$text, [string]$kind, [int]$most = 8) {
    if (-not ($script:Tidy -and $script:Laid)) { $script:Pend.Clear(); $script:Doing = ""; return }
    $all = @(($text -split "`r?`n") | Where-Object { $_.Trim() })
    $first = $(if ($all.Count -gt 0) { $all[0].Trim() -replace '^[A-Za-z]+: ', '' } else { "" })
    # the lines under it keep their indent among themselves (a heading, and its list)
    $min = 1000
    for ($i = 1; $i -lt $all.Count; $i++) { $min = [Math]::Min($min, $all[$i].Length - $all[$i].TrimStart().Length) }
    $subs = @()
    for ($i = 1; $i -lt $all.Count; $i++) {
        if ($i -gt $most) { $subs += ("and {0} more line(s): see the log" -f ($all.Count - $most - 1)); break }
        $subs += $all[$i].Substring($min).TrimEnd()
    }
    Write-Step $name ($(if ($verb) { $verb + "  " } else { "" }) + $first) $kind $subs
}

# a line that waits for the step written next (mark "!" and a colour: what to look at), and an item for the list of
# the closing block of a run that stops
function Hold-Sub([string]$text, [string]$mark = "!", [string]$color = "Yellow") { if ($script:Tidy -and $script:Laid) { [void]$script:Pend.Add(@($mark, $text, $color)) } }
function Hold-Item([string]$text) { if ($script:Tidy -and $script:Laid -and $text.Trim()) { $script:Refused.Add($text.Trim()) } }

# a wait said on the line itself, and taken off again (a real console only): the C# batch compiles for some seconds
function Write-Wait([string]$text) {
    if (-not ($script:Tidy -and $script:Laid)) { return }
    try { if ([Console]::IsOutputRedirected) { return } } catch { return }
    if ($script:Hue) { Write-Host (" " + $text) -NoNewline -ForegroundColor DarkGray } else { Write-Host (" " + $text) -NoNewline }
    $script:Waiting = $text.Length + 1
}
function Clear-Wait { if ($script:Waiting -gt 0) { Write-Host ("`r" + (" " * $script:Waiting) + "`r") -NoNewline; $script:Waiting = 0 } }

# for the closing block of a run that ends well: a plain line, and a thing to do next
function Add-Tell([string]$line) { if ($line -and $script:Tidy -and $script:Laid) { $script:CloseLines.Add($line) } }
function Add-Next([string]$do) { if ($do -and $script:Tidy -and $script:Laid) { $script:CloseDo.Add($do) } }

# a build made again while the run goes on (a save, watched or followed by the viewer): its steps, without the lines
# under them, and one closing line. hint: where else its warnings show (", or the viewer's Checks")
function Start-Rebuild([string]$text, [string]$hint) {
    if (-not ($script:Tidy -and $script:Laid)) { return }
    $script:Compact = $true; $script:CompactHint = $hint
    Write-Show ""
    Write-Show (" " + $text) "DarkGray"
}

# "where: what" as the closing block lists it
function Split-Item([string]$text) {
    $at = $text.IndexOf(": ")
    if ($at -gt 0 -and $at -le 60) { return @{ Where = $text.Substring(0, $at); What = $text.Substring($at + 2); Fix = "" } }
    return @{ Where = ""; What = $text; Fix = "" }
}

# a workbook's problems, kept for the closing block: the exception of a read that found them (WbProblems) lists them
function Note-Problems($err) {
    $e = $err.Exception
    while ($e) {
        if ($e.GetType().Name -eq "WbProblems") { $script:Problems = @{ File = [string]$e.File; Items = @($e.Items) }; return }
        $e = $e.InnerException
    }
}

# How a run stops: the step in hand as STOPPED, then the closing block. What was refused, or a workbook's problems,
# are its list; a long message is its head up to the first full stop or colon, and the rest under it. What to do:
# $do; else for a workbook's problems $script:FixDo (the runner's, for the workbook it reads), and for any other stop
# $script:StopDo, which a runner sets just before it throws (it is taken once).
function Stop-Run([string]$msg, [string[]]$do) {
    if (-not ($script:Tidy -and $script:Laid)) { return }
    if ($script:Doing) { Write-Step $script:Doing "STOPPED" "stop" }
    $head = $msg -replace '^(Build|Run)-[A-Za-z]+: ', ''
    $lines = @(); $items = @()
    if ($script:Problems) {
        $all = @($script:Problems.Items)
        $head = "{0} has {1} thing{2} to correct" -f $script:Problems.File, $all.Count, $(if ($all.Count -eq 1) { "" } else { "s" })
        foreach ($t in $all) { $items += (Split-Item $t) }
        if (-not $do -or @($do).Count -eq 0) { $do = $script:FixDo }
    }
    else {
        if ($script:Refused.Count -gt 0) {
            $head = $head -replace '\babove\b', 'below'
            foreach ($t in $script:Refused) { $items += (Split-Item $t) }
        }
        if ($head.Length -gt 100) {
            $cut = -1
            foreach ($mark in @(". ", ": ")) { $at = $head.IndexOf($mark, 30); if ($at -gt 0 -and ($cut -lt 0 -or $at -lt $cut)) { $cut = $at } }
            if ($cut -gt 0) {
                $rest = (Short $head.Substring($cut + 2)).Trim()
                if ($rest) { $lines = @($rest.Substring(0, 1).ToUpperInvariant() + $rest.Substring(1)) }
                $head = $head.Substring(0, $cut)
            }
        }
        if (-not $do -or @($do).Count -eq 0) { $do = $script:StopDo }
        # (with a list, the head says "listed below": the list comes next, and the rest of the message is what to do)
        if ($items.Count -gt 0 -and $lines.Count -gt 0) { $do = @($lines) + @($do | Where-Object { $_ }); $lines = @() }
    }
    $script:StopDo = @()
    Close-Run "stopped" (Short $head) $lines $items $do
}

# a build that stops while the run goes on (a save watched, or followed by the viewer): its STOPPED block, and $true;
# $false where the run is not laid out, and the caller says its lines as it always did
function Stop-Build($err, [string]$msg, [string]$do) {
    if (-not ($script:Tidy -and $script:Laid)) { return $false }
    Note-Problems $err
    Add-Log ("[error  ] " + $msg)
    Stop-Run $msg @($do)
    return $true
}

# How a run ends. kind: done, waiting, stopped, part. head: said beside the word. lines: plain lines under it. items:
# the things to fix, each @{ Where; What; Fix }. do: what to do, numbered. Then the run's notes, and where the log is.
# A build made again (Start-Rebuild) closes in one line, with its list.
function Close-Run([string]$kind, [string]$head, [string[]]$lines, $items, [string[]]$do, [string]$color) {
    if (-not ($script:Tidy -and $script:Laid)) { return }
    $word = "DONE"; $c = "Green"
    if ($kind -eq "waiting") { $word = "WAITING FOR YOU"; $c = "Yellow" }
    elseif ($kind -eq "stopped") { $word = "STOPPED"; $c = "Red" }
    elseif ($kind -eq "part") { $word = "DONE IN PART"; $c = "Yellow" }
    if ($color) { $c = $color }
    $lead = " " + $word
    if ($head) { if ($kind -eq "done") { $lead += "   " } else { $lead += ": " } }
    if (-not $script:Compact) { Write-Show ("-" * $script:Rule) "DarkGray" }
    $first = $true
    $headLines = Wrap $head ([Math]::Max(30, $script:Wide - $lead.Length))
    foreach ($line in $headLines) { if ($first) { Write-Show ($lead + $line) $c } else { Write-Show ((" " * $lead.Length) + $line) $c }; $first = $false }
    if (-not $script:Compact) { Write-Show ("-" * $script:Rule) "DarkGray" }
    foreach ($l in @($lines)) { if ($l) { foreach ($line in (Wrap (Short $l) ($script:Wide - 2))) { Write-Show (" " + $line) } } }
    $n = 0
    foreach ($it in @($items)) {
        if (-not $it) { continue }
        $n++
        $lead = " {0,2}  " -f $n
        $pad = " " * $lead.Length
        $what = Wrap (Short ([string]$it.What)) ($script:Wide - $pad.Length - 1)
        if ($it.Where) { Write-Show ($lead + (Short ([string]$it.Where))) "White"; foreach ($line in $what) { Write-Show ($pad + $line) } }
        else { $first = $true; foreach ($line in $what) { if ($first) { Write-Show ($lead + $line) } else { Write-Show ($pad + $line) }; $first = $false } }
        if ($it.Fix) {
            $first = $true
            foreach ($line in (Wrap ([string]$it.Fix) ($script:Wide - $pad.Length - 6))) { if ($first) { Write-Show ($pad + "Fix: " + $line) "Cyan" } else { Write-Show ($pad + "     " + $line) "Cyan" }; $first = $false }
        }
    }
    if ($script:Compact) { foreach ($d in @($do)) { if ($d) { foreach ($line in (Wrap (Short $d) ($script:Wide - 2))) { Write-Show (" " + $line) } } } }
    else {
        # the run's notes, a block per phase (a "phase: " prefix names it); one said twice shows once; the first six
        # (a run that stopped or waits says what stopped it, not what it would have noted)
        $order = New-Object 'System.Collections.Generic.List[string]'; $by = @{ }; $titles = @{ "" = $script:NoteTitle }
        foreach ($ph in $script:NotePhases) { $titles[$ph[0]] = $ph[1] }
        $seen = New-Object 'System.Collections.Generic.HashSet[string]'
        foreach ($note in $(if ($kind -eq "done" -or $kind -eq "part") { $script:NoteList } else { @() })) {
            $phase = ""; $text = $note
            foreach ($ph in $script:NotePhases) { if ($note.StartsWith($ph[0] + ": ")) { $phase = $ph[0]; $text = $note.Substring($ph[0].Length + 2) } }
            if (-not $seen.Add($text)) { continue }
            if (-not $by.ContainsKey($phase)) { $by[$phase] = New-Object 'System.Collections.Generic.List[string]'; $order.Add($phase) }
            $by[$phase].Add($text)
        }
        foreach ($phase in $order) {
            Write-Show (" Notes, {0} ({1})" -f $titles[$phase], $by[$phase].Count) "White"
            $k = 0
            foreach ($text in $by[$phase]) {
                $k++
                if ($k -gt 6 -and -not $script:ShowWork) { Write-Show ("   - and {0} more: see the log" -f ($by[$phase].Count - 6)) "DarkGray"; break }
                $first = $true
                foreach ($line in (Wrap (Short $text) ($script:Wide - 6))) { if ($first) { Write-Show ("   - " + $line) "DarkGray" } else { Write-Show ("     " + $line) "DarkGray" }; $first = $false }
            }
        }
        $steps = @($do | Where-Object { $_ })
        if ($steps.Count -gt 0) {
            Write-Show " What to do" "White"
            $k = 0
            foreach ($d in $steps) {
                $k++
                $first = $true
                foreach ($line in (Wrap $d ($script:Wide - 7))) { if ($first) { Write-Show ("   {0}. {1}" -f $k, $line) } else { Write-Show ("      " + $line) }; $first = $false }
            }
        }
        if ($script:LogFile) { Write-Show (" Full log: {0}" -f (Short $script:LogFile)) "DarkGray" }
    }
    $script:Pend.Clear(); $script:Refused.Clear(); $script:Problems = $null
    $script:NoteList.Clear(); $script:CloseLines.Clear(); $script:CloseDo.Clear()
}

# the folders a tidy report leaves off its paths: the output's, then the input's (the longer first)
function Set-ReportDirs([string]$outBase, [string]$inPath) {
    $sep = [string][IO.Path]::DirectorySeparatorChar
    $d = @()
    if ($outBase) { $d += ([IO.Path]::GetDirectoryName($outBase) + $sep) }
    if ($inPath) { $d += ([IO.Path]::GetDirectoryName($inPath) + $sep) }
    $script:Dirs = @($d | Select-Object -Unique | Sort-Object -Property Length -Descending)
}

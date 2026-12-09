# Console.ps1 -- what a run of CalcFlow.ps1 shows on the screen and writes to its log. Functions and the state they
# share, dot-sourced by CalcFlow.ps1 into its own scope (so $Verb, $Detail and the $script: variables are CalcFlow.ps1's).
# Divided from CalcFlow.ps1 on 2026-12-09 with nothing changed: that file was 2,200 lines.
# Windows PowerShell 5.1 syntax.

# ---- the console (2026-12-09) --------------------------------------------------------------------------------------
# Run all, Setup, Refresh, Check and Print PDFs show a title, one line a step and one closing block that says how it ended and what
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
$script:CfLaid = @('all', 'setup', 'refresh', 'check', 'pdf') -contains $Verb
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

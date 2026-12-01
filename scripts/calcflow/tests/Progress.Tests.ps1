# Progress.Tests.ps1 -- the bar of a long step (cs\Progress.cs): what it draws, that it draws nothing unless bars
# are on, and that new and calcs draw one for each of their long steps without breaking the lines they print.
# The template and every number in it are made up.

$dir = New-TestDir 'progress'

function Reset-CfProgress {
    [CalcFlow.Progress]::Close()
    [CalcFlow.Progress]::Out = $null; [CalcFlow.Progress]::Width = 0; [CalcFlow.Progress]::MinGap = 0.1; [CalcFlow.Progress]::Enabled = $false
}

Test 'a bar: its title, one line written again in place, a line printed above it, and the full bar with the time at the end' {
    $w = New-Object IO.StringWriter
    [CalcFlow.Progress]::Out = $w; [CalcFlow.Progress]::Width = 100; [CalcFlow.Progress]::MinGap = 0; [CalcFlow.Progress]::Enabled = $true
    try {
        [CalcFlow.Progress]::Begin('t', 'Reading the templates', 4)
        [CalcFlow.Progress]::Next('t', 'A.xlsx')
        [CalcFlow.Progress]::Next('t', 'B.xlsx')
        [CalcFlow.Progress]::Next('other', 'the loop of another bar')
        [CalcFlow.Progress]::Peek('t', 2, 'two more, inside a batch')
        [CalcFlow.Progress]::Hide(); $w.WriteLine('  a line of the run'); [CalcFlow.Progress]::Unhide()
        [CalcFlow.Progress]::Step('t')
        [CalcFlow.Progress]::End('t')
        [CalcFlow.Progress]::Next('t', 'after its end')
    }
    finally { Reset-CfProgress }
    $text = $w.ToString() -replace "`r`n", "`n"
    $lines = @($text -split "`n")
    Assert-Equal $lines[0] 'Reading the templates'
    $parts = @($lines[1] -split "`r")
    $frames = @($parts[0..($parts.Count - 2)] | ForEach-Object { $_.TrimEnd() } | Where-Object { $_ })
    Assert-Equal $frames[0] ('[' + ('-' * 40) + '] 0/4 (0.0%)') 'nothing is done yet'
    Assert-Equal $frames[1] ('[' + ('-' * 40) + '] 0/4 (0.0%)  A.xlsx') 'the first is being worked on'
    Assert-Match $frames[2] ('^\[' + ('#' * 10) + ('-' * 30) + '\] 1/4 \(25\.0%\) ETA:\d+s  B\.xlsx$')
    Assert-Match $frames[3] ('^\[' + ('#' * 30) + ('-' * 10) + '\] 3/4 \(75\.0%\) ETA:\d+s  two more, inside a batch$')
    Assert-Equal $frames.Count 4 'the loop of another bar drew nothing'
    Assert-Equal "$($parts[-2].Trim())|$($parts[-1])" '|  a line of the run' 'the bar''s line was cleared for the line printed'
    $after = @(($lines[2] -split "`r") | ForEach-Object { $_.TrimEnd() } | Where-Object { $_ })
    Assert-Match $after[0] '^\[#{30}-{10}\] 3/4 \(75\.0%\)' 'drawn again under the line, where it stood'
    Assert-Match $after[1] '^\[#{30}-{10}\] 3/4 \(75\.0%\)' 'one of the batch is read back: the bar does not step back'
    Assert-Match $after[2] '^\[#{40}\] 4/4 \(100\.0%\) \d+s total$'
    Assert-Equal $lines.Count 4 'the line is closed, and nothing is drawn after the end'
}

Test 'no bar unless bars are on; a line longer than the console is cut, so that it never wraps' {
    $w = New-Object IO.StringWriter
    [CalcFlow.Progress]::Out = $w
    try {
        [CalcFlow.Progress]::Begin('t', 'Reading the templates', 3)
        [CalcFlow.Progress]::Next('t', 'A.xlsx'); [CalcFlow.Progress]::End('t')
        Assert-Equal $w.ToString() '' 'off: nothing at all is printed'
        [CalcFlow.Progress]::Enabled = $true; [CalcFlow.Progress]::Width = 60; [CalcFlow.Progress]::MinGap = 0
        [CalcFlow.Progress]::Begin('t', 'Reading', 3)
        [CalcFlow.Progress]::Next('t', ('a very long name ' * 10))
        [CalcFlow.Progress]::Begin('u', 'Nothing to do', 0)
        [CalcFlow.Progress]::Next('u', 'x')
    }
    finally { Reset-CfProgress }
    $lines = @(($w.ToString() -replace "`r`n", "`n") -split "`n")
    $long = @(($lines[1] -split "`r") | Where-Object { $_ })
    Assert-True (@($long | Where-Object { $_.Length -gt 59 }).Count -eq 0) 'every drawing fits a console of 60 columns'
    Assert-Match $long[1] '\.\.\.$'
    Assert-True ($w.ToString() -notmatch 'Nothing to do') 'a step with nothing to do has no bar; the bar before it was ended'
    Assert-Match $long[-1].TrimEnd() '^\[#{15}\] 3/3 \(100\.0%\) \d+s total$' 'on a narrow console the bar is shorter, and its last line is whole'
}

# ---- through the command line: a one-sheet template, new, then calcs
$lib = Join-Path $dir 'library'
New-Item -ItemType Directory -Force -Path $lib | Out-Null
$y = New-Object CalcFlow.XStyle; $y.Fill = 'FFFFFF99'
$s = New-Object CalcFlow.XOutSheet 'Check'
$s.Set(1, 0, 'Capacity (kip)'); $s.Set(1, 1, (New-Object CalcFlow.XCell 30, $y))
$s.Set(2, 0, 'Demand (kip)'); $s.Set(2, 1, (New-Object CalcFlow.XCell 12, $y))
$s.Set(3, 0, 'Governing ratio'); $s.Set(3, 1, (New-Object CalcFlow.XFormula 'B3/B2', '0.4'))
[CalcFlow.XlsxWriter]::Write((Join-Path $lib 'Tie Check.xlsx'), [CalcFlow.XOutSheet[]]@($s), $null)
$anl = Join-Path $script:Fixtures 'frame-demo.anl'
$full = '\[#{40}\] (\d+)/\1 \(100\.0%\) \d+s total'
$titled = { param($out, $title) @($out | Where-Object { $_ -eq $title }).Count }

Test 'redirected, the commands print no bar: every line is as it was' {
    $o = Invoke-CfCli new -Out (Join-Path $dir 'proj-plain') -Anl $anl -Templates $lib
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-True (($o -join "`n") -notmatch 'Reading the templates|Setting up the tabs|Writing the workbook') ($o -join "`n")
}

Test 'with bars on, new draws one for reading the templates, setting up the tabs and writing the workbook; calcs for the check, the plan and the run' {
    $proj = Join-Path $dir 'proj'
    $wb = Join-Path $proj 'CalcFlow.xlsx'
    $env:CALCFLOW_PROGRESS = '1'
    try {
        $o = Invoke-CfCli new -Out $proj -Anl $anl -Templates $lib
        Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
        foreach ($t in 'Reading the templates', 'Setting up the tabs', 'Writing the workbook') { Assert-Equal (& $titled $o $t) 1 "$t`n$($o -join "`n")" }
        Assert-Equal ([regex]::Matches(($o -join "`n"), $full).Count) 3 ($o -join "`n")
        Assert-True (@($o | Where-Object { $_ -like '*Tie Check.xlsx*' -and $_ -like '*`[*' }).Count -ge 1) 'the bar names the template being read'
        Assert-True (@($o | Where-Object { $_ -like 'learned *1 template workbook*' }).Count -eq 1) 'the lines of the command stay whole, each on its own line'
        if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: calcs is skipped)' -ForegroundColor DarkGray; return }
        $tmp = $wb + '.tmp'
        Save-Cells $wb $tmp @(@('Connection Lib', 'A3', 'TC-1'), @('Connection Lib', 'B3', 'T001 Tie-Check'), @('Model Config', 'F4', 'TC-1'), @('T001 Tie-Check', 'A6', 'TC-1'))
        Move-Item -LiteralPath $tmp -Destination $wb -Force
        $o = Invoke-CfCli calcs -Workbook $wb -Engine libreoffice
        Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
        foreach ($t in 'Checking the template files', "Reading the workbook's tabs", 'Planning the calcs', 'Running the calcs') { Assert-Equal (& $titled $o $t) 1 "$t`n$($o -join "`n")" }
        Assert-Equal ([regex]::Matches(($o -join "`n"), $full).Count) 4 ($o -join "`n")
        # the line of the calc is printed above the bar: after the bar's line is cleared, alone to the end of its line
        $ok = @($o | Where-Object { $_ -match '(^|\r)  ok +\S+ step 1 \(T001 Tie-Check\): \d+ case\(s\)' })
        Assert-Equal $ok.Count 1 ($o -join "`n")
        $pieces = @($ok[0] -split "`r")
        Assert-Match $pieces[-1] '^  ok ' 'the calc''s line stands alone after the bar''s line was cleared'
        if ($pieces.Count -gt 1) { Assert-Equal $pieces[-2].Trim() '' 'cleared with spaces' }
    }
    finally { Remove-Item Env:CALCFLOW_PROGRESS -ErrorAction SilentlyContinue }
}

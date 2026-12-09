# PdfPrint.ps1 -- the filled-in calcs printed to PDF (the verb `pdf`, the menu's "Print the calcs to PDF"; asked by
# the engineer on 2026-12-09). What is printed and where it goes is cs\Pdfs.cs: one PDF for each tab of a filled-in
# copy that holds a reported result, in <project>\FilledInCalcs\PDF, printed when it is missing or older than its
# copy. This file prints them: by Excel in a child stage with a deadline (stages\Print-Pdfs.ps1), or by LibreOffice
# where there is no Excel. Functions only, dot-sourced by CalcFlow.ps1 after Steps.ps1; it reads the script's
# switches ($Engine, $All, $Templates) as the other steps do.
# Windows PowerShell 5.1 syntax.

# The PDFs that wait, printed. Returns the exit code of the verb: 0 when every PDF is there and current, 1 when one
# could not be printed or nothing could be.
function Invoke-CfPdf($P) {
    $project = Split-Path -Parent $P.Work
    $short = '{0}\{1}' -f [CalcFlow.CalcRunner]::FilledFolder, [CalcFlow.Pdfs]::Folder
    $stale = @([CalcFlow.PlanManifest]::Stale($P.Dir))
    foreach ($w in $stale) { Write-Host "[stale] $w (the PDFs are of the last run of the calcs)" -ForegroundColor Yellow }
    $tdir = if ($Templates) { Get-CfFull $Templates[0] } else { $P.Set.Source('templates') }
    $jobs = [CalcFlow.CalcJob]::FromPlan($P.Set, $P.Library, $tdir)
    $plan = [CalcFlow.Pdfs]::Build($jobs, $P.Work, $P.Rev)
    $tabs = @($plan.Jobs)
    $copies = @($tabs | ForEach-Object { $_.Copy } | Select-Object -Unique).Count
    $todo = @($tabs | Where-Object { $_.Due -or ($All -and -not $_.Problem) })
    $bad = @($tabs | Where-Object { $_.Problem })
    $current = $tabs.Count - $todo.Count - $bad.Count
    Write-Host ("pdf      {0} tab(s) of {1} filled-in calc(s) hold a reported result: {2} to print, {3} up to date" -f $tabs.Count, $copies, $todo.Count, $current)
    # what has no PDF, and why
    $notes = @()
    if ($stale.Count -gt 0) { $notes += 'The workbook or a template changed since the calcs ran: the PDFs are of the last run. Run all first to print what the workbook says now.' }
    if ($plan.NotRun -gt 0) { $notes += ("{0} calc step(s) have not run on this model, and have no PDF: Run all runs them." -f $plan.NotRun) }
    if ($plan.NotOk -gt 0) { $notes += ("{0} calc step(s) did not come out (invalid or failed), and are not printed: see the summary." -f $plan.NotOk) }
    if ($plan.NoCopy -gt 0) { $notes += ("{0} calc step(s) have no filled-in copy in {1}, and are not printed: Run all writes it." -f $plan.NoCopy, [CalcFlow.CalcRunner]::FilledFolder) }
    foreach ($t in $notes) { Write-Host "[note ] $t" -ForegroundColor Yellow }
    if ($plan.NoResult -gt 0) { Write-Host ("         {0} calc step(s) are of a template that reports no result (no Use = Y on {1}): none of their tabs is printed" -f $plan.NoResult, [CalcFlow.ProjectBook]::OutputsTab) -ForegroundColor DarkGray }
    if ($tabs.Count -eq 0) {
        Write-CfStep 'Filled-in calcs' 'none to print' 'wait'
        if (-not $script:CfShowAll) { foreach ($t in $notes) { Write-CfSub $t '!' 'Yellow' } }
        $do = @('Run Run all: a PDF is printed from a calc''s filled-in copy, once the calc has come out.')
        if ($plan.NoResult -gt 0 -and $plan.NotRun + $plan.NotOk + $plan.NoCopy -eq 0) { $do = @(("Mark the results to report with Use = Y on {0}, then run Run all: the tab of each is what is printed." -f [CalcFlow.ProjectBook]::OutputsTab)) }
        Close-Cf 'waiting' 'no filled-in calc has a tab to print' $null $null $do
        return 1
    }
    $kind = 'ok'; if ($todo.Count -eq 0) { $kind = 'same' }
    Write-CfStep 'Filled-in calcs' ("{0} tab(s) of {1} calc(s): {2} to print, {3} up to date" -f $tabs.Count, $copies, $todo.Count, $current) $kind
    if (-not $script:CfShowAll) { foreach ($t in $notes) { Write-CfSub $t '!' 'Yellow' } }
    # a PDF named after one of these copies that is no tab's of it now (a result no longer reported) is cleared away
    foreach ($f in $plan.Strays) {
        try { Remove-Item -LiteralPath $f -Force; Write-Host ("         removed {0}: its tab no longer holds a reported result" -f [IO.Path]::GetFileName($f)) -ForegroundColor DarkGray }
        catch { Write-Host ("         could not remove {0}: {1}" -f [IO.Path]::GetFileName($f), $_.Exception.Message) -ForegroundColor Yellow }
    }
    $failed = @()
    foreach ($j in $bad) { $failed += @{ Pdf = $j.Name; Message = $j.Problem } }
    $done = 0
    $by = ''
    $clock = [Diagnostics.Stopwatch]::StartNew()
    if ($todo.Count -gt 0) {
        $excel = $false
        if (Test-CfWindows) { $excel = $null -ne [Type]::GetTypeFromProgID('Excel.Application') }
        $why = ''
        $pick = [CalcFlow.Engines]::Pick($Engine, $excel, [ref]$why)
        if (-not $pick) { Stop-CfArgs $why }
        $runDir = Join-Path $P.Work 'run'
        [CalcFlow.Progress]::Begin('pdf', 'Printing', $todo.Count)
        try {
            if ($pick -eq 'libreoffice') {
                $by = 'LibreOffice'
                $so = [CalcFlow.LibreOffice]::Find()
                $tmp = Join-Path $runDir 'pdf'
                foreach ($j in $todo) {
                    [CalcFlow.Progress]::Next('pdf', $j.Name)
                    try { [CalcFlow.Pdfs]::PrintWithLibreOffice($so, $j, $tmp, (Join-Path $runDir 'libreoffice-profile'), 300); $done++ }
                    catch {
                        $m = $_.Exception.Message
                        if ($_.Exception.InnerException) { $m = $_.Exception.InnerException.Message }
                        $failed += @{ Pdf = $j.Name; Message = $m }
                    }
                }
                Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
            }
            else {
                $by = 'Excel'
                $items = @($todo | ForEach-Object { @{ Copy = $_.Copy; Sheet = $_.Sheet; Pdf = $_.Pdf } })
                $onStep = {
                    param($st)
                    if ($st -match '^printing .+ \((\d+) of (\d+)\)$') { [CalcFlow.Progress]::Peek('pdf', [int]$Matches[1] - 1, ('Excel: printing {0} of {1}' -f $Matches[1], $Matches[2])) }
                    elseif ($st) { [CalcFlow.Progress]::Note('pdf', "Excel: $st") }
                }
                $r = Invoke-CfStage -Name 'Print-Pdfs' -Plan @{ Items = $items; SecondsPerTab = 180 } -WorkDir $runDir -TimeoutSeconds 600 -OnStep $onStep
                if ($r.Result) {
                    $done = @($r.Result.Done | Where-Object { $_ }).Count
                    foreach ($f in @($r.Result.Failed)) { if ($f) { $failed += @{ Pdf = "$($f.Pdf)"; Message = "$($f.Message)" } } }
                }
                # what the stage did not reach (Excel stopped answering, or did not start): each is said
                $why = ''
                if ($r.Killed) { $why = "Excel stopped answering while $($r.Step), and was stopped" }
                elseif (-not $r.Result) { $why = "the print step ended without a result (exit code $($r.ExitCode))" }
                elseif (-not $r.Result.Ok) { $why = "$($r.Result.Message)" }
                if ($why) {
                    $said = @{}
                    foreach ($n in @($r.Result.Done)) { if ($n) { $said["$n"] = $true } }
                    foreach ($f in $failed) { $said[$f.Pdf] = $true }
                    foreach ($j in $todo) { if (-not $said.ContainsKey($j.Name)) { $failed += @{ Pdf = $j.Name; Message = $why } } }
                }
            }
        }
        finally { try { [CalcFlow.Progress]::End('pdf') } catch { } }
    }
    $secs = $clock.Elapsed.TotalSeconds
    foreach ($f in $failed) { Write-Host ("  [error] {0}: {1}" -f $f.Pdf, $f.Message) -ForegroundColor Red }
    if ($todo.Count -gt 0) { Write-Host ("pdf      {0} printed by {1}, {2} not printed ({3:0.0} s): {4}" -f $done, $by, $failed.Count, $secs, (Join-Path $project $short)) }
    if ($todo.Count -eq 0 -and $failed.Count -eq 0) { Write-CfStep 'Print' 'up to date' 'same' }
    elseif ($failed.Count -eq 0) { Write-CfStep 'Print' ("{0} printed   {1:0.0} s" -f $done, $secs) 'ok' }
    else { Write-CfStep 'Print' ("{0} printed, {1} not   {2:0.0} s" -f $done, $failed.Count, $secs) 'stop' }
    $tail = @(("PDFs: {0}" -f $short))
    $head = "{0} PDF(s) printed, {1} up to date" -f $done, $current
    if ($failed.Count -gt 0) {
        $items = @($failed | Select-Object -First 10 | ForEach-Object { @{ Where = $_.Pdf; What = 'was not printed: ' + $_.Message; Fix = 'Close the PDF if it is open, and the filled-in calc if it is open in Excel.' } })
        Close-Cf 'stopped' ("{0} PDF(s) could not be printed; {1}" -f $failed.Count, $head) $tail $items @('Then print again: only what is missing or out of date is printed.')
        return 1
    }
    Close-Cf 'done' $head $tail $null $null
    return 0
}

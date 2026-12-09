# Pdf.Tests.ps1 -- the filled-in calcs printed to PDF (cs\Pdfs.cs, the runner's part in cs\Run.cs): which tabs are
# printed and under what names, when a PDF is due, and how a PDF follows its filled-in copy (removed when the calc is
# written again, moved with the copy when the calc is taken out or the model gets a new name, carried with a carried
# calc). The printing itself is tried with LibreOffice; Excel's is a child stage that only runs on Windows. The verb
# and its screen are in Console.Tests. Every name and number is made up.

$dir = New-TestDir 'pdf'
$P = New-CfFixtureProject (Join-Path $dir 'proj') $null
$plan = New-CfFixturePlan $P
$lib = [CalcFlow.Library]::Load($P.Library)
$script:Spec = Get-Spec $lib

function New-Runner([string]$Work, [string]$Rev) { return New-Object CalcFlow.CalcRunner -ArgumentList @($Work, $Rev, $P.Package) }
function Get-Names([string]$Folder, [string]$Filter) { return @(Get-ChildItem -LiteralPath $Folder -Filter $Filter -File -ErrorAction SilentlyContinue | ForEach-Object { $_.Name } | Sort-Object) }
# a stand-in for each PDF that is due (the tests of what follows a copy need no printing)
function Write-Pdfs($Plan) {
    foreach ($j in $Plan.Jobs) {
        if (-not $j.Due) { continue }
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $j.Pdf) | Out-Null
        Set-Content -LiteralPath $j.Pdf -Value '%PDF-1.4 (a stand-in)'
    }
}

$work = Join-Path (Join-Path $dir 'p1') 'work'
$filled = Join-Path (Join-Path $dir 'p1') 'FilledInCalcs'
$pdfs = Join-Path $filled 'PDF'
$eng = New-Engine $null
$jobs = [CalcFlow.CalcJob]::FromPlan($plan, $lib, $P.Templates)
$runner = New-Runner $work 'R01'
[void]$runner.Run($eng, $runner.Due($jobs, $false, $null))

Test 'what is printed: for each filled-in copy the tab that holds its reported result, a PDF named as the copy, in FilledInCalcs\PDF; two calc tabs of one workbook each go with their own calc; a tab that only holds a flag is not printed' {
    $pl = [CalcFlow.Pdfs]::Build($jobs, $work, 'R01')
    Assert-Equal "$($pl.Jobs.Count) $($pl.NotRun) $($pl.NotOk) $($pl.NoResult) $($pl.NoCopy) $($pl.Strays.Count)" '5 0 0 0 0 0'
    $st = [CalcFlow.CalcStateStore]::Load((Join-Path $work 'data/calc-state.csv'))
    $tab = @{ 'BP' = 'Calc'; 'WG-RECT' = 'Rect. Fillet Weld Group'; 'WG-I' = 'I Fillet Weld Group' }
    foreach ($j in $pl.Jobs) {
        $copy = [IO.Path]::GetFileName(($st.Get($j.Calc, $j.Step).Records -replace '\\', '/'))
        Assert-Equal ([IO.Path]::GetFileName($j.Copy)) $copy
        Assert-Equal $j.Name ([IO.Path]::GetFileNameWithoutExtension($copy) + '.pdf') 'the copy''s name: its template and its connection'
        Assert-Equal $j.Sheet $tab[$j.Template] "$($j.Template): the tab of its reported result"
        Assert-Equal ((Split-Path -Parent $j.Pdf) -replace '\\', '/') (((Resolve-Path -LiteralPath $filled).Path -replace '\\', '/') + '/PDF')
        Assert-Equal "$($j.State) $($j.Due)" 'Missing True'
    }
    # (the base plate's template also reads two flags of its solver on another tab: that tab is not a reported result's)
    Assert-True (@($lib.Templates['BP'].Outputs | Where-Object { $_.Kind -eq 'health' -and $_.Sheet -eq 'Rigid' }).Count -gt 0) 'the fixture has such a flag'
    Assert-Equal @($pl.Jobs | Where-Object { $_.Sheet -eq 'Rigid' }).Count 0
    # the two weld calcs are tabs of one workbook: each PDF is of its own tab
    $w = @($pl.Jobs | Where-Object { $_.Template -like 'WG-*' })
    Assert-Equal (@($w | ForEach-Object { $_.Sheet } | Select-Object -Unique | Sort-Object) -join '|') 'I Fillet Weld Group|Rect. Fillet Weld Group'
    Assert-Equal ([CalcFlow.Pdfs]::FileName('T001 Tie_TC-1', 'Check ', $true)) 'T001 Tie_TC-1 - Check.pdf' 'the tab is added where a copy prints more than one'
    Assert-Equal ([CalcFlow.Pdfs]::FileName('T001 Tie_TC-1', 'Check', $false)) 'T001 Tie_TC-1.pdf'
}

Test 'a copy with reported results on two tabs: a PDF for each, named with its tab' {
    $two = Join-Path $dir 'two-tabs'
    Copy-Item -LiteralPath (Join-Path $P.Library 'text') -Destination (Join-Path $two 'text') -Recurse
    [IO.File]::AppendAllText((Join-Path (Join-Path $two 'text') 'outputs.csv'), "WG-RECT,I Fillet Weld Group,F58,,,Other tab DCR,dcr,Other,,N,,,,`r`n", (New-Object Text.UTF8Encoding($false)))
    $lib2 = [CalcFlow.Library]::Load($two)
    $P2 = New-CfFixtureProject (Join-Path $dir 'proj2') $null
    $plan2 = New-CfFixturePlan $P2 $two
    $jobs2 = @([CalcFlow.CalcJob]::FromPlan($plan2, $lib2, $P2.Templates) | Where-Object { $_.Key -eq 'J1-M4A|1' })
    $w2 = Join-Path (Join-Path $dir 'p2') 'work'
    $script:Spec = Get-Spec $lib2
    try { $s = (New-Runner $w2 'R01').Run((New-Engine $null), [CalcFlow.CalcJob[]]$jobs2) } finally { $script:Spec = Get-Spec $lib }
    Assert-Equal "$($s.Ok) $($s.Failed) $($s.Invalid)" '1 0 0' ($s.Messages -join '; ')
    $pl = [CalcFlow.Pdfs]::Build([CalcFlow.CalcJob[]]$jobs2, $w2, 'R01')
    $base = [IO.Path]::GetFileNameWithoutExtension($pl.Jobs[0].Copy)
    Assert-Equal (@($pl.Jobs | ForEach-Object { $_.Name }) -join '|') "$base - Rect. Fillet Weld Group.pdf|$base - I Fillet Weld Group.pdf"
    Assert-Equal (@($pl.Jobs | ForEach-Object { $_.Sheet }) -join '|') 'Rect. Fillet Weld Group|I Fillet Weld Group'
}

Test 'printed by LibreOffice: the PDF holds its tab and no other; the filled-in copy is not changed' {
    $so = [CalcFlow.LibreOffice]::Find()
    if (-not $so) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    $pl = [CalcFlow.Pdfs]::Build($jobs, $work, 'R01')
    $j = @($pl.Jobs | Where-Object { $_.Template -eq 'WG-I' })[0]
    # (what LibreOffice is given: the same workbook, every tab in it, in which only this tab has something to print)
    $one = Join-Path $dir 'one-tab.xlsx'
    [CalcFlow.XlsxPatch]::OnlySheet($j.Copy, $one, $j.Sheet)
    $tabs = @([CalcFlow.Xlsx]::Read($j.Copy).Sheets | ForEach-Object { $_.Name })
    Assert-True ($tabs.Count -gt 2) 'the fixture workbook has several calc tabs'
    Assert-Equal (@([CalcFlow.Xlsx]::Read($one).Sheets | ForEach-Object { $_.Name }) -join '|') ($tabs -join '|')
    Assert-Equal ([CalcFlow.XlsxCheck]::Tables($one) + [CalcFlow.XlsxCheck]::Validations($one)).Count 0
    $before = [Convert]::ToBase64String([Security.Cryptography.SHA256]::Create().ComputeHash([IO.File]::ReadAllBytes($j.Copy)))
    $tmp = Join-Path $dir 'lo-tmp'
    [CalcFlow.Pdfs]::PrintWithLibreOffice($so, $j, $tmp, (Join-Path $dir 'lo-profile'), 300)
    Assert-True (Test-Path -LiteralPath $j.Pdf) $j.Pdf
    Assert-Equal ([Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($j.Pdf), 0, 5)) '%PDF-'
    Assert-Equal ([Convert]::ToBase64String([Security.Cryptography.SHA256]::Create().ComputeHash([IO.File]::ReadAllBytes($j.Copy)))) $before
    Assert-Equal @(Get-ChildItem -LiteralPath $tmp -ErrorAction SilentlyContinue).Count 0 'nothing is left of the copy it was printed from'
    # what the PDF says: its own tab's heading and no other tab's (each tab of the fixture is headed by its title;
    # the words after the title's dash are compared, as a PDF may hold the dash another way)
    $totext = Get-CfCommand 'pdftotext'
    if ($totext) {
        $text = (& $totext $j.Pdf - 2>$null) -join "`n"
        $title = { param($tab) $t = [CalcFlow.Xlsx]::Read($j.Copy).Sheet($tab).Text(0, 0); ($t -split '[^\x20-\x7E]+')[-1].Trim() }
        $mine = & $title $j.Sheet
        Assert-True ($mine.Length -gt 5 -and $text.Contains($mine)) "its own heading '$mine' is in it"
        foreach ($tab in @($tabs | Where-Object { $_ -ne $j.Sheet })) {
            $other = & $title $tab
            if ($other.Length -gt 5 -and -not $mine.Contains($other)) { Assert-True (-not $text.Contains($other)) "the heading of tab '$tab' ($other) is not" }
        }
    }
    Assert-Equal @([CalcFlow.Pdfs]::Build($jobs, $work, 'R01').Jobs | Where-Object { $_.Name -eq $j.Name })[0].State 'Up to date'
    $missing = $null
    try { [CalcFlow.XlsxPatch]::OnlySheet($j.Copy, $one, 'No such tab') } catch { $missing = $_.Exception.InnerException.Message }
    Assert-Match $missing "has no sheet 'No such tab'$"
}

Test 'a PDF is due when it is missing or older than its copy; one named after a copy that is no tab''s of it is a stray' {
    Remove-Item -LiteralPath $pdfs -Recurse -Force -ErrorAction SilentlyContinue
    Write-Pdfs ([CalcFlow.Pdfs]::Build($jobs, $work, 'R01'))
    $pl = [CalcFlow.Pdfs]::Build($jobs, $work, 'R01')
    Assert-Equal (@($pl.Jobs | ForEach-Object { $_.State } | Select-Object -Unique) -join '|') 'Up to date'
    Assert-Equal @($pl.Jobs | Where-Object { $_.Due }).Count 0
    $j = $pl.Jobs[0]
    [IO.File]::SetLastWriteTimeUtc($j.Pdf, [IO.File]::GetLastWriteTimeUtc($j.Copy).AddMinutes(-5))
    Assert-Equal @([CalcFlow.Pdfs]::Build($jobs, $work, 'R01').Jobs | Where-Object { $_.Due } | ForEach-Object { "$($_.Name): $($_.State)" }) "$($j.Name): Out of date"
    [IO.File]::SetLastWriteTimeUtc($j.Pdf, [DateTime]::UtcNow)
    # a PDF of a tab that is no longer a reported result's, and one that is not the tool's
    $base = [IO.Path]::GetFileNameWithoutExtension($j.Copy)
    Set-Content -LiteralPath (Join-Path $pdfs "$base - Old tab.pdf") -Value 'x'; Set-Content -LiteralPath (Join-Path $pdfs 'my notes.pdf') -Value 'x'
    Assert-Equal (@([CalcFlow.Pdfs]::Build($jobs, $work, 'R01').Strays | ForEach-Object { [IO.Path]::GetFileName($_) }) -join '|') "$base - Old tab.pdf"
    Remove-Item -LiteralPath (Join-Path $pdfs "$base - Old tab.pdf")
}

Test 'a calc written again loses its PDF at once; the others keep theirs' {
    $x = [CalcFlow.CalcStateStore]::Load((Join-Path $work 'data/calc-state.csv')).Get('J2-M2A', 1)
    $mine = [IO.Path]::GetFileNameWithoutExtension(($x.Records -replace '\\', '/')) + '.pdf'
    $had = Get-Names $pdfs '*.pdf'
    Assert-True ($had -contains $mine) ($had -join ', ')
    $s = $runner.Run($eng, $runner.Due($jobs, $true, [string[]]@('J2-M2A')))
    Assert-Equal "$($s.Jobs) $($s.Ok)" '1 1'
    Assert-Equal ((Get-Names $pdfs '*.pdf') -join '|') (@($had | Where-Object { $_ -ne $mine }) -join '|') 'its PDF is gone, the others and the engineer''s own file are there'
    $pl = [CalcFlow.Pdfs]::Build($jobs, $work, 'R01')
    Assert-Equal (@($pl.Jobs | Where-Object { $_.Due } | ForEach-Object { "$($_.Name): $($_.State)" }) -join '|') "${mine}: Missing"
    Write-Pdfs $pl
}

Test 'a calc that did not come out, one never run on this model and one whose copy is not there have no PDF, and each is counted' {
    $w3 = Join-Path (Join-Path $dir 'p3') 'work'
    $bad = New-Engine { param($b, $t, $d) if ($t.Template -eq 'WG-I') { $d['I Fillet Weld Group!F58'] = [CalcFlow.CellError]::new('#DIV/0!') } }
    $r = New-Runner $w3 'R01'
    # (four of the five steps run: two weld calcs come out invalid; the gusset's second step is left out)
    $some = @($jobs | Where-Object { $_.Key -ne 'J1-M4A|2' })
    $s = $r.Run($bad, [CalcFlow.CalcJob[]]$some)
    Assert-Equal "$($s.Ok) $($s.Invalid)" '2 2'
    $x = [CalcFlow.CalcStateStore]::Load((Join-Path $w3 'data/calc-state.csv')).Get('G-BP', 1)
    Remove-Item -LiteralPath (Join-Path $w3 $x.Records)
    $pl = [CalcFlow.Pdfs]::Build($jobs, $w3, 'R01')
    Assert-Equal "$($pl.Jobs.Count) $($pl.NotOk) $($pl.NotRun) $($pl.NoCopy) $($pl.NoResult)" '1 2 1 1 0'
    Assert-Equal $pl.Jobs[0].Calc 'J1-M4A'
    # on another model's name nothing has run
    $pl = [CalcFlow.Pdfs]::Build($jobs, $w3, 'R09')
    Assert-Equal "$($pl.Jobs.Count) $($pl.NotRun)" '0 5'
}

Test 'a calc taken out of the workbook: its PDF goes with its copy to No longer used' {
    $x = [CalcFlow.CalcStateStore]::Load((Join-Path $work 'data/calc-state.csv')).Get('J3-M2B', 1)
    $base = [IO.Path]::GetFileNameWithoutExtension(($x.Records -replace '\\', '/'))
    $left = New-Object 'System.Collections.Generic.List[string]'
    foreach ($j in $jobs) { if ($j.Calc -ne 'J3-M2B' -and -not $left.Contains($j.Calc)) { $left.Add($j.Calc) } }
    $gone = @($runner.Retire($left))
    Assert-Equal $gone.Count 1
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $pdfs "$base.pdf"))) 'not in PDF any more'
    Assert-Equal ((Get-Names (Join-Path $filled 'No longer used') '*') -join '|') "$base.pdf|$base.xlsx"
}

Test 'a model under a new name: the PDFs go with their copies to Earlier, and a calc that is carried has its PDF again, up to date' {
    $had = @(Get-Names $pdfs '*.pdf' | Where-Object { $_ -ne 'my notes.pdf' })
    Assert-Equal $had.Count 4
    $left = @($jobs | Where-Object { $_.Calc -ne 'J3-M2B' })
    $r2 = New-Runner $work 'R02'
    $s = $r2.Run($eng, $r2.Due([CalcFlow.CalcJob[]]$left, $false, $null))
    Assert-Equal "$($s.Jobs) $($s.Carried) $($s.Stuck.Count)" '4 4 0'
    $aside = Join-Path $filled 'Earlier/R01'
    Assert-Equal ((Get-Names (Join-Path $aside 'PDF') '*.pdf') -join '|') ($had -join '|') 'the PDFs of the model before, with its copies'
    Assert-Equal ((Get-Names (Join-Path $aside 'No longer used') '*.pdf').Count) 1 'and the one of the calc taken out'
    Assert-Equal ((Get-Names $pdfs '*.pdf') -join '|') (@($had + 'my notes.pdf' | Sort-Object) -join '|') 'each carried calc has its PDF; a file that is not the tool''s stayed'
    $pl = [CalcFlow.Pdfs]::Build([CalcFlow.CalcJob[]]$left, $work, 'R02')
    Assert-Equal "$($pl.Jobs.Count) $(@($pl.Jobs | Where-Object { $_.Due }).Count)" '4 0' 'none is due: copy and PDF kept the times they had'
    Assert-Equal ([CalcFlow.Pdfs]::Build([CalcFlow.CalcJob[]]$left, $work, 'R01').Jobs.Count) 0 'nothing is printed for a model that is not the one in use'
}

Test 'the stage that prints with Excel, run on a stand-in for Excel: each tab to its PDF, a tab that is hidden shown first, one that is not there or a copy that does not open listed with why, nothing saved' {
    # The stage script itself (stages\Print-Pdfs.ps1) in a folder where ExcelCom.ps1 is a stand-in: Excel is not
    # here, so this is the stage's own flow, not Excel's printing.
    $tree = Join-Path $dir 'stage'
    New-Item -ItemType Directory -Force -Path (Join-Path $tree 'stages') | Out-Null
    Copy-Item -LiteralPath (Join-Path $script:CalcFlow 'stages/Print-Pdfs.ps1') -Destination (Join-Path $tree 'stages/Print-Pdfs.ps1')
    Copy-Item -LiteralPath (Join-Path $script:CalcFlow 'Stage.ps1') -Destination (Join-Path $tree 'Stage.ps1')
    Set-Content -LiteralPath (Join-Path $tree 'Import-CalcFlow.ps1') -Value 'function Import-CalcFlowEngine { }'
    $log = Join-Path $tree 'calls.txt'
    Set-Content -LiteralPath (Join-Path $tree 'ExcelCom.ps1') -Value @'
function New-CfExcel { return [pscustomobject]@{ App = [pscustomobject]@{ Version = '0.0 stand-in' }; Pid = 0 } }
function Close-CfExcel { param($Excel) Add-Content -LiteralPath $env:CF_STAND_IN_LOG -Value 'excel closed' }
function Invoke-CfCom { param([scriptblock]$Body) return & $Body }
function Open-CfWorkbook {
    param($Excel, [string]$Path, [switch]$ReadOnly)
    if ($Path -like '*will-not-open*') { throw 'the stand-in cannot open this one' }
    Add-Content -LiteralPath $env:CF_STAND_IN_LOG -Value ("opened {0} readonly={1}" -f [IO.Path]::GetFileName($Path), [bool]$ReadOnly)
    $sheets = @()
    foreach ($n in 'Calc', 'Second ', 'Hidden one') {
        $s = [pscustomobject]@{ Name = $n; Visible = -1 }
        if ($n -eq 'Hidden one') { $s.Visible = 0 }
        $s | Add-Member -MemberType ScriptMethod -Name ExportAsFixedFormat -Value {
            param($type, $file, $quality, $props, $ignoreAreas)
            if ($this.Visible -ne -1) { throw 'a hidden tab cannot be printed' }
            [IO.File]::WriteAllText($file, ("%PDF stand-in|{0}|type={1}|ignore print areas={2}" -f $this.Name, $type, $ignoreAreas))
        }
        $sheets += $s
    }
    $wb = [pscustomobject]@{ Worksheets = $sheets }
    $wb | Add-Member -MemberType ScriptMethod -Name Close -Value { param($save) Add-Content -LiteralPath $env:CF_STAND_IN_LOG -Value ("closed save={0}" -f [bool]$save) }
    return $wb
}
'@
    $out = Join-Path $tree 'PDF'
    New-Item -ItemType Directory -Force -Path $out | Out-Null
    Set-Content -LiteralPath (Join-Path $out 'a.pdf') -Value 'the PDF from before'
    $copy = Join-Path $tree 'copy.xlsx'
    $stagePlan = @{
        Items = @(
            @{ Copy = $copy; Sheet = 'Calc'; Pdf = (Join-Path $out 'a.pdf') },
            @{ Copy = $copy; Sheet = 'Second'; Pdf = (Join-Path $out 'b.pdf') },
            @{ Copy = $copy; Sheet = 'Hidden one'; Pdf = (Join-Path $out 'c.pdf') },
            @{ Copy = $copy; Sheet = 'No such tab'; Pdf = (Join-Path $out 'd.pdf') },
            @{ Copy = (Join-Path $tree 'will-not-open.xlsx'); Sheet = 'Calc'; Pdf = (Join-Path $out 'e.pdf') })
        Heartbeat = (Join-Path $tree 'hb'); ResultFile = (Join-Path $tree 'result.json'); SecondsPerTab = 30
    }
    $planFile = Join-Path $tree 'plan.json'
    [IO.File]::WriteAllText($planFile, ($stagePlan | ConvertTo-Json -Depth 6))
    $env:CF_STAND_IN_LOG = $log
    try { $o = @(& (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy Bypass -File (Join-Path $tree 'stages/Print-Pdfs.ps1') -Plan $planFile 2>&1 | ForEach-Object { "$_" }) }
    finally { $env:CF_STAND_IN_LOG = $null }
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $r = [IO.File]::ReadAllText($stagePlan.ResultFile) | ConvertFrom-Json
    Assert-Equal "$($r.Ok) $($r.Version)" 'True 0.0 stand-in'
    Assert-Equal (@($r.Done) -join '|') 'a.pdf|b.pdf|c.pdf'
    Assert-Equal (@($r.Failed | ForEach-Object { "$($_.Pdf): $($_.Message)" }) -join ' / ') "d.pdf: copy.xlsx has no tab 'No such tab' / e.pdf: the stand-in cannot open this one"
    # each tab by its name (one named with a space at its end too), as a PDF (type 0), its print areas kept
    Assert-Equal ([IO.File]::ReadAllText((Join-Path $out 'a.pdf'))) '%PDF stand-in|Calc|type=0|ignore print areas=False' 'the PDF from before is replaced'
    Assert-Equal ([IO.File]::ReadAllText((Join-Path $out 'b.pdf'))) '%PDF stand-in|Second |type=0|ignore print areas=False'
    Assert-Equal ([IO.File]::ReadAllText((Join-Path $out 'c.pdf'))) '%PDF stand-in|Hidden one|type=0|ignore print areas=False' 'a hidden tab is shown for the print'
    Assert-Equal ((Get-Names $out '*') -join '|') 'a.pdf|b.pdf|c.pdf' 'no PDF of what failed, and nothing left half-written'
    # the copy is opened once, read-only, and closed without saving; Excel is closed at the end
    Assert-Equal (@(Get-Content -LiteralPath $log) -join ' / ') 'opened copy.xlsx readonly=True / closed save=False / excel closed'
    Assert-Match ([IO.File]::ReadAllText($stagePlan.Heartbeat)) '^\d+\|0\|(printing|opening) '
}

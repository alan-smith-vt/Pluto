# Run.Tests.ps1 -- the calc stage with the tests' engine (CalcFlow.ScriptedEngine), on the fixture project: jobs from
# the plan, cells written where the library says (in the template's units, text as text), the governing case per
# check and per connection of a group, records per check, invalid and failed cases, what is due on the next run,
# a new revision carried forward (the copies of the model before set aside first), and a stale plan refused. The engine's DCRs are computed from the load cells it
# finds in each copy, so a wrong write shows up as a wrong DCR.

$dir = New-TestDir 'run'
$P = New-CfFixtureProject (Join-Path $dir 'proj') $null
$plan = New-CfFixturePlan $P
$lib = [CalcFlow.Library]::Load($P.Library)
$script:Spec = Get-Spec $lib

# the expected DCR of each demand row, from demands.csv
function Get-Expected($Plan) {
    $x = @{}
    foreach ($d in $Plan.Demands) {
        $key = "$($d['Calc'])|$($d['Step'])|$($d['Row'])"
        $x[$key] = ([Math]::Abs([double]$d['Fx (kip)']) + [Math]::Abs([double]$d['Fy (kip)']) + [Math]::Abs([double]$d['Fz (kip)'])) / 10.0
    }
    return $x
}
$expected = Get-Expected $plan

function New-Runner([string]$Work, [string]$Rev) {
    return New-Object CalcFlow.CalcRunner -ArgumentList @($Work, $Rev, $P.Package)
}

function Read-Checks([string]$Work, [string]$Calc, [int]$Step) {
    return @([CalcFlow.Csv]::ReadTable((Join-Path $Work "data/results/${Calc}__s$Step.checks.csv")))
}

Test 'jobs from the plan: one per ready calc step, an evaluation per demand row, inputs at their cells (names resolved), text kept as text' {
    $jobs = [CalcFlow.CalcJob]::FromPlan($plan, $lib, $P.Templates)
    Assert-Equal (@($jobs | ForEach-Object { "$($_.Calc)/$($_.Step)/$($_.Template)" }) -join ' ') 'G-BP/1/BP J1-M4A/1/WG-RECT J1-M4A/2/WG-RECT J2-M2A/1/WG-I J3-M2B/1/WG-I'
    foreach ($j in $jobs) {
        Assert-Equal $j.Problem ''
        Assert-Equal $j.Units.Count @($plan.Demands | Where-Object { $_['Calc'] -eq $j.Calc -and [int]$_['Step'] -eq $j.Step }).Count "$($j.Key) units"
        Assert-Equal $j.InputHash.Length 64
    }
    $bp = @($jobs | Where-Object { $_.Template -eq 'BP' })[0]
    $w = @($bp.Units[0].Writes | Where-Object { $_.Address -eq 'B5' -and $_.Sheet -eq 'Calc' })
    Assert-Equal $w.Count 1 'Bp (a defined name) is written at Calc!B5'
    Assert-True ($w[0].Value -is [double]) 'a number is written as a number'
    $rect = @($jobs | Where-Object { $_.Key -eq 'J1-M4A|2' })[0]
    $method = @($rect.Units[0].Writes | Where-Object { $_.Address -eq 'B5' })[0]
    Assert-Equal "$($method.Sheet)|$($method.Value)" 'Rect. Fillet Weld Group|LRFD'
    $wleg = @($rect.Units[0].Writes | Where-Object { $_.Address -eq 'B6' })[0]
    Assert-Equal $wleg.Value 0.375 'the step override'
    Assert-Equal (@($rect.Reads | ForEach-Object { "$($_.Label)=$($_.Sheet)!$([CalcFlow.Xlsx]::Ref($_.Row, $_.Col))" }) -join ' ') 'Governing DCR=Rect. Fillet Weld Group!F49'
}

$work = Join-Path $dir 'work'
$eng = New-Engine $null
$runner = New-Runner $work 'R01'
$jobs = [CalcFlow.CalcJob]::FromPlan($plan, $lib, $P.Templates)
$due = $runner.Due($jobs, $false, $null)
$sum = $runner.Run($eng, $due)

Test 'a run: every case calculated from its own written loads, the largest DCR per check with its case, per connection of a group' {
    Assert-Equal "$($sum.Jobs) $($sum.Ok) $($sum.Invalid) $($sum.Failed)" '5 5 0 0'
    Assert-Equal $sum.Evaluations @($plan.Demands).Count
    foreach ($j in $jobs) {
        $rows = @([CalcFlow.Csv]::ReadTable((Join-Path $work "data/results/$($j.Calc)__s$($j.Step).csv")))
        foreach ($r in $rows) { Assert-Near ([double]$r['Governing DCR']) $expected["$($j.Calc)|$($j.Step)|$($r['Row'])"] 1e-9 "$($j.Key) row $($r['Row'])" }
        $whole = @(Read-Checks $work $j.Calc $j.Step | Where-Object { $_['Connection'] -eq '' })
        $best = $rows | Sort-Object { [double]$_['Governing DCR'] } -Descending | Select-Object -First 1
        Assert-Near ([double]$whole[0]['Max DCR']) ([double]$best['Governing DCR']) 1e-12 $j.Key
        Assert-Equal $whole[0]['LC'] $best['LC'] "$($j.Key) governing case"
    }
    $g = Read-Checks $work 'G-BP' 1
    Assert-Equal (@($g | ForEach-Object { $_['Connection'] }) -join ',') ',J1-M1A,J4-M3B'
    foreach ($c in 'J1-M1A', 'J4-M3B') {
        $mine = @($plan.Demands | Where-Object { $_['Calc'] -eq 'G-BP' -and $_['Connection'] -eq $c } | ForEach-Object { $expected["G-BP|1|$($_['Row'])"] } | Measure-Object -Maximum).Maximum
        Assert-Near ([double]@($g | Where-Object { $_['Connection'] -eq $c })[0]['Max DCR']) $mine 1e-12 $c
    }
}

Test 'records: the filled-in copy of each governing case beside the work folder, in FilledInCalcs itself, named by its template and connection; its stamp in the work folder; the state names them' {
    $st = [CalcFlow.CalcStateStore]::Load((Join-Path $work 'data/calc-state.csv'))
    foreach ($j in $jobs) {
        $s = $st.Get($j.Calc, $j.Step)
        Assert-Equal "$($s.Result) $($s.Rev) $($s.Engine)" 'OK R01 Scripted'
        Assert-Equal $s.InputHash $j.InputHash
        $rec = Join-Path $work $s.Records
        Assert-True (Test-Path -LiteralPath $rec) "no record $rec"
        Assert-Match $s.Records ("^\.\.[\\/]FilledInCalcs[\\/]" + [regex]::Escape($j.Template) + "_[^\\/]+$") $s.Records
        Assert-True ([IO.Path]::GetFileName($s.Records).Length -lt 80) 'a name of the template and the connection, not of every check'
        $json = [IO.File]::ReadAllText((Join-Path $work "records/R01/$($j.Calc)/s$($j.Step).calcflow.json")) | ConvertFrom-Json
        Assert-Equal "$($json.engine) $($json.rev) $($json.inputHash)" "Scripted R01 $($j.InputHash)"
        $top = @(Read-Checks $work $j.Calc $j.Step | Where-Object { $_['Connection'] -eq '' })[0]
        Assert-Equal $json.governs[0].lc $top['LC']
        # the record is the copy the DCR was read from
        $b = [CalcFlow.TemplateBook]::Open($rec)
        $out = @($j.Reads | Where-Object { $_.Out.Kind -eq 'dcr' })[0]
        Assert-Near ([double]$b.Sheet($out.Sheet).Get($out.Row, $out.Col).Value) ([double]$top['Max DCR']) 1e-12
    }
    Assert-Equal @(Get-ChildItem -LiteralPath (Join-Path $work 'run') -Directory -ErrorAction SilentlyContinue).Count 0
}

Test 'the next run: nothing is due; a changed input makes its one step due; a missing record makes its step due' {
    $r2 = New-Runner $work 'R01'
    Assert-Equal $r2.Due($jobs, $false, $null).Count 0
    Assert-Equal $r2.Due($jobs, $true, $null).Count 5 '-All'
    $calcs = New-Object 'System.Collections.Generic.List[string]'; $calcs.Add('J2-M2A')
    Assert-Equal (@($r2.Due($jobs, $true, $calcs) | ForEach-Object { $_.Key }) -join ' ') 'J2-M2A|1' '-Calc'
    # an edited plan value (as a re-plan with another parameter would give)
    $copy = Join-Path $dir 'plan-edited'
    Copy-Item -LiteralPath $P.Plan -Destination $copy -Recurse
    $text = [IO.File]::ReadAllText((Join-Path $copy 'plan.csv'))
    $line = @($text -split "`r`n" | Where-Object { $_ -match '^J1-M4A,BRC-GUSSET,2,.*,B6,' })[0]
    [IO.File]::WriteAllText((Join-Path $copy 'plan.csv'), $text.Replace($line, ($line -replace ',0\.375,', ',0.5,')), (New-Object Text.UTF8Encoding($true)))
    $edited = [CalcFlow.CalcJob]::FromPlan([CalcFlow.PlanSet]::Load($copy), $lib, $P.Templates)
    $d = @($r2.Due($edited, $false, $null))
    Assert-Equal (@($d | ForEach-Object { "$($_.Key): $($_.Due)" }) -join '; ') 'J1-M4A|2: inputs changed'
    $st = [CalcFlow.CalcStateStore]::Load((Join-Path $work 'data/calc-state.csv'))
    Remove-Item -LiteralPath (Join-Path $work $st.Get('J2-M2A', 1).Records)
    Assert-Equal (@($r2.Due($jobs, $false, $null) | ForEach-Object { "$($_.Key): $($_.Due)" }) -join '; ') 'J2-M2A|1: a record is missing'
    $s = $r2.Run($eng, $r2.Due($jobs, $false, $null))
    Assert-Equal "$($s.Jobs) $($s.Ok)" '1 1'
    Assert-Equal $r2.Due($jobs, $false, $null).Count 0
}

Test 'a new revision: the copies of the model before go to Earlier\<its name> with their plate models, and unchanged inputs carry each record forward instead of calculating again' {
    $r3 = New-Runner $work 'R02'
    $d = $r3.Due($jobs, $false, $null)
    Assert-Equal (@($d | ForEach-Object { $_.Due } | Select-Object -Unique) -join '|') 'new revision R02 (carried from R01)'
    $calls = $eng.Calls
    $filled = Join-Path $work '../FilledInCalcs'
    $was = @(Get-ChildItem -LiteralPath $filled -Filter '*.xlsx' | ForEach-Object { $_.Name } | Sort-Object)
    Assert-Equal $was.Count 5
    # a model written from the first calc's copy, its results, and a file STAAD left under its name (made-up files):
    # they go with the copy
    $st0 = [CalcFlow.CalcStateStore]::Load((Join-Path $work 'data/calc-state.csv'))
    $copy = [IO.Path]::GetFileNameWithoutExtension((($st0.Get($jobs[0].Calc, $jobs[0].Step).Records -split '\|')[0] -replace '\\', '/'))
    $m = [CalcFlow.Models]::Dir($work)
    Assert-Equal ($m -replace '\\', '/') (((Resolve-Path -LiteralPath $filled).Path -replace '\\', '/') + '/STD Models')
    New-Item -ItemType Directory -Force -Path $m | Out-Null
    Set-Content -LiteralPath (Join-Path $m "$copy.std") -Value 'STAAD SPACE'; Set-Content -LiteralPath (Join-Path $m "$copy.ANL") -Value 'results'
    Set-Content -LiteralPath (Join-Path $m "$copy.log") -Value 'left by STAAD'; Set-Content -LiteralPath (Join-Path $m 'another.std') -Value 'not a calc''s'
    $when = [DateTime]::UtcNow.AddDays(-3)
    [IO.File]::SetLastWriteTimeUtc((Join-Path $m "$copy.std"), $when)
    $s = $r3.Run($eng, $d)
    Assert-Equal "$($s.Carried) $($s.Evaluations) $($s.Stuck.Count)" '5 0 0'
    Assert-Equal $eng.Calls $calls 'the engine was not called'
    Assert-Equal ($s.Aside -join '|').Replace('/', '\') 'the 5 filled-in calc(s) of model R01 are now in FilledInCalcs\Earlier\R01, their plate models in STD Models there'
    # the folder of the model before: every copy, and the model's files
    $aside = Join-Path $filled 'Earlier/R01'
    Assert-Equal (@(Get-ChildItem -LiteralPath $aside -Filter '*.xlsx' | ForEach-Object { $_.Name } | Sort-Object) -join '|') ($was -join '|')
    Assert-Equal (@(Get-ChildItem -LiteralPath (Join-Path $aside 'STD Models') | ForEach-Object { $_.Name } | Sort-Object) -join '|') (@("$copy.ANL", "$copy.log", "$copy.std" | Sort-Object) -join '|')
    # FilledInCalcs: this model's copies, the carried model and its results with the time they had
    Assert-Equal (@(Get-ChildItem -LiteralPath $filled -Filter '*.xlsx' | ForEach-Object { $_.Name } | Sort-Object) -join '|') ($was -join '|')
    Assert-Equal (@(Get-ChildItem -LiteralPath $m | ForEach-Object { $_.Name } | Sort-Object) -join '|') (@("$copy.ANL", "$copy.std", 'another.std' | Sort-Object) -join '|') 'the model and its results are carried with the copy; a file that is no calc''s stays'
    Assert-True ([Math]::Abs(([IO.File]::GetLastWriteTimeUtc((Join-Path $m "$copy.std")) - $when).TotalSeconds) -lt 2) 'with the time the model was written'
    $st = [CalcFlow.CalcStateStore]::Load((Join-Path $work 'data/calc-state.csv'))
    foreach ($j in $jobs) {
        $x = $st.Get($j.Calc, $j.Step)
        Assert-Equal "$($x.Rev) $($x.CarriedFrom)" 'R02 R01'
        Assert-Match $x.Records '^\.\.[\\/]FilledInCalcs[\\/][^\\/]+$'
        Assert-True (Test-Path -LiteralPath (Join-Path $work $x.Records)) $x.Records
        $json = [IO.File]::ReadAllText((Join-Path $work "records/R02/$($j.Calc)/s$($j.Step).calcflow.json")) | ConvertFrom-Json
        Assert-Equal "$($json.rev) $($json.carriedFrom) $($json.carriedTo)" 'R01 R01 R02'
        Assert-Match @(Read-Checks $work $j.Calc $j.Step | Where-Object { $_['Connection'] -eq '' })[0]['Record'] '^\.\.[\\/]FilledInCalcs[\\/][^\\/]+$'
    }
    Assert-Equal $r3.Due($jobs, $false, $null).Count 0
}

# a project of its own for the tests of a model's name that changes: five calcs run on R01
function New-Named([string]$Name) {
    $w = Join-Path (Join-Path $dir $Name) 'work'
    $script:Spec = Get-Spec $lib
    $e = New-Engine $null
    $all = [CalcFlow.CalcJob]::FromPlan($plan, $lib, $P.Templates)
    $r = New-Runner $w 'R01'
    [void]$r.Run($e, $r.Due($all, $false, $null))
    return [pscustomobject]@{ Work = $w; Filled = (Join-Path (Join-Path $dir $Name) 'FilledInCalcs'); Engine = $e; Jobs = $all; State = (Join-Path $w 'data/calc-state.csv') }
}
function Get-Copies([string]$Folder) { return @(Get-ChildItem -LiteralPath $Folder -Filter '*.xlsx' -ErrorAction SilentlyContinue | ForEach-Object { $_.Name } | Sort-Object) }

Test 'a new revision with one input changed: that calc is calculated, the others carried, and the copy of the model before is kept as it was' {
    $n = New-Named 'p-changed'
    $r = New-Runner $n.Work 'R02'
    $edited = [CalcFlow.CalcJob]::FromPlan($plan, $lib, $P.Templates)
    $one = @($edited | Where-Object { $_.Key -eq 'J2-M2A|1' })[0]
    $one.InputHash = 'f' * 64
    $name = [IO.Path]::GetFileName(([CalcFlow.CalcStateStore]::Load($n.State).Get('J2-M2A', 1).Records -replace '\\', '/'))
    $before = [IO.File]::ReadAllBytes((Join-Path $n.Filled $name))
    $calls = $n.Engine.Calls
    $s = $r.Run($n.Engine, $r.Due($edited, $false, $null))
    Assert-Equal "$($s.Jobs) $($s.Carried) $($s.Ok) $($s.Failed)" '5 4 1 0'
    Assert-True ($n.Engine.Calls -gt $calls) 'the changed calc was calculated'
    Assert-Equal (Get-Copies (Join-Path $n.Filled 'Earlier/R01')).Count 5 'every copy of the model before is set aside'
    Assert-Equal ([Convert]::ToBase64String([IO.File]::ReadAllBytes((Join-Path $n.Filled "Earlier/R01/$name")))) ([Convert]::ToBase64String($before)) 'as it was'
    Assert-Equal (Get-Copies $n.Filled).Count 5
    $x = [CalcFlow.CalcStateStore]::Load($n.State).Get('J2-M2A', 1)
    Assert-Equal "$($x.Rev)|$($x.CarriedFrom)|$($x.InputHash)" "R02||$('f' * 64)"
}

Test 'a model''s name used a second time: nothing in Earlier is written over, the copies go to a second folder' {
    $n = New-Named 'p-twice'
    foreach ($rev in 'R02', 'R01', 'R03') {
        $r = New-Runner $n.Work $rev
        $s = $r.Run($n.Engine, $r.Due($n.Jobs, $false, $null))
        Assert-Equal "$rev $($s.Carried) $($s.Stuck.Count)" "$rev 5 0"
        if ($rev -eq 'R02') { $first = [IO.File]::GetLastWriteTimeUtc((Join-Path $n.Filled "Earlier/R01/$((Get-Copies (Join-Path $n.Filled 'Earlier/R01'))[0])")) }
    }
    Assert-Equal (@(Get-ChildItem -LiteralPath (Join-Path $n.Filled 'Earlier') -Directory | ForEach-Object { $_.Name } | Sort-Object) -join '|') 'R01|R01 (2)|R02'
    foreach ($f in 'R01', 'R01 (2)', 'R02') { Assert-Equal (Get-Copies (Join-Path $n.Filled "Earlier/$f")).Count 5 $f }
    Assert-Equal ([IO.File]::GetLastWriteTimeUtc((Join-Path $n.Filled "Earlier/R01/$((Get-Copies (Join-Path $n.Filled 'Earlier/R01'))[0])"))) $first 'the first R01 copies were not touched'
    Assert-Equal (Get-Copies $n.Filled).Count 5 'and FilledInCalcs holds the model in use'
    $st = [CalcFlow.CalcStateStore]::Load($n.State)
    foreach ($j in $n.Jobs) { Assert-Equal $st.Get($j.Calc, $j.Step).Rev 'R03' }
    Assert-Equal (New-Runner $n.Work 'R03').Due($n.Jobs, $false, $null).Count 0
}

Test 'a calc left on the model before, when that model''s name comes back: it runs once more, and Earlier is not named as a folder from before' {
    $n = New-Named 'p-back'
    # R02 runs four of the calcs: all five copies of R01 are set aside, four are carried, one stays on R01
    $r2 = New-Runner $n.Work 'R02'
    $four = [string[]]@($n.Jobs | Where-Object { $_.Calc -ne 'J2-M2A' } | ForEach-Object { $_.Calc } | Select-Object -Unique)
    $s = $r2.Run($n.Engine, $r2.Due($n.Jobs, $false, $four))
    Assert-Equal "$($s.Jobs) $($s.Carried)" '4 4'
    Assert-Equal (Get-Copies (Join-Path $n.Filled 'Earlier/R01')).Count 5
    Assert-Equal (Get-Copies $n.Filled).Count 4
    $r1 = New-Runner $n.Work 'R01'
    $due = @($r1.Due($n.Jobs, $false, $null))
    Assert-Equal (@($due | Where-Object { $_.Calc -eq 'J2-M2A' } | ForEach-Object { $_.Due }) -join '|') 'its filled-in copy goes to FilledInCalcs'
    Assert-Equal @($r1.KeptBefore([CalcFlow.CalcJob[]]$due)).Count 0 'the folder of a model before is the tool''s own'
    $s = $r1.Run($n.Engine, [CalcFlow.CalcJob[]]$due)
    Assert-Equal "$($s.Jobs) $($s.Carried) $($s.Ok) $($s.Failed)" '5 4 1 0'
    Assert-Equal (Get-Copies $n.Filled).Count 5
    Assert-Equal (Get-Copies (Join-Path $n.Filled 'Earlier/R01')).Count 5 'what was set aside is as it was'
    Assert-Equal (Get-Copies (Join-Path $n.Filled 'Earlier/R02')).Count 4
    Assert-Equal $r1.Due($n.Jobs, $false, $null).Count 0
}

Test 'a copy of the model before that cannot be moved stops the run before anything is written over it; the next run takes the rest' {
    $n = New-Named 'p-stuck'
    # (a file where the folder Earlier would be made: no copy can go there)
    Set-Content -LiteralPath (Join-Path $n.Filled 'Earlier') -Value 'in the way'
    $text = [IO.File]::ReadAllText($n.State)
    $calls = $n.Engine.Calls
    $r = New-Runner $n.Work 'R02'
    $s = $r.Run($n.Engine, $r.Due($n.Jobs, $true, $null))
    Assert-Equal "$($s.Jobs) $($s.Carried) $($s.Stuck.Count) $($s.Aside.Count)" '0 0 5 0'
    Assert-Equal (@($s.Stuck | ForEach-Object { $_[0] } | Sort-Object) -join '|') ((Get-Copies $n.Filled) -join '|') 'each file by its name'
    Assert-True ($s.Stuck[0][1].Length -gt 0) 'and why'
    Assert-Equal $n.Engine.Calls $calls 'nothing was calculated'
    Assert-Equal ([IO.File]::ReadAllText($n.State)) $text 'the records are as they were'
    Remove-Item -LiteralPath (Join-Path $n.Filled 'Earlier')
    $s = $r.Run($n.Engine, $r.Due($n.Jobs, $false, $null))
    Assert-Equal "$($s.Jobs) $($s.Carried) $($s.Stuck.Count)" '5 5 0'
    Assert-Equal (Get-Copies (Join-Path $n.Filled 'Earlier/R01')).Count 5
}

Test 'copies kept the way before, in a folder of their model: they stay there, each step runs once more into FilledInCalcs, and no later model takes them' {
    $n = New-Named 'p-before'
    # the layout before 2026-12-09: FilledInCalcs\<rev>\<copy>, with the model's own STD Models
    $old = Join-Path $n.Filled 'R01'
    New-Item -ItemType Directory -Force -Path (Join-Path $old 'STD Models') | Out-Null
    $st = [CalcFlow.CalcStateStore]::Load($n.State)
    foreach ($x in @($st.ByKey.Values)) {
        $name = [IO.Path]::GetFileName(($x.Records -replace '\\', '/'))
        Move-Item -LiteralPath (Join-Path $n.Filled $name) -Destination (Join-Path $old $name)
        $x.Records = ('..', 'FilledInCalcs', 'R01', $name) -join [IO.Path]::DirectorySeparatorChar
    }
    $st.Save($n.State)
    Set-Content -LiteralPath (Join-Path $old 'STD Models/kept.std') -Value 'STAAD SPACE'
    $names = Get-Copies $old
    $r = New-Runner $n.Work 'R01'
    $due = @($r.Due($n.Jobs, $false, $null))
    Assert-Equal (@($due | ForEach-Object { $_.Due } | Select-Object -Unique) -join '|') 'its filled-in copy goes to FilledInCalcs'
    Assert-Equal (@($r.KeptBefore([CalcFlow.CalcJob[]]$due)) -join '|').Replace('/', '\') 'FilledInCalcs\R01' 'where they are, named from the project folder'
    $s = $r.Run($n.Engine, [CalcFlow.CalcJob[]]$due)
    Assert-Equal "$($s.Jobs) $($s.Ok) $($s.Carried) $($s.Aside.Count)" '5 5 0 0'
    Assert-Equal ((Get-Copies $n.Filled) -join '|') ($names -join '|') 'each copy is written again, in FilledInCalcs itself'
    Assert-Equal ((Get-Copies $old) -join '|') ($names -join '|') 'the folder from before is left as it was'
    Assert-True (Test-Path -LiteralPath (Join-Path $old 'STD Models/kept.std'))
    Assert-Equal $r.Due($n.Jobs, $false, $null).Count 0
    Assert-Equal @($r.KeptBefore([CalcFlow.CalcJob[]]$n.Jobs)).Count 0
    # a later model sets aside what is in FilledInCalcs, and leaves that folder alone
    $r2 = New-Runner $n.Work 'R02'
    $s = $r2.Run($n.Engine, $r2.Due($n.Jobs, $false, $null))
    Assert-Equal "$($s.Carried)" '5'
    Assert-Equal ((Get-Copies $old) -join '|') ($names -join '|')
    Assert-Equal (Get-Copies (Join-Path $n.Filled 'Earlier/R01')).Count 5
}

Test 'two checks: one record when the same case governs both, one each when different cases do' {
    $twoLib = Join-Path $dir 'two-checks'
    Copy-Item -LiteralPath (Join-Path $P.Library 'text') -Destination (Join-Path $twoLib 'text') -Recurse
    $o = Join-Path (Join-Path $twoLib 'text') 'outputs.csv'
    [IO.File]::AppendAllText($o, "WG-RECT,Rect. Fillet Weld Group,F48,,,Base metal DCR,dcr,Base metal,,N,,,,`r`n", (New-Object Text.UTF8Encoding($false)))
    $lib2 = [CalcFlow.Library]::Load($twoLib)
    $P2 = New-CfFixtureProject (Join-Path $dir 'proj2') $null
    $plan2 = New-CfFixturePlan $P2 $twoLib
    $jobs2 = @([CalcFlow.CalcJob]::FromPlan($plan2, $lib2, $P2.Templates) | Where-Object { $_.Calc -eq 'J1-M4A' })
    $script:Spec = Get-Spec $lib2
    # the base metal check: half the weld's value at step 2 (the step with the 0.375 weld: the same governing case);
    # at step 1 largest where the weld's is smallest (a different case)
    $e2 = New-Engine { param($b, $t, $d)
        if ($t.Template -ne 'WG-RECT') { return }
        $weld = [double]$d['Rect. Fillet Weld Group!F49']
        if ([double](Get-Cell $b 'Rect. Fillet Weld Group!B6').Value -eq 0.375) { $d['Rect. Fillet Weld Group!F48'] = $weld / 2 }
        else { $d['Rect. Fillet Weld Group!F48'] = 1 / (1 + $weld) }
    }
    $w2 = Join-Path (Join-Path $dir 'p2') 'work'
    $r = New-Runner $w2 'R01'
    [void]$r.Run($e2, [CalcFlow.CalcJob[]]$jobs2)
    $script:Spec = Get-Spec $lib
    foreach ($step in 1, 2) {
        $k = @(Read-Checks $w2 'J1-M4A' $step | Where-Object { $_['Connection'] -eq '' })
        Assert-Equal (@($k | ForEach-Object { $_['Check'] }) -join ',') 'Weld,Base metal'
        $files = @($k | ForEach-Object { [IO.Path]::GetFileName($_['Record'].Replace('\', '/')) } | Sort-Object -Unique)
        foreach ($c in $k) { Assert-True (Test-Path -LiteralPath (Join-Path $w2 $c['Record'])) $c['Record'] }
        if ($step -eq 2) {
            Assert-Equal $k[0]['Row'] $k[1]['Row'] 'step 2: one case governs both'
            # one copy: the template, the mark, the beam end, the step; no check in its name
            Assert-Equal $files.Count 1
            Assert-Match $files[0] '^WG-RECT_.+_J1-M4A_s2\.xlsx$'
        }
        else {
            Assert-True ($k[0]['Row'] -ne $k[1]['Row']) 'step 1: different cases govern'
            # two copies of one calc: each says the load case that governs in it
            Assert-Equal $files.Count 2
            foreach ($f in $files) { Assert-Match $f '^WG-RECT_.+_J1-M4A_LC.+\.xlsx$' }
        }
    }
}

Test 'a result that is #NAME? says the calculating program lacks a function of the template' {
    $noFn = New-Engine { param($b, $t, $d) if ($t.Template -eq 'WG-I') { $d['I Fillet Weld Group!F58'] = [CalcFlow.CellError]::new('#NAME?') } }
    $wn = Join-Path (Join-Path $dir 'p-name') 'work'
    $s = (New-Runner $wn 'R01').Run($noFn, $jobs)
    $st = [CalcFlow.CalcStateStore]::Load((Join-Path $wn 'data/calc-state.csv'))
    Assert-Equal $st.Get('J2-M2A', 1).Result 'INVALID'
    Assert-Match $st.Get('J2-M2A', 1).Message 'Governing DCR is #NAME\? \(#NAME\?: the program that calculated this copy lacks a function the template uses'
}

Test 'invalid cases: a solver check off its Expect, a DCR that is an error value; the step keeps its first invalid case' {
    $bad = New-Engine { param($b, $t, $d)
        if ($t.Template -eq 'BP') { $d['Rigid!Converged'] = $false }
        if ($t.Template -eq 'WG-I') { $d['I Fillet Weld Group!F58'] = [CalcFlow.CellError]::new('#DIV/0!') }
    }
    $w3 = Join-Path (Join-Path $dir 'p3') 'work'
    $r = New-Runner $w3 'R01'
    $s = $r.Run($bad, $jobs)
    Assert-Equal "$($s.Ok) $($s.Invalid) $($s.Failed)" '2 3 0' (($bad.Errors + $s.Messages) -join '; ')
    $st = [CalcFlow.CalcStateStore]::Load((Join-Path $w3 'data/calc-state.csv'))
    Assert-Match $st.Get('G-BP', 1).Message 'Converged is FALSE, not TRUE'
    Assert-Match $st.Get('J2-M2A', 1).Message 'Governing DCR is #DIV/0!'
    Assert-Equal $st.Get('G-BP', 1).Result 'INVALID'
    Assert-Match $st.Get('G-BP', 1).Records '^\.\.[\\/]FilledInCalcs[\\/]BP_.*_invalid\.xlsx$'
    $json = [IO.File]::ReadAllText((Join-Path $w3 'records/R01/G-BP/s1_invalid.calcflow.json')) | ConvertFrom-Json
    Assert-Match $json.invalid 'Converged'
    $rows = @([CalcFlow.Csv]::ReadTable((Join-Path $w3 'data/results/J2-M2A__s1.csv')))
    Assert-Equal (@($rows | ForEach-Object { $_['Valid'] }) -join '') ('N' * $rows.Count)
}

Test 'a case the engine cannot calculate fails its step; the next run takes the failed step again, and only it' {
    $flaky = New-Engine { param($b, $t, $d) if ($t.Template -eq 'BP' -and $script:FailNow) { throw 'engine fell over' } }
    $script:FailNow = $true
    $w4 = Join-Path (Join-Path $dir 'p4') 'work'
    $r = New-Runner $w4 'R01'
    $s = $r.Run($flaky, $jobs)
    Assert-Equal "$($s.Ok) $($s.Failed)" '4 1' ($s.Messages -join '; ')
    Assert-Match ($flaky.Errors -join ' ') 'engine fell over'
    $st = [CalcFlow.CalcStateStore]::Load((Join-Path $w4 'data/calc-state.csv'))
    Assert-Equal $st.Get('G-BP', 1).Result 'FAILED'
    Assert-Match $st.Get('G-BP', 1).Message 'not calculated: the engine did not calculate it'
    Assert-Equal $st.Get('G-BP', 1).Records '' 'no record of a failed step'
    $script:FailNow = $false
    $d = $r.Due($jobs, $false, $null)
    Assert-Equal (@($d | ForEach-Object { "$($_.Key): $($_.Due)" }) -join '; ') 'G-BP|1: failed last time'
    $s = $r.Run($flaky, $d)
    Assert-Equal "$($s.Ok) $($s.Failed)" '1 0'
}

Test 'a case table takes MaxCases rows per evaluation, each row of per-case cells one row further down' {
    $tl = Join-Path $dir 'table-lib'
    Copy-Item -LiteralPath (Join-Path $P.Library 'text') -Destination (Join-Path $tl 'text') -Recurse
    $t = Join-Path (Join-Path $tl 'text') 'templates.csv'
    $text = [IO.File]::ReadAllText($t)
    $text = $text -replace '(WG-RECT,Weld Group Design Tool\.xlsx,[0-9a-f]+,)single_case,', '${1}case_table,2'
    [IO.File]::WriteAllText($t, $text, (New-Object Text.UTF8Encoding($true)))
    $libT = [CalcFlow.Library]::Load($tl)
    $P3 = New-CfFixtureProject (Join-Path $dir 'proj3') $null
    $plan3 = New-CfFixturePlan $P3 $tl
    $j = @([CalcFlow.CalcJob]::FromPlan($plan3, $libT, $P3.Templates) | Where-Object { $_.Key -eq 'J1-M4A|2' })[0]
    $rows = @($plan3.Demands | Where-Object { $_['Calc'] -eq 'J1-M4A' -and $_['Step'] -eq '2' }).Count
    Assert-Equal $j.Units.Count ([Math]::Ceiling($rows / 2))
    Assert-Equal (@($j.Units[0].Rows | ForEach-Object { $_.Row }) -join ',') '1,2'
    $fx = @($j.Units[0].Writes | Where-Object { $_.Address -match '^B1[45]$|^B1[56]$' -and $_.Sheet -eq 'Rect. Fillet Weld Group' } | ForEach-Object { $_.Address })
    Assert-Equal ($fx -join ' ') 'B14 B15 B15 B16' 'Fx and Mx of row 1, then of row 2 one row down'
}

Test 'CalcFlow.ps1 run refuses a plan whose register changed since it was made' {
    $P5 = New-CfFixtureProject (Join-Path $dir 'proj5') $null
    [void](New-CfFixturePlan $P5)
    [IO.File]::AppendAllText($P5.Register, ' ')
    $o = Invoke-CfCli run -Plan $P5.Plan -Engine libreoffice
    Assert-Equal $LASTEXITCODE 2 ($o -join "`n")
    Assert-True (@($o | Where-Object { $_ -like '*the register*changed since the plan was made*' }).Count -eq 1) ($o -join "`n")
    Remove-Item -LiteralPath (Join-Path $P5.Plan 'plan-manifest.txt')
    $o = Invoke-CfCli run -Plan $P5.Plan
    Assert-Equal $LASTEXITCODE 2
    Assert-True (@($o | Where-Object { $_ -like '*no plan-manifest.txt*' }).Count -eq 1) ($o -join "`n")
}

Test "a copy with its cells written adds no schema error to its template's own (Open XML SDK); records are such copies" {
    foreach ($j in @($jobs | Where-Object { $_.Key -in 'G-BP|1', 'J1-M4A|1' })) {
        $copy = Join-Path $dir ("patched-" + $j.Template + ".xlsx")
        [CalcFlow.XlsxPatch]::Write($j.TemplatePath, $copy, $j.Units[0].Writes)
        $mine = Invoke-CfOoxmlCheck @($copy)
        if ($null -eq $mine) { Write-Host '        (no dotnet SDK here: skipped)' -ForegroundColor DarkGray; return }
        $theirs = Invoke-CfOoxmlCheck @($j.TemplatePath)
        $strip = { param($lines, $file) @($lines | ForEach-Object { $_.Substring($_.IndexOf(': ') + 2) }) }
        Assert-Equal ((& $strip $mine $copy) -join "`n") ((& $strip $theirs $j.TemplatePath) -join "`n") $j.Template
    }
}

Test 'a filled-in copy whose path Windows would not take is not written: the run says so, by the path, and keeps the results' {
    $wd = Join-Path (Join-Path (Join-Path (Join-Path $dir ('a' * 90)) ('b' * 90)) ('c' * 60)) 'work'
    $r = New-Runner $wd 'R01'
    $one = @([CalcFlow.CalcJob]::FromPlan($plan, $lib, $P.Templates) | Where-Object { $_.Key -eq 'J2-M2A|1' })
    $script:Spec = Get-Spec $lib
    $s = $r.Run((New-Engine $null), [CalcFlow.CalcJob[]]$one)
    Assert-Equal "$($s.Ok) $($s.Failed)" '1 0'
    $x = [CalcFlow.CalcStateStore]::Load((Join-Path $wd 'data/calc-state.csv')).Get('J2-M2A', 1)
    Assert-Equal "$($x.Result)|$($x.Records)" 'OK|'
    Assert-Match $x.Message "^the filled-in copy was not saved: its path has \d+ characters, more than Windows takes \(259\): .*FilledInCalcs.*\. Shorten the template's Short name, the connection's name or the path of the project folder"
    Assert-True (Test-Path -LiteralPath (Join-Path $wd 'data/results/J2-M2A__s1.csv')) 'the results are kept'
    Assert-Equal $r.Due([CalcFlow.CalcJob]::FromPlan($plan, $lib, $P.Templates), $false, [string[]]@('J2-M2A')).Count 0 'and the step is not run again and again'
}

Test 'a calc whose record was kept the earlier way, inside the work folder, runs once more: its filled-in copy then sits in FilledInCalcs' {
    $path = Join-Path $work 'data/calc-state.csv'
    $st = [CalcFlow.CalcStateStore]::Load($path)
    $x = $st.Get('J2-M2A', 1)
    $old = "records/$($x.Rev)/J2-M2A/1-WG-I-Governing DCR.xlsx"
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent (Join-Path $work $old)) | Out-Null
    Copy-Item -LiteralPath (Join-Path $work $x.Records) -Destination (Join-Path $work $old)
    $x.Records = $old
    $st.Save($path)
    $r = New-Runner $work $x.Rev
    $all = [CalcFlow.CalcJob]::FromPlan($plan, $lib, $P.Templates)
    $due = @($r.Due($all, $false, $null))
    Assert-Equal (@($due | ForEach-Object { "$($_.Key): $($_.Due)" }) -join ' | ') 'J2-M2A|1: its filled-in copy goes to FilledInCalcs'
    $script:Spec = Get-Spec $lib
    [void]$r.Run((New-Engine $null), [CalcFlow.CalcJob[]]$due)
    $y = [CalcFlow.CalcStateStore]::Load($path).Get('J2-M2A', 1)
    Assert-Match $y.Records '^\.\.[\\/]FilledInCalcs[\\/]'
    Assert-True (Test-Path -LiteralPath (Join-Path $work $old)) 'the file kept the earlier way is left where it is'
    Assert-Equal $r.Due([CalcFlow.CalcJob]::FromPlan($plan, $lib, $P.Templates), $false, $null).Count 0
}

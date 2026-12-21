<#
.SYNOPSIS
  Compare two CSVs of the same extraction row by row: a reference (e.g. a hand-written query's output) and a
  candidate (e.g. Export-Recipe's output). Prints counts only, plus up to -Samples ids per difference for
  looking up on the box (screen only; do not relay ids).

.DESCRIPTION
  Rows are matched on -Key (case-insensitive id text, GUID braces stripped). For every column present in
  both files: cells differ when one is empty and the other not, when both parse as numbers and differ by
  more than -Tol (absolute) and -RelTol (relative), or otherwise when the text differs (case-sensitive,
  trimmed). Columns present in only one file are listed by name. Exit code 0 = identical within
  tolerance, 1 = differences.

.EXAMPLE
  .\Compare-Csv.ps1 -Reference C:\Temp\steel_ref.csv -Candidate C:\Temp\steel.csv -Key MemberOid
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string] $Reference,
    [Parameter(Mandatory = $true)][string] $Candidate,
    [string] $Key = 'Oid',
    [double] $Tol = 1e-9,
    [double] $RelTol = 1e-12,
    [int]    $Samples = 3
)
$ErrorActionPreference = 'Stop'
$inv = [Globalization.CultureInfo]::InvariantCulture
$numStyle = [Globalization.NumberStyles]::Float

function Read-Keyed([string]$path, [string]$label) {
    $rows = @(Import-Csv $path)
    if ($rows.Count -eq 0) { throw "$label has no rows: $path" }
    $cols = @($rows[0].PSObject.Properties.Name)
    $k = $cols | Where-Object { $_ -eq $Key } | Select-Object -First 1
    if (-not $k) { throw "$label has no column '$Key' (columns: $($cols -join ', '))" }
    $map = @{}; $dups = 0
    foreach ($r in $rows) {
        $id = ([string]$r.$k).Trim().Trim('{', '}').ToLowerInvariant()
        if ($map.ContainsKey($id)) { $dups++ } else { $map[$id] = $r }
    }
    return @{ Rows = $rows.Count; Map = $map; Dups = $dups; Cols = $cols }
}
function Test-Same([string]$a, [string]$b) {
    $a = $a.Trim(); $b = $b.Trim()
    if ($a -eq '' -or $b -eq '') { return ($a -eq $b) }
    $x = 0.0; $y = 0.0
    if ([double]::TryParse($a, $numStyle, $inv, [ref]$x) -and [double]::TryParse($b, $numStyle, $inv, [ref]$y)) {
        $d = [Math]::Abs($x - $y)
        return ($d -le $Tol -or $d -le $RelTol * [Math]::Max([Math]::Abs($x), [Math]::Abs($y)))
    }
    return ($a -ceq $b)
}

$A = Read-Keyed $Reference 'reference'; $B = Read-Keyed $Candidate 'candidate'
$diff = 0
Write-Host ("rows:      reference {0}, candidate {1}" -f $A.Rows, $B.Rows)
Write-Host ("distinct {0}: reference {1}, candidate {2}" -f $Key, $A.Map.Count, $B.Map.Count)
if ($A.Dups -or $B.Dups) { $diff++; Write-Host ("REPEATED {0}: reference {1}, candidate {2} (fan-out)" -f $Key, $A.Dups, $B.Dups) }

$onlyA = @($A.Map.Keys | Where-Object { -not $B.Map.ContainsKey($_) })
$onlyB = @($B.Map.Keys | Where-Object { -not $A.Map.ContainsKey($_) })
if ($onlyA.Count -or $onlyB.Count) { $diff++ }
Write-Host ("only in reference: {0}{1}" -f $onlyA.Count, $(if ($onlyA.Count) { "   e.g. " + (($onlyA | Select-Object -First $Samples) -join ', ') }))
Write-Host ("only in candidate: {0}{1}" -f $onlyB.Count, $(if ($onlyB.Count) { "   e.g. " + (($onlyB | Select-Object -First $Samples) -join ', ') }))

$colsA = @($A.Cols | Where-Object { $_ -ne $Key }); $colsB = @($B.Cols | Where-Object { $_ -ne $Key })
$both = @($colsA | Where-Object { $colsB -contains $_ })
$missA = @($colsB | Where-Object { $colsA -notcontains $_ }); $missB = @($colsA | Where-Object { $colsB -notcontains $_ })
if ($missB.Count) { $diff++; Write-Host ("columns only in reference: " + ($missB -join ', ')) }
if ($missA.Count) { $diff++; Write-Host ("columns only in candidate: " + ($missA -join ', ')) }

$common = @($A.Map.Keys | Where-Object { $B.Map.ContainsKey($_) })
Write-Host ("compared:  {0} rows x {1} columns (tol {2} abs / {3} rel)" -f $common.Count, $both.Count, $Tol, $RelTol)
foreach ($c in $both) {
    $bad = New-Object System.Collections.Generic.List[string]; $emptyA = 0; $emptyB = 0
    foreach ($id in $common) {
        $va = [string]$A.Map[$id].$c; $vb = [string]$B.Map[$id].$c
        if (-not (Test-Same $va $vb)) {
            $bad.Add($id)
            if ($va.Trim() -eq '') { $emptyA++ } elseif ($vb.Trim() -eq '') { $emptyB++ }
        }
    }
    if ($bad.Count) {
        $diff++
        Write-Host ("  {0,-14} {1} differ (empty only in reference {2}, only in candidate {3})   e.g. {4}" -f $c, $bad.Count, $emptyA, $emptyB, (($bad | Select-Object -First $Samples) -join ', '))
    } else { Write-Host ("  {0,-14} same" -f $c) }
}
if ($diff -eq 0) { Write-Host "IDENTICAL within tolerance" } else { Write-Host "DIFFERENT: $diff check(s) failed" }
exit $(if ($diff -eq 0) { 0 } else { 1 })

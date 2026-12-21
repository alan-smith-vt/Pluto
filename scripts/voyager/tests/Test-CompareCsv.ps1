# Test-CompareCsv.ps1 - Compare-Csv.ps1 on small made-up CSVs.
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\voyager\tests\Test-CompareCsv.ps1
$ErrorActionPreference = 'Stop'
$cmp = Join-Path (Split-Path $PSScriptRoot) "Compare-Csv.ps1"
$tmp = Join-Path $env:TEMP ("pluto-compare-test-" + [Guid]::NewGuid().ToString("N").Substring(0, 8))
$null = New-Item -ItemType Directory $tmp
$pass = 0; $fail = 0
function Check([string]$what, [bool]$ok) { if ($ok) { $script:pass++; Write-Host "ok   $what" } else { $script:fail++; Write-Host "FAIL $what" } }
function Run([string]$a, [string]$b, [string[]]$more = @()) {
    $fa = Join-Path $tmp "a.csv"; $fb = Join-Path $tmp "b.csv"
    Set-Content $fa $a; Set-Content $fb $b
    $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $cmp -Reference $fa -Candidate $fb -Key Oid @more 2>&1 | Out-String
    return @{ Out = $out; Code = $LASTEXITCODE }
}
$g1 = "AAAAAAAA-0000-0000-0000-000000000001"; $g2 = "aaaaaaaa-0000-0000-0000-000000000002"; $g3 = "aaaaaaaa-0000-0000-0000-000000000003"

# reference as Export-Csv writes it (culture digits, quoted, braces), candidate as Export-Recipe writes it (R digits)
$ref = "`"Oid`",`"X0`",`"Name`",`"Tag`"`r`n`"{$g1}`",`"0.1`",`"K12`",`"R1`"`r`n`"$g2`",`"3.14159265358979`",`"K8`",`"`""
$cand = "`"Oid`",`"Name`",`"X0`",`"Tag`"`r`n`"$($g1.ToLower())`",`"K12`",0.1,`"R1`"`r`n`"$g2`",`"K8`",3.1415926535897931,"
$r = Run $ref $cand
Check "same data, other column order / digits / braces / case -> identical, exit 0" ($r.Code -eq 0 -and $r.Out -match "IDENTICAL")

$r = Run $ref ($cand -replace '0\.1,', '0.2,')
Check "numeric difference found, exit 1" ($r.Code -eq 1 -and $r.Out -match "X0\s+1 differ")
$r = Run $ref ($cand -replace '"R1"', '')
Check "empty only in candidate counted" ($r.Out -match "Tag\s+1 differ \(empty only in reference 0, only in candidate 1\)")
$r = Run $ref ($cand -replace '"K8"', '"k8"')
Check "text compare is case-sensitive" ($r.Out -match "Name\s+1 differ")
$r = Run $ref ($cand + "`r`n`"$g3`",`"K1`",1,`"`"")
Check "extra row reported" ($r.Out -match "only in candidate: 1" -and $r.Code -eq 1)
$r = Run $ref ($cand + "`r`n`"$g2`",`"K8`",3.1415926535897931,`"`"")
Check "repeated id reported (fan-out)" ($r.Out -match "REPEATED Oid: reference 0, candidate 1")
$r = Run $ref ($cand -replace ',"Tag"', ',"Tag2"')
Check "column only in one file named" ($r.Out -match "columns only in reference: Tag" -and $r.Out -match "columns only in candidate: Tag2")
$r = Run $ref ($cand -replace '0\.1,', '0.1000000001,')
Check "within -Tol 1e-9 -> identical" ($r.Code -eq 0)
$r = Run $ref ($cand -replace '0\.1,', '0.1000000001,') @('-Tol', '0', '-RelTol', '0')
Check "tolerance 0 catches it" ($r.Code -eq 1)

Remove-Item -Recurse -Force $tmp
Write-Host "pass $pass, fail $fail"
if ($fail -gt 0) { exit 1 }

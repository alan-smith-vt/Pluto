<#
.SYNOPSIS
  Run a SQL recipe (recipes\<name>.json, production box only) and write its rows to a CSV.

.DESCRIPTION
  The recipe names the start class, the relation hops, and the columns to read (RecipeSql.cs; format in
  vault/arms/sql-recipes.md). Relation GUIDs come from relations.json and interface ids from iids.json,
  both next to this script and gitignored, like the recipes. The query is read-only.
  Report counts and shapes only; never paste values off the box.

  Needs Import-SqlExplorer.ps1 dot-sourced first.

.EXAMPLE
  .\Export-Recipe.ps1 -Recipe steel -ShowSql -Top 20      # the SQL on screen, 20 rows to C:\Temp\steel_top.csv
  .\Export-Recipe.ps1 -Recipe steel -Count                # rows, distinct ids, non-null count per column; no CSV
  .\Export-Recipe.ps1 -Recipe steel                       # all rows -> C:\Temp\steel.csv
  .\Export-Recipe.ps1 -Recipe steel -Trace                # count after each step; the first step that loses every row is marked
  .\Export-Recipe.ps1 -Recipe steel -Trace -ShowSql       # the same, with each step's SQL
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string] $Recipe,
    [int]    $Top = 0,
    [switch] $Count,
    [switch] $Trace,
    [switch] $ShowSql,
    [string] $Out
)
$ErrorActionPreference = 'Stop'
if (-not ("Voyager.RecipeSql" -as [type])) { throw "Dot-source Import-SqlExplorer.ps1 first (RecipeSql.cs must sit beside it)." }

function Read-AliasMap([string]$Path) {
    $d = New-Object 'System.Collections.Generic.Dictionary[string,string]'
    if (Test-Path $Path) {
        $j = Get-Content $Path -Raw | ConvertFrom-Json
        foreach ($p in $j.PSObject.Properties) { if ($p.Name -notlike '_*') { $d[$p.Name] = [string]$p.Value } }
    }
    return , $d
}
$path = $(if (Test-Path $Recipe) { $Recipe } else { Join-Path $PSScriptRoot ("recipes\" + $Recipe + ".json") })
if (-not (Test-Path $path)) { throw "No recipe $path (recipes live on the production box only; see recipes\*.example.json)." }
$name = [IO.Path]::GetFileNameWithoutExtension($path)
$rel = Read-AliasMap (Join-Path $PSScriptRoot "relations.json")
$iid = Read-AliasMap (Join-Path $PSScriptRoot "iids.json")

$q = [Voyager.RecipeSql]::Build((Get-Content $path -Raw), $rel, $iid, [Voyager.Atlas]::Plant, $Top)
if ($ShowSql -and -not $Trace) { Write-Host ($(if ($Count) { $q.CountSql } else { $q.Sql })) }

$t0 = Get-Date
if ($Trace) {
    # rows / ids after each cumulative step; reached = rows where that step's node (or the filtered value) is present.
    # LEFT JOINs never drop rows, so a node that finds nothing shows as reached 0 while rows stay put.
    Write-Host ("{0,-4} {1,10} {2,10} {3,10}  {4}" -f "step", "rows", "ids", "reached", "what")
    $flagged = $false
    for ($i = 0; $i -lt $q.TraceSql.Count; $i++) {
        if ($ShowSql) { Write-Host $q.TraceSql[$i] }
        $r = @(Invoke-Sql $q.TraceSql[$i])[0]
        $mark = ""
        if (-not $flagged -and ([long]$r["rows"] -eq 0 -or [long]$r["reached"] -eq 0)) { $mark = "   <-- first step with nothing"; $flagged = $true }
        Write-Host ("{0,-4} {1,10} {2,10} {3,10}  {4}{5}" -f $i, $r["rows"], $r["ids"], $r["reached"], $q.TraceLabels[$i], $mark)
    }
} elseif ($Count) {
    Invoke-Sql $q.CountSql | Format-List
} else {
    if (-not $Out) { $Out = $(if ($Top -gt 0) { "C:\Temp\${name}_top.csv" } else { "C:\Temp\$name.csv" }) }
    $rows = @(Invoke-Sql $q.Sql)
    if ($q.KeepColumn) {
        # the recipe's filters come back as a 0/1 column (RecipeSql.cs says why they are not in the WHERE)
        $read = $rows.Count
        $rows = @(foreach ($r in $rows) { if ([int]$r[$q.KeepColumn] -eq 1) { $r } })
        Write-Host ("{0} rows read, {1} pass the filters" -f $read, $rows.Count)
        if ($Top -gt 0 -and $rows.Count -gt $Top) { $rows = @($rows[0..($Top - 1)]) }
    }
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $w = New-Object IO.StreamWriter($Out, $false, (New-Object Text.UTF8Encoding($false)))
    try {
        $w.WriteLine((($q.Columns | ForEach-Object { '"' + $_ + '"' }) -join ','))
        foreach ($r in $rows) {
            $cells = foreach ($c in $q.Columns) {
                $v = $r[$c]
                if ($v -is [DBNull] -or $null -eq $v) { '' }
                elseif ($v -is [double] -or $v -is [single] -or $v -is [decimal]) { ([double]$v).ToString('R', $inv) }
                else { '"' + ([Convert]::ToString($v, $inv)).Replace('"', '""') + '"' }
            }
            $w.WriteLine(($cells -join ','))
        }
    } finally { $w.Close() }
    $ids = @($rows | ForEach-Object { $_[$q.IdColumn] } | Sort-Object -Unique).Count
    Write-Host ("{0} rows, {1} distinct {2} -> {3}" -f $rows.Count, $ids, $q.IdColumn, $Out)
    if ($ids -ne $rows.Count) { Write-Warning "repeated $($q.IdColumn): a hop or lookup fans out; run -Count and check the joins" }
}
Write-Host ("[done] {0:0.0}s" -f ((Get-Date) - $t0).TotalSeconds)

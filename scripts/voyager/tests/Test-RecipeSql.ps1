# Test-RecipeSql.ps1 - RecipeSql.cs / Export-Recipe.ps1 on a synthetic two-database plant in SQL Server LocalDB.
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\voyager\tests\Test-RecipeSql.ps1
# Everything is made up: class numbers, GUIDs, table names. Builds TPLANT_MDB / TPLANT_CDB (dropped first), copies the
# crate into a temp folder with its own config / relations / iids / classids / recipe, and checks:
#   1. guards: identifiers, GUIDs, aliases and roles are validated before any SQL runs
#   2. the recipe's rows equal a hand-written query of the same chain (the reference), row for row
#   3. filters: required hop, live flag, LIKE, class-filtered hop does not fan out; -Count and the CSV writer
# Without LocalDB only part 1 runs.
param([string]$Server = "(localdb)\MSSQLLocalDB")
$ErrorActionPreference = 'Stop'
$crate = Split-Path $PSScriptRoot
$tmp = Join-Path $env:TEMP ("pluto-recipe-test-" + [Guid]::NewGuid().ToString("N").Substring(0, 8))
$null = New-Item -ItemType Directory $tmp, (Join-Path $tmp "recipes")
foreach ($f in "SqlExplorer.cs", "Atlas.cs", "RecipeSql.cs", "Import-SqlExplorer.ps1", "Export-Recipe.ps1") { Copy-Item (Join-Path $crate $f) $tmp }
$pass = 0; $fail = 0
function Check([string]$what, [bool]$ok) { if ($ok) { $script:pass++; Write-Host "ok   $what" } else { $script:fail++; Write-Host "FAIL $what" } }
function Throws([string]$what, [scriptblock]$body, [string]$like) {
    try { & $body; Check "$what (no error)" $false } catch { Check "$what -> $($_.Exception.InnerException.Message)$(if (-not $_.Exception.InnerException) { $_.Exception.Message })" ($_.Exception.ToString() -like "*$like*") }
}

# made-up ids
$G = @{ A = "11111111-0000-0000-0000-000000000001"; B = "11111111-0000-0000-0000-000000000002"
        C = "11111111-0000-0000-0000-000000000003"; D = "11111111-0000-0000-0000-000000000004"
        IA = "22222222-0000-0000-0000-000000000001"; IB = "22222222-0000-0000-0000-000000000002" }
$C = @{ start = 501; k1 = 502; k2 = 503; k3 = 504; k4 = 505; k5 = 506; other = 521 }

@{ server = $Server; database = "master"; plant = "TPLANT"; connectTimeoutSeconds = 30 } | ConvertTo-Json | Set-Content (Join-Path $tmp "config.json")
@{ G_A = $G.A; G_B = $G.B; G_C = $G.C; G_D = $G.D } | ConvertTo-Json | Set-Content (Join-Path $tmp "relations.json")
@{ IID_A = $G.IA; IID_B = $G.IB } | ConvertTo-Json | Set-Content (Join-Path $tmp "iids.json")
@{ classes = @{}; roles = @{ start = $C.start } } | ConvertTo-Json | Set-Content (Join-Path $tmp "classids.json")

$recipe = @"
{
  "anchor": { "class": "role:start", "liveMask": 1024, "idColumn": "Oid" },
  "nodes": [
    { "name": "n1",  "from": "anchor", "rel": "G_A", "dir": "in" },
    { "name": "n2",  "from": "n1",     "rel": "G_B", "dir": "out" },
    { "name": "n3", "from": "n1",     "rel": "G_C",  "dir": "out" },
    { "name": "n4", "from": "n3",  "dir": "in", "otherClass": $($C.k4) },
    { "name": "n5",   "kind": "byName", "from": "n4", "db": "CDB", "table": "NameTable", "nameColumn": "ObjName", "oidColumn": "ObjOid" },
    { "name": "n6",   "from": "anchor", "rel": "G_D", "dir": "out", "required": true }
  ],
  "columns": [
    { "name": "X0", "node": "n2", "table": "TableA", "column": "sx" }, { "name": "Y0", "node": "n2", "table": "TableA", "column": "sy" },
    { "name": "Z0", "node": "n2", "table": "TableA", "column": "sz" }, { "name": "X1", "node": "n2", "table": "TableA", "column": "ex" },
    { "name": "Y1", "node": "n2", "table": "TableA", "column": "ey" }, { "name": "Z1", "node": "n2", "table": "TableA", "column": "ez" },
    { "name": "Label", "node": "n4", "field": "relationName" },
    { "name": "V1",  "node": "n5", "db": "CDB", "eav": "double", "iid": "IID_A", "dispid": 1 },
    { "name": "V3", "node": "n5", "db": "CDB", "eav": "double", "iid": "IID_A", "dispid": 3 },
    { "name": "Tag", "node": "anchor", "eav": "bstr", "iid": "IID_B", "dispid": 3 },
    { "name": "Code", "node": "n1", "table": "TableB", "column": "c1" }
  ],
  "where": [ { "column": "Label", "like": "K[0-9]%" } ]
}
"@
Set-Content (Join-Path $tmp "recipes\items.json") $recipe

. (Join-Path $tmp "Import-SqlExplorer.ps1") | Out-Null
$rel = New-Object 'System.Collections.Generic.Dictionary[string,string]'; foreach ($k in "G_A", "G_B", "G_C", "G_D") { $rel[$k] = $G[$k.Substring(2)] }
$iid = New-Object 'System.Collections.Generic.Dictionary[string,string]'; $iid["IID_A"] = $G.IA; $iid["IID_B"] = $G.IB
$B = { param($json) [Voyager.RecipeSql]::Build($json, $rel, $iid, "TPLANT", 0) }

# ---- 1. guards (no database) -------------------------------------------------------------------------------
$q = & $B $recipe
Check "builds; 12 columns, id first" ($q.Columns.Count -eq 12 -and $q.Columns[0] -eq "Oid")
Check "class from role" ($q.Sql -match "a\.classid = 501")
Check "class filter inside the hop" ($q.Sql -match "JOIN TPLANT_MDB\.dbo\.CoreBaseClass c ON c\.oid = r\.oid AND c\.classid = 505\)")
Check "required hop is an inner JOIN" ($q.Sql -match "(?m)^JOIN \(SELECT")
Check "one TableA join for six columns" (([regex]::Matches($q.Sql, "TableA")).Count -eq 1)
Throws "injection in a table name" { & $B ($recipe.Replace('"TableB"', '"TableB; DROP TABLE x"')) } "not a plain identifier"
Throws "unknown relation alias" { & $B ($recipe.Replace('"G_D"', '"G_X"')) } "not in relations.json"
Throws "missing role" { & $B ($recipe.Replace('role:start', 'role:nope')) } "no role 'nope'"
Throws "hop before its source" { & $B ($recipe.Replace('"from": "n1",     "rel": "G_B"', '"from": "later", "rel": "G_B"')) } "is not defined above it"
Throws "bad db" { & $B ($recipe.Replace('"db": "CDB", "table"', '"db": "XDB", "table"')) } "db must be"
$rel["G_BAD"] = "not-a-guid"; Throws "malformed GUID" { & $B ($recipe.Replace('"G_D"', '"G_BAD"')) } "not a GUID"
Check "quote in LIKE escaped" ((& $B ($recipe.Replace('K[0-9]%', "K'1"))).Sql -match "LIKE 'K''1'")

Check "filter is a 0/1 column, not in the WHERE" ($q.KeepColumn -and $q.Sql -match "CASE WHEN .* LIKE 'K\[0-9\]%'\) THEN 1 ELSE 0 END AS $($q.KeepColumn)" -and ($q.Sql -split "(?m)^WHERE ")[1] -notmatch "LIKE")
Check "no filter: no keep column, TOP stays in the SQL" $(
    $nf = [Voyager.RecipeSql]::Build(($recipe -replace ',\s*"where": \[.*\]', ''), $rel, $iid, "TPLANT", 5); -not $nf.KeepColumn -and $nf.Sql -like "SELECT TOP 5 *")
Throws "misspelled anchor key" { & $B ($recipe.Replace('"liveMask"', '"livemask"')) } "anchor: unknown key 'livemask' (did you mean 'liveMask'?)"
Throws "misspelled node key" { & $B ($recipe.Replace('"otherClass"', '"otherClas"')) } "node 'n4': unknown key 'otherClas' (did you mean 'otherClass'?)"
Throws "misspelled top-level key" { & $B ($recipe.Replace('"where"', '"wheres"')) } "recipe: unknown key 'wheres' (did you mean 'where'?)"
Throws "misspelled filter key" { & $B ($recipe.Replace('"like"', '"Like"')) } "where: unknown key 'Like' (did you mean 'like'?)"
Throws "like that is not text" { & $B ($recipe.Replace('"K[0-9]%"', '5')) } "like must be a pattern"
Throws "empty like list" { & $B ($recipe.Replace('"K[0-9]%"', '[]')) } "like must be a pattern"
Throws "column key of another kind" { & $B ($recipe.Replace('"table": "TableB"', '"table": "TableB", "dispid": 1')) } "column 'Code': key 'dispid' does not go with"
Throws "column without a node" { & $B ($recipe.Replace('"name": "Code", "node": "n1"', '"name": "Code"')) } "column 'Code': node missing"
Throws "misspelled node key on a column" { & $B ($recipe.Replace('"name": "Code", "node"', '"name": "Code", "Node"')) } "column 'Code': unknown key 'Node' (did you mean 'node'?)"
Check "_comment keys are allowed" ([bool](& $B ($recipe.Replace('{ "class"', '{ "_comment": "x", "class"'))).Sql)
Check "the example recipe builds" $(
    $er = New-Object 'System.Collections.Generic.Dictionary[string,string]'; foreach ($k in "A", "B", "C", "D") { $er["G_EXAMPLE_$k"] = $G[$k] }
    $ei = New-Object 'System.Collections.Generic.Dictionary[string,string]'; $ei["IID_EXAMPLE_A"] = $G.IA; $ei["IID_EXAMPLE_B"] = $G.IB
    [bool][Voyager.RecipeSql]::Build((Get-Content (Join-Path $crate "recipes\example.example.json") -Raw), $er, $ei, "TPLANT", 0).Sql)

# ---- 2/3. synthetic plant --------------------------------------------------------------------------------
$db = $true
try { & "C:\Program Files\Microsoft SQL Server\150\Tools\Binn\SqlLocalDB.exe" start MSSQLLocalDB | Out-Null; [Voyager.SqlExplorer]::Scalar("SELECT 1") | Out-Null }
catch { $db = $false; Write-Host "skip: no LocalDB ($($_.Exception.Message))" }
if ($db) {
    function Exec([string]$sql) { $c = New-Object System.Data.SqlClient.SqlConnection([Voyager.SqlExplorer]::ConnectionString); $c.Open(); try { $k = $c.CreateCommand(); $k.CommandText = $sql; $null = $k.ExecuteNonQuery() } finally { $c.Close() } }
    foreach ($d in "TPLANT_MDB", "TPLANT_CDB") { Exec "IF DB_ID('$d') IS NOT NULL BEGIN ALTER DATABASE [$d] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE [$d]; END; CREATE DATABASE [$d]" }
    $m = "TPLANT_MDB.dbo."; $cd = "TPLANT_CDB.dbo."
    Exec ("CREATE TABLE ${m}CoreBaseClass (oid uniqueidentifier PRIMARY KEY, classid int, persistentFlag int);" +
          "CREATE TABLE ${m}CoreRelationOrigin (oid uniqueidentifier, oidTarget uniqueidentifier, relationType uniqueidentifier, relationName nvarchar(100));" +
          "CREATE TABLE ${m}CoreBstrAttribute (oid uniqueidentifier, iid uniqueidentifier, dispid int, value nvarchar(200));" +
          "CREATE TABLE ${m}TableA (oid uniqueidentifier, sx float, sy float, sz float, ex float, ey float, ez float);" +
          "CREATE TABLE ${m}TableB (oid uniqueidentifier, c1 int);" +
          "CREATE TABLE ${cd}NameTable (ObjName nvarchar(100), ObjOid uniqueidentifier);" +
          "CREATE TABLE ${cd}CoreDoubleAttribute (oid uniqueidentifier, iid uniqueidentifier, dispid int, value float);")
    $sql = New-Object Text.StringBuilder
    function N([int]$cls, [int]$flag = 0) { $g = [Guid]::NewGuid(); [void]$sql.AppendLine("INSERT ${m}CoreBaseClass VALUES ('$g', $cls, $flag);"); return $g }
    function E($from, $to, $type, [string]$name = $null) { $t = $(if ($type) { "'$type'" } else { "'" + [Guid]::NewGuid() + "'" }); $n = $(if ($name) { "N'$name'" } else { "NULL" }); [void]$sql.AppendLine("INSERT ${m}CoreRelationOrigin VALUES ('$from', '$to', $t, $n);") }
    $groups = @{}
    function New-TestGroup([string]$name, $d, $bf) {
        if ($groups.ContainsKey($name)) { return $groups[$name] }
        $hub = N $C.k3; $lab = N $C.k4; E $lab $hub $null $name
        $junk = N $C.other; E $junk $hub $null "junk edge"           # an unfiltered class hop would double the row
        $so = [Guid]::NewGuid(); [void]$sql.AppendLine("INSERT ${cd}NameTable VALUES (N'$name', '$so');")
        if ($null -ne $d) { [void]$sql.AppendLine("INSERT ${cd}CoreDoubleAttribute VALUES ('$so', '$($G.IA)', 1, $d), ('$so', '$($G.IA)', 3, $bf), ('$so', '$($G.IA)', 0, 0.01);") }
        $groups[$name] = $hub; return $hub
    }
    function New-TestItem([string]$sec, $d, $bf, [string]$tag, $code, [bool]$req = $true, [int]$flag = 0, [double]$x = 0) {
        $it = N $C.start $flag; $i1 = N $C.k1; $i2 = N $C.k2
        E $i1 $it $G.A; E $i1 $i2 $G.B; E $i1 (New-TestGroup $sec $d $bf) $G.C
        [void]$sql.AppendLine("INSERT ${m}TableA VALUES ('$i2', $x, 0, 0, $x, 0, 3.5);")
        if ($null -ne $code) { [void]$sql.AppendLine("INSERT ${m}TableB VALUES ('$i1', $code);") }
        if ($tag) { [void]$sql.AppendLine("INSERT ${m}CoreBstrAttribute VALUES ('$it', '$($G.IB)', 3, N'$tag'), ('$it', '$($G.IB)', 1, N'other');") }
        if ($req) { $w = N $C.k5; E $it $w $G.D }
        return $it
    }
    $keep = @(
        (New-TestItem "K12" 0.31 0.165 "R1" 8 -x 1),
        (New-TestItem "K12" 0.31 0.165 "R1/R2" $null -x 2),          # shared group, no TableB row, two-part tag
        (New-TestItem "K8" $null $null $null 5 -x 3)                 # group with no values, no tag
    )
    $null = New-TestItem "Z4" 0.1 0.1 "R1" 5 -x 4                   # label filtered out
    $null = New-TestItem "K10" 0.25 0.1 "R1" 5 -req $false -x 5      # no required edge
    $null = New-TestItem "K10" 0.25 0.1 "R1" 5 -flag 1024 -x 6       # live flag set
    Exec $sql.ToString()

    $ref = @"
SELECT b.oid AS Oid, a.sx AS X0, a.sy AS Y0, a.sz AS Z0, a.ex AS X1, a.ey AS Y1, a.ez AS Z1,
       nm.relationName AS Label, dm.V1, dm.V3, rm.value AS Tag, pp.c1 AS Code
FROM ${m}CoreBaseClass b
JOIN ${m}CoreRelationOrigin e1 ON e1.oidTarget = b.oid AND e1.relationType = '$($G.A)'
LEFT JOIN ${m}CoreRelationOrigin ax ON ax.oid = e1.oid AND ax.relationType = '$($G.B)'
LEFT JOIN ${m}TableA a ON a.oid = ax.oidTarget
LEFT JOIN ${m}CoreRelationOrigin e2 ON e2.oid = e1.oid AND e2.relationType = '$($G.C)'
LEFT JOIN (SELECT r.oidTarget, r.relationName FROM ${m}CoreRelationOrigin r JOIN ${m}CoreBaseClass c ON c.oid = r.oid AND c.classid = $($C.k4)) nm ON nm.oidTarget = e2.oidTarget
LEFT JOIN ${cd}NameTable cn ON cn.ObjName = nm.relationName
LEFT JOIN (SELECT oid, MAX(CASE dispid WHEN 1 THEN value END) AS V1, MAX(CASE dispid WHEN 3 THEN value END) AS V3
           FROM ${cd}CoreDoubleAttribute WHERE iid = '$($G.IA)' GROUP BY oid) dm ON dm.oid = cn.ObjOid
LEFT JOIN ${m}CoreBstrAttribute rm ON rm.oid = b.oid AND rm.iid = '$($G.IB)' AND rm.dispid = 3
LEFT JOIN ${m}TableB pp ON pp.oid = e1.oid
JOIN ${m}CoreRelationOrigin wb ON wb.oid = b.oid AND wb.relationType = '$($G.D)'
WHERE b.classid = $($C.start) AND b.persistentFlag & 1024 = 0 AND nm.relationName LIKE 'K[0-9]%'
"@
    function Rows($t) { @($t | ForEach-Object { $r = $_; ($q.Columns | ForEach-Object { [string]$r[$_] }) -join '|' } | Sort-Object) }
    $all = @([Voyager.SqlExplorer]::QueryReadOnly($q.Sql) | ForEach-Object { $_ })
    Check "the SQL returns the filtered-out item too, marked 0" ($all.Count -eq 4 -and @($all | Where-Object { $_[$q.KeepColumn] -eq 0 }).Count -eq 1)
    $got = Rows ($all | Where-Object { $_[$q.KeepColumn] -eq 1 })
    $want = Rows ([Voyager.SqlExplorer]::QueryReadOnly($ref))
    Check "recipe rows = reference rows ($($got.Count) / $($want.Count))" ($got.Count -eq $want.Count -and (($got -join "`n") -eq ($want -join "`n")))
    Check "3 items kept (required hop, live flag, LIKE; no fan-out)" ($got.Count -eq 3)
    $ids = @($got | ForEach-Object { $_.Split('|')[0] })
    Check "the right 3 items" ((@($keep | ForEach-Object { [string]$_ } | Sort-Object) -join ',') -eq (@($ids | Sort-Object) -join ','))
    $k8 = @($got | Where-Object { $_ -like "*|K8|*" })[0].Split('|')
    Check "group without values: V1 empty, row kept" ($k8[8] -eq "" -and $k8[7] -eq "K8")
    Check "multi-part tag shipped raw" (@($got | Where-Object { $_ -like "*|R1/R2|*" }).Count -eq 1)

    $out = Join-Path $tmp "items.csv"
    $log = & (Join-Path $tmp "Export-Recipe.ps1") -Recipe items -Out $out 6>&1 | Out-String
    $csv = @(Import-Csv $out)
    Check "Export-Recipe CSV: 3 rows, recipe column order" ($csv.Count -eq 3 -and ((Get-Content $out -TotalCount 1) -eq (($q.Columns | ForEach-Object { '"' + $_ + '"' }) -join ',')))
    $r1 = @($csv | Where-Object { $_.Tag -eq "R1" })[0]
    Check "CSV numbers invariant, round trip" ($r1.V1 -eq "0.31" -and $r1.Z1 -eq "3.5" -and $r1.Code -eq "8")
    $cnt = [Voyager.SqlExplorer]::QueryReadOnly($q.CountSql).Rows[0]
    Check "-Count: rows 3, distinct 3, V1 non-null 2, Code non-null 2" ($cnt["rows"] -eq 3 -and $cnt["distinct Oid"] -eq 3 -and $cnt["V1"] -eq 2 -and $cnt["Code"] -eq 2)
    $qa = [Voyager.RecipeSql]::Build($recipe.Replace('"K[0-9]%"', '[ "K12%", "Z%" ]'), $rel, $iid, "TPLANT", 0)
    $ka = @([Voyager.SqlExplorer]::QueryReadOnly($qa.Sql) | Where-Object { $_[$qa.KeepColumn] -eq 1 } | ForEach-Object { $_["Label"] } | Sort-Object)
    Check "a like list keeps rows that match any pattern" (($ka -join ",") -eq "K12,K12,Z4")
    $topOut = Join-Path $tmp "top.csv"
    foreach ($n in 2, 3) {   # 3 = every kept row: a TOP in the SQL could have spent one on the filtered-out item
        $null = & (Join-Path $tmp "Export-Recipe.ps1") -Recipe items -Top $n -Out $topOut 6>&1
        $tr = @(Import-Csv $topOut); Check "-Top $n gives $n kept rows" ($tr.Count -eq $n -and @($tr | Where-Object { $_.Label -notlike "K*" }).Count -eq 0)
    }

    # -Trace: start, 6 nodes, all joins, filter value + filter applied = 10 steps
    function TraceCounts($qq) { for ($i = 0; $i -lt $qq.TraceSql.Count; $i++) { $t = @([Voyager.SqlExplorer]::QueryReadOnly($qq.TraceSql[$i]))[0]; ,@([long]$t["rows"], [long]$t["reached"]) } }
    $tc = @(TraceCounts $q)
    Check "trace: 10 steps, labels match" ($q.TraceSql.Count -eq 10 -and $q.TraceLabels.Count -eq 10 -and $q.TraceLabels[4] -like "node n4 (in from n3, class 505)*")
    Check "trace: live start 5, required n6 drops to 4, filter to 3" ($tc[0][0] -eq 5 -and $tc[1][0] -eq 5 -and $tc[6][0] -eq 4 -and $tc[9][0] -eq 3 -and $tc[9][1] -eq 3)
    Check "trace: every node reached on the healthy recipe" (@($tc | Where-Object { $_[1] -eq 0 }).Count -eq 0)
    $broken = [Voyager.RecipeSql]::Build($recipe.Replace('"from": "n3",  "dir": "in"', '"from": "n3",  "dir": "out"'), $rel, $iid, "TPLANT", 0)
    $tb = @(TraceCounts $broken)
    $first = -1; for ($i = 0; $i -lt $tb.Count; $i++) { if ($first -lt 0 -and ($tb[$i][0] -eq 0 -or $tb[$i][1] -eq 0)) { $first = $i } }
    Check "trace: a mistyped hop direction is the first step with nothing (step $first = $($broken.TraceLabels[[Math]::Max($first,0)]))" ($first -eq 4 -and $tb[4][0] -eq 5)
    $log = & (Join-Path $tmp "Export-Recipe.ps1") -Recipe items -Trace 6>&1 | Out-String
    Check "Export-Recipe -Trace prints 10 steps, nothing flagged" (([regex]::Matches($log, "(?m)^\d+\s+\d+")).Count -eq 10 -and $log -notmatch "first step with nothing")
    foreach ($d in "TPLANT_MDB", "TPLANT_CDB") { Exec "ALTER DATABASE [$d] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE [$d]" }
}
Remove-Item -Recurse -Force $tmp
Write-Host "pass $pass, fail $fail"
if ($fail -gt 0) { exit 1 }

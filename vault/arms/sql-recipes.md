---
title: SQL recipes (usage)
status: current
created: 2026-12-21
---

# SQL recipes — usage

*↑ [[vault/Pluto Home|Home]] › [[vault/arms/Arms map|Arms map]]*

One read-only SELECT over the SP3D Core tables, described by a recipe instead of written by hand. Code: `scripts/voyager/RecipeSql.cs` (builder) and `Export-Recipe.ps1` (runner). The engine knows only the generic Core layout (`CoreBaseClass`, `CoreRelationOrigin`, `CoreDoubleAttribute`, `CoreBstrAttribute`). Everything specific to an object type lives on the production box, gitignored:

| file (next to the scripts) | holds |
|---|---|
| `recipes\<name>.json` | the chain: start class, hops, columns, filters |
| `relations.json` | relation alias → relationType GUID |
| `iids.json` | interface alias → interface id (GUID or integer) |
| `classids.json` | `roles`: role name → classid (`"class": "role:<name>"` in a recipe) |

Placeholders: `recipes/example.example.json`, `iids.example.json`, `relations.example.json`, `classids.example.json`. Never commit a filled-in copy; `scripts/voyager/.gitignore` keeps them out.

## Run (production box, PowerShell 5.1)

```powershell
. <repo>\scripts\voyager\Import-SqlExplorer.ps1
.\Export-Recipe.ps1 -Recipe <name> -ShowSql -Top 20   # check the SQL, 20 rows -> C:\Temp\<name>_top.csv
.\Export-Recipe.ps1 -Recipe <name> -Count             # rows, distinct ids, non-null count per column
.\Export-Recipe.ps1 -Recipe <name>                    # all rows -> C:\Temp\<name>.csv
```

When a recipe returns fewer rows than expected (or none), `-Trace` runs one count per step, cumulatively: the start class, each node in recipe order, all column joins, then each filter (first the filtered value present before it, then the filter applied). Columns: rows, distinct start ids, and reached = rows where that step's node (or value) is present. A LEFT JOIN never drops rows, so a node that finds nothing shows as reached 0 with rows unchanged; a required node drops rows. The first step with 0 rows or 0 reached is marked. `-Trace -ShowSql` prints each step's SQL.

**The `where` filters are applied after the query, not in its `WHERE`.** A LIKE with a leading `%` in the WHERE made one recipe run past the timeout; the same recipe without it took 10 s. So the SQL returns every row of the start class with a 0/1 column for the filters (`recipe__keep`, not written to the CSV), and the runner drops the rows with 0 and prints `n rows read, m pass the filters`. `-Count` and `-Trace` count the filtered rows with `CASE` for the same reason. `-Top n` gives n rows that pass, so with a filter it takes as long as the full run.

The CSV has the recipe's columns in order, the id column first, with invariant numbers (`R` round trip). The runner warns when ids repeat, which means a hop or lookup fans out.

## Recipe format

```json
{
  "anchor":  { "class": "role:<name>", "db": "MDB", "liveMask": 1024, "idColumn": "Oid" },
  "nodes":   [ { "name": "n1", "from": "anchor", "rel": "<alias>", "dir": "in", "required": true },
               { "name": "n2", "from": "n1", "dir": "in", "otherClass": 1 },
               { "name": "n3", "kind": "byName", "from": "n2", "db": "CDB", "table": "<T>", "nameColumn": "<C>", "oidColumn": "<C>", "collate": false } ],
  "columns": [ { "name": "A", "node": "n2", "field": "relationName" },
               { "name": "B", "node": "n1", "table": "<T>", "column": "<c>", "key": "oid" },
               { "name": "C", "node": "n3", "db": "CDB", "eav": "double", "iid": "<alias>", "dispid": 1 } ],
  "where":   [ { "column": "A", "like": "pattern" }, { "column": "B", "notNull": true } ]
}
```

- **Hop:** `dir: out` follows edges from the node (the new node is `oidTarget`); `in` follows edges into it (the new node is the edge's `oid`). `rel` filters by relation alias; `otherClass` keeps only edges whose new node has that classid. The filter is applied inside the hop, so a class-filtered LEFT JOIN never fans out. Hops are LEFT JOINs; `required` makes one an inner join (presence as a filter).
- **byName:** joins a table by the previous hop's `relationName` (a name-matched cross-database link). `collate: true` adds `COLLATE DATABASE_DEFAULT` when the two databases' collations differ (Msg 468, or a silently empty join).
- **Columns:** `field` = the node's `oid` or its edge's `relationName`; `table` = a physical table keyed on the node (one join per table and node); `eav` = `double` / `bstr` attribute by interface alias and dispid. One grouped pivot is made per table, node and interface, so a node never fans out on attribute rows.
- **`like`** takes one pattern or a list (`"like": ["A%", "B%"]`): a row passes when any of them matches. Separate `where` entries must all pass.
- **Every column needs its `node`** (`"anchor"` for the start object). It has no default: a forgotten node used to read the table by the start object's oid and give an empty column.
- **Unknown keys stop the build**, with a suggestion: `anchor: unknown key 'livemask' (did you mean 'liveMask'?)`. Keys are case-sensitive. A key that belongs to another kind of entry (`dispid` on a `table` column) stops it too. Keys starting with `_` are comments. A wrong output name or a wrong `dispid` is still valid to the builder; only the comparison below finds those.
- **Safety:** every table, column and name must be a plain identifier; GUIDs and ids are format-checked; LIKE patterns are quoted. A missing alias or role stops the build before any SQL runs. No literal SQL is accepted.

## Tests

`powershell -NoProfile -ExecutionPolicy Bypass -File scripts\voyager\tests\Test-RecipeSql.ps1` builds a made-up two-database plant in SQL Server LocalDB. The checks:
- the recipe's rows equal a hand-written query of the same chain, row for row
- the required hop, the live flag and the LIKE filter each drop their member
- the filtered-out member comes back marked 0, and `-Top` counts only kept rows
- a junk edge of another class does not fan out
- an item whose lookup has no values keeps its row
- a multi-part attribute value ships raw
- the CSV writer, `-Count` and `-Top` work
- every guard fires

Without LocalDB only the guards run.

`tests\Test-CompareCsv.ps1` checks `Compare-Csv.ps1` on small made-up CSVs (9 checks).

## Proving a recipe matches a hand-written query (production box)

Before a recipe replaces a query that was run by hand, run both and compare the outputs:

```powershell
. <repo>\scripts\voyager\Import-SqlExplorer.ps1
$sql = @'
<paste the hand-written query here, aliases substituted as before>
'@
Invoke-Sql $sql | Select-Object * -ExcludeProperty RowError, RowState, Table, ItemArray, HasErrors | Export-Csv C:\Temp\ref.csv -NoTypeInformation
.\Export-Recipe.ps1 -Recipe <name> -Out C:\Temp\recipe.csv
.\Compare-Csv.ps1 -Reference C:\Temp\ref.csv -Candidate C:\Temp\recipe.csv -Key <id column>
```

- `Compare-Csv.ps1` matches rows on the id column (case and GUID braces ignored) and compares every column the two files share. Numbers are equal within `-Tol` (1e-9 absolute) or `-RelTol` (1e-12 relative), which covers `Export-Csv`'s shorter digits. Text is compared exactly.
- Output: row and distinct-id counts, ids only on one side, repeated ids (fan-out), columns only on one side, then one line per shared column: `same`, or how many rows differ and how many of those are empty on one side. Up to `-Samples` ids per difference are printed for lookup on the box; relay the counts, not the ids.
- `IDENTICAL within tolerance` (exit 0) = the recipe can replace the query. Otherwise, each line says where to look: missing rows = a filter or an inner join; repeated ids = a fan-out; a whole column empty = a wrong hop, table or iid; a few rows differ = a duplicate attribute row or a join choice.
- Column names must agree for a column to be compared. Rename in the recipe (`"name"`) to the hand-written query's aliases, or note the pairs.

## Related

- [[vault/arms/steel-csv-to-viewer|steel-csv-to-viewer]] — the steel CSV schema a recipe can produce
- [[vault/arms/calc-room-map|calc-room-map]] — other code in the same crate

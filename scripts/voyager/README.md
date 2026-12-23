# scripts/voyager — transfer crate

Verified code copied from the Voyager repo (`D:\Repos\Voyager\code\`), which never leaves the D: machine. Pluto is how it reaches the production box. Edit in Voyager, re-copy here; do not fork.

- `Import-SqlExplorer.ps1`, `SqlExplorer.cs`, `Atlas.cs` — the SQL harness (`Invoke-Sql`, `Invoke-Atlas`). Needs `config.json` on the box; never here.
- `Export-DuctPorts.ps1` — routed SP3D ducts as (part, port xyz, hub, run) rows; `-Census` first. Draft, unverified.
- `Export-ClassCensus.ps1` — find the classes behind a kind of object by table name (`-Like Wall,Slab`), bbox shape split per classid, sample oids for `Invoke-Atlas`; `-Series` lists a classid block. Read-only. Run on a synthetic database only.
- `Export-Walls.ps1` — walls (classids.json role `wall`, with a bbox) as axis-aligned boxes: `walls.csv` (extents in m, shape wall / slab / skew wall / skew slab / small, thickness, axis), thickness histogram, levels; `-Attrs` = string attribute census of the class. Read-only. Run on a synthetic database only.
- `RecipeSql.cs`, `Export-Recipe.ps1` — one read-only SELECT built from a recipe (`recipes\<name>.json`, box only) → CSV; `-ShowSql`, `-Count`, `-Top`, `-Trace` (count after each step). Usage: `vault/arms/sql-recipes.md`. Test: `tests\Test-RecipeSql.ps1` (LocalDB, made-up plant).
- `Compare-Csv.ps1` — two CSVs of one extraction row by row on an id column (numeric tolerance, counts only): proves a recipe reproduces a hand-written query. Test: `tests\Test-CompareCsv.ps1`.
- `Export-CalcRuns.ps1`, `Join-CalcRooms.ps1`, `PdfText.cs` — calc PDFs → room map. Usage: `vault/arms/calc-room-map.md`.

All PowerShell 5.1 / C# 5, no packages. CRLF.

## Secure-side configuration (never in git)

Every real identifier lives in JSON files next to these scripts on the production box. `.gitignore` here ignores all `*.json` except the `*.example.json` placeholders, so copy an example, rename it, and fill it in on the box:

| file | holds | example |
|---|---|---|
| `config.json` | server, database, optional `plant` prefix, timeouts | `config.example.json` |
| `relations.json` | relation alias -> relationType GUID (`G_...`) | `relations.example.json` |
| `classids.json` | class labels, colours, `noExpand`, and `roles` (role name -> classid) | `classids.example.json` |
| `iids.json` | interface alias -> interface id (recipes' `eav` columns) | `iids.example.json` |
| `recipes\<name>.json` | SQL recipes | `recipes\example.example.json` |

No classid is written in the code. Scripts ask for a class by role (`Get-VoyagerRole wall`) and stop with a clear message when the role is missing. Roles in use: `pipePort` (atlas pipe size), `hub`, `ductPort`, `ductRun` (Export-DuctPorts), `wall` (Export-Walls).

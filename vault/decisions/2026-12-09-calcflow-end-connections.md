---
title: A beam end takes up to three connections, each a calc and a summary row of its own
status: current
created: 2026-12-09
---

*↑ [[vault/Pluto Home|Home]] › [[vault/decisions/Decisions map|Decisions map]]*

## Decision

Asked by the engineer on 2026-12-09: a member end may need more than one connection check, such as a weld check
and an anchorage check at one end. `2 Beam ends` had one cell an end. Two things were put to them in a dialog, and
they chose:

- **More columns, up to three connections an end.** `Connection I` and `Connection J` stay as they are; four more
  columns, a second and a third connection at I and at J, sit behind a `+` beside them, each with the same
  drop-down. Not: two an end, and not several names typed in one cell (Excel's drop-down picks one name, and a
  misspelt one would only be caught by Check).
- **Each connection is a row.** The summary's `Connections` tab and the run's screen have a row for each connection
  at a beam end, and the totals count those rows and say "connection(s)". Not: one row a beam end showing the worst
  of its connections.

## What it is now

| | |
|---|---|
| `2 Beam ends` | `Connection I`, `Connection J`, then `Connection I (2)`, `Connection J (2)`, `Connection I (3)`, `Connection J (3)` behind a `+`, then `Comment`. The `+` is closed while none of the four is used; a refresh opens it once one is. |
| a calc | one for each connection at an end. A connection of a table template is still one calc with a row a beam end. |
| its id | the first cell of an end has the beam end's id as before (`J4-M3B`); the others add their place (`J4-M3B.2`, `J4-M3B.3`). |
| its filled-in copy | named as before: template, connection, and the calc's id where each beam end has its own copy. |
| the summary | a row a connection at a beam end; `Joints` counts `Connections`; the Overview says `Connections at beam ends`. |
| the screen | a line a connection (`ok  AN-1  beam 1, end I  ratio 0.20`), `DONE   4 connection(s) ok`. |
| `Start` | the step's count reads `3 connection(s) at beam ends`. |

> [!info]- How it works
> - **The id is the place, not a count** (`RegisterSchema.ConnectionId`): the cell a connection is in gives its id.
>   A connection keeps its id while the one before it at the end is taken away, so it is not calculated again; what
>   ran before this change keeps its id and its records, since the first cell's id is the beam end's own.
> - **The register** has a row for each connection at a member end, with the same node, member and end and an id
>   and a type of its own (`ProjectBook.Expand`); `Register.Load` took a second row of a member end for a mistake
>   and now takes it unless the id or the type is the same.
> - **A template's tab of beam ends** (values typed per beam end) has a row for each connection of that template
>   at an end. What was typed is kept by beam, end and connection; a row whose connection was changed for another
>   of the template stays with its beam end, as when an end had one row (`ProjectBook.EndRow`).
> - **`Frames into` and `Comment` are the beam end's**, shared by its connections.
> - **Check stops on** a connection chosen twice at one end, and on a name in any of the six cells that is not on
>   `1 Connections`.
> - **In words** an id is "beam 3, end J" or "beam 3, end J, connection 2" (`RegisterSchema.IdWords`).

## Things to know

- **A workbook saved before this** gets the four columns at its next refresh. `Comment` moves from column J to N;
  it is found by its heading, so what is typed carries over.
- **Three is the limit.** A fourth check at one end would need a fourth pair of columns (`ProjectBook.EndConnections`,
  `ModelCols`, `ModelMore`).
- The Check line still says `N connection(s), M beam end(s), K calc(s) ready`: there the connections are the names
  on `1 Connections` and the beam ends are the ends with at least one.

## Verification

- `EndConnections.Tests` (new, on two made-up one-sheet templates): the columns and their fold; three connections
  at one end, two of one template, run to the summary; ids, copies, summary rows, the count; a connection taken
  away from before another; one chosen twice; a name not on `1 Connections`.
- `TemplateMap.Tests`: two connections of table templates at an end, the tabs of beam ends with a row each, what
  was typed kept, each planned with its own values.
- The full suite on a copy of the tree: 365 tests, 0 failed. Both strict C# 5 compiles.
- **Not run:** Excel (the `+` group, the drop-downs in the new cells, the Start count), Windows PowerShell 5.1.

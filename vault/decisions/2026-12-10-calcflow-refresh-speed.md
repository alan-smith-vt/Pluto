---
title: A refresh no longer holds every cell of every template, and a reading outlives an update of the tool
status: current
created: 2026-12-10
---

*↑ [[vault/Pluto Home|Home]] › [[vault/decisions/Decisions map|Decisions map]]*

## What happened

On 2026-12-10 the engineer reported that `Reading the templates` took about 7 minutes at every refresh of a master
with 40 template workbooks, whether a template had changed or not.

- **The cause.** Every reading held a row for every cell of every sheet (`HarvestResult.Layout`: the cell, its
  value, formula, name, label, role, validation). A refresh used them for two small things: which sheets of a
  workbook hold anything, and the table of forces of a sheet that has no coloured inputs. The rows were kept with the
  reading, so a workbook that had not changed still cost the reading back of all of them.
- **Measured here** on ten large made-up templates (a table of shapes of 2,000 rows by 80 columns and eight calc
  sheets each, 174,000 cells a workbook; PowerShell 7 on Linux):

  | | Before | After |
  |---|---|---|
  | Rows held for ten workbooks | 1.7 million | none |
  | Memory held after the reading | 2.1 GB | 47 MB |
  | Reading, nothing changed | 12.7 s | 0.2 s |
  | Reading, every workbook opened | 23.8 s | 9.3 s |
  | Setting up the tabs and writing the workbook | 4.6 s | 0.4 s |
  | A whole refresh through the launcher, nothing changed | 22.2 s, 2.8 GB at most | 1.6 s, 210 MB |
  | What is kept of the ten readings | 18 MB | 0.5 MB |

  With 40 such workbooks the rows alone are about 8 GB. **Not measured on the production machine**, where the
  engineer's templates and Windows PowerShell 5.1 give other numbers.
- **A second cost.** What is kept of a reading was held to every source of the engine, so each update of the tool
  read every template again, whatever the update had changed.

## Decision

The engineer chose, from three fixes put to them in a dialog:

- **Stop keeping every cell.** Chosen.
- **A reading outlives an update of the tool** unless the reader itself changed. Chosen.
- **Read several workbooks at once** on the processor's cores. Not chosen: to be looked at after the other two have
  been measured on the production machine.

## What a refresh does now

- **No row per cell.** `Harvest.Layouts` is off for a refresh, a master, a Setup and a Run all. The reading holds in
  their place:
  - the number of cells of each sheet (a fourth entry of `HarvestResult.Sheets`; `SheetsWithCells` gives the sheets
    that hold anything, in the workbook's order);
  - the table of forces of each sheet of a workbook read the old way (`HarvestResult.Found`), found from the sheet as
    the workbook is read (`LoadTable.On`, the same steps as before, taken from the cells instead of their rows).
    `LoadTable.Find` gives it back.
- **The harvest step still lists every cell** (`CalcFlow.ps1 harvest`, its `harvest-layout` workbooks): it asks for
  them (`Harvest.Layouts`). Such a reading is not kept, and takes none that was kept.
- **What is kept of a reading** is the third form of the file (`CalcFlow harvest 3`). Files of the form before are
  passed over and cleared away with the others, 60 days on.
- **The version of the reader is the reader's own sources:** `Harvest.cs`, `Template.cs`, `TemplateMap.cs`,
  `Xlsx.cs`, `XlsxCheck.cs`, `Units.cs`, `Progress.cs`, `LibrarySchema.cs`, `LoadTable.cs` (`Get-CfReaderNames` in
  `Import-CalcFlow.ps1`). These nine files compile on their own, and a test holds that, so nothing outside them can
  change what a reading holds. A change to one of them reads every template again; a change anywhere else leaves
  the readings in place.
  - To make them stand alone, three things moved, with no line of logic changed: the library's table names and
    columns to `LibrarySchema.cs` (from `Library.cs`); the table of forces and the words of a Source cell that name
    its columns to `LoadTable.cs` (from `ProjectBook.cs`, which gives them under its own names as before); the
    workbooks the harvest and map steps write to `HarvestBook.cs` (from `Harvest.cs` and `TemplateMap.cs`).
  - The first refresh after this change reads every template once more: the name the readings are kept under is new.
- **The refresh's log says how long it took:**
  `time     the templates 0.2 s (0 opened and read, 10 as they were last read), the workbook 0.4 s`.

## The workbook written is the same

Three masters were written before and after from made-up template sets and compared part by part, every byte of
every part of the `.xlsx`: the two templates of the tests (read the old way, from their formulas), three small ones
with coloured inputs, and the ten large ones. All three are the same.

## Verification

- `tests/Harvest.Tests.ps1`: a reading lists no cell unless the layouts are asked for, and one that lists them is
  not kept; the table of forces of a sheet read the old way is found as the sheet is read and comes back from a kept
  reading; what is kept is every field of a reading but the rows of cells.
- `tests/Compiled.Tests.ps1`: the reader's sources compile on their own; a change to another source keeps the name
  the readings are kept under, a change to any of the nine does not; a start gives the reader that name.
- Both strict C# 5 compiles.
- The full suite on a copy of the tree: see the handoff of the day.
- **Not run:** Windows PowerShell 5.1, the production machine's templates.

## Left

- A workbook that does have to be read takes about a second here for a large one, more than half of it in the two
  passes that parse its sheets (one for the cells, one for their fills). Reading several at once was offered and
  not chosen.
- If a refresh is still slow on the production machine, the `time` line of its log
  (`calcflow\logs\refresh <date time>.txt`) says which half, and how many workbooks were opened.

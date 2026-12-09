---
title: The rest of the test users' suggestions are built in six rounds; a stamp in the filled-in copies is not
status: current
created: 2026-12-09
---

*↑ [[vault/Pluto Home|Home]] › [[vault/decisions/Decisions map|Decisions map]]*

## Decision

Decided by the engineer on 2026-12-09, after the four items of
[[vault/decisions/2026-12-09-calcflow-nothing-dropped-unsaid|2026-12-09-calcflow-nothing-dropped-unsaid]] were built:
every other suggestion of the review ([[vault/audits/calcflow-test-user-review|calcflow-test-user-review]]) is taken,
in the builder's order, **except a stamp inside each filled-in copy.** Four points were put to the engineer:

- **Where the summary is: the latest beside the workbook, the history kept.**
  - `Design_Summary.xlsx` beside `CalcFlow.xlsx` is the latest, written over by every run and linked from Start.
  - The dated copy of each day stays in `calcflow\reports`.
  - Not chosen: one file only, written over, with no history.
- **The copies of the workbook from before a refresh: the newest 20 are kept.**
  - They were never removed, three to six a day. A refresh now clears the older ones and says how many.
  - Not chosen: keeping all of them; keeping a number of days.
- **Taking the set-up from the master again: the set-up, and the connections the project does not have.**
  - The set-up is how each template takes its loads, its units, the results to report and the sign maps.
  - A connection the master has and the project does not is added with its values. A connection the project
    already has is not changed.
  - Not chosen (the builder's recommendation): the set-up only.
- **A column's Source guessed from its label: only where it cannot be read two ways.**
  - A label that says axial is offered `Fx`; one that says section is offered the beam's section. Each is shown as a
    guess to confirm.
  - A shear or moment label gets no guess: which of the two axes it is depends on the template. Such a column is
    shown orange until a Source is chosen or "typed" is confirmed.
  - Not chosen: guessing the axis of a shear or a moment too.

## The rounds

Each is built, tested and pushed on its own.

| Round | What | State |
|---|---|---|
| 1 | Results that can be checked: the summary in the workbook's words, the forces used, one fixed place linked from Start, what a run dropped | built 2026-12-09 |
| 2 | Wrong or missing inputs: a Source from the label, text in a number cell caught at Check, the ready calcs run when another is blocked, two open faults | |
| 3 | The Start tab and the wording: a dash for a step that cannot start, Node I and J shown, "connection" in place of "mark" | |
| 4 | Setting up the master: `Input fill`, a row and a tab for every template, a Check for the master, results, retiring a template, the set-up taken again | |
| 5 | Speed: a refresh reads only the templates that changed, fewer rewrites, one process for a Run all, one Excel for a run | |
| 6 | The code: dead code out, a launcher for `master`, the two large files broken up | |

> [!info]- What was built: round 1
> - **The summary reads as the workbook does** (`cs/Summary.cs`): Connection is the name given on `1 Connections`, then Beam, End (I or J), Node; the tool's own columns (the id, Calc, Group, Step, Engine, Rev, Last Run) are folded at the end. Joints and the Overview name a connection the same way.
> - **A `Forces used` tab:** every force row a calc was given, by connection, beam, end and load case (the plan's demand rows).
> - **The reader's notes** on the model's results are on the Problems tab (`ModelData.ProblemsIn`). They were on the console only.
> - **`Design_Summary.xlsx` beside the workbook** (`Summary.WriteLatest`), linked from the Start tab of a project; the dated one is written as before. The console names the latest.
> - **`calcflow\What is in this folder.txt`** (`EngineerWorkbook.FolderNote`): what to keep and what may be deleted.
> - **The newest 20 backups are kept** (`EngineerWorkbook.KeptBackups`, in `Refresh`).
> - **A calc the workbook no longer has** (`CalcRunner.Retire`, called by `run`): out of the record of runs, its filled-in copies moved to `FilledInCalcs\<rev>\No longer used`, and said by beam and end.
> - How each runs: "The design summary" and "What run does" in [[vault/calcflow/calcflow-calc-stage|calcflow-calc-stage]]; "The results in one place" in [[vault/calcflow/calcflow-workbook|calcflow-workbook]].

> [!info]- Seen while building, not changed
> - **The dated summary is still what the other tools of the run read** (the plate models' rows, the tests): the latest is a second write of the same sheets.
> - **A retired calc's copy is moved, not deleted.** Nothing clears `No longer used`; it is the engineer's to empty.
> - **The latest summary is not written while it is open in Excel.** The dated one of that run is, under a numbered name if that is open too, and the run says so.

> [!info]- Verification
> - Strict C# 5 compile of CalcFlow alone and with the lib and arms; the full CalcFlow suite under PowerShell 7 on Linux with LibreOffice as the engine, at each round.
> - Round 1: `tests/Summary.Tests.ps1` (the columns, the forces tab, the reader's notes, the latest file and its links), `tests/Console.Tests.ps1` (the lines of a run, the folder note, a retired calc, the 20 backups), `tests/TemplateTabs.Tests.ps1` (the Start link).
> - **Not run:** Excel (the link from Start, the folded columns, the links from the latest summary), a real console window, Windows PowerShell 5.1.

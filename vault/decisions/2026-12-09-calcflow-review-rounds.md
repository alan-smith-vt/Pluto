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
| 2 | Wrong or missing inputs: a Source from the label, text in a number cell caught at Check, the ready calcs run when another is blocked, two open faults | built 2026-12-09 |
| 3 | The Start tab and the wording: a dash for a step that cannot start, Node I and J shown, "connection" in place of "mark" | built 2026-12-09 |
| 4 | Setting up the master: `Input fill`, a row and a tab for every template, a Check for the master, results, retiring a template, the set-up taken again | built 2026-12-09 |
| 5 | Speed: a refresh reads only the templates that changed, fewer rewrites, one process for a Run all, one Excel for a run | built in part 2026-12-09: see below what was left |
| 6 | The code: dead code out, a launcher for `master`, the two large files broken up | built 2026-12-09 |

> [!info]- What was built: round 1
> - **The summary reads as the workbook does** (`cs/Summary.cs`): Connection is the name given on `1 Connections`, then Beam, End (I or J), Node; the tool's own columns (the id, Calc, Group, Step, Engine, Rev, Last Run) are folded at the end. Joints and the Overview name a connection the same way.
> - **A `Forces used` tab:** every force row a calc was given, by connection, beam, end and load case (the plan's demand rows).
> - **The reader's notes** on the model's results are on the Problems tab (`ModelData.ProblemsIn`). They were on the console only.
> - **`Design_Summary.xlsx` beside the workbook** (`Summary.WriteLatest`), linked from the Start tab of a project; the dated one is written as before. The console names the latest.
> - **`calcflow\What is in this folder.txt`** (`EngineerWorkbook.FolderNote`): what to keep and what may be deleted.
> - **The newest 20 backups are kept** (`EngineerWorkbook.KeptBackups`, in `Refresh`).
> - **A calc the workbook no longer has** (`CalcRunner.Retire`, called by `run`): out of the record of runs, its filled-in copies moved to `FilledInCalcs\<rev>\No longer used` (`FilledInCalcs\No longer used` since the folder change of the same day), and said by beam and end.
> - How each runs: "The design summary" and "What run does" in [[vault/calcflow/calcflow-calc-stage|calcflow-calc-stage]]; "The results in one place" in [[vault/calcflow/calcflow-workbook|calcflow-workbook]].

> [!info]- What was built: round 2
> - **A Source read from the label, to confirm** (`ProjectBook.LabelGuess`, used where a column is new on a template's tab):
>   - axial is offered `Fx ?`, torsion `Mx ?`, a label that says section, shape or size over a value that reads as a rolled shape `Beam section ?`;
>   - a shear gets `Fy or Fz ?` and a moment `My or Mz ?`: nothing is offered, and the cell waits;
>   - a label that names a capacity, a strength, a stress, an area, a dimension, a bolt, a weld or a plate is no demand of the model and gets nothing; so does one whose unit is not a force or a moment.
>   - The cell looks like one that is still needed, and Check stops that template's calcs until it holds a choice of the list: the reading, another, or `Typed here`.
>   - Torsion was not in the engineer's answer; it was added as a label that cannot be read two ways.
> - **Text where the template holds a number** is said by Check, with the connection and the column (`Expand`, from the kind the template's cell has). It was found at the run only, as `#VALUE!` with no input named.
>   - `0,625` as text was calculated as 625: the program that calculates reads the comma as a thousands mark. Check now stops on it, so it does not reach a calc.
> - **The calcs that are ready run when another cannot start** (`Invoke-CfCheck`, `run` in `CalcFlow.ps1`): under Run all and Run calcs the plan's errors no longer stop the others. The step line says how many run all the same, the run ends as `DONE IN PART` with what stands in the way and its fix, and its exit code is 1. Check on its own stops as before.
>   - A blocked beam end's Why in the summary is the problem in the workbook's words (it read "the plan has a blocked template").
> - **A connection named with no template** is said once, on `1 Connections`, and no longer again as "not on the 1 Connections tab" where it is used.
> - How each runs: "Wrong or missing inputs" in [[vault/calcflow/calcflow-workbook|calcflow-workbook]].

> [!info]- What was built: round 3
> - **A step of the Start tab that cannot start yet shows a dash** and says what it waits for (`EngineerWorkbook.StartSheet`, `NotYet`): a connection's row before a connection is named, a beam end's connection before the model is read and a connection named, what differs per beam end before a beam end has a connection, the load cases before the model is read, the units before a connection uses a template. It read `ok` ("every connection has its row") with nothing named.
>   - The step for the connections' rows says where: "the template tabs (Run all brings up the ones in use)".
> - **`Node I` and `Node J` are shown on `2 Beam ends`.** Shape and the two Frames into columns stay folded.
> - **One word, connection.** The cell notes, the help lines, Check's messages and the console said "mark" and "connection mark"; they say "connection" now (about 80 texts).
>   - A load table column's Source choice `Connection mark` is `Connection name`. A workbook saved with the old word is read as before and written with the new (`ProjectBook.SourceNow`).
>   - The map's "Typed per mark" is "Typed per connection".
>   - A beam end's calc is named in the closing block as the workbook names the beam end ("Beam 3, end J"), and the run's count line says beam ends.

> [!info]- What was built: round 4
> - **`Input fill` adds to yellow** (`TemplateMap.IsInput`). It took yellow's place, so a library with both lost its yellow inputs. The fills of each sheet are listed on `Template Sheets` under `Fills found`, the ones taken as inputs marked.
> - **Every template workbook has its row and its tab,** also one on which nothing was found (`ProjectBook.Sheets`): the tab says that no input was found and what to do. `Template Sheets` is shown in a master.
> - **Check works on a master** (`ProjectBook.Expand` with no model, `Invoke-CfCheck`): the connections, their rows, the Sources and units, text in a number cell, a template in use that reports nothing. Nothing is planned or written. The master's menu has it as 3.
> - **Results:** a verdict in words is found as a result whatever word a run takes for a pass or its opposite (`Harvest.StatusFormula`, `CalcRunner.OkStatus`: ADEQUATE, SAFE, GOOD, O.K., PASSES and their opposites were added). The Start tab has a step that counts the templates in use that report no result.
> - **A saved result row follows its cell** when the template's rows move (`ProjectBook.FollowResults`): found again by its label where that stands in one place with a formula beside it as before; else the row is left, the refresh says what to correct, and Check stops on it as before.
> - **Retiring a template** (`ProjectBook.Sheets`, `WasRetired`): with its file out of the templates folder and its row on `Setup Templates` deleted, the next refresh leaves its tab, its result rows and its cells out of the workbook and says so, with the connections that still name it. With only the file gone it is kept, as before, and the note now says how to retire it.
> - **The set-up taken from the master again** (`EngineerWorkbook.TakeSetup`, `ProjectBook.TakeFromMaster`; `refresh -Master`, the project menu's 7): a refresh that takes from the master how each template is set up (its row on `Setup Templates`, the Source and Unit rows of its tab, Use, Check, Kind, Expect and Per row of its results, the sign maps, a template the project lacks) and each connection the project does not have, with its row of values. A connection the project has is not touched. Setup writes the master's path on the project's Start tab (`Master workbook`).
> - How each runs: "Setting up the master" in [[vault/calcflow/calcflow-workbook|calcflow-workbook]].

> [!info]- What was built: round 5, and what was left
> - **A refresh opens only the template workbooks that changed** (`Harvest.Run`, `Kept`, `Keep`; `Set-CfTemplatesKept` in `Import-CalcFlow.ps1`). What is read of a workbook is kept in `<LocalApplicationData>\CalcFlow\templates`, packed, under the workbook's SHA-256, its place in the folder, the input fills and the version of the reader. One that changed, or a reader that changed, is read again. A file not used for 60 days is cleared away. `CALCFLOW_NO_CACHE` = 1 turns it off with the engine's.
>   - Here, twenty copies of the two larger made-up templates: about 5 s to read, about 1 s from what was kept.
>   - The refresh says how many it opened: `0 opened and read, 4 unchanged since they were last read`.
> - **A template is opened a second time only when its file changed** since the workbook was last refreshed (by the SHA-256 on `Setup Templates`). Following the cells given by hand, built the same day, opened every template at every refresh; following the results would have too.
> - **The calcs run in the process that checked them** (`Invoke-CfRunVerb` in `CalcFlow.ps1`): Run calcs started the run as a process of its own. One start fewer in every Run all.
> - **One Excel for 200 workbooks** (`Engines.ExcelBatch`; it was 50). Each batch is a process that starts Excel. A larger batch is safe by the code: the stage gives a deadline before each workbook, and what was saved before Excel stopped answering is read all the same. It is not a whole run at once, because a calc's result is kept when its batch is read back. **Never run: there is no Excel here.**
> - **The newest 20 backups** were built in round 1.
> - **Left as it is: Run all starts a process for each of its other steps** (the model, the results, the refresh, the calcs). Each start loads the kept engine, 0.14 s under PowerShell 7 here, so a Run all with nothing to do takes 2.3 s (2.7 s before this round, 6.1 s before the engine was kept). Making it one process means every arm of `CalcFlow.ps1` returning in place of ending its process: that is the first step of round 6's work on that file, and is not something to change blind on the path every run takes.
> - **Left as it is: when the workbook is written again.** A refresh on the menu always writes; Run all refreshes only when something of the model or the templates changed. No rewrite was found that could go without a way to tell that a workbook saved by Excel holds the same as the one about to be written.

> [!info]- What was built: round 6
> - **Taken out, as nothing called it:** the text of the launchers of before and their six names (`EngineerWorkbook.LauncherText`); the stages `Convert-Workbook.ps1` and `Probe-Com.ps1` with `Invoke-CfConvertToXlsx`; four helpers of `ExcelCom.ps1` for a register's columns.
>   - **Kept:** the verbs `harvest`, `library-new`, `library-export`, `register-new`, `plan`, `run` and `summary`. No launcher reaches them, and the tests build their made-up projects with them.
> - **`New-Master.cmd`** beside `CalcFlow.ps1`: asks for the templates folder and the folder to make the master in, and runs `CalcFlow.ps1 master`. The first step of all had no launcher.
> - **`CalcFlow.ps1` is three files:** `CalcFlow.ps1` (the switches and the verbs, 1,290 lines), `Console.ps1` (the title, the step lines, the closing block, the log) and `Steps.ps1` (what the verbs are made of: Check, the run, the summary, STAAD, the models). The two are dot-sourced into the script's own scope, as `Import-CalcFlow.ps1` and `Stage.ps1` always were; nothing in them starts the script again.
> - **`ProjectBook.Sheets` is 738 lines, from 960:** the tab of connections, the tab of beam ends, the load cases and the retiring of a template are methods of their own, and its four positional switches are one `SheetsOptions`. The loop over the templates, most of what is left, was not divided: its parts share too much to lift out without a way to run it under Excel.
> - **No behaviour changed:** the suite is the same tests, and passes.

> [!info]- The first try on the engineer's machine (2026-12-09)
> The engineer's master, made with the tool from before the redesign, came through its refresh well. Two things did not:
> - **`#VALUE!` on Start** for "Give each connection its row of values": a formula with `TRANSPOSE` that only LibreOffice works out when it is not an array formula. Corrected ("The Start tab is a checklist" in [[vault/calcflow/calcflow-workbook|calcflow-workbook]]).
> - **Round 2's check stopped a real input** that takes text though its template value is a number. There was no way to say so. Asked, the engineer chose a switch for the input over a rule that lets words through: **`text` in the column's Unit row.** Not chosen: stopping only on text that reads as a mistyped number; both; never stopping.
>   - `text` was one of the tool's units already, so nothing downstream changes: the value is written as typed.

> [!info]- Seen while building, not changed
> - **The dated summary is still what the other tools of the run read** (the plate models' rows, the tests): the latest is a second write of the same sheets.
> - **A retired calc's copy is moved, not deleted.** Nothing clears `No longer used`; it is the engineer's to empty.
> - **A workbook made before round 2 keeps its Sources.** A column that says `Typed here` there was written by the tool, not chosen, and cannot be told from one that was: it is not turned back into a reading. The warning for a template that takes no force of the model still covers the worst case.
> - **A mistake in the workbook itself still stops every calc** (Check's own list: a unit missing, a row missing, text in a number cell). Only the plan's problems, which belong to one calc or one template, let the others run. Each of the first kind is listed in one stop and is quick to put right.
> - **A column of a template's load table is not checked for text.** The kind of its cells is not kept; only the single cells typed for a connection are.
> - **Words that are stored stay.** `Mark` in a template's `Load table columns`, `Member end forces` in its Forces column, and the tool's own tables keep their names: a saved workbook holds them. STAAD's own code checks keep STAAD's word, member, on the summary's Members tabs and in `Model_Data.xlsx`.
> - **The vault's earlier notes still say mark.** They are records of their day.
> - **A project made before round 4 has no `Master workbook` on its Start tab,** so its menu does not offer the set-up. Typing the master's full path there (after one refresh, which writes the setting) brings the menu entry; `refresh -Master <path>` works without it.
> - **The master should be refreshed before its set-up is taken.** A result's cell that moved in a template is followed in each workbook at its own refresh; a master that was not refreshed since still names the old cell, and that row then comes across beside the project's own.
> - **Retiring needs both steps.** A row deleted while the file is still in the folder is read as a new template at the next refresh.
> - **A template is the same in master and project by its file and sheet,** not by its number: a project that numbered a template of its own like one of the master's gets the master's under a new number.
> - **The latest summary is not written while it is open in Excel.** The dated one of that run is, under a numbered name if that is open too, and the run says so.

> [!info]- Verification
> - Strict C# 5 compile of CalcFlow alone and with the lib and arms; the full CalcFlow suite under PowerShell 7 on Linux with LibreOffice as the engine, at each round.
> - Round 1: `tests/Summary.Tests.ps1` (the columns, the forces tab, the reader's notes, the latest file and its links), `tests/Console.Tests.ps1` (the lines of a run, the folder note, a retired calc, the 20 backups), `tests/TemplateTabs.Tests.ps1` (the Start link).
> - Round 2: `tests/Inputs.Tests.ps1` (what each label reads as, the Source row of a new workbook, Check on a reading that is not confirmed, text in a number cell, a connection with no template, a run past a calc that cannot start).
> - Round 3: `tests/TemplateTabs.Tests.ps1` (the Start tab's dashes, calculated by LibreOffice; the folded columns of `2 Beam ends`); the wording is read by the tests that quote it.
> - Round 4: `tests/Master.Tests.ps1` (a row and tab for a template with nothing found, the fills listed, a fill that adds to yellow, Check on a master, a verdict in words, the Start count, retiring, the set-up taken again and what is refused as a master); `tests/Carry.Tests.ps1` (a result that follows its label, and one that cannot).
> - Round 5: `tests/Harvest.Tests.ps1` (what is kept of a reading is every field of it; a kept reading is what a fresh read gives; a changed workbook, another fill or another reader reads again; a kept file cut short is passed over and written again). The run in one process is read by every test that runs calcs.
> - Round 6: the whole suite, unchanged but for one test of `New-Master.cmd` in `tests/Master.Tests.ps1`.
> - **Not run:** Excel (the link from Start, the folded columns, the links from the latest summary, a Source cell with a `?`, the Start counts as Excel works them out, a batch of 200 workbooks), a real console window, `New-Master.cmd`, and Windows PowerShell 5.1, which is what the launchers start: every round above ran under PowerShell 7 only.

---
title: CalcFlow calc stage (run) and the design summary
status: draft
created: 2026-11-23
---

*↑ [[vault/Pluto Home|Home]] › [[vault/calcflow/CalcFlow map|CalcFlow map]]*

# CalcFlow calc stage and design summary

**`run`** calculates the plan's due calcs and keeps their results. For every calc step, it writes the planned cells into copies of the locked template and has an engine recalculate them. It then reads the DCRs back, checks that each case is valid, and keeps the calculated copy that governs each check as the record. **`summary`** writes the structure's connection DCRs per member end, with a joint rollup, in one generated workbook.

The engine is **Excel where it is installed, else LibreOffice** (open source, headless). Each record names the engine that calculated it ([[vault/decisions/2026-11-23-calcflow-engines|2026-11-23-calcflow-engines]]).

The code is `scripts/calcflow/cs/Run.cs`, `Engines.cs`, `LibreOffice.cs` and `Summary.cs`, plus `stages/Recalc-Workbooks.ps1` for Excel, run through `CalcFlow.ps1 run` / `summary`. Built 2026-11-23. Tested on the fixture project with LibreOffice and the tests' engine; **the Excel path has not run yet** (it needs Windows and Excel), and no real model has been run either.

```powershell
powershell -ExecutionPolicy Bypass -File scripts\calcflow\CalcFlow.ps1 run -Plan "<project dir>\calcflow\plan"
# options: -Work <folder> (default: the plan folder's parent)  -Rev R03 (default: the package folder's name)
#          -Engine auto|excel|libreoffice  -All  -Calc <ids>  -Visible (Excel)  -KeepRun (keep the run's copies)
powershell -ExecutionPolicy Bypass -File scripts\calcflow\CalcFlow.ps1 summary -Plan "<project dir>\calcflow\plan"
```

**Exit codes:**
- `run`: 0 = every step ran OK (DCRs over the limit are not errors); 1 = a step failed or was invalid; 2 = bad arguments or a stale plan.
- `summary`: 0, or 1 while a step is failed or invalid.

> [!info]- What run does
> 1. **The plan must be current.** `plan` now also writes `plan-manifest.txt`: the package, library text and register it was made from, with their SHA-256s. `run` refuses the plan when one has changed ("plan again"). The register counts too, because a new Type or Group changes the calcs.
> 2. **Jobs:** one per ready (calc, step). `CalcJob.FromPlan` opens each template once and checks it is the pinned file. It resolves every cell and defined name to an address.
>    - A **single_case** template is evaluated once per demand row.
>    - A **case_table** template takes MaxCases rows per evaluation; row k's per-case cells go k−1 rows down.
>    - A value is written as **text where the template's cell holds text**, else as a number when it reads as one; blank stays blank.
> 3. **What is due:** never run; failed last time; inputs changed; a record missing; a new revision. `-All` takes every step and `-Calc` limits the run to some calcs. An invalid step is not rerun on its own: its inputs give the same answer. Fix the cause, then use `-All` or `-Calc`.
>    - The **input hash** is taken from the plan rows alone (the template as pinned, its outputs, the cells, the per-case cells, the demand rows). The summary can therefore tell a current result from a stale one without opening a template.
> 4. **A new revision with unchanged inputs is carried forward.** The records are copied into the new revision's folder and stamped `carriedFrom`; nothing is calculated.
> 5. **Batches:** each evaluation is a copy of the template with its cells written at the XML level (`XlsxPatch`):
>    - numbers as values, text inline;
>    - a blank cell created where it is missing;
>    - the calc chain dropped and `fullCalcOnLoad` set.
>
>    The engine recalculates a batch of copies and saves them. The outputs are then read back with the template reader.
> 6. **Each job is saved as it finishes** (results, checks, state, records), so a run that is stopped keeps every job it finished.
> 7. **A calc the workbook no longer has is retired** (2026-12-09, `CalcRunner.Retire`): a connection taken off its beam end, or deleted. Its row leaves the record of runs, its filled-in copies go to `FilledInCalcs\No longer used`, and the run says which, by beam and end. The folder then holds what the summary reports. Chosen again, the calc runs again.

> [!info]- Validity, checks and records
> **A case is valid when:**
> - every **health** output equals its Expect (TRUE / 1 / Y compare as booleans; LibreOffice saves a formula's TRUE as 1);
> - every **dcr** output is a finite number (an error value or a blank is invalid);
> - every **status** output is not blank.
>
> A case the engine did not calculate is **not calculated**, and its step is FAILED.
>
> **Per check:**
> - A check is a dcr output's Check, else its label.
> - Its result is the largest DCR over the valid cases, with the case, row and connection it came from.
> - A group gets the same per connection, from that connection's own demand rows (an envelope row with no connection counts for every connection).
> - A **status** output that is not OK-like (OK, PASS, Y, YES, TRUE, ADEQUATE, ACCEPTABLE, SATISFACTORY) marks its check **NG**. This is a default, not one of the copied engineering rules: confirm it against the real templates.
>
> **Records**, the filled-in calcs (`<project>\FilledInCalcs\<template>_<mark>.xlsx`, beside the work folder; since 2026-11-30, and in the folder itself since 2026-12-09: [[vault/decisions/2026-12-09-calcflow-filled-folder|2026-12-09-calcflow-filled-folder]]):
> - **The folder holds the model in use.** Before the first run on a newly named model, the copies of the model before go to `FilledInCalcs\Earlier\<its name>\` with their plate models (`CalcRunner.SetAside`); a calc whose inputs are the same is carried from there, which copies. A file that cannot be moved stops the run before a calc is written. Nothing in `Earlier` is written over: a name used a second time gets `<name> (2)`.
> - Each record is the calculated copy the governing case was read from, so it shows exactly what was read.
> - There is one per check; checks with the same governing case share a file.
> - **Name:** the template (its ID and short name) and the mark: `T012 Short name_M-1.xlsx`. Where each beam end of a mark has its own copy (a template of one load case at a time) the beam end is added (`..._M-1_J12-M34A.xlsx`); where a calc keeps more than one copy, each says the load case that governs in it (`..._LC101.xlsx`); a step after the first adds `_s2`; an invalid step's copy ends in `_invalid`.
> - **Why the name changed:** it used to hold every check that shared the copy (`1-WG-RECT-Weld+Base metal.xlsx`) under `records\<rev>\<calc>\`; with several ratio columns that went past the 260 characters Windows takes for a path, and the run stopped at saving the record. The engineer asked for the template and the mark, in a folder of the project.
> - **A copy that cannot be saved** (a path still too long, a copy open in Excel) is said in the step's message, with the path and what to shorten; the results are kept all the same.
> - **A record kept an earlier way,** in a folder of its model (`FilledInCalcs\<rev>\`, until 2026-12-09) or inside the work folder, makes its step due once more ("its filled-in copy goes to FilledInCalcs"); the old file is left where it is, the run says which folder that is, and no later model carries it or sets it aside.
> - **A template that makes a model** (a base plate workbook whose macro writes a STAAD file): the model is saved from the record under the record's name, in `FilledInCalcs\STD Models\`, and STAAD writes its results beside it. Every run says which models wait, STAAD is run on the ones that are written (the `staad` verb, or Run calcs with `Run STAAD` = Automatic), the summary has a `Models` tab while a template makes one, and a calc carried to a new revision takes its `.std` and `.anl` along (`cs/Models.cs`; see [[vault/calcflow/calcflow-workbook|calcflow-workbook]]).
> - Its stamp stays in the work folder, `records\<rev>\<calc>\s<step>....calcflow.json`, holding:
>   - the calc, type, step, connections, template and its SHA-256;
>   - the engine and its version;
>   - the rev, package and input hash;
>   - the record's case(s) and the checks it governs, with their DCRs.
> - **A batch keeps every copy** (2026-12-09, [[vault/decisions/2026-12-09-calcflow-nothing-dropped-unsaid|2026-12-09-calcflow-nothing-dropped-unsaid]]). A table of rows the tool writes (one row a beam end and load case) that does not fit one copy of its template is worked out in several. It kept the copy with the governing row only, so a beam end in another copy had none to open, and the summary named the kept copy for it all the same. Now:
>   - every copy is kept, named by its place: `..._M-1_part1of3.xlsx`;
>   - each row of the results names the copy that holds it (the `Filled-in copy` column), and a beam end's own check points at the copy with its governing row;
>   - a rerun that needs fewer copies clears the others away.
>   - A calc of one beam end worked out once per load case is not a batch: it keeps the copy of the case that governs each check, as above.
> - An invalid step keeps its first invalid case as `<step>-<template>-invalid.xlsx`, with the reason in its stamp.
> - **A step that came out invalid is said by every run** (2026-12-09). It is not run again while its inputs are the same, since it would end the same way; the run that has nothing to calculate lists it ("stand as they ended in an earlier run"), and ends with exit code 1 as the first did. It read "every calc step is up to date" before.
> - A rerun replaces that step's records in the revision's folder; other revisions' folders stay.
>
> **Written to `-Work`:**
>
> | File | What it holds |
> |---|---|
> | `data\results\<calc>__s<step>.csv` | every case: Row, LC, Connection, Calculated, Valid, Why, Filled-in copy (the copy kept that holds the row; blank when it was not kept), and each output's value |
> | `data\results\<calc>__s<step>.checks.csv` | per check and connection: Max DCR, Status (NG), LC, Row, valid / invalid cases, Record |
> | `data\calc-state.csv` | per (calc, step): Template, Rev, Engine, Engine Version, Input Hash, Template Sha256, Last Run, Result (OK / INVALID / FAILED), Cases, Invalid, Failed, Seconds, Records, Carried From, Message |
> | `..\FilledInCalcs\...` and `records\<rev>\<calc>\*.calcflow.json` | above |
> | `reports\Design_Summary_<date>.xlsx` | below (written after every run) |

> [!info]- The engines
> - **LibreOffice** (`LibreOfficeEngine`, any OS):
>   - one `soffice --headless --convert-to xlsx` per batch (200 copies);
>   - its own profile (`<work>\run\libreoffice-profile`, never the engineer's), set to recalculate every formula on load;
>   - a time limit that stops it;
>   - `.xlsm` is kept with its macros.
>
>   It is found on PATH, in `/usr/bin` or in `Program Files\LibreOffice\program`.
> - **Excel** (Windows): `stages\Recalc-Workbooks.ps1`, a Windows PowerShell 5.1 STA child under `Invoke-CfStage`, 50 copies per batch.
>   - Each copy is opened **read-only**, so a write-reservation password never prompts.
>   - It is calculated with `CalculateFull` and saved under the same name in the batch's out folder.
>   - A heartbeat before every file lets the parent stop exactly that Excel if it stops answering.
>   - The template itself is never opened.
> - **Auto:** Excel when its COM class is registered, else LibreOffice, else a refusal that names both.
> - **The tests' engine** (`ScriptedEngine`) computes outputs from each copy's cells with a delegate and writes them in as values.

> [!info]- The filled-in calcs as PDFs (`FilledInCalcs\PDF`, the verb `pdf`)
> Decided with the engineer on 2026-12-09: [[vault/decisions/2026-12-09-calcflow-pdf|2026-12-09-calcflow-pdf]].
> - **What:** for each calc that came out on the model in use, each tab of its filled-in copy that holds a reported result (a ratio, a status or a value; not a `health` flag) is printed, a PDF of its own, as the template prints it. Named as the copy; the tab is added where a copy prints more than one.
> - **When:** the menu's 8, `CalcFlow.ps1 pdf -Workbook <CalcFlow.xlsx>`. Only a PDF that is missing or older than its copy is printed (`-All`: every one). Nothing is calculated.
> - **By:** Excel in a child stage with a deadline (`stages/Print-Pdfs.ps1`, `ExportAsFixedFormat` a tab); LibreOffice where there is no Excel, on a copy in which no other tab has anything to print (`XlsxPatch.OnlySheet`). The Excel stage was run by the engineer on their machine on 2026-12-09, and was good.
> - **A PDF never outlives its copy** (`cs/Run.cs`): deleted when the calc is written again, moved with the copy to `No longer used` or to `Earlier\<name>\PDF`, copied back with a carried calc.

> [!info]- The design summary (`Design_Summary.xlsx` beside the workbook; a dated copy a day in `reports`)
> It is written without Excel, in the CalcFlow colours. A second one written the same day, while the first is open, is saved as `_2`, `_3` and so on. Until 2026-12-03 it was `Connection_Summary_<date>.xlsx` and held the connections only; the engineer asked for STAAD's member code checks in it too, with an overview, and a name to match. Older files in a project's `reports` folder are left where they are.
> - **Two files, the same content** (2026-12-09, the engineer's choice): `Design_Summary.xlsx` beside `CalcFlow.xlsx` is the latest, written over by every run and linked from the Start tab; `calcflow\reports\Design_Summary_<date>.xlsx` is the day's record, as before.
>   - The links in each are written from that file's own folder, so both open the filled-in copies.
>   - While the latest is open in Excel it is not written over: the run says so, and the dated one holds the run.
>   - A work folder used on its own (no `CalcFlow.xlsx` above it) gets the dated one only (`Summary.WriteLatest`).
>   - Run all opens the latest when a calc ran (on Windows, at a console; not with `-NoOpen`).
> - **Overview** (first, `cs/Summary.cs` `Overview`): a line for each count behind the other tabs, its Part a link to the tab:
>   - connections: how many beam ends have one, the count of each status, the largest DCR with its connection and check;
>   - members: how many, the count of PASS, FAIL, NOT DESIGNED and Not checked, the largest ratio with its member, clause and case;
>   - plate models (where a template makes one): how many, how many wait, the largest von Mises over the centres and over the corners with its model, element and case, and how many readings agree with STAAD's own maxima;
>   - problems: how many.
>   - A count that is bad news (over the limit, invalid, failed, a FAIL, a reading that differs, an error) is red when it is not zero.
> - **Members** (`cs/MemberChecks.cs`): one row per member of the model with STAAD's code check that governs it, the largest ratio over every `CHECK CODE` of the file: Member, Section, Status, Ratio, Critical, LC, Location, Code, Check (the governing command's number), Checks (how many checked it), Failed (how many say FAIL), Note.
>   - **Status is STAAD's own, as printed** (the engineer, 2026-12-03): FAIL where any check of the member says so, else PASS, else NOT DESIGNED with STAAD's reason. The tool sets no limit against a member's ratio.
>   - **Every member of the model is listed.** One the file holds no code check result of says `Not checked`: no `CHECK CODE` covers it, or STAAD printed none for it.
>   - Sorted by member number. The run says the counts in one line (`members  ...`); they do not change its exit code.
> - **Member checks:** one row per member per `CHECK CODE` command. They are the rows of `Model_Data.xlsx`'s `Code Check` tab, from the same code, so the two cannot differ.
> - A model whose results hold no code check has neither member tab, and the Overview says so.
> - **Models, Model stresses:** the STAAD models written from calcs, in [[vault/calcflow/calcflow-workbook|calcflow-workbook]].
> - **Written once, with the calcs** (Run calcs, Run STAAD, `summary`): not in the middle of the process. Before a connection is chosen the member checks are in `Model_Data.xlsx` (tab `Code Check`), and Run all's stop for the connections says so.
>   - Writing it when the results are read, with the members alone, was built on 2026-12-03 and taken out the same day on the engineer's word: a second write of the same file in one process brings a numbered copy when the first is open in Excel, and open files holding up the process.
> - **Connections:** one row per member end with a Type, and every Excluded one.
>   - **In the workbook's words** (2026-12-09): Connection (the name given on `1 Connections`), Beam, End (I or J, as `2 Beam ends` has them), Node, Status, Max DCR, Governing Check, Governing Mode, Governing Case, **one column per check**, Why, Records.
>   - The tool's own columns follow, folded behind a `+`: Beam end (the id `J4-M3B`), Calc, Group, Disposition, Step, Engine, Rev, Last Run.
>   - Until then the first column was the id, the name was `Type`, and the end was A or B. The test users could not find their connection in it.
>   - A group's connections each show the DCRs of their own demand rows.
>   - **Records is a link to the filled-in copy** (2026-12-09): the copy that holds the member end's governing row, by its name, with the way to it written from the summary's own folder (`..\..\FilledInCalcs\<file>`), so that a click opens it. Where more copies hold a row of it the cell says how many. It was the calc's records as text, named from another folder, and for a batch they were not the member end's own.
>     - a member end of a batch: the copies that hold its rows;
>     - connections designed as one on their envelope: the calc's one record, which governs them together;
>     - any other: the calc's.
>   - **A check named as one of the summary's own columns** (Status, Why ...) is a column of its own, `Status (check)`: it stopped the summary from being written before (2026-12-09).
> - **Filled-in copies** (2026-12-09): one row per copy that is kept, with its link, calc, step, template, the member ends and load cases it holds, and how many rows.
> - **Joints:** the worst connection at each node (over the limit, then invalid, failed, gaps, not run, OK): its name and beam end, its DCR, and the counts.
> - **Forces used** (2026-12-09): every force row a calc was given, by connection, beam, end and load case, in the template's units, as the plan wrote them into the filled-in copy (the plan's demand rows). The tab's note says they are in the beam end's own axes and through the template's sign map, so a value can differ in sign from STAAD's print.
> - **Calcs:** one row per calc step and its last run. Its Record is the link to its copy, or says how many there are.
> - **Problems:** the plan's problems, every failed or invalid step, and what the reader of the model's results noted (2026-12-09; the package's `manifest.json`, shown with Calc `(the model's results)`). They were on the console only.
>
> **Status ladder (the first that applies):**
> 1. **Excluded** (Disposition);
> 2. **Gaps / Blocked** (the plan);
> 3. **Failed**;
> 4. **Not run**: never run, inputs changed since, or last run on another revision;
> 5. **Invalid**;
> 6. **Over limit**: a DCR above the register's `DcrLimit`, or an NG status;
> 7. **OK**.
>
> **Colours:**
> - a soft fill with bold dark text of the same hue, as in the pipe-review workbooks (2026-11-24; the solid red and green were too harsh);
> - statuses: OK pale green, Over limit and Failed pale red, Invalid pale orange, Not run pale yellow, Gaps / Blocked pale purple, Excluded pale grey;
> - DCRs above the limit in bold dark red;
> - Problems: errors pale red, warnings pale yellow.
>
> The register's charcoal columns stay empty until Phase 4 (written through Excel).

> [!info]- Checks with open-source tools (development side)
> - **The Open XML SDK** (Microsoft, MIT; `tests/tools/OoxmlCheck`, built by `tests/Tools.ps1` with the dotnet SDK) validates every workbook a test run writes against the schema Excel reads. A copy with its cells written must add no schema error to its template's own (the base plate fixture's `styles.xml` has 17 of its own).
> - **LibreOffice** opens every workbook a test run writes; a load error fails the test.
> - **Previews:** LibreOffice prints to PDF and poppler's `pdftoppm` renders PNG pages (`Export-CfPreview`). This is how the colours were checked.
>
> Each check says "skipped" where its tool is missing (for example on the production machine).

> [!info]- Verification (2026-11-23, Linux, LibreOffice 24.2)
> **The fixture project** (as in [[vault/calcflow/calcflow-connection-register|calcflow-connection-register]]):
> - `plan` → 5 calc steps;
> - `run -Engine libreoffice`: 14 copies in one batch, about 10 s, all 5 steps OK.
>
> | Calc step | Check | Max DCR | Case |
> |---|---|---|---|
> | G-BP 1 (BP) | Base plate | 1.200148 | 102 |
> | J1-M4A 1 (WG-RECT) | Weld | 0.426466 | 3 |
> | J1-M4A 2 (WG-RECT) | Weld | 0.157950 | 3 |
> | J2-M2A 1 (WG-I) | Weld | 0.091048 | 3 |
> | J3-M2B 1 (WG-I) | Weld | 0.286164 | 3 |
>
> - **Cross-checked against EngCalc-Templates' own Python references**, from each record's own input cells (a development-side script, not in the repo):
>   - the WG-RECT records agree with `weld_ref.check_rect` to 5e-16;
>   - the base plate record agrees with `baseplate_ref.analyze` (dcr_all, dcr_plate, dcr_anch, Converged) to 2e-15.
>   - The WG-I records were not cross-checked.
> - **The base plate's 1.200 comes from case 102, an SRSS combination.** Its Fz is +20.5 kip (uplift), which a magnitude combination cannot mean. This is exactly what `UNSIGNED_CASES` warns about: on a real job, take SRSS / ABS cases out of scope for base plates, or check them by hand.
> - **The second run:** nothing due.
>
> **Tests:**
> - `Run.Tests.ps1` (11, tests' engine):
>   - jobs and writes;
>   - the DCR of every case from its own written loads;
>   - governing per check and per group connection;
>   - records and stamps;
>   - what is due;
>   - carry-forward;
>   - shared and separate records;
>   - invalid and failed cases;
>   - case-table rows;
>   - a stale plan refused;
>   - patched copies schema-clean.
> - `Summary.Tests.ps1` (5): every status at once, the group split, the joints, the colours, the CLI.
> - `Engine.Tests.ps1` (2): LibreOffice end to end, and XlsxPatch.
> - `Excel.Tests.ps1`: the same project through Excel, 1e-6 from LibreOffice's DCRs. **It runs only on the production machine.**
>
> The suite is 76 tests, 0 failed; plus the strict C# 5 compile of CalcFlow alone and of lib + arms + CalcFlow.

> [!info]- Open points
> - **The Excel stage is untested.** Run `scripts\calcflow\tests\Run-Tests.ps1 -Filter Excel` on the production machine (Windows PowerShell 5.1, Excel).
> - **LibreOffice vs Excel:** a real template may use a function or feature LibreOffice evaluates differently (iterative calculation, some array functions, macros). Run both engines once on each real template and compare; Excel.Tests does this for the generic ones.
> - **Status outputs:** the OK-like words (above) are a default to confirm.
> - **Disk:** a job keeps every case's calculated copy until it finishes (a `per_combo` step with many cases holds them all at once).
> - **Speed:** Excel opens one copy per case. That is fine for envelopes; a long `per_combo` step on Excel will be slow.

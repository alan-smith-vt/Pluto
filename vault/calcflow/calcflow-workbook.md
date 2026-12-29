---
title: CalcFlow workbook (Start, 2 Beam ends, 1 Connections, schedule tabs, Check, Run) and Model_Data.xlsx
status: draft
created: 2026-11-24
---

*↑ [[vault/Pluto Home|Home]] › [[vault/calcflow/CalcFlow map|CalcFlow map]]*

# CalcFlow workbook and model data

The front door of CalcFlow is a workbook. `CalcFlow.xlsx` has a **Start** tab whose link cells run the steps; the first step, **Post-process .ANL**, reads the STAAD analysis output and writes **`Model_Data.xlsx`** beside the workbook, with everything read from the model in tabs. Decided in [[vault/decisions/2026-11-24-calcflow-workbook|2026-11-24-calcflow-workbook]].

The code is `scripts/calcflow/cs/Workbook.cs`, `ProjectBook.cs` and `ModelData.cs`, run through `CalcFlow.ps1 new` / `post-process` / `check` / `calcs` / `refresh` / `launchers`. Built 2026-11-24 and tested on the fixture. **Not yet run on the production machine:** the link cell, the file dialog and Windows PowerShell 5.1 are untested.

```powershell
powershell -ExecutionPolicy Bypass -File scripts\calcflow\CalcFlow.ps1 new -Out "<project dir>" -Anl "<model>.anl" -Templates "<templates folder>"
# then double-click <project dir>\CalcFlow.cmd (the menu) and press Enter for Run all, or use the link on the workbook's Start tab
```

> [!info]- One launcher, a numbered menu: CalcFlow.cmd (2026-12-08)
> Part 3 of the cleanup ([[vault/decisions/2026-12-08-calcflow-cleanup|2026-12-08-calcflow-cleanup]]). A project's folder held eleven launchers: six of CalcFlow's and the frame workbook's five. It holds one.
> - **`CalcFlow.cmd`** runs `CalcFlow.ps1 menu -Workbook "%~dp0CalcFlow.xlsx"`. The menu asks for a number until Q, and Enter alone takes its first choice:
>
>   | Key | Step | Runs |
>   |---|---|---|
>   | 1 | Run all | `all` |
>   | 2 | Refresh the workbook | `refresh` |
>   | 3 | Check only | `check` |
>   | 4 | Write the STAAD model | the frame workbook's runner, `-Std` (it asks before it writes over a `.std`) |
>   | 5 | View the model in 3D | the frame workbook's runner, `-View`: the Pluto files written, the viewer opened with them. The viewer then follows the frame workbook: every save shows there a few seconds later, until Enter in the window (2026-12-09, [[vault/arms/frame-workbook|frame-workbook]]) |
>   | 6 | Run STAAD on the plate models | `staad` |
>   | 7 | Take the master's set-up | `refresh -Master` (2026-12-09) |
>   | 8 | Print the calcs to PDF | `pdf` (2026-12-09): each result tab of the filled-in calcs, into `FilledInCalcs\PDF` ([[vault/decisions/2026-12-09-calcflow-pdf|2026-12-09-calcflow-pdf]]) |
>
>   - 4 and 5 are listed when the Start tab names a frame workbook, 6 when a template makes a model, 7 when the Start tab names the master the project was set up from.
>   - **A workbook with no model (a master)** lists Refresh the workbook and, since 2026-12-09, Check the set-up: nothing on its menu can wait for a model.
>   - Each choice is a process of its own in the same window: its report shows there and its questions are asked there. The menu then says how it ended, and comes back after Enter.
>   - What the menu is given (`-Engine`, `-StaadProgram`, `-NoOpen` ...) goes to every step.
> - **The Start tab's links open the menu.** A link in a workbook cannot choose a step, so its text says which key to press. The Start tab is rebuilt as a checklist in the next part.
> - **The frame workbook has no launcher of its own in a CalcFlow project.** Setup writes it with `-MenuLauncher CalcFlow.cmd`, so its Start sheet's one link opens the project's menu ([[vault/arms/frame-workbook|frame-workbook]]). On its own, a frame workbook has its own menu launcher, `<name>.cmd`. One brought into a project's folder keeps what it came with.
> - **Where the frame workbook's `.std` goes** (`Flow.FrameBase`): under the workbook's own name, unless a launcher of the frame workbook beside it names another (`<name>.cmd` today, `<name> - std.cmd` before).
> - **The launchers of before are never deleted** (the engineer's word): `Run all.cmd`, `Refresh config.cmd`, `Check.cmd`, `Run calcs.cmd`, `Post-process ANL.cmd`, `Run STAAD.cmd` and the frame workbook's five stay in a folder already set up, and still work, since the verbs they run are unchanged. They are no longer written.
> - **The workbook as it was before a refresh** goes to `calcflow\backups` (it was beside the workbook, one more file per refresh). None is ever deleted; the ones already beside a workbook stay there.
> - **Not run:** a real console window, the menu under Windows PowerShell 5.1. The viewer of choice 5 was opened here on 2026-12-09 in a headless browser, with a stand-in for the library its two files need; not on Windows.
> - Tests: `tests/Setup.Tests.ps1` (the menu on a project and on a master), `tests/Staad.Tests.ps1` (choice 6), `tests/Flow.Tests.ps1`.

> [!info]- What a run shows: a title, a line a step, a closing block (2026-12-09)
> The sixth part of the cleanup ([[vault/decisions/2026-12-08-calcflow-cleanup|2026-12-08-calcflow-cleanup]]), with what the test users said of the console ([[vault/audits/calcflow-test-user-review|calcflow-test-user-review]]). For Run all, Setup, Refresh and Check.
> - **On the screen:**
>   - a title: the run, the project's folder name, the time;
>   - one line a step, numbered, with how it ended: `up to date`, `written`, `read`, `refreshed`, `ok`, `WAITING`, `STOPPED`, `not started`. Under a step, what it has to say: the notes of a refresh, what the results reader noticed, each beam end with its ratio (the ones over the limit or not run first, twelve at most);
>   - one closing block: `DONE` with the count of beam ends by status, `WAITING FOR YOU` with what to do as numbered steps, or `STOPPED` with each problem as three lines: where it is, what is wrong, how to fix it. `DONE` is yellow when a beam end is over the limit and red when a calc is invalid or failed;
>   - file names, not full paths: the folder is in the title. The last line names the log.
> - **In the log** (`calcflow\logs\<run> <date time>.txt`): every working line of every step, as the console showed them before, and the layout's lines too. `-Detail` puts the working lines on the screen as well.
> - **How it is built** (`CalcFlow.ps1`, top):
>   - `Write-Host`, as every line of the script calls it, is a function of the script: it writes the line to the log, and to the screen only when the working lines are shown. Nothing of the two hundred lines the steps print had to change;
>   - `Write-CfStep`, `Write-CfSub` and `Close-Cf` write the layout, always on the screen;
>   - a step that Run all starts as a process of its own (reading the results, the refresh, the calcs) is told so by the environment (`CALCFLOW_STEP`, `CALCFLOW_LOG`, `CALCFLOW_STEPNO`): it prints no title and no closing block, numbers its step lines on from Run all's, writes to the same log, and leaves how it ended in `calcflow\data\outcome.json` for Run all to close with.
> - **A problem as where, what and fix** (`cs/Said.cs`): Check's messages are one sentence each and stay as they are, in the log and for what reads them. For the screen each is taken apart: what stands before the first colon and only names a place (row 6; beam 4, end I; template T; column 'X') goes with the tab into where; what follows the next colon is the fix; a message that has none gets the fix known for it. The plan's problems an engineer meets (a result's cell that holds no formula, a template file that changed or is gone, a unit that does not fit what fills its column) are said in the workbook's words, with the tab to go to.
> - **Setup opens its log once it has something to write:** a Setup that stops before that leaves the folder as it found it.
> - **The menu adds nothing under a step that closes with its own block.**
> - **Names of things that are no longer there are gone** from what the user reads: "Run calcs", "Post-process .ANL", the Start tab's "Refresh" link.
> - **Not seen in a real console window:** the colours, and a progress bar drawn between two step lines.
> - Tests: `tests/Console.Tests.ps1`. The other test files read the working lines, so `tests/Run-Tests.ps1` shows them (`CALCFLOW_DETAIL`).

> [!info]- Fewer runs to a first summary, and a start that does not compile (2026-12-09)
> The third and fourth items the engineer took from the review ([[vault/decisions/2026-12-09-calcflow-nothing-dropped-unsaid|2026-12-09-calcflow-nothing-dropped-unsaid]]). On the made-up project the first summary took five Run alls and takes three.
> - **A refresh writes a connection's row** (`ProjectBook.Schedule`, its `marks`): every connection `1 Connections` gives a template has a row on that template's tab, its name written and its cells left to fill. A connection with no row is a reason for Run all to refresh (`ProjectBook.Drift`).
> - **Run all waits once for the rows it has just written** (`ProjectBook.EmptyRows` before and after the refresh), with the beam ends it has just listed: one stop for both. The next run goes on with what is there; a cell left blank keeps the template's own value.
> - **A row that names a connection and holds nothing else is not filled in yet:** its template's tab stays shown for it (the rule of the tabs in use), and the Start tab's step for the rows counts it ("N connection(s) still to fill in"), where the tab has a cell to type. A connection that is meant to run on the template's own values keeps that step open until one value is typed.
> - **That stop lists what Check would stop on next** (`Get-CfOpenProblems` in `CalcFlow.ps1`: Check's pass over the workbook, with nothing printed), after the rows to fill.
> - **Check warns when a template in use takes no force of the model** and has a typed column with a force or moment unit ("no column of this template takes a force of the model ..."): the calc runs on what is typed, the same at every beam end. It names the columns. A template with a table of load rows takes forces by what it is.
> - **The engine is compiled once and kept** (`Import-CalcFlow.ps1`):
>   - the first start writes the assembly to `<LocalApplicationData>\CalcFlow\engine\CalcFlow-<name>.dll`, the name made from the sources and the PowerShell they were compiled on; every start after loads it. A changed source gives another name; one a month old is cleared away;
>   - on Windows PowerShell the Pluto lib (`scripts\lib` and `scripts\arms`) is kept the same way, and `PLUTO_DLL` is set for the steps this one starts, so the frame workbook's runner loads it too;
>   - where the folder cannot be used, the file cannot be written or does not load, the sources are compiled in memory as before. `CALCFLOW_NO_CACHE` = 1 turns it off; `CALCFLOW_CACHE` names another folder;
>   - measured under PowerShell 7 on Linux: a start's compile from 1.5 s to 0.14 s; a Run all with nothing to do from 6.1 s to 2.7 s. **Not run under Windows PowerShell 5.1**, where the Pluto lib's compile is the larger part.
> - **Found with the quicker starts:** two refreshes within one second gave their copies of the workbook the same name, and the second stopped. A copy made within the second is numbered now, and so is a log.
> - Tests: `tests/Console.Tests.ps1`, `tests/Compiled.Tests.ps1`.
> - **A refresh opens only the template workbooks that changed** (2026-12-09, later the same day). What was read of each is kept beside the compiled engine, in `<LocalApplicationData>\CalcFlow\templates`, under the workbook's own SHA-256: an unchanged workbook is not opened, and the refresh says how many were. `CALCFLOW_NO_CACHE` = 1 turns both off. Since 2026-12-10 a reading holds no row per cell (they were most of a refresh's time and memory on a library of large templates), and it is kept under the reader's own nine sources, so an update of the tool that does not touch the reader leaves every reading in place; the refresh's log has a `time` line ([[vault/decisions/2026-12-10-calcflow-refresh-speed|2026-12-10-calcflow-refresh-speed]]). Run calcs runs in the process that checked the workbook, and Excel is started once for 200 workbooks (it was 50; **not run with Excel**).

> [!info]- The results in one place, and what the work folder holds (2026-12-09)
> From the test users' review ([[vault/audits/calcflow-test-user-review|calcflow-test-user-review]]); the engineer's choices are in [[vault/decisions/2026-12-09-calcflow-review-rounds|2026-12-09-calcflow-review-rounds]].
> - **`Design_Summary.xlsx` beside the workbook is the latest summary,** and the Start tab of a project links it ("The results"). The dated copy of each day stays in `calcflow\reports`. What the summary holds: [[vault/calcflow/calcflow-calc-stage|calcflow-calc-stage]].
> - **The console names a beam end as the workbook does:** `CLIP-1  beam 2, end I  ratio 1.87`, and the closing block names the summary beside the workbook.
> - **`calcflow\What is in this folder.txt`** says what each folder there is, which to keep (`data`, `records`, `reports`, `backups`) and which may be deleted at any time (`package`, `generated`, `plan`, `run`, `logs`). Written by every run (`EngineerWorkbook.FolderNote`).
> - **The copies of the workbook from before a refresh: the newest 20 are kept** (the engineer's choice). A refresh clears the older ones from `calcflow\backups` and says how many. Only files named `CalcFlow (before refresh ...).xlsx` are touched. It is the one place where the tool deletes a file of its own accord.
> - **A connection taken off its beam end** leaves the summary, and its filled-in copy goes to `No longer used` ("What run does" in [[vault/calcflow/calcflow-calc-stage|calcflow-calc-stage]]).
> - **Not built, on the engineer's word:** a stamp inside each filled-in copy.

> [!info]- Wrong or missing inputs, caught before a calc runs on them (2026-12-09)
> From the test users' review; the engineer's choice on the Source is in [[vault/decisions/2026-12-09-calcflow-review-rounds|2026-12-09-calcflow-review-rounds]].
> - **A Source with a `?` after it is the tool's reading of the column's label,** written when the column is new on a template's tab:
>
>   | The label says | The Source cell | What to do |
>   |---|---|---|
>   | axial | `Fx ?` | choose `Fx` to confirm, or `Typed here` |
>   | torsion | `Mx ?` | the same |
>   | section, shape or size, over a rolled shape's name | `Beam section ?` | the same |
>   | shear | `Fy or Fz ?` | choose the one the template means, or `Typed here` |
>   | moment, bending | `My or Mz ?` | the same |
>
>   - The cell is orange, the look of a cell that is still needed. Check stops the template's calcs on it and names the column.
>   - A capacity, a strength, a stress, a dimension, a bolt, a weld or a plate gets no reading; nor does a column whose unit is not a force or a moment.
>   - A label that is the force's own name (`Fx (kip)`) is taken as before, with nothing to confirm.
>   - A refresh keeps the cell as it is, confirmed or not. A workbook made before this keeps its `Typed here`.
> - **Text where the template's cell holds a number** (`half inch`, `0,625`) is said by Check with the connection and the column. A blank keeps the template's value and `(blank)` empties the cell, as before.
>   - **An input that takes text as well:** type `text` in its column's Unit row (the `+` above the headings opens the row). Check then takes a word or a number there; the word is written into the template's cell as typed. Set in the master, it comes to a project with the set-up. Chosen by the engineer on 2026-12-09, when the check stopped such an input of a real template: until then there was no way to say so.
> - **A connection with no template** is said once, where it is named.
> - **One calc that cannot start does not hold up the others.** When the plan finds a calc it cannot make (its template's file gone, a result's cell that moved), Run all runs the ones that are ready, writes the summary with that beam end as Blocked and why, and ends as `DONE IN PART` with the fix. Put right, the next Run all takes only the calc that waited. Check on its own stops and runs nothing.
>   - A mistake in the workbook itself (Check's own list) still stops every calc: each is listed in the one stop.

> [!info]- Setting up the master: every template listed, a Check of its own, retiring, and the set-up taken again (2026-12-09)
> From the test users' review; the engineer's choice on the set-up taken again is in [[vault/decisions/2026-12-09-calcflow-review-rounds|2026-12-09-calcflow-review-rounds]].
> - **Every template workbook in the folder has a row on `Setup Templates` and a tab,** also one on which no input was found. That tab has no column and says why in its first words.
> - **`Template Sheets` is shown in a master.** It lists every sheet of every template workbook, what became of it, and under `Fills found` the fill colours of its cells with how many (`FFFF99 x12 (inputs); DDEBF7 x30`).
> - **`Input fill` on Start adds colours to yellow.** Yellow cells are always inputs. Where a template colours its inputs otherwise, the six digits from `Fills found` go in `Input fill`, then Refresh.
> - **Check on a master** (its menu's 3) checks the set-up: each connection has a template and a row, no Source waits to be confirmed, a force has its unit, a number is not text, a template in use reports a result. It needs no model and plans nothing. Templates that no connection uses are not checked, and it says how many.
> - **Results.** A verdict in words is a result of kind `status`: OK, PASS, ADEQUATE, SAFE, GOOD, O.K. and the like pass, any other text is NG. The Start tab counts the templates in use that report no result (`Use` = Y on `Setup Results`).
> - **A result's row follows its cell** when rows are put into its template, by its label, as an input given by hand does ("What a refresh carries"). Where the label is gone or stands in several places the row is left and the refresh says what to correct.
> - **To retire a template:**
>   1. take its file out of the templates folder;
>   2. delete its row on `Setup Templates`;
>   3. run Refresh.
>
>   Its tab, its rows on `Setup Results` and its cells leave the workbook, and the refresh says so and names the connections that still use it. The workbook from before the refresh holds them. With the file gone and the row still there, the template is kept as it was.
> - **To take the set-up from the master again** in a project that exists: the project menu's 7, `Take the master's set-up` (or `refresh -Master <the master's CalcFlow.xlsx>`).
>
>   | Comes from the master | Stays the project's |
>   |---|---|
>   | each template's row on `Setup Templates` (Loads, Load sets, Sign map, Forces, the load table, the units, the cells given by hand) | the connections the project has, their templates and their values |
>   | the Source and Unit rows of each template's tab | `2 Beam ends`, the values typed per beam end |
>   | Use, Check, Kind, Expect and Per row on `Setup Results`; the sign maps | `3 Load cases`, the Start settings |
>   | a template the project does not have | |
>   | each connection the project does not have, with its row of values | |
>
>   - It is a refresh: the workbook as it was goes to `calcflow\backups`, and the notes say what changed.
>   - The master is read as it was last saved and is not changed. Refresh the master first.
>   - Setup writes the master's full path on the project's Start tab (`Master workbook`); the menu entry is there while that is filled.

> [!info]- The Start tab is a checklist (2026-12-08)
> Part 4 of the cleanup ([[vault/decisions/2026-12-08-calcflow-cleanup|2026-12-08-calcflow-cleanup]]). The tab had twelve rows of steps with a paragraph each, nine settings, a colour key and a units table, all in view. It now reads as a list of what is done and what is still to do (`EngineerWorkbook.StartSheet`).
> - **One link,** to the menu: "Run all" in a project, "Refresh the workbook" in a workbook with no model. The cell beside it says that Enter runs it there and what else the menu has.
> - **A row a step,** each with a status (`ok` or `to do`), where it is done (a link to the tab, where the tab is shown) and what it stands at now:
>
>   | Step | Now | A project | No model |
>   |---|---|---|---|
>   | The model is read | "7 beams, 5 load cases" | yes | |
>   | Name your connections, and the template each uses | "3 connection(s)" | yes | yes |
>   | Give each connection its row of values on its template's tab | "1 connection(s) with no row yet" | yes | yes |
>   | Set up each template once | "4 template(s)" | where the set-up tabs are shown | yes |
>   | Choose a connection at each beam end that needs a calc | "4 beam end(s) with a connection" | yes | |
>   | Fill in what differs from one beam end to the next | "2 cell(s) empty" | where a template has such columns | |
>   | Mark the load cases that count | "4 of 5 in use" | yes | |
>   | Give each force its unit | "none missing" | yes | yes |
>
> - **The counts are formulas,** so they follow what is typed, before any run (`ProjectBook.Counts`). The two that go tab by tab (connections with no row, empty beam-end cells) have a formula a tab in two hidden columns of the Start tab, summed by the step's cell; so their length does not grow with the number of templates.
> - **Folded shut under their titles** (the `+` is beside the title): the settings, what the colours mean, and the force units tab by tab. The settings open by themselves while the templates folder is not given, and the units while one is missing.
> - **The settings are the same table as before** (`tblStart`), read the same way.
> - **The row a setting is on can move** from one refresh to the next, with the number of steps. Nothing reads a setting by its row.
> - **Not opened in Excel.** LibreOffice calculates the counts as the tests expect.
> - Tests: `tests/TemplateTabs.Tests.ps1` (the counts, calculated by LibreOffice, for a project with known gaps; a master's steps).
> - **A step that cannot start yet shows a dash** (2026-12-09), with what it waits for in Now: "once a connection is named", "once the model is read". `ok` and `to do` are for steps that can be done. The step for the connections' rows says that Run all brings up the template tabs in use.
> - **The count of connections with nothing typed read `#VALUE!` in Excel** on the engineer's master (2026-12-09), and the step and its Now cell with it. The formula held `TRANSPOSE` inside a plain formula: LibreOffice, which the tests calculate with, works that out; Excel before 365 does so only in an array formula. The ones it multiplies by are now written out (`{1;1;1}`), and the cell is an array formula of its own (`XFormula.Array`). **A formula that LibreOffice takes is not thereby one Excel takes:** a test holds that no formula of Start uses `TRANSPOSE`.

> [!info]- The engineer's workbook and its launcher
> **Since 2026-12-08 the one launcher is `CalcFlow.cmd`, a menu (the section above).** What follows is how the launchers were first built.
> - **`new -Out <folder>`** writes `CalcFlow.xlsx` and `Post-process ANL.cmd`, once. An existing workbook is never overwritten: once saved it is the engineer's, and only Excel writes it.
> - **Start** lists the steps. Step 2 is a link cell, `=HYPERLINK("Post-process ANL.cmd", ...)`, relative to the workbook's folder. Excel asks before it opens a launcher; where links to files are blocked, the launcher is double-clicked.
> - **Settings** (`tblStart`): `Anl file`, the `.anl` to read. A name without a folder is looked for beside the workbook. Blank means a file dialog asks for it each time. A step reads the saved file, so save before running one.
> - **The launcher** runs `CalcFlow.ps1 post-process -Workbook "%~dp0CalcFlow.xlsx"` under Windows PowerShell and waits for a key. It finds the workbook beside itself, so the folder can move as a whole. Its path to `CalcFlow.ps1` is the one at write time: `CalcFlow.ps1 launchers -Workbook <CalcFlow.xlsx>` writes it again when the repo moved.
> - `Check.cmd` and `Run calcs.cmd` are written with it, and linked from Start the same way. So is `Run all.cmd` (2026-12-03), which does every step that is due: see "Run all" below.
> - **Force units** (Start, below the settings): one row per template tab, in formula cells, so it answers as the workbook is typed in and no step has to run. A template a connection uses says **OK** or **Fix** with the number of forces that have no unit (a column whose Source is Fx to Mz with a blank Unit; a load table with no Force unit or Moment unit). A template no connection uses says Not used. The tab's name is a link to it.
> - **Colours of a status or a check:** a soft fill with bold dark text of the same hue, as in the pipe-review workbooks (pale green for good, pale red for bad, pale yellow, orange, purple and grey for the states between). A DCR above the limit is bold dark red. The strong colours stay on the headers.

> [!info]- The engineer's tabs (2 Beam ends, 1 Connections, the schedule tabs)
> `new -Out <folder> -Anl <file> -Templates <folder>` reads the model and learns the templates (harvest), then writes the workbook once:
> - **2 Beam ends:** one row per beam of the model: Beam ID, Node I, Node J, Section, Shape, **Connection I, Connection J** (drop-downs of the marks), Frames into I / J (the member that end connects to, guessed first), Comment. **Since 2026-12-09 an end takes up to three connections**: `Connection I (2)`, `Connection J (2)`, `Connection I (3)`, `Connection J (3)` behind a `+` after `Connection J`, each a calc of its own ([[vault/decisions/2026-12-09-calcflow-end-connections|2026-12-09-calcflow-end-connections]]).
> - **1 Connections:** one row per **mark**: Connection (a name of the engineer's own), Template, Description. A mark is one template plus one row of values; several marks may share a template. Since 2026-12-29 ([[vault/decisions/2026-12-29-calcflow-connection-names|2026-12-29-calcflow-connection-names]]): a name is what is joined, the check and which one (`W-BP WLD F5`, `BP ANC 4x0.75`, `W-BP WLD D7-A`), said on a card of the `Help` tab; a refresh writes the rows in the order of their names, which is the order of the list on `2 Beam ends`; and a name typed under **New name** is the connection's from the next refresh, on every tab that calls it, its calcs running once more under it.
> - **Setup Templates:** one row per calc tab of a template workbook: File, Sheet, SHA-256, Loads (Envelope / All cases), **Load sets** (the sets of load cases the template takes, by name; blank = every case in use; it was `Basis`, LRFD or ASD, until 2026-12-10: [[vault/decisions/2026-12-10-calcflow-load-sets|2026-12-10-calcflow-load-sets]]), Sign map, **Forces** (below); the load table of a template that has one (below); **Input cells** and **Result cells** (below). Which sheets become a tab: "Template sheets as calcs", below.
> - **Template Sheets:** every sheet of every template workbook, with the inputs and results found on it, the tab that holds its inputs, and what to do when it was not picked up. Written by the tool at every refresh; nothing on it is read back.
> - **A schedule tab per template,** named like it. From the top:
>   1. **Source:** where each column's value comes from, a drop-down: Typed here; Template's own value; Fx to Mz (the beam end's force); Load case; Load case title; Beam number; Node; Beam section; Framed-into member; Framed-into section. A column whose label is one of the six force names starts as that force, unless its unit says otherwise (`Fy (ksi)` is a yield strength).
>   2. **Unit:** from the label where it has one; a force column must have one.
>   3. **Template value:** the template's own value, for reference.
>   4. the header: the template's own labels;
>   5. **one row per mark.** Every input is a column of that row, however long the row gets. A blank cell keeps the template's value; `(blank)` empties the template's cell.
> - **Template Cells:** where each column goes in its template (reference; the tool reads it).
> - **Setup Results:** harvest's results per template, with Use (Y on the ones read back), Check (the summary column), Kind, Expect. One result starts as Y only when exactly one reads as the governing DCR; otherwise the engineer chooses, and check asks for one.
> - **Cells kept as text:** the Fx to Mz cells of Setup Sign maps, Input cells and Result cells, and table columns are formatted as text, so `-Fz` or a table that starts with a minus sign is not read as a formula.
> - **Setup Sign maps** and **3 Load cases** (Use, and Load sets: the sets a case is in, by name, separated by commas; a template that names sets takes the cases in one of them, and a case that names none is taken by every template).

> [!info]- Inputs from the cells coloured as inputs (2026-11-25)
> Harvest used to guess every template's inputs from its formulas and labels. That fits a form with a label beside each value. It does not fit a template laid out as a table under merged headings: each cell of the table becomes a column of its own, a neighbouring value is taken for a label, and every constant a formula reads becomes an input. The engineer confirmed on a library of 133 template tabs that reading the coloured cells matches what is filled in.
> - **The reading (`cs/TemplateMap.cs`):** an input is a cell with the input fill that holds no formula and can be seen (hidden rows, columns and sheets are left out). (A cell with the fill that holds a formula is offered, left to the template: see "What the first plate templates showed".) The input fill is the yellow family; a library with another colour names it once (`Input fill` on the Start tab, `-InputFill`). No layout is assumed. Cells that touch form a block: a cell, a row of cells, a list or a table. A merged cell counts once. A column is named by the heading above it, read across merged heading rows, and a lone cell by the label to its left, with the unit beside it.
> - **A workbook with such cells takes its inputs from them**, and nothing is guessed from its formulas; one with none is read the old way (said when the workbook is made).
>   - A cell, or each cell of a row of cells: a column of the template's tab, typed per mark. Where its heading names the node, the beam number, the load case or a force and its value agrees, the Source row starts as that.
>   - A list or table to type (anchor positions): one column whose cell holds the whole table.
>   - A table with a force, beam, node or load case heading: the template's load table, written by the tool a row at a time (Setup Templates tab: its first cell, its columns, its rows). The formulas along its rows are its results, one a row; the ratios start with Use = Y.
> - **The table's columns are on the template's tab** (teal headings, after the columns typed per mark): each with its heading in the template, its first value, its Unit, and in the Source row what goes in it (Beam number, Node, Load case, Fx to Mz, Typed per beam end, Typed here, or the template's own value for a column left alone). The tab is where that is changed; `Load table columns` and the two units on Setup Templates are written again from it by Refresh. Nothing is typed under such a column, unless its Source is Typed here: then the mark's row holds the value, and it goes on every row of the mark's table (a value of the configuration, the same at each beam end; `{Grade}` in `Load table columns`). A template whose only coloured cells are its table used to get a tab with the one column Connection, which read as nothing found.
> - **A tab says first what it is:** "This template is a table of load rows ..." or, where neither a cell nor a table was found on the sheet, "NO INPUT WAS FOUND ..." with what to do (Input fill, Input cells); Refresh says the second too.
> - **Typed per beam end:** a column of such a table that the model cannot fill has that Source (in `Load table columns` it is written in square brackets, `[Stiffened?]`). The template then has a tab of beam ends (`<template> ends`): a row per beam end that calls one of its marks, listed by Refresh from 2 Beam ends, what was typed kept by beam and end. `check` asks for a refresh when a beam end has no row.
> - **Loads** has a third choice for a table of one governing row a beam end: `Largest of each force` (not at one time): one row, each force at its largest size with the sign it has there.
> - **And a fourth** (2026-12-09, asked by the engineer, who needed both signs): `Largest and smallest of each force`. Two rows a beam end: the largest of each of the six forces, and the smallest (the most negative) of each, each value from whichever load case gives it and said in the row's note. Not at one time. The plan and the results name the rows `MAX` and `MIN` where a load case's number would stand (`minmax_envelope` in the library; `Planner.CaseText`).
> - **A library of more than 20 calc sheets** gets no tab per template when the workbook is made: a template's tab is made by Refresh once a mark on 1 Connections uses it. Setup Templates and Template Sheets list them all.
> - **`CalcFlow.ps1 map -Templates <folder> -Out <folder> [-InputFill <colour>]`** writes `Template_Map.xlsx` to look the reading over: a count per template sheet, every input found with the few to look at marked, and every fill colour found.
> - **Checked on:** made-up templates of three layouts taken from `new` to the DCRs through LibreOffice (the tests), and the generic templates with their own input colour named. Not seen in Excel, and not on the engineer's templates beyond the `map` look.
> - **Still by hand:** an input that is not coloured (Input cells on the Setup Templates tab); what one row of a table means when the headings do not say.

> [!info]- Template sheets as calcs (which sheets get a tab)
> A mark is one tab and one row, so a tab must reach every input of its calc, on whichever sheet of the workbook it sits. Harvest records which sheet's formulas read which, however far (through names and tables too).
> - **One calc:** sheets that read one another (a base plate's main sheet, its anchorage sheet and its helper sheets). One tab, named for the sheet with the most inputs. That sheet's inputs come first under their own labels; the other sheets' follow as `Sheet: label`.
> - **A part of several calcs:** a sheet that is only read (shared values under six weld shapes). Its inputs are columns of every tab that reads it, and it gets no tab itself.
> - **Calcs of their own:** sheets that read nothing of one another (one weld shape a sheet). A tab each.
> - **A workbook with a load table** is one calc per table, with the inputs of every sheet (as before).
> - **Too small to be a calc:** a set of sheets with fewer than five inputs and no result found gets no tab, unless it is all the workbook has. The Template Sheets tab says so on its row, and how to give it one (a row on Setup Templates with its File and Sheet).
> - **Until 2026-11-25** each sheet with five inputs or more was a tab of its own and the inputs of smaller sheets were on no tab: a base plate mark could not reach its anchorage sheet's inputs. A workbook made then keeps its tabs at a refresh, and its calc tabs gain the missing columns.
> - **Results:** a tab lists the results of its calc's sheets, and of the workbook's sheets that take no input. When several read as the governing DCR, the one on the tab's own sheet is chosen.

> [!info]- The template tabs a project's workbook shows: those in use, the rest hidden (2026-12-08)
> A master holds marks for every template, for all projects; a project uses a few. Decided by the engineer ([[vault/decisions/2026-12-08-calcflow-template-tabs-in-use|2026-12-08-calcflow-template-tabs-in-use]]).
> - **The rule.** In a workbook tied to a model, a template's tab is shown when one of its marks is chosen at a beam end (Connection I or Connection J on 2 Beam ends), or when one of its marks is on 1 Connections and has no row on the tab yet (the tab waits for that row). Otherwise it is in the workbook, **hidden**, and its tab of beam ends with it. Every other tab is always shown.
> - **A workbook tied to a model:** its Start tab names a frame workbook or an `.anl`, or a model has been read for it. A workbook with no model shows every tab: the master, and one made with `master -From`.
> - **A hidden tab is a full tab:** what is typed on it is kept through every refresh, Check reads it, the calcs use it. In Excel: right-click a tab, Unhide.
> - **When the tabs change:** at a refresh (`ProjectBook.Sheets` with `project`; the rule is `ProjectBook.InUse`). The refresh says how many are shown and hidden (the `tabs` line, `ProjectBook.TabsLine`).
> - **Run all brings a tab up by itself:** a hidden tab whose template is now in use is one of the things its own refresh looks for (`ProjectBook.Drift`). It does not refresh to hide one: a tab that is shown and no longer in use, or one unhidden by hand, goes hidden at the next refresh that runs for any reason.
> - **Check** ends a line about a hidden tab with "(this tab is hidden: in Excel, right-click a tab and choose Unhide)". Its rules are unchanged: every mark on 1 Connections is still checked, in use or not.
> - **The Start tab's unit check** lists the tabs that are shown (a link cannot open a hidden tab).
> - **Right after Setup** the project's workbook has its template tabs hidden already: Setup writes it from the master the way a refresh writes a workbook ("The master workbook and Setup.cmd" below).
> - **A project made without a master** starts the same way: name a mark on 1 Connections, run Refresh or Run all, and its template's tab comes up for the mark's row. A workbook made before this follows the rule from its next refresh.
> - **What is typed per beam end** goes with the beam end's row, as before: a beam end that no longer calls the mark has no row at the next refresh.
> - **The writer and the reader** (`cs/Xlsx.cs`): `XOutSheet.Hidden` writes `state="hidden"` on the sheet in `workbook.xml`, and the workbook opens on the first sheet that is shown; `XSheet.Hidden` reads it.
> - **Not opened in Excel.** The written workbooks pass the Open XML check and open in LibreOffice.
> - Tests: `tests/TemplateTabs.Tests.ps1`; Setup's in `tests/Setup.Tests.ps1`.

> [!info]- The workbook by role: tabs shown by what they are for, rarely used columns folded, one line of help (2026-12-08)
> The first two parts of the cleanup the engineer chose from previews ([[vault/decisions/2026-12-08-calcflow-cleanup|2026-12-08-calcflow-cleanup]], Layout B). The tabs are called here by the names the fifth part gave them (see the section on names and looks).
> - **The order of the tabs is the order of the work:** 1 Connections, 2 Beam ends, 3 Load cases, then the set-up tabs (Setup Templates, Setup Results, Setup Sign maps), the template tabs with their beam-end tabs, Models, Help, and last the tool's own (`ProjectBook.ByRole`).
> - **Shown or hidden by role:**
>   - the tool's own tabs (Template Sheets, Template Cells, Lists) are always hidden: the tool reads them, a person rarely does;
>   - a workbook with no model (a master) holds 2 Beam ends and 3 Load cases hidden: they are filled from a model;
>   - a project holds the set-up tabs hidden when its Start tab says `Set-up tabs` = Hidden. Setup from a master writes Hidden, since that is set up in the master; any other new workbook starts as Shown, being set up in itself. A workbook saved before the setting was there shows them.
> - **Tab colours:** yellow for a tab the engineer fills in, teal for a set-up tab.
> - **Folded behind a `+`** (Excel's outline; a click opens it, and the next refresh closes it again):
>   - 2 Beam ends: Node I, Node J, Shape, Frames into I, Frames into J. Its columns were reordered so that these sit together: Connection I and J are columns H and I now. The group is open when a template's Source reads the framed-into member.
>   - Setup Templates: the advanced ones (Load table at, Load table columns, Max rows, Input cells, Left out cells, Result cells), and where the template is (ID, File, Sheet, Sha256, Beam ends tab), each a group of its own.
>   - Setup Results: Sheet, Cell, Label cell, Label, File.
>   - Models: Save the model as, Full path to paste, Folder. Open while `Write models` is Manual.
>   - A template's tab: the Source, Unit and Template value rows, and the columns of its table that the tool fills. Closed where the set-up tabs are hidden, open where the template is set up in the workbook itself.
> - **A folded column is a column like any other:** found by its heading, read, checked and kept.
> - **One line at the top of each tab** says what to do on it (`ProjectBook.Brief`). What the tab said there at length is on the `Help` tab, a row a tab, in short and in full. A tab on which no input was found still says so first.
> - **The writer** (`cs/Xlsx.cs`): `XOutSheet.GroupCols` and `GroupRows` write the outline level, the hidden state of a closed group, and the closed mark on the column after it or the row under it.
> - **Found while building:** the Start tab's settings table had a fixed number of rows, so a setting added in the middle pushed the last one out of the table and it read as blank. It now reaches the last setting written.
> - **Not opened in Excel.** LibreOffice shows the groups closed and the hidden tabs hidden; the written workbooks pass the Open XML check.
> - Tests: `tests/TemplateTabs.Tests.ps1`.

> [!info]- The tabs' names, four cell looks, one heading colour (2026-12-08)
> The fifth part of the cleanup ([[vault/decisions/2026-12-08-calcflow-cleanup|2026-12-08-calcflow-cleanup]]).
> - **The tabs are named for the work, in its order:**
>
>   | Before | Now |
>   |---|---|
>   | Connection Lib | `1 Connections` |
>   | Model Config | `2 Beam ends` |
>   | Load Cases | `3 Load cases` |
>   | Templates | `Setup Templates` |
>   | Outputs | `Setup Results` |
>   | Sign Maps | `Setup Sign maps` |
>
>   Unchanged: Start, a template's tab and its beam-end tab (`T002 ...`), Models, Help, and the tool's own (Template Sheets, Template Cells, Lists). Column headings are unchanged, and so are the tables' names inside the file.
> - **A workbook saved under the names from before is read as if it had today's** (`ProjectBook.Open`, used by every reader of the engineer's workbook): Check, Run all and Refresh work on it as it is, and the next refresh writes it under the new names with everything typed. Check and Run all say that the names are the old ones and that a refresh brings them over.
> - **The refresh step is called Refresh** in every note and message of the workbook (it was "Refresh config"); the menu's line for it is "Refresh the workbook".
> - **Four looks for a cell,** said in the Colours block of the Start tab:
>   - pale yellow: yours to fill. A key column that is typed (a connection's name on `1 Connections` and on a template's tab, a sign map's name) is yellow too; a key the tool writes (a beam, a load case, a template) stays plain bold;
>   - orange: still needed. It takes in what waited for a refresh (a connection whose template has no tab yet), since Run all refreshes by itself;
>   - grey: filled for you, nothing to type;
>   - red: does not fit.
> - **One heading colour** (`Palette.OneHeader`, a slate): what a column is for is said by its cells, not by the heading. The four heading colours stay in the tool's other workbooks (the template map, Model_Data.xlsx, the summary), which are not typed in.
> - **Not opened in Excel.** LibreOffice draws the looks; the written workbooks pass the Open XML check.
> - Tests: `tests/TemplateTabs.Tests.ps1` (a workbook under the old names), `tests/ProjectBook.Tests.ps1`.
> - **One word for it: connection** (2026-12-09). The notes beside the cells, the help lines, Check and the console said "mark"; all say "connection" now. `Node I` and `Node J` are shown on `2 Beam ends`. A table column's Source `Connection mark` reads `Connection name`; the old word in a saved workbook is still read.

> [!info]- What a refresh carries, and what it says it does not (2026-12-09)
> From the test users' review ([[vault/audits/calcflow-test-user-review|calcflow-test-user-review]]); the choices are the engineer's ([[vault/decisions/2026-12-09-calcflow-nothing-dropped-unsaid|2026-12-09-calcflow-nothing-dropped-unsaid]]). A refresh writes the workbook anew around its tables. Three things could go with that and nothing said; none does now.
> - **A cell given by hand follows its label** (`ProjectBook.FollowGiven`). An entry of `Input cells` or `Left out cells` is an address, and an address does not move when a row is put into the template. `Template Cells` keeps the label that sat beside each such cell at the last refresh; a cell that is left out and has nothing beside it is known by what it holds, on a row of kind `left out`. At a refresh each entry is held against that label:
>   - the same label is beside the cell: the entry stands;
>   - the label is in one other place, and the cell as far from it reads it as its own: the address is corrected on `Setup Templates`, and a note says from where to where. What was typed for it is under the same column;
>   - the label is nowhere, or in several places, or the cells of a range went different ways: the entry is set aside with a `?` before it. It is not used, its column is kept at the end of the tab with what was typed, and Check stops the template's calcs with a line on `Setup Templates` until the `?` is taken away.
>   - An entry with no label kept (nothing beside the cell; a workbook from before) has nothing to be held against and stands.
>   - **A result's cell is not followed:** Check stops on it by its label, as before.
> - **A row of `2 Beam ends` that is no beam of the model** (its number typed over, the model renumbered, the beam taken out), or a second row of a beam, is kept at the end of the tab while it holds a connection. Its number shows red (a beam number with no joint beside it), and Check stops on it until the connection is given to the right beam or the row cleared. A row with no connection goes, and what else it held is said.
> - **What is not in the refreshed workbook is listed apart** (`[lost ]`, `ProjectBook.NotCarried`): cells typed to the right of a tab's table, and a tab that is not the tool's. A column of the engineer's own inside a table is carried, as before.
>   - The refresh then ends "N thing(s) you had typed are NOT in it", names the copy from before that holds them, and exits with code 3.
>   - Run all stops on that, before anything is calculated; the next Run all carries on.
> - **Said, without stopping:** the values on a beam end's row when that beam end no longer calls a connection of the template (a deliberate change takes them with it).
> - **A column the template no longer has** is kept at the end while it holds a value, and now also while its Source reads the model: a Source set for a column is not lost with it.
> - **The closing line counts its own notes only,** and says none where there are none ("(0 note(s) above)" stood under notes of the step before).
> - Tests: `tests/Carry.Tests.ps1`, `tests/Refresh.Tests.ps1`.

> [!info]- Notes beside the cells, and what stays in view
> - **Notes (2026-11-25):** selecting a cell shows a note beside it: what the cell is and what is expected in it. Every column of every tab has one, on its heading too, and so have the Start tab's settings and the Source and Unit rows of a schedule tab. A schedule column's note names its template cell and the template's own value. They are the input messages of data validations, as in the pipe-review workbooks: a column with a drop-down carries its note on the drop-down (`cs/Hints.cs`).
> - **Frozen (2026-11-25):** every tab keeps its heading rows in view, and the leading columns that say what the row is: the template on Setup Templates, the mark on a schedule tab, the beam on 2 Beam ends, the case and its title on 3 Load cases, the member and its end in Model_Data.xlsx. At most four columns, and no wider together than leaves room to scroll.
> - **Excel's limits** for a note (a title of 32 characters, a text of 255, no cell under two validations) are kept by the writer and checked over every workbook the tests write (`XlsxCheck.Validations`).

> [!info]- Colours that follow the choices (2026-11-25)
> A cell changes colour as things are chosen on the tabs (conditional formats, `cs/Needs.cs`): what `check` says in words, said while the tab is filled in. The Start tab has the legend.
> - **Still needed** (orange since 2026-12-08; it was a stronger yellow than an input cell's own):
>   - 1 Connections: a mark with no template, a template with no mark, a mark with no row yet on its template's tab;
>   - a template's tab: the Unit of a column whose Source is a force or a moment; a value under a table column whose Source is Typed here, in a mark's row; the Connection cell of a row that has values and no mark;
>   - a tab of beam ends: a blank value in a beam end's row;
>   - Setup Templates: Max rows of a load table; for a table said only on this tab, its columns and the units of the forces it takes;
>   - Setup Results: the Use cells of a template a mark uses when none of its results has Use = Y; Expect of a health result in use;
>   - 3 Load cases: the Use column while no case is in use; Start: the templates folder.
> - **Filled for you** (grey; called "Not read" before 2026-12-08): in a mark's row, a column whose Source is the model's or the template's own value; on Setup Templates, the load table cells the tool writes where the template's tab shows the table.
> - **Waits for a refresh** (orange, the same look as still needed since 2026-12-08, with no legend line of its own): a mark whose template has no tab yet; a table column turned to Typed per beam end that the tab of beam ends does not have yet.
> - **Does not fit** (red): the same mark twice; a mark at a beam end that is not on 1 Connections; a mark on a template's tab that is not one of that template's; a template that is not on the Setup Templates tab.
> - **Not coloured:** a cell typed for a mark and left blank (blank keeps the template's own value, so nothing is missing); Frames into (whether it is needed depends on the template's columns, which a formula cannot follow); a mark used at no beam end.
> - **How they are written:** each rule is a formula for the first cell of its range. Another tab is reached through `INDIRECT` (a sheet named outright in such a formula is refused by Excel 2007 and kept elsewhere in the file by later versions), no array constant, 255 characters at most; the writer refuses a formula that breaks these, and `XlsxCheck.FormatRules` (in `excel-check` and over every workbook the tests write) reads them back.
> - **Checked:** LibreOffice calculates every rule's formula, in a finished project (none asks for anything) and in copies with things missing (each fires for the choice it watches), and shows the colours. Not seen in Excel.

> [!info]- A template's ID and short name; one calc per calc sheet (2026-11-30)
> - **ID and short name.** On Setup Templates each template has an `ID` (`T001`, `T002` ... in the order of the files and their sheets; a template added later takes the next number; a number is never changed or used again) and a `Short name` of the engineer's (it starts as the file's name, with the sheet's where the file has several calc sheets and both fit). The template's name, and so its tab, is both: `T012 Short name`, within Excel's 31 characters. That name is what 1 Connections picks and what Setup Results and Template Cells show, each row with its file beside it.
> - **Renaming.** Edit the Short name and run Refresh: the tab, its tab of beam ends and every row of 1 Connections and Setup Results that names the template are renamed, and what was typed is kept. A template is known again by its file and sheet, so the ID stays with it.
> - **A workbook from before:** at its next Refresh every template takes an ID and keeps the name it had as its short name; tabs and rows follow (one note says so).
> - **Why:** two template files with sheets of the same names gave tabs that differed by a trailing number, and nothing on Setup Results said which file a row was about.
> - **One calc per calc sheet.** A file's calcs come from which sheet reads which, also when a sheet has a load table: two sheets that do not read one another are two templates, each with its own inputs, load table and results. (A file with a load table used to be one calc: each of its tabs listed the results of every sheet, all in use, and carried the other sheets' typed inputs.) A saved workbook's result rows that belong to another calc sheet are taken off at the next Refresh, with a note. Linking a related sheet by hand is not built.
> - **A sheet named with a space at its end.** Sheet names are held without such spaces and a sheet is found by either name. Before, a load table on such a sheet was read and then lost (Load table at blank, the table's columns not on the tab).

> [!info]- A base plate workbook that writes a STAAD model (the four increments built; the fourth confirmed on a real output 2026-12-03)
> The decisions and the whole process are in [[vault/decisions/2026-11-30-calcflow-plate-models|2026-11-30-calcflow-plate-models]]. Built so far: such a workbook runs as an ordinary calc (2026-11-30), and the project lists its models and says what waits for each (2026-12-01).
> - **Its tab is the sheet with the table of forces.** A calc's load table is said on the Setup Templates row, at a cell of the row's own sheet. Where the table sits on a sheet that another sheet of the calc reads (the anchor checks, read by the sheet that sets up the model), that sheet is made the calc's main sheet, and the inputs of the others are carried on its tab. Only where no other calc reads the table's sheet.
> - **`Makes a model`** on Setup Templates (Y or blank): proposed as Y for a macro workbook with a sheet named for STAAD. Such a template:
>   - has to hold all its load rows in one copy, since the loads of its model are chosen inside the workbook from all of them: more rows than its table holds is refused by `check` (`MODEL_ROWS`), where an ordinary template runs in several fills;
>   - needs no result with Use = Y, and its filled-in copy is kept all the same (a calc with no check keeps its first copy).
> - **A workbook saved before** may hold the calc on another of its sheets (a template is known by its file and sheet). At Refresh that row becomes the calc's row on the sheet with the table: same ID and name, what was typed on its tab kept, its Loads and load table settings taken fresh. Where the calc already has a row and nothing was set up on the other (no mark, no row on its tab), the other is taken off Setup Templates. Both are said as notes.
> - **Where a model goes:** `FilledInCalcs\STD Models\<template>_<mark>.std`, the name of the mark's filled-in copy (until 2026-12-09 under a folder of the model's name; the models of a model before this one are in `FilledInCalcs\Earlier\<its name>\STD Models\`). STAAD writes the model's results beside it (`.anl`). The run makes the folder. Writing the `.std` is by hand, the template's macro asking where to save, unless `Write models` is Automatic (the next section).
> - **The `Models` tab** of the workbook, beside 1 Connections, is there when a template makes a model: a row per mark, with a link to its filled-in copy, the name to save the model under, that name's full path (worked out from where the workbook is, to paste into the macro's save box) and a link to the folder. Written by Refresh; a mark added since shows at the next one. Nothing on it is read back.
> - **What waits is said by every run**, also when no calc is due, and listed on the `Models` tab of the summary (`cs/Models.cs`):
>   - the `.std`: Missing, Out of date (the calc ran again after the model was written; judged against the time of the calc's last run, not the copy's file time, which opening the copy would change) or Up to date;
>   - the `.anl`: Missing, Out of date (the model was written again after its analysis) or Up to date;
>   - the next step in words: write the model from the copy, or run it in STAAD.
> - **A new revision of the frame model** with the mark's inputs unchanged carries the `.std` and `.anl` with the filled-in copy, each with the time it had.
> - **A template that makes a model but has no table of load rows** gives a calc, and a model, for each beam end: the summary lists each, and the workbook's tab says so on the mark's row.
> - **Running STAAD (2026-12-02).** The engine is run as Bentley's help gives it ("STAAD Engine Command Line Syntax"): `"<install>\STAAD\SProStaad\SProStaad.exe" STAAD "<model>.std" /s`, in the model's folder. It runs without the program's window and writes the `.anl` beside the model.
>   - **Which models:** the ones that are written and have no results yet, or results older than the model. A model that still waits for its macro is left, and said (with `Write models` = Automatic the run has written it first).
>   - **Start tab:** `Run STAAD` (Manual to start with, or Automatic), `STAAD program` (the engine's full path, or the installation's folder; blank: looked for under `Program Files\Bentley\Engineering`, the newest) and `STAAD options` (`/s`; `/h` runs hidden).
>   - **Manual:** the launcher `Run STAAD.cmd` (verb `staad`), with its step on the Start tab; both are there once a template makes a model. It works from the last Run calcs.
>   - **Automatic:** Run calcs does the same after the calcs, also when no calc is due. `calcs` hands the three settings to the run, which is a process of its own and does not read the workbook.
>   - **One model at a time,** each with 30 minutes (`-StaadSeconds`); a run that has not ended is stopped and said to have failed.
>   - **How a run ended** is read from the `.anl`: STAAD's closing line, and its lines of stars with ERROR or WARNING. The run says it, and the summary's `Models` tab has it in `STAAD says`, also for a model run by hand. Results that hold an error or do not reach their end keep the model on the list of what waits.
>   - **Not tried on a real STAAD:** whether this command runs on the engineer's version with no window to answer (a licence, a first run), and what the engine leaves behind on a model with errors. That is why the setting starts as Manual.
> - **The largest plate stresses (2026-12-02).** For a model whose results are up to date and end well, the largest of each is read from its `.anl` and listed in the summary:
>   - von Mises on the top face and on the bottom face; SMAX the largest, SMIN the smallest and TMAX the largest of both faces; MX, MY and MXY the largest in size, with its sign. Stresses in ksi, moments in kip-in per in, each with its element, its corner joint or the centre, and its load case. In each element's own axes, as STAAD prints them.
>   - **What a model prints is what is listed (2026-12-03):** the largest over the element centres (`PRINT ELEMENT STRESSES`), and apart from them the largest over the corners where the model prints those too (`PRINT ELEMENT JOINT STRESSES`). The two are never mixed in one figure: corner values are the higher ones.
>   - **Read by the original plate parser** of `scripts/lib`, not a new one ([[vault/arms/staad-plate-results|staad-plate-results]]): `AnlPlateReader` runs it over `PRINT ELEMENT STRESSES` and `PRINT ELEMENT JOINT STRESSES`. The command line loads the Pluto lib for it, as for the frame `.anl`.
>   - **Kept** in `calcflow\data\models\<model>.stress.csv` and read again only when the `.anl` is newer, or when the file was kept before the centres and corners were told apart.
>   - **In the design summary** (`Design_Summary_<date>.xlsx` since 2026-12-03, [[vault/calcflow/calcflow-calc-stage|calcflow-calc-stage]]; its Overview tab has the plate models' counts and largest von Mises): on the `Models` tab `Von Mises max, centre (ksi)`, `Von Mises max, corner (ksi)` (blank where that table is not printed), `Stress check` and `Stress note`; and a tab `Model stresses` with a row per model, point (`Centre` or `Corner`) and quantity. Nothing is compared with a limit: what each is held against is not settled.
>   - **`Stress check` (2026-12-03):** what was read from each stress table is held against the maxima STAAD prints under it ("MAXIMUM STRESSES AMONG SELECTED PLATES AND CASES"): "agrees with STAAD's own maxima (N tables)", "differs: see Stress note" (the note names the table and both values), or "STAAD printed no maxima". It checks the reading, not the plate.
>   - **A plate model whose results print no element stresses** lists none and has a note saying so. It does not wait (the engineer, 2026-12-03: what a model prints is what is reported). Before, it stayed on the list of what waits.
>   - **A model that cannot be read** (a joint or an element given twice in its input echo, an element on a joint that is not there) is said in words and waits (`Next step`).
>   - **Results with no shell elements at all** are a note (`Stress note`), and nothing waits: the model is no plate model. A model whose input echo is switched off reads the same, since every table is found by the command the file echoes.
>   - **What was read short of everything** is in `Stress note` too: records with no von Mises value, or with no principal stresses.
>   - **Confirmed on a real output (2026-12-03):** `scripts/lib/probes/plate-stress-probe.anl`, the probe run by the engineer in STAAD.Pro 2025. Its five tables read, and agree with STAAD's own maxima; the tests read it beside the file laid out by hand. Not yet seen: a real plate model's results through the summary on the engineer's machine.

> [!info]- The plate models written by the tool (Write models, 2026-12-07; never run in Excel)
> The third increment of [[vault/decisions/2026-12-03-calcflow-run-all|2026-12-03-calcflow-run-all]]. The template is not changed: its own macro is run on the mark's filled-in copy, and the windows it opens are answered.
> - **Start tab: `Write models`**, Manual to start with, or Automatic. Run calcs and Run all read it and hand it to the run (`-WriteModels`).
> - **Setup Templates tab: `Model macro`**, beside `Makes a model`: the macro's name, as `Module1.WriteModel` or `WriteModel`. Blank: the one macro that the workbook's buttons call (a drawn button's assigned macro; a command button's `<sheet>.<button>_Click`). Several different ones, or none: that model is not written, and its line says to name the macro here.
> - **When:** in the run, after the calcs and before STAAD, also when no calc is due. With `Run STAAD` = Automatic as well, a model is written and analysed in the same run.
> - **Which models:** those whose calc has run and whose `.std` is Missing or Out of date (the calc ran again after the model was written). A model that is up to date is not written again.
> - **How** (`stages/Write-Models.ps1`, `ModelWrite.ps1`): one model at a time, each in an Excel of its own that is visible, with macros and events on for that Excel only (every other stage keeps them off):
>   1. a `.std` that is there is set aside (`<name>.std.before`), so that the macro is not asked whether to replace it;
>   2. the filled-in copy is opened read-only, the sheet of the macro's button is shown, and the macro is run;
>   3. the watcher (below) answers the macro's windows;
>   4. the copy is closed without saving, and that Excel is closed.
> - **Either written or as it was.** When the macro has ended and the `.std` is there and not empty, the one set aside is deleted. Otherwise what was written is removed and the one set aside is put back: the model keeps waiting, with its manual step, and the run ends with exit code 1. The other models, and STAAD, go on.
> - **The watcher** (`MacroWatcher`, `cs/Win32.cs`) looks only at the windows of that one Excel, and only at those that were not there before the macro started:
>   - **a dialog with a box to type in** (the Save As window): the model's full path is put in the box and the dialog's default button is pressed, once. The button is pressed only when the box then holds that path, and only a window opened after the macro was started is typed into (one that asks for something while the workbook opens is not answered);
>   - **a dialog with one button and no box** (the message that it saved): its text is logged and the button is pressed;
>   - **anything else is not guessed at:** a second file window; a message with several buttons (a question, a VBA error); a form of the workbook's own, or of Office; a window still there 20 seconds after its button was pressed; a macro that has not ended after 5 minutes (`-ModelSeconds`). That Excel is stopped, and the model's line says which window it was.
>   - A dialog is judged once its controls have not changed for half a second (a file window fills itself in after it shows), and one that is not understood is given 4 seconds first.
>   - The watcher never waits on Excel: titles are read without a message, texts with a time limit, and a button is pressed by posting the dialog the command its button would send.
> - **The log:** `calcflow\data\models\<template>_<mark>.macro.log`, written for every model, written or not: the Excel version, the macro and why it was chosen, every window seen with its text and what was pressed, and any file that appeared in the model's folder under another name. A failed model's line in the run gives the reason and this file.
> - **A machine without Excel:** the setting is said as a note, and the models are left to be written by hand.
> - **Tested** with a made-up program in place of Excel and the macro (`-ModelWriter`; `tests/WriteModels.Tests.ps1`): which models are due, the order (calcs, models, STAAD), a model that fails left as it was, the logs, the two settings, and the choice of macro on made-up workbook objects. A test of the watcher on a made-up Save As window and message is there for Windows, run on request (`CALCFLOW_UI_TESTS=1`): it opens real windows for a few seconds.
> - **Never run:** the stage, the watcher and a macro's windows, in Excel. Not known:
>   - whether macros may run under automation on the engineer's machine;
>   - which Save As window the macro opens (the watcher expects a standard dialog), and whether its name box takes a full path typed this way;
>   - whether the macro needs more than its sheet shown.
>
>   A first try may fail. The model is then as it was, and the `.macro.log` says what the macro showed.

> [!info]- What the first plate templates showed (2026-12-01)
> Four things the engineer's own templates brought out, each changed on their word.
> - **A label is never read from a hidden row or column.** The search for a cell's label (to its left, else above) and for a result's label used to cross hidden columns and take the first text there. A hidden row or column is now neither read nor counted in how far the search reaches, so the label the engineer sees is found past a run of hidden columns.
>   - **A saved workbook:** the column takes its right name at the next Refresh and keeps what was typed. A column is known by its cell (Template Cells) where its heading no longer matches; a note says which was renamed.
> - **The results of a table the tool writes are found further along its rows.** The search along the table's first row went on until three columns in a row held no formula, so ratios past the table's typed columns were missed (and every formula on those rows is left to that search). Now a hidden column and a cell with the input fill are no gap, ten other columns in a row end it, and it reaches 60 columns the engineer can see.
> - **A cell with the input fill that holds a formula is offered, greyed.** It has a column on the template's tab whose Source starts as `Template's own value`: nothing is written and the formula stays.
>   - Turned to `Typed here`, the mark's value takes the formula's place in the filled-in copy. `check` says so once, as a warning (`INPUT_OVER_FORMULA`, with the formula); a blank cell on the mark's row still keeps the template's own.
>   - Template Cells holds the cell's formula (column `Formula`), which is how the tool knows such a column. `Input cells` takes such a cell too.
>   - Not offered: an array's formula; a formula along the rows of a table the tool writes (a result of the row); any of them on a sheet with more than 20 (a table of formulas in the input fill).
>   - The copy stays sound where the cell is the first of a formula filled down: the cells that pointed at it are given the formula in full.
> - **A column deleted from a template's tab stays deleted.** A template's line of instructions with a shaded sample cell is read as an input: nothing in the file tells it from one. Delete its column on the tab; Refresh then lists its cell in `Left out cells` on Setup Templates and does not bring it back. Clearing the cell from that list does.
>   - Only where every heading on the tab is one the tool wrote: a heading that was changed is not a deleted column, and the note says so. (A heading set right by hand, to what the template says for that cell, is the same column: nothing is said.)
>   - Not for a column of the template's table (its place in the table is fixed; `Template's own value` leaves it alone), nor on a tab of beam ends.

> [!info]- A table's title, and results far along its rows (2026-12-02)
> From the engineer's next pass over their templates, changed on their word.
> - **A table typed in one cell is known by its title** (`TemplateMap.Title`): what the template calls the block as a whole, over its column headings. Before, only a cell merged across several columns, right above the first column's heading, was taken, and a table was otherwise named by its headings. Now the title is:
>   - a cell merged over several columns, above any of the block's columns, also with one blank row between;
>   - else the one text in the row above the headings (a title typed in one cell and left to run on). A row with several texts is another row of headings, and a sentence is an instruction: neither is a title.
> - **Its name on the tab:** the title. With the headings after it (`Title: x (in), y (in)`) where the title also covers other cells to fill (the block is one part of what it names), and for a list of one column. With no title, the headings joined, as before.
> - **The cell's note says the table's columns,** so the order of the values typed in the cell is still said (as far as a note's 255 characters go).
> - **Its label is the title too** (2026-12-02, the engineer's word after seeing the first change): Label cell and Label on Template Cells are the title's cell and text, where they were the first column's heading. `check` guards every cell of the block by it. A table with no title keeps its first column's heading.
> - **A saved workbook:** the column takes its new name at Refresh and keeps the table typed under it (known by its cell).
> - **The results of a table the tool writes are found however far along its rows.** The search stopped 60 columns from the table; a sheet of sub-tables side by side has its ratios two hundred columns away. It now ends only after ten columns in a row with no formula (a hidden column and a cell to type are no gap). Every formula column is offered on Setup Results; the ones that read as a ratio start with Use = Y.
> - **Sub-tables with the same headings** (each has a "Ratio") are told apart by the title over the heading (`Breakout: Ratio`), and by the cell only where that still repeats. Rows already on Setup Results keep their names.

> [!info]- The templates' drop-downs on the tabs (2026-12-02)
> A cell with a drop-down in its template has the same drop-down on the template's tab. Before, only a list typed into the validation itself, and under 250 characters, was carried; a list taken from a range was copied as the text of its reference, and a validation Excel keeps in the sheet's extension block was not matched to its cell.
> - **The choices are read as values** (`TemplateBook.ListOf`): a list typed into the validation; a range of cells, on the sheet or another one; a defined name that is a range; `INDIRECT` of a text typed in the formula. Blanks and repeats are left out.
> - **A list worked out from other cells** (`INDIRECT` of a cell, `OFFSET` ...) changes with another input of the same mark, so its column has no drop-down: the cell's note says what the list depends on and gives the choices as the template stands. (The engineer's choice, over offering the list as it stands.)
> - **Where the drop-down is:** on the rows of the marks, for a column typed per mark; for a column of the template's table, on the template's tab (it counts when its Source is `Typed here`) and on the tab of beam ends.
> - **How it is written:** typed into the validation where it fits what Excel takes there (255 characters, no comma or quote in a choice). Any other list is a column of the **`Lists` tab**, the last of the workbook, which the validation points at; the same list is written once. The tab is the tool's: written again at every Refresh, read by nothing but the drop-downs, and only there when a list needs it.
> - **Still advisory:** a value not in the list can be typed, and a blank keeps the template's own value.
> - Template Cells shows the choices in `List`.

> [!info]- A label the template works out (2026-11-30)
> In some templates the label of a result is itself a formula: the heading over a column of ratios names the failure mode that governs for the section typed. What it reads changes with the inputs, so it can neither name the result nor guard it by its text.
> - **Guard:** such a label is guarded by its formula, written `formula: IF(...)` in the Label column of Setup Results (the words in front keep Excel from taking it for a formula). `check` compares the formula in the template, so a template saved again while it shows another failure mode still passes, and a heading whose formula changed is refused (`GUARD_MOVED`). A label that is typed is guarded by its text, as before. Only results: the label of an input is typed.
> - **Name:** the result is called by the fixed text over or beside the label (a heading merged over the columns, the row's title), else by its cell (`Result K31`). Two results of one table under one fixed heading are told apart by their cells (`Interaction ratios (C6)`), since two results of one name are read as one check. The summary column is the engineer's to name, in Check.
> - **Finding results:** a text a formula works out counts as the label of the result beside it, and is never offered as a result itself (unless it says OK / NG). Whether a column of a table is a ratio is still read from the words of its headings, the worked-out one as it was saved included, and it has to hold a number.
> - **A workbook made before:** Refresh moves a saved Setup Results row to the formula guard and the fixed name, renames its Check where that was still the old name, and says so.
> - **What the label reads in each calc** is read back with the results: for each result in use whose label is calculated, one more result `Mode at <sheet>!<cell>` (written by `check`, not listed on Setup Results). It is in every row of `calcflow\data\results\<calc>__s<step>.csv`; each check of `.checks.csv` has the `Mode` of its governing row; and the summary shows the `Governing Mode` beside the governing check, on Connections and Calcs. Results stay grouped by the template's column, whatever the column reads.

> [!info]- Headings, and Excel's rules for a table
> Every tab's rows are an Excel table, and a schedule tab's headings are the template's own labels. Excel has rules for a table's headings that LibreOffice and the Open XML schema check do not apply. A workbook that breaks one opens in Excel with "Repaired Records: Table from /xl/tables/tableN.xml part (Table)".
> - **The rules:** a heading is text, on one line, of 255 characters at most, the same in its cell and in the table part, and no two headings of a table are alike.
> - **What the tool does (2026-11-25):** a label is put on one line with single spaces; one over 255 characters (a note beside an input) is cut and ends in ` ...`; two that are alike get the cell in brackets on the second (`D (in) [B15]`). Alike is taken widely, since Excel's comparison is not written down: letter case, spacing, and the forms of a character that look the same (the ohm sign and omega, a superscript 2 and 2). The writer puts every table's heading cells right and refuses two alike (`Xlsx.TableHeading`, `Xlsx.Headings`).
> - **The check:** `cs/XlsxCheck.cs` reads a written workbook's tables against these rules. The tests run it over every workbook they write, beside the schema validator and the LibreOffice open check.
> - **For a workbook Excel repaired:** `CalcFlow.ps1 excel-check -Workbook <it, as written>` lists what in its tables breaks a rule. With `-Repaired <the copy saved from Excel after the repair>` it also lists what Excel changed, heading by heading, which names the rule when the check itself finds nothing.
> - **Not seen in Excel here:** the first report came from the production machine, with templates this repo does not hold. A heading over 255 characters is the one way found to make the tool write such a table.

> [!info]- Forces: member end forces, or the support reaction
> The Setup Templates tab's **Forces** column says what a template is given, per template, from a list of two.
> - **Member end forces** (the start value): the printed end forces of the beam end the mark sits at.
> - **Support reaction:** the printed reaction at that beam end's joint. It is for an anchorage where more than the column lands on the base (a brace), since the column's own end forces leave the other members out.
> - **Same axes, same sign map.** The reaction is given in the axes of the beam end the mark sits at (x along the member away from the joint, y the member's local y, z = x cross y) and taken as a force on the member, like an end force. Where a column stands alone on its support the two are the same numbers. On the probe's real `.anl` they agree to the printed digit; at its braced bases the moments agree and the forces differ by the brace.
> - **Units:** reactions printed in other units than the member forces are converted.
> - **Refused, with the reason:** the joint is not a support; a load case in use has no printed reaction (print the reactions under the same `LOAD LIST` as the member forces).
> - **In the files:** the step's Slot is `reaction` in the generated library text, and each row of `plan\demands.csv` says `support reaction at joint N`.
> - A blank cell, or a workbook made before the column existed, means Member end forces. `refresh` adds the column.

> [!info]- A template that takes a table of load rows
> Some templates take a table: one row per beam end and case, with the beam, the node and the case beside the forces. Such a template is **one calc per mark**: the mark's copy lists every beam end that calls the mark on 2 Beam ends, and no other.
> - **Found by `new` / `refresh`:** a header row with three or more force names (Fx to Mz, with or without a unit) in adjacent columns, over cells that are typed. Forces a template calculates for itself (per bolt, per weld segment) and single labelled inputs (`Fx | value | Fy | value`) are not a load table.
> - **On the Setup Templates tab:** `Load table at` (its first cell), `Load table columns` in order (Beam, Node, LC, LC title, Fx to Mz, Section, Connection, Mark, or `-` for a column to leave alone), `Max rows`, `Force unit`, `Moment unit`. All of it can be typed or corrected by hand.
> - **On the template's own tab (2026-11-25):** where the table was found in the template, its columns are shown there and the tab's Source and Unit rows are what `check` reads; the columns and units on Setup Templates repeat them. A table given by hand on Setup Templates (one the tool did not find) is read from Setup Templates, as before. A workbook saved before the tab showed the table gets the columns at its next Refresh, as its Setup Templates row had them.
> - **Rows:** each beam end gives its own rows: every case in use (Loads = All cases), or its own envelope (Loads = Envelope). Rows the table does not need are emptied, so a template's sample rows never stay in a record. More rows than `Max rows` are calculated in several fills of the template.
> - **Results beside the table:** on Setup Results, `Per row` = Y and the first cell of the result's column. Each beam end is reported with the largest of its own rows.
> - **The schedule tab** of such a template carries the inputs of all its sheets (the table's sheet first, the others as `Sheet: label`).
> - **An Excel data table** (What-If) is not calculated row by row by LibreOffice: every row gets the same value. A template built on one is refused under the LibreOffice engine and needs Excel.

> [!info]- Input cells, Result cells, and a block typed as one table
> Harvest guesses a template's inputs: unlocked or validated cells and constants a formula reads. It leaves out a grid of numbers (anchor coordinates, a bolt pattern). Where the guess is not what is wanted, the cells are given by hand on the Setup Templates tab, and `refresh` rebuilds the tab from them:
> - **Input cells:** `B4, B6:B9, Sheet2!C3`. A range is its cells, each a column. A name before `=` names the column (`Edge = B7`); otherwise the label left of the cell, or above it, does. The list replaces what harvest found; start it with the word `also` to add to it instead (`also Anchors = table B37:D44`).
> - **A block as one table:** `Anchors = table A5:B10`. The block is one column, and a mark's cell holds the whole table: rows separated by `;` (or a line break in the cell), values by `,`, for example `2, 2; 2, 10; 10, 2; 10, 10`. The rows the mark does not give are emptied, so a mark with four anchors in a block of twelve leaves eight empty rows. A table too long or of another width is said by check.
> - **Result cells:** `E1, E3` or `Uplift = E7`. Each becomes a row of Setup Results with Use = Y. A cell harvest reads as a ratio is a dcr; another is a `value` (reported as it is): set its Kind on Setup Results where it is a ratio.
> - A cell that holds a formula is refused as an input. A template sheet harvest gave no tab can be added as a Setup Templates row by hand (Template, File, Sheet, Input cells).

> [!info]- Refresh, and what changed
> A saved workbook is the engineer's and only Excel writes it, with one exception that is asked for: **Refresh** (Start, "When needed"; `Refresh config.cmd`; `CalcFlow.ps1 refresh -Workbook`).
> - **When:** a template was added to the folder or changed; the model has new beams or load cases; Input cells or Result cells were given. `post-process` and `check` say so, as notes, when it is due: a template file the Setup Templates tab does not list, one whose content changed (by its SHA-256), one that is gone; beams and load cases the tabs lack; given cells that are not columns yet.
> - **What it does:** the workbook is written again around the model (the last post-process) and the templates folder as they are now, and everything filled in is carried over:
>   - a template is known again by its file and sheet, and keeps its name, its Setup Templates settings and its schedule tab;
>   - a schedule column is known by its heading: its Source, its Unit and every mark's value follow it, also when the template's cell moved;
>   - a beam by its number (its connections, Frames into, comment), a load case by its number (Use, Load sets), a result by its template, sheet and cell;
>   - 1 Connections, Setup Sign maps and the settings as they are; a column of the engineer's own on a tab stays.
> - **What it says:** each new template, beam and load case; a beam that is no longer in the model (with the connections it had); a schedule column the template no longer has (kept at the end of the tab with its values, to be moved by hand); a template whose file is gone (its tab is kept as it was); a tab that is not one of CalcFlow's (not carried over).
> - **Nothing is lost:** the workbook as it was is kept beside it, `CalcFlow (before refresh <date>).xlsx`.
> - **Excel must have closed the workbook.** The step is started from inside it, so it waits: "save it and close it now", then it refreshes and opens the workbook again. `-NoWait` refuses instead.

> [!info]- Check and Run calcs
> - **`check -Workbook <CalcFlow.xlsx>`** (the Check link) reads the saved tabs and the current model, and lists what to fix by tab, in plain words: a mark with no row on its template's tab, a force column with no unit, a connection that is not on 1 Connections, a heading that was changed, a beam that is not in the model.
> - The tabs are expanded into the calc library's eight tables as text and a register, under `<workbook folder>\calcflow\generated\` (both generated; the planner, the run and the summary take them as before):
>   - a mark is a Type with one step on its template;
>   - a typed column is an optional `param:` input, and a typed cell a Params row of its mark;
>   - a sourced column is a `load:`, `case:` or `pkg:` input;
>   - every member end of the model is a register row, the ones with a connection carrying its mark.
> - Then the planner runs and writes `calcflow\plan`. Tabs are read by their cells, so a row typed below a table counts even where Excel did not grow the table over it. A template no mark uses is left alone.
> - **`calcs -Workbook`** (the Run calcs link) is check, then `run` and `summary` on that plan ([[vault/calcflow/calcflow-calc-stage|calcflow-calc-stage]]).
> - **Not yet:** section dimensions looked up from the shape (typed for now); a check that the model's member forces were printed for every case in use.

> [!info]- Run all: every step that is due, from the frame workbook to the summary (2026-12-03)
> One launcher for the whole chain, decided in [[vault/decisions/2026-12-03-calcflow-run-all|2026-12-03-calcflow-run-all]]. The rules of what is due are `scripts/calcflow/cs/Flow.cs`; the verb is `CalcFlow.ps1 all -Workbook <CalcFlow.xlsx>`.
> - **On Start:** `Run all` is the first link, above the steps (`Run all.cmd`), and `Frame workbook` is the first setting: the frame workbook the model is kept in ([[vault/arms/frame-workbook|frame-workbook]]), a file name beside `CalcFlow.xlsx` or a full path. Blank: Run all starts from the `Anl file`.
> - **What it does, each step only when it is due.** A line starting `all` says each step before it is done, or that it is not due and why:
>   1. **The STAAD model.** `scripts\frame\Build-Frame.ps1 -In <frame workbook> -Out <base> -Std`, as a process of its own, when the workbook's bytes differ from those the `.std` was written from, or the `.std` is not there (the runner's `<base>.build.json` says both). `<base>` is the name the workbook's own `- std.cmd` launcher writes, so both write the same file. A `.std` that would come out the same is left as it is and keeps its time.
>      - **A `.std` that is there is written over only on a yes, every time** (the engineer, 2026-12-07). The runner works out the new file and, when it would differ, writes nothing and says a yes is needed; Run all asks in its window and, on a yes, runs it again. A no stops the run there ("waits for you", exit code 0). `-OverwriteModel` says yes beforehand; with no window to ask in (a script) the run stops there too and says so.
>      - **A model the tool did not write itself** (the one the workbook was read from; one edited in STAAD since) is kept first as `<name> (before <date time>).std`. Setup does not take such a copy for the project's model (`Flow.IsKeptCopy`).
>      - Nothing is asked when the workbook was only saved again: the runner knows the model the `.std` on disk was read into, or written as, and leaves the file alone while the workbook holds that model.
>   2. **What it prints,** read from the `.std` after its analysis command: member forces in the members' own axes, and support reactions when a template some mark uses takes them (`PRINT ANALYSIS RESULTS` counts as both). What is missing stops the run before STAAD, with the row to add on the frame workbook's `STAAD run` sheet (Action `PRINT`, Text `PRINT MEMBER FORCES ALL` or `PRINT SUPPORT REACTIONS`). The frame runner writes these prints itself only for a workbook with no rows on that sheet.
>   3. **STAAD,** when `<base>.anl` is missing or older than the `.std`: the engine command of the plate models, with the Start tab's `STAAD program` and `STAAD options`. Results that are there are read for how they ended; results with an error stop the run.
>   4. **The results read** (`post-process -NoOpen`), when the `.anl` is not the one read last (its SHA-256 against the package's).
>   5. **Refresh** (`refresh -NoOpen`), when the model or the templates differ from the workbook (what `post-process` and `check` say as notes). What a refresh did not settle is remembered (`calcflow\data\flow-left.txt`), so the same notes do not start a refresh on every run.
>   6. **The stop for the engineer:** while no beam end has a connection on 2 Beam ends, the run ends there (exit code 0), says what to fill in, and opens the workbook.
>   7. **Check and Run calcs** (`calcs`), with the models' STAAD and the summary as before.
> - **What stops it** (exit code 1): the frame runner refusing the model; missing prints; STAAD not found, not ending, writing no results, or ending with errors; the reader's errors; things to fix in the workbook.
> - **STAAD's engine** is the Start tab's `STAAD program`; blank, the environment variable `PLUTO_STAAD` (the frame workbook's own Run STAAD launcher reads it, [[vault/arms/staad-run|staad-run]]); else where STAAD installs. The same holds for the plate models now.
> - **A STAAD run that leaves the old results as they were** is said to have written none (`Staad` in `cs/Models.cs`, and `StaadEngine` on `pipestress`): a model that did not change keeps its time, so results newer than it can be an earlier run's.
> - **The frame workbook open in Excel** is read as it was last saved, and the run says so.
> - **Tested** (`tests/Flow.Tests.ps1`) on a made-up portal frame in a temporary folder outside the repo, with a made-up program for the engine that writes the fixture's `.anl`: the first run stops for the connections; the second runs the calcs and does none of the earlier steps again; a third finds nothing due; a workbook saved again with the same model runs no STAAD; a model with no member-force print stops before STAAD; an edited `.std` is not written over; results with an error stop the run. **Not run** in Windows PowerShell 5.1, with Excel or with STAAD.
> - **A run that leaves models waiting is not said to be done (2026-12-07).** The user's first run read as if the plate models had been written: the line said "N model(s) are written from these calcs". Writing a model is still theirs, with the template's macro. The line now says so ("N calc(s) make a STAAD model, which you write with the template's macro (the tool does not)"), and Run all ends on "waits for you: N STAAD model(s) are not written or not analysed yet" in place of "done".
> - **Not built yet:** the plate model's `.std` written through the template's macro.

> [!info]- The master workbook and Setup.cmd: a project set up from what every project shares (2026-12-07)
> Increment 2 of [[vault/decisions/2026-12-03-calcflow-run-all|2026-12-03-calcflow-run-all]]. What does not depend on a model (the Setup Templates and Setup Results tabs, the connection marks and their inputs, the settings) is set up once, in a master, and each project starts as a copy of it.
> - **`CalcFlow.ps1 master -Out <central folder> -Templates <templates folder>`**, typed once: writes the master, a `CalcFlow.xlsx` with no model, its launchers, and **`Setup.cmd`** beside it. `Setup.cmd` holds the paths of the tool, the master and the templates folder.
>   - The master is kept current by its own Refresh (a workbook with no model refreshes: its template tabs follow the templates folder, what is typed is kept).
>   - Run on a master that is there, `master` keeps it and writes `Setup.cmd` and the launchers again (a repo that moved).
> - **A master from a project's workbook: `master -Out <central folder> -From <a project's CalcFlow.xlsx>`** (the engineer, 2026-12-07: what is already set up in a project should not be typed again). The master is that workbook as it was last saved, **without its model** (`EngineerWorkbook.MasterFrom`; `ProjectBook.Sheets` with `withoutModel`):
>   - **carried:** the Setup Templates, Template Cells and Setup Results tabs, the marks on 1 Connections and their rows on the template tabs, the sign maps, the settings;
>   - **left behind, and said:** the beams of 2 Beam ends with the connection at each end, the values typed per beam end, the load cases. They are kept by beam and case number, so they would land on the same-numbered beams of another model. For that reason a project's workbook is never to be copied in as the master by hand;
>   - **cleared:** `Frame workbook` and `Anl file`;
>   - the templates folder and the input fill are the project's unless `-Templates` gives another; the templates are read again where the folder is there, as in a refresh;
>   - the project's workbook is not changed, and a master that is there is not written over.
> - **A project:** copy `Setup.cmd` into its folder and double-click it. It runs `CalcFlow.ps1 setup -Out <the folder> -Master <the master> -Templates <the folder>`, which writes over nothing that is there:
>   1. **The frame workbook.** The one in the folder is taken as it is. None there: it is **written from the STAAD model (`.std`) that is in the folder** (`Build-Frame.ps1 -In <the .std> -Xlsx`), with its five launchers. The engineer starts a project from an initial `.std` (2026-12-07); the blank workbook of the first build is gone.
>      - **The workbook takes the model's own name** (the engineer, 2026-12-07; first built as `<name>_std.xlsx`): `<name>.std` gives `<name>.xlsx`, spaces kept, whose `.std` is the model itself. Right after Setup the two are one model, so the first Run all writes nothing and runs STAAD on the model as it was left; from the first change in the workbook on, Run all asks before it writes the `.std` (above). A project set up before, with `_std` names, runs as it did.
>      - **A model made in STAAD** holds things the frame workbook did not carry; since 2026-12-07 it takes seven kinds of them, each said in a note ("A first real model made in STAAD" in [[vault/format/frame-to-staad|frame-to-staad]]). The `.std` the workbook writes is its own writing of the same model: its own order, loads as reference loads called up by the numbered loads.
>      - **The model's comments and its job information come back in that file** (2026-12-07): each comment above the line of the item it stood before, as it was, carried unseen through the frame workbook ("The comments of a model" in [[vault/format/frame-to-staad|frame-to-staad]]). The frame workbook's Start tab is headed "Frame model workbook" (it said "SAP2000 frame model workbook").
>      - What the frame workbook cannot take from the model stops Setup, with the runner's own lines.
>      - Several frame workbooks, several `.std`, or neither: Setup stops, says which, and sets nothing up.
>      - **A folder that is set up already, whose frame workbook is gone** (deleted, to be made again from a new model; 2026-12-09, [[vault/decisions/2026-12-09-calcflow-setup-again|2026-12-09-calcflow-setup-again]]): the name on `CalcFlow.xlsx`'s Start tab is not taken on trust. The frame workbook is found or written as above, Setup says the named one was not there, and where the new one has another name the one cell on Start follows (the workbook as it was is kept in `calcflow\backups`). With two `.std` it stops and says which was the model of the workbook that is gone.
>      - A frame workbook is told by its sheets (`Flow.IsFrameWorkbook`); `CalcFlow.xlsx`, `Model_Data.xlsx` and their copies are not looked at.
>   2. **`CalcFlow.xlsx`.** Written from the master as it is saved at that moment (read also while Excel has it open), with `Frame workbook` typed in on Start (`EngineerWorkbook.CopyFromMaster`). The master is not changed, and **later changes to it do not reach the project**. **Since 2026-12-08 it is written the way a refresh writes a workbook** (through `ProjectBook.Sheets`, the templates folder not read), not copied byte for byte, so that the one rule for the template tabs applies from the start: they are hidden, none being in use yet. Every tab and cell of the master comes across, with its drop-downs and cell notes (tested cell for cell). What a refresh does not keep is left behind at Setup, where it used to go at the first Run all: a column width changed by hand, and a tab that is not CalcFlow's, which is said. A `CalcFlow.xlsx` that is there is kept; if its `Frame workbook` is blank, Setup says what to type.
>   3. **The launcher:** `CalcFlow.cmd`, the menu (2026-12-08; six launchers before, and the frame workbook's five). The frame workbook Setup writes gets none of its own: its Start sheet's link opens the menu. One brought into the folder keeps what it came with.
>   4. **What to do next,** in three lines: finish the model in the frame workbook, Run all, choose the connections.
> - **Then Run all** does the rest: the first run reads the model, refreshes the workbook (2 Beam ends and 3 Load cases filled from the model, the master's marks kept) and stops for the connections at the beam ends.
> - **A project from a master runs to the end (2026-12-07).** A master lists a template's inputs as any workbook does: `Typed here`, or `Typed per beam end`; no Source starts differently in a master (the engineer's word). What is typed per mark comes with the master. What is typed per beam end waits for the project's model:
>   - once a mark is chosen at beam ends on 2 Beam ends, **Run all's own refresh lists those beam ends** on the template's tab of beam ends. Before this, the run stopped at Check, which said to run Refresh by hand, and the next run stopped there again;
>   - the run then **waits once** for their rows (exit code 0, the tab and the columns named): no calc is run on rows nobody could fill in yet;
>   - the next run goes on with what is there. A cell left blank leaves the template's cell empty, and Check says so, as before.
>   - The refresh also runs by itself for the other things Check answers with "run Refresh": a mark whose template has no tab yet, and a column typed per beam end that the tab of beam ends does not hold (`ProjectBook.Drift`; `ProjectBook.BlankEndCells` for what the refresh listed).
> - **With no master** (`setup -Out <folder> -Templates <folder>`): the workbook is made from the templates folder, as `new` makes it, with `Frame workbook` set.
> - **Refused, with what to do:** Setup run in the master's own folder; a master that is not there any more; neither a master nor a templates folder given.
> - **The folder is tried first (2026-12-07).** `master`, `setup` and `new` make a small file in their output folder and remove it, before the templates or the model are read (`SharedFile.CannotWriteIn`, as a workbook's own temp file is made). A folder the system will not let the tool write in stops the run there, with exit code 2:
>   - the line says the folder and the system's own words;
>   - for "Could not find file ...tmp" it adds that nothing is missing, that this is the answer Windows gives for a folder that programs are kept from changing when the program is not on its list (one known cause; it may have another), and to give another folder or have PowerShell allowed to write in that one; a path that is too long, and a folder without the right to write, have their own lines;
>   - a workbook, a record or a text written later into such a folder says the same (`SharedFile.Refused`), in place of an error about a temp file.
>
>   Why: the engineer's first `master -From` read every template and then stopped on "Could not find file `<folder>\~pr-....tmp`", the temp file a workbook is written under before it takes its name. The same command into another folder works. What kept that one folder from being written in is not known.
> - **Tested** (`tests/Setup.Tests.ps1`, in a temporary folder outside the repo): the master and its `Setup.cmd`; a refresh of a workbook with no model; a folder with the project's `.std` (the workbook written from it, the model untouched through Run all); a folder with neither, and one with two models; a folder with its frame workbook and no launchers; the marks of the master through the project's first model with Run all; two frame workbooks; no master; a master made from a project's workbook, and a project from it on a model with the same beam numbers (no beam end gets a connection). **Not run** in Windows PowerShell 5.1 or from a real `Setup.cmd`: the `.cmd` itself is only read back as text here.

> [!info]- A bar for each long step (2026-12-01)
> Refresh and Run calcs said nothing while they worked through a library of templates. Each long step now has a bar in the look of the `.anl` reader's: a title, then one line written again in place, and the time it took.
> ```
> Reading the templates
> [##########------------------------------] 34/133 (25.6%) ETA:0:42  <the file being read>
> ```
> - **The steps:** `new` and Refresh: Reading the templates, Setting up the tabs, Writing the workbook. Check and Run calcs: Checking the template files, Reading the workbook's tabs, Planning the calcs; then Running the calcs.
> - **Running the calcs** counts the workbooks read back. While Excel calculates a batch the bar follows it a workbook at a time (the stage's heartbeat already says which one it is on); LibreOffice calculates a batch in one call, so there the bar moves a batch at a time.
> - **The line of each calc stays**, printed above the bar.
> - **Only on a console.** Where the output goes to a file or another program, nothing of a bar is printed and every line is as before. `CALCFLOW_PROGRESS=0` turns the bars off, `1` on whatever the output is.
> - **How:** `cs/Progress.cs`. A bar has a key, so a loop that several commands share (the workbook writer) moves only the bar begun for it. It is its own class because the reader's `ProgressBar` is in the Pluto lib, which these commands do not load.
> - **Not seen yet:** the bars in Windows' console, and in the run step, which is a child process of Run calcs: it draws only if it has the console.

> [!info]- post-process and Model_Data.xlsx
> `post-process -Workbook <CalcFlow.xlsx> [-Anl <file>] [-NoOpen]`:
> 1. The `.anl` is `-Anl`, else the workbook's `Anl file` setting, else the file dialog.
> 2. The frame reader reads it ([[vault/calcflow/calcflow-staad-frame-reader|calcflow-staad-frame-reader]]). Errors are listed and nothing is written (exit 1).
> 3. The analysis package goes to `<workbook folder>\calcflow\package\<anl name>\`.
> 4. `Model_Data.xlsx` is written beside the workbook and opened. It is generated: every run writes it again. When it is open in Excel, the run writes `Model_Data_2.xlsx` and says so.
>
> | Tab | Rows |
> |---|---|
> | About | the source file, units, counts; **every output command of the file with the load list it ran under, and whether its table is read yet**; the reader's warnings |
> | Members | Member, Node I, Node J, Section, Family, Kind, Length, Beta, releases, offsets |
> | Joints | Node, X, Y, Z, Support, how many columns / beams / braces end there |
> | Supports | Node, Type, Restrained, Springs |
> | Reactions | Node, LC, Fx to Mz: the support reactions as STAAD printed them, in the global axes (when the file prints them) |
> | Reaction Extremes | per support: the largest and smallest of each reaction component. These do not act together |
> | Member Ends | one row per member end at a joint: Role, Section, the member it runs through |
> | 3 Load cases | LC, Kind, Method, Load Type, Title, Factors, Forces printed |
> | All End Forces | Member, End (I / J), Node, LC, Fx to Mz as STAAD printed them, in the member's local axes |
> | Enveloped End Forces | per member end and component: the case of the largest and of the smallest value, with the forces that act with it (12 rows an end) |
> | End Force Extremes | per member end: the largest and smallest of each component on one row. These do not act together |
> | Joint Displacements | Node, LC, X Y Z and the rotations (rad), as printed (when the file prints them) |
> | Code Check | one row per member per `CHECK CODE` command: the code, PASS / FAIL / NOT DESIGNED, ratio, governing clause, case and location, the forces of that case; **Governs = Y** on a member's largest ratio over the checks of the file |
> | Code Check Details | the checks behind a result (demand, capacity, ratio, clause, case), where TRACK 1 or 2 printed them |
> | Member Information | joints, length (offsets taken off), beta and releases as STAAD printed them |
> | Member Properties | AX IZ IY IX AY AZ SZ SY as STAAD printed them |
> | Section Displ. Maxima | per member: STAAD's largest local displacement, where, in which case, and the span over it |
> | Section Displacements | global X Y Z at each of the 13 stations along a member, per case (split like All End Forces) |
>
> - **Ends** A / B of the package are shown as I / J.
> - **Size:** a long table continues on numbered tabs past 1,000,000 rows (`All End Forces (2)` ...), split between members. The rows are written as they are produced and each sheet is streamed into the file, so a long table is not held in memory twice. The CSV in the package stays the full source.
> - **The envelopes** are over every case with printed forces. SRSS and ABS combinations are unsigned; keep them out of a load list that feeds an envelope where sign matters.
> - **Every usual output command is read** (the probe's real `.anl`, `scripts/lib/probes/`). One the reader does not know is named "Not read yet" on About.

> [!info]- Verification (2026-11-24, Linux)
> - `tests/ModelData.Tests.ps1` (5):
>   - the workbook, its link formula, settings table and launcher text;
>   - every tab of Model_Data.xlsx;
>   - the envelope rows against a hand search of the package;
>   - the numbered tabs with a lowered limit;
>   - the `Anl file` setting;
>   - an `.anl` with errors writing nothing.
> - Both workbooks pass the Open XML SDK validator and open in LibreOffice.
> - `tests/ProjectBook.Tests.ps1` (4): the tabs written from the fixture's `.anl` and the generic templates; a filled-in copy checked (two weld marks on one template with different leg sizes, a base plate mark); each thing to fix named; `calcs` through LibreOffice, each record holding its own mark's values.
> - On the probe's real `.anl` (STAAD.Pro 2025): 36 reaction rows and 90 displacement rows, supports x cases and joints x cases of their load lists.
> - `tests/Refresh.Tests.ps1` (9): the unit check as written and as LibreOffice calculates it; the notes of post-process and check; a refresh that adds a template and a beam and carries everything over, after which check finds the same calcs ready; an orphaned column; a workbook Excel has open refused; given Input cells and Result cells; a table typed in one cell run through LibreOffice for two marks.
> - `tests/ProjectBook.Tests.ps1` also covers the load table: found, one calc per mark with only its beam ends, each row's DCR, the unused rows emptied.
> - On the probe's real `.anl`, Model_Data.xlsx holds 112 code check rows, 654 detail rows, 32 members of information and properties and 2,080 section displacement rows.
> - The suite is 108 tests, 0 failed; the strict C# 5 compile is clean (CalcFlow alone; lib + arms + CalcFlow).
> - **Untested:** Excel following the link cells, the file dialog, the launchers under Windows PowerShell 5.1, the refresh waiting for Excel to close the workbook, and the Force units formulas in Excel itself (LibreOffice calculates them).

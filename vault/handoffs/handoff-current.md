---
title: Pluto handoff, current state
status: current
created: 2026-11-18
---

*↑ [[vault/Pluto Home|Home]] › [[vault/handoffs/Handoffs map|Handoffs map]]*

# Pluto handoff: current state

**Where it stands (2026-11-24).** Branch `pipestress` holds:
- **The pipe workflow.** An Excel workbook or a TOML becomes one pipe model, reviewed in the viewer with CAESAR's error
  checks, and written as a CAESAR II `.cii`. An imported job comes back byte for byte.
- **The frame side.** A lossless SAP2000 `.s2k` model, edited in the frame workbook (3D View, live checks) and written
  to SAP and to STAAD.Pro (`-Std`, exact or refused). A `.std` reads into a frame model (`-In x.std`): one it wrote,
  STAAD's edits too, or a model made in STAAD. Later units are converted to the first, and envelopes become SAP
  Envelope combinations. The commands after the analysis (load lists, prints, design parameters) and STAAD's load
  numbers ride on the workbook's two STAAD sheets: `-Std` writes them again, `-S2k` leaves them out.
- **STAAD's design** is in the frame workbook itself: each member's parameters on its own Frames row, and the
  parameter sets, rows by list and run on three STAAD sheets ([[vault/arms/staad-design|staad-design]]). The separate
  `<model>.design.xlsx` of 2026-11-24 is gone.
- **The 3D viewer follows the frame workbook** (2026-12-09, [[vault/arms/frame-workbook|frame-workbook]]): `-View`
  writes the viewer's two files again on every save of the workbook while it serves, and opens the viewer with
  Auto-reload on (`&auto=1`). **Not run on Windows.**
- **STAAD run from the workbook** (2026-12-03, [[vault/arms/staad-run|staad-run]]): the `Run STAAD` launcher writes
  the `.std`, runs STAAD's analysis engine on it and says how the run ended, as `Open in SAP2000` does for SAP.
- **SAP <-> workbook <-> STAAD.** The workbook is the master. `-In <SAP export | .std> -Merge <workbook>` reads either
  program's file back and keeps what that program has no place for
  ([[vault/arms/pipe-and-frame-workflow|pipe-and-frame-workflow]]).
- **STAAD results in the viewer.** A frame model's `.anl` becomes a viewer model (`scripts/staad/Run-StaadFrame.ps1`,
  [[vault/arms/staad-frame-to-viewer|staad-frame-to-viewer]]): forces, displacements, reactions and code ratios per
  load case (one `LOAD LIST <case>` + `CHECK CODE` per case).
- **The CAESAR → SAP check model.** `Build-Frame -In <CAESAR job>` seeds the frame model from the pipe, for member
  forces and support reactions:
  - frames, bends, rigids, expansion joints, hangers and nozzles;
  - linear and nonlinear supports;
  - CAESAR's cases, each OPE continuing from SUS when a support is nonlinear.

  It is verified against CAESAR 15.01 and SAP 24.2 on two probes. The linear model agrees within 5% away from tees.
  The nonlinear one agrees except on friction-sized loads, as SAP's friction follows the load path.

**Read first:** [[vault/format/pipe-to-frame|pipe-to-frame]],
[[vault/decisions/2026-11-12-caesar-to-sap|2026-11-12-caesar-to-sap]],
[[vault/format/sap-s2k-tables|sap-s2k-tables]], [[vault/arms/frame-workbook|frame-workbook]].

**Gaps in the check model:**
- **B31J's tee flexibility.** Tees are rigid joints, with a notice. The formulas are needed: B31J Table 1-1, or
  docs.hexagonppm.com allowed in the cloud environment.
- **Not yet run by a probe:**
  - an OPE with its own pressure set;
  - reducer stepping;
  - a finite expansion joint's weight;
  - k with flanged ends;
  - rotational gaps;
  - the hanger count.
- **Element forces** have not been compared with CAESAR's yet. Only restraint loads and displacements have.

**For the user to decide:** a personal Windows path is in the pushed history (fixed in the file on 2026-11-18).
Purging it means rewriting the branch's history.

**Waiting on the production machine:**
- `<base> - run STAAD.cmd` on a real workbook (checked with a stand-in for the engine only): the engine found, its
  window closing, the verdict matching the `.anl`; then a model STAAD stops on
  ([[vault/handoffs/handoff-2026-12-03b|handoff-2026-12-03b]]);
- one thing left from STAAD round 4: at the next SAP import of a `.s2k` made from a `.std`, whether SAP takes
  `DesTypeOpt="User Spec"` (its import log names a value it refuses). The rest of round 4 is settled: units, the
  envelope's place after `PERFORM ANALYSIS`, the triangle, per-case checks into the viewer. Also found: a load in two
  envelopes stays in both, as STAAD lists it (see
  [[vault/format/frame-to-staad|frame-to-staad]]);
- the user's STAAD model again with `-In <x>.std -Xlsx`: the remaining refusals, if any, to read next (see
  [[vault/handoffs/handoff-2026-11-24b|handoff-2026-11-24b]]);
- `StaadToPluto`'s probe run: `Run-StaadFrame.ps1 -Anl scripts\lib\probes\anl-prints-probe.anl
  -Out <outside the repo>`, then `node viewer/tests/readback_staad.js <out> --probe`. Then a real model with a
  `CHECK CODE` per case;
- the STAAD design in the workbook, by hand: type values on Frames rows of a real model, and check the `.std`;
- the tidy console report of `Build-Frame.ps1` and `Build-Pipe.ps1` (`scripts/lib/Console.ps1`) in Windows PowerShell
  5.1's own console (checked under pwsh 7 only);
- the user's workbook: `-In <it>.xlsx -Xlsx -Out <new>` splits its frames (insertion points kept). Then `-Std` from
  the new workbook should have no auto mesh refusals;
- optional: whether `RA` gives SAP's leg arrangement (STAAD's `ST` is its mirror image), if drawings or STAAD's angle
  design matter.

Done there since 2026-11-23: catalog sections both ways in STAAD 2025's database form (W, channels, tees, HSS, double
and single angles); single angles confirmed end to end both ways; STAAD's short PRIS forms into SAP.

Done there on 2026-11-25: the batch with the STAAD design in the workbook builds and runs (it is one compile, so
`FrameDesign`, `FrameMesh` and `StaadToPluto` with it). The round 4 probe written straight to `-Std`, and through its
workbook, gives the same `.std` there as in the session, command for command, with `DFF 240 MEMB 5 TO 7 11` from the
four Frames rows.

**For the user to look at:** a workbook is now written split where SAP's auto mesh joins frames to joints on their span
(and `-Std` splits what is left). A warning names any split joint still held to ground, and the user's workbook had
such frames at seeded support points. Whether those
points are meant to carry the steel or to stay held is the model's question, in SAP as in STAAD.

**Seen, gone again:** a model picked in the viewer together with its `<base>.build.json` froze the user's browser
on 2026-12-02. On 2026-12-07 the same pick on the same machine was ignored as it should be, after a system update.
Nothing in `viewer/` changed in between, and the pick was harmless in every run in the session, so the cause was
outside the viewer and is not known ([[vault/handoffs/handoff-2026-12-03b|handoff-2026-12-03b]]).

**Seen, not settled:** SAP's own rows carry `IncludeSCAn=Yes` (shear center in the analysis) on its channel only, and
the angle probe showed SAP does not twist single angles. The `.std` notice says SAP twists tees and double angles too,
which was taken from the channel; no probe has run a tee or a double angle in SAP.

**Next:**
1. **Round 3, the sample job, in SAP only.** CAESAR's outputs are already in `scripts/caesar/testdata`: restraint loads,
   displacements and local element forces for all six cases. Seed it, run it in SAP and export.
   - The comparison adds element forces for the first time.
   - It exercises reducer stepping, expansion-joint weight, rotational gaps and two tees at full size.
   - Materials are Pluto's defaults (A53 B) unless the job's CAESAR workbook has a Materials sheet.
2. **B31J tee flexibility,** once its formulas are in hand.

**Later, not planned:** SAP back to CAESAR: results by CAESAR node and element, the support steel's stiffness into
CAESAR's restraints, re-seeding that keeps SAP-side additions, and writing a seeded model back as a `.cii`. See
"Possible later" in [[vault/decisions/2026-11-12-caesar-to-sap|2026-11-12-caesar-to-sap]].

**Branch `CalcFlow`** (0 behind `pipestress`; 2026-12-03). Steel connection calcs set up and run from one STAAD
`.anl` ([[vault/calcflow/CalcFlow map|CalcFlow map]]):
- **Built:** harvest and the calc library; the connection register and `plan`; `run` (Excel or LibreOffice, a record
  per check per revision) and `summary`; and the front door: `CalcFlow.xlsx` (Start links, Model Config per beam, Connection
  Lib marks, a schedule tab per template, Check and Run calcs) and the generated `Model_Data.xlsx`
  ([[vault/calcflow/calcflow-workbook|calcflow-workbook]]). Since 2026-11-24 also:
  - a template that takes a table of load rows: one calc per mark, its rows from only the beam ends that call it;
  - a template's input and result cells given by hand, and a block (anchor coordinates) typed as one table in a cell;
  - **Refresh config:** the workbook rebuilt around a changed model or templates folder, everything filled in carried
    over, the old file kept; post-process and check say when it is due;
  - a live check of the force units on Start; statuses in the soft colours of the pipe-review workbooks;
  - **Forces** per template (2026-11-25): the member end forces, or the support reaction at the beam end's joint in
    the same axes, for an anchorage where a brace lands on the base.
- **Decided 2026-11-24** ([[vault/decisions/2026-11-24-calcflow-workbook|2026-11-24-calcflow-workbook]]): link cells,
  two files, a connection name is a mark with every geometry input on one schedule row, parser work on `pipestress`.
- **The frame `.anl` reader lives on `pipestress`** since 2026-11-24. It reads every usual output command: the model,
  member end forces, support reactions, joint and section displacements, the code check (three layouts, AISC 360-05
  to 360-22 and the older ASD and LRFD codes) and the printed member tables, checked on the probe's real `.anl`
  (STAAD.Pro 2025). Model_Data.xlsx tabulates all of it.
- **Waiting on the production machine:** `CalcFlow.ps1 new` with the real templates; the link cells, the refresh
  waiting for Excel to close the workbook, and the Force units formulas in Excel;
  `scripts\calcflow\tests\Run-Tests.ps1` under Windows PowerShell 5.1 (the Excel stage's first run); a template built
  on an Excel data table (it needs the Excel engine).
- **Run end to end on 2026-11-25** on a made-up frame (8 marks, 26 calcs, LibreOffice): the DCRs agree with the
  templates' reference code to 5e-13. Found and fixed: harvest chose several governing results; sign-led text was
  read as formulas. Found and open: the circular weld tab needs Excel 365; harvest lists helper cells off the print
  area as inputs.
- **First real output (2026-11-25):** refused for a member list on `PRINT MEMBER FORCES` (the echoed command line was
  read as a force row); fixed on `pipestress` and merged. The user's file was not seen: to be confirmed on their run.
- **Excel repaired the first real workbook's tables (2026-11-25):** headings now keep Excel's rules for a table (a
  label over 255 characters was the one way found to break them), and a check of those rules runs over every
  workbook the tests write. The cause on the user's file is not confirmed: `CalcFlow.ps1 excel-check -Workbook <it>`
  on their machine says what its tables break.
- **Since the first real workbook (2026-11-25):** heading rows and key columns frozen on every tab; a note beside
  every cell saying what it takes; a workbook's calcs found from which sheet reads which, so a tab holds every input
  of its calc, and a Template Sheets tab says what became of each sheet.
- **Inputs from the coloured cells (2026-11-25):** a template with yellow cells gets its tab from them, whatever its
  layout (`cs/TemplateMap.cs`): cells typed per mark, tables to type, tables of rows the tool writes with values
  typed per beam end, results along the rows. The user confirmed the reading on 133 template tabs with `map`; the
  tabs built from it have run only on made-up templates. A large library gets tabs for the templates in use.
  The user's first run: no Excel repair, and a tab with only its Connection column. A template that is only a table
  of load rows gave such a tab; its tab now shows the table's columns with what fills each, and says first what it is.
  Cells now take a colour from what is chosen elsewhere (`cs/Needs.cs`: still needed, not read, waits for Refresh
  config, does not fit; legend on Start); the rules are calculated by LibreOffice in the tests, not yet seen in Excel.
  **To learn from the user's run:** the first words of that tab after a pull and Refresh config (a table of load
  rows, or no input found), and whether one copy per mark with a row per beam end is how they use that template.
- **On the user's own templates (2026-11-30):** the user decides each change before it is made. Done on their word:
  a result whose label the template works out is guarded by the label's formula, named by fixed text, and what the
  label reads comes back as the governing mode; each calc sheet of a template file is its own template; a template
  has an ID and a short name (`T012 Short name` is its tab); a sheet named with a space at its end is found.
  The filled-in copies now go to `FilledInCalcs\` beside the workbook (in a folder of the model's name until 2026-12-09), named by the template and the
  mark (the record's old name, with every check in it, went past Windows' path limit on the user's machine).
  The user's run after the pull worked; an output headed by a typed number has no label, left so at their word.
  The user's Run calcs with the new folder and names went through in Excel.
- **Base plate templates that write a STAAD plate model (2026-11-30):** decided with the user
  ([[vault/decisions/2026-11-30-calcflow-plate-models|2026-11-30-calcflow-plate-models]]); increment 1 of 4 is built
  (the workbook as an ordinary calc, `Makes a model` on Templates) and worked on the user's own plate templates.
  Increment 2 is built (2026-12-01): a `Models` tab in the workbook, the folder `STD Models`, and the state of each
  model's `.std` and `.anl` said by every run and listed in the summary. Increment 3 is built (2026-12-02): STAAD
  is run on the models that are written (`Run STAAD` = Manual or Automatic on Start, the `staad` verb and its
  launcher), by Bentley's documented engine command; it ran on the user's STAAD, by hand and Automatic. Increment
  4 is built (2026-12-02): a model's largest von Mises (top and bottom), principal stresses and bending moments per
  unit width are read from its `.anl` by the **original plate parser** of `scripts/lib`
  ([[vault/arms/staad-plate-results|staad-plate-results]]), extended to keep STAAD's printed values, and listed in
  the summary. **Confirmed on a real output (2026-12-03):** the user ran the probe (`plate-stress-probe.std`) in
  STAAD.Pro 2025 and its `.anl` is beside it. All five stress tables read, and equal the maxima STAAD prints under
  each. On the user's word: a comment in the input echo is passed over by the original parser (one in the probe's
  joint list was read as a joint); every model's reading is held against STAAD's own maxima (`Stress check` on the
  Models tab, a mismatch in `Stress note`); and what a model prints is what is listed, the largest over the centres
  and over the corners apart, none with a note when it prints none.
- **What the user's plate templates showed (2026-12-01),** mended on their word: no label is read from a hidden
  row or column; a table's results are found past its typed, blank and hidden columns; a cell with the input fill
  that holds a formula is offered greyed and typed over only when its Source says so; a column deleted from a
  template's tab stays deleted (`Left out cells` on Templates).
- **A bar for each long step** of `new`, Refresh config, Check and Run calcs (2026-12-01), drawn only on a console.
  The user's run of these worked (the bars in Windows' console too).
- **From that run (2026-12-02),** mended on their word: a table typed in one cell is named by the title over its
  headings; a load table's results are found however far along its rows, sub-tables told apart by their titles; a
  cell with a drop-down in its template has the same drop-down on the tab (a long list on the `Lists` tab; none,
  with a note, where the list depends on another cell).
  A table with a title is labelled by it on Template Cells too (Label cell and Label), not by its first heading.
  The user's run of these worked.
- **The design summary (2026-12-03):** the summary workbook is `Design_Summary_<date>.xlsx` (it was
  `Connection_Summary_<date>.xlsx`): an Overview tab first, then the connections as before, STAAD's member code
  checks on two tabs (`Members`: the governing check of every member, with STAAD's own status; `Member checks`:
  every check), the plate models, the problems
  ([[vault/decisions/2026-12-03-calcflow-design-summary|2026-12-03-calcflow-design-summary]]). Nothing new is read:
  the code checks come from the package, as `Model_Data.xlsx` has them. Not yet seen in Excel.
- **Run all (2026-12-03):** one launcher takes a project from the frame workbook to the design summary, each
  step only when it is due, and stops where the user is needed
  ([[vault/decisions/2026-12-03-calcflow-run-all|2026-12-03-calcflow-run-all]]; "Run all" in
  [[vault/calcflow/calcflow-workbook|calcflow-workbook]]). `Frame workbook` on Start names the model's frame
  workbook: its `.std` is written when it changed (`Build-Frame.ps1 -Std`), checked for the prints CalcFlow reads,
  and run in STAAD when its results are older; then the results are read, the workbook refreshed, and the calcs
  run once a beam end has a connection. Increment 1 of 3. The user ran it on their machine (2026-12-07): good. It
  writes no plate model: a run that leaves models waiting now says so, in place of "done".
- **The master workbook and `Setup.cmd` (2026-12-07, increment 2):** `CalcFlow.ps1 master` makes a `CalcFlow.xlsx`
  with no model in a central folder, for what every project shares (templates, marks and their inputs, settings),
  and `Setup.cmd` beside it; `master -From <a project's CalcFlow.xlsx>` makes it from a workbook that is already
  set up, without its model. Copied into a project's folder, `Setup.cmd` gives it its frame workbook (the one there,
  or one written from the `.std` that is there), a copy of the master with `Frame workbook` set, and every launcher;
  it writes over nothing ("The master workbook and Setup.cmd" in [[vault/calcflow/calcflow-workbook|calcflow-workbook]]).
  **On the user's machine (2026-12-07):** a blank master was written and the user is going through the rest with it.
  `master -From` stopped: the system would not make the workbook's temp file in the folder given ("Could not find
  file ...tmp"); the cause of that on the one folder is not known. Since then `master`, `setup` and `new` try their
  folder before anything is read, and say a refusal in plain words with what to do.
- **A model made in STAAD, in the frame workbook (2026-12-07).** The user's first `Setup.cmd` on a real model was
  refused on 16 things of six kinds. On their word the frame workbook takes them (and self weight sideways, which sat
  behind): a material line written twice, a `PRINT` before the analysis, a `G` of its own, a load a hair past a
  member's end, self weight on some members or sideways (SAP's gravity load on each frame), table shapes kept by
  name where SAP's section library is not on the machine ("A first real model made in STAAD" in
  [[vault/format/frame-to-staad|frame-to-staad]]). Setup names the workbook after the model, with no `_std`: right
  after Setup nothing is written, and from the first change on Run all asks before it writes over the `.std`, every
  time, keeping a dated copy of a model the tool did not write. The model's comments and its job information come
  back in the file the workbook writes, each comment above the line of the item it stood before ("The comments of a
  model" in [[vault/format/frame-to-staad|frame-to-staad]]). **Not run in STAAD; the user's model not seen again
  yet:** more refusals may sit behind the first.
- **A project from a master runs to the end (2026-12-07).** The master lists a template's inputs as any workbook
  does; what is typed per beam end stays empty in it and is filled in the project (the user's word: no special
  treatment of a master). Run all lists the beam ends of a newly chosen mark itself and waits once for their rows.
  **Not seen by the user yet.**
- **A project's workbook shows the template tabs in use and holds the others hidden (2026-12-08).** In use: a mark
  chosen at a beam end, or a mark on Connection Lib with no row on its tab yet. The master, with no model, shows
  every tab. Run all brings a tab up by itself; Setup writes the project's workbook from the master with the tabs
  hidden from the start ([[vault/decisions/2026-12-08-calcflow-template-tabs-in-use|2026-12-08-calcflow-template-tabs-in-use]]).
  Seen by the user (2026-12-08): a master and a project ran to the end, the plate models written by the tool
  (`Write models` = Automatic, `Model macro` named on Templates). Check still reads every mark, in use or not.
- **The cleanup (2026-12-08, in six parts; [[vault/decisions/2026-12-08-calcflow-cleanup|2026-12-08-calcflow-cleanup]]).**
  Chosen by the user from previews: a guided workbook, one `CalcFlow.cmd` with a numbered menu, a console that
  reads as steps. **Built: parts 1 and 2** (tabs by role with a `Set-up tabs` setting, rarely used columns folded
  behind a `+`, one line of help a tab and a `Help` tab), **and part 3** (one launcher, `CalcFlow.cmd`, a numbered
  menu; the frame workbook's own menu launcher on `pipestress`, none of its own in a CalcFlow project; backups in
  `calcflow\backups`), **part 4** (the Start tab as a checklist with live counts and one link to the menu), **and
  part 5** (the tabs renamed: `1 Connections`, `2 Beam ends`, `3 Load cases`, `Setup Templates`, `Setup Results`,
  `Setup Sign maps`; a workbook saved under the names from before is read as it is and brought over at its next
  refresh; four cell looks and one heading colour; the refresh step called Refresh in the workbook's text).
  Notes written before 2026-12-08, and the lines above this one, call the tabs by the names from before.
  **Not opened in Excel, and the menu not run in a real window yet.** To come: the console (part 6), after the
  user's try of the workbook and the launcher.
- **Reviewed by four test users (2026-12-08;
  [[vault/audits/calcflow-test-user-review|calcflow-test-user-review]]).** What worked, the faults and the
  suggestions are there. The user took four items, in this order: the faults; the console; fewer runs to a first
  summary and a warning for a calc that takes nothing from the model; the engine compiled once.
- **The faults are fixed (2026-12-09;
  [[vault/decisions/2026-12-09-calcflow-nothing-dropped-unsaid|2026-12-09-calcflow-nothing-dropped-unsaid]]).**
  A cell given by hand in `Input cells` or `Left out cells` follows its label when the template's rows move, or is
  set aside with a `?` and stops its template's calcs where the tool cannot tell. Every copy of a batch is kept,
  and a beam end's Records cell in the summary is a link to a copy that holds its rows. A row of `2 Beam ends`
  that holds a connection and is no beam of the model stays, red, until it is cleared. A refresh lists apart what
  it does not carry (cells typed beside a table, a tab that is not the tool's), and Run all stops on it. A calc
  that stays invalid is said by every run. **Not seen in Excel.** A result's cell that moved is caught by Check as
  before, not followed.
- **What a run shows (2026-12-09, the sixth part of the cleanup).** Run all, Setup, Refresh and Check print a
  title, one line a step and one closing block: `DONE` with the beam ends by status, `WAITING FOR YOU` with what
  to do, or `STOPPED` with each problem as where, what and fix (`cs/Said.cs`). The working lines are in
  `calcflow\logs`, and on the screen with `-Detail`; the tests show them (`CALCFLOW_DETAIL`). **Not seen in a
  real console window.**
- **Fewer runs, and a start that does not compile (2026-12-09).** A refresh writes a row for each connection that
  has none; Run all waits once for those rows and lists with them what Check would stop on; Check warns when a
  template in use takes no force of the model. The engine is compiled once and kept in
  `<LocalApplicationData>\CalcFlow\engine` (`CALCFLOW_NO_CACHE` = 1 turns it off); on Windows PowerShell the Pluto
  lib too. **That Windows PowerShell 5.1 path has never run.**
- **The rest of the review, in six rounds (2026-12-09;
  [[vault/decisions/2026-12-09-calcflow-review-rounds|2026-12-09-calcflow-review-rounds]], whose table says how
  far it is).** Everything the test users suggested except a stamp inside the filled-in copies. Round 1 is
  built: the summary reads as the workbook does (the connection's name, beam, end I or J) and has a `Forces used`
  tab; `Design_Summary.xlsx` beside the workbook is the latest and Start links it, the dated one stays in
  `calcflow\reports`; `calcflow\What is in this folder.txt` says what may be deleted; the newest 20 backups are
  kept; a calc the workbook no longer has leaves the summary and its copy goes to `No longer used`.
  Round 2 is built: a Source read from a column's label (`Fx ?`, `Fy or Fz ?`) waits to be confirmed and Check
  stops on it; Check says text typed where the template holds a number; the calcs that are ready run when the
  plan cannot make another (`DONE IN PART`, exit code 1); a connection with no template is said once.
  Round 3 is built: a Start step that cannot start shows a dash; `Node I` and `Node J` are shown; the texts say
  "connection", not "mark" (stored words such as `Mark` in `Load table columns` are kept).
  Round 4 is built: every template workbook has a row and a tab, `Template Sheets` is shown in a master with
  the fills found, and `Input fill` adds to yellow; Check works on a master; a result's row follows its label; a
  template is retired by taking its file out and deleting its row; a project takes the master's set-up again
  with `refresh -Master` or the menu's 7 (the set-up and the connections it lacks; its own stay).
  Round 5 is built in part: what is read of each template workbook is kept in
  `<LocalApplicationData>\CalcFlow\templates`, so a refresh opens only the ones that changed; Run calcs runs in
  the process that checked; one Excel for 200 workbooks (**never run with Excel**). Left: Run all still starts a
  process a step.
  **A refresh holds no row per cell (2026-12-10):** the user's master of 40 templates took 7 minutes at every
  refresh. A reading no longer lists every cell (only the harvest step asks for that), and it is kept under the
  reader's own nine sources, which compile on their own, so an update of the tool elsewhere leaves the readings in
  place ([[vault/decisions/2026-12-10-calcflow-refresh-speed|2026-12-10-calcflow-refresh-speed]]). Ten large
  made-up templates, nothing changed: 22 s to 1.6 s. **Not measured on the production machine;** the refresh's log
  has a `time` line for that.
  **Load sets (2026-12-10):** the `Basis` column (LRFD or ASD) of `Setup Templates` and `3 Load cases` is
  `Load sets` now, any names. A load case lists the sets it is in, a template the sets it takes, and gets the cases
  in use that are in one of them; a case that names none goes to every template. A workbook saved with `Basis` is
  read as it is and renamed at its next refresh
  ([[vault/decisions/2026-12-10-calcflow-load-sets|2026-12-10-calcflow-load-sets]]). **Not seen in Excel:** the
  cell's list, which must take several names typed with commas.
  **Naming a connection (2026-12-29):** a name is what is joined, the check and which one (`W-BP WLD F5`,
  `BP ANC 4x0.75`, `W-BP WLD D7-A`), said on a card of the `Help` tab; the tool reads nothing out of a name. A
  refresh writes `1 Connections` in the order of the names, and a name typed under `New name` there is the
  connection's from the next refresh on every tab that calls it, its calcs running once more under it
  ([[vault/decisions/2026-12-29-calcflow-connection-names|2026-12-29-calcflow-connection-names]]). **Not seen in
  Excel.**
  Round 6 is built: dead code out, `New-Master.cmd`, `CalcFlow.ps1` divided into three files (`Console.ps1`,
  `Steps.ps1`), `ProjectBook.Sheets` shorter with a `SheetsOptions`. The user refreshed their real master with
  it the same day: a `#VALUE!` on Start (a `TRANSPOSE` only LibreOffice works out) is fixed, and an input that
  takes text where its template value is a number is marked with `text` in its Unit row. **The rest of the six
  rounds has not run in Excel; a formula the tests calculate in LibreOffice is not proven for Excel.**
  **Not seen in Excel.**
- **The plate models written by the tool (2026-12-07, increment 3):** with `Write models` = Automatic on Start, the
  run writes each model that waits by running its template's own macro on the mark's filled-in copy, in an Excel
  of its own with macros on for it only, and answers the macro's Save As window and its one-button message
  (`MacroWatcher`). Anything else is not guessed at: that model is left as it was, with a log of what the macro
  showed, and the manual step stays ("The plate models written by the tool" in
  [[vault/calcflow/calcflow-workbook|calcflow-workbook]]). `Model macro` on Templates names the macro where the
  workbook's buttons call more than one. **The stage and the watcher have never run:** tested only with a made-up
  program in place of Excel and the macro.
- **Two classes run STAAD:** `StaadEngine` (`scripts/arms`, for the frame workbook's own launcher) and CalcFlow's
  `Staad` (`scripts/calcflow/cs/Models.cs`). They hold the same code, because CalcFlow's C# is compiled apart from
  the lib; a change to one goes to the other.
- **The filled-in calcs in `FilledInCalcs` itself (2026-12-09;
  [[vault/decisions/2026-12-09-calcflow-filled-folder|2026-12-09-calcflow-filled-folder]]).** Asked by the user
  after their first Run all from the menu. The copies are in `FilledInCalcs\`, the plate models in
  `FilledInCalcs\STD Models\`, the copies of calcs taken out in `FilledInCalcs\No longer used\`. Before the first
  run on a newly named model the copies of the model before go to `FilledInCalcs\Earlier\<its name>\`, and the
  unchanged calcs are carried from there; a file that cannot be moved stops the run. A project with copies in
  `FilledInCalcs\<model>\` runs every calc once more and writes each plate model again; that folder is left for
  the user to delete. **Not run in Excel or with a file held open.**
- **The filled-in calcs printed to PDF (2026-12-09;
  [[vault/decisions/2026-12-09-calcflow-pdf|2026-12-09-calcflow-pdf]]).** The menu's 8, `pdf`: for each calc that
  came out, each tab of its filled-in copy that holds a reported result (not a `health` flag) is a PDF of its own
  in `FilledInCalcs\PDF`, named as the copy, as the template prints it; only what is missing or older than its copy
  is printed. A PDF is deleted when its calc is written again and follows its copy to `No longer used` and
  `Earlier`. Excel prints in a child stage, LibreOffice where there is none. **Run by the user on their machine
  the same day, with Excel: "works and looks good".** Not tried there, as far as was said: a hidden result tab, a
  workbook with its structure protected, a PDF held open while its calc runs again.
- **Setup with the frame workbook gone (2026-12-09;
  [[vault/decisions/2026-12-09-calcflow-setup-again|2026-12-09-calcflow-setup-again]]).** The user deleted a
  project's frame workbook to have it made again from a new STAAD model, and Setup made none: it took the name on
  the Start tab on trust. It now finds or writes the frame workbook as on a first Setup, says the named one was
  gone, and changes the one Start cell when the name differs (the workbook as it was kept in `calcflow\backups`);
  with two `.std` it stops and asks. **Not run in Excel; waiting on the user's try.** Their first Setup with it
  reached the frame workbook's reader, which stopped on loads a touch past a member's end typed with many digits:
  a distance within 0.1 % of the clear length past the end is now read as at the end, on their word
  ("A first real model made in STAAD" in [[vault/format/frame-to-staad|frame-to-staad]]). What that model stops on
  next, if anything, is not known.
- **Setup from a master whose template has cells left out (2026-12-09).** It stopped with `XlsxWriter: table
  tblSchedule<n> needs a text heading in B5`: the rows `Template Cells` keeps for left-out cells, which have no
  column name, were made columns of the tab where the templates are not read again. Fixed; waiting on the user's
  next Setup.
- **Up to three connections at a beam end (2026-12-09;
  [[vault/decisions/2026-12-09-calcflow-end-connections|2026-12-09-calcflow-end-connections]]).** `2 Beam ends`
  has `Connection I (2)`, `J (2)`, `I (3)`, `J (3)` behind a `+`. Each connection at an end is a calc with an id of
  its own (the first cell's is the beam end's as before, the others add their place: `J4-M3B.2`), its own copy and
  its own summary row; the totals count connections. A template's tab of beam ends has a row for each of its
  connections at an end. **Not seen in Excel.**
- **A two-row load rule (2026-12-09):** `Largest and smallest of each force` on `Setup Templates` gives the maxima
  and the minima of the six forces as two rows a beam end (`MAX`, `MIN`), not concurrent.
- **Seen by the user and good (2026-12-07):** Run all, the design summary after Run calcs on a real project, and a
  real plate model through Run STAAD (centre von Mises, `Stress check` = agrees).
- **Waiting on the user:** `Setup.cmd` again on their model (the next refusals, if any; then the dated copy and
  the new `.std` compared in STAAD); `master -From` again after the pull (into a folder a project runs in; into the one that
  failed it now says why at once), and the rest of their try of `Setup.cmd`; a first try of `Write models` = Automatic on one
  base plate mark (send the model's `.macro.log` if it is not written); a look at the viewer or a section cut on a
  plate model, since their parser was extended and now passes over echoed comments.
- **Next:** the user's try on their machine: a first start under Windows PowerShell 5.1 with the engine kept, the
  console in a real window, the whole workbook in Excel, a summary's link to a filled-in copy; and everything of
  the six rounds, in the order [[vault/handoffs/handoff-2026-12-09|handoff-2026-12-09]] gives. Left from the review:
  Run all as one process, the templates loop of `ProjectBook.Sheets`, a refresh that writes only when something changed;
  what the second Setup on the user's model shows; what the first try of `Write models` shows. On hold at the user's word: a way to link a related calc
  sheet by hand. Not planned: section dimensions looked up from the shape.

Last sessions: [[vault/handoffs/handoff-2026-12-29|handoff-2026-12-29]] (`CalcFlow`), [[vault/handoffs/handoff-2026-12-10|handoff-2026-12-10]] (`CalcFlow`), [[vault/handoffs/handoff-2026-12-09|handoff-2026-12-09]] (`CalcFlow`), [[vault/handoffs/handoff-2026-12-08|handoff-2026-12-08]] (`CalcFlow`), [[vault/handoffs/handoff-2026-12-07|handoff-2026-12-07]] (`CalcFlow`), [[vault/handoffs/handoff-2026-12-03|handoff-2026-12-03]] (`CalcFlow`), [[vault/handoffs/handoff-2026-12-03b|handoff-2026-12-03b]] (`pipestress`), [[vault/handoffs/handoff-2026-12-02|handoff-2026-12-02]] (`CalcFlow`), [[vault/handoffs/handoff-2026-12-01|handoff-2026-12-01]] (`CalcFlow`), [[vault/handoffs/handoff-2026-11-30|handoff-2026-11-30]] (`CalcFlow`), [[vault/handoffs/handoff-2026-11-25|handoff-2026-11-25]] (`CalcFlow`), [[vault/handoffs/handoff-2026-11-24b|handoff-2026-11-24b]] (STAAD results in the viewer), [[vault/handoffs/handoff-2026-11-24|handoff-2026-11-24]] (`CalcFlow`), [[vault/handoffs/handoff-2026-11-23|handoff-2026-11-23]] (`pipestress`).

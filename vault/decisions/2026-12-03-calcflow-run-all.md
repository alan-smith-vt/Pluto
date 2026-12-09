---
title: One run from the frame workbook to the plate results (Run all), a master workbook copied per project, and the plate model written through the template's macro
status: current
created: 2026-12-03
---

*↑ [[vault/Pluto Home|Home]] › [[vault/decisions/Decisions map|Decisions map]]*

## Decision

Decided by the engineer on 2026-12-03, from options put to them. They keep the model in a frame workbook
([[vault/arms/frame-workbook|frame-workbook]]) in a project folder; the calc templates are in a central folder.

- **One launcher** does every step that is due, in order, and stops where the engineer is needed.
- **Everything is written beside the frame workbook:** the `.std`, its results, `CalcFlow.xlsx`, the filled-in calcs.
- **A master `CalcFlow.xlsx`, copied per project,** holds what does not depend on the model. Later changes to the
  master do not reach projects already made.
- **The plate model's `.std` is written by the tool, with the templates unchanged.** Their macro opens a Save As
  window and then a message with OK; the tool answers both. This replaces "writing the `.std` can only be manual"
  of [[vault/decisions/2026-11-30-calcflow-plate-models|2026-11-30-calcflow-plate-models]].
- **A frame `.std` that lacks the prints CalcFlow reads:** stop and name the rows to add. The tool adds none.
- **One `Setup.cmd`** makes a blank frame workbook when none is beside it, and all the launchers. It knows the
  master workbook and the templates folder.

## What depends on the model

The engineer asked whether the templates can be set up before a model is run.

| Does not depend on the model | Depends on the model |
|---|---|
| Templates tab (ID, short name, forces, `Makes a model`, left out cells) | Model Config: which mark is at which beam end |
| Template Cells, Outputs, Sign Maps, Lists | The `<template> ends` tabs: values typed per beam end |
| Connection Lib and every template tab: a mark and its typed inputs | Load Cases: which cases are used, and their basis |
| Start settings | |

So everything about the templates and the marks can be set up with no model. `check` and `calcs` need one.

## What one run does

Each step runs only when it is due. The run stops at the first step that needs the engineer and says what waits.

| # | Step | Due when | Stops when |
|---|---|---|---|
| 1 | Write the frame `.std` (`Build-Frame.ps1 -Std`, a process of its own) | the frame workbook changed since it was written | the model is refused, or the `.std` was edited outside the workbook |
| 2 | Check what the `.std` prints | always | no member forces (or no support reactions while a template in use takes them): the rows to add are named |
| 3 | Run STAAD on the frame | its `.anl` is missing or older than the `.std` | STAAD is not found, writes no results, or ends with errors |
| 4 | Read the `.anl` (`post-process`) | it is not the one read last | the reader lists errors |
| 5 | Refresh config | the model or the templates differ from the workbook, or what was chosen in it needs a refresh: a mark whose template has no tab, a column typed per beam end with no column, a beam end that calls a mark and has no row on the tab of beam ends (2026-12-07) | Excel has `CalcFlow.xlsx` open for longer than the wait |
| 6 | The engineer's part | no beam end has a mark; or this run's refresh listed beam ends whose cells typed per beam end are blank (2026-12-07) | always, with exit code 0. For the listed beam ends once: the next run goes on with what is there |
| 7 | Check, then Run calcs | as before | as before |
| 8 | Write the plate `.std` files | `Write models` = Automatic and a model is missing or out of date | a macro could not be run: the manual step is named |
| 9 | Run STAAD on the plates | `Run STAAD` = Automatic | as before |
| 10 | Read the plate stresses, write the summary | as before | |

A project with no frame workbook (the `Frame workbook` setting blank) starts at step 4 from its `Anl file`.

## Three increments, each tried by the engineer before the next

1. **`Run all`, with what exists** (built 2026-12-03): steps 1 to 7, 9 and 10. The plate `.std` stays manual. See
   "Run all" in [[vault/calcflow/calcflow-workbook|calcflow-workbook]].
2. **The master workbook and `Setup.cmd`** (built 2026-12-07; "The master workbook and Setup.cmd" in [[vault/calcflow/calcflow-workbook|calcflow-workbook]]):
   - `CalcFlow.ps1 master -Out <central folder> -Templates <folder>` makes a `CalcFlow.xlsx` with no model and
     writes `Setup.cmd` beside it;
   - `Setup.cmd`, copied into a project folder, runs `setup`: the frame workbook found there, or written from the
     STAAD model that is there (first built as a blank one named after the folder; changed on the engineer's word),
     `CalcFlow.xlsx` copied from the master with `Frame workbook` set (never over an existing one), and every
     launcher.
3. **The plate `.std` written by the tool** (built 2026-12-07, never run in Excel; Windows and Excel only; "The plate
   models written by the tool" in [[vault/calcflow/calcflow-workbook|calcflow-workbook]]):
   - a Start setting `Write models` = Manual (default) or Automatic, and a Templates column `Model macro`;
   - a stage of its own with macros on for that stage only: it opens the filled-in copy, moves an existing `.std`
     aside, runs the macro, and a watcher types the model's path into the Save As window and clicks the one-button
     message;
   - anything else (a second file window, a message with several buttons, a VBA error) is not guessed at: that
     Excel is stopped, the old `.std` is put back, and the manual step stays;
   - every window seen is logged beside the models.

## Choices made by the builder, to be changed on the engineer's word

**The engineer's word on increment 2, after its first build (2026-12-07):**
- **No blank frame workbook.** A project starts from an initial STAAD model: Setup writes the frame workbook from the `.std` in the folder.
- **A master can be made from a project's workbook,** with what is set up in it and without its model, so that nothing already set up is typed again.

Of increment 2 (2026-12-07):
- The workbook written from `<name>.std` was `<name>_std.xlsx`, the frame runner's own naming, so that the model the project started from was never written over. **Changed on the engineer's word the same day** (below).
- A folder with neither a `.std` nor a frame workbook: Setup stops and sets nothing up.
- A master made from a project's workbook leaves the load cases behind with the beams: both are kept by number.
- Several frame workbooks in a folder: Setup stops and names them. It does not ask in its window which to take.
- A `CalcFlow.xlsx` that is in the folder is kept as it is, its `Frame workbook` setting too: Setup says what to type there.
- The master's folder gets the usual launchers besides `Setup.cmd`. Only its Refresh config has work to do there.
- A frame workbook that has its launchers keeps them; one without gets them written, the workbook itself untouched.

**The engineer's word after the first Setup on a real model (2026-12-07):**
- **Only extend the frame workbook.** The model was refused on 16 things of six kinds, a seventh behind them. Offered besides: running a project straight from its `.std`; not taken. The workbook takes those kinds now ([[vault/format/frame-to-staad|frame-to-staad]], "A first real model made in STAAD").
- **No `_std`: the workbook writes over the model's own `.std`,** asked first, **every time** it is to be written, with a dated copy kept of a model the tool did not write. Offered besides: asking only when the `.std` is not the tool's own; asking once at Setup.
- **Each material has its own `TYPE` line,** by the engineer's account, so why two of them were not read on that file is open: a line written twice is taken once, a blank of another kind between the two words is read as a blank, and a line still not taken says why.

Chosen by the builder there, to be changed on the engineer's word:
- Nothing is asked while the workbook holds the model the `.std` on disk was read from or written as (a workbook saved again unchanged).
- A no stops Run all; it does not go on with the old model.
- The copy is `<name> (before <date time>).std`, beside the model.
- A load a hair past a member's end is written back at the end, not as typed; "a hair" is the typed digits and 0.5 % of the length, or, since 2026-12-09, 0.1 % of the clear length whatever the digits (the engineer's choice; "A first real model made in STAAD" in [[vault/format/frame-to-staad|frame-to-staad]]).
- Self weight on some members, or sideways, is SAP's gravity load on each frame: it goes with the frame, and has no sheet in the workbook yet.
- A table shape is kept by name where SAP's section library is not on the machine; angles are not.

Of increment 3 (2026-12-07):
- The models are written inside the run, after the calcs and before STAAD, so one Run calcs (or Run all) with both settings on Automatic writes a model and analyses it.
- A model is due when its calc has run and its `.std` is missing or older than the calc's last run. One that is up to date is not written again.
- Which macro: `Model macro` on Templates, else the one macro the workbook's buttons call. Several, or none: that model is not written, and the line says to name the macro.
- That Excel is visible, so that a window the tool does not answer is seen.
- Save is pressed only when the name box holds the model's full path after it was typed. A box that did not take it stops that model: a model saved under another name is worse than one not written.
- A model that could not be written fails the run (exit code 1) and the other models go on. It is as it was, the `.std` that was there included.
- The watcher's times: a dialog judged after half a second without change, 4 seconds for one not understood, 20 seconds for a window to close after its button, 5 minutes for the macro (`-ModelSeconds`).
- A machine without Excel: a note, and the models stay by hand. No failure.
- The tests put a made-up program in place of Excel and the macro (`-ModelWriter`).

Of the whole:

- The first master is made by one typed command; every project after that starts from `Setup.cmd`.
- A blank frame workbook is named after its folder, in kip and inch.
- `Write models` starts as Manual.
- Refresh config runs by itself inside Run all when it is due, and keeps the old workbook beside the new one.
- The engine's path: the Start tab's `STAAD program`, else the environment variable `PLUTO_STAAD` that the frame
  workbook's own Run STAAD launcher reads ([[vault/arms/staad-run|staad-run]]), else where STAAD installs.

## Not known

- Whether STAAD gives the same results for the engineer's model and for the workbook's writing of it: nothing here
  runs STAAD. The check is theirs: the dated copy and the new `.std`, support reactions compared.
- What else in that model the frame workbook cannot hold: a member whose section was refused was not looked at
  further, so more may show on the next try.
- Whether macros may run under automation on the engineer's machine, which kind of Save As window the macro
  opens (the watcher expects a standard dialog whose name box takes a full path), and whether it needs more than
  its sheet shown. The first try of increment 3 may fail; the manual step remains, and the model's `.macro.log`
  says what the macro showed.
- Increment 3's stage and its watcher have never run: there is no Excel and no Windows in the session. What is
  tested is everything around them.
- Nothing of increment 1 has run in Windows PowerShell 5.1, with Excel, or with STAAD: it is tested with a made-up
  program standing for the engine.

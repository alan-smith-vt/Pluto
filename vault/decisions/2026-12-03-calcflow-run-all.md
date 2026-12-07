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
| 5 | Refresh config | the model or the templates differ from the workbook | Excel has `CalcFlow.xlsx` open for longer than the wait |
| 6 | The engineer's part | no beam end has a mark | always, with exit code 0 |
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
3. **The plate `.std` written by the tool** (not built; Windows and Excel only):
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
- The workbook written from `<name>.std` is `<name>_std.xlsx`, the frame runner's own naming: Run all then writes `<name>_std.std`, and the model the project started from is never written over.
- A folder with neither a `.std` nor a frame workbook: Setup stops and sets nothing up.
- A master made from a project's workbook leaves the load cases behind with the beams: both are kept by number.
- Several frame workbooks in a folder: Setup stops and names them. It does not ask in its window which to take.
- A `CalcFlow.xlsx` that is in the folder is kept as it is, its `Frame workbook` setting too: Setup says what to type there.
- The master's folder gets the usual launchers besides `Setup.cmd`. Only its Refresh config has work to do there.
- A frame workbook that has its launchers keeps them; one without gets them written, the workbook itself untouched.

Of the whole:

- The first master is made by one typed command; every project after that starts from `Setup.cmd`.
- A blank frame workbook is named after its folder, in kip and inch.
- `Write models` starts as Manual.
- Refresh config runs by itself inside Run all when it is due, and keeps the old workbook beside the new one.
- The engine's path: the Start tab's `STAAD program`, else the environment variable `PLUTO_STAAD` that the frame
  workbook's own Run STAAD launcher reads ([[vault/arms/staad-run|staad-run]]), else where STAAD installs.

## Not known

- Whether macros may run under automation on the engineer's machine, which kind of Save As window the macro
  opens, and whether it needs a sheet selected. The first try of increment 3 may fail; the manual step remains.
- Nothing of increment 1 has run in Windows PowerShell 5.1, with Excel, or with STAAD: it is tested with a made-up
  program standing for the engine.

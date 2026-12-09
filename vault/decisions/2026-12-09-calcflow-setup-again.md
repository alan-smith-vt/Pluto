---
title: Setup writes the frame workbook again when the one the Start tab names is gone
status: current
created: 2026-12-09
---

*↑ [[vault/Pluto Home|Home]] › [[vault/decisions/Decisions map|Decisions map]]*

## What happened

On 2026-12-09 the engineer copied a STAAD model into a project's folder and deleted the frame workbook, to have a
new one made. `Setup.cmd` wrote none.

- **The cause.** In a folder that has `CalcFlow.xlsx`, Setup read the frame workbook's name from its Start tab and
  took it as the project's frame workbook, without looking whether the file was there. It wrote nothing, said
  `DONE: the project is set up` and `Open <the name> and finish the model there`. That the file was missing was a
  line in the log only.
- Run all, in that state, stops: `The frame workbook is not there`.

## Decision

Two things were put to the engineer in a dialog, and they chose:

- **The Start tab follows by itself.** When the frame workbook that is found or written has another name than the
  one that is gone, Setup changes the one cell, `Frame workbook` on the Start tab. Not: leave `CalcFlow.xlsx` alone
  and have the name typed.
- **Two STAAD models: stop and ask.** The model named like the deleted workbook is usually the old one, but Setup
  does not choose. It stops, lists them, says which was the deleted workbook's, and asks that one be kept in the
  folder. Not: take the one that is not the old one.

## What Setup does now

With the named frame workbook not in the folder, the frame workbook is found as on a first Setup:

| In the folder | Setup |
|---|---|
| one frame workbook | takes it as it is |
| none, and one `.std` | writes the workbook from it, under the model's own name; the model is left as it is |
| none, and several `.std` | stops, lists them, and says which was the model of the workbook that is gone |
| none, and no `.std` | stops |
| several frame workbooks | stops, as before |

- It says in each case that the workbook the Start tab names is not in the folder.
- **The same name** (a new model copied over the old `.std`): nothing of `CalcFlow.xlsx` changes.
- **Another name:** the one cell on Start is written in place (`EngineerWorkbook.SetSetting`, by `XlsxPatch`, the
  workbook is not built again), and the workbook as it was goes to `calcflow\backups` as
  `CalcFlow (before setup <date time>).xlsx`. Those copies count with a refresh's among the newest 20 that are kept.
  Excel calculates the workbook in full when it next opens it.
- **`CalcFlow.xlsx` open in Excel:** it is left, the frame workbook is written all the same, and the first thing
  under `What to do` is the name to type on Start.
- A frame workbook that is there is never looked past: with the named one in the folder, Setup is as it was.

## After it

- Run all starts from the new workbook: the model and the workbook are one, STAAD runs on the model, the results are
  read under the model's name. A model of another name is a new model to the calcs: the filled-in copies and PDFs of
  the one before go to `FilledInCalcs\Earlier\<its name>`
  ([[vault/decisions/2026-12-09-calcflow-filled-folder|2026-12-09-calcflow-filled-folder]]).
- The old model's own files (its `.std`, `.anl`, `.build.json`) are left in the folder: the tool deletes nothing.

## Verification

- Five tests in `Setup.Tests` on made-up models: the same model; a model of another name (one cell of the workbook
  differs, the copy is kept, Run all analyses the new model); two models; another frame workbook put in the folder;
  the workbook held open.
- Tried by hand on a copy of the sandbox project, all three cases, then Run all on two of them.
- The full suite on a copy of the tree, at the commit that holds this: 356 tests, 0 failed.
- **Not run:** Excel, Windows PowerShell 5.1. The workbook held open is stood in for by a file opened for reading
  with writing denied, as Excel holds one.

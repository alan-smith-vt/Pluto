---
title: The filled-in calcs sit in FilledInCalcs itself; the copies of a model before go to Earlier
status: current
created: 2026-12-09
---

*↑ [[vault/Pluto Home|Home]] › [[vault/decisions/Decisions map|Decisions map]]*

## Decision

Asked by the engineer on 2026-12-09, after their first Run all from the menu: the calcs were written to
`<project>\FilledInCalcs\<model>\`, and they wanted them in `<project>\FilledInCalcs\`, with the base plate models
in `FilledInCalcs\STD Models\`. Two things were put to them in a dialog, and they chose:

- **The copies already in `FilledInCalcs\<model>\`: left, and the calcs run again.** The tool does not move them
  (the other choice). Every calc runs once more into `FilledInCalcs`, each plate model is written and analysed
  again, and the folder from before is the engineer's to delete.
- **A model under a new name: the copies of the model before are set aside.** Before the first run on the newly
  named model they go to `FilledInCalcs\Earlier\<its name>\`, so that `FilledInCalcs` holds the model in use. (The
  other choices: one folder with nothing set aside, where a changed calc writes over its copy; or the folder per
  model kept for the models after the first.)

## Where things are now

| What | Where |
|---|---|
| the filled-in copy of each calc of the model in use | `<project>\FilledInCalcs\<template>_<connection>.xlsx` |
| its plate model and STAAD's results | `FilledInCalcs\STD Models\` |
| the copy of a calc taken out of the workbook | `FilledInCalcs\No longer used\` |
| the copies of a model before this one, with their `STD Models` and `No longer used` | `FilledInCalcs\Earlier\<its name>\` |
| the stamp of each copy (unchanged) | `calcflow\records\<model>\<calc>\s<step>....calcflow.json` |

## How it works

> [!info]- A newly named model (`CalcRunner.SetAside`, the first thing a run does)
> - **What moves:** every copy that a calc of another model still has in `FilledInCalcs` itself, and with each the
>   files of its plate model: every file of `STD Models` named as the copy (the `.std`, the `.anl`, whatever else STAAD
>   left under that name). The copies of calcs taken out of the workbook (`No longer used`) go with the latest of the
>   models set aside. A file the tool did not write stays where it is.
> - **The record follows:** the state row and the results files of each calc name the copy where it is now.
> - **A calc whose inputs are the same is carried** from there: its copy, its `.std` and its `.anl` are copied back
>   into `FilledInCalcs` (with the times they had) and nothing is calculated. A calc that changed is calculated, and
>   the copy of the model before stays in `Earlier` as it was.
> - **Nothing is written over.** A model's name used a second time finds `Earlier\<name>` holding files of the same
>   names: the copies then go to `Earlier\<name> (2)`.
> - **A file that cannot be moved** (open in Excel or in STAAD) stops the run before a calc is written: the closing
>   block lists each file with the reason. What could be moved stays moved, and the next run takes the rest.
> - **The run says it** under the calcs' line: how many copies of which model are now in which folder.

> [!info]- A project that has copies in a folder of its model (before this change)
> - A calc whose copy is not in `FilledInCalcs` itself is due once more (`its filled-in copy goes to FilledInCalcs`,
>   the rule that was there for the copies once kept inside the work folder).
> - The run says how many calcs ran once more, where each copy is kept now, and which folder is left for the
>   engineer to delete.
> - Such a copy is never carried to a later model, and never set aside: the tool leaves that folder alone.

## Not changed

- The name of a copy, the stamps, the summary (its links are written from where each copy is), the workbook's
  `Models` tab but for its paths, and what makes a calc due.
- A plate model of a calc taken out of the workbook stays in `STD Models` (as before): only its filled-in copy goes
  to `No longer used`.

## Verification

- Tests on made-up projects (`Run.Tests`, `Console.Tests`): the flat folder; a new model with every calc unchanged,
  and with one changed; a name used twice; a calc left on a model whose name comes back; a file that cannot be
  moved, then the run after it; the folder from before left alone, through one run and through a later model.
- The full suite on a copy of the tree: 339 tests, 0 failed; then one more test, and its two files run again.
- **Not run:** Excel, Windows PowerShell 5.1, a file really held open by Excel or STAAD (the test puts a file in the
  way of the folder), a path near Windows' limit (`Earlier\<name>\` adds to it).

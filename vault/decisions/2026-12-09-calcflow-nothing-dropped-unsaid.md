---
title: CalcFlow drops nothing typed without saying so, and every row of a batch has a copy to open
status: current
created: 2026-12-09
---

*↑ [[vault/Pluto Home|Home]] › [[vault/decisions/Decisions map|Decisions map]]*

## Decision

Decided by the engineer on 2026-12-09, from the faults the test users found
([[vault/audits/calcflow-test-user-review|calcflow-test-user-review]]). The engineer said which of the review's items
to build and in what order (the faults, the console, fewer runs to a first summary, compiling once), and chose
between two ways for each of three faults:

- **A cell given by hand that moved in the template: followed when the tool is sure, else set aside.**
  - A cell in `Input cells` or `Left out cells` is an address. When rows or columns are put into the template or
    taken out, it points at another cell, and a typed value went into the wrong one with Check saying nothing.
  - The tool keeps the label that sat beside each such cell. At a refresh, where that label is found in exactly
    one other place, the address is corrected and it is said.
  - Where the label is gone or stands in several places, the tool does not guess: the entry gets a `?` before
    it, is not used, and that template's calcs stop until the engineer has looked and taken the `?` away. What was
    typed for it stays on the tab.
  - Not chosen: always stopping, with every moved address the engineer's to correct.
- **A batch with more rows than its template's table holds: every copy is kept.**
  - Each beam end's rows can then be opened, and the summary links a beam end to a copy that holds its rows.
  - Not chosen: keeping only the copies with a governing or over-limit row, with "not kept" said for the rest.
- **A row of `2 Beam ends` whose beam is not in the model: kept until the engineer clears it.**
  - While it holds a connection the row stays, shown red, and Check stops on it. A row with no connection goes.
  - Not chosen: dropping it and stopping the run with a list of what went.

## Choices made by the builder, to be changed on the engineer's word

- **"Every copy" is for a batch,** a table of rows the tool writes. A calc of one beam end worked out once per load
  case still keeps the copy of the case that governs each check, as before: keeping one a case there would be a
  workbook per beam end per load case.
- **A refresh that could not carry something ends differently, and Run all stops on it.** What it lists as not
  carried: cells typed beside a table, and a tab that is not the tool's. Nothing is calculated until the engineer
  has looked; the next Run all carries on.
- **What goes with a deliberate change is said, and does not stop the run:** the values on a beam end's row when
  that beam end no longer calls the connection.
- **A column the template no longer has is kept while it holds a value or a Source that reads the model,** not
  only while it holds a value.
- **A result's cell that moved is not followed.** Check stops on it, as it did before, since a result is guarded by
  its label; its row on `Setup Results` is the engineer's to correct. Following it the way an input is followed
  was one of the review's suggestions and is not built.
- **A calc that came out invalid is said by every run** until its inputs change, with exit code 1; it was "up to
  date" at the second run.

## Also taken from the review, the same day

The engineer's third and fourth items, with the builder's choices in them:

- **A refresh writes a row for each connection that has none on its template's tab,** so the name is not typed a
  second time, and a connection with no row is a reason for Run all to refresh.
  - Run all then **waits once** for the rows it has just written, as it does for the beam ends it has just
    listed: a row left as it is runs on the template's own values, and that should be a choice.
  - **That stop lists what Check would stop on next** (a name that is on no tab, a unit that is missing), so that
    it is all put right in one go.
- **Check warns when a template in use takes no force of the model** and has a typed column with a force unit: its
  calcs run on what is typed, the same for every beam end and load case. A warning, not a stop: a template that is
  typed by design is the engineer's to judge.
- **The engine is compiled once and kept,** in a folder of the user's own
  (`<LocalApplicationData>\CalcFlow\engine`), under a name made from the sources themselves; a start loads it.
  - Where the folder cannot be used, or the assembly does not load, the sources are compiled as before.
  - `CALCFLOW_NO_CACHE` = 1 turns it off, `CALCFLOW_CACHE` names another folder.
  - On Windows PowerShell the Pluto lib is kept the same way, and the frame workbook's runner loads it too.
    **That path has never run:** it needs Windows PowerShell 5.1, which is not on the build machine.

## How it runs

- The workbook's side: "What a refresh carries" in [[vault/calcflow/calcflow-workbook|calcflow-workbook]].
- The run and the summary: "Validity, checks and records" and "The design summary" in
  [[vault/calcflow/calcflow-calc-stage|calcflow-calc-stage]].

## Not known

- **A workbook refreshed after its template changed, before this was built,** has the addresses as that refresh
  left them, and nothing to hold them against: the labels kept are the ones read then. Its hand-given cells are
  the engineer's to check once.
- **Excel.** None of it was run there: the red row, the `?` in a cell, the summary's links.
- **Windows PowerShell 5.1.** The kept assembly was run under PowerShell 7 only. Under 5.1 the compiler writes
  the file by the same command with one switch more; if that fails there, the start compiles as it always did.

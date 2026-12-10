---
title: Load sets: any named sets of load cases, a case in several, a template taking several
status: current
created: 2026-12-10
---

*↑ [[vault/Pluto Home|Home]] › [[vault/decisions/Decisions map|Decisions map]]*

## What was asked

On 2026-12-10 the engineer asked for different sets of load combinations for different templates: an anchorage
check takes other combinations than a weld check at the same beam end.

- **What there was.** One `Basis` a template (`Setup Templates`) and one a load case (`3 Load cases`), each LRFD or
  ASD from a list that took nothing else. A template with a Basis took the cases of that Basis. Two sets, with fixed
  names, a case in one of them.

## Decision

Put to the engineer in two dialogs; they chose:

- **Named sets, by template.** Any names. Each load case says which sets it is in; each template says which sets it
  takes. Not by connection (two connections of one template taking different sets), and not a Y/N column for each
  template on `3 Load cases`.
- **A case can be in several sets,** listed in its one cell, separated by commas.
- **A template can take several sets,** and takes the cases of all of them together: one calc a connection, as
  before. Not a calc for each set.
- **The column is called `Load sets`** on both tabs. What was typed under `Basis` is carried over; LRFD and ASD are
  set names like any other.
- **A case that names no set is taken by every template,** as before, and the run says so. Not: taken only by the
  templates that name no set; not: Check stops until every case names one. A case can then never drop out of a calc
  because a cell was left blank.

## How it works

| On | Column `Load sets` | Blank |
|---|---|---|
| `Setup Templates` (in the master) | the sets the template takes: `LRFD, Seismic` | the template takes every load case in use |
| `3 Load cases` (in each project) | the sets the case is in: `LRFD, Anchors` | the case is taken by every template |

- A template that names sets gets the load cases in use that are in one of them.
- Names are compared without regard to capitals or spaces around them. A comma or a semicolon separates them.
- The cell offers the names already in the workbook to pick from (the templates' first, then the cases'; LRFD and ASD
  while there is none), and takes any text.
- **Where each is typed.** The sets a template takes are a part of how the template is set up: typed in the master,
  they reach a project at Setup, and again with "Take the master's set-up". The sets of a load case belong to the
  project's model.
- **A workbook saved with the heading `Basis`** is read as it is (`ProjectBook.HeadNow`), and the next refresh heads
  the column `Load sets` with what was under it.
- **The library and the register** the tool writes for itself still call the column `Basis`
  (`LibrarySchema.TemplateColumns`, `RegisterSchema.ComboColumns`): it holds the names as typed. `LoadSets`
  (`cs/Register.cs`) reads a cell; `Planner.CasesFor` picks the cases.

## What Check says

A set name typed two ways would leave a case out of a calc without a word. So the names are held against one another:

| What | Check |
|---|---|
| a template in use whose sets no load case in use is in, and every case names a set | stops: the template would get no case |
| the same, and some cases name no set | a note: the template gets only those cases |
| a load case whose sets no template takes, while templates do take sets | a note: the templates that name sets leave it out |
| a template takes sets and some cases in use name none | a note, once: every template takes those |

## Verification

- `tests/Plan.Tests.ps1`: a case in one set and in two, a template taking two, one that names none, a case that
  names none, a template whose sets no case is in, LRFD and ASD as names.
- `tests/ProjectBook.Tests.ps1` (4): the headings and the lists to pick from; the names reach the library and the
  register and each calc gets its cases; Check's three messages; a workbook saved with `Basis` is read and refreshed.
- Tried by hand on a project the tool of before had made (headings `Basis`): sets typed under them, Run all (the
  anchorage calcs took cases 101 and 102, the welds and shear tabs 3 and 101, and their ratios followed), then a
  refresh (headings `Load sets`, everything carried).
- The full suite on a copy of the tree, PowerShell 7 on Linux, LibreOffice as the engine: 375 tests, 0 failed.
- **Not run:** Excel (the list in the cell, which must take a text that is not on it), Windows PowerShell 5.1.

## Seen, not changed

- **A template's sets are typed in the master and hidden in a project** (the set-up tabs of a project made from a
  master are hidden). A project that needs another set for one template shows the tab (`Set-up tabs` on Start) and
  types it there; "Take the master's set-up" would write the master's over it.
- **Which cases a calc took** is in the summary's `Forces used` tab, as before.

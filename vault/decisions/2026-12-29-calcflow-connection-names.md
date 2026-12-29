---
title: Naming a connection: what is joined, the check, which one; a rename in one place; the list in the order of the names
status: current
created: 2026-12-29
---

*↑ [[vault/Pluto Home|Home]] › [[vault/decisions/Decisions map|Decisions map]]*

## What was asked

On 2026-12-29 the engineer asked for an easy way to give connections short names that say what is connected and how,
so that the connections of the master can be picked in a project as if from a library. Their connections are mostly
welds between two shapes, a shape and a shear plate, or a shape and a base plate; sometimes the anchorage of a base
plate alone; sometimes a connection has a detail number and marks on a drawing, sometimes not.

- **What a name is to the tool.** Any text. It is what the list on `2 Beam ends` shows (the cells of `1 Connections`,
  top to bottom, nothing else beside them), a part of the file name of each filled-in copy and PDF, and the name in
  the summary and on the screen. A character a file name cannot hold (`/ \ : * ? " < > |`) becomes `_` there.
- **A connection is one check:** one template and one row of values. A column base is two connections, its weld and
  its anchorage, at the same beam end.

## Decision

Put to the engineer in one dialog; they chose:

- **A name starts with what is joined,** then the check, then which one. Not the check first, and not the detail
  first: the weld and the anchorage of one kind of joint then sit side by side in the list.
- **Which one** is the weld size, the number and size of the anchors, or a running number where nothing short tells
  two apart. Not the weld pattern.
- **A detail and its mark go in the name,** as its last part. Not in columns of their own.
- **From the tool:** a card that says how to name one; a connection renamed in one place; the list in the order of
  the names. **Not** a builder that puts a name together from picks.

## The pattern

`<what is joined> <check> <which one>`, a space between the parts.

| Part | Code | Means |
|---|---|---|
| What is joined | `W-W` | a W or I shape to a W shape (the member, a hyphen, what it is fixed to) |
| | `WT-W` | a WT to a W |
| | `W-SP` | a shape to a shear plate |
| | `W-BP` | a shape to its base plate |
| | `BP` | a base plate on its anchors |
| The check | `WLD` | a weld |
| | `ANC` | an anchorage |
| Which one | `F5` | the weld size: F and its sixteenths of an inch (a 5/16 fillet) |
| | `4x0.75` | the anchors: how many x their size |
| | `01`, `02` | a running number |
| | `D7-A` | from a drawing: D, the detail and its mark |

- Other shapes the same way (`HSS`, `L`, `C`, `PL`), and one short code for each kind of calc that is added.
- Examples: `W-W WLD F5`, `WT-W WLD F4`, `W-SP WLD F4`, `W-BP WLD F5`, `BP ANC 4x0.75`, `W-BP WLD D7-A`, `W-W WLD 01`.
- The tool reads nothing out of a name: the pattern is a habit, said on a card, not a rule Check holds.

## What was built

- **The card** (`ProjectBook.NamingCard`): a row of the `Help` tab, under the row of `1 Connections`, with the
  pattern, the codes and the examples; the first words of it in the note of the Connection cell and in the tab's one
  line.
- **The list in the order of the names** (`ProjectBook.ConnectionsSheet`): a refresh writes the rows of
  `1 Connections` by name, capitals aside, a number inside a name by its size (`F5` before `F10`), each row whole. A
  row with no name yet comes last. The order the rows were typed in is not kept.
- **A rename in one place** (`ProjectBook.Renames`, `ApplyRenames`): `1 Connections` has a column `New name`. A name
  typed there is the connection's from the next refresh:
  - on `1 Connections`, on its row of its template's tab, at every beam end that calls it, and on the tabs of beam
    ends; what was typed for it stays with it;
  - the saved workbook is changed as it is read, before a refresh looks anything up by name, so the rest of the
    refresh needs to know nothing of it;
  - the cell under `New name` is cleared, and the refresh says what it renamed and where;
  - **a name another connection has, or is given at the same refresh, is not given:** the cell stays as typed and
    the refresh says why. Two connections may swap names, or one take the name another leaves;
  - Run all refreshes for a new name that waits, and Check says that one waits.
- **The calcs of a renamed connection run once more** (`CalcRunner.RenamedDue`, `AsideRenamed`): a filled-in copy is
  named for its template, its connection and its beam end, so a step whose copy is named otherwise than the step is
  now is due. The copies under the name of before go to `FilledInCalcs\No longer used` with their PDFs. The same
  holds for a template that was renamed.
- **The screen's column of names** is as wide as the longest name shown, 12 characters at least.

## Seen, not changed

- **A project made before a connection was renamed in the master** has it under the name of before. "Take the
  master's set-up" brings a connection the project does not have by its name, so it would bring the renamed one as
  another connection beside the old. Rename it in the project too (the same `New name`), then take the set-up.
- **The rows of a template's tab** stay in the order they are in; only `1 Connections` is put in order.
- **A name with a character a file name cannot hold** is taken as before, with `_` in the file names. The card says
  to leave those out.

## Verification

- `tests/ProjectBook.Tests.ps1` (5): the card on the Help tab and beside the cell; the order of the names; a rename
  on every tab with what was typed kept, three at once of which one takes the name another leaves; names that clash;
  the calcs of a renamed connection run once more and the copies of before are set aside.
- Tried by hand on a copy of the demo project: four connections renamed, Run all, then three names that clash.
- The full suite on a copy of the tree, PowerShell 7 on Linux, LibreOffice as the engine: 380 tests, 0 failed.
- **Not run:** Excel, Windows PowerShell 5.1.

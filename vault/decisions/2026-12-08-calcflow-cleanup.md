---
title: CalcFlow cleanup: a guided workbook, one launcher with a menu, a console that reads as steps
status: current
created: 2026-12-08
---

*↑ [[vault/Pluto Home|Home]] › [[vault/decisions/Decisions map|Decisions map]]*

## Decision

Decided by the engineer on 2026-12-08, from previews of each choice, once a project had run through to the end on
their machine. The aim: a tool that is easy to learn, where a new user sees what must be filled in and little else.

- **Workbook: the guided layout.**
  - A project shows the tabs a job is worked on; the tabs a template is set up on once, and the tool's own, are in
    the workbook, hidden. A master shows the set-up tabs.
  - Rarely used columns are folded behind a `+`.
  - Each tab opens with one line of help.
  - The Start tab is a checklist with live counts and one button.
  - Tabs are renamed in plain words, in the order of the work. Template tabs keep their ID (`T002 ...`).
  - Four cell looks: yours to fill, still needed, filled for you, does not fit.
- **Launchers: one `CalcFlow.cmd` with a numbered menu** in a project's folder. The Start tab's button opens it;
  Enter runs Run all.
  - From the frame workbook CalcFlow needs two things only: write the STAAD model, and write the Pluto files and
    open them in the viewer.
  - The frame workbook on its own keeps STAAD, SAP2000 and the viewer, each to write and to run, behind a menu
    launcher of its own.
  - Launchers in folders already set up are left alone: the engineer deletes them.
- **Console: one line a step and one closing block** that says what to do; tab names and file names stand out; the
  working detail goes to a log file.

## Choices made by the builder, to be changed on the engineer's word

- **`Set-up tabs` on the Start tab** (Shown or Hidden) says whether a project shows its set-up tabs. Setup from a
  master writes Hidden; any other new workbook starts as Shown, since it is set up in itself.
- **Column headings stay as they are.** Tabs are renamed; what is typed under which heading is not.
- **The tool deletes nothing:** old launchers stay and keep working, and backup copies are moved out of sight, not
  pruned.
- **A group that is opened closes again at the next refresh,** which writes the workbook anew.
- **The tabs' new names:** `1 Connections`, `2 Beam ends`, `3 Load cases`, `Setup Templates`, `Setup Results`,
  `Setup Sign maps`. The engineer chose plain words in the order of the work, and that template tabs keep their
  ID; the words themselves are the builder's.
- **What waited for a refresh looks as "still needed" does** (orange): Run all refreshes by itself, so a fifth look
  for it would say nothing a user acts on differently.
- **A key column that is typed is yellow** (a connection's name), like every cell that is the engineer's to fill.
- **The refresh step is called Refresh** in the workbook's notes and messages; "Refresh config" was the name of a
  launcher that is no longer written.

## How it is built

Six parts, each tested and pushed, with a stop for the engineer's try after the second, the fifth and the sixth.
What each part does is in [[vault/calcflow/calcflow-workbook|calcflow-workbook]]. All six are built (the sixth on
2026-12-09, at the engineer's word to go on through the review's items without a stop between them).

- **The console's working lines were not reworded.** Every line a step printed is in the log as it was, and on the
  screen with `-Detail`; the layout is written beside them. Check's messages stay one sentence each, and are taken
  apart for the screen (where, what, fix) by one rule in `cs/Said.cs`, in place of fifty messages written twice.

## Not known

- How Excel shows the folded groups and the hidden tabs of a workbook written this way. LibreOffice and the Open
  XML check take them.

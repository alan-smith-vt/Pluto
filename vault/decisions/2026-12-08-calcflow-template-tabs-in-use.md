---
title: A project's CalcFlow workbook shows the template tabs in use and holds the others hidden
status: current
created: 2026-12-08
---

*↑ [[vault/Pluto Home|Home]] › [[vault/decisions/Decisions map|Decisions map]]*

## Decision

Decided by the engineer on 2026-12-07 and 08, from options put to them. A master `CalcFlow.xlsx` holds the marks of
every template, for all projects ([[vault/decisions/2026-12-03-calcflow-run-all|2026-12-03-calcflow-run-all]]); a
project uses a few of them, and its workbook had every template's tab.

- **A mark is in use when it is chosen at a beam end** on Model Config. Not by a list of its own, and not by a setting.
- **The tabs of the other templates stay in the workbook, hidden.** They are not left out: what is typed on them is
  kept, checked and used.
- **One rule for every project workbook,** made from a master or not. The master, which has no model, shows every tab.
- **A new mark on Connection Lib brings its template's tab up,** so its row can be typed.
- **A tab whose marks no beam end calls any more is hidden again** at the next refresh.
- **The tabs are hidden from the start,** right after Setup.

## The rule, as built

In a workbook tied to a model, a template's tab is shown when one of its marks is chosen at a beam end, or when one
of its marks is on Connection Lib and has no row on the tab yet. Otherwise it is hidden, and its tab of beam ends
with it. How it runs is in "The template tabs a project's workbook shows" of
[[vault/calcflow/calcflow-workbook|calcflow-workbook]].

## Choices made by the builder, to be changed on the engineer's word

- **Run all refreshes to bring a tab up, never to hide one.** A tab that is shown and not in use waits for the next
  refresh. Otherwise a tab unhidden by hand, to look at it, would make every Run all refresh.
- **Setup writes the project's workbook from the master through the refresh code,** in place of a copy of the file.
  One rule then decides the tabs, and the file is one the tool's own writer made. The cost: what a refresh does not
  keep (a column width changed by hand) is lost at Setup, one step earlier than before.
- **The Start tab's unit check lists the tabs that are shown.** A link on Start cannot open a hidden tab.
- **Check's rules are as they were:** it still reads every mark on Connection Lib, in use or not, so a master's
  unused marks can still give lines in a project. Each such line says its tab is hidden.

## Not known

- Whether Excel opens a workbook with hidden tabs written this way without a repair prompt, and lists them under
  Unhide. The Open XML check and LibreOffice take it. For the engineer's first try.
- Whether lines from Check about a master's unused marks are a nuisance in a real project.

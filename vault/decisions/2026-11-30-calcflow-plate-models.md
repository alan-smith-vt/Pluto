---
title: A base plate template that writes a STAAD plate model stays in the one workbook; its steps after the calc are manual or automatic
status: current
created: 2026-11-30
---

*↑ [[vault/Pluto Home|Home]] › [[vault/decisions/Decisions map|Decisions map]]*

## Decision

Decided by the engineer on 2026-11-30, from options put to them (one workbook with a list of models; a second workbook; a folder per model):

- **One workbook.** Everything stays in `CalcFlow.xlsx`; the plate models are listed on a tab of it.
- **One model per mark.**
- **The model files** go in `FilledInCalcs\<anl name>\STD Models\`, beside the filled-in calcs. (Since 2026-12-09 `FilledInCalcs\STD Models\`, without the folder of the model's name: [[vault/decisions/2026-12-09-calcflow-filled-folder|2026-12-09-calcflow-filled-folder]].)
- **Each step after the calc is Manual or Automatic**, chosen on the Start tab. Writing the `.std` could only be manual at first: the template's macro asks where to save, and the templates are not to be changed. Since 2026-12-07 it has both choices as well: with `Write models` = Automatic the tool runs the macro as it is and answers its windows ([[vault/decisions/2026-12-03-calcflow-run-all|2026-12-03-calcflow-run-all]], increment 3; not yet run in Excel). Running STAAD gets both choices.
- **After STAAD:** the largest plate stress is reported in the summary. What it is compared with is not settled, so no pass or fail yet.

## What such a template is

As the engineer described one (none is in this repo):
- a sheet of **plate data**: geometry, properties, attachment locations, typed;
- a sheet of **anchor checks** under a table of the **global** frame model's support reactions, with typed concrete inputs (edge distances, eccentricities, breakout widths);
- a sheet that **sets up the plate model**: plate thickness and two choices from lists (which loads go into the model: those of the anchor's largest ratio, or the enveloped ones; the attachment type). A macro writes a STAAD `.std` of the plate as shell elements from it.

So the anchor checks are an ordinary calc on the frame model's reactions, the macro has to run on the filled-in, calculated copy, and the plate model takes its loads from the workbook, not from CalcFlow.

## The process

1. Frame `.anl`, marks, Model Config and Load Cases, as before.
2. Run calcs fills each plate template per mark, calculates it, reads the anchor ratios back and keeps the filled-in copy.
3. The `.std` is written from that copy (manual; or by the tool, since 2026-12-07).
4. STAAD runs on each `.std` (Manual or Automatic).
5. The next run reads each plate model's `.anl` and reports its largest plate stress.

A run never redoes what is up to date: it stops where a manual step is waiting, says which files, and carries on next time.

## Four increments, each tried by the engineer before the next

1. **The plate template as an ordinary calc** (built 2026-11-30): see [[vault/calcflow/calcflow-workbook|calcflow-workbook]].
2. **The list of models and the "Write .std" step** (built 2026-12-01): a Models tab in the workbook (the filled-in copy, the name to save under, its full path to paste); the state of each model's files in the summary and in what the run says, since a workbook tab is rewritten only by Refresh config; "out of date" judged against the time the calc last ran; the `.std` and `.anl` carried with the copy to a new revision. See [[vault/calcflow/calcflow-workbook|calcflow-workbook]].
3. **Run STAAD** (built 2026-12-02): three Start settings (`Run STAAD`, `STAAD program`, `STAAD options`), passed to `run` as parameters; a launcher `Run STAAD.cmd` besides, as the engineer chose, since the `.std` is written by hand between the calcs and STAAD. The engine is run as Bentley's help gives it (`SProStaad.exe STAAD "<model>.std" /s`), a model at a time with a deadline. It is a plain program, so no stage of the Excel kind is used. Not tried on a real STAAD yet.
4. **The largest plate stresses** (built 2026-12-02, confirmed on a real output 2026-12-03, see below): read by the original plate parser of `scripts/lib` (`AnlStressParser`; [[vault/arms/staad-plate-results|staad-plate-results]]), not by a new one. The first plan called for "a small parser" and "a real layout first"; the engineer pointed out that the original reader already reads both element stress tables, which it does. It was extended to keep STAAD's printed von Mises and principal stresses beside its eight values, and `AnlPlateReader` runs the original parsers for a model's largest of each. The engineer's word on what to report: von Mises (top and bottom), the principal stresses, the bending moments per unit width. A made-up plate model (`scripts/lib/probes/plate-stress-probe.std`) was run once in STAAD as the repo's real sample.

   **Confirmed on the probe's output (2026-12-03),** STAAD.Pro 2025, and decided by the engineer from what it showed:
   - **The reading holds.** All five stress tables read, and what is read equals the maxima STAAD prints under each. The one misreading was a comment inside the probe's joint list, taken for a joint; the engineer had the original parser changed to pass over a comment in the input echo.
   - **A check of the reading, for every model:** what is read from each table is held against STAAD's own maxima under it. A mismatch is said; agreement is one cell (`Stress check`). It is a check that the parser has no error, not a check of the plate.
   - **What a model prints is what is reported:** the largest over the element centres when the centre table is printed, over the corners when the corner table is, both when both, none when none. So a plate model that prints no element stresses no longer waits: it has a note.
   - Corner values are higher than centre values on the probe (von Mises 37.45 ksi against 34.34), so the two are never mixed in one figure.

## Why not the alternatives

- **A second workbook** keeps the frame workbook untouched but splits marks and templates over two files.
- **A folder per model** reuses the most code but gives a folder per mark, and the workbook assumes beams.

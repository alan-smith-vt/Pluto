---
title: CalcFlow's summary is a design summary: STAAD's member code checks and an overview beside the connections and the plate models
status: current
created: 2026-12-03
---

*↑ [[vault/Pluto Home|Home]] › [[vault/decisions/Decisions map|Decisions map]]*

## Decision

The engineer asked on 2026-12-03 that the summary not be a connection summary only: it should report STAAD's member code check results too, and the plate results where they fit. Decided by them, from options put to them:

- **Members on two tabs:** one row per member with the check that governs it, and one row per member per `CHECK CODE` command.
- **A member is flagged by STAAD's own status, as printed.** The tool sets no limit of its own against a member's ratio (the Start tab's DCR limit stays the connections').
- **A new name and a first tab:** `Design_Summary_<date>.xlsx`, opening on an `Overview` that sums up connections, members and plate models.
- **The plate results keep their two tabs** (`Models`, `Model stresses`).

**Tried and taken out the same day:** the summary written as the process goes, with the members alone as soon as the model's results are read. The engineer asked for it, then had it removed: one file written twice in a process means a numbered copy when the first is open in Excel, and open files holding up the process. The summary is written once, with the calcs.

## Why it is a change of layout only

Nothing new is read. The member code checks have been read from the frame `.anl` since 2026-11-24 (the reader on branch `pipestress`) and listed in `Model_Data.xlsx`; the plate results have been in the summary since 2026-12-02. The summary gathers them.

## Choices made by the builder, to be changed on the engineer's word

- A member STAAD fails does not change the run's exit code: it stays about the calcs.
- Members are sorted by number, not worst first. The Overview names the worst.
- Every member of the model is listed, and one the file holds no code check result of says `Not checked`.
- A member's status is FAIL where any of its checks says so, even if the check with the largest ratio is another (a note says it).
- No summary is written before a connection is chosen, as before: it comes from a plan. Until then the member checks are in `Model_Data.xlsx`, and Run all's stop for the connections says so.
- The Connections tab is unchanged: no member ratio beside a beam end.

What it holds, tab by tab: "The design summary" in [[vault/calcflow/calcflow-calc-stage|calcflow-calc-stage]].

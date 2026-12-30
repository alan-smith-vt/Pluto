---
title: SAP controller — the one place Pluto drives SAP2000
status: current
created: 2026-10-02
---

*↑ [[vault/Pluto Home|Home]] › [[vault/arms/Arms map|Arms map]]*

**Rule:** every SAP2000 OAPI call in Pluto is C# in `scripts/sap/`, built on `SapSession.cs`.
Python never talks to SAP: it calls `scripts/sap/Run-Sap.ps1` through
`pythonTools/sap/tankbuilder/sap_cli.py`. **Before writing SAP code, find the capability in the
table below. If it is missing, add it to the C# (a method plus a runner switch), never to Python.**
This is the only route that runs on the production machine (no Python). Unified
2026-10-02. The Python `comtypes` driver `sap_api.py` and the C# proof of concept `SapPoc.cs` are in `archive/`.

## Files

| file | role |
|---|---|
| `SapSession.cs` | the controller: attach / start / new instance, open (`.sdb` or `.s2k` import), save as, run, run on a copy, case status, load cases, groups, counts, area local axes, input tables read back (`TableRows`, `WriteTablesS2k`), results → `.s2k` (`WriteResultsS2k`), self-test beam |
| `SapExport.cs` | whatever SAP holds → analysis mesh (`Mesh`, renumbered 1..N) → `model.s2k` + `labels.csv` for `SapToPluto` |
| `SapSurvey.cs` | read-only survey of a model (materials, sections, frames, links, joints, patterns, cases, combos, groups → TSVs), expansion-joint candidates, force export by group, the axis probe. Derives from `SapSession` |
| `SapRelease.cs` | HVAC link / direct release models, the synthetic duct test model. Uses a `SapSurvey` |
| `Import-SapApi.ps1` | dot-sourced by every runner: finds the install (`-SapDir`, `PLUTO_SAP_DIR`, else the newest `SAP2000 NN`), loads `SAP2000v1.dll`, compiles every `Sap*.cs` in one batch |
| `Run-Sap.ps1` | the general runner (below); Python's only entry point |
| `Run-SapSurvey.ps1`, `Run-SapRelease.ps1` | survey / candidates / forces / probe; release models (duct workflow) |

## Capabilities

| capability | C# | runner | used by |
|---|---|---|---|
| attach to the running SAP, else start one; `Run-Sap.ps1` closes a SAP it started unless `-KeepOpen` | `SapSession.AttachOrStart`, `Close` | every runner; `Run-Sap.ps1 [-KeepOpen]` | all |
| a second SAP whatever is running | `SapSession.NewInstance` | `Run-Sap.ps1 -NewInstance [-KeepOpen]` | `export_model.py --new-instance`, `Build-Frame.ps1 -Open` |
| open `.sdb` / import `.s2k` (+ save `.sdb`) | `Open` | `-Open X [-NoSaveSdb]` | `run_sap.py`, `offset_study.py`, `export_model.py` |
| import a `.s2k` stamped for another SAP version: a re-stamped copy, `%TEMP%\<name>.stamped.s2k`, its `.sdb` saved beside the original (2026-11-05) | `OpenStamped`, `Restamped` | `-Open X -Stamp` | `Build-Frame.ps1 -Open` (frame workbook) |
| run; run on a saved copy; only if results are missing | `Run`, `RunOnCopy`, `AllCasesFinished` | `-Run`, `-RunOnCopy <sdb>\|auto`, `-RunIfNeeded` | tank, export |
| shell local 1 axis in global | `AreaLocal1`, `WriteAreaLocal1` | `-AreaAxes <tsv>` | `run_sap.py` axes check |
| input tables read back (display precision) | `TableRows`, `WriteTablesS2k` | `-Tables "a;b" -TablesOut <s2k>` | `offset_study.py` (insertion points, gap props) |
| results at full precision, for every load case (no combinations): joint displacements (no reactions), shells (forces + face stresses), frame forces, link forces; a case with several saved steps becomes `<case>.<step>` per step, its last step only with `-FinalOnly` | `WriteResultsS2k` | `-Results <s2k> [-FinalOnly]` | tank `results.s2k` |
| model → viewer: mesh, model + results `.s2k`, `SapToPluto` | `SapExport` | `-Export <base\|folder> [-NoResults] [-FinalOnly] [-Cylindrical] [-NoViewerFile] [-ModelId <id>]` | `export_model.py` |
| survey, candidates, forces by group, axis probe | `SapSurvey` | `Run-SapSurvey.ps1` | duct workflow |
| link / direct release models, synthetic duct | `SapRelease` | `Run-SapRelease.ps1` | duct workflow |
| self test: 20 ft beam, 10 kip midspan → 5 kip, 50 kip-ft | `WriteTestBeamS2k` | `-SelfTest <dir>` | install check |

`Run-Sap.ps1` prints `[step]` progress lines and, on success, ends with `RESULT {json}` (version, counts,
groups, units, cases, output paths). A failure throws, with no `RESULT` line. That is what a program reads (Python,
`Build-Frame.ps1 -Open`), and it did not change on 2026-12-30, when a person at a console got the laid-out report
of the other runners ([[vault/arms/runner-console|runner-console]]; not yet run against a real SAP2000). Steps run in a fixed order:
attach → open → axes → run → tables → results → export.

## Facts the code relies on

- Stamp generated `.s2k` with the attached SAP's `Version()`: SAP 26 imports nothing from a file stamped 22.0.0, and `OpenFile` still returns 0.
- `RunAnalysis` needs a saved model and writes it. Use `RunOnCopy` when the opened file must stay untouched.
- `Results.*` return full doubles. `DatabaseTables.GetTableForDisplayArray` is display-rounded, so use it for input tables only.
- Numbers are written as `G17`. .NET Framework's `"R"` drops the last digit of some values, and its `double.Parse` is not correctly rounded either. With G17, a value read back in Python equals SAP's double exactly; checked against the retired Python writer on the example tank, where all 54k rows were identical.
- Nonlinear static output is set to step-by-step (`SetOptionNLStatic(2)`). The default envelope rows zero the principals and von Mises.
- PowerShell cannot call methods on the COM model or pass it to a constructor. Go through a C# method (`SapExport.BuildMesh(session)`).
- From Python: the runner's output goes to a log file and stdin is closed. A SAP started by the child inherits its handles, so reading a pipe to EOF would hang until SAP exits.

## Verified 2026-10-02 (SAP 26.3.0)

- Self test OK.
- `run_sap.py` on the example tank: the C# results writer equals the Python writer on the same analysed model. Every value in joints, shell forces, shell stresses and frames matched; only Python's junk `StepType=None` is gone.
- `export_model.py`: `model.s2k` / `results.s2k` equal value for value and the `.bin` is byte-identical to the Python exporter.
- `offset_study.py --run` (beam): the CSV is identical apart from 1e-15 run-to-run noise in one row.
- Axis probe as recorded 2026-09-14.
- Survey OK.
- Duct `Run-ReleaseCheck.ps1 -TestModel`: see the handoff.

## On the production machine

- 2026-11-05, SAP 24.2: `Build-Frame.ps1 -Open` ran `Run-Sap.ps1 -Open <s2k> -Stamp -NewInstance -KeepOpen` on an
  edited rack; its import log is in [[vault/arms/frame-workbook|frame-workbook]] (the first production import).

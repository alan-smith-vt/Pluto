---
title: STAAD.Pro plate results (what the original reader reads)
status: draft
created: 2026-12-02
---

*↑ [[vault/Pluto Home|Home]] › [[vault/arms/Arms map|Arms map]]*

# STAAD.Pro plate results

The oldest part of `scripts/lib` reads a plate model's results from STAAD's `.anl`. The viewer was built on it, and section cuts and the design spreadsheets ran from it. It had no note of its own until 2026-12-02, when CalcFlow needed a plate model's largest stresses and the question was whether a reader had to be written. It did not: this is what is there.

## What is read, and by what

All in `scripts/lib/readers/ANLReader.cs`, driven by `StaadModel` (`scripts/lib/StaadModel.cs`):

| Step | Class | From the `.anl` |
|---|---|---|
| The file's sections | `AnlIndexer.IndexFile` | the echoed commands that start a block: the input (JOINT COORDINATES, ELEMENT INCIDENCES SHELL, ELEMENT PROPERTY, groups, loads ...) and the prints, `PRINT ELEMENT STRESSES` and `PRINT ELEMENT JOINT STRESSES` among them |
| Each section's units | `AnlUnitStamper.StampUnits` | the `UNIT` commands in force where the section starts |
| Joints | `AnlNodeParser` | the input echo |
| Groups, thickness | `AnlGroupParser` (`ParseGroups`, `ParseThickness`) | `ELEMENT PROPERTY`, by element list or group, in inches |
| Shell elements | `AnlGeomParser.ParseElementSection` | three or four corners, with the thickness |
| **Plate stresses** | **`AnlStressParser`** | both stress tables, see below |
| Joint displacements | `AnlDispParser` | `PRINT JOINT DISPLACEMENTS` |

## The stress tables

`AnlStressParser.ParseSection` reads a `PRINT ELEMENT STRESSES` section (one point an element: its centre) and a `PRINT ELEMENT JOINT STRESSES` section (the centre, then each corner), per load case, into a `StressRecord` (`scripts/lib/Types.cs`):

- `elemID`, `LC`, and `node`: the corner's joint, or -1 for the centre;
- `Sf`, eight values in this order (`enum SC`): Sx, Sxy, SQx, Sy, SQy, Mx, Mxy, My. Sx, Sy, Sxy are the membrane stresses, SQx and SQy the transverse shear stresses, Mx, My, Mxy the bending moments per unit width;
- units: converted from the section's units to lb and in (`UnitConvert.ConvertStressRecord`): stresses in lb/in², moments in lb-in per in;
- `t`: the element's thickness;
- axes: the element's own, as STAAD prints them (`CoordFrame.Local`), or turned to the reference frame when the caller asks (`TransformToReference`).

How a table is walked: a line that starts with a number is a row (a comment in the input echo, which starts with its echo number and then a star, is passed over since 2026-12-03). The row and the line after it are one point (SQX SQY MX MY MXY, then VONT VONB SX SY SXY); the next line (TRESCAT TRESCAB) is let go; the lines that start with a word are passed over. In the joint table a corner's first line starts with `JOINT` and its second with the joint's number.

**Kept since 2026-12-02** (they were read off the table and dropped), on the same record, beside the eight values:
- `VonT`, `VonB`: the von Mises stress on the top and bottom face;
- `Top`, `Bot`: each face's SMAX, SMIN, TMAX and ANGLE, from the `TOP :` and `BOTT:` lines.

Nothing the parser read before has changed: the same lines are consumed in the same order, and the eight values of every record of the test file are the same from the library before and after (compared value by value). The new values do not turn with the axes, so the transform leaves them alone. Records made by interpolation or combination (`StressRecord.Lerp`, `LoadCombiner`) do not carry them.

## Who uses it

- `StaadModel`: loads a whole model (`loadCenterStresses`, `loadJointStresses`, `loadDisplacements`), builds the per-joint and per-centre dictionaries (`BuildStressDictionaries`, `BuildElemStressDictionary`), and keeps the index beside the `.anl` (`.anl.index.v2.json`).
- `scripts/Section-Cut.ps1` with `exporters/SectionCuts.cs`: section cuts through plates.
- `exporters/csv_exporters.cs`: the stress lists as CSV.
- `postProcessing/DsrCalculators.cs`, `loadCombos.cs`: design checks and combinations on the records.
- `writers/RawViewerWriter.cs` (`AppendStresses`), `writers/ViewerWriter.cs`: the viewer's per-corner fields ([[vault/format/raw-viewer-writer|raw-viewer-writer]], [[vault/viewer/Viewer overview|Viewer overview]]).
- **`readers/AnlPlateReader.cs`** (2026-12-02): the same parsers in the same order, with no cache and no step of its own, for a model's largest von Mises, principal stresses and bending moments, each with its element, corner or centre, and load case. CalcFlow reports them for the plate models its calcs write ([[vault/decisions/2026-11-30-calcflow-plate-models|2026-11-30-calcflow-plate-models]]). Since 2026-12-03:
  - the largest over the element centres and the largest over the corners are given apart (`Point`), so a model gives what it prints: centre values, corner values, both, or none with a note;
  - STAAD's own maxima under each table are read and held against what the parser read from that table (below);
  - a joint or an element given twice, or an element on a joint that is not there, is said in words.

## Checked on a real output (2026-12-03)

`scripts/lib/probes/plate-stress-probe.anl` is the output of the probe, run by the engineer in STAAD.Pro 2025 (25.00.01). It is the repo's real sample (`scripts/lib/probes/README.md` has what the probe holds).

- **Both tables read as written above,** under kip-inch and newton-millimetre units, with page breaks inside a table, a six-digit element number, triangles and a `LOAD LIST`.
- **STAAD's own maxima.** Each table ends with "MAXIMUM STRESSES AMONG SELECTED PLATES AND CASES": the largest and smallest principal stress, the largest shear, von Mises and Tresca, each with its plate and case, to seven digits. `AnlPlateReader` reads the block (`ReadPrinted`, from the end of the table's section) and compares, in the table's units (`Check`):
  - SMAX, SMIN and TMAX over all the table's records with STAAD's three;
  - von Mises over the table's centre records with STAAD's. Under the corner table STAAD's von Mises and Tresca maxima are still those of the centres, while its principal and shear maxima cover the corners.
  - A difference beyond 0.005 (the table prints two decimals) is a note that names the table, both values, and STAAD's plate and case. `TablesChecked` and `TablesAgree` count the tables. Tresca and the moments have nothing to be held against.
  - On the probe, all five tables agree.
- **A comment inside the echoed joint list was read as a joint.** The probe has one with three numbers in it; STAAD echoes it as `12. * ...`, and four numbers on a line are a joint. `AnlBlockParser.SkipToNextDataLine` now passes over a line that is an echo number, a dot and a star, for every table parser built on it. Still open: the line reader also ends a line at a semicolon, so numbers after a semicolon inside a comment would be read as a row.

## Not known, and to watch

- **One version of STAAD is checked:** STAAD.Pro 2025, on the probe's output. `scripts/calcflow/tests/fixtures/plate-demo.anl` (branch `CalcFlow`) is a smaller file laid out by hand before that output was in.
- **The viewer and the section cuts have not been run since** the parser was extended (2026-12-02) and since it passes over echoed comments (2026-12-03). Neither change touches a line a model without such comments has.
- **A force in newtons is converted by 0.2248** (`UnitConvert.ForceFactorToLb`), four digits where the kilonewton has seven (224.8089): a table printed in newtons reads 0.004% low. Left as it is; it is a finding.
- `StaadModel.AbsEqCases` takes the absolute value of the records of three fixed load case numbers. It is part of what the library was written for, and runs on every model it loads. `AnlPlateReader` does not go through it.
- **Every section is found by the command the file echoes** (`PRINT ELEMENT STRESSES`, `ELEMENT INCIDENCES SHELL`, ...). A model whose input echo is switched off gives no section at all: `AnlPlateReader` says of it what it says of a model with no shell elements (`PlateModel` false), and cannot tell the two apart.
- The table is walked by position, not by column heading. A layout that differs (another version of STAAD) would read wrong values; the comparison with STAAD's own maxima is what would show it, for the stresses.

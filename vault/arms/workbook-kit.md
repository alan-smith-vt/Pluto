---
title: Workbook kit (the machinery the CAESAR and SAP frame workbooks share)
status: current
created: 2026-11-05
---

*↑ [[vault/Pluto Home|Home]] › [[vault/arms/Arms map|Arms map]]*

# Workbook kit

`scripts/arms/workbook/Wb*.cs` is the machinery shared by:
- the CAESAR pipe workbook ([[vault/arms/pipe-workbook|pipe-workbook]]);
- the SAP frame workbook ([[vault/arms/frame-workbook|frame-workbook]]).

It was extracted on 2026-11-05 rather than copied, so a fix lands in both
([[vault/decisions/2026-11-05-frame-model|2026-11-05-frame-model]]). Each workbook keeps its own sheets, columns, kinds
and texts, and hands them to the kit.

> [!info]- The pieces
> | Type | File | What it does |
> |---|---|---|
> | `WbTheme` | `WbForm.cs` | Cell styles and conditional formats, created in a fixed order. Header colour groups are given by the workbook. |
> | `WbCol`, `WbForm` | `WbForm.cs` | A column (name, group, kind, list, hint, note). `Table` puts a column table on a sheet. Built-in kinds: `id text num pos nonneg int0 cos yesno list! list? ref`. An `id` column links a row to its object (never a row counter): the 300 rows below the data show `new` by formula once their next column is filled, so no Id is typed, and the readers take `new` as blank (`WbRead.Id`; the copied-Id rule and checks skip it). A workbook adds its own kinds through `KindRule` / `KindValidation` (CAESAR: `node catalog vector radius elemref`). `RefRows` is per book (it was a static). |
> | `WbStart` | `WbStart.cs` | The Start sheet (`Texts` holds the workbook's wording) and its run block (`WbLink`, `WbCommand`); `WbSheetInfo`, `WbCheck`. |
> | `WbCalc` | `WbStart.cs` | A hidden helper sheet with one row per input row: `At`, `Range`, `Count`, `Last`, and row templates (`Expand`: `[k] [k-] [k+] [k:] [k^] [k*]`). |
> | `WbRun` | `WbRun.cs` | Launchers beside the workbook and the Start sheet's command formulas. A workbook's subclass names its runner and launchers (`PipeWorkbookRun`). |
> | `WbBase` | `WbData.cs` | The hidden base model (`_pluto`), fingerprints, and `Same`. |
> | `WbRead`, `WbCols`, `WbReadCtx` | `WbData.cs` | Columns by header (the unit in brackets apart), cell text with its problem reported, `Raw` numbers and the header unit, list entries, Ids. |
> | `WbRefresh` | `WbData.cs` | The layout rebuilt with typed cells kept (formulas re-pointed, user columns and sheets kept, settings by name). |
> | `WbFormula` | `WbFormula.cs` | Values for formulas a script library saved without them. The workbook gives its input sheets. |
> | `WbPlot` | `WbPlot.cs` | The live 3D view's generic parts: `Param` (named cells right of the calc table), `Angles` (`pl_az` … `pl_sin_e` from the view's Direction, Azimuth, Elevation), the projection `U` / `V` (`pl_zup` makes Z vertical), `Window` (the drawing's extent `pl_minu` … `pl_h0`, the zoom and the two sliders, the window `pl_cu` `pl_cv` `pl_h`), `Pu` / `Pv` (a point as the picture plots it, in half windows), `Square` / `SquareSeries` (the frame and the axis triad, points columns AB:AM), `Controls` (title and the View block, C6:C8), `Zoom` (the Zoom block, the whole-model picture and the sliders, below), `Picture` (the chart at its place, axes fixed), `Key`, and the view list (`Views`, `ViewAz`, `ViewEl`). |
>
> Reused as they are:
> - `XlsxWriter.cs` (`XlsxBook`, `XlsxBookSheet`, styles, validations, charts);
> - the xlsx reader in `CaesarResults.cs` (`CaesarWorkbook`, `CaesarSheet`, `XlsxFormulaRefs`), generic despite its name.
>
> Still in the CAESAR workbook:
> - its fixed Lists layout (the `L*` constants);
> - its PlotCalc rows (bends, pieces placed by CAESAR's rules, its checks) and its PlotPts series. `WbPlot` was
>   extracted from them on 2026-11-05 for the frame workbook's 3D View; the gate below stayed byte-identical.

> [!info]- The gate
> The extraction had to leave every CAESAR workbook byte-identical. A mono harness writes 38 workbooks and records the
> model each one reads back as:
> - 13 test models, 2 examples, the sample `.cii` and the template;
> - each of those with and without the run block;
> - four refreshes: the sample and the template as written, an `e1` edited and saved by openpyxl (formulas with no
>   cached value), and an `e5` recalculated by LibreOffice.
>
> All four steps reproduced the baseline exactly, checked 2026-11-05:
> 1. form;
> 2. Start, run and calc;
> 3. base, read and refresh;
> 4. the formula evaluator.
>
> Launcher text and the Start formulas were compared separately: also identical. `Build-Pipe.ps1` `-Xlsx`, `-Refresh`
> and `-Cii` run under pwsh 7 through the `PLUTO_DLL` hook, now in `Build-Pipe.ps1` too. The PS 5.1 compile on the
> production machine is still to do.
>
> Byte identity depends on call order: style creation, then the conditional / validation / note / link order per sheet,
> then the sheet order. An adapter calls the kit in the old order.

> [!info]- The 3D view's zoom (2026-12-29, draft)
> **State:** built and checked through LibreOffice. **Not yet opened in Excel**: the scroll bars are the first form
> controls the writer makes, so the first open on a machine with Excel is the test.
>
> **Why sliders:** a box drawn with the mouse on the picture needs a macro, since a formula cannot see the mouse, and
> the production machines block macros. A scroll bar is a form control: it writes its position to a cell, and formulas
> read the cell.
>
> **How the picture zooms:**
> - The points sheet holds each point from the window's centre, in half windows (`WbPlot.Pu` / `Pv`).
> - The chart's axes are fixed at -1 .. 1 (`XlsxChart.AxisMin` / `AxisMax`). Excel and LibreOffice cut what lies
>   outside. Before, the points were in model units and the axes automatic.
> - The window (`WbPlot.Window`): half side `pl_h0 / pl_zoom`; centre = the point centred on (else the drawing's
>   middle) + slider x the drawing's half frame x (1 - 1 / zoom). So the sliders' full travel is the drawing's frame,
>   and at zoom 1 they do nothing.
>
> **The parts (`WbPlot.Zoom`):**
> - the Zoom cell (C, 1 to 1000 typed) and its slider (1 to 50) on the row below;
> - Centre on (C): a joint label (frame) or a node number (pipe);
> - the whole-model picture: a second chart, its line the picture's own points scaled back (`Ou` / `Ov`, points
>   columns AO:AP) and the window as an orange box (AR:AS);
> - two sliders along the picture's bottom and right edges, writing 0 .. 200 to `F3` and `F4`, which lie under the
>   picture. The picture's columns and rows get fixed sizes so the sliders sit on its edges.
>
> **The scroll bars in the file (`XlsxScrollBar`):** written in the sheet's legacy (VML) drawing only, as Excel 2007
> wrote them, beside the cell notes when a sheet has both. The linked cell is named with its sheet: LibreOffice read a
> bare `$C$17` as a cell of the first sheet. They are left out of a printout.
>
> **Checked (LibreOffice 24, the sample CAESAR job and the repo's rack):**
> - the package is well-formed, and LibreOffice reads three scroll bars with their ranges and linked cells;
> - unzoomed, the picture is what it was; the box is the whole frame;
> - zoom 5 on a node: the node is at the picture's middle, and every point is the unzoomed one, five times from it;
> - a slider at its end puts the box's edge on the frame's edge;
> - the whole-model line does not move with the zoom;
> - the pipe workbook still gives its source `.cii` byte for byte, and the frame workbook its `.s2k`.
>
> **Not known:** whether Excel opens the file without a repair prompt; whether the picture follows while a slider is
> dragged or when it is let go; how the sliders look at other screen scalings.

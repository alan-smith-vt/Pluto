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
> | `WbRun` | `WbRun.cs` | The launcher beside the workbook and the Start sheet's command formulas. One launcher, `<name>.cmd`, which opens the runner's menu: `MenuText`, `ForeignMenu` (a file of that name that is not Pluto's is never written over), `WriteMenu`; `HostMenu` for a project with a menu of its own. A workbook's subclass names its runner and the menu's steps (`PipeWorkbookRun`, `FrameWorkbookRun`). The runners' side is one file for both, `scripts\lib\WorkbookRun.ps1` (2026-12-29): `Write-Menu`, `Run-Menu` (`-Menu`) and `Show-Viewer` (`-View`: the viewer served with the model, following the workbook). |
> | `WbBase` | `WbData.cs` | The hidden base model (`_pluto`), fingerprints, and `Same`. |
> | `WbRead`, `WbCols`, `WbReadCtx` | `WbData.cs` | Columns by header (the unit in brackets apart), cell text with its problem reported, `Raw` numbers and the header unit, list entries, Ids. |
> | `WbRefresh` | `WbData.cs` | The layout rebuilt with typed cells kept (formulas re-pointed, user columns and sheets kept, settings by name). |
> | `WbFormula` | `WbFormula.cs` | Values for formulas a script library saved without them. The workbook gives its input sheets. |
> | `WbPlot` | `WbPlot.cs` | The live 3D view's generic parts: `Param` (named cells right of the calc table), `Angles` (`pl_az` … `pl_sin_e` from the view's Direction, Azimuth, Elevation), the projection `U` / `V` (`pl_zup` makes Z vertical), `Window` (the drawing's extent `pl_minu` … `pl_h0`, the zoom and the two sliders, the window `pl_cu` `pl_cv` `pl_h`), `Pu` / `Pv` (a point as the picture plots it, in half windows), `Square` / `SquareSeries` (the frame and the axis triad, points columns AB:AM), `Controls` (title and the View block, C6:C8), `Zoom` (the Zoom block, the whole-model picture and the sliders, below), `Picture` (the chart at its place, axes fixed), `In` (whether a point is in the window: a marker or a label outside it gets no point), `Figures` and `KeyAndNote` (the right panel), and the view list (`Views`, `ViewAz`, `ViewEl`). |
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

> [!info]- The 3D view's zoom and its sheet (2026-12-29)
> **State:** the first version opened in Excel without a prompt and its sliders worked (the user, 2026-12-29). The
> sheet was then laid out again the same day, for what Excel showed (below). **That layout is checked through
> LibreOffice only.**
>
> **Why sliders:** a box drawn with the mouse on the picture needs a macro, since a formula cannot see the mouse, and
> the production machines block macros. A scroll bar is a form control: it writes its position to a cell, and formulas
> read the cell.
>
> **How the picture zooms:**
> - The points sheet holds each point from the window's centre, in half windows (`WbPlot.Pu` / `Pv`).
> - The chart's axes are fixed at -1 .. 1 (`XlsxChart.AxisMin` / `AxisMax`). Excel and LibreOffice cut a line that
>   leaves them. Before, the points were in model units and the axes automatic.
> - A marker or a label outside the window gets no point (`WbPlot.In`: its value is `#N/A`). Excel does not cut those:
>   it stacked the node numbers of every point beyond the window along the picture's edge.
> - The window (`WbPlot.Window`): half side `pl_h0 / pl_zoom`; centre = the point centred on (else the drawing's
>   middle) + slider x the drawing's half frame x (1 - 1 / zoom). So the sliders' full travel is the drawing's frame,
>   and at zoom 1 they do nothing.
>
> **The sheet, three panels under the title:**
> - **left** (columns B:C): the View block, the workbook's own controls, then Zoom (`WbPlot.Zoom`): the Zoom cell
>   (1 to 1000 typed) with its slider (1 to 50) on the row below; Centre on (a joint label or a node number); the
>   whole-model picture, a second chart, its line the picture's own points scaled back (`Ou` / `Ov`, points columns
>   AO:AP) and the window an orange box (AR:AS); a slider down its right side and one under it, writing 0 .. 200 to two
>   cells that lie under it;
> - **middle** (from column F): the picture, with nothing on its edges;
> - **right** (from column S): the figures, the key and the note (`WbPlot.Figures`, `KeyAndNote`).
>
> **Why the sliders are on the small picture:** a slider is placed by cells, and the big picture by its size (19 cm,
> so it is exactly square). The two do not agree at every zoom, screen scaling and font, and in Excel the slider meant
> for the picture's right edge lay over it. The small picture fills its cells (`XlsxChart.ToCol` / `ToRow`, a
> two-cell anchor), so its sliders are on its edges whatever the sheet's zoom. It may be a little off square for
> that; the big one's scales stay exact.
>
> **The scroll bars in the file (`XlsxScrollBar`):** written in the sheet's legacy (VML) drawing only, as Excel 2007
> wrote them, beside the cell notes when a sheet has both. The linked cell is named with its sheet: LibreOffice read a
> bare `$C$17` as a cell of the first sheet. They are left out of a printout. `Flat` asks for no 3-D shading (Format
> Control's box, unticked); `Thick` and `Gap` make a slim bar inside its row or column (pixel offsets in the anchor), so
> the cells keep their size. A form control has no other styling.
>
> **Checked (LibreOffice 24, the sample CAESAR job and the repo's rack):**
> - the package is well-formed, and LibreOffice reads three scroll bars with their ranges and linked cells;
> - unzoomed, the picture is what it was; the box is the whole frame;
> - zoom 5 on a node: the node is at the picture's middle; the node numbers and restraint markers that remain are the
>   ones inside the window, and the line keeps its points outside (cut at the edge);
> - a slider at its end puts the box's edge on the frame's edge;
> - the pipe workbook still gives its source `.cii` byte for byte, and the frame workbook its `.s2k`, also after
>   `-Refresh`.
>
> **Not known:** how Excel draws this layout (the flat sliders above all: `NoThreeD` / `NoThreeD2` are written from
> the file format's description, not from a file Excel wrote); whether the picture follows while a slider is dragged
> or when it is let go.

using System;
using System.Collections.Generic;
using System.Globalization;

// WbPlot  --  the workbook kit's live 3D view (2026-11-05; from the CAESAR workbook's 3D View, 2026-10). A workbook draws
// its model as an Excel XY chart that follows the sheets as they are edited: a hidden calc sheet works out each
// point's projection, a hidden points sheet lays the chart's series out, and a view sheet holds the controls, the
// figures, a key and the chart. What is generic lives here:
//   Param       a named cell right of the calc table (name, formula, what it is)
//   Angles      pl_az pl_elev pl_cos_a pl_sin_a pl_cos_e pl_sin_e, from the view's Direction / Azimuth / Elevation
//   U V         the projection of (x, y, z) on the view plane; pl_zup (a named cell) makes Z the vertical axis
//   Window      pl_minu pl_maxu pl_minv pl_maxv pl_cu0 pl_cv0 pl_h0: the whole drawing's extent and its square frame;
//               pl_zoom pl_px pl_py: the view's zoom and its two sliders; pl_cu pl_cv pl_h: the window, the square
//               the picture shows; pl_ou pl_ov: the window's centre on the whole-model picture
//   Pu Pv       a projected u or v as the picture plots it: from the window's centre, in half windows. The chart's axes
//               are fixed at -1 .. 1 (Axes), so Excel and LibreOffice cut what lies outside the window: that is the
//               zoom (2026-12-29). Before it the points were in model units and the axes automatic.
//   Square      the frame (the window's square) and the axis triad, on the points sheet (columns AB:AC and AE:AM,
//               rows 2-3), and their chart series
//   Controls    the view sheet's title, subtitle and the View block (rows 5-8, C6:C8)
//   Zoom        the view sheet's Zoom block: the Zoom cell and its slider, Centre on, and the whole-model picture
//               with the window drawn on it as an orange box and a slider along its bottom and its right edge. The
//               sliders are scroll bars (XlsxScrollBar): no macro. The small picture fills its cells, so its sliders
//               stay on its edges at any zoom of the sheet; the big one has nothing beside it and keeps its size.
//   Key         a key: a coloured symbol and a label per row
// The view sheet (2026-12-29): a left panel (columns B:C: the View block, the workbook's own controls, Zoom), the
// picture from column PicCol at the panel's first row, and a right panel from column SideCol (figures, key, notes).
// The title and its line above run across all three.
// C# 5.

public sealed class WbPlot
{
    readonly XlsxBook _b;
    readonly XlsxBookSheet _calc;
    readonly string _calcName;
    readonly int _pc;
    int _pr = 1;

    // the parameters go at column `col` (0-based) of the calc sheet, from its second row
    public WbPlot(XlsxBook b, XlsxBookSheet calc, string calcName, int col) { _b = b; _calc = calc; _calcName = calcName; _pc = col; }

    // a named cell: its name, formula and a note, one row each
    public void Param(string name, string formula, string what)
    {
        _calc.Set(_pr, _pc, name, XlsxBook.Bold); _calc.SetFormula(_pr, _pc + 1, formula, 0); _calc.Set(_pr, _pc + 2, what, XlsxBook.Note);
        _b.Names[name] = _calcName + "!$" + XlsxBook.Column(_pc + 1) + "$" + (_pr + 1);
        _pr++;
    }
    public void Widths() { _calc.Width(_pc, 12); _calc.Width(_pc + 2, 40); }

    // the view angles: vs = the view sheet's reference; names / az / el = the Lists ranges of the views and their angles
    public void Angles(string vs, string names, string az, string el)
    {
        Param("pl_az", "IF(" + vs + "!$C$6=\"Custom\",N(" + vs + "!$C$7),IFERROR(INDEX(" + az + ",MATCH(" + vs + "!$C$6," + names + ",0)),45))", "azimuth, deg");
        Param("pl_elev", "IF(" + vs + "!$C$6=\"Custom\",N(" + vs + "!$C$8),IFERROR(INDEX(" + el + ",MATCH(" + vs + "!$C$6," + names + ",0)),35.264))", "elevation, deg");
        Param("pl_cos_a", "COS(RADIANS(pl_az))", "");
        Param("pl_sin_a", "SIN(RADIANS(pl_az))", "");
        Param("pl_cos_e", "COS(RADIANS(pl_elev))", "");
        Param("pl_sin_e", "SIN(RADIANS(pl_elev))", "");
    }

    // the projection of (x, y, z): u across, v up the view. x y z are formula terms (wrapped in brackets when compound)
    public static string U(string x, string y, string z) { return x + "*pl_cos_a-" + Zz(y, z) + "*pl_sin_a"; }
    public static string V(string x, string y, string z) { return Yy(y, z) + "*pl_cos_e-(" + x + "*pl_sin_a+" + Zz(y, z) + "*pl_cos_a)*pl_sin_e"; }
    static string Zz(string y, string z) { return "IF(pl_zup,-" + y + "," + z + ")"; }
    static string Yy(string y, string z) { return "IF(pl_zup," + z + "," + y + ")"; }

    // the view sheet's places (0-based): the picture's top left cell and its side; the columns kept for it (wide enough
    // together at any font Excel falls back to); the right panel's first column
    public const int PicCol = 5, PicRow = 4, PicCols = 12, SideCol = 18;
    public const double PicCm = 19;
    // the points sheet's columns of the whole-model picture: its line (AO:AP, row for row a line of the picture) and
    // the window's box (AR:AS, rows 2-6)
    public const int OvCol = 40, BoxCol = 43;
    // the Zoom block's rows, from its first (0-based): the whole-model picture's first row and its height in rows
    const int OvRow = 5, OvRows = 19;
    // a slider's thickness (pixels)
    const int SliderPx = 13;
    // the cells the two sliders beside the whole-model picture write to (0 .. 200, 100 the middle): two cells under
    // that picture
    static string PanCell(int zoomRow, int k) { return "$C$" + (zoomRow + OvRow + 2 + k).ToString(CultureInfo.InvariantCulture); }

    // the window. us, vs: the u and v ranges of the drawing (comma-separated); view: the view sheet's reference;
    // zoomRow: the Zoom block's first row there (0-based); cenU, cenV: formulas for the point the view centres on (an
    // error or a blank: the drawing's middle)
    public void Window(string us, string vs, string view, int zoomRow, string cenU, string cenV)
    {
        string z = view + "!$C$" + (zoomRow + 2).ToString(CultureInfo.InvariantCulture), px = view + "!" + PanCell(zoomRow, 0), py = view + "!" + PanCell(zoomRow, 1);
        Param("pl_minu", "MIN(" + us + ")", "the drawing's extent");
        Param("pl_maxu", "MAX(" + us + ")", "");
        Param("pl_minv", "MIN(" + vs + ")", "");
        Param("pl_maxv", "MAX(" + vs + ")", "");
        Param("pl_cu0", "(pl_minu+pl_maxu)/2", "its centre");
        Param("pl_cv0", "(pl_minv+pl_maxv)/2", "");
        Param("pl_h0", "MAX(pl_maxu-pl_minu,pl_maxv-pl_minv,1E-6)/2*1.12", "half its square frame (equal scales)");
        Param("pl_zoom", "IF(ISNUMBER(" + z + "),MAX(1,MIN(1000," + z + ")),1)", "zoom: 1 the whole drawing");
        Param("pl_px", "IF(ISNUMBER(" + px + "),MAX(-1,MIN(1,(" + px + "-100)/100)),0)", "the slider under the whole model: -1 left .. 1 right");
        Param("pl_py", "IF(ISNUMBER(" + py + "),MAX(-1,MIN(1,(100-" + py + ")/100)),0)", "the slider beside it: -1 down .. 1 up");
        Param("pl_bu", "IFERROR(" + cenU + "+0,pl_cu0)", "where the sliders start from: the point centred on, else the middle");
        Param("pl_bv", "IFERROR(" + cenV + "+0,pl_cv0)", "");
        // at zoom 1 the window is the whole drawing; zoomed, the sliders' full travel is the drawing's frame
        Param("pl_cu", "IF(pl_zoom<=1,pl_cu0,pl_bu+pl_px*pl_h0*(1-1/pl_zoom))", "the window's centre");
        Param("pl_cv", "IF(pl_zoom<=1,pl_cv0,pl_bv+pl_py*pl_h0*(1-1/pl_zoom))", "");
        Param("pl_h", "pl_h0/pl_zoom", "half the window's side");
        Param("pl_ou", "(pl_cu-pl_cu0)/pl_h0", "the window's centre on the whole-model picture");
        Param("pl_ov", "(pl_cv-pl_cv0)/pl_h0", "");
    }

    // a projected u or v as the picture plots it: from the window's centre, in half windows
    public static string Pu(string u) { return "(" + u + "-pl_cu)/pl_h"; }
    public static string Pv(string v) { return "(" + v + "-pl_cv)/pl_h"; }
    // a point of the picture (a cell of the points sheet) on the whole-model picture
    public static string Ou(string pu) { return pu + "/pl_zoom+pl_ou"; }
    public static string Ov(string pv) { return pv + "/pl_zoom+pl_ov"; }

    // TRUE for a plotted point (u, v: cells or terms in half windows) inside the window. A marker or a label outside it is
    // given no point: Excel cuts a line at the picture's edge, but stacks the labels of points beyond it along the edge
    public static string In(string pu, string pv) { return "AND(ABS(" + pu + ")<=1.02,ABS(" + pv + ")<=1.02)"; }

    // a chart's axes fixed at the window, so what lies outside it is cut
    public static void Axes(XlsxChart ch) { ch.AxisMin = -1; ch.AxisMax = 1; }

    // the points sheet's frame (AB:AC: the window's corners) and axis triad (AE:AM), rows 2-3, in half windows; their
    // headers are the caller's
    public static void Square(XlsxBookSheet pts)
    {
        pts.Set(1, 27, -1.0); pts.Set(1, 28, -1.0); pts.Set(2, 27, 1.0); pts.Set(2, 28, 1.0);
        // the axis triad, bottom left: X, Y, Z of the model projected like the model
        string[][] axes = { new[] { "1", "0", "0", "X" }, new[] { "0", "1", "0", "Y" }, new[] { "0", "0", "1", "Z" } };
        for (int a = 0; a < 3; a++)
        {
            string x = axes[a][0], y = axes[a][1], z = axes[a][2];
            string pu = "(" + U(x, y, z) + ")", pv = "(" + V(x, y, z) + ")";
            int c0 = 30 + a * 3;
            pts.Set(1, c0, -0.82); pts.Set(1, c0 + 1, -0.82);
            pts.SetFormula(2, c0, "-0.82+0.13*" + pu, 0); pts.SetFormula(2, c0 + 1, "-0.82+0.13*" + pv, 0);
            pts.Set(2, c0 + 2, axes[a][3]);
        }
    }

    // the frame's and the triad's series (P: the points sheet's reference with its "!")
    public static void SquareSeries(XlsxChart ch, string P)
    {
        Func<string, int, int, string> rng = (c, r0, r1) => P + "$" + c + "$" + r0 + ":$" + c + "$" + r1;
        ch.Series.Add(new XlsxChartSeries { Name = "Frame", X = rng("AB", 2, 3), Y = rng("AC", 2, 3), InLegend = false });
        string[] axisColor = { "1565C0", "2E7D32", "C62828" };
        for (int a = 0; a < 3; a++)
        {
            string cu = XlsxBook.Column(30 + a * 3), cv = XlsxBook.Column(31 + a * 3), cl = XlsxBook.Column(32 + a * 3);
            ch.Series.Add(new XlsxChartSeries { Name = "XYZ"[a] + " axis", X = rng(cu, 2, 3), Y = rng(cv, 2, 3), Line = axisColor[a], LineWidth = 1.75, Labels = rng(cl, 2, 3), LabelColor = axisColor[a], LabelSize = 9, InLegend = false });
        }
    }

    // the view sheet's head and its View block: Direction (C6, a list), Azimuth and Elevation (C7, C8, for Custom)
    public static void Controls(WbTheme t, XlsxBookSheet view, string subtitle, string viewList, string directionPrompt)
    {
        view.ShowGrid = false;
        view.TabColor = "6A1B9A";
        // a margin, the left panel (labels, values), the whole-model picture's slider, a gap; the picture's columns; a
        // gap; the right panel
        view.Width(0, 2.5); view.Width(1, 24); view.Width(2, 28); view.Width(3, 3); view.Width(4, 3);
        for (int k = 0; k < PicCols; k++) view.Width(PicCol + k, 9);
        view.Width(PicCol + PicCols, 3); view.Width(SideCol, 24); view.Width(SideCol + 1, 22);
        view.Set(1, 1, "3D view", t.Title); view.Height(1, 30);
        view.Set(2, 1, subtitle, t.Subtitle);
        view.Set(4, 1, "View", t.Section); view.Style(4, 2, t.Section);
        view.Set(5, 1, "Direction", t.Label); view.Set(5, 2, "Iso", t.Value);
        view.Validate("C6", new XlsxValidation { Type = "list", Formula1 = viewList, PromptTitle = "View", Prompt = directionPrompt, ErrorTitle = "A view", Error = "Pick a view from the list." });
        view.Set(6, 1, "Azimuth (deg)", t.Label); view.Set(6, 2, 45, t.Value);
        view.Set(7, 1, "Elevation (deg)", t.Label); view.Set(7, 2, 35.264, t.Value);
        foreach (string a in new[] { "C7", "C8" })
            view.Validate(a, new XlsxValidation { Type = "decimal", Operator = "between", Formula1 = "-360", Formula2 = "360", PromptTitle = "Custom view", Prompt = "Used when the view is Custom. Azimuth turns the model about the vertical axis; elevation tilts it toward you (90 = from above).", ErrorTitle = "Degrees", Error = "An angle in degrees, -360 to 360." });
        view.Conditional("C7:C8", "$C$6<>\"Custom\"", t.Muted);
    }

    // the Zoom block, from row `row` (0-based). Rows: the heading; Zoom (C, the cell its slider writes); the slider;
    // Centre on (C); a caption; the whole-model picture over OvRows rows of B:C with a slider down its right side
    // (column D); a slider under it. P: the points sheet's reference with its "!"; lineLast: the last row of the
    // whole-model line (columns OvCol, OvCol + 1 there, which the caller fills with Ou / Ov of its line points); vs:
    // the view sheet's reference, which the sliders' cells are named with (LibreOffice read a bare $C$17 as a cell of
    // the first sheet). Returns the row after the block.
    public const int ZoomRows = OvRow + OvRows + 2;
    public static int Zoom(WbTheme t, XlsxBookSheet view, string vs, XlsxBookSheet pts, string P, int row, int lineLast, string centreLabel, string centrePrompt, string centreList)
    {
        CultureInfo inv = CultureInfo.InvariantCulture;
        Func<int, string> c = r => "C" + (r + 1).ToString(inv);
        view.Set(row, 1, "Zoom", t.Section); view.Style(row, 2, t.Section);
        view.Set(row + 1, 1, "Zoom", t.Label); view.Set(row + 1, 2, 1, t.Value);
        view.Validate(c(row + 1), new XlsxValidation { Type = "decimal", Operator = "between", Formula1 = "1", Formula2 = "1000", PromptTitle = "Zoom",
            Prompt = "Drag the slider below, or type a number: 1 shows the whole model, 5 a fifth of its width. Then drag the sliders beside the small picture to move.", ErrorTitle = "Zoom", Error = "A number from 1 to 1000." });
        // (the sliders are flat and slim, inside their cells: the rows keep their height, which the right panel shares)
        view.ScrollBars.Add(new XlsxScrollBar { Col = 1, Row = row + 2, ToCol = 3, ToRow = row + 3, Min = 1, Max = 50, Value = 1, Page = 5, Flat = true, Thick = SliderPx, Gap = 3,
                                                Link = vs + "!$C$" + (row + 2).ToString(inv) });
        view.Set(row + 3, 1, centreLabel, t.Label); view.Set(row + 3, 2, "", t.Value);
        var cv = new XlsxValidation { PromptTitle = centreLabel, Prompt = centrePrompt };
        if (centreList != null) { cv.Type = "list"; cv.Formula1 = centreList; cv.ShowError = false; }
        view.Validate(c(row + 3), cv);
        view.Set(row + 4, 1, "The orange box is what the picture shows. Drag the two sliders to move it.", t.Small);
        view.Merge("B" + (row + 5).ToString(inv) + ":C" + (row + 5).ToString(inv));

        // the whole-model picture: the model's line, and the window as a box
        pts.Set(0, OvCol, "whole u", XlsxBook.Header); pts.Set(0, OvCol + 1, "whole v", XlsxBook.Header);
        pts.Set(0, BoxCol, "box u", XlsxBook.Header); pts.Set(0, BoxCol + 1, "box v", XlsxBook.Header);
        string[] su = { "-", "+", "+", "-", "-" }, sv = { "-", "-", "+", "+", "-" };
        for (int i = 0; i < 5; i++)
        {
            pts.SetFormula(1 + i, BoxCol, "pl_ou" + su[i] + "1/pl_zoom", 0);
            pts.SetFormula(1 + i, BoxCol + 1, "pl_ov" + sv[i] + "1/pl_zoom", 0);
        }
        Func<int, int, int, string> rng = (col, r0, r1) => P + "$" + XlsxBook.Column(col) + "$" + r0.ToString(inv) + ":$" + XlsxBook.Column(col) + "$" + r1.ToString(inv);
        int top = row + OvRow, end = top + OvRows;
        // it fills B:C over its rows, which are 15 points high: about square (the box on it may be a little off
        // square where a font makes the columns narrower; the big picture's scales are exact)
        var ov = new XlsxChart { Col = 1, Row = top, ToCol = 3, ToRow = end, Legend = false };
        Axes(ov);
        ov.Series.Add(new XlsxChartSeries { Name = "Whole model", X = rng(OvCol, 2, lineLast), Y = rng(OvCol + 1, 2, lineLast), Line = "546E7A", LineWidth = 1, InLegend = false });
        ov.Series.Add(new XlsxChartSeries { Name = "Window", X = rng(BoxCol, 2, 6), Y = rng(BoxCol + 1, 2, 6), Line = "F57C00", LineWidth = 2, InLegend = false });
        view.Charts.Add(ov);
        for (int r = top; r <= end; r++) view.Height(r, 15);
        // the cells the two sliders write, under the whole-model picture; the sliders along its right side and under it
        view.Set(top + 1, 2, 100); view.Set(top + 2, 2, 100);
        view.ScrollBars.Add(new XlsxScrollBar { Col = 3, Row = top, ToCol = 4, ToRow = end, Horizontal = false, Min = 0, Max = 200, Value = 100, Page = 20, Flat = true, Thick = SliderPx, Link = vs + "!" + PanCell(row, 1) });
        view.ScrollBars.Add(new XlsxScrollBar { Col = 1, Row = end, ToCol = 3, ToRow = end + 1, Min = 0, Max = 200, Value = 100, Page = 20, Flat = true, Thick = SliderPx, Link = vs + "!" + PanCell(row, 0) });
        return row + ZoomRows;
    }

    // the picture's chart, at its place, its axes fixed at the window
    public static XlsxChart Picture()
    {
        var ch = new XlsxChart { Col = PicCol, Row = PicRow, WidthCm = PicCm, HeightCm = PicCm, Legend = false };
        Axes(ch);
        return ch;
    }

    // the right panel's figures, from row `row` (0-based): its heading and a row per {label, formula}; the row named
    // amber (its number above 0), or -1. Returns the row after them (one left blank)
    public static int Figures(WbTheme t, XlsxBookSheet view, int row, string[][] figs, int amber)
    {
        CultureInfo inv = CultureInfo.InvariantCulture;
        view.Set(row, SideCol, "Figures", t.Section); view.Style(row, SideCol + 1, t.Section);
        for (int i = 0; i < figs.Length; i++) { view.Set(row + 1 + i, SideCol, figs[i][0], t.Label); view.SetFormula(row + 1 + i, SideCol + 1, "IFERROR(" + figs[i][1] + ",\"-\")", t.Stat); }
        if (amber >= 0)
        {
            string cell = XlsxBook.Column(SideCol + 1) + (row + 1 + amber + 1).ToString(inv);
            view.Conditional(cell, "AND(ISNUMBER(" + cell + ")," + cell + ">0)", t.Amber);
        }
        return row + 1 + figs.Length + 1;
    }

    // the right panel's key, from row `row`: its heading and a row per {symbol, colour, label}; then a note under it,
    // over `noteRows` rows of the panel. Returns the row after the note
    public static int KeyAndNote(XlsxBook b, WbTheme t, XlsxBookSheet view, int row, string[][] legend, string note, int noteRows)
    {
        CultureInfo inv = CultureInfo.InvariantCulture;
        view.Set(row, SideCol, "Key", t.Section); view.Style(row, SideCol + 1, t.Section);
        for (int i = 0; i < legend.Length; i++)
        {
            view.Set(row + 1 + i, SideCol, legend[i][0], b.Style(new XlsxStyle { Bold = true, Color = legend[i][1], Align = "center" }));
            view.Set(row + 1 + i, SideCol + 1, legend[i][2], t.Body);
        }
        int at = row + 1 + legend.Length + 1;
        view.Set(at, SideCol, note, t.Small);
        view.Merge(XlsxBook.Column(SideCol) + (at + 1).ToString(inv) + ":" + XlsxBook.Column(SideCol + 1) + (at + noteRows).ToString(inv));
        return at + noteRows;
    }

    // the views a Direction list offers, and their azimuth and elevation (degrees)
    public static readonly string[] Views = { "Iso", "Plan", "Front", "Side", "Custom" };
    public static readonly double[] ViewAz = { 45, 0, 0, 90, 45 }, ViewEl = { 35.264, 90, 0, 0, 35.264 };

    public static string Num(double v) { return v.ToString("R", CultureInfo.InvariantCulture); }
}

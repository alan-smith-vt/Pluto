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
//   Limits      pl_x0 pl_x1 pl_y0 pl_y1 pl_z0 pl_z1, from the view's six limit cells (blank: none); InBox tests a point
//   Window      pl_minu pl_maxu pl_minv pl_maxv: the extent of what is shown; pl_cu pl_cv: the window's centre (that
//               extent's, or the point the view centres on); pl_zoom; pl_h: half the window's side
//   Pu Pv       a projected u or v as the chart plots it: from the window's centre, in half windows. The chart's axes
//               are fixed at -1 .. 1 (WbPlot.Axes), so Excel and LibreOffice cut what lies outside the window: that
//               is the zoom (2026-12-29). Before it the points were in model units and the axes automatic.
//   Square      the frame (the window's square) and the axis triad, on the points sheet (columns AB:AC and AE:AM,
//               rows 2-3), and their chart series
//   Controls    the view sheet's title, subtitle and the View block (rows 5-8, C6:C8)
//   Zoom        the view sheet's Zoom block: Zoom, Centre on, and the limits X / Y / Z from - to
//   Key         the view sheet's key: a coloured symbol and a label per row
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

    // the limits: the six cells from C(row + 1) down the view sheet (X from, X to, Y from, Y to, Z from, Z to; row is
    // 0-based), each open when blank. A millionth of slack keeps a point typed on a limit inside it.
    public void Limits(string vs, int row)
    {
        string[] names = { "pl_x0", "pl_x1", "pl_y0", "pl_y1", "pl_z0", "pl_z1" };
        for (int i = 0; i < 6; i++)
        {
            string cell = vs + "!$C$" + (row + i + 1).ToString(CultureInfo.InvariantCulture);
            bool low = i % 2 == 0;
            Param(names[i], "IF(ISNUMBER(" + cell + ")," + cell + (low ? "-" : "+") + "1E-6," + (low ? "-" : "") + "1E+300)", i == 0 ? "the limits (blank: none)" : "");
        }
    }

    // TRUE for a point inside the limits
    public static string InBox(string x, string y, string z)
    {
        return "AND(" + x + ">=pl_x0," + x + "<=pl_x1," + y + ">=pl_y0," + y + "<=pl_y1," + z + ">=pl_z0," + z + "<=pl_z1)";
    }

    // the window. us, vs: the u and v ranges of what is shown (comma-separated); zoom: the view's Zoom cell; cenU, cenV:
    // formulas for the point the view centres on (an error or a blank: the middle of what is shown)
    public void Window(string us, string vs, string zoom, string cenU, string cenV)
    {
        Param("pl_minu", "MIN(" + us + ")", "the extent of what is shown");
        Param("pl_maxu", "MAX(" + us + ")", "");
        Param("pl_minv", "MIN(" + vs + ")", "");
        Param("pl_maxv", "MAX(" + vs + ")", "");
        Param("pl_zoom", "IF(ISNUMBER(" + zoom + "),IF(" + zoom + ">0," + zoom + ",1),1)", "zoom (1: all that is shown)");
        Param("pl_cu", "IFERROR(" + cenU + "+0,(pl_minu+pl_maxu)/2)", "the window's centre");
        Param("pl_cv", "IFERROR(" + cenV + "+0,(pl_minv+pl_maxv)/2)", "");
        Param("pl_h", "MAX(pl_maxu-pl_minu,pl_maxv-pl_minv,1E-6)/2*1.12/pl_zoom", "half the window's side (equal scales)");
    }

    // a projected u or v as the chart plots it: from the window's centre, in half windows
    public static string Pu(string u) { return "(" + u + "-pl_cu)/pl_h"; }
    public static string Pv(string v) { return "(" + v + "-pl_cv)/pl_h"; }

    // the chart's axes: fixed at the window, so what lies outside it is cut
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
        view.Width(0, 2); view.Width(1, 22); view.Width(2, 26); view.Width(3, 2);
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

    // the Zoom block, from row `row` (0-based): its heading, Zoom (C(row + 2)), Centre on (C(row + 3)) and the six limits
    // (C(row + 4) .. C(row + 9)); returns the row after it. centreList: a list formula for Centre on, or null
    public const int ZoomRows = 9;
    public static int Zoom(WbTheme t, XlsxBookSheet view, int row, string centreLabel, string centrePrompt, string centreList, string lenUnit, string what)
    {
        Func<int, string> c = r => "C" + (r + 1).ToString(CultureInfo.InvariantCulture);
        view.Set(row, 1, "Zoom", t.Section); view.Style(row, 2, t.Section);
        view.Set(row + 1, 1, "Zoom", t.Label); view.Set(row + 1, 2, 1, t.Value);
        view.Validate(c(row + 1), new XlsxValidation { Type = "decimal", Operator = "between", Formula1 = "0.01", Formula2 = "10000", PromptTitle = "Zoom",
            Prompt = "1 shows all that is drawn; 4 shows a quarter of its width, four times larger. What falls outside the picture is cut at its edge.", ErrorTitle = "Zoom", Error = "A number from 0.01 to 10000." });
        view.Set(row + 2, 1, centreLabel, t.Label); view.Set(row + 2, 2, "", t.Value);
        var cv = new XlsxValidation { PromptTitle = centreLabel, Prompt = centrePrompt };
        if (centreList != null) { cv.Type = "list"; cv.Formula1 = centreList; cv.ShowError = false; }
        view.Validate(c(row + 2), cv);
        string[] axes = { "X", "Y", "Z" };
        for (int i = 0; i < 6; i++)
        {
            int r = row + 3 + i;
            view.Set(r, 1, axes[i / 2] + (i % 2 == 0 ? " from" : " to") + " (" + lenUnit + ")", t.Label); view.Set(r, 2, "", t.Value);
            view.Validate(c(r), new XlsxValidation { Type = "decimal", Operator = "between", Formula1 = "-1E+300", Formula2 = "1E+300", PromptTitle = "Limits",
                Prompt = "Blank: no limit. With limits, only " + what + " are drawn, and the picture fits them. Zoom and Centre on then work within that.", ErrorTitle = "A limit", Error = "A coordinate (a number), or blank." });
        }
        return row + ZoomRows;
    }

    // the key, from row `row` (0-based): {symbol, colour, label} per row
    public static void Key(XlsxBook b, WbTheme t, XlsxBookSheet view, int row, string[][] legend)
    {
        for (int i = 0; i < legend.Length; i++)
        {
            view.Set(row + i, 1, legend[i][0], b.Style(new XlsxStyle { Bold = true, Color = legend[i][1], Align = "center" }));
            view.Set(row + i, 2, legend[i][2], t.Body);
        }
    }

    // the views a Direction list offers, and their azimuth and elevation (degrees)
    public static readonly string[] Views = { "Iso", "Plan", "Front", "Side", "Custom" };
    public static readonly double[] ViewAz = { 45, 0, 0, 90, 45 }, ViewEl = { 35.264, 90, 0, 0, 35.264 };

    public static string Num(double v) { return v.ToString("R", CultureInfo.InvariantCulture); }
}

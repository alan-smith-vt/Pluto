// AnlPlateReader.cs -- the largest plate stresses of a STAAD model, from its .anl.
//
// Nothing is parsed here. The file is read by the original plate parsers of this lib, run in the order StaadModel
// runs them:
//   AnlIndexer.IndexFile, AnlUnitStamper.StampUnits          the sections of the file and each one's units
//   AnlNodeParser, AnlGroupParser (groups, thickness),
//   AnlGeomParser.ParseElementSection                        the joints and the shell elements, from the input echo
//   AnlStressParser                                          PRINT ELEMENT STRESSES and PRINT ELEMENT JOINT STRESSES:
//                                                            a record per element (its centre), per corner where the
//                                                            joint table is printed, and per load case
// StaadModel itself is not used: it keeps its index in a cache written through the .NET Framework's JSON serializer,
// and it carries steps of the work it was written for. This reader keeps nothing on disk and changes no record.
//
// What comes back, for a model's summary (CalcFlow, 2026-12-02): the largest of each of these, with the element, the
// corner (or the centre) and the load case it was found at:
//   von Mises on the top face and on the bottom face          as STAAD prints them (VONT, VONB)
//   SMAX (the largest), SMIN (the smallest), TMAX (the largest), over both faces   as printed (the TOP / BOTT lines)
//   MX, MY, MXY: the largest in size, with its sign            bending moments per unit width
// Stresses in ksi, moments in kip-in per in. The values are in each element's own axes, as STAAD prints them.
//
// What a model prints is what is reported (the engineer, 2026-12-03): the largest over the element centres, and
// apart from them the largest over the corners when the corner table is printed. A file with no stress table gives
// none, and a note.
//
// A check on the reading itself (2026-12-03): under each table STAAD prints its own maxima ("MAXIMUM STRESSES AMONG
// SELECTED PLATES AND CASES"). They are read here and held against what the parser read from that table, in the
// table's own units: SMAX, SMIN and TMAX over all its records, von Mises over its centre records (under a corner
// table STAAD's von Mises and Tresca maxima are still those of the centres; seen on the probe's real output,
// STAAD.Pro 2025). A difference beyond the table's two decimals is a note.
// C# 5 (Windows PowerShell 5.1 Add-Type, warnings are errors).

using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;

public sealed class PlateStressRow
{
    public string Quantity = "";     // "Von Mises, top" ...
    public string Point = "";        // Centre | Corner: the records it is the largest of
    public double Value;
    public string Unit = "";         // ksi | kip-in/in
    public int Element;
    public int Joint;                // the corner's joint; 0: the element's centre
    public string Face = "";         // top | bottom | "" (a moment has no face)
    public int LoadCase;

    public string Where { get { return "element " + Element.ToString(CultureInfo.InvariantCulture) + (Joint > 0 ? " at joint " + Joint.ToString(CultureInfo.InvariantCulture) : " (centre)"); } }
}

// the maxima STAAD prints under one stress table, in that table's own units
public sealed class PlatePrintedMax
{
    public int Number;                       // the table's place among the file's stress tables, from 1
    public string Table = "";                // the command it was printed by
    // largest principal, smallest principal, largest shear, largest von Mises, largest Tresca
    public readonly double[] Value = new double[5];
    public readonly int[] Plate = new int[5], Case = new int[5];
}

public sealed class PlateStressResult
{
    public string Source = "";
    public bool PlateModel = true;                                 // false: the file's input echo has no shell elements
    public int Joints, Elements;
    public int CentreRecords, CornerRecords;                       // records read from the two tables
    public readonly List<string> Tables = new List<string>();      // the stress print commands found, in the file's order
    public readonly List<int> TableRecords = new List<int>();      // the records read from each
    public readonly List<PlatePrintedMax> Printed = new List<PlatePrintedMax>();   // STAAD's own maxima, a table each
    public int TablesChecked, TablesAgree;                         // tables held against STAAD's maxima, and how many agree
    public readonly List<string> Differences = new List<string>(); // what differs (each is among Notes too)
    public readonly List<int> LoadCases = new List<int>();         // the load cases the records cover
    public readonly List<PlateStressRow> Largest = new List<PlateStressRow>();
    public readonly List<string> Problems = new List<string>();    // why there is nothing to report
    public readonly List<string> Notes = new List<string>();       // what was read short of everything

    public bool Ok { get { return Problems.Count == 0; } }
}

public static class AnlPlateReader
{
    public const string StressUnit = "ksi", MomentUnit = "kip-in/in";
    public const string Centre = "Centre", Corner = "Corner";

    public static PlateStressResult Read(string anlPath)
    {
        var r = new PlateStressResult();
        r.Source = Path.GetFullPath(anlPath);
        List<AnlSection> sections = AnlIndexer.IndexFile(anlPath, false, null);
        AnlUnitStamper.StampUnits(anlPath, sections);

        // the joints and the elements, as StaadModel.ParseGeometry reads them
        AnlSection nodeSection = sections.Find(s => s.Name.ToUpper().Contains("JOINT COORDINATES"));
        AnlSection elemSection = sections.Find(s => s.Name.ToUpper().Contains("ELEMENT INCIDENCES"));
        if (nodeSection == null || elemSection == null)
        {
            // the sections are found by the commands the file echoes: a model whose echo is switched off reads the same
            r.PlateModel = elemSection != null;
            r.Problems.Add(elemSection == null
                ? "the file has no shell elements (no ELEMENT INCIDENCES in its input echo): it is not a plate model, or its input is not echoed"
                : "the file has no JOINT COORDINATES in its input echo");
            return r;
        }
        var anp = new AnlNodeParser(anlPath);
        anp.Quiet = true;
        anp.ParseSection(nodeSection);
        var nodes = new Dictionary<int, Node>();
        foreach (Node n in anp.Nodes)
        {
            if (nodes.ContainsKey(n.id)) { r.Problems.Add("joint " + n.id.ToString(CultureInfo.InvariantCulture) + " is given twice in the file's input echo (JOINT COORDINATES): the model cannot be read"); return r; }
            nodes[n.id] = n;
        }
        r.Joints = nodes.Count;
        var grp = new AnlGroupParser(anlPath);
        foreach (AnlSection s in sections.FindAll(x => x.Name.ToUpper().Contains("GROUP"))) grp.ParseGroups(s);
        foreach (AnlSection s in sections.FindAll(x => x.Name.ToUpper().Contains("ELEMENT PROPERTY"))) grp.ParseThickness(s);
        var geo = new AnlGeomParser(anlPath);
        geo.Quiet = true;
        try { geo.ParseElementSection(elemSection, nodes, grp.Thickness); }
        catch (KeyNotFoundException) { r.Problems.Add("an element of the file's input echo (ELEMENT INCIDENCES) names a joint that is not in its JOINT COORDINATES: the model cannot be read"); return r; }
        var elems = new Dictionary<int, Element>();
        foreach (Element e in geo.Elements)
        {
            if (elems.ContainsKey(e.id)) { r.Problems.Add("element " + e.id.ToString(CultureInfo.InvariantCulture) + " is given twice in the file's input echo (ELEMENT INCIDENCES): the model cannot be read"); return r; }
            elems[e.id] = e;
        }
        r.Elements = elems.Count;
        if (elems.Count == 0) { r.Problems.Add("no shell element could be read from the file's input echo"); return r; }
        if (geo.NoThickness.Count > 0)
            r.Notes.Add(geo.NoThickness.Count.ToString(CultureInfo.InvariantCulture) + " element(s) have no thickness in the input echo (ELEMENT PROPERTY)");

        // the two tables, as StaadModel.LoadOrBuildStresses reads them, in the elements' own axes
        List<AnlSection> stress = sections.FindAll(s => { string n = s.Name.ToUpper(); return n.Contains("ELEMENT") && n.Contains("STRESSES"); });
        if (stress.Count == 0)
        {
            // (what a model prints is what is reported: this one prints none)
            r.Notes.Add("the model prints no element stresses (no PRINT ELEMENT STRESSES or PRINT ELEMENT JOINT STRESSES after its analysis): no plate stress is reported");
            return r;
        }
        var asp = new AnlStressParser(anlPath);
        foreach (AnlSection s in stress)
        {
            r.Tables.Add(s.Name);
            int from = asp.Stresses.Count;
            asp.ParseSection(s, elems, CoordFrame.Local, false);
            r.TableRecords.Add(asp.Stresses.Count - from);
            // STAAD's own maxima under the table, held against what was read from it
            PlatePrintedMax printed = ReadPrinted(anlPath, s);
            if (printed == null) continue;
            printed.Number = r.Tables.Count; printed.Table = s.Name;
            r.Printed.Add(printed);
            Check(r, printed, asp.Stresses, from, s);
        }
        r.Notes.AddRange(r.Differences);
        List<StressRecord> recs = asp.Stresses;
        r.CentreRecords = recs.Count(x => x.node <= 0);
        r.CornerRecords = recs.Count - r.CentreRecords;
        if (recs.Count == 0) { r.Problems.Add("the element stress table(s) of the file (" + string.Join("; ", r.Tables.Distinct().ToArray()) + ") gave no row that reads"); return r; }
        r.LoadCases.AddRange(recs.Select(x => x.LC).Distinct().OrderBy(x => x));

        // the largest of each, in ksi and kip-in per in (the records are in lb and in)
        Func<double, double> ksi = v => UnitConvert.StressFromCanonical(v, ForceUnit.Kip, LengthUnit.Inch);
        Func<double, double> kip = v => UnitConvert.ForceFromCanonical(v, ForceUnit.Kip);
        var best = new Dictionary<string, PlateStressRow>(StringComparer.Ordinal);
        var order = new List<string>();
        // bigger: the new value takes the place of the one held
        Action<string, string, StressRecord, string, double, Func<double, double, bool>> take = (quantity, unit, rec, face, value, bigger) =>
        {
            if (double.IsNaN(value) || double.IsInfinity(value)) return;
            // (the centres and the corners are reported apart: a row for each of a quantity)
            string point = rec.node > 0 ? Corner : Centre, key = point + "|" + quantity;
            PlateStressRow held;
            if (!best.TryGetValue(key, out held)) held = null;
            if (held != null && !bigger(value, held.Value)) return;
            var row = new PlateStressRow();
            row.Quantity = quantity; row.Point = point; row.Unit = unit; row.Value = value; row.Face = face;
            row.Element = rec.elemID; row.Joint = rec.node > 0 ? rec.node : 0; row.LoadCase = rec.LC;
            best[key] = row;
        };
        Func<double, double, bool> more = (a, b) => a > b, less = (a, b) => a < b, larger = (a, b) => Math.Abs(a) > Math.Abs(b);
        int vonRead = 0, faceRead = 0;
        foreach (string q in new[] { "Von Mises, top", "Von Mises, bottom", "SMAX", "SMIN", "TMAX", "MX", "MY", "MXY" }) order.Add(q);
        foreach (StressRecord rec in recs)
        {
            if (!float.IsNaN(rec.VonT) || !float.IsNaN(rec.VonB)) vonRead++;
            take("Von Mises, top", StressUnit, rec, "top", ksi(rec.VonT), more);
            take("Von Mises, bottom", StressUnit, rec, "bottom", ksi(rec.VonB), more);
            if (rec.Top != null || rec.Bot != null) faceRead++;
            foreach (var face in new[] { new KeyValuePair<string, float[]>("top", rec.Top), new KeyValuePair<string, float[]>("bottom", rec.Bot) })
            {
                if (face.Value == null) continue;
                take("SMAX", StressUnit, rec, face.Key, ksi(face.Value[0]), more);
                take("SMIN", StressUnit, rec, face.Key, ksi(face.Value[1]), less);
                take("TMAX", StressUnit, rec, face.Key, ksi(face.Value[2]), more);
            }
            take("MX", MomentUnit, rec, "", kip(rec.Sf[(int)SC.Mx]), larger);
            take("MY", MomentUnit, rec, "", kip(rec.Sf[(int)SC.My]), larger);
            take("MXY", MomentUnit, rec, "", kip(rec.Sf[(int)SC.Mxy]), larger);
        }
        foreach (string point in new[] { Centre, Corner })
            foreach (string q in order) { PlateStressRow row; if (best.TryGetValue(point + "|" + q, out row)) r.Largest.Add(row); }
        if (vonRead < recs.Count)
            r.Notes.Add((recs.Count - vonRead).ToString(CultureInfo.InvariantCulture) + " of " + recs.Count.ToString(CultureInfo.InvariantCulture) + " record(s) have no von Mises value");
        if (faceRead < recs.Count)
            r.Notes.Add((recs.Count - faceRead).ToString(CultureInfo.InvariantCulture) + " of " + recs.Count.ToString(CultureInfo.InvariantCulture) + " record(s) have no principal stresses (no TOP / BOTT line was read for them)");
        return r;
    }

    // every token of the line as a number, or none when one of them is not
    static double[] Numbers(string line)
    {
        string[] t = line.Split(new[] { ' ', '\t' }, StringSplitOptions.RemoveEmptyEntries);
        var v = new double[t.Length];
        for (int i = 0; i < t.Length; i++)
            if (!double.TryParse(t[i], NumberStyles.Float, CultureInfo.InvariantCulture, out v[i])) return new double[0];
        return v;
    }

    // The maxima STAAD prints after a stress table (null: it printed none, or not as five numbers):
    //          **** MAXIMUM STRESSES AMONG SELECTED PLATES AND CASES ****
    //             MAXIMUM       MINIMUM       MAXIMUM       MAXIMUM       MAXIMUM
    //            PRINCIPAL     PRINCIPAL       SHEAR       VONMISES       TRESCA
    //             STRESS        STRESS        STRESS        STRESS        STRESS
    //
    //          3.768441E+01 -3.804737E+01  1.434341E+01  3.433770E+01  3.804737E+01
    // PLATE NO.       3             3             3             3             3
    // CASE  NO.       1             1             1             1             1
    // They close the table, so the end of its section is read; a page header may stand between the lines.
    static PlatePrintedMax ReadPrinted(string anlPath, AnlSection s)
    {
        const int Tail = 16384;
        long from = Math.Max(s.StartOffset, s.EndOffset - Tail);
        var buf = new byte[(int)(s.EndOffset - from)];
        using (var fs = new FileStream(anlPath, FileMode.Open, FileAccess.Read, FileShare.Read))
        {
            fs.Seek(from, SeekOrigin.Begin);
            int got = 0, n;
            while (got < buf.Length && (n = fs.Read(buf, got, buf.Length - got)) > 0) got += n;
        }
        string[] lines = Encoding.ASCII.GetString(buf).Split('\n');
        int at = -1;
        for (int i = 0; i < lines.Length; i++)
            if (lines[i].IndexOf("MAXIMUM STRESSES AMONG", StringComparison.OrdinalIgnoreCase) >= 0) at = i;
        if (at < 0) return null;
        var p = new PlatePrintedMax();
        bool values = false, plates = false, cases = false;
        for (int i = at + 1; i < lines.Length && i < at + 40 && !cases; i++)
        {
            string line = lines[i].Trim();
            if (!values)
            {
                double[] v = Numbers(line);
                if (v.Length != 5) continue;
                Array.Copy(v, p.Value, 5);
                values = true;
                continue;
            }
            bool isPlate = line.StartsWith("PLATE", StringComparison.OrdinalIgnoreCase), isCase = line.StartsWith("CASE", StringComparison.OrdinalIgnoreCase);
            if (!isPlate && !isCase) continue;
            int no = line.IndexOf("NO.", StringComparison.OrdinalIgnoreCase);
            double[] ids = no < 0 ? new double[0] : Numbers(line.Substring(no + 3));
            if (ids.Length != 5) continue;
            for (int k = 0; k < 5; k++) { if (isPlate) p.Plate[k] = (int)ids[k]; else p.Case[k] = (int)ids[k]; }
            if (isPlate) plates = true; else cases = true;
        }
        return values && plates ? p : null;
    }

    // What the parser read from one table, held against STAAD's own maxima for it, in the table's units. The table
    // prints two decimals and the records are single precision, so that much may differ.
    static void Check(PlateStressResult r, PlatePrintedMax p, List<StressRecord> recs, int from, AnlSection s)
    {
        Func<double, double> own = v => UnitConvert.StressFromCanonical(v, s.Force, s.Length);
        double smax = double.NaN, smin = double.NaN, tmax = double.NaN, von = double.NaN;
        Func<double, double, bool, double> keep = (held, v, larger) => double.IsNaN(v) ? held : double.IsNaN(held) ? v : larger ? Math.Max(held, v) : Math.Min(held, v);
        for (int i = from; i < recs.Count; i++)
        {
            StressRecord rec = recs[i];
            foreach (float[] face in new[] { rec.Top, rec.Bot })
            {
                if (face == null) continue;
                smax = keep(smax, own(face[0]), true);
                smin = keep(smin, own(face[1]), false);
                tmax = keep(tmax, own(face[2]), true);
            }
            if (rec.node > 0) continue;
            von = keep(von, own(rec.VonT), true);
            von = keep(von, own(rec.VonB), true);
        }
        string[] what = { "the largest principal stress (SMAX)", "the smallest principal stress (SMIN)", "the largest shear stress (TMAX)", "the largest von Mises stress at the centres" };
        double[] read = { smax, smin, tmax, von };
        int compared = 0, differ = 0;
        for (int k = 0; k < 4; k++)
        {
            if (double.IsNaN(read[k])) continue;
            compared++;
            if (Math.Abs(read[k] - p.Value[k]) <= 0.0051 + 1e-5 * Math.Abs(p.Value[k])) continue;
            differ++;
            r.Differences.Add("stress table " + p.Number.ToString(CultureInfo.InvariantCulture) + " (" + p.Table + "): " + what[k] + " read is " + read[k].ToString("0.00", CultureInfo.InvariantCulture) +
                ", and STAAD prints " + p.Value[k].ToString("0.00###", CultureInfo.InvariantCulture) + " for plate " + p.Plate[k].ToString(CultureInfo.InvariantCulture) + ", case " + p.Case[k].ToString(CultureInfo.InvariantCulture) + " (in the table's units)");
        }
        if (compared == 0) return;
        r.TablesChecked++;
        if (differ == 0) r.TablesAgree++;
    }
}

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
// What comes back, for a model's summary (CalcFlow, 2026-12-02): the largest of each of these over every record, with
// the element, the corner (or the centre) and the load case it was found at:
//   von Mises on the top face and on the bottom face          as STAAD prints them (VONT, VONB)
//   SMAX (the largest), SMIN (the smallest), TMAX (the largest), over both faces   as printed (the TOP / BOTT lines)
//   MX, MY, MXY: the largest in size, with its sign            bending moments per unit width
// Stresses in ksi, moments in kip-in per in. The values are in each element's own axes, as STAAD prints them.
// C# 5 (Windows PowerShell 5.1 Add-Type, warnings are errors).

using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;

public sealed class PlateStressRow
{
    public string Quantity = "";     // "Von Mises, top" ...
    public double Value;
    public string Unit = "";         // ksi | kip-in/in
    public int Element;
    public int Joint;                // the corner's joint; 0: the element's centre
    public string Face = "";         // top | bottom | "" (a moment has no face)
    public int LoadCase;

    public string Where { get { return "element " + Element.ToString(CultureInfo.InvariantCulture) + (Joint > 0 ? " at joint " + Joint.ToString(CultureInfo.InvariantCulture) : " (centre)"); } }
}

public sealed class PlateStressResult
{
    public string Source = "";
    public bool PlateModel = true;                                 // false: the file's input echo has no shell elements
    public int Joints, Elements;
    public int CentreRecords, CornerRecords;                       // records read from the two tables
    public readonly List<string> Tables = new List<string>();      // the stress print commands found, in the file's order
    public readonly List<int> LoadCases = new List<int>();         // the load cases the records cover
    public readonly List<PlateStressRow> Largest = new List<PlateStressRow>();
    public readonly List<string> Problems = new List<string>();    // why there is nothing to report
    public readonly List<string> Notes = new List<string>();       // what was read short of everything

    public bool Ok { get { return Problems.Count == 0; } }
}

public static class AnlPlateReader
{
    public const string StressUnit = "ksi", MomentUnit = "kip-in/in";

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
        Dictionary<int, Node> nodes = anp.Nodes.ToDictionary(n => n.id);
        r.Joints = nodes.Count;
        var grp = new AnlGroupParser(anlPath);
        foreach (AnlSection s in sections.FindAll(x => x.Name.ToUpper().Contains("GROUP"))) grp.ParseGroups(s);
        foreach (AnlSection s in sections.FindAll(x => x.Name.ToUpper().Contains("ELEMENT PROPERTY"))) grp.ParseThickness(s);
        var geo = new AnlGeomParser(anlPath);
        geo.Quiet = true;
        geo.ParseElementSection(elemSection, nodes, grp.Thickness);
        Dictionary<int, Element> elems = geo.Elements.ToDictionary(e => e.id);
        r.Elements = elems.Count;
        if (elems.Count == 0) { r.Problems.Add("no shell element could be read from the file's input echo"); return r; }
        if (geo.NoThickness.Count > 0)
            r.Notes.Add(geo.NoThickness.Count.ToString(CultureInfo.InvariantCulture) + " element(s) have no thickness in the input echo (ELEMENT PROPERTY)");

        // the two tables, as StaadModel.LoadOrBuildStresses reads them, in the elements' own axes
        List<AnlSection> stress = sections.FindAll(s => { string n = s.Name.ToUpper(); return n.Contains("ELEMENT") && n.Contains("STRESSES"); });
        if (stress.Count == 0)
        {
            r.Problems.Add("the file prints no element stresses: the model needs PRINT ELEMENT STRESSES (or PRINT ELEMENT JOINT STRESSES) after PERFORM ANALYSIS");
            return r;
        }
        var asp = new AnlStressParser(anlPath);
        foreach (AnlSection s in stress)
        {
            r.Tables.Add(s.Name);
            asp.ParseSection(s, elems, CoordFrame.Local, false);
        }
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
            PlateStressRow held;
            if (!best.TryGetValue(quantity, out held)) { held = null; order.Add(quantity); }
            if (held != null && !bigger(value, held.Value)) return;
            var row = new PlateStressRow();
            row.Quantity = quantity; row.Unit = unit; row.Value = value; row.Face = face;
            row.Element = rec.elemID; row.Joint = rec.node > 0 ? rec.node : 0; row.LoadCase = rec.LC;
            best[quantity] = row;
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
        foreach (string q in order.Distinct()) { PlateStressRow row; if (best.TryGetValue(q, out row)) r.Largest.Add(row); }
        if (vonRead < recs.Count)
            r.Notes.Add((recs.Count - vonRead).ToString(CultureInfo.InvariantCulture) + " of " + recs.Count.ToString(CultureInfo.InvariantCulture) + " record(s) have no von Mises value");
        if (faceRead < recs.Count)
            r.Notes.Add((recs.Count - faceRead).ToString(CultureInfo.InvariantCulture) + " of " + recs.Count.ToString(CultureInfo.InvariantCulture) + " record(s) have no principal stresses (no TOP / BOTT line was read for them)");
        return r;
    }
}

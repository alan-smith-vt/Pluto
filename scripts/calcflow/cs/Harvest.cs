// Harvest.cs -- learns a calc template's layout once, without Excel, and drafts its calc-library rows.
//   inputs  : constants that a formula reads, cells with a drop-down or other validation, unlocked cells on a protected
//             sheet, cells a defined name points at, and blank cells a formula reads that carry a label beside them;
//             one row per column of an Excel table (a case table)
//   outputs : formula cells that read as a DCR (their label, row title or name says DCR, D/C, ratio, unity,
//             interaction ...), OK / NG status cells, and named cells that read as a solver check (converged, singular)
//   guard   : each row's nearest text to the left (else above): the label the tool checks before it writes or reads
//   layout  : every cell with its value, formula, name, label and role, for reading the template by eye
// The engineer then fills in the bindings (where each input's value comes from) and trims what is not wanted.
// C# 5 (Windows PowerShell 5.1 Add-Type, warnings are errors).

using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;

namespace CalcFlow
{
    public sealed class HarvestResult
    {
        public readonly List<Dictionary<string, string>> Templates = new List<Dictionary<string, string>>();
        public readonly List<Dictionary<string, string>> Inputs = new List<Dictionary<string, string>>();
        public readonly List<Dictionary<string, string>> Outputs = new List<Dictionary<string, string>>();
        public readonly List<Dictionary<string, string>> Layout = new List<Dictionary<string, string>>();
        public readonly List<string> Problems = new List<string>();
        public readonly List<string[]> Skipped = new List<string[]>();     // file, why (an .xls / .xlsb harvest cannot read)
        // the templates whose inputs were read from the cells coloured as inputs (TemplateMap), and the tables of
        // such a template that the tool writes a row at a time
        public readonly HashSet<string> Coloured = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        public readonly List<LoadTable> Tables = new List<LoadTable>();
        // the fill colours found on each sheet: template, sheet, fill (six hex digits), cells with a typed value,
        // cells with a formula, Y where the fill is taken as the inputs'
        public readonly List<string[]> Fills = new List<string[]>();
        // every sheet of every template workbook, in the workbook's order: template, sheet, the sheets its formulas
        // read however far (joined by "|"). Sheets that read one another are parts of one calc.
        public readonly List<string[]> Sheets = new List<string[]>();

        // how many workbooks this harvest opened, and how many it took as they were last read (Harvest.Kept)
        public int Opened, FromKept;

        // what was read of one workbook, added to the rest
        public void Take(HarvestResult one)
        {
            Templates.AddRange(one.Templates); Inputs.AddRange(one.Inputs); Outputs.AddRange(one.Outputs); Layout.AddRange(one.Layout);
            Problems.AddRange(one.Problems); Skipped.AddRange(one.Skipped);
            foreach (string c in one.Coloured) Coloured.Add(c);
            Tables.AddRange(one.Tables); Fills.AddRange(one.Fills); Sheets.AddRange(one.Sheets);
        }

        public List<string> SheetsOf(string template)
        {
            return Sheets.Where(x => x[0] == template).Select(x => x[1]).ToList();
        }

        public List<string> SheetsRead(string template, string sheet)
        {
            string[] row = Sheets.FirstOrDefault(x => x[0] == template && string.Equals(x[1], sheet, StringComparison.OrdinalIgnoreCase));
            return row == null || row[2].Length == 0 ? new List<string>() : row[2].Split('|').ToList();
        }
    }

    public static class Harvest
    {
        public static readonly string[] LayoutColumns = { "Template", "Sheet", "Cell", "Role", "Value", "Formula", "Name", "Label", "Locked", "Validation", "Read" };

        static readonly Regex DcrWords = new Regex(@"(?i)(^|[^a-z])(dcr|d/c|ratio|unity|utili[sz]ation|interaction)");
        static readonly Regex HealthWords = new Regex(@"(?i)(converge|singular|valid|warning|error|status|check)");
        // a text verdict a formula can give: every word a run takes for a pass (CalcRunner.OkStatus, but for Y / YES /
        // TRUE, which are flags), and the words for its opposite. Until 2026-12-09 only OK, PASS, NG, FAIL and NOT OK
        // were found, though a run judged ADEQUATE and the others too.
        static readonly Regex StatusFormula = new Regex("(?i)\"\\s*(OK|O\\.K\\.|OKAY|PASS(ES|ED)?|GOOD|SAFE|ADEQUATE|ACCEPTABLE|SATISFACTORY|N\\.?G\\.?|NO GOOD|NOT OK|NOT O\\.K\\.|FAIL(S|ED)?|INADEQUATE|NOT ADEQUATE|UNACCEPTABLE|NOT ACCEPTABLE|UNSATISFACTORY|UNSAFE|OVERSTRESSED)\\s*\"");

        // templatesDir: the folder File is written relative to ("" = file names only)
        // file formats harvest reads (Office Open XML workbooks and templates) and the old ones it lists as skipped
        public static readonly string[] Readable = { ".xlsx", ".xlsm", ".xltx", ".xltm" };
        public static readonly string[] Unreadable = { ".xls", ".xlsb", ".xlt" };

        // The fills that mark the cells to fill in, six hex digits each (empty: the yellow family). A workbook that has
        // such cells takes its inputs from them and nothing is guessed from its formulas; one that has none is read
        // the old way.
        public static List<string> InputFills = new List<string>();

        public static HarvestResult Run(IEnumerable<string> paths, string templatesDir)
        {
            var res = new HarvestResult();
            var list = new List<string>();
            foreach (string p in paths)
            {
                string ext = Path.GetExtension(p).ToLowerInvariant();
                if (Unreadable.Contains(ext)) { res.Skipped.Add(new[] { Relative(Path.GetFullPath(p), templatesDir), "an " + ext + " workbook: save it as .xlsx (or .xlsm) beside it, then harvest again" }); continue; }
                list.Add(p);
            }
            // a template's id is its file name; where file names repeat (nested folders), its path below the folder
            var byName = list.GroupBy(p => IdOf(p), StringComparer.OrdinalIgnoreCase).ToDictionary(g => g.Key, g => g.Count(), StringComparer.OrdinalIgnoreCase);
            var ids = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            Progress.Begin("harvest", "Reading the templates", list.Count);
            foreach (string p in list)
            {
                Progress.Next("harvest", Path.GetFileName(p));
                string rel = Relative(Path.GetFullPath(p), templatesDir);
                string id = byName[IdOf(p)] > 1 ? IdOfRelative(rel) : IdOf(p);
                string first = id;
                for (int n = 2; !ids.Add(id); n++) id = first + "-" + n.ToString(CultureInfo.InvariantCulture);
                // a workbook that has not changed since it was last read is not opened: what was read of it is kept
                string key = KeyOf(p, id, rel);
                HarvestResult one = key == null ? null : Kept(key);
                if (one != null) { res.Take(one); res.FromKept++; continue; }
                TemplateBook b;
                try { b = TemplateBook.Open(p); }
                catch (Exception ex) { res.Problems.Add(Path.GetFileName(p) + ": " + ex.Message); continue; }
                one = new HarvestResult();
                One(b, id, rel, one);
                if (key != null) Keep(key, one);
                res.Take(one);
                res.Opened++;
            }
            Progress.End("harvest");
            return res;
        }

        // ---- what was read of a template workbook, kept (2026-12-09: a refresh opened every workbook of the folder
        // every time, 26 s for 30 large ones). What One() makes of a workbook is written to a file in KeepDir, named by
        // the workbook's SHA-256, its id and path in the folder, the input fills and the version of this reader. A
        // workbook with that name on file is not opened. Nothing of it depends on where the folder is. The file is
        // read back whole or not at all: one that does not read to its end, or holds other fields, is passed over.
        public static string KeepDir = "";          // "" = nothing is kept
        public static string KeepVersion = "";      // changes with the reader (CalcFlow.ps1 gives the key of the compiled engine)
        // the fields of HarvestResult that are kept, in the order written (the tests hold this against the class)
        public static readonly string[] KeptFields = { "Templates", "Inputs", "Outputs", "Layout", "Problems", "Skipped", "Coloured", "Tables", "Fills", "Sheets" };
        const string KeptMark = "CalcFlow harvest 2";

        static string KeyOf(string path, string id, string rel)
        {
            if (string.IsNullOrEmpty(KeepDir)) return null;
            try
            {
                string what = SharedFile.Sha256(path) + "|" + id + "|" + rel.Replace('\\', '/') + "|" + string.Join(",", InputFills.Select(x => x.ToUpperInvariant()).OrderBy(x => x, StringComparer.Ordinal).ToArray()) + "|" + KeepVersion + "|" + KeptMark;
                using (var sha = System.Security.Cryptography.SHA256.Create())
                    return BitConverter.ToString(sha.ComputeHash(Encoding.UTF8.GetBytes(what))).Replace("-", "").Substring(0, 40).ToLowerInvariant();
            }
            catch (IOException) { return null; }
            catch (UnauthorizedAccessException) { return null; }
        }

        static HarvestResult Kept(string key)
        {
            string file = Path.Combine(KeepDir, key + ".bin");
            if (!File.Exists(file)) return null;
            HarvestResult kept = null;
            try
            {
                using (var fs = new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.Read))
                using (var gz = new System.IO.Compression.GZipStream(fs, System.IO.Compression.CompressionMode.Decompress))
                using (var r = new BinaryReader(gz, Encoding.UTF8))
                {
                    if (r.ReadString() != KeptMark || r.ReadString() != string.Join(",", KeptFields)) return null;
                    var one = new HarvestResult();
                    ReadRows(r, one.Templates); ReadRows(r, one.Inputs); ReadRows(r, one.Outputs); ReadRows(r, one.Layout);
                    int n = r.ReadInt32();
                    for (int i = 0; i < n; i++) one.Problems.Add(r.ReadString());
                    ReadArrays(r, one.Skipped);
                    n = r.ReadInt32();
                    for (int i = 0; i < n; i++) one.Coloured.Add(r.ReadString());
                    n = r.ReadInt32();
                    for (int i = 0; i < n; i++)
                    {
                        var t = new LoadTable();
                        t.Template = r.ReadString(); t.Sheet = r.ReadString(); t.At = r.ReadString(); t.ForceUnit = r.ReadString(); t.MomentUnit = r.ReadString(); t.MaxRows = r.ReadInt32();
                        int f = r.ReadInt32();
                        for (int k = 0; k < f; k++) t.Fields.Add(r.ReadString());
                        int c = r.ReadInt32();
                        for (int k = 0; k < c; k++)
                        {
                            var lc = new LoadColumn();
                            lc.Offset = r.ReadInt32(); lc.Field = r.ReadString(); lc.Heading = r.ReadString(); lc.Unit = r.ReadString(); lc.Example = r.ReadString(); lc.LabelCell = r.ReadString(); lc.List = r.ReadString();
                            t.Columns.Add(lc);
                        }
                        one.Tables.Add(t);
                    }
                    ReadArrays(r, one.Fills); ReadArrays(r, one.Sheets);
                    if (r.ReadString() != "end" || gz.ReadByte() != -1) return null;
                    kept = one;
                }
                // (its date says when it was last used: what is not used for 60 days is cleared away, Import-CalcFlow.ps1)
                try { if (File.GetLastWriteTimeUtc(file) < DateTime.UtcNow.AddDays(-1)) File.SetLastWriteTimeUtc(file, DateTime.UtcNow); }
                catch (IOException) { }
                catch (UnauthorizedAccessException) { }
                return kept;
            }
            catch (IOException) { return null; }                    // (cut short, or in use: read the workbook)
            catch (InvalidDataException) { return null; }
            catch (UnauthorizedAccessException) { return null; }
            catch (ArgumentException) { return null; }
            catch (OutOfMemoryException) { return null; }
            catch (OverflowException) { return null; }
        }

        static void Keep(string key, HarvestResult one)
        {
            try
            {
                Directory.CreateDirectory(KeepDir);
                string file = Path.Combine(KeepDir, key + ".bin"), tmp = file + "." + Guid.NewGuid().ToString("N").Substring(0, 8) + ".tmp";
                // (packed: what is read of a workbook is several times its size, most of it the same words again)
                using (var fs = new FileStream(tmp, FileMode.Create, FileAccess.Write, FileShare.None))
                using (var gz = new System.IO.Compression.GZipStream(fs, System.IO.Compression.CompressionLevel.Fastest))
                using (var w = new BinaryWriter(gz, Encoding.UTF8))
                {
                    w.Write(KeptMark); w.Write(string.Join(",", KeptFields));
                    WriteRows(w, one.Templates); WriteRows(w, one.Inputs); WriteRows(w, one.Outputs); WriteRows(w, one.Layout);
                    w.Write(one.Problems.Count);
                    foreach (string x in one.Problems) w.Write(x ?? "");
                    WriteArrays(w, one.Skipped);
                    w.Write(one.Coloured.Count);
                    foreach (string x in one.Coloured) w.Write(x ?? "");
                    w.Write(one.Tables.Count);
                    foreach (LoadTable t in one.Tables)
                    {
                        w.Write(t.Template ?? ""); w.Write(t.Sheet ?? ""); w.Write(t.At ?? ""); w.Write(t.ForceUnit ?? ""); w.Write(t.MomentUnit ?? ""); w.Write(t.MaxRows);
                        w.Write(t.Fields.Count);
                        foreach (string x in t.Fields) w.Write(x ?? "");
                        w.Write(t.Columns.Count);
                        foreach (LoadColumn lc in t.Columns) { w.Write(lc.Offset); w.Write(lc.Field ?? ""); w.Write(lc.Heading ?? ""); w.Write(lc.Unit ?? ""); w.Write(lc.Example ?? ""); w.Write(lc.LabelCell ?? ""); w.Write(lc.List ?? ""); }
                    }
                    WriteArrays(w, one.Fills); WriteArrays(w, one.Sheets);
                    w.Write("end");
                }
                // (one that is there was not read back, or it would not be written again: it gives way)
                try { if (File.Exists(file)) File.Delete(file); File.Move(tmp, file); }
                catch (IOException) { try { File.Delete(tmp); } catch (IOException) { } }
            }
            catch (IOException) { }                     // (nothing is kept: the next refresh reads the workbook again)
            catch (UnauthorizedAccessException) { }
        }

        static void WriteRows(BinaryWriter w, List<Dictionary<string, string>> rows)
        {
            w.Write(rows.Count);
            foreach (var d in rows)
            {
                w.Write(d.Count);
                foreach (var kv in d) { w.Write(kv.Key); w.Write(kv.Value ?? ""); }
            }
        }

        static void ReadRows(BinaryReader r, List<Dictionary<string, string>> rows)
        {
            int n = r.ReadInt32();
            for (int i = 0; i < n; i++)
            {
                var d = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                int k = r.ReadInt32();
                for (int j = 0; j < k; j++) { string key = r.ReadString(); d[key] = r.ReadString(); }
                rows.Add(d);
            }
        }

        static void WriteArrays(BinaryWriter w, List<string[]> rows)
        {
            w.Write(rows.Count);
            foreach (string[] a in rows) { w.Write(a.Length); foreach (string x in a) w.Write(x ?? ""); }
        }

        static void ReadArrays(BinaryReader r, List<string[]> rows)
        {
            int n = r.ReadInt32();
            for (int i = 0; i < n; i++)
            {
                var a = new string[r.ReadInt32()];
                for (int j = 0; j < a.Length; j++) a[j] = r.ReadString();
                rows.Add(a);
            }
        }

        // "Welds/Group/WG-1.xlsx" -> "Welds-Group-WG-1"
        public static string IdOfRelative(string rel)
        {
            string noExt = rel.Substring(0, rel.Length - Path.GetExtension(rel).Length);
            string s = Regex.Replace(noExt.Replace('\\', '/').Replace('/', '-'), @"[^A-Za-z0-9_\-]+", "-").Trim('-');
            return s.Length == 0 ? "template" : s;
        }

        public static string IdOf(string path)
        {
            string s = Regex.Replace(Path.GetFileNameWithoutExtension(path), @"[^A-Za-z0-9_\-]+", "-").Trim('-');
            return s.Length == 0 ? "template" : s;
        }

        internal static string Relative(string full, string dir)
        {
            if (string.IsNullOrEmpty(dir)) return Path.GetFileName(full);
            string d = Path.GetFullPath(dir).TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar) + Path.DirectorySeparatorChar;
            return full.StartsWith(d, StringComparison.OrdinalIgnoreCase) ? full.Substring(d.Length).Replace('\\', '/') : Path.GetFileName(full);
        }

        static void One(TemplateBook b, string id, string file, HarvestResult res)
        {
            var named = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);   // "sheet!key" -> name
            foreach (TName n in b.Names)
            {
                TSheet s; int r, c; string err;
                if (b.Locate(n.Scope, n.Name, out s, out r, out c, out err))
                {
                    string k = s.Name + "!" + TSheet.Key(r, c).ToString(CultureInfo.InvariantCulture);
                    if (!named.ContainsKey(k)) named[k] = n.Name;
                }
            }
            int nIn = 0, nOut = 0;
            var protectedSheets = new List<string>();
            // the cells the template's author coloured as inputs, when there are any
            TemplateMapResult map = null;
            TemplateLook look = null;
            try { look = TemplateLook.Read(b.Path); map = TemplateMap.Read(b, look, InputFills); }
            catch (Exception ex) { res.Problems.Add(file + ": its fills could not be read (" + ex.Message + "); its inputs are guessed from its formulas"); }
            if (map != null)
                foreach (MapFill f in map.Fills)
                    res.Fills.Add(new[] { id, f.Sheet, f.Fill, f.Cells.ToString(CultureInfo.InvariantCulture), f.Formulas.ToString(CultureInfo.InvariantCulture), f.Input ? "Y" : "" });
            // (a workbook whose only cells with the input fill hold formulas has none to type: it is read the old way)
            bool coloured = map != null && map.Blocks.Any(x => x.Columns.Any(c => c.Formula.Length == 0));
            if (coloured) res.Coloured.Add(id);
            try { Sheets(b, id, map, look, coloured, named, res, protectedSheets, ref nIn, ref nOut); }
            finally { _hidden = null; }
            Close(b, id, file, res, nIn, nOut, protectedSheets);
        }

        // the hidden rows and columns of the sheet being read (null: not known): a label is never read from one
        [ThreadStatic] static LookSheet _hidden;

        static void Sheets(TemplateBook b, string id, TemplateMapResult map, TemplateLook look, bool coloured, Dictionary<string, string> named, HarvestResult res, List<string> protectedSheets, ref int nIn, ref int nOut)
        {
            foreach (TSheet s in b.Sheets)
            {
                _hidden = look == null ? null : look.Sheet(s.Name);
                if (s.Protected) protectedSheets.Add(s.Name);
                var bodies = b.Tables.Where(t => string.Equals(t.Sheet, s.Name, StringComparison.OrdinalIgnoreCase)).ToList();
                var roles = new Dictionary<long, string>();
                var written = coloured ? map.Blocks.Where(x => x.LoadRows && x.Sheet == s.Name).ToList() : new List<MapBlock>();
                foreach (TCell c in s.Cells.Values.OrderBy(x => x.Row).ThenBy(x => x.Col))
                {
                    if (InTable(bodies, c.Row, c.Col)) { roles[TSheet.Key(c.Row, c.Col)] = "table"; continue; }
                    string name = NameAt(named, s, c.Row, c.Col);
                    if (c.IsFormula)
                    {
                        // along the rows of a table the tool writes, a formula is one of the row's results (below)
                        if (written.Any(x => c.Row >= x.Top && c.Row <= x.Bottom)) continue;
                        Dictionary<string, string> o = Output(b, s, c, name, id);
                        if (o != null) { res.Outputs.Add(o); nOut++; roles[TSheet.Key(c.Row, c.Col)] = "output"; }
                        continue;
                    }
                    if (coloured) continue;
                    var why = new List<string>();
                    if (!c.IsEmpty && b.IsReferenced(s, c.Row, c.Col)) why.Add("read by a formula");
                    TValidation v = s.ValidationAt(c.Row, c.Col);
                    if (v != null) why.Add("validation");
                    if (s.Protected && !c.Locked) why.Add("unlocked");
                    if (name != null) why.Add("named");
                    if (why.Count == 0) continue;
                    // read by a formula and nothing else: an input has its own label on its row and is not one value of
                    // a grid of numbers (a lookup table the template reads)
                    if (why.Count == 1 && (LeftLabel(s, c.Row, c.Col, 3, false) == null || InGrid(s, c.Row, c.Col))) continue;
                    res.Inputs.Add(Input(b, s, c.Row, c.Col, c, name, v, id, string.Join(", ", why.ToArray())));
                    nIn++;
                    roles[TSheet.Key(c.Row, c.Col)] = "input";
                }
                if (coloured) Coloured(b, s, id, map, named, res, roles, ref nIn, ref nOut);
                // blank cells a formula reads, with a label beside them: optional inputs ("blank = UNC table")
                foreach (long k in coloured ? new List<long>() : b.ReferencedKeys(s).OrderBy(x => x).ToList())
                {
                    int row = (int)(k >> 20), col = (int)(k & 0xFFFFF);
                    TCell c = s.Get(row, col);
                    if ((c != null && !c.IsEmpty) || roles.ContainsKey(k)) continue;
                    if (InTable(bodies, row, col)) continue;
                    TCell label = LeftLabel(s, row, col, 2, false);
                    if (label == null) continue;
                    res.Inputs.Add(Input(b, s, row, col, c, NameAt(named, s, row, col), s.ValidationAt(row, col), id, "blank, read by a formula"));
                    nIn++;
                    roles[k] = "input (blank)";
                }
                foreach (XTable t in bodies)
                    for (int k = 0; k < t.Columns.Length; k++)
                    {
                        var d = Row(LibrarySchema.InputColumns);
                        d["Template"] = id; d["Sheet"] = s.Name;
                        d["Cell"] = Xlsx.Ref(t.Top + 1, t.Left + k);
                        d["GuardCell"] = Xlsx.Ref(t.Top, t.Left + k); d["GuardText"] = t.Columns[k];
                        d["Unit"] = Units.FromLabel(t.Columns[k]); d["PerCase"] = "Y";
                        d["Kind"] = "table";
                        d["Description"] = "column " + t.Columns[k] + " of table " + t.Name + " (rows " + (t.Top + 2) + "-" + (t.Bottom - t.TotalsRows + 1) + ")";
                        d["Found"] = "table column (one case per row)";
                        res.Inputs.Add(d);
                        nIn++;
                    }
                foreach (TCell c in s.Cells.Values.OrderBy(x => x.Row).ThenBy(x => x.Col))
                {
                    string role;
                    if (!roles.TryGetValue(TSheet.Key(c.Row, c.Col), out role))
                        role = c.IsFormula ? "formula" : (c.IsText ? "label" : (c.IsEmpty ? "unlocked" : "constant"));
                    TCell lab = LeftLabel(s, c.Row, c.Col, 8);
                    TValidation v = s.ValidationAt(c.Row, c.Col);
                    var d = Row(LayoutColumns);
                    d["Template"] = id; d["Sheet"] = s.Name; d["Cell"] = c.Ref; d["Role"] = role; d["Value"] = c.Value;
                    d["Formula"] = c.IsFormula ? "=" + c.Formula : "";
                    d["Name"] = NameAt(named, s, c.Row, c.Col) ?? "";
                    d["Label"] = lab == null ? "" : lab.Value.Trim();
                    d["Locked"] = c.Locked ? "Y" : "N";
                    d["Validation"] = v == null ? "" : v.Formula1;
                    d["Read"] = b.IsReferenced(s, c.Row, c.Col) ? "Y" : "";
                    res.Layout.Add(d);
                }
            }
        }

        static void Close(TemplateBook b, string id, string file, HarvestResult res, int nIn, int nOut, List<string> protectedSheets)
        {
            // Sheet names are held without the spaces a tab's name may end or start with: a cell of the engineer's
            // workbook would not keep them, and a name that differs by a space is taken for another sheet (a load table
            // on such a sheet used to be lost). A sheet is found again by either name (TemplateBook.Sheet).
            foreach (TSheet s in b.Sheets) res.Sheets.Add(new[] { id, s.Name.Trim(), string.Join("|", b.SheetsRead(s.Name).Select(x => x.Trim()).ToArray()) });
            foreach (var list in new[] { res.Inputs, res.Outputs, res.Layout })
                for (int k = list.Count - 1; k >= 0 && list[k]["Template"] == id; k--)
                    if (list[k]["Sheet"] != list[k]["Sheet"].Trim()) list[k]["Sheet"] = list[k]["Sheet"].Trim();
            foreach (LoadTable lt in res.Tables.Where(x => x.Template == id)) lt.Sheet = lt.Sheet.Trim();
            var tr = Row(LibrarySchema.TemplateColumns);
            tr["Template"] = id; tr["File"] = file; tr["Sha256"] = b.Sha256;
            tr["Shape"] = b.Tables.Count > 0 ? "case_table" : "single_case";
            var notes = new List<string>();
            notes.Add(nIn + " inputs and " + nOut + " outputs drafted by harvest; fill in the bindings");
            if (protectedSheets.Count > 0) notes.Add("protected sheets: " + string.Join(", ", protectedSheets.ToArray()));
            if (b.Tables.Count > 0) notes.Add("tables: " + string.Join(", ", b.Tables.Select(t => t.Name).ToArray()) + " (a case table? set Shape and MaxCases)");
            notes.AddRange(b.Notes.Take(20));
            if (b.Notes.Count > 20) notes.Add("and " + (b.Notes.Count - 20) + " more notes like these");
            tr["Notes"] = string.Join("; ", notes.ToArray());
            res.Templates.Add(tr);
        }

        // The inputs of one sheet as its author coloured them (TemplateMap): a cell, or each cell of a row of cells, is
        // an input named by its heading; a list or table to type is one input that holds the whole block; a table the
        // tool writes is the sheet's load table, with the formulas along its rows as results, one a row.
        static void Coloured(TemplateBook b, TSheet s, string id, TemplateMapResult map, Dictionary<string, string> named, HarvestResult res, Dictionary<long, string> roles, ref int nIn, ref int nOut)
        {
            foreach (MapBlock block in map.Blocks.Where(x => x.Sheet == s.Name))
            {
                if (block.LoadRows)
                {
                    var t = new LoadTable();
                    t.Template = id; t.Sheet = s.Name; t.At = Xlsx.Ref(block.Top, block.Left); t.MaxRows = block.Rows;
                    foreach (MapColumn c in block.Columns)
                    {
                        // what the heading reads as, in the words of a load table; anything else is typed per beam end
                        string named1 = c.Heading.Length > 0 ? c.Heading : c.Cells;
                        string f = ProjectBook.TableField(c.FilledBy, named1);
                        if (f == null || f == "-" || f.Length == 0) f = LoadTable.Typed(named1);
                        var lc = new LoadColumn();
                        lc.Offset = t.Fields.Count; lc.Field = f; lc.Heading = c.Heading; lc.Unit = c.Unit; lc.Example = c.Example; lc.LabelCell = c.LabelCell;
                        // (a column of the table whose cells have a drop-down)
                        TValidation lv = s.ValidationAt(block.Top, c.Col);
                        string ldep;
                        if (lv != null && lv.Type == "list") { List<string> lvals = b.ListOf(s, lv, out ldep); if (ldep == null) lc.List = string.Join("\n", lvals.ToArray()); }
                        t.Columns.Add(lc);
                        t.Fields.Add(f);
                        for (int k = 1; k < c.Width; k++) t.Fields.Add("-");
                        Unit u;
                        if (Units.TryParse(c.Unit, out u) && f.Length == 2 && f[0] == 'F' && t.ForceUnit.Length == 0) t.ForceUnit = c.Unit;
                        if (Units.TryParse(c.Unit, out u) && f.Length == 2 && f[0] == 'M' && t.MomentUnit.Length == 0) t.MomentUnit = c.Unit;
                    }
                    res.Tables.Add(t);
                    var mine = new List<Dictionary<string, string>>();
                    var under = new Dictionary<Dictionary<string, string>, string>();      // a result -> the title over its heading
                    foreach (MapColumn r in block.Results)
                    {
                        // (two tables on the same rows both reach the formulas beside them: a result is listed once)
                        if (res.Outputs.Any(x => x["Template"] == id && x["Sheet"] == s.Name && x["Cell"] == r.Cells)) continue;
                        var o = Row(LibrarySchema.OutputColumns);
                        o["Template"] = id; o["Sheet"] = s.Name; o["Cell"] = r.Cells;
                        int lc, lr;
                        // (a heading the template works out is guarded by its formula, and names nothing: the result
                        // is called by the fixed text over it, else by its cell)
                        if (r.LabelCell.Length > 0 && Xlsx.ParseRef(r.LabelCell, out lc, out lr)) { o["GuardCell"] = r.LabelCell; o["GuardText"] = TemplateBook.GuardOf(s, lr, lc); }
                        o["Output"] = r.Heading.Length > 0 ? r.Heading : (r.Calculated ? "Result " + r.Cells : r.Cells);
                        string says = r.Heading + " " + r.Shown + " " + r.Group;
                        double num;
                        bool number = r.Example.Trim().Length == 0 || double.TryParse(r.Example.Trim(), NumberStyles.Float, CultureInfo.InvariantCulture, out num);
                        o["Kind"] = number && (DcrWords.IsMatch(says) || Regex.IsMatch(says, @"(?i)\b(IR|UC)\b")) ? "dcr" : "value";
                        o["PerCase"] = "Y";
                        o["Example"] = r.Example;
                        o["Found"] = "beside a table the tool writes (one a row)" + (r.Calculated ? "; its heading is calculated (it read '" + r.Shown + "' as the template was saved)" : "");
                        o["PerRow"] = "Y";
                        res.Outputs.Add(o);
                        mine.Add(o);
                        under[o] = r.Group;
                        nOut++;
                    }
                    // Two results of one table under one name would be read as one check. Where sub-tables side by
                    // side each have a "Ratio", each is told apart by the title over its heading ("Breakout: Ratio"),
                    // and by its cell where that still repeats (or there is no title).
                    foreach (var twins in mine.GroupBy(x => x["Output"], StringComparer.OrdinalIgnoreCase).Where(g => g.Count() > 1).ToList())
                        foreach (var o in twins) if (under[o].Length > 0 && !string.Equals(under[o], o["Output"], StringComparison.OrdinalIgnoreCase)) o["Output"] = under[o] + ": " + o["Output"];
                    foreach (var twins in mine.GroupBy(x => x["Output"], StringComparer.OrdinalIgnoreCase).Where(g => g.Count() > 1).ToList())
                        foreach (var o in twins) o["Output"] = o["Output"] + " (" + o["Cell"] + ")";
                    continue;
                }
                bool table = block.Rows > 1;
                foreach (MapColumn c in table ? block.Columns.Take(1) : block.Columns)
                {
                    int col, row;
                    if (!Xlsx.ParseRef(c.Cells.Split(':')[0], out col, out row)) continue;
                    Dictionary<string, string> d = Input(b, s, row, col, s.Get(row, col), table ? null : NameAt(named, s, row, col), table ? null : s.ValidationAt(row, col), id, table ? "input fill (a block)" : "input fill");
                    int lc, lr;
                    // its label, checked before it is written: the heading it was read from; for a table with a
                    // title, the title (the cell that says what the whole block is, and what the engineer looks for)
                    d["GuardCell"] = ""; d["GuardText"] = "";
                    string labelAt = table && block.TitleCell.Length > 0 ? block.TitleCell : c.LabelCell;
                    if (labelAt.Length > 0 && Xlsx.ParseRef(labelAt, out lc, out lr)) { d["GuardCell"] = labelAt; d["GuardText"] = TemplateBook.TextOf(s, lr, lc).Trim(); }
                    d["Unit"] = table ? "" : c.Unit;
                    // a table is named by its title (TemplateMap.Title), else by its column headings; by both where
                    // the title names more than this block, or the block is one column
                    string heads = string.Join(", ", block.Columns.Select(x => x.Heading).Where(x => x.Length > 0).Distinct().ToArray());
                    d["Name"] = !table ? c.Heading : block.Title.Length == 0 ? heads
                        : (block.TitleWider || block.Columns.Count == 1) && heads.Length > 0 && !string.Equals(heads, block.Title, StringComparison.OrdinalIgnoreCase) ? block.Title + ": " + heads : block.Title;
                    d["Source"] = c.FilledBy == TemplateMap.PerMark || c.FilledBy == TemplateMap.MarkTable ? "" : c.FilledBy;
                    // a cell that holds a formula: left to the template (its Source), and known as such by its formula
                    d["Formula"] = c.Formula;
                    if (c.Formula.Length > 0) d["Found"] = "input fill, holds a formula";
                    if (table)
                    {
                        d["Cell"] = block.Range; d["Kind"] = "table"; d["List"] = ""; d["Required"] = "N";
                        var lines = new List<string>();
                        for (int r = block.Top; r <= block.Bottom; r++)
                        {
                            var vals = block.Columns.Select(x => TemplateBook.TextOf(s, r, x.Col).Trim()).ToList();
                            if (vals.All(v => v.Length == 0)) break;
                            lines.Add(string.Join(", ", vals.ToArray()));
                        }
                        d["Example"] = string.Join("; ", lines.ToArray());
                        d["Description"] = "a block of " + block.Rows.ToString(CultureInfo.InvariantCulture) + " rows: " + string.Join(", ", block.Columns.Select(x => x.Heading).ToArray());
                    }
                    res.Inputs.Add(d);
                    nIn++;
                    roles[TSheet.Key(row, col)] = "input";
                }
            }
        }

        static Dictionary<string, string> Input(TemplateBook b, TSheet s, int row, int col, TCell c, string name, TValidation v, string id, string why)
        {
            var d = Row(LibrarySchema.InputColumns);
            d["Template"] = id; d["Sheet"] = s.Name;
            d["Cell"] = name ?? Xlsx.Ref(row, col);
            TCell label = LeftLabel(s, row, col, 8);
            if (label != null) { d["GuardCell"] = label.Ref; d["GuardText"] = label.Value.Trim(); }
            TCell desc = RightText(s, row, col);
            d["Description"] = desc == null ? "" : desc.Value.Trim();
            string unit = Units.FromLabel(d["GuardText"]);
            Unit u;
            if (unit.Length == 0 && desc != null && Units.TryParse(desc.Value, out u)) unit = u.Name;
            d["Unit"] = unit;
            d["PerCase"] = "N";
            d["Required"] = (c == null || c.IsEmpty) ? "N" : "Y";
            d["Example"] = Tidy(c);
            d["Kind"] = v != null && v.Type == "list" ? "list" : (c == null || c.IsEmpty ? "blank" : (c.IsNumber ? "number" : (c.Type == "b" ? "boolean" : "text")));
            // a cell with a drop-down: its choices as values (ListValues, a line each), for the same drop-down on
            // the template's tab. One whose list is worked out from other cells has none there: ListDepends says why
            d["List"] = "";
            if (v != null && v.Type == "list")
            {
                string depends;
                List<string> choices = b.ListOf(s, v, out depends);
                d["List"] = string.Join(",", choices.ToArray());
                d["ListValues"] = depends == null ? string.Join("\n", choices.ToArray()) : "";
                d["ListDepends"] = depends ?? "";
            }
            d["Found"] = why + (name != null ? " (" + Xlsx.Ref(row, col) + ")" : "");
            return d;
        }

        // an input the engineer points at: the row harvest would give it (its label, its unit, what it holds)
        public static Dictionary<string, string> InputAt(TemplateBook b, string id, TSheet s, int row, int col)
        {
            return Input(b, s, row, col, s.Get(row, col), null, s.ValidationAt(row, col), id, "given");
        }

        // a result the engineer points at: what harvest makes of it, else a plain value under its label
        public static Dictionary<string, string> OutputAt(TemplateBook b, string id, TSheet s, int row, int col)
        {
            TCell c = s.Get(row, col);
            Dictionary<string, string> o = c != null && c.IsFormula ? Output(b, s, c, null, id) : null;
            if (o != null) return o;
            TCell nearest = LeftLabel(s, row, col, 8), title = RowTitle(s, row, col);
            var d = Row(LibrarySchema.OutputColumns);
            d["Template"] = id; d["Sheet"] = s.Name; d["Cell"] = Xlsx.Ref(row, col);
            if (nearest != null) { d["GuardCell"] = nearest.Ref; d["GuardText"] = nearest.Value.Trim(); }
            d["Output"] = nearest != null ? nearest.Value.Trim() : (title != null ? title.Value.Trim() : Xlsx.Ref(row, col));
            d["Kind"] = "value";
            d["PerCase"] = "N";
            d["Example"] = Tidy(c);
            d["Formula"] = c != null && c.IsFormula ? "=" + c.Formula : "";
            d["Found"] = "given";
            return d;
        }

        static Dictionary<string, string> Output(TemplateBook b, TSheet s, TCell c, string name, string id)
        {
            // a text the template works out is a label, never a result (unless it says OK / NG, or is named as a flag)
            if (TemplateBook.IsCalculatedText(c) && !StatusFormula.IsMatch(c.Formula) && !(name != null && HealthWords.IsMatch(name))) return null;
            TCell nearest = LeftLabel(s, c.Row, c.Col, 8, true, true);     // the guard may be the label above (a column header)
            TCell sameRow = LeftLabel(s, c.Row, c.Col, 8, false, true);    // what the row says about the cell
            TCell title = RowTitle(s, c.Row, c.Col);
            string near = nearest == null ? "" : nearest.Value.Trim(), tt = title == null ? "" : title.Value.Trim();
            string row = sameRow == null ? "" : sameRow.Value.Trim();
            string kind;
            if (StatusFormula.IsMatch(c.Formula)) kind = "status";
            // the row's title speaks for the first value after the row's labels, not for every formula further along
            // the row (a sweep or figure table off the print area shares rows with the results)
            else if (DcrWords.IsMatch(name ?? "") || (sameRow != null && DcrWords.IsMatch(tt)) || DcrWords.IsMatch(row) || DcrWords.IsMatch(c.Formula)) kind = "dcr";
            else if (name != null && HealthWords.IsMatch(name)) kind = "health";
            else return null;
            var d = Row(LibrarySchema.OutputColumns);
            d["Template"] = id; d["Sheet"] = s.Name; d["Cell"] = name ?? c.Ref;
            // the guard: the label beside or above the cell, else the row's title (a result at the end of a row of values)
            // (a label the template works out is guarded by its formula, and gives the result no name: what it reads
            // changes with the inputs. The result is then called by the row's fixed title, else by its cell.)
            bool worked = nearest != null && nearest.IsFormula;
            if (nearest != null) { d["GuardCell"] = nearest.Ref; d["GuardText"] = worked ? TemplateBook.FormulaGuard + nearest.Formula.Trim() : near; }
            else if (title != null) { d["GuardCell"] = title.Ref; d["GuardText"] = tt; }
            string label = tt.Length > 0 ? tt : (!worked && near.Length > 0 && near.Length <= 40 ? near : (name ?? (worked ? "Result " + c.Ref : c.Ref)));
            d["Output"] = kind == "status" ? label + " (status)" : label;
            d["Kind"] = kind;
            d["Check"] = kind == "dcr" ? label : "";
            d["PerCase"] = "N";
            d["Example"] = Tidy(c);
            d["Formula"] = "=" + c.Formula;
            d["Found"] = kind + (name != null ? " (named, " + c.Ref + ")" : "");
            return d;
        }

        static Dictionary<string, string> Row(string[] columns)
        {
            var d = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            foreach (string c in columns) d[c] = "";
            return d;
        }

        static bool InTable(List<XTable> tables, int row, int col)
        {
            foreach (XTable t in tables)
                if (row > t.Top && row <= t.Bottom - t.TotalsRows && col >= t.Left && col <= t.Right) return true;
            return false;
        }

        static string NameAt(Dictionary<string, string> named, TSheet s, int row, int col)
        {
            string n;
            return named.TryGetValue(s.Name + "!" + TSheet.Key(row, col).ToString(CultureInfo.InvariantCulture), out n) ? n : null;
        }

        // the nearest text to the left in the row (stopping at a number or a formula), else the text just above
        public static TCell LeftLabel(TSheet s, int row, int col, int reach) { return LeftLabel(s, row, col, reach, true); }

        public static TCell LeftLabel(TSheet s, int row, int col, int reach, bool orAbove) { return LeftLabel(s, row, col, reach, orAbove, false); }

        // calculated: a text the template works out counts as a label too (for a result; an input's label is typed)
        public static TCell LeftLabel(TSheet s, int row, int col, int reach, bool orAbove, bool calculated)
        {
            Func<TCell, bool> label = x => x.IsText || (calculated && TemplateBook.IsCalculatedText(x) && !StatusFormula.IsMatch(x.Formula));
            // (a hidden column or row is neither read nor counted: what the engineer cannot see labels nothing)
            LookSheet h = _hidden;
            int seen = 0;
            for (int c = col - 1; c >= 0 && seen < reach; c--)
            {
                if (h != null && h.ColHidden(c)) continue;
                seen++;
                TCell x = s.Get(row, c);
                if (x == null || x.IsEmpty) continue;
                if (label(x)) return x;
                break;
            }
            seen = 0;
            for (int r = row - 1; orAbove && r >= 0 && seen < 2; r--)
            {
                if (h != null && h.HiddenRows.Contains(r)) continue;
                seen++;
                TCell x = s.Get(r, col);
                if (x == null || x.IsEmpty) continue;
                if (label(x)) return x;
                break;
            }
            return null;
        }

        // a number with a number beside it and another above or below it: one value of a table
        static bool InGrid(TSheet s, int row, int col)
        {
            Func<int, int, bool> num = (r, c) => { TCell x = r < 0 || c < 0 ? null : s.Get(r, c); return x != null && x.IsNumber; };
            return (num(row, col - 1) || num(row, col + 1)) && (num(row - 1, col) || num(row + 1, col));
        }

        // a cached number as people write it (0.707, not 0.70699999999999996)
        static string Tidy(TCell c)
        {
            if (c == null) return "";
            double d;
            if (c.IsNumber && double.TryParse(c.Value, NumberStyles.Float, CultureInfo.InvariantCulture, out d)) return d.ToString("R", CultureInfo.InvariantCulture);
            return c.Value;
        }

        // the first text of the row, left of the cell: the row's title ("Governing DCR")
        static TCell RowTitle(TSheet s, int row, int col)
        {
            for (int c = 0; c < col; c++)
            {
                if (_hidden != null && _hidden.ColHidden(c)) continue;
                TCell x = s.Get(row, c);
                if (x != null && x.IsText) return x;
            }
            return null;
        }

        static TCell RightText(TSheet s, int row, int col)
        {
            for (int c = col + 1; c <= col + 2; c++)
            {
                TCell x = s.Get(row, c);
                if (x == null || x.IsEmpty) continue;
                return x.IsText ? x : null;
            }
            return null;
        }

        // a sheet of a layout workbook holds at most this many cells (Excel holds 1,048,576 rows; the rest are split off)
        public static int LayoutRowsPerSheet = 1000000;

        // harvest.xlsx: the drafts as tables with the calc library's columns (paste them into the library, or start a
        // library from them) and an index of the layouts; every template's layout in harvest-layout\<Template>.xlsx beside
        // it, one sheet per template sheet (split when longer than a sheet holds). Returns the files written.
        public static string[] WriteWorkbook(HarvestResult r, string path)
        {
            var written = new List<string>();
            string layoutDir = Path.Combine(Path.GetDirectoryName(Path.GetFullPath(path)), "harvest-layout");
            var index = new List<Dictionary<string, string>>();
            foreach (var t in r.Templates)
            {
                string id = t["Template"];
                var rows = r.Layout.Where(x => x["Template"] == id).ToList();
                var sheets = new List<XOutSheet>();
                var names = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                int k = 0;
                foreach (var g in rows.GroupBy(x => x["Sheet"]))
                {
                    var all = g.ToList();
                    for (int part = 0; part * LayoutRowsPerSheet < all.Count || (part == 0 && all.Count == 0); part++)
                    {
                        var chunk = all.Skip(part * LayoutRowsPerSheet).Take(LayoutRowsPerSheet).ToList();
                        string suffix = part == 0 ? "" : " (" + (part + 1).ToString(CultureInfo.InvariantCulture) + ")";
                        string name = SheetName(g.Key, suffix, names);
                        k++;
                        XOutSheet s = WorkbookTables.Sheet(name, "tblLayout" + k.ToString(CultureInfo.InvariantCulture), LayoutColumns, chunk,
                            "template " + id + ", sheet " + g.Key + (part > 0 ? " (part " + (part + 1) + ")" : "") + ": every cell as harvest read it",
                            c => Palette.KindOf("tblLayout", c));
                        Library.Highlights(s, "tblLayout", LayoutColumns, chunk.Count);
                        sheets.Add(s);
                    }
                }
                string file = Path.Combine(layoutDir, SafeFile(id) + ".xlsx");
                var d = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                d["Template"] = id; d["File"] = "harvest-layout/" + SafeFile(id) + ".xlsx";
                d["Sheets"] = string.Join(", ", rows.Select(x => x["Sheet"]).Distinct().ToArray());
                d["Cells"] = rows.Count.ToString(CultureInfo.InvariantCulture);
                d["Inputs"] = r.Inputs.Count(x => x["Template"] == id).ToString(CultureInfo.InvariantCulture);
                d["Outputs"] = r.Outputs.Count(x => x["Template"] == id).ToString(CultureInfo.InvariantCulture);
                index.Add(d);
                if (sheets.Count == 0) continue;
                Directory.CreateDirectory(layoutDir);
                XlsxWriter.Write(file, sheets, null);
                written.Add(file);
            }
            var book = new List<XOutSheet>();
            book.Add(WorkbookTables.Sheet("Templates", "tblHarvestTemplates", LibrarySchema.TemplateColumns, r.Templates, "templates found"));
            XOutSheet ins = WorkbookTables.Sheet("Inputs", "tblHarvestInputs", LibrarySchema.InputColumns, r.Inputs, "fill in Binding for every input the calc needs; delete the rest");
            book.Add(ins);
            XOutSheet outs = WorkbookTables.Sheet("Outputs", "tblHarvestOutputs", LibrarySchema.OutputColumns, r.Outputs, "keep the DCRs and checks to read back; set Check and, for solver checks, Kind health and Expect");
            Library.Highlights(outs, "tblOutputs", LibrarySchema.OutputColumns, r.Outputs.Count);
            book.Add(outs);
            book.Add(WorkbookTables.Sheet("Layouts", "tblHarvestLayouts", new[] { "Template", "File", "Sheets", "Cells", "Inputs", "Outputs" }, index,
                "each template's cells, one workbook per template beside this one (harvest-layout)"));
            if (r.Skipped.Count > 0)
            {
                var sk = r.Skipped.Select(x => { var d = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase); d["File"] = x[0]; d["Why"] = x[1]; return d; }).ToList();
                book.Add(WorkbookTables.Sheet("Skipped", "tblHarvestSkipped", new[] { "File", "Why" }, sk, "files harvest could not read", c => c == "File" ? ColumnKind.Key : ColumnKind.Reference));
            }
            XlsxWriter.Write(path, book, null);
            // a layout left from an earlier harvest of a template no longer there would read as current: it goes
            if (Directory.Exists(layoutDir))
                foreach (string old in Directory.GetFiles(layoutDir, "*.xlsx"))
                    if (!written.Contains(old, StringComparer.OrdinalIgnoreCase)) File.Delete(old);
            written.Insert(0, Path.GetFullPath(path));
            return written.ToArray();
        }

        // a sheet name Excel takes (31 characters, none of : \ / ? * [ ]), unique in the workbook
        static string SheetName(string name, string suffix, HashSet<string> used)
        {
            string b = Regex.Replace(name ?? "", @"[:\\/?*\[\]]", "_").Trim();
            if (b.Length == 0) b = "Sheet";
            string n = (b.Length + suffix.Length > 31 ? b.Substring(0, 31 - suffix.Length) : b) + suffix;
            for (int i = 2; !used.Add(n); i++)
            {
                string x = " " + i.ToString(CultureInfo.InvariantCulture);
                n = (b.Length + suffix.Length + x.Length > 31 ? b.Substring(0, 31 - suffix.Length - x.Length) : b) + suffix + x;
            }
            return n;
        }

        static string SafeFile(string id) { return Regex.Replace(id, @"[^A-Za-z0-9_\-]+", "-"); }
    }
}

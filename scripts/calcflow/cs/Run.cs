// Run.cs -- the calc stage: the plan's ready calcs calculated by an engine, their results read back and kept.
//   PlanManifest   plan-manifest.txt, written with the plan: the package, library text and register it was made from
//                  (paths and SHA-256s). A run refuses a plan whose sources have changed since ("plan again").
//   CalcJob        one (calc, step): the template copy's cells to write for every evaluation (a single_case template
//                  takes one demand row per evaluation, a case_table one block of rows, MaxCases at a time) and the
//                  outputs to read back. Its input hash comes from the plan rows alone, so the summary can tell a
//                  current result from a stale one without opening a template.
//   CalcRunner     runs due jobs in batches through an engine (Engines.cs):
//                    every case valid: health outputs equal their Expect, DCRs are numbers, statuses are not blank
//                    per check: the largest DCR and the case, row and connection it came from (a status output that
//                    is not OK-like marks its check NG)
//                    records: the calculated copy the governing case was read from, one per check (checks with the
//                    same governing case share it). They are the filled-in calcs the engineer opens and issues, so
//                    they sit beside the work folder: <project>\FilledInCalcs\<template>_<mark>.xlsx, with the
//                    beam end added where each beam end has its own copy and the load case where a calc keeps more
//                    than one. The stamp of each (engine and version, template SHA, case, DCRs, rev, input hash) stays
//                    in the work folder: records\<rev>\<calc>\s<step>....calcflow.json
//                    FilledInCalcs holds the copies of the model in use. Before the first run on a newly named
//                    model the copies of the model before go to FilledInCalcs\Earlier\<its name> (SetAside), and
//                    a job whose inputs have not changed since carries its record forward from there instead of
//                    calculating again
//                  data\results\<calc>__s<step>.csv (every case's outputs and validity), ...checks.csv (per check and
//                  connection), data\calc-state.csv (one row per job); each job is saved as it finishes, so a run
//                  that is stopped keeps every job it finished.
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
    // ===================================================================================== the plan's sources

    public static class PlanManifest
    {
        public const string FileName = "plan-manifest.txt";

        // the plan folder's manifest: where each source is and its SHA-256 now
        public static void Write(string planDir, AnalysisPackage pkg, Library lib, Register reg, string templatesDir)
        {
            var sb = new StringBuilder();
            sb.Append("# CalcFlow plan manifest: the sources this plan was made from (a run refuses the plan when one changes)\r\n");
            foreach (string[] kv in Sources(pkg.Folder, lib.Folder, reg.Path, templatesDir)) sb.Append(kv[0]).Append('\t').Append(kv[1]).Append("\r\n");
            File.WriteAllText(Path.Combine(planDir, FileName), sb.ToString(), new UTF8Encoding(false));
        }

        public static Dictionary<string, string> Read(string planDir)
        {
            var d = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            string p = Path.Combine(planDir, FileName);
            if (!File.Exists(p)) return d;
            foreach (string line in File.ReadAllLines(p))
            {
                if (line.StartsWith("#", StringComparison.Ordinal)) continue;
                int t = line.IndexOf('\t');
                if (t > 0) d[line.Substring(0, t)] = line.Substring(t + 1);
            }
            return d;
        }

        // what changed since the plan was made (empty: the plan is current)
        public static List<string> Stale(string planDir)
        {
            var why = new List<string>();
            Dictionary<string, string> m = Read(planDir);
            if (m.Count == 0) { why.Add("the plan folder has no " + FileName + " (made before CalcFlow ran calcs): run plan again"); return why; }
            string pkg = Get(m, "package"), lib = Get(m, "library"), reg = Get(m, "register"), tpl = Get(m, "templates");
            foreach (string[] kv in Sources(pkg, lib, reg, tpl))
            {
                string was = Get(m, kv[0]);
                if (!string.Equals(was, kv[1], StringComparison.OrdinalIgnoreCase)) why.Add(Describe(kv[0], m) + " changed since the plan was made");
            }
            return why;
        }

        static string Describe(string key, Dictionary<string, string> m)
        {
            switch (key)
            {
                case "package.sha256": return "the analysis package (" + Get(m, "package") + ")";
                case "library.sha256": return "the calc library's text (" + Get(m, "library") + ")";
                case "register.sha256": return "the register (" + Get(m, "register") + ")";
                default: return key;
            }
        }

        static string Get(Dictionary<string, string> m, string k) { string v; return m.TryGetValue(k, out v) ? v : ""; }

        static List<string[]> Sources(string pkgFolder, string libFolder, string regPath, string templatesDir)
        {
            var l = new List<string[]>();
            l.Add(new[] { "package", pkgFolder });
            l.Add(new[] { "package.sha256", FolderSha(pkgFolder, "*.*") });
            l.Add(new[] { "library", libFolder });
            l.Add(new[] { "library.sha256", FolderSha(Path.Combine(libFolder, Library.TextFolder), "*.csv") });
            l.Add(new[] { "register", regPath });
            l.Add(new[] { "register.sha256", File.Exists(regPath) ? SharedFile.Sha256(regPath) : "missing" });
            l.Add(new[] { "templates", templatesDir });
            return l;
        }

        // the files of a folder (not its subfolders) as one hash of their names and contents
        public static string FolderSha(string dir, string pattern)
        {
            if (!Directory.Exists(dir)) return "missing";
            var sb = new StringBuilder();
            foreach (string f in Directory.GetFiles(dir, pattern).OrderBy(x => Path.GetFileName(x), StringComparer.Ordinal))
                sb.Append(Path.GetFileName(f)).Append(' ').Append(SharedFile.Sha256(f)).Append('\n');
            return SharedFile.Sha256Text(sb.ToString());
        }
    }

    // ===================================================================================== the plan, read back

    public sealed class PlanSet
    {
        public string Folder = "";
        public readonly List<Dictionary<string, string>> Calcs, Cells, Cases, Demands, Problems;
        public readonly Dictionary<string, string> Manifest;

        PlanSet(string dir)
        {
            Folder = Path.GetFullPath(dir);
            Calcs = Csv.ReadTable(Path.Combine(Folder, "calcs.csv"));
            Cells = Csv.ReadTable(Path.Combine(Folder, "plan.csv"));
            Cases = Csv.ReadTable(Path.Combine(Folder, "cases.csv"));
            Demands = Csv.ReadTable(Path.Combine(Folder, "demands.csv"));
            Problems = Csv.ReadTable(Path.Combine(Folder, "problems.csv"));
            Manifest = PlanManifest.Read(Folder);
        }

        public static PlanSet Load(string dir)
        {
            if (!File.Exists(Path.Combine(dir, "calcs.csv"))) throw new FileNotFoundException("Not a plan folder (no calcs.csv): " + dir);
            return new PlanSet(dir);
        }

        public string Source(string key) { string v; return Manifest.TryGetValue(key, out v) ? v : ""; }

        // the package folder's name: R03 for <project dir>\calcflow\package\MODEL-A\R03
        public string DefaultRev
        {
            get
            {
                string p = Source("package").TrimEnd('\\', '/');
                return p.Length == 0 ? "current" : Path.GetFileName(p);
            }
        }

        public static string V(Dictionary<string, string> d, string k) { string v; return d.TryGetValue(k, out v) ? (v ?? "") : ""; }
        public static int I(Dictionary<string, string> d, string k) { int n; return int.TryParse(V(d, k), NumberStyles.Integer, CultureInfo.InvariantCulture, out n) ? n : 0; }

        // the canonical text of everything a (calc, step) consumes: the template as pinned, the outputs read back, and
        // the plan's rows for it. Its SHA-256 is the job's input hash.
        public string Canonical(Library lib, string calc, int step, string template)
        {
            var sb = new StringBuilder();
            LibTemplate t;
            sb.Append("template ").Append(template);
            if (lib.Templates.TryGetValue(template, out t))
            {
                sb.Append(' ').Append(t.File).Append(' ').Append(t.Sha256).Append(' ').Append(t.Shape).Append(' ').Append(t.MaxCases).Append('\n');
                foreach (LibOutput o in t.Outputs)
                    sb.Append("out ").Append(o.Sheet).Append('!').Append(o.Cell).Append(' ').Append(o.Kind).Append(' ').Append(o.Check).Append(' ').Append(o.Expect).Append(' ').Append(o.PerCase ? "Y" : "N").Append('\n');
            }
            else sb.Append(" (not in the library)\n");
            foreach (var c in Cells.Where(x => V(x, "Calc") == calc && I(x, "Step") == step))
                sb.Append("cell ").Append(V(c, "Sheet")).Append('!').Append(V(c, "Cell")).Append('=').Append(V(c, "Value")).Append(' ').Append(V(c, "Unit")).Append('\n');
            foreach (var c in Cases.Where(x => V(x, "Calc") == calc && I(x, "Step") == step))
                sb.Append("case ").Append(V(c, "Row")).Append(' ').Append(V(c, "LC")).Append(' ').Append(V(c, "Connection")).Append(' ').Append(V(c, "Sheet")).Append('!').Append(V(c, "Cell")).Append('=').Append(V(c, "Value")).Append('\n');
            foreach (var d in Demands.Where(x => V(x, "Calc") == calc && I(x, "Step") == step))
                sb.Append("demand ").Append(V(d, "Row")).Append(' ').Append(V(d, "LC")).Append(' ').Append(V(d, "Connection")).Append('\n');
            return sb.ToString();
        }

        public string InputHash(Library lib, string calc, int step, string template) { return SharedFile.Sha256Text(Canonical(lib, calc, step, template)); }

        // (step, template) of a calc's type, in order
        public static List<LibStep> Steps(Library lib, string type)
        {
            LibType t;
            return lib.Types.TryGetValue(type, out t) ? t.Steps.OrderBy(s => s.Step).ToList() : new List<LibStep>();
        }
    }

    // ===================================================================================== jobs

    public sealed class OutputRead
    {
        public LibOutput Out;
        public string Label = "", Sheet = "";
        public int Row, Col;           // in the template (0-based); a per-case output of a case table moves down a row per case
    }

    public sealed class CaseRow
    {
        public int Row;                // the demand row (1-based, as in demands.csv)
        public string LC = "", Connection = "";
    }

    public sealed class CalcUnit
    {
        public string File = "";       // name of the copy in the run's folder
        public string OutPath = "";    // its calculated copy, until the job is finished
        public readonly List<CellWrite> Writes = new List<CellWrite>();
        public readonly List<CaseRow> Rows = new List<CaseRow>();
        public CalcJob Job;
    }

    public sealed class CalcJob
    {
        public string Calc = "", Type = "", Group = "", Template = "", TemplatePath = "", TemplateSha = "", Shape = "", InputHash = "";
        public int Step;
        public readonly List<string> Connections = new List<string>();
        public readonly List<CalcUnit> Units = new List<CalcUnit>();
        public readonly List<OutputRead> Reads = new List<OutputRead>();
        public string Problem = "";    // why it cannot run ("" when it can)
        public bool NeedsExcel;        // the template holds an Excel data table (a what-if table): LibreOffice gives every row one value
        public string Due = "";        // why it runs now ("" when it is up to date)
        public string Key { get { return Calc + "|" + Step.ToString(CultureInfo.InvariantCulture); } }

        // every ready (calc, step) of the plan; templatesDir holds the library's template files
        public static List<CalcJob> FromPlan(PlanSet plan, Library lib, string templatesDir)
        {
            var jobs = new List<CalcJob>();
            var books = new Dictionary<string, TemplateBook>(StringComparer.OrdinalIgnoreCase);
            var cellsBy = plan.Cells.ToLookup(x => PlanSet.V(x, "Calc") + "|" + PlanSet.V(x, "Step"));
            var casesBy = plan.Cases.ToLookup(x => PlanSet.V(x, "Calc") + "|" + PlanSet.V(x, "Step"));
            var demandsBy = plan.Demands.ToLookup(x => PlanSet.V(x, "Calc") + "|" + PlanSet.V(x, "Step"));
            foreach (var c in plan.Calcs)
            {
                if (PlanSet.V(c, "Status") != "Ready") continue;
                string calc = PlanSet.V(c, "Calc"), type = PlanSet.V(c, "Type");
                foreach (LibStep s in PlanSet.Steps(lib, type))
                {
                    var j = new CalcJob();
                    j.Calc = calc; j.Type = type; j.Group = PlanSet.V(c, "Group"); j.Step = s.Step; j.Template = s.Template;
                    j.Connections.AddRange(PlanSet.V(c, "Connections").Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries));
                    j.InputHash = plan.InputHash(lib, calc, s.Step, s.Template);
                    jobs.Add(j);
                    LibTemplate tpl;
                    if (!lib.Templates.TryGetValue(s.Template, out tpl)) { j.Problem = "template " + s.Template + " is not in the library"; continue; }
                    j.Shape = tpl.Shape; j.TemplateSha = tpl.Sha256;
                    j.TemplatePath = Path.Combine(templatesDir, tpl.File);
                    if (!File.Exists(j.TemplatePath)) { j.Problem = "the template file is missing: " + j.TemplatePath; continue; }
                    TemplateBook book;
                    if (!books.TryGetValue(j.TemplatePath, out book)) { book = TemplateBook.Open(j.TemplatePath); books[j.TemplatePath] = book; }
                    if (tpl.Sha256.Length > 0 && !string.Equals(book.Sha256, tpl.Sha256, StringComparison.OrdinalIgnoreCase)) { j.Problem = "the template file differs from the one the library pinned (" + j.TemplatePath + ")"; continue; }
                    j.NeedsExcel = book.Sheets.Any(sh => sh.Cells.Values.Any(cell => cell.FormulaKind == "dataTable"));
                    try { j.Build(tpl, book, cellsBy[j.Key].ToList(), casesBy[j.Key].ToList(), demandsBy[j.Key].ToList()); }
                    catch (Exception ex) { j.Problem = ex.Message; j.Units.Clear(); j.Reads.Clear(); }
                }
            }
            return jobs;
        }

        void Build(LibTemplate tpl, TemplateBook book, List<Dictionary<string, string>> cells, List<Dictionary<string, string>> cases, List<Dictionary<string, string>> demands)
        {
            var once = new List<CellWrite>();
            foreach (var c in cells) once.Add(Write(book, PlanSet.V(c, "Sheet"), PlanSet.V(c, "Cell"), PlanSet.V(c, "Value"), 0));
            var labels = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (LibOutput o in tpl.Outputs)
            {
                TSheet s; int r, col; string err;
                if (!book.Locate(o.Sheet, o.Cell, out s, out r, out col, out err)) throw new Exception("output " + o.Where + ": " + err);
                var rd = new OutputRead();
                rd.Out = o; rd.Sheet = s.Name; rd.Row = r; rd.Col = col;
                string label = o.Output.Length > 0 ? o.Output : o.Cell;
                if (!labels.Add(label)) { label = label + " (" + o.Sheet + "!" + o.Cell + ")"; labels.Add(label); }
                rd.Label = label;
                Reads.Add(rd);
            }
            var rows = demands.OrderBy(d => PlanSet.I(d, "Row")).ToList();
            if (rows.Count == 0) throw new Exception("the plan has no demand rows for it");
            var caseCells = cases.ToLookup(x => PlanSet.I(x, "Row"));
            int per = tpl.Shape == "case_table" ? (tpl.MaxCases > 0 ? tpl.MaxCases : rows.Count) : 1;
            for (int k = 0; k < rows.Count; k += per)
            {
                var u = new CalcUnit();
                u.Job = this;
                u.Writes.AddRange(once);
                for (int i = k; i < Math.Min(rows.Count, k + per); i++)
                {
                    int row = PlanSet.I(rows[i], "Row");
                    var cr = new CaseRow();
                    cr.Row = row; cr.LC = PlanSet.V(rows[i], "LC"); cr.Connection = PlanSet.V(rows[i], "Connection");
                    u.Rows.Add(cr);
                    foreach (var c in caseCells[row]) u.Writes.Add(Write(book, PlanSet.V(c, "Sheet"), PlanSet.V(c, "Cell"), PlanSet.V(c, "Value"), i - k));
                }
                // the rows of the table this evaluation does not use are emptied: a template's sample rows, or the
                // rows of a longer run before, would be calculated with it
                if (tpl.Shape == "case_table" && tpl.MaxCases > 0)
                    for (int i = u.Rows.Count; i < tpl.MaxCases; i++)
                        foreach (LibInput inp in tpl.Inputs.Where(x => x.PerCase && x.Binding.Length > 0)) u.Writes.Add(Write(book, inp.Sheet, inp.Cell, "", i));
                Units.Add(u);
            }
        }

        // a plan value as the template's cell holds it: text where the template has text, else a number when it reads
        // as one; blank stays blank. shift: rows down (a case table's later rows)
        static CellWrite Write(TemplateBook book, string sheet, string cell, string value, int shift)
        {
            TSheet s; int r, c; string err;
            if (!book.Locate(sheet, cell, out s, out r, out c, out err)) throw new Exception("input " + sheet + "!" + cell + ": " + err);
            r += shift;
            TCell t = s.Get(r, c);
            object v = value;
            bool text = t != null && (t.Type == "s" || t.Type == "str" || t.Type == "inlineStr");
            double d;
            if (value.Length == 0) v = null;
            else if (!text && double.TryParse(value, NumberStyles.Float, CultureInfo.InvariantCulture, out d)) v = d;
            else if (t != null && t.Type == "b" && (value.Equals("TRUE", StringComparison.OrdinalIgnoreCase) || value.Equals("FALSE", StringComparison.OrdinalIgnoreCase))) v = value.Equals("TRUE", StringComparison.OrdinalIgnoreCase);
            return new CellWrite(s.Name, Xlsx.Ref(r, c), v);
        }

        public int CaseCount { get { return Units.Sum(u => u.Rows.Count); } }
    }

    // ===================================================================================== results and state

    public sealed class CaseResult
    {
        public CaseRow Case;
        public CalcUnit Unit;
        public string[] Values;        // one per OutputRead (as the cell shows it)
        public bool Ran, Valid;
        public string Why = "";
    }

    public sealed class CheckResult
    {
        public string Check = "", Connection = "";     // Connection "" = the whole calc
        public double Max = double.NaN;
        public string LC = "", Status = "";             // Status: OK-like text, NG, or "" when the check has no status output
        public string Mode = "";                        // what the governing result's calculated label read in that calc ("" none)
        public int Row, Valid, Invalid;
        public string Record = "";                      // relative to the work folder
    }

    public sealed class CalcState
    {
        public string Calc = "", Template = "", Rev = "", Engine = "", EngineVersion = "", InputHash = "", TemplateSha = "";
        public string LastRun = "", Result = "", Records = "", Message = "", CarriedFrom = "";
        public int Step, Cases, Invalid, Failed;
        public double Seconds;
        public string Key { get { return Calc + "|" + Step.ToString(CultureInfo.InvariantCulture); } }
    }

    // data\calc-state.csv: the last run of each (calc, step)
    public sealed class CalcStateStore
    {
        public static readonly string[] Header = { "Calc", "Step", "Template", "Rev", "Engine", "Engine Version", "Input Hash", "Template Sha256", "Last Run", "Result", "Cases", "Invalid", "Failed", "Seconds", "Records", "Carried From", "Message" };
        public readonly Dictionary<string, CalcState> ByKey = new Dictionary<string, CalcState>(StringComparer.OrdinalIgnoreCase);

        public static CalcStateStore Load(string path)
        {
            var s = new CalcStateStore();
            foreach (var d in Csv.ReadTable(path))
            {
                var c = new CalcState();
                c.Calc = PlanSet.V(d, "Calc"); c.Step = PlanSet.I(d, "Step"); c.Template = PlanSet.V(d, "Template"); c.Rev = PlanSet.V(d, "Rev");
                c.Engine = PlanSet.V(d, "Engine"); c.EngineVersion = PlanSet.V(d, "Engine Version"); c.InputHash = PlanSet.V(d, "Input Hash");
                c.TemplateSha = PlanSet.V(d, "Template Sha256"); c.LastRun = PlanSet.V(d, "Last Run"); c.Result = PlanSet.V(d, "Result");
                c.Cases = PlanSet.I(d, "Cases"); c.Invalid = PlanSet.I(d, "Invalid"); c.Failed = PlanSet.I(d, "Failed");
                double sec = Csv.ParseNum(PlanSet.V(d, "Seconds")); c.Seconds = double.IsNaN(sec) ? 0 : sec;
                c.Records = PlanSet.V(d, "Records"); c.CarriedFrom = PlanSet.V(d, "Carried From"); c.Message = PlanSet.V(d, "Message");
                if (c.Calc.Length > 0) s.ByKey[c.Key] = c;
            }
            return s;
        }

        public CalcState Get(string calc, int step)
        {
            CalcState c;
            return ByKey.TryGetValue(calc + "|" + step.ToString(CultureInfo.InvariantCulture), out c) ? c : null;
        }

        public void Save(string path)
        {
            Csv.Write(path, Header, ByKey.Values.OrderBy(c => c.Calc, NaturalComparer.Instance).ThenBy(c => c.Step)
                .Select(c => new object[] { c.Calc, c.Step, c.Template, c.Rev, c.Engine, c.EngineVersion, c.InputHash, c.TemplateSha, c.LastRun, c.Result,
                    c.Cases, c.Invalid, c.Failed, Math.Round(c.Seconds, 1), c.Records, c.CarriedFrom, c.Message }));
        }
    }

    public sealed class RunSummary
    {
        public int Jobs, Ok, Invalid, Failed, Carried, Cases, Evaluations;
        public double Seconds;
        public readonly List<string> Messages = new List<string>();
        // a newly named model: what was moved to the folder of the model before, a line per model; and the files
        // that could not be moved, each with why (then nothing was calculated)
        public readonly List<string> Aside = new List<string>();
        public readonly List<string[]> Stuck = new List<string[]>();
    }

    // ===================================================================================== the runner

    public sealed class CalcRunner
    {
        public static readonly string[] OkStatus = { "OK", "O.K.", "OKAY", "PASS", "PASSES", "PASSED", "GOOD", "SAFE", "Y", "YES", "TRUE", "ADEQUATE", "ACCEPTABLE", "SATISFACTORY" };

        public readonly string Work, Rev, Package;
        public string StatePath { get { return Path.Combine(Path.Combine(Work, "data"), "calc-state.csv"); } }
        public string ResultsDir { get { return Path.Combine(Path.Combine(Work, "data"), "results"); } }
        public bool KeepRunFolder;
        public Action<string> Log = delegate { };

        public CalcRunner(string workDir, string rev, string package)
        {
            Work = Path.GetFullPath(workDir); Rev = rev; Package = package ?? "";
        }

        // marks each job's Due ("" = up to date). all: every job; calcs: only these calc ids (empty = every calc)
        public List<CalcJob> Due(IList<CalcJob> jobs, bool all, ICollection<string> calcs)
        {
            CalcStateStore st = CalcStateStore.Load(StatePath);
            var due = new List<CalcJob>();
            foreach (CalcJob j in jobs)
            {
                j.Due = "";
                if (calcs != null && calcs.Count > 0 && !calcs.Contains(j.Calc, StringComparer.OrdinalIgnoreCase)) continue;
                CalcState s = st.Get(j.Calc, j.Step);
                if (all) j.Due = "asked for (-All)";
                else if (s == null) j.Due = "never run";
                else if (s.Result == "FAILED") j.Due = "failed last time";
                else if (!string.Equals(s.InputHash, j.InputHash, StringComparison.OrdinalIgnoreCase)) j.Due = "inputs changed";
                else if (!string.Equals(s.Rev, Rev, StringComparison.OrdinalIgnoreCase)) j.Due = "new revision " + Rev + " (carried from " + s.Rev + ")";
                else if (RecordsMissing(s)) j.Due = "a record is missing";
                else if (RecordsElsewhere(s)) j.Due = MovedDue;
                else if (RecordsRenamed(s, j)) j.Due = RenamedDue;
                if (j.Due.Length > 0) due.Add(j);
            }
            return due;
        }

        // The calc steps that stand as invalid or failed as the workbook is now: their last run, on these inputs and
        // this revision, ended so. An invalid step is not due again while its inputs are the same (it would end the
        // same way), so a run that has nothing to calculate still has these to say.
        public List<CalcState> Standing(IList<CalcJob> jobs)
        {
            CalcStateStore st = CalcStateStore.Load(StatePath);
            var list = new List<CalcState>();
            foreach (CalcJob j in jobs)
            {
                CalcState s = st.Get(j.Calc, j.Step);
                if (s == null || (s.Result != "INVALID" && s.Result != "FAILED")) continue;
                if (!string.Equals(s.InputHash, j.InputHash, StringComparison.OrdinalIgnoreCase) || !string.Equals(s.Rev, Rev, StringComparison.OrdinalIgnoreCase)) continue;
                list.Add(s);
            }
            return list;
        }

        public const string RetiredFolder = "No longer used";
        // Why a step whose filled-in copy is named for another connection or template than the step has now runs
        // once more (2026-12-29: a connection can be renamed on 1 Connections). A copy's name is its template, its
        // connection and its beam end, so a copy left under the name of before would be a record nobody looks for.
        public const string RenamedDue = "its connection or template has another name";

        bool RecordsRenamed(CalcState s, CalcJob j)
        {
            string b = RecordBase(j);
            return s.Records.Split(new[] { '|' }, StringSplitOptions.RemoveEmptyEntries).Any(r => InFilled(r) && !IsCopyOf(Path.GetFileNameWithoutExtension(r), b));
        }

        // The copies such steps left under the name of before go to "No longer used", with the PDFs printed from
        // them, before the steps run again and write their copies under today's name. Returns the files moved. One
        // that cannot be moved (open in Excel) stays where it is.
        public List<string> AsideRenamed(IList<CalcJob> due)
        {
            var moved = new List<string>();
            CalcStateStore st = CalcStateStore.Load(StatePath);
            string aside = Path.Combine(FilledDir, RetiredFolder);
            foreach (CalcJob j in due)
            {
                CalcState s = j.Due == RenamedDue ? st.Get(j.Calc, j.Step) : null;
                if (s == null) continue;
                string b = RecordBase(j);
                foreach (string r in s.Records.Split(new[] { '|' }, StringSplitOptions.RemoveEmptyEntries))
                {
                    string src = Path.GetFullPath(Path.Combine(Work, r));
                    if (!File.Exists(src) || !InFilled(r) || IsCopyOf(Path.GetFileNameWithoutExtension(r), b)) continue;
                    if (ToRetired(src, aside)) moved.Add(Path.GetFileName(src));
                }
            }
            return moved;
        }

        // a filled-in copy moved to "No longer used", with the PDFs printed from it; false when it cannot be moved
        bool ToRetired(string src, string aside)
        {
            try
            {
                Directory.CreateDirectory(aside);
                string dst = Path.Combine(aside, Path.GetFileName(src));
                if (File.Exists(dst)) File.Delete(dst);
                File.Move(src, dst);
                foreach (string pdf in Pdfs.Of(Pdfs.Dir(Work), Path.GetFileNameWithoutExtension(src)))
                {
                    string to = Path.Combine(aside, Path.GetFileName(pdf));
                    if (File.Exists(to)) File.Delete(to);
                    File.Move(pdf, to);
                }
                return true;
            }
            catch (IOException) { return false; }
            catch (UnauthorizedAccessException) { return false; }
        }
        // why a step whose copy is kept somewhere else than FilledInCalcs itself runs once more
        public const string MovedDue = "its filled-in copy goes to " + FilledFolder;

        // The calcs of this revision that the plan no longer has (a connection taken off its beam end, a connection
        // deleted): each leaves the records of the runs, and its filled-in copies go to a folder of their own beside
        // the others, so that what is in FilledInCalcs is what the summary reports. Each as "calc (template)".
        // calcIds: every calc of the plan, ready or not (one that has gaps is still the workbook's).
        public List<string> Retire(ICollection<string> calcIds)
        {
            CalcStateStore st = CalcStateStore.Load(StatePath);
            var gone = st.ByKey.Values.Where(s => string.Equals(s.Rev, Rev, StringComparison.OrdinalIgnoreCase) && !calcIds.Contains(s.Calc, StringComparer.OrdinalIgnoreCase)).ToList();
            var said = new List<string>();
            if (gone.Count == 0) return said;
            string aside = Path.Combine(FilledDir, RetiredFolder);
            foreach (CalcState s in gone)
            {
                foreach (string r in s.Records.Split(new[] { '|' }, StringSplitOptions.RemoveEmptyEntries))
                {
                    string src = Path.GetFullPath(Path.Combine(Work, r));
                    if (!File.Exists(src) || !InFilled(r)) continue;
                    // (the PDFs printed from it go with it)
                    ToRetired(src, aside);
                }
                st.ByKey.Remove(s.Key);
                said.Add(RegisterSchema.IdWords(s.Calc) + " (" + s.Template + ")");
            }
            st.Save(StatePath);
            return said;
        }

        bool RecordsMissing(CalcState s)
        {
            foreach (string r in s.Records.Split(new[] { '|' }, StringSplitOptions.RemoveEmptyEntries))
                if (!File.Exists(Path.Combine(Work, r))) return true;
            return false;
        }

        // ---- the filled-in copies: <project>\FilledInCalcs, beside the work folder (<project>\calcflow). It holds
        // the copies of the model in use; the copies of a model before it are in FilledInCalcs\Earlier\<its name>.
        // (Until 2026-12-09 every model had a folder of its own, FilledInCalcs\<rev>. A copy kept so is left where it
        // is, and its step runs once more: RecordsElsewhere.)
        public const string FilledFolder = "FilledInCalcs";
        public const string EarlierFolder = "Earlier";
        public const string RecordColumn = "Filled-in copy";     // of a row in a calc's results: the copy kept that holds it
        const int MaxPath = 259, MaxDir = 247;      // what Windows takes for a file's full name and for its folder

        string WorkFull { get { return Path.GetFullPath(Work).TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar); } }
        public string FilledDir { get { return FilledDirOf(Work); } }
        public static string FilledDirOf(string workDir)
        {
            string w = Path.GetFullPath(workDir).TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);
            return Path.Combine(Path.GetDirectoryName(w) ?? w, FilledFolder);
        }
        string StampDir(string rev, string calc) { return Path.Combine(Path.Combine(Path.Combine(Work, "records"), SafeName(rev)), SafeName(calc)); }

        // the name of a calc's filled-in copy, without its extension: the template (its ID and short name) and the
        // mark; the beam end too where each beam end of the mark has a copy of its own; the step when it is not the first
        public static string RecordBase(CalcJob j)
        {
            string mark = j.Type.Length > 0 ? j.Type : j.Calc;
            string n = SafeName(j.Template) + "_" + SafeName(mark);
            if (!string.Equals(j.Calc, mark, StringComparison.OrdinalIgnoreCase)) n += "_" + SafeName(j.Calc);
            if (j.Step > 1) n += "_s" + j.Step.ToString(CultureInfo.InvariantCulture);
            return n;
        }

        // the stamp of a filled-in copy, in the work folder: named by the step and by what the copy's name adds to
        // the calc's (s1.calcflow.json, s1_LC101.calcflow.json, s1_invalid.calcflow.json)
        string StampPath(string rev, CalcJob j, string record)
        {
            string name = Path.GetFileNameWithoutExtension(record), b = RecordBase(j);
            string tail = name.StartsWith(b, StringComparison.OrdinalIgnoreCase) ? name.Substring(b.Length) : "_" + name;
            return Path.Combine(StampDir(rev, j.Calc), "s" + j.Step.ToString(CultureInfo.InvariantCulture) + tail + ".calcflow.json");
        }

        static bool SameDir(string a, string b)
        {
            char[] ends = { Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar };
            return string.Equals(a.TrimEnd(ends), b.TrimEnd(ends), StringComparison.OrdinalIgnoreCase);
        }

        // the record is in FilledInCalcs itself
        bool InFilled(string record)
        {
            string dir = Path.GetDirectoryName(Path.GetFullPath(Path.Combine(Work, record)));
            return dir != null && SameDir(dir, FilledDir);
        }

        // the record was set aside with the others of its model: FilledInCalcs\Earlier\<rev>
        bool InEarlier(string record)
        {
            string dir = Path.GetDirectoryName(Path.GetFullPath(Path.Combine(Work, record)));
            string up = dir == null ? null : Path.GetDirectoryName(dir);
            return up != null && SameDir(up, Path.Combine(FilledDir, EarlierFolder));
        }

        // a record kept an earlier way: in a folder of its model's (FilledInCalcs\<rev>), or inside the work folder
        bool RecordsElsewhere(CalcState s)
        {
            return s.Records.Split(new[] { '|' }, StringSplitOptions.RemoveEmptyEntries).Any(r => !InFilled(r));
        }

        // Where the copies of these steps are kept, for the steps that run once more because it is not FilledInCalcs
        // itself (MovedDue): the folders, named from the project folder. The copies stay there, and the run says so.
        // Asked before the run, which gives each step its new record. (Not the tool's own Earlier: a calc left on
        // a model whose name comes back runs once more too, and that folder is not one to clear away.)
        public List<string> KeptBefore(IList<CalcJob> jobs)
        {
            CalcStateStore st = CalcStateStore.Load(StatePath);
            var dirs = new List<string>();
            string project = (Path.GetDirectoryName(WorkFull) ?? WorkFull).TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar) + Path.DirectorySeparatorChar;
            foreach (CalcJob j in jobs)
            {
                CalcState s = j.Due == MovedDue ? st.Get(j.Calc, j.Step) : null;
                if (s == null) continue;
                foreach (string r in s.Records.Split(new[] { '|' }, StringSplitOptions.RemoveEmptyEntries))
                {
                    string full = Path.GetFullPath(Path.Combine(Work, r));
                    if (InFilled(r) || InEarlier(r) || !File.Exists(full)) continue;
                    string d = Path.GetDirectoryName(full);
                    if (d.StartsWith(project, StringComparison.OrdinalIgnoreCase)) d = d.Substring(project.Length);
                    if (!dirs.Contains(d, StringComparer.OrdinalIgnoreCase)) dirs.Add(d);
                }
            }
            return dirs;
        }

        // ---- a newly named model: the copies of the model before leave FilledInCalcs
        // Every copy that a calc of another revision still has in FilledInCalcs itself goes to
        // FilledInCalcs\Earlier\<that revision>, with the files of its plate model (STD Models there), and the state
        // and the results name it where it is now. FilledInCalcs then holds this model's alone; a calc whose inputs
        // are the same is carried from there (Carry), which copies. The copies of calcs taken out of the workbook
        // (No longer used) go with the latest of the models set aside. Nothing is written over: a folder that
        // already holds a file of the same name (a model's name used a second time) is left, and the copies go to
        // "<rev> (2)". said: a line per model moved. Returns the files that could not be moved (open in Excel or in
        // STAAD), each with why: the run then calculates nothing, since it would write over them.
        List<string[]> SetAside(CalcStateStore st, List<string> said)
        {
            var stuck = new List<string[]>();
            char[] bar = { '|' };
            var rows = st.ByKey.Values.Where(s => !string.Equals(s.Rev, Rev, StringComparison.OrdinalIgnoreCase)
                && s.Records.Split(bar, StringSplitOptions.RemoveEmptyEntries).Any(r => InFilled(r) && File.Exists(Path.Combine(Work, r)))).ToList();
            if (rows.Count == 0) return stuck;
            string modelDir = Models.Dir(Work), pdfDir = Pdfs.Dir(Work), lastAside = null, lastRun = "";
            try
            {
                foreach (var g in rows.GroupBy(s => SafeName(s.Rev), StringComparer.OrdinalIgnoreCase))
                {
                    // (what goes, by its name under the folder: the folder is chosen so that none is there already)
                    var names = new List<string>();
                    foreach (CalcState s in g)
                        foreach (string r in s.Records.Split(bar, StringSplitOptions.RemoveEmptyEntries).Where(x => InFilled(x)))
                        {
                            names.Add(Path.GetFileName(r));
                            names.AddRange(ModelFiles(modelDir, Path.GetFileNameWithoutExtension(r)).Select(m => Path.Combine(Models.Folder, Path.GetFileName(m))));
                            names.AddRange(Pdfs.Of(pdfDir, Path.GetFileNameWithoutExtension(r)).Select(m => Path.Combine(Pdfs.Folder, Path.GetFileName(m))));
                        }
                    string aside = AsideDir(g.Key, names);
                    int n = 0;
                    foreach (CalcState s in g)
                    {
                        var now = new List<string>();
                        bool moved = false;
                        foreach (string r in s.Records.Split(bar, StringSplitOptions.RemoveEmptyEntries))
                        {
                            string src = Path.GetFullPath(Path.Combine(Work, r));
                            if (!InFilled(r) || !File.Exists(src)) { now.Add(r); continue; }
                            string[] not = MoveAside(src, aside, modelDir, pdfDir);
                            if (not == null) { now.Add(Relative(Path.Combine(aside, Path.GetFileName(src)))); moved = true; n++; }
                            else { now.Add(r); stuck.Add(not); }
                        }
                        if (!moved) continue;
                        s.Records = string.Join("|", now.ToArray());
                        Repoint(s.Calc, s.Step, now);
                        if (string.CompareOrdinal(s.LastRun, lastRun) >= 0) { lastRun = s.LastRun; lastAside = aside; }
                    }
                    if (n > 0)
                        said.Add("the " + n.ToString(CultureInfo.InvariantCulture) + " filled-in calc(s) of model " + g.First().Rev + " are now in " + Path.Combine(Path.Combine(FilledFolder, EarlierFolder), Path.GetFileName(aside))
                            + (Directory.Exists(Path.Combine(aside, Models.Folder)) ? ", their plate models in " + Models.Folder + " there" : ""));
                }
            }
            finally { st.Save(StatePath); }
            string retired = Path.Combine(FilledDir, RetiredFolder);
            if (lastAside != null && Directory.Exists(retired))
            {
                string to = Path.Combine(lastAside, RetiredFolder);
                foreach (string f in Directory.GetFiles(retired))
                    try
                    {
                        string dst = Path.Combine(to, Path.GetFileName(f));
                        if (File.Exists(dst)) continue;
                        Directory.CreateDirectory(to);
                        File.Move(f, dst);
                    }
                    catch (IOException) { }
                    catch (UnauthorizedAccessException) { }
                try { if (Directory.GetFileSystemEntries(retired).Length == 0) Directory.Delete(retired); }
                catch (IOException) { }
                catch (UnauthorizedAccessException) { }
            }
            return stuck;
        }

        // the files of a copy's plate model: the .std named as the copy, and what STAAD wrote under that name
        static List<string> ModelFiles(string modelDir, string name)
        {
            if (!Directory.Exists(modelDir)) return new List<string>();
            return Directory.GetFiles(modelDir).Where(f => string.Equals(Path.GetFileNameWithoutExtension(f), name, StringComparison.OrdinalIgnoreCase)).ToList();
        }

        // FilledInCalcs\Earlier\<rev>, or "<rev> (2)" ... when that folder holds one of these names already
        string AsideDir(string rev, ICollection<string> names)
        {
            string root = Path.Combine(FilledDir, EarlierFolder);
            for (int i = 1; ; i++)
            {
                string dir = Path.Combine(root, i == 1 ? rev : rev + " (" + i.ToString(CultureInfo.InvariantCulture) + ")");
                if (!Directory.Exists(dir) || !names.Any(n => File.Exists(Path.Combine(dir, n)))) return dir;
            }
        }

        // A copy moved to the folder of its model, the files of its plate model and its PDFs first: one that cannot
        // move leaves the copy where it is, and the next run takes the rest. null when it is done, or the file and
        // why not.
        static string[] MoveAside(string src, string aside, string modelDir, string pdfDir)
        {
            string at = src;
            try
            {
                string models = Path.Combine(aside, Models.Folder), pdfs = Path.Combine(aside, Pdfs.Folder);
                foreach (string m in ModelFiles(modelDir, Path.GetFileNameWithoutExtension(src)))
                {
                    at = m;
                    Directory.CreateDirectory(models);
                    File.Move(m, Path.Combine(models, Path.GetFileName(m)));
                }
                foreach (string m in Pdfs.Of(pdfDir, Path.GetFileNameWithoutExtension(src)))
                {
                    at = m;
                    Directory.CreateDirectory(pdfs);
                    File.Move(m, Path.Combine(pdfs, Path.GetFileName(m)));
                }
                at = src;
                Directory.CreateDirectory(aside);
                File.Move(src, Path.Combine(aside, Path.GetFileName(src)));
                return null;
            }
            catch (IOException ex) { return new[] { Path.GetFileName(at), ex.Message.Trim() }; }
            catch (UnauthorizedAccessException ex) { return new[] { Path.GetFileName(at), ex.Message.Trim() }; }
        }

        // the checks file and the rows of a step name its filled-in copies: pointed at where they are now, by name
        void Repoint(string calc, int step, IList<string> now)
        {
            string stemOf = Path.Combine(ResultsDir, SafeName(calc) + "__s" + step.ToString(CultureInfo.InvariantCulture));
            foreach (string checks in new[] { stemOf + ".checks.csv", stemOf + ".csv" })
            if (File.Exists(checks))
            {
                var rows = Csv.ReadAll(checks);
                int rc = rows.Count == 0 ? -1 : Array.IndexOf(rows[0], checks.EndsWith(".checks.csv", StringComparison.OrdinalIgnoreCase) ? "Record" : RecordColumn);
                if (rc < 0) continue;
                for (int i = 1; i < rows.Count; i++)
                    if (rc < rows[i].Length && rows[i][rc].Length > 0)
                    {
                        string name = Path.GetFileName(rows[i][rc].Replace('\\', '/'));
                        string hit = now.FirstOrDefault(m => Path.GetFileName(m.Replace('\\', '/')) == name);
                        if (hit != null) rows[i][rc] = hit;
                    }
                Csv.Write(checks, rows[0], rows.Skip(1).Select(r => r.Cast<object>().ToArray()));
            }
        }

        // a name (without its extension) is that of a copy this job keeps: the plain one, one of a load case, the
        // invalid one, one of a batch
        static bool IsCopyOf(string n, string b)
        {
            return string.Equals(n, b, StringComparison.OrdinalIgnoreCase) || n.StartsWith(b + "_LC", StringComparison.OrdinalIgnoreCase) || string.Equals(n, b + "_invalid", StringComparison.OrdinalIgnoreCase)
                || (n.StartsWith(b, StringComparison.OrdinalIgnoreCase) && Regex.IsMatch(n.Substring(b.Length), @"^_part\d+of\d+$", RegexOptions.IgnoreCase));
        }

        // the filled-in copies and stamps a job left in this revision, before it writes them again; and the PDFs
        // printed from those copies, which would no longer be of the calc (2026-12-09, the engineer's choice: removed
        // at once). A PDF that cannot be deleted (open in a viewer) is left: it is older than the new copy, so the
        // next print takes it as out of date and writes over it.
        void ClearFilled(CalcJob j)
        {
            string b = RecordBase(j), step = "s" + j.Step.ToString(CultureInfo.InvariantCulture);
            if (Directory.Exists(FilledDir))
                foreach (string f in Directory.GetFiles(FilledDir))
                    if (IsCopyOf(Path.GetFileNameWithoutExtension(f), b)) File.Delete(f);
            string pdfs = Pdfs.Dir(Work);
            if (Directory.Exists(pdfs))
                foreach (string f in Directory.GetFiles(pdfs, "*.pdf"))
                    if (Pdfs.IsOf(Path.GetFileNameWithoutExtension(f), n => IsCopyOf(n, b)))
                        try { File.Delete(f); }
                        catch (IOException) { }
                        catch (UnauthorizedAccessException) { }
            string sd = StampDir(Rev, j.Calc);
            if (Directory.Exists(sd))
                foreach (string f in Directory.GetFiles(sd, "*.calcflow.json"))
                {
                    string n = Path.GetFileName(f);
                    if (n.StartsWith(step + "_", StringComparison.OrdinalIgnoreCase) || n.StartsWith(step + ".", StringComparison.OrdinalIgnoreCase)) File.Delete(f);
                }
        }

        // a filled-in copy written from src, with its stamp; null when it could not be: why is then what to say
        string WriteFilled(CalcJob j, string src, string name, string stamp, out string why)
        {
            why = "";
            string rec = Path.Combine(FilledDir, name + Path.GetExtension(j.TemplatePath).ToLowerInvariant());
            if (rec.Length > MaxPath || FilledDir.Length > MaxDir)
            {
                why = "the filled-in copy was not saved: its path has " + rec.Length.ToString(CultureInfo.InvariantCulture) + " characters, more than Windows takes (" + MaxPath.ToString(CultureInfo.InvariantCulture) + "): " + rec +
                    ". Shorten the template's Short name, the connection's name or the path of the project folder, then run it again";
                return null;
            }
            try
            {
                Directory.CreateDirectory(FilledDir);
                File.Copy(src, rec, true);
            }
            catch (IOException ex) { why = "the filled-in copy " + Path.GetFileName(rec) + " was not saved (" + ex.Message.Trim() + "): close it if it is open, then run it again"; return null; }
            catch (UnauthorizedAccessException ex) { why = "the filled-in copy " + Path.GetFileName(rec) + " was not saved (" + ex.Message.Trim() + ")"; return null; }
            string sp = StampPath(Rev, j, rec);
            if (sp.Length <= MaxPath)
            {
                Directory.CreateDirectory(Path.GetDirectoryName(sp));
                File.WriteAllText(sp, stamp, new UTF8Encoding(false));
            }
            return rec;
        }

        // runs the jobs (those with a Problem are recorded as FAILED with it); every job is saved as it finishes
        public RunSummary Run(ICalcEngine engine, IList<CalcJob> jobs)
        {
            var sum = new RunSummary();
            var clock = System.Diagnostics.Stopwatch.StartNew();
            CalcStateStore st = CalcStateStore.Load(StatePath);
            // (the first run on a newly named model: the copies of the model before leave FilledInCalcs first)
            sum.Stuck.AddRange(SetAside(st, sum.Aside));
            if (sum.Stuck.Count > 0) { sum.Seconds = clock.Elapsed.TotalSeconds; return sum; }
            string runDir = Path.Combine(Path.Combine(Work, "run"), DateTime.Now.ToString("yyyyMMdd-HHmmss", CultureInfo.InvariantCulture));
            string inDir = Path.Combine(runDir, "in");
            Directory.CreateDirectory(inDir);
            var pending = new List<CalcUnit>();
            var results = new Dictionary<CalcJob, List<CaseResult>>();
            var left = new Dictionary<CalcJob, int>();
            var started = new Dictionary<CalcJob, DateTime>();
            int n = 0;
            foreach (CalcJob j in jobs)
            {
                sum.Jobs++;
                if (j.Problem.Length == 0 && j.NeedsExcel && engine.Name == "LibreOffice")
                    j.Problem = "the template holds an Excel data table (a what-if table), which LibreOffice does not calculate row by row: run it with Excel (-Engine excel)";
                if (j.Problem.Length > 0)
                {
                    Save(st, j, engine, new List<CaseResult>(), "FAILED", j.Problem, 0, null);
                    sum.Failed++; sum.Messages.Add(j.Calc + " step " + j.Step + ": " + j.Problem);
                    continue;
                }
                CalcState prev = st.Get(j.Calc, j.Step);
                if (prev != null && prev.Result != "FAILED" && j.Due.StartsWith("new revision", StringComparison.Ordinal) && Carry(j, prev, st))
                {
                    sum.Carried++;
                    Log("carried  " + j.Calc + " step " + j.Step + " (" + j.Template + "): inputs unchanged since " + prev.Rev);
                    continue;
                }
                results[j] = new List<CaseResult>();
                left[j] = j.Units.Count;
                foreach (CalcUnit u in j.Units)
                {
                    n++;
                    u.File = "u" + n.ToString("D6", CultureInfo.InvariantCulture) + Path.GetExtension(j.TemplatePath).ToLowerInvariant();
                    pending.Add(u);
                }
            }
            int batchSize = Math.Max(1, engine.BatchSize), b = 0;
            // the bar counts the workbooks read back; while a batch is being calculated, the engine says how far it is
            // (Progress.Peek, from the Excel stage's heartbeat)
            Progress.Begin("run", "Running the calcs", pending.Count);
            for (int k = 0; k < pending.Count; k += batchSize)
            {
                b++;
                List<CalcUnit> batch = pending.Skip(k).Take(batchSize).ToList();
                Progress.Note("run", "filling in " + batch.Count.ToString(CultureInfo.InvariantCulture) + " workbook(s)");
                string outDir = Path.Combine(runDir, "out" + b.ToString(CultureInfo.InvariantCulture));
                var files = new List<string>();
                foreach (CalcUnit u in batch)
                {
                    if (!started.ContainsKey(u.Job)) started[u.Job] = DateTime.UtcNow;
                    string f = Path.Combine(inDir, u.File);
                    XlsxPatch.Write(u.Job.TemplatePath, f, u.Writes);
                    files.Add(f);
                }
                string batchError = "";
                Log(string.Format(CultureInfo.InvariantCulture, "batch {0}: {1} workbook(s) by {2}", b, batch.Count, engine.Name));
                Progress.Note("run", engine.Name + ": calculating " + batch.Count.ToString(CultureInfo.InvariantCulture) + " workbook(s)");
                try { engine.Recalculate(files, outDir); }
                catch (Exception ex) { batchError = ex.Message; sum.Messages.Add("batch " + b + ": " + ex.Message); }
                sum.Evaluations += batch.Count;
                foreach (CalcUnit u in batch)
                {
                    string outFile = Path.Combine(outDir, u.File);
                    Progress.Note("run", "reading " + u.Job.Calc);
                    results[u.Job].AddRange(Read(u, outFile, batchError));
                    Progress.Step("run");
                    left[u.Job]--;
                    if (left[u.Job] == 0)
                    {
                        double secs = (DateTime.UtcNow - started[u.Job]).TotalSeconds;
                        string res = Finish(st, u.Job, engine, results[u.Job], secs);
                        if (res == "OK") sum.Ok++; else if (res == "INVALID") sum.Invalid++; else sum.Failed++;
                        sum.Cases += u.Job.CaseCount;
                        results.Remove(u.Job);
                    }
                }
                foreach (string f in files) TryDelete(f);
            }
            Progress.End("run");
            if (!KeepRunFolder) TryDeleteDir(runDir);
            sum.Seconds = clock.Elapsed.TotalSeconds;
            return sum;
        }

        // the outputs of one evaluation, per case row
        List<CaseResult> Read(CalcUnit u, string outFile, string batchError)
        {
            var list = new List<CaseResult>();
            TemplateBook book = null;
            string why = "";
            if (!File.Exists(outFile)) why = batchError.Length > 0 ? batchError : "the engine did not calculate it";
            else
            {
                u.OutPath = outFile;
                try { book = TemplateBook.Open(outFile); }
                catch (Exception ex) { why = "its calculated copy cannot be read: " + ex.Message; }
            }
            for (int i = 0; i < u.Rows.Count; i++)
            {
                var cr = new CaseResult();
                cr.Case = u.Rows[i]; cr.Unit = u;
                cr.Values = new string[u.Job.Reads.Count];
                if (book == null) { cr.Ran = false; cr.Why = why; list.Add(cr); continue; }
                cr.Ran = true;
                var bad = new List<string>();
                for (int k = 0; k < u.Job.Reads.Count; k++)
                {
                    OutputRead rd = u.Job.Reads[k];
                    TSheet s = book.Sheet(rd.Sheet);
                    TCell c = s == null ? null : s.Get(rd.Row + (rd.Out.PerCase ? i : 0), rd.Col);
                    string v = c == null ? "" : c.Value;
                    cr.Values[k] = v;
                    string kind = rd.Out.Kind;
                    bool isError = c != null && c.Type == "e";
                    if (kind == "dcr")
                    {
                        double d = Csv.ParseNum(v);
                        if (isError || double.IsNaN(d) || double.IsInfinity(d)) bad.Add(rd.Label + " is " + (v.Length == 0 ? "empty" : v));
                    }
                    else if (kind == "health")
                    {
                        if (!SameValue(v, rd.Out.Expect)) bad.Add(rd.Label + " is " + (v.Length == 0 ? "empty" : v) + ", not " + rd.Out.Expect);
                    }
                    else if (kind == "status")
                    {
                        if (isError || v.Trim().Length == 0) bad.Add(rd.Label + " is " + (v.Length == 0 ? "empty" : v));
                    }
                }
                cr.Valid = bad.Count == 0;
                cr.Why = string.Join("; ", bad.ToArray());
                // #NAME? is not a bad input: the program that calculated the copy does not know a function of the template
                if (!cr.Valid && cr.Values.Any(x => (x ?? "").Trim() == "#NAME?"))
                    cr.Why += " (#NAME?: the program that calculated this copy lacks a function the template uses. LibreOffice does not have every Excel 365 function: such a template needs Excel)";
                list.Add(cr);
            }
            return list;
        }

        // TRUE / 1 / Y and the like compare as booleans, numbers as numbers, else text without case
        public static bool SameValue(string actual, string expect)
        {
            string a = (actual ?? "").Trim(), e = (expect ?? "").Trim();
            int ba = Bool(a), be = Bool(e);
            // LibreOffice saves a formula's TRUE / FALSE as 1 / 0: against a boolean, 1 and 0 are booleans
            if (be >= 0 && ba < 0) ba = NumBool(a);
            if (ba >= 0 && be < 0) be = NumBool(e);
            if (ba >= 0 && be >= 0) return ba == be;
            double x = Csv.ParseNum(a), y = Csv.ParseNum(e);
            if (!double.IsNaN(x) && !double.IsNaN(y)) return Math.Abs(x - y) <= 1e-9 * Math.Max(1, Math.Abs(y));
            return string.Equals(a, e, StringComparison.OrdinalIgnoreCase);
        }

        static int NumBool(string s)
        {
            double x = Csv.ParseNum(s);
            return x == 1 ? 1 : x == 0 ? 0 : -1;
        }

        static int Bool(string s)
        {
            string u = s.ToUpperInvariant();
            if (u == "TRUE" || u == "Y" || u == "YES") return 1;
            if (u == "FALSE" || u == "N" || u == "NO") return 0;
            return -1;
        }

        static bool OkLike(string s) { return OkStatus.Contains((s ?? "").Trim().ToUpperInvariant()); }

        // per check and connection: the governing case; records; the results files; the state row. Returns the result.
        string Finish(CalcStateStore st, CalcJob j, ICalcEngine engine, List<CaseResult> cases, double secs)
        {
            var checks = Checks(j, cases);
            int failed = cases.Count(c => !c.Ran), invalid = cases.Count(c => c.Ran && !c.Valid);
            string result = failed > 0 ? "FAILED" : invalid > 0 ? "INVALID" : "OK";
            string message = failed > 0 ? failed + " of " + cases.Count + " case(s) not calculated: " + cases.First(c => !c.Ran).Why
                : invalid > 0 ? invalid + " of " + cases.Count + " case(s) invalid: " + cases.First(c => c.Ran && !c.Valid).Why : "";
            // records: the governing case of each whole-calc check, one filled-in copy per evaluation. A calc with one
            // copy has the plain name; with several, each says the load case that governs in it
            var records = new List<string>();
            var recordOf = new Dictionary<CalcUnit, string>();
            var notSaved = new List<string>();
            try { ClearFilled(j); }
            catch (IOException ex) { notSaved.Add("an earlier filled-in copy could not be replaced (" + ex.Message.Trim() + "): close it if it is open, then run it again"); }
            catch (UnauthorizedAccessException ex) { notSaved.Add("an earlier filled-in copy could not be replaced (" + ex.Message.Trim() + ")"); }
            if (failed == 0 && notSaved.Count == 0)
            {
                string baseName = RecordBase(j), why;
                // A table of rows that did not fit one copy of the template (a batch of beam ends and load cases):
                // every copy is kept, named by its place among them, so that each beam end's rows can be opened. Else
                // one copy an evaluation that governs a check, as below.
                bool parts = j.Shape == "case_table" && j.Units.Count > 1;
                if (parts)
                {
                    int part = 0;
                    foreach (CalcUnit u in j.Units)
                    {
                        part++;
                        if (u.OutPath.Length == 0 || !File.Exists(u.OutPath)) continue;
                        var governs = checks.Where(c => c.Connection.Length == 0 && c.Row > 0 && UnitOf(cases, c.Row) == u).ToList();
                        string rec = WriteFilled(j, u.OutPath, baseName + PartTail(part, j.Units.Count), Stamp(j, engine, u, governs, cases), out why);
                        if (rec == null) { notSaved.Add(why); continue; }
                        recordOf[u] = Relative(rec);
                        records.Add(Relative(rec));
                    }
                }
                var groups = checks.Where(c => !parts && c.Connection.Length == 0 && c.Row > 0).GroupBy(c => UnitOf(cases, c.Row))
                    .Where(g => g.Key != null && g.Key.OutPath.Length > 0 && File.Exists(g.Key.OutPath)).ToList();
                var taken = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                foreach (var g in groups)
                {
                    CalcUnit u = g.Key;
                    string name = baseName;
                    if (groups.Count > 1)
                    {
                        CheckResult first = g.First();
                        name = baseName + "_LC" + SafeName(first.LC);
                        if (taken.Contains(name)) name += "_row" + first.Row.ToString(CultureInfo.InvariantCulture);
                    }
                    taken.Add(name);
                    string rec = WriteFilled(j, u.OutPath, name, Stamp(j, engine, u, g.ToList(), cases), out why);
                    if (rec == null) { notSaved.Add(why); continue; }
                    recordOf[u] = Relative(rec);
                    records.Add(Relative(rec));
                }
                // a calc with no check read back (a template filled in only for the model its macro writes) keeps its
                // first copy all the same
                CalcUnit only = !parts && groups.Count == 0 && invalid == 0 ? j.Units.FirstOrDefault(x => x.OutPath.Length > 0 && File.Exists(x.OutPath)) : null;
                if (only != null)
                {
                    string rec = WriteFilled(j, only.OutPath, baseName, Stamp(j, engine, only, new List<CheckResult>(), cases), out why);
                    if (rec == null) notSaved.Add(why); else { recordOf[only] = Relative(rec); records.Add(Relative(rec)); }
                }
                // an invalid step keeps its first invalid case, to be opened and seen
                CaseResult bad = cases.FirstOrDefault(c => c.Ran && !c.Valid);
                if (bad != null && !recordOf.ContainsKey(bad.Unit) && bad.Unit.OutPath.Length > 0 && File.Exists(bad.Unit.OutPath))
                {
                    string rec = WriteFilled(j, bad.Unit.OutPath, baseName + "_invalid", Stamp(j, engine, bad.Unit, new List<CheckResult>(), cases).TrimEnd().TrimEnd('}').TrimEnd() +
                        ",\n  \"invalid\": " + JsonText.Str(bad.Why) + "\n}\n", out why);
                    if (rec == null) notSaved.Add(why); else records.Add(Relative(rec));
                }
                // a connection of a group points at the record that holds its own governing case, when one does
                foreach (CheckResult c in checks)
                {
                    CalcUnit u = UnitOf(cases, c.Row);
                    string r;
                    if (u != null && recordOf.TryGetValue(u, out r)) c.Record = r;
                }
            }
            foreach (CalcUnit u in j.Units) { if (u.OutPath.Length > 0) TryDelete(u.OutPath); u.OutPath = ""; }
            // a copy that could not be saved is said; the results are kept all the same
            if (notSaved.Count > 0) message = (message.Length > 0 ? message + "; " : "") + string.Join("; ", notSaved.Distinct().ToArray());
            WriteResults(j, cases, checks, recordOf);
            Save(st, j, engine, cases, result, message, secs, records);
            Log(string.Format(CultureInfo.InvariantCulture, "{0,-8} {1} step {2} ({3}): {4} case(s){5}{6}", result.ToLowerInvariant(), j.Calc, j.Step, j.Template, cases.Count,
                checks.Where(c => c.Connection.Length == 0 && !double.IsNaN(c.Max)).Select(c => ", " + c.Check + " " + Csv.Num(Math.Round(c.Max, 4)) + " (case " + c.LC + ")").DefaultIfEmpty("").Aggregate((a, x) => a + x),
                message.Length > 0 ? " -- " + message : ""));
            return result;
        }

        // what the name of one copy of a batch adds to the calc's: its place among the copies (_part02of12)
        public static string PartTail(int part, int of)
        {
            string width = new string('0', of.ToString(CultureInfo.InvariantCulture).Length);
            return "_part" + part.ToString(width, CultureInfo.InvariantCulture) + "of" + of.ToString(CultureInfo.InvariantCulture);
        }

        static CalcUnit UnitOf(List<CaseResult> cases, int row)
        {
            if (row <= 0) return null;
            CaseResult c = cases.FirstOrDefault(x => x.Case.Row == row);
            return c == null ? null : c.Unit;
        }

        // the checks of a job: each Check (the dcr outputs' Check, else their label) over the valid cases, for the whole
        // calc (Connection "") and for each connection of a group; NG when a status output of the check is not OK-like
        public static List<CheckResult> Checks(CalcJob j, List<CaseResult> cases)
        {
            var list = new List<CheckResult>();
            var names = new List<string>();
            foreach (OutputRead rd in j.Reads)
            {
                if (rd.Out.Kind != "dcr" && rd.Out.Kind != "status") continue;
                string n = CheckName(rd);
                if (!names.Contains(n)) names.Add(n);
            }
            var conns = new List<string> { "" };
            if (j.Connections.Count > 1) conns.AddRange(j.Connections);
            foreach (string conn in conns)
                foreach (string name in names)
                {
                    var c = new CheckResult();
                    c.Check = name; c.Connection = conn;
                    foreach (CaseResult cr in cases)
                    {
                        if (conn.Length > 0 && cr.Case.Connection.Length > 0 && !string.Equals(cr.Case.Connection, conn, StringComparison.OrdinalIgnoreCase)) continue;
                        if (!cr.Ran) continue;
                        if (!cr.Valid) { c.Invalid++; continue; }
                        c.Valid++;
                        for (int k = 0; k < j.Reads.Count; k++)
                        {
                            OutputRead rd = j.Reads[k];
                            if (CheckName(rd) != name) continue;
                            if (rd.Out.Kind == "dcr")
                            {
                                double d = Csv.ParseNum(cr.Values[k]);
                                if (double.IsNaN(c.Max) || d > c.Max) { c.Max = d; c.LC = cr.Case.LC; c.Row = cr.Case.Row; c.Mode = ModeOf(j, cr, rd); }
                            }
                            else if (rd.Out.Kind == "status")
                            {
                                if (!OkLike(cr.Values[k])) { if (c.Status != "NG") { c.Status = "NG"; if (double.IsNaN(c.Max)) { c.LC = cr.Case.LC; c.Row = cr.Case.Row; } } }
                                else if (c.Status.Length == 0) c.Status = cr.Values[k].Trim();
                            }
                        }
                    }
                    if (c.Row == 0 && c.Valid > 0)
                    {
                        CaseResult first = cases.First(x => x.Ran && x.Valid && (conn.Length == 0 || x.Case.Connection.Length == 0 || string.Equals(x.Case.Connection, conn, StringComparison.OrdinalIgnoreCase)));
                        c.LC = first.Case.LC; c.Row = first.Case.Row;
                    }
                    list.Add(c);
                }
            return list;
        }

        public static string CheckName(OutputRead rd) { return rd.Out.Check.Length > 0 ? rd.Out.Check : rd.Label; }

        // what the calculated label of a result read in a case: the value of the result that reads the label back
        // (ProjectBook.ModeOutput), "" when the label is typed
        static string ModeOf(CalcJob j, CaseResult cr, OutputRead rd)
        {
            if (rd.Out.GuardCell.Length == 0) return "";
            string want = ProjectBook.ModeOutput(rd.Out.Sheet, rd.Out.GuardCell);
            for (int m = 0; m < j.Reads.Count; m++)
                if (string.Equals(j.Reads[m].Label, want, StringComparison.OrdinalIgnoreCase)) return (cr.Values[m] ?? "").Trim();
            return "";
        }

        // recordOf: the filled-in copy kept of an evaluation (none for one that was not kept)
        void WriteResults(CalcJob j, List<CaseResult> cases, List<CheckResult> checks, Dictionary<CalcUnit, string> recordOf)
        {
            string stem = Path.Combine(ResultsDir, SafeName(j.Calc) + "__s" + j.Step.ToString(CultureInfo.InvariantCulture));
            var head = new List<string> { "Row", "LC", "Connection", "Calculated", "Valid", "Why", RecordColumn };
            head.AddRange(j.Reads.Select(r => r.Label));
            Csv.Write(stem + ".csv", head, cases.OrderBy(c => c.Case.Row).Select(c =>
            {
                string kept;
                if (c.Unit == null || recordOf == null || !recordOf.TryGetValue(c.Unit, out kept)) kept = "";
                var row = new List<object> { c.Case.Row, c.Case.LC, c.Case.Connection, c.Ran ? "Y" : "N", c.Ran && c.Valid ? "Y" : "N", c.Why, kept };
                row.AddRange(c.Values.Select(v => (object)(v ?? "")));
                return row.ToArray();
            }));
            Csv.Write(stem + ".checks.csv", new[] { "Calc", "Step", "Template", "Check", "Connection", "Max DCR", "Status", "LC", "Row", "Valid Cases", "Invalid Cases", "Record", "Mode" },
                checks.Select(c => new object[] { j.Calc, j.Step, j.Template, c.Check, c.Connection, double.IsNaN(c.Max) ? "" : Csv.Num(c.Max), c.Status, c.LC, c.Row == 0 ? "" : c.Row.ToString(CultureInfo.InvariantCulture), c.Valid, c.Invalid, c.Record, c.Mode }));
        }

        void Save(CalcStateStore st, CalcJob j, ICalcEngine engine, List<CaseResult> cases, string result, string message, double secs, List<string> records)
        {
            var s = new CalcState();
            s.Calc = j.Calc; s.Step = j.Step; s.Template = j.Template; s.Rev = Rev; s.Engine = engine.Name; s.EngineVersion = engine.Version;
            s.InputHash = j.InputHash; s.TemplateSha = j.TemplateSha; s.LastRun = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture);
            s.Result = result; s.Cases = cases.Count; s.Invalid = cases.Count(c => c.Ran && !c.Valid); s.Failed = cases.Count(c => !c.Ran);
            s.Seconds = secs; s.Records = records == null ? "" : string.Join("|", records.ToArray()); s.Message = message;
            st.ByKey[s.Key] = s;
            st.Save(StatePath);
        }

        // inputs unchanged since an earlier revision: its records, set aside with that revision's (SetAside), copied
        // back into FilledInCalcs, its state moved on
        bool Carry(CalcJob j, CalcState prev, CalcStateStore st)
        {
            var recs = prev.Records.Split(new[] { '|' }, StringSplitOptions.RemoveEmptyEntries);
            if (recs.Any(r => !File.Exists(Path.Combine(Work, r)))) return false;
            // (a record kept an earlier way, in a folder of its model's or inside the work folder, is not carried: the
            // step runs again and writes its filled-in copy where they are kept now)
            if (recs.Any(r => !InEarlier(r))) return false;
            string recDir = FilledDir;
            if (recs.Any(r => Path.Combine(recDir, Path.GetFileName(r)).Length > MaxPath)) return false;
            try { ClearFilled(j); } catch (IOException) { return false; } catch (UnauthorizedAccessException) { return false; }
            var moved = new List<string>();
            foreach (string r in recs)
            {
                string src = Path.Combine(Work, r), dst = Path.Combine(recDir, Path.GetFileName(r));
                Directory.CreateDirectory(recDir);
                File.Copy(src, dst, true);
                // (with the time it had: a PDF printed from it is then not older than it)
                File.SetLastWriteTimeUtc(dst, File.GetLastWriteTimeUtc(src));
                string from = StampPath(prev.Rev, j, src), to = StampPath(Rev, j, dst);
                if (File.Exists(from) && to.Length <= MaxPath)
                {
                    string json = File.ReadAllText(from);
                    json = json.TrimEnd().TrimEnd('}').TrimEnd() + ",\n  \"carriedFrom\": " + JsonText.Str(prev.Rev) + ",\n  \"carriedTo\": " + JsonText.Str(Rev) + "\n}\n";
                    Directory.CreateDirectory(Path.GetDirectoryName(to));
                    File.WriteAllText(to, json, new UTF8Encoding(false));
                }
                moved.Add(Relative(dst));
                // (a copy a model was written from takes its model and the model's results along)
                Models.Carry(Path.Combine(Path.GetDirectoryName(Path.GetFullPath(src)), Models.Folder), Models.Dir(Work), Path.GetFileNameWithoutExtension(dst));
                // (and the PDFs printed from it)
                Pdfs.Carry(Path.Combine(Path.GetDirectoryName(Path.GetFullPath(src)), Pdfs.Folder), Pdfs.Dir(Work), Path.GetFileNameWithoutExtension(dst));
            }
            // the checks files and the rows name the records: point them at this revision's copies
            Repoint(j.Calc, j.Step, moved);
            var s = new CalcState();
            s.Calc = prev.Calc; s.Step = prev.Step; s.Template = prev.Template; s.Rev = Rev; s.Engine = prev.Engine; s.EngineVersion = prev.EngineVersion;
            s.InputHash = prev.InputHash; s.TemplateSha = prev.TemplateSha; s.LastRun = prev.LastRun; s.Result = prev.Result; s.Cases = prev.Cases;
            s.Invalid = prev.Invalid; s.Failed = prev.Failed; s.Seconds = prev.Seconds; s.Records = string.Join("|", moved.ToArray());
            s.CarriedFrom = prev.CarriedFrom.Length > 0 ? prev.CarriedFrom : prev.Rev; s.Message = prev.Message;
            st.ByKey[s.Key] = s;
            st.Save(StatePath);
            return true;
        }

        string Stamp(CalcJob j, ICalcEngine engine, CalcUnit u, List<CheckResult> governs, List<CaseResult> cases)
        {
            var sb = new StringBuilder();
            sb.Append("{\n");
            sb.Append("  \"tool\": \"CalcFlow\",\n");
            sb.Append("  \"calc\": ").Append(JsonText.Str(j.Calc)).Append(",\n");
            sb.Append("  \"type\": ").Append(JsonText.Str(j.Type)).Append(",\n");
            sb.Append("  \"step\": ").Append(j.Step.ToString(CultureInfo.InvariantCulture)).Append(",\n");
            sb.Append("  \"connections\": [").Append(string.Join(", ", j.Connections.Select(JsonText.Str).ToArray())).Append("],\n");
            sb.Append("  \"template\": ").Append(JsonText.Str(j.Template)).Append(",\n");
            sb.Append("  \"templateFile\": ").Append(JsonText.Str(Path.GetFileName(j.TemplatePath))).Append(",\n");
            sb.Append("  \"templateSha256\": ").Append(JsonText.Str(j.TemplateSha)).Append(",\n");
            sb.Append("  \"engine\": ").Append(JsonText.Str(engine.Name)).Append(",\n");
            sb.Append("  \"engineVersion\": ").Append(JsonText.Str(engine.Version)).Append(",\n");
            sb.Append("  \"rev\": ").Append(JsonText.Str(Rev)).Append(",\n");
            sb.Append("  \"package\": ").Append(JsonText.Str(Package)).Append(",\n");
            sb.Append("  \"inputHash\": ").Append(JsonText.Str(j.InputHash)).Append(",\n");
            sb.Append("  \"cases\": [").Append(string.Join(", ", u.Rows.Select(r => "{ \"row\": " + r.Row.ToString(CultureInfo.InvariantCulture) + ", \"lc\": " + JsonText.Str(r.LC) + ", \"connection\": " + JsonText.Str(r.Connection) + " }").ToArray())).Append("],\n");
            sb.Append("  \"governs\": [").Append(string.Join(", ", governs.Select(c => "{ \"check\": " + JsonText.Str(c.Check) + ", \"dcr\": " + (double.IsNaN(c.Max) ? "null" : Csv.Num(c.Max)) + ", \"status\": " + JsonText.Str(c.Status) + ", \"lc\": " + JsonText.Str(c.LC) + ", \"row\": " + c.Row.ToString(CultureInfo.InvariantCulture) + " }").ToArray())).Append("],\n");
            sb.Append("  \"casesInJob\": ").Append(cases.Count.ToString(CultureInfo.InvariantCulture)).Append(",\n");
            sb.Append("  \"written\": ").Append(JsonText.Str(DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture))).Append("\n");
            sb.Append("}\n");
            return sb.ToString();
        }

        // a path as the state and the results hold it: from the work folder (..\FilledInCalcs\<file> for a
        // filled-in copy, which sits beside it)
        string Relative(string full)
        {
            string f = Path.GetFullPath(full), w = WorkFull + Path.DirectorySeparatorChar;
            if (f.StartsWith(w, StringComparison.OrdinalIgnoreCase)) return f.Substring(w.Length);
            string parent = Path.GetDirectoryName(WorkFull);
            if (!string.IsNullOrEmpty(parent))
            {
                string p = parent.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar) + Path.DirectorySeparatorChar;
                if (f.StartsWith(p, StringComparison.OrdinalIgnoreCase)) return ".." + Path.DirectorySeparatorChar + f.Substring(p.Length);
            }
            return full;
        }

        public static string SafeName(string s)
        {
            string t = Regex.Replace(s ?? "", @"[\\/:*?""<>|\x00-\x1f]+", "_").Trim().TrimEnd('.');
            return t.Length == 0 ? "_" : t;
        }

        static void TryDelete(string f) { try { if (File.Exists(f)) File.Delete(f); } catch (IOException) { } catch (UnauthorizedAccessException) { } }
        static void TryDeleteDir(string d) { try { if (Directory.Exists(d)) Directory.Delete(d, true); } catch (IOException) { } catch (UnauthorizedAccessException) { } }
    }

    public static class JsonText
    {
        public static string Str(string s)
        {
            var sb = new StringBuilder("\"");
            foreach (char c in s ?? "")
            {
                switch (c)
                {
                    case '"': sb.Append("\\\""); break;
                    case '\\': sb.Append("\\\\"); break;
                    case '\n': sb.Append("\\n"); break;
                    case '\r': sb.Append("\\r"); break;
                    case '\t': sb.Append("\\t"); break;
                    default:
                        if (c < 0x20 || c > 0x7e) sb.Append("\\u").Append(((int)c).ToString("x4", CultureInfo.InvariantCulture));
                        else sb.Append(c);
                        break;
                }
            }
            return sb.Append('"').ToString();
        }
    }
}

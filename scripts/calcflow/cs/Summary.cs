// Summary.cs -- a project's design results in one workbook, written without Excel:
//   reports\Design_Summary_<date>.xlsx   (Connection_Summary_<date>.xlsx until 2026-12-03, when it held the
//                                         connections only)
//     Overview     the counts of everything below, each line a link to its tab: connections by status and the
//                  largest DCR; members by STAAD's status and the largest ratio; the plate models and their largest
//                  von Mises stress
//     Connections  one row per member end with a Type (and every Excluded one): its calc, status, largest DCR, the
//                  check and case that govern, one column per check, its records. A group's connections each show the
//                  DCRs of their own demand rows.
//     Joints       the worst connection at each joint, and how many are OK / over the limit / invalid / not run
//     Calcs        one row per calc step: its last run (engine, rev, cases, invalid, failed), its largest DCR
//     Members      one row per member of the model: STAAD's code check that governs it (MemberChecks.cs); a member's
//                  status is STAAD's own, as printed
//     Member checks  one row per member per CHECK CODE command (the rows of Model_Data.xlsx's Code Check tab)
//     Models, Model stresses   the STAAD models written from calcs, and their largest plate results (Models.cs)
//     Problems     the plan's problems and every invalid or failed step
// Status ladder (the first that applies): Excluded -> Gaps / Blocked (the plan) -> Failed -> Not run (never, inputs
// changed since, or last run on another revision) -> Invalid -> Over limit (a DCR above the register's DcrLimit, or a
// status output that is not OK-like) -> OK.
// C# 5 (Windows PowerShell 5.1 Add-Type, warnings are errors).

using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;

namespace CalcFlow
{
    public sealed class StepStatus
    {
        public string Calc = "", Template = "", Status = "", Why = "";
        public int Step;
        public CalcState State;
        public List<Dictionary<string, string>> Checks = new List<Dictionary<string, string>>();
        // the rows of its last run, each with the filled-in copy kept that holds it ("" when that copy was not kept)
        public List<Dictionary<string, string>> Rows = new List<Dictionary<string, string>>();
    }

    // a filled-in copy that is kept, and the rows of the run it holds
    public sealed class CopyRow
    {
        public string Record = "", Calc = "", Template = "";      // Record: from the work folder
        public int Step, Rows;
        public readonly List<string> Connections = new List<string>(), Cases = new List<string>();
    }

    public sealed class ConnectionStatus
    {
        public RegConnection Conn;
        public string Calc = "", Status = "", Why = "", GoverningCheck = "", GoverningMode = "", GoverningCase = "", Records = "", Engine = "", Rev = "", LastRun = "";
        public int GoverningStep;
        public double Max = double.NaN;
        public readonly Dictionary<string, string> CheckValues = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
    }

    public sealed class SummaryResult
    {
        public double Limit = 1.0;
        public string Rev = "";
        public readonly List<string> CheckNames = new List<string>();
        public readonly List<ConnectionStatus> Connections = new List<ConnectionStatus>();
        public readonly List<StepStatus> Steps = new List<StepStatus>();
        public readonly List<CopyRow> Copies = new List<CopyRow>();
        public string WorkDir = "";
        // the forces written into the calcs, a row a beam end and load case, as the plan has them (the template's
        // units, the beam end's own axes, its sign map applied); and what the reader of the results had to say
        public readonly List<Dictionary<string, string>> Forces = new List<Dictionary<string, string>>();
        public readonly List<string[]> ReaderNotes = new List<string[]>();      // severity, code, message
        public readonly List<string[]> Problems = new List<string[]>();     // severity, calc, code, message
        // the calcs a STAAD model is written from (a template that makes a model), with the state of each model's files
        public readonly List<ModelRow> Models = new List<ModelRow>();
        public string ModelsDir = "";
        // STAAD's member code checks of the plan's model (none: its results hold no code check)
        public MemberCheckSet Members = new MemberCheckSet();

        public int Count(string status) { return Connections.Count(c => c.Status == status); }
    }

    public static class Summary
    {
        // the Models tab's two columns of a model's largest von Mises stress: what the model prints is what is listed
        public const string VonCentre = "Von Mises max, centre (ksi)", VonCorner = "Von Mises max, corner (ksi)";

        public static readonly string[] Ladder = { "Excluded", "Gaps", "Blocked", "Failed", "Not run", "Invalid", "Over limit", "OK" };
        // how much a joint's worst connection worries: lower first
        static readonly string[] Worry = { "Over limit", "Invalid", "Failed", "Gaps", "Blocked", "Not run", "OK", "Excluded" };

        public static SummaryResult Build(PlanSet plan, Library lib, Register reg, string workDir, string rev)
        {
            var res = new SummaryResult();
            res.Rev = rev; res.WorkDir = workDir;
            double lim = Csv.ParseNum(reg.Setting("DcrLimit", "1.0"));
            res.Limit = double.IsNaN(lim) ? 1.0 : lim;
            string data = Path.Combine(workDir, "data");
            CalcStateStore st = CalcStateStore.Load(Path.Combine(data, "calc-state.csv"));
            string results = Path.Combine(data, "results");

            // steps
            var calcOf = new Dictionary<string, Dictionary<string, string>>(StringComparer.OrdinalIgnoreCase);
            var stepsOf = new Dictionary<string, List<StepStatus>>(StringComparer.OrdinalIgnoreCase);
            foreach (var c in plan.Calcs)
            {
                string calc = PlanSet.V(c, "Calc"), status = PlanSet.V(c, "Status");
                foreach (string conn in PlanSet.V(c, "Connections").Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries)) calcOf[conn] = c;
                var list = new List<StepStatus>();
                stepsOf[calc] = list;
                List<LibStep> libSteps = PlanSet.Steps(lib, PlanSet.V(c, "Type"));
                if (libSteps.Count == 0)
                {
                    // a type the library does not have: one row that says so
                    var gap = new StepStatus();
                    gap.Calc = calc; gap.Status = status == "Blocked" ? "Blocked" : "Gaps";
                    var p = plan.Problems.FirstOrDefault(x => PlanSet.V(x, "Calc") == calc && PlanSet.V(x, "Severity") == "Error");
                    gap.Why = p != null ? PlanSet.V(p, "Message") : "its type has no steps in the calc library";
                    list.Add(gap);
                    res.Steps.Add(gap);
                }
                foreach (LibStep s in libSteps)
                {
                    var ss = new StepStatus();
                    ss.Calc = calc; ss.Step = s.Step; ss.Template = s.Template;
                    ss.State = st.Get(calc, s.Step);
                    string checks = Path.Combine(results, CalcRunner.SafeName(calc) + "__s" + s.Step.ToString(CultureInfo.InvariantCulture) + ".checks.csv");
                    if (status == "Gaps" || status == "Blocked")
                    {
                        ss.Status = status;
                        // why, in the workbook's words: the plan's error of this calc, or of its template (2026-12-09;
                        // it read "the plan has a blocked template")
                        var why = plan.Problems.FirstOrDefault(x => PlanSet.V(x, "Severity") == "Error" && (PlanSet.V(x, "Calc") == calc || PlanSet.V(x, "Calc") == s.Template));
                        ss.Why = why != null ? Said.PlanParts(PlanSet.V(why, "Calc"), PlanSet.V(why, "Code"), PlanSet.V(why, "Message"))[1] : "the plan has " + (status == "Gaps" ? "gaps" : "a blocked template");
                    }
                    else if (ss.State == null) { ss.Status = "Not run"; ss.Why = "never run"; }
                    else if (ss.State.Result == "FAILED") { ss.Status = "Failed"; ss.Why = ss.State.Message; }
                    else if (!string.Equals(ss.State.InputHash, plan.InputHash(lib, calc, s.Step, s.Template), StringComparison.OrdinalIgnoreCase)) { ss.Status = "Not run"; ss.Why = "its inputs changed since it ran (" + ss.State.LastRun + ")"; }
                    else if (!string.Equals(ss.State.Rev, rev, StringComparison.OrdinalIgnoreCase)) { ss.Status = "Not run"; ss.Why = "last run on " + ss.State.Rev; }
                    else
                    {
                        ss.Checks = Csv.ReadTable(checks);
                        string rowsFile = checks.Substring(0, checks.Length - ".checks.csv".Length) + ".csv";
                        if (File.Exists(rowsFile)) ss.Rows = Csv.ReadTable(rowsFile);
                        if (ss.State.Result == "INVALID") { ss.Status = "Invalid"; ss.Why = ss.State.Message; }
                        else ss.Status = "OK";
                        // the copies kept of it: as the state names them, each with the rows it holds
                        foreach (string rec in ss.State.Records.Split(new[] { '|' }, StringSplitOptions.RemoveEmptyEntries))
                        {
                            var cp = new CopyRow();
                            cp.Record = rec; cp.Calc = calc; cp.Step = s.Step; cp.Template = s.Template;
                            foreach (var row in ss.Rows.Where(x => SameFile(PlanSet.V(x, CalcRunner.RecordColumn), rec)))
                            {
                                cp.Rows++;
                                string rc = PlanSet.V(row, "Connection"), lc = PlanSet.V(row, "LC");
                                if (rc.Length > 0 && !cp.Connections.Contains(rc, StringComparer.OrdinalIgnoreCase)) cp.Connections.Add(rc);
                                if (lc.Length > 0 && !cp.Cases.Contains(lc, StringComparer.OrdinalIgnoreCase)) cp.Cases.Add(lc);
                            }
                            res.Copies.Add(cp);
                        }
                    }
                    list.Add(ss);
                    res.Steps.Add(ss);
                    foreach (var k in ss.Checks)
                    {
                        string n = PlanSet.V(k, "Check");
                        if (n.Length > 0 && !res.CheckNames.Contains(n, StringComparer.OrdinalIgnoreCase)) res.CheckNames.Add(n);
                    }
                }
            }

            // connections
            foreach (RegConnection rc in reg.Connections)
            {
                bool excluded = string.Equals(rc.Disposition, "Excluded", StringComparison.OrdinalIgnoreCase);
                if (rc.Type.Length == 0 && !excluded) continue;
                var cs = new ConnectionStatus();
                cs.Conn = rc;
                res.Connections.Add(cs);
                if (excluded) { cs.Status = "Excluded"; cs.Why = rc.Comment; continue; }
                Dictionary<string, string> calc;
                if (!calcOf.TryGetValue(rc.Connection, out calc))
                {
                    cs.Status = "Gaps";
                    var p = plan.Problems.FirstOrDefault(x => PlanSet.V(x, "Calc") == rc.Connection);
                    cs.Why = p != null ? PlanSet.V(p, "Message") : "not in the plan (plan again)";
                    continue;
                }
                cs.Calc = PlanSet.V(calc, "Calc");
                bool group = PlanSet.V(calc, "Connections").Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries).Length > 1;
                List<StepStatus> steps = stepsOf[cs.Calc];
                var statuses = new List<string>();
                var why = new List<string>();
                var records = new List<string>();
                foreach (StepStatus ss in steps)
                {
                    string s = ss.Status;
                    if (s == "OK" || s == "Invalid")
                    {
                        foreach (var k in ss.Checks)
                        {
                            string kc = PlanSet.V(k, "Connection");
                            if (group ? !string.Equals(kc, rc.Connection, StringComparison.OrdinalIgnoreCase) : kc.Length > 0) continue;
                            string name = PlanSet.V(k, "Check");
                            double d = Csv.ParseNum(PlanSet.V(k, "Max DCR"));
                            bool ng = PlanSet.V(k, "Status") == "NG";
                            if (!double.IsNaN(d) && (double.IsNaN(cs.Max) || d > cs.Max))
                            {
                                cs.Max = d; cs.GoverningCheck = name; cs.GoverningMode = PlanSet.V(k, "Mode"); cs.GoverningCase = PlanSet.V(k, "LC"); cs.GoverningStep = ss.Step;
                            }
                            string prev;
                            double pd = cs.CheckValues.TryGetValue(name, out prev) ? Csv.ParseNum(prev) : double.NaN;
                            if (ng) cs.CheckValues[name] = double.IsNaN(d) ? "NG" : Csv.Num(d);
                            else if (!double.IsNaN(d) && (double.IsNaN(pd) || d > pd) && prev != "NG") cs.CheckValues[name] = Csv.Num(d);
                            if (s == "OK" && ((!double.IsNaN(d) && d > res.Limit) || ng)) { s = "Over limit"; }
                        }
                        // its records. In a calc of several connections (a group, a batch): the copy that holds the
                        // governing row of each of its own checks, then every copy kept that holds a row of it. Not the
                        // calc's as a whole: a copy that holds none of its rows is no record of it. Else the calc's.
                        foreach (var k in ss.Checks.Where(x => group ? string.Equals(PlanSet.V(x, "Connection"), rc.Connection, StringComparison.OrdinalIgnoreCase) : PlanSet.V(x, "Connection").Length == 0))
                        {
                            string rec = PlanSet.V(k, "Record");
                            if (rec.Length > 0 && !records.Any(x => SameFile(x, rec))) records.Add(rec);
                        }
                        foreach (var row in ss.Rows.Where(x => !group || string.Equals(PlanSet.V(x, "Connection"), rc.Connection, StringComparison.OrdinalIgnoreCase)))
                        {
                            string rec = PlanSet.V(row, CalcRunner.RecordColumn);
                            if (rec.Length > 0 && !records.Any(x => SameFile(x, rec))) records.Add(rec);
                        }
                        // (none of its own: connections designed as one, on their envelope, have the calc's record,
                        // the evaluation that governs them together; so have results written before a row named its copy)
                        if (group && records.Count == 0)
                            foreach (var k in ss.Checks.Where(x => PlanSet.V(x, "Connection").Length == 0))
                            {
                                string rec = PlanSet.V(k, "Record");
                                if (rec.Length > 0 && !records.Any(x => SameFile(x, rec))) records.Add(rec);
                            }
                        if (ss.State != null) { cs.Engine = ss.State.Engine + (ss.State.EngineVersion.Length > 0 ? " " + ss.State.EngineVersion : ""); cs.Rev = ss.State.Rev; cs.LastRun = ss.State.LastRun; }
                    }
                    statuses.Add(s);
                    if (ss.Why.Length > 0) why.Add(ss.Step > 0 ? "step " + ss.Step + ": " + ss.Why : ss.Why);
                    else if (s == "Over limit") why.Add("step " + ss.Step + ": " + (cs.GoverningCheck.Length > 0 ? cs.GoverningCheck : "a check") + " above " + Csv.Num(res.Limit));
                }
                cs.Status = statuses.Count == 0 ? "Gaps" : Ladder.First(l => statuses.Contains(l) || l == "OK");
                cs.Why = string.Join("; ", why.ToArray());
                cs.Records = string.Join(" | ", records.ToArray());
            }

            // problems
            foreach (var p in plan.Problems) res.Problems.Add(new[] { PlanSet.V(p, "Severity"), PlanSet.V(p, "Calc"), PlanSet.V(p, "Code"), PlanSet.V(p, "Message") });
            foreach (StepStatus ss in res.Steps.Where(x => x.Status == "Failed" || x.Status == "Invalid"))
                res.Problems.Add(new[] { "Error", ss.Calc, ss.Status == "Failed" ? "RUN_FAILED" : "INVALID", "step " + ss.Step + " (" + ss.Template + "): " + ss.Why });
            // the models: where each goes and how its files stand (the folder is made for the engineer to save into)
            res.ModelsDir = Models.Dir(workDir);
            res.Models.AddRange(Models.Build(plan, lib, workDir, rev, true));
            // the members: STAAD's code checks of the model the plan was made from
            res.Members = MemberChecks.Load(plan.Source("package"));
            // the forces each calc was given, and the notes of the reader of the results (the package's manifest)
            res.Forces.AddRange(plan.Demands);
            try { res.ReaderNotes.AddRange(ModelData.ProblemsIn(plan.Source("package"))); } catch (Exception) { }
            return res;
        }

        public const string FileStem = "Design_Summary_";
        // the latest summary, beside the engineer's workbook (2026-12-09): one name, written over by every run
        public const string LatestName = "Design_Summary.xlsx";

        // The latest summary written beside the workbook, with its links from there. Returns its path; "" when the
        // folder is no project of the engineer's workbook (a work folder used on its own), or when the file is open
        // in Excel and cannot be written over (the dated one in reports holds the same).
        public static string WriteLatest(SummaryResult r, string planFolder)
        {
            if (string.IsNullOrEmpty(r.WorkDir)) return "";
            string project = Path.GetDirectoryName(Path.GetFullPath(r.WorkDir).TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar));
            if (string.IsNullOrEmpty(project) || !File.Exists(Path.Combine(project, EngineerWorkbook.FileName))) return "";
            string path = Path.Combine(project, LatestName);
            if (SharedFile.IsLocked(path)) return "";
            XlsxWriter.Write(path, Sheets(r, planFolder, project), null);
            return path;
        }

        // reports\Design_Summary_<date>.xlsx (a second one the same day while the first is open: _2, _3 ...)
        public static string Write(SummaryResult r, string reportsDir, string planFolder)
        {
            Directory.CreateDirectory(reportsDir);
            string stem = FileStem + DateTime.Now.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
            string path = Path.Combine(reportsDir, stem + ".xlsx");
            for (int i = 2; SharedFile.IsLocked(path); i++) path = Path.Combine(reportsDir, stem + "_" + i.ToString(CultureInfo.InvariantCulture) + ".xlsx");
            XlsxWriter.Write(path, Sheets(r, planFolder, reportsDir), null);
            return path;
        }

        public const string CopiesTab = "Filled-in copies", ForcesTab = "Forces used";

        // the end of a beam as the workbook names it: STAAD's start is I, its end J
        public static string EndLetter(string end) { return string.Equals(end, "B", StringComparison.OrdinalIgnoreCase) ? "J" : string.Equals(end, "A", StringComparison.OrdinalIgnoreCase) ? "I" : end ?? ""; }

        // a beam end in words: "beam 2, end J"
        public static string EndWords(RegConnection c) { return "beam " + Int(c.Member) + ", end " + EndLetter(c.End); }

        // two records are one file (the paths are written with the slashes of the machine that ran the calc)
        static bool SameFile(string a, string b)
        {
            return string.Equals((a ?? "").Replace('\\', '/'), (b ?? "").Replace('\\', '/'), StringComparison.OrdinalIgnoreCase);
        }

        static string FileOf(string record) { string f = (record ?? "").Replace('\\', '/'); return f.Substring(f.LastIndexOf('/') + 1); }

        // The way from the summary's folder to a record (which is named from the work folder), as Excel follows it
        // from a workbook: ..\..\FilledInCalcs\<file>. "" when it cannot be said (no folder given, another drive).
        public static string LinkTo(string workDir, string reportsDir, string record)
        {
            if (string.IsNullOrEmpty(reportsDir) || string.IsNullOrEmpty(workDir) || string.IsNullOrEmpty(record)) return "";
            char sep = Path.DirectorySeparatorChar;
            string to = Path.GetFullPath(Path.Combine(workDir, record.Replace('\\', sep).Replace('/', sep))), from = Path.GetFullPath(reportsDir);
            string[] a = from.Split(new[] { sep }, StringSplitOptions.RemoveEmptyEntries), b = to.Split(new[] { sep }, StringSplitOptions.RemoveEmptyEntries);
            int same = 0;
            while (same < a.Length && same < b.Length - 1 && string.Equals(a[same], b[same], StringComparison.OrdinalIgnoreCase)) same++;
            if (same == 0 && Path.GetPathRoot(from) != Path.GetPathRoot(to)) return "";
            var parts = new List<string>();
            for (int i = same; i < a.Length; i++) parts.Add("..");
            for (int i = same; i < b.Length; i++) parts.Add(b[i]);
            return string.Join("\\", parts.ToArray());
        }

        // a cell that opens a file when clicked, with the text it shows; plain text where the way is not known or
        // does not fit a formula's text (255 characters)
        static object LinkCell(object was, string target, string text)
        {
            XCell x = was as XCell;
            if (target.Length == 0 || target.Length > 250 || text.Length > 250 || target.IndexOf('"') >= 0 || text.IndexOf('"') >= 0)
                return x != null ? (object)new XCell(text, x.Style) : text;
            XStyle ls = x != null && x.Style != null ? x.Style.Copy() : new XStyle();
            ls.Underline = true; ls.Color = "FF0563C1";
            return new XCell(new XFormula("HYPERLINK(\"" + target + "\",\"" + text + "\")", text), ls);
        }

        // what a Records cell shows: the first copy's name (it is the link), and how many more there are
        static string RecordsText(string[] recs)
        {
            if (recs.Length == 0) return "";
            return FileOf(recs[0]) + (recs.Length > 1 ? "  (+" + Int(recs.Length - 1) + " more: tab " + CopiesTab + ")" : "");
        }

        static readonly HashSet<string> KeyCols = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { "Connection", "Beam", "Node", "Joint", "Member", "End", "Calc", "Step" };
        static readonly HashSet<string> RefCols = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { "Type", "Group", "Disposition", "Template", "Records", "Record", "Engine", "Rev", "Last Run", "Comment", "Severity", "Code", "Message" };

        static ColumnKind Kind(string c)
        {
            if (KeyCols.Contains(c)) return ColumnKind.Key;
            if (RefCols.Contains(c)) return ColumnKind.Reference;
            return ColumnKind.Tool;
        }

        public static List<XOutSheet> Sheets(SummaryResult r, string planFolder) { return Sheets(r, planFolder, ""); }

        // reportsDir: the folder the summary is written in, for the links to the filled-in copies ("" none: their names)
        public static List<XOutSheet> Sheets(SummaryResult r, string planFolder, string reportsDir)
        {
            var sheets = new List<XOutSheet>();
            string lim = Csv.Num(r.Limit);

            // Connections
            // (2026-12-09, from the test users: the workbook's words. Connection is the engineer's own name for it, a
            // beam and its end are said as on 2 Beam ends; what the tool keeps for itself comes last, folded shut)
            var cols = new List<string> { "Connection", "Beam", "End", "Node", "Status", "Max DCR", "Governing Check", "Governing Mode", "Governing Case" };
            string[] tools = { "Beam end", "Calc", "Group", "Disposition", "Step", "Engine", "Rev", "Last Run" };
            // A column per check, under the check's name. A check named as a column the summary has itself (Status,
            // Why ...) or as another check but for its case is a column of its own all the same: Excel takes no two
            // headings of a table for one name.
            var own = new HashSet<string>(cols.Concat(new[] { "Why", "Records" }).Concat(tools), Xlsx.Headings);
            var colOf = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            foreach (string n in r.CheckNames)
            {
                string c = Xlsx.TableHeading(n);
                if (!own.Add(c)) { string plain = c; for (int k = 1; !own.Add(c = Xlsx.TableHeading(plain, k == 1 ? " (check)" : " (check " + Int(k) + ")")); k++) { } }
                colOf[n] = c;
            }
            cols.AddRange(r.CheckNames.Select(n => colOf[n]));
            cols.AddRange(new[] { "Why", "Records" });
            cols.AddRange(tools);
            var recordsOf = new List<string[]>();     // each row's records
            var rows = new List<Dictionary<string, string>>();
            foreach (ConnectionStatus c in r.Connections.OrderBy(x => x.Conn.Node).ThenBy(x => x.Conn.Member).ThenBy(x => x.Conn.End, StringComparer.Ordinal))
            {
                var d = Row();
                d["Connection"] = c.Conn.Type; d["Beam"] = Int(c.Conn.Member); d["End"] = EndLetter(c.Conn.End); d["Node"] = Int(c.Conn.Node);
                d["Beam end"] = c.Conn.Connection; d["Calc"] = c.Calc; d["Group"] = c.Conn.Group; d["Disposition"] = c.Conn.Disposition; d["Status"] = c.Status;
                d["Max DCR"] = double.IsNaN(c.Max) ? "" : Csv.Num(c.Max); d["Governing Check"] = c.GoverningCheck; d["Governing Mode"] = c.GoverningMode; d["Governing Case"] = c.GoverningCase;
                d["Step"] = c.GoverningStep > 0 ? Int(c.GoverningStep) : "";
                foreach (string n in r.CheckNames) { string v; d[colOf[n]] = c.CheckValues.TryGetValue(n, out v) ? v : ""; }
                // the copy that holds its governing row, by name, and how many more hold a row of it
                string[] recs = c.Records.Split(new[] { " | " }, StringSplitOptions.RemoveEmptyEntries);
                recordsOf.Add(recs);
                d["Why"] = c.Why; d["Records"] = RecordsText(recs); d["Engine"] = c.Engine; d["Rev"] = c.Rev; d["Last Run"] = c.LastRun;
                rows.Add(d);
            }
            // (a row is a connection at a beam end: an end with two connections has two rows, and counts twice)
            string note = string.Format(CultureInfo.InvariantCulture, "{0} connections at beam ends: {1} OK, {2} over the limit ({3}), {4} invalid, {5} failed, {6} not run, {7} with gaps or blocked, {8} excluded. Model {9}; plan {10}",
                r.Connections.Count, r.Count("OK"), r.Count("Over limit"), lim, r.Count("Invalid"), r.Count("Failed"), r.Count("Not run"), r.Count("Gaps") + r.Count("Blocked"), r.Count("Excluded"), r.Rev, planFolder);
            XOutSheet s = WorkbookTables.Sheet("Connections", "tblSummaryConnections", cols.ToArray(), rows, note, Kind);
            WorkbookTables.Numbers(s, cols.IndexOf("Beam"), "0");
            WorkbookTables.Numbers(s, cols.IndexOf("Node"), "0");
            WorkbookTables.Numbers(s, cols.IndexOf("Step"), "0");
            s.GroupCols(cols.IndexOf(tools[0]), cols.IndexOf(tools[tools.Length - 1]), true);
            foreach (string n in new[] { "Max DCR" }.Concat(r.CheckNames.Select(x => colOf[x]))) { int k = cols.IndexOf(n); WorkbookTables.Numbers(s, k, "0.000"); DcrColours(s, k, rows.Count, r.Limit); }
            Statuses(s, cols.IndexOf("Status"), rows.Count);
            s.Width(cols.IndexOf("Why"), 60);
            int recCol = cols.IndexOf("Records");
            for (int i = 0; i < rows.Count; i++)
                if (recordsOf[i].Length > 0) s.Rows[2 + i][recCol] = LinkCell(s.Rows[2 + i][recCol], LinkTo(r.WorkDir, reportsDir, recordsOf[i][0]), rows[i]["Records"]);
            s.Width(recCol, 44);
            sheets.Add(s);

            // Joints
            var jcols = new[] { "Node", "Connections", "Worst Status", "Max DCR", "Governing Connection", "At", "OK", "Over limit", "Invalid", "Failed", "Not run", "Gaps", "Excluded" };
            var jrows = new List<Dictionary<string, string>>();
            foreach (var g in r.Connections.GroupBy(c => c.Conn.Node).OrderBy(g => g.Key))
            {
                var d = Row();
                var worst = g.OrderBy(c => Array.IndexOf(Worry, c.Status)).ThenByDescending(c => double.IsNaN(c.Max) ? -1 : c.Max).First();
                var top = g.Where(c => !double.IsNaN(c.Max)).OrderByDescending(c => c.Max).FirstOrDefault();
                d["Node"] = Int(g.Key); d["Connections"] = Int(g.Count()); d["Worst Status"] = worst.Status;
                d["Max DCR"] = top == null ? "" : Csv.Num(top.Max); d["Governing Connection"] = top == null ? "" : top.Conn.Type; d["At"] = top == null ? "" : EndWords(top.Conn);
                d["OK"] = Int(g.Count(c => c.Status == "OK")); d["Over limit"] = Int(g.Count(c => c.Status == "Over limit")); d["Invalid"] = Int(g.Count(c => c.Status == "Invalid"));
                d["Failed"] = Int(g.Count(c => c.Status == "Failed")); d["Not run"] = Int(g.Count(c => c.Status == "Not run"));
                d["Gaps"] = Int(g.Count(c => c.Status == "Gaps" || c.Status == "Blocked")); d["Excluded"] = Int(g.Count(c => c.Status == "Excluded"));
                jrows.Add(d);
            }
            XOutSheet js = WorkbookTables.Sheet("Joints", "tblSummaryJoints", jcols, jrows, "the worst connection at each node of the model (over the limit, then invalid, failed, gaps, not run, OK)",
                c => c == "Node" ? ColumnKind.Key : c == "Governing Connection" || c == "At" ? ColumnKind.Reference : ColumnKind.Tool);
            foreach (string n in new[] { "Node", "Connections", "OK", "Over limit", "Invalid", "Failed", "Not run", "Gaps", "Excluded" }) WorkbookTables.Numbers(js, Array.IndexOf(jcols, n), "0");
            WorkbookTables.Numbers(js, Array.IndexOf(jcols, "Max DCR"), "0.000");
            DcrColours(js, Array.IndexOf(jcols, "Max DCR"), jrows.Count, r.Limit);
            Statuses(js, Array.IndexOf(jcols, "Worst Status"), jrows.Count);
            sheets.Add(js);

            // Forces used: what each calc was given, a row a beam end and load case (the plan's demand rows)
            if (r.Forces.Count > 0)
            {
                var byId = new Dictionary<string, RegConnection>(StringComparer.OrdinalIgnoreCase);
                foreach (ConnectionStatus c in r.Connections) byId[c.Conn.Connection] = c.Conn;
                var fixedKeys = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { "Calc", "Step", "Template", "Mode", "Row", "LC", "Connection", "Note" };
                var forceCols = new List<string>();
                foreach (var d0 in r.Forces) foreach (string k in d0.Keys) if (!fixedKeys.Contains(k) && k != "__row" && !forceCols.Contains(k, StringComparer.OrdinalIgnoreCase)) forceCols.Add(k);
                var fcols = new List<string> { "Connection", "Beam", "End", "Load case" };
                fcols.AddRange(forceCols);
                fcols.AddRange(new[] { "What the row is", "Template", "Calc", "Step" });
                var frows = new List<Dictionary<string, string>>();
                foreach (var d0 in r.Forces)
                {
                    var d = Row();
                    string id = PlanSet.V(d0, "Connection");
                    RegConnection rc;
                    if (id.Length > 0 && byId.TryGetValue(id, out rc)) { d["Connection"] = rc.Type; d["Beam"] = Int(rc.Member); d["End"] = EndLetter(rc.End); }
                    else d["Connection"] = id.Length > 0 ? id : PlanSet.V(d0, "Calc");       // (the largest of a group, of no one beam end)
                    d["Load case"] = PlanSet.V(d0, "LC");
                    foreach (string k in forceCols) d[k] = PlanSet.V(d0, k);
                    d["What the row is"] = PlanSet.V(d0, "Note"); d["Template"] = PlanSet.V(d0, "Template"); d["Calc"] = PlanSet.V(d0, "Calc"); d["Step"] = PlanSet.V(d0, "Step");
                    frows.Add(d);
                }
                XOutSheet fs = WorkbookTables.Sheet(ForcesTab, "tblSummaryForces", fcols.ToArray(), frows,
                    "The forces each calc was given, a row a beam end and load case, in the template's units: what the tool wrote into the filled-in copy. They are in the beam end's own axes (x along the beam, away from the node; y the beam's local y; z = x cross y) and through the template's sign map, so at end J STAAD's Fx, Fz, Mx and Mz have the other sign. " + ModelData.FileName + " has the forces as STAAD prints them.",
                    c => c == "Connection" || c == "Beam" || c == "End" || c == "Load case" ? ColumnKind.Key : c == "What the row is" || c == "Template" || c == "Calc" || c == "Step" ? ColumnKind.Reference : ColumnKind.Tool);
                WorkbookTables.Numbers(fs, fcols.IndexOf("Beam"), "0");
                WorkbookTables.Numbers(fs, fcols.IndexOf("Step"), "0");
                foreach (string k in forceCols) WorkbookTables.Numbers(fs, fcols.IndexOf(k), "0.###");
                fs.Width(fcols.IndexOf("What the row is"), 44);
                fs.GroupCols(fcols.IndexOf("Calc"), fcols.IndexOf("Step"), true);
                sheets.Add(fs);
            }

            // Calcs
            var ccols = new[] { "Calc", "Step", "Template", "Status", "Cases", "Invalid", "Failed", "Max DCR", "Governing Check", "Governing Mode", "Governing Case", "Why", "Record", "Engine", "Rev", "Last Run" };
            var crows = new List<Dictionary<string, string>>();
            foreach (StepStatus ss in r.Steps)
            {
                var d = Row();
                d["Calc"] = ss.Calc; d["Step"] = ss.Step > 0 ? Int(ss.Step) : ""; d["Template"] = ss.Template;
                var whole = ss.Checks.Where(k => PlanSet.V(k, "Connection").Length == 0).ToList();
                var top = whole.Where(k => !double.IsNaN(Csv.ParseNum(PlanSet.V(k, "Max DCR")))).OrderByDescending(k => Csv.ParseNum(PlanSet.V(k, "Max DCR"))).FirstOrDefault();
                bool over = whole.Any(k => Csv.ParseNum(PlanSet.V(k, "Max DCR")) > r.Limit || PlanSet.V(k, "Status") == "NG");
                d["Status"] = ss.Status == "OK" && over ? "Over limit" : ss.Status;
                if (ss.State != null)
                {
                    d["Cases"] = Int(ss.State.Cases); d["Invalid"] = Int(ss.State.Invalid); d["Failed"] = Int(ss.State.Failed);
                    d["Engine"] = ss.State.Engine + (ss.State.EngineVersion.Length > 0 ? " " + ss.State.EngineVersion : ""); d["Rev"] = ss.State.Rev; d["Last Run"] = ss.State.LastRun;
                    d["Record"] = RecordsText(ss.State.Records.Split(new[] { '|' }, StringSplitOptions.RemoveEmptyEntries));
                }
                if (top != null) { d["Max DCR"] = PlanSet.V(top, "Max DCR"); d["Governing Check"] = PlanSet.V(top, "Check"); d["Governing Mode"] = PlanSet.V(top, "Mode"); d["Governing Case"] = PlanSet.V(top, "LC"); }
                d["Why"] = ss.Why;
                crows.Add(d);
            }
            XOutSheet cs = WorkbookTables.Sheet("Calcs", "tblSummaryCalcs", ccols, crows, "one row per calc step: its last run", Kind);
            foreach (string n in new[] { "Step", "Cases", "Invalid", "Failed" }) WorkbookTables.Numbers(cs, Array.IndexOf(ccols, n), "0");
            WorkbookTables.Numbers(cs, Array.IndexOf(ccols, "Max DCR"), "0.000");
            DcrColours(cs, Array.IndexOf(ccols, "Max DCR"), crows.Count, r.Limit);
            Statuses(cs, Array.IndexOf(ccols, "Status"), crows.Count);
            cs.Width(Array.IndexOf(ccols, "Why"), 60);
            int crec = Array.IndexOf(ccols, "Record");
            for (int i = 0; i < crows.Count; i++)
            {
                string[] recs = r.Steps[i].State == null ? new string[0] : r.Steps[i].State.Records.Split(new[] { '|' }, StringSplitOptions.RemoveEmptyEntries);
                if (recs.Length > 0) cs.Rows[2 + i][crec] = LinkCell(cs.Rows[2 + i][crec], LinkTo(r.WorkDir, reportsDir, recs[0]), crows[i]["Record"]);
            }
            cs.Width(crec, 44);
            sheets.Add(cs);

            // Filled-in copies: every copy kept, and the rows of the run it holds
            if (r.Copies.Count > 0)
            {
                var copyCols = new[] { "Filled-in copy", "Template", "Beam ends", "Load cases", "Rows", "Calc", "Step" };
                var wordsOf = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                foreach (ConnectionStatus c in r.Connections) wordsOf[c.Conn.Connection] = EndWords(c.Conn);
                var copyRows = new List<Dictionary<string, string>>();
                foreach (CopyRow cp in r.Copies)
                {
                    var d = Row();
                    d["Filled-in copy"] = FileOf(cp.Record); d["Calc"] = cp.Calc; d["Step"] = cp.Step > 0 ? Int(cp.Step) : ""; d["Template"] = cp.Template;
                    d["Beam ends"] = string.Join("; ", cp.Connections.Select(x => wordsOf.ContainsKey(x) ? wordsOf[x] : x).ToArray()); d["Load cases"] = string.Join(", ", cp.Cases.ToArray());
                    d["Rows"] = cp.Rows > 0 ? Int(cp.Rows) : "";
                    copyRows.Add(d);
                }
                XOutSheet copySheet = WorkbookTables.Sheet(CopiesTab, "tblSummaryCopies", copyCols, copyRows,
                    "one row per filled-in copy of a template that is kept (folder " + CalcRunner.FilledFolder + "): click its name to open it. A calc whose rows did not fit one copy of its template has a copy a part, each with the beam ends and load cases it holds; any other calc keeps the copy of the case that governs each check.",
                    c => c == "Filled-in copy" ? ColumnKind.Key : ColumnKind.Reference);
                foreach (string n in new[] { "Step", "Rows" }) WorkbookTables.Numbers(copySheet, Array.IndexOf(copyCols, n), "0");
                for (int i = 0; i < copyRows.Count; i++) copySheet.Rows[2 + i][0] = LinkCell(copySheet.Rows[2 + i][0], LinkTo(r.WorkDir, reportsDir, r.Copies[i].Record), copyRows[i]["Filled-in copy"]);
                copySheet.Width(0, 48); copySheet.Width(Array.IndexOf(copyCols, "Beam ends"), 50); copySheet.Width(Array.IndexOf(copyCols, "Load cases"), 30);
                sheets.Add(copySheet);
            }

            // Members, Member checks: STAAD's code checks, where the model's results hold any
            if (r.Members.Any)
            {
                string[] mc = MemberChecks.MemberColumns;
                XOutSheet mem = WorkbookTables.Sheet(MembersTab, "tblSummaryMembers", mc, r.Members.Members,
                    "one row per member of the model, with STAAD's code check that governs it: the largest ratio over every CHECK CODE of the file. Status is STAAD's own, as printed (FAIL where any check of the member says so); nothing is judged here. '" + MemberChecks.NotChecked + "' = the file holds no code check result of the member. Check is the number of the governing CHECK CODE command, Checks how many checked the member, Failed how many of them say FAIL (tab " + MemberChecksTab + " has each).",
                    c => c == "Member" ? ColumnKind.Key : c == "Section" || c == "Code" || c == "Note" ? ColumnKind.Reference : ColumnKind.Tool);
                foreach (string n in new[] { "Member", "LC", "Check", "Checks", "Failed" }) WorkbookTables.Numbers(mem, Array.IndexOf(mc, n), "0");
                WorkbookTables.Numbers(mem, Array.IndexOf(mc, "Ratio"), "0.000");
                WorkbookTables.Numbers(mem, Array.IndexOf(mc, "Location"), "0.###");
                MemberStatuses(mem, Range(Array.IndexOf(mc, "Status"), r.Members.Members.Count));
                mem.Width(Array.IndexOf(mc, "Note"), 60);
                sheets.Add(mem);

                string[] kc = MemberChecks.CheckColumns;
                XOutSheet chk = WorkbookTables.Sheet(MemberChecksTab, "tblSummaryMemberChecks", kc, r.Members.Checks,
                    "one row per member per CHECK CODE command, as STAAD printed it (the rows of " + ModelData.FileName + "'s Code Check tab). Governs = Y marks a member's largest ratio over the checks in the file. Ratio, Critical, LC and Location are the governing ones of that check; FX to MZ are the forces of that case in STAAD's axes, in the units beside them.",
                    c => c == "Member" || c == "Check" ? ColumnKind.Key : ColumnKind.Reference);
                foreach (string n in new[] { "Member", "Check", "LC" }) WorkbookTables.Numbers(chk, Array.IndexOf(kc, n), "0");
                foreach (string n in new[] { "Ratio", "Location", "FX", "FY", "FZ", "MX", "MY", "MZ" }) WorkbookTables.Numbers(chk, Array.IndexOf(kc, n), "0.###");
                MemberStatuses(chk, Range(Array.IndexOf(kc, "Status"), r.Members.Checks.Count));
                sheets.Add(chk);
            }

            // Models: only where a template makes one
            if (r.Models.Count > 0)
            {
                var mcols = new[] { "Connection", "Calc", "Template", "Filled-in copy", "Model file", ".std", ".anl", "STAAD says", VonCentre, VonCorner, "Stress check", "Stress note", "Next step" };
                var mrows = r.Models.Select(m =>
                {
                    var d = Row();
                    d["Connection"] = m.Mark; d["Calc"] = m.Calc; d["Template"] = m.Template; d["Filled-in copy"] = m.Copy.Length > 0 ? Path.GetFileName(m.Copy) : "";
                    d["Model file"] = m.StdName; d[".std"] = m.StdState; d[".anl"] = m.AnlState; d["STAAD says"] = m.AnlSays; d["Next step"] = m.Next;
                    double vc = m.VonMisesAt(ModelStress.Centre), vj = m.VonMisesAt(ModelStress.Corner);
                    d[VonCentre] = double.IsNaN(vc) ? "" : Csv.Num(vc);
                    d[VonCorner] = double.IsNaN(vj) ? "" : Csv.Num(vj);
                    d["Stress check"] = m.StressCheck;
                    d["Stress note"] = string.Join("; ", m.StressNotes.ToArray());
                    return d;
                }).ToList();
                XOutSheet ms = WorkbookTables.Sheet("Models", "tblSummaryModels", mcols, mrows,
                    "one row per calc a STAAD model is written from (a template with 'Makes a model' = Y). The model is saved from the filled-in copy's macro under the name given, in " + r.ModelsDir + "; STAAD writes its results beside it. 'Next step' says what waits; blank = nothing. 'Von Mises max' is the largest on either face, as the model prints it: over the element centres (PRINT ELEMENT STRESSES), and over the corners where the model prints them too (PRINT ELEMENT JOINT STRESSES); blank = not printed (tab Model stresses has the rest). 'Stress check' holds what was read against the maxima STAAD itself prints under each stress table: a check of the reading, not of the plate. 'Stress note' says what differs, what was read short of everything, or that the results hold no plate or no stress.",
                    c => c == "Connection" || c == "Calc" ? ColumnKind.Key : c == "Template" || c == "Filled-in copy" || c == "Model file" ? ColumnKind.Reference : ColumnKind.Tool);
                foreach (string col in new[] { ".std", ".anl" })
                {
                    string range = Range(Array.IndexOf(mcols, col), mrows.Count);
                    Palette.Highlight(ms, range, Models.Current, Palette.Good);
                    Palette.Highlight(ms, range, Models.Missing, Palette.Caution);
                    Palette.Highlight(ms, range, Models.Old, Palette.Redo);
                }
                ms.Width(Array.IndexOf(mcols, "Filled-in copy"), 40); ms.Width(Array.IndexOf(mcols, "Model file"), 40); ms.Width(Array.IndexOf(mcols, "Next step"), 90); ms.Width(Array.IndexOf(mcols, "STAAD says"), 38); ms.Width(Array.IndexOf(mcols, "Stress note"), 50); ms.Width(Array.IndexOf(mcols, "Stress check"), 36);
                foreach (string col in new[] { VonCentre, VonCorner }) WorkbookTables.Numbers(ms, Array.IndexOf(mcols, col), "0.00");
                Palette.Highlight(ms, Range(Array.IndexOf(mcols, "Stress check"), mrows.Count), "differs: see Stress note", Palette.Bad);
                sheets.Add(ms);

                // Model stresses: the largest plate results of each model whose results were read (Models.cs): a row
                // per model and quantity, with where it is. No limit is set against them here.
                var scols = new[] { "Connection", "Calc", "Model file", "Point", "Quantity", "Largest", "Unit", "Element", "At", "Face", "Load case" };
                var srows = new List<Dictionary<string, string>>();
                foreach (ModelRow m in r.Models)
                    foreach (ModelStress x in m.Stress)
                    {
                        var d = Row();
                        d["Connection"] = m.Mark; d["Calc"] = m.Calc; d["Model file"] = m.StdName; d["Point"] = x.Point; d["Quantity"] = x.Quantity;
                        d["Largest"] = Csv.Num(x.Value); d["Unit"] = x.Unit; d["Element"] = Int(x.Element); d["At"] = x.At; d["Face"] = x.Face; d["Load case"] = Int(x.LoadCase);
                        srows.Add(d);
                    }
                if (srows.Count > 0)
                {
                    XOutSheet ss = WorkbookTables.Sheet("Model stresses", "tblSummaryModelStresses", scols, srows,
                        "the largest plate results of each STAAD model, read from its .anl as STAAD prints them (PRINT ELEMENT STRESSES at an element's centre, PRINT ELEMENT JOINT STRESSES at its corners), in each element's own axes: von Mises on the top and bottom faces; SMAX the largest, SMIN the smallest and TMAX the largest of both faces; MX, MY and MXY the largest in size, with its sign. Point says which points a row is the largest of: the element centres, or the corners. A model gives the rows of what it prints: centres, corners, or both. Nothing here is compared with a limit.",
                        c => c == "Connection" || c == "Calc" || c == "Point" || c == "Quantity" ? ColumnKind.Key : c == "Model file" ? ColumnKind.Reference : ColumnKind.Tool);
                    WorkbookTables.Numbers(ss, Array.IndexOf(scols, "Largest"), "0.000");
                    foreach (string n in new[] { "Element", "Load case" }) WorkbookTables.Numbers(ss, Array.IndexOf(scols, n), "0");
                    ss.Width(Array.IndexOf(scols, "Model file"), 40); ss.Width(Array.IndexOf(scols, "Quantity"), 20);
                    sheets.Add(ss);
                }
            }

            // Problems
            var pcols = new[] { "Severity", "Calc", "Code", "Message" };
            var prows = r.Problems.Select(p => { var d = Row(); d["Severity"] = p[0]; d["Calc"] = p[1]; d["Code"] = p[2]; d["Message"] = p[3]; return d; }).ToList();
            // (what the reader of the model's results noted: a member offset, a table converted, a print read twice.
            // It was said on the console when the results were read, and in no workbook an engineer signs)
            foreach (string[] p in r.ReaderNotes) { var d = Row(); d["Severity"] = p[0]; d["Calc"] = "(the model's results)"; d["Code"] = p[1]; d["Message"] = p[2]; prows.Add(d); }
            XOutSheet ps = WorkbookTables.Sheet("Problems", "tblSummaryProblems", pcols, prows, "the plan's problems, every failed or invalid calc step, and what the reader of the model's results noted", Kind);
            Palette.Severities(ps, "A3:A" + (2 + Math.Max(1, prows.Count)).ToString(CultureInfo.InvariantCulture));
            ps.Width(3, 100);
            sheets.Add(ps);
            sheets.Insert(0, Overview(r, new HashSet<string>(sheets.Select(x => x.Name), StringComparer.OrdinalIgnoreCase)));
            return sheets;
        }

        public const string OverviewTab = "Overview", MembersTab = "Members", MemberChecksTab = "Member checks";

        // Overview: the counts behind every other tab, a line each, its Part a link to the tab. A count that is bad
        // news (over the limit, failed, a FAIL of STAAD's, a reading that differs) is red when it is not zero.
        static XOutSheet Overview(SummaryResult r, HashSet<string> tabs)
        {
            string[] cols = { "Part", "What", "Value", "Where" };
            var rows = new List<Dictionary<string, string>>();
            var links = new List<string>();
            var looks = new List<string[]>();
            Action<string, string, string, string, string, string[]> add = (part, tab, what, count, where, look) =>
            {
                var d = Row();
                d["Part"] = part; d["What"] = what; d["Value"] = count; d["Where"] = where;
                rows.Add(d); links.Add(tabs.Contains(tab) ? tab : ""); looks.Add(look);
            };
            Func<int, string[], string[]> when = (n, look) => n > 0 ? look : null;

            // connections
            const string con = "Connections";
            add(con, con, "Connections at beam ends", Int(r.Connections.Count), "", null);
            add(con, con, "OK", Int(r.Count("OK")), "", when(r.Count("OK"), Palette.Good));
            add(con, con, "Over limit", Int(r.Count("Over limit")), "a DCR above " + Csv.Num(r.Limit), when(r.Count("Over limit"), Palette.Bad));
            add(con, con, "Invalid", Int(r.Count("Invalid")), "", when(r.Count("Invalid"), Palette.Bad));
            add(con, con, "Failed", Int(r.Count("Failed")), "", when(r.Count("Failed"), Palette.Bad));
            add(con, con, "Not run", Int(r.Count("Not run")), "", when(r.Count("Not run"), Palette.Caution));
            add(con, con, "Gaps / Blocked", Int(r.Count("Gaps") + r.Count("Blocked")), "", when(r.Count("Gaps") + r.Count("Blocked"), Palette.Caution));
            add(con, con, "Excluded", Int(r.Count("Excluded")), "", null);
            ConnectionStatus top = r.Connections.Where(c => !double.IsNaN(c.Max)).OrderByDescending(c => c.Max).FirstOrDefault();
            if (top != null)
                add(con, con, "Largest DCR", Csv.Num(top.Max), top.Conn.Type + " at " + EndWords(top.Conn) + (top.GoverningCheck.Length > 0 ? " (" + top.GoverningCheck + (top.GoverningCase.Length > 0 ? ", case " + top.GoverningCase : "") + ")" : ""), top.Max > r.Limit ? Palette.Bad : null);

            // members
            MemberCheckSet m = r.Members;
            if (!m.Any) add(MembersTab, "", "Members STAAD checked", "0", "the model's results hold no member code check (no CHECK CODE result was read)", null);
            else
            {
                add(MembersTab, MembersTab, "Members of the model", Int(m.Members.Count), "", null);
                add(MembersTab, MembersTab, MemberChecks.Passing, Int(m.Pass), "", when(m.Pass, Palette.Good));
                add(MembersTab, MembersTab, MemberChecks.Failing, Int(m.Fail), "STAAD's own status, as printed", when(m.Fail, Palette.Bad));
                add(MembersTab, MembersTab, MemberChecks.NotDesigned, Int(m.NotDesigned), "", when(m.NotDesigned, Palette.Caution));
                add(MembersTab, MembersTab, MemberChecks.NotChecked, Int(m.NotChecked), "the file holds no code check result of them", when(m.NotChecked, Palette.Caution));
                if (!double.IsNaN(m.MaxRatio))
                    add(MembersTab, MembersTab, "Largest ratio", Csv.Num(m.MaxRatio), "member " + m.MaxMember + (m.MaxCritical.Length > 0 ? " (" + m.MaxCritical + (m.MaxCase.Length > 0 ? ", case " + m.MaxCase : "") + ")" : ""), m.MaxStatus == MemberChecks.Failing ? Palette.Bad : null);
            }

            // plate models
            if (r.Models.Count > 0)
            {
                const string pl = "Plate models", mt = "Models";
                int waiting = r.Models.Count(x => x.Waiting);
                add(pl, mt, "Models written from calcs", Int(r.Models.Count), "", null);
                add(pl, mt, "Waiting", Int(waiting), waiting > 0 ? "the Models tab says what each waits for" : "", when(waiting, Palette.Caution));
                foreach (string point in new[] { ModelStress.Centre, ModelStress.Corner })
                {
                    ModelRow best = null; ModelStress at = null;
                    foreach (ModelRow x in r.Models)
                        foreach (ModelStress s in x.Stress)
                            if (string.Equals(s.Point, point, StringComparison.OrdinalIgnoreCase) && s.Quantity.StartsWith("Von Mises", StringComparison.OrdinalIgnoreCase) && (at == null || s.Value > at.Value)) { best = x; at = s; }
                    if (at == null) continue;
                    add(pl, "Model stresses", "Largest von Mises, " + point.ToLowerInvariant() + " (ksi)", Csv.Num(at.Value),
                        best.Mark + ": " + best.StdName + ", element " + Int(at.Element) + (at.Joint > 0 ? " at joint " + Int(at.Joint) : "") + ", " + at.Face + " face, case " + Int(at.LoadCase), null);
                }
                int agree = r.Models.Count(x => x.StressCheck.StartsWith("agrees", StringComparison.OrdinalIgnoreCase)), differ = r.Models.Count(x => x.StressCheck.StartsWith("differs", StringComparison.OrdinalIgnoreCase));
                if (r.Models.Any(x => x.StressCheck.Length > 0))
                {
                    add(pl, mt, "Readings that agree with STAAD's own maxima", Int(agree), "a check of the reading, not of the plate", when(agree, Palette.Good));
                    add(pl, mt, "Readings that differ from them", Int(differ), differ > 0 ? "the Models tab's Stress note names each" : "", when(differ, Palette.Bad));
                }
            }

            // problems
            int errors = r.Problems.Count(p => p[0] == "Error");
            add("Problems", "Problems", "Listed", Int(r.Problems.Count + r.ReaderNotes.Count), Int(errors) + " error(s), " + Int(r.Problems.Count + r.ReaderNotes.Count - errors) + " other(s)", when(errors, Palette.Bad));

            XOutSheet ov = WorkbookTables.Sheet(OverviewTab, "tblSummaryOverview", cols, rows,
                "Design summary of model " + r.Rev + ", written " + DateTime.Now.ToString("yyyy-MM-dd HH:mm", CultureInfo.InvariantCulture) + ". A connection's DCR above " + Csv.Num(r.Limit) + " is over the limit; a member's status is STAAD's own; no limit is set against a plate stress. Part is a link to the tab behind the line.",
                c => c == "Part" ? ColumnKind.Key : c == "Value" ? ColumnKind.Tool : ColumnKind.Reference);
            WorkbookTables.Numbers(ov, 2, "0.###");
            for (int i = 0; i < rows.Count; i++)
            {
                object[] row = ov.Rows[2 + i];
                if (links[i].Length > 0)
                {
                    XCell was = row[0] as XCell;
                    XStyle ls = was != null && was.Style != null ? was.Style.Copy() : new XStyle();
                    ls.Underline = true; ls.Color = "FF0563C1";
                    string part = rows[i]["Part"];
                    row[0] = new XCell(new XFormula("HYPERLINK(\"#'" + links[i].Replace("'", "''") + "'!A1\",\"" + part + "\")", part), ls);
                }
                // (the value in the middle of its column, clear of the words beside it)
                XCell value = row[2] as XCell;
                XStyle vs = value != null && value.Style != null ? value.Style.Copy() : new XStyle();
                vs.HAlign = "center";
                if (looks[i] != null) { vs.Fill = looks[i][0]; vs.Color = looks[i][1]; vs.Bold = true; }
                row[2] = new XCell(value != null ? value.Value : row[2], vs);
            }
            ov.Width(0, 16); ov.Width(1, 44); ov.Width(2, 12); ov.Width(3, 80);
            return ov;
        }

        // STAAD's status of a member, coloured as on Model_Data.xlsx
        static void MemberStatuses(XOutSheet s, string range)
        {
            Palette.Highlight(s, range, MemberChecks.Failing, Palette.Bad);
            Palette.Highlight(s, range, MemberChecks.Passing, Palette.Good);
            Palette.Highlight(s, range, MemberChecks.NotDesigned, Palette.Caution);
            Palette.Highlight(s, range, MemberChecks.NotChecked, Palette.Caution);
        }

        static Dictionary<string, string> Row() { return new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase); }
        static string Int(int n) { return n.ToString(CultureInfo.InvariantCulture); }

        static string Range(int col, int rows)
        {
            string c = Xlsx.ColName(col);
            return c + "3:" + c + (2 + Math.Max(1, rows)).ToString(CultureInfo.InvariantCulture);
        }

        static void Statuses(XOutSheet s, int col, int rows) { if (col >= 0) Palette.Statuses(s, Range(col, rows)); }
        static void DcrColours(XOutSheet s, int col, int rows, double limit) { if (col >= 0) Palette.OverLimit(s, Range(col, rows), limit); }
    }
}

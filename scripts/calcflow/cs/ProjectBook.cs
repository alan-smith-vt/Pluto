// ProjectBook.cs -- the engineer's tabs of CalcFlow.xlsx and what they mean to the engine.
//   Sheets   written once by "new": 2 Beam ends (one row per beam, a connection mark at each end), 1 Connections
//            (one row per mark: one template plus one row of values), Templates, a schedule tab per template (one row
//            per mark, one column per input of the template, every input on that one row), Template Cells (where each
//            column goes in the template), Outputs (what is read back), Setup Sign maps, 3 Load cases
//   Expand   the saved tabs -> the calc library's eight tables as text and a generated register, which the planner,
//            the run and the summary take as they are (Library.cs, Register.cs, Plan.cs). Problems are said in plain
//            words, by tab and column.
// A schedule tab, top to bottom: a note; Source (where each column's value comes from: typed on the row, a force of
// the member end, the load case, the beam, its section ...); Unit; the template's own value; the header; the rows.
// A mark is a library Type with one step; a typed column is an optional param: input (a blank cell keeps the
// template's value). C# 5 (Windows PowerShell 5.1 Add-Type, warnings are errors).

using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;

namespace CalcFlow
{
    public sealed class ExpandResult
    {
        public string LibraryFolder = "", RegisterPath = "";
        public int Marks, Connections, Templates;
        public readonly List<string[]> Problems = new List<string[]>();      // severity, where (tab), message
        public int ErrorCount { get { return Problems.Count(p => p[0] == "Error"); } }
        internal void Error(string where, string message) { Problems.Add(new[] { "Error", where, message }); }
        internal void Warn(string where, string message) { Problems.Add(new[] { "Warning", where, message }); }
    }

    // A template's table of load rows, as found: a header row of beam / node / case / force names over rows to fill.
    // a column of a load table as the template shows it: where it sits (0 = the table's first column), its heading,
    // and the field harvest takes it for
    // What kind of workbook ProjectBook.Sheets writes.
    public sealed class SheetsOptions
    {
        // What the saved workbook holds of its model is left behind (a master made from a project's workbook): the
        // beams of 2 Beam ends with the connection at each end, the values typed per beam end, and the load cases.
        // They are kept by beam and case number, and would land on another model's beams of the same numbers.
        // Everything that does not depend on a model is carried over as in a refresh.
        public bool WithoutModel;
        // The workbook is tied to a model (a project's, not a master): it shows the tabs of the templates in use
        // (InUse) and holds the others hidden, each with its tab of beam ends. What is on a hidden tab is kept,
        // checked and used like any other.
        public bool Project;
        // A project's workbook shows the tabs where a template is set up once (the three Setup tabs); false: it holds
        // them hidden, as a project made from a master does, where that is set up in the master (the Start tab's
        // "Set-up tabs"). A workbook with no model shows them whatever this says.
        public bool SetupShown = true;
        // The plate models are written by hand (the Start tab's "Write models" = Manual), so the Models tab shows
        // where each is saved; false: those columns are folded.
        public bool ManualModels = true;
    }

    public static class ProjectBook
    {
        static readonly CultureInfo Inv = CultureInfo.InvariantCulture;
        public const string ModelConfig = "2 Beam ends", ConnectionLib = "1 Connections", TemplatesTab = "Setup Templates", CellsTab = "Template Cells",
            OutputsTab = "Setup Results", SignMaps = "Setup Sign maps", LoadCases = "3 Load cases", SheetsTab = "Template Sheets", ModelsTab = "Models", ListsTab = "Lists", HelpTab = "Help";
        public const int SourceRow = 1, UnitRow = 2, ValueRow = 3, HeaderRow = 4, FirstMarkRow = 5;     // of a schedule tab, 0-based

        public const string Typed = SourceWords.Typed, Own = SourceWords.Own;
        // A note of a refresh that starts with this says something the engineer typed is not in the workbook it wrote:
        // the refresh lists those apart, and Run all stops on them (2026-12-09)
        public const string NotCarried = "NOT CARRIED: ";
        // the result that reads back what a calculated label says in a calc (the failure mode that governs for the
        // section typed): named by the label's cell, "Mode at Sheet!C5"
        public const string ModePrefix = "Mode at ";
        public static string ModeOutput(string sheet, string cell) { return ModePrefix + (sheet ?? "").Trim() + "!" + (cell ?? "").Trim(); }
        // a column of a table the tool writes (a template's load table), on the template's tab: its Kind on Template
        // Cells, and what its Source can be -> the field "Load table columns" calls it
        public const string LoadKind = "load column", PerEnd = SourceWords.PerEnd;
        // a row of Template Cells that is no column: a cell the engineer left out, kept with the label beside it so
        // that a refresh can tell when the template's rows have moved under it
        public const string LeftKind = "left out";
        // before an entry of Input cells or Left out cells: the template's layout changed under it and the tool could
        // not tell where its cell went. The entry is not used until the engineer has looked and taken the mark away.
        public const string ParkMark = "?";
        // (the choices themselves are with the reader, which names a table's columns by them: SourceWords)
        public static readonly string[][] TableSources = SourceWords.TableSources;
        // the connection's name written into a column of a template's table. Until 2026-12-09 the choice read
        // "Connection mark" (the word is "connection" throughout now); a workbook saved with it is read as before.
        public const string ConnectionName = SourceWords.ConnectionName, ConnectionNameWas = SourceWords.ConnectionNameWas;

        // a Source as it reads now (a choice whose wording changed)
        public static string SourceNow(string source) { return SourceWords.Now(source); }

        // a load table field as a Source choice (Beam -> Beam number, [Stiffened?] -> Typed per beam end, - -> the template's own)
        public static string TableSource(string field)
        {
            if (LoadTable.IsTyped(field)) return PerEnd;
            if (LoadTable.IsMarkTyped(field)) return Typed;
            string[] k = TableSources.FirstOrDefault(x => x[1].Length > 0 && Same(x[1], field));
            return k == null ? Own : k[0];
        }

        // the field a Source choice stands for in a table column headed heading (null: not a choice)
        public static string TableField(string source, string heading) { return SourceWords.TableField(source, heading); }
        public static int MinInputs = 5;     // inputs a sheet needs to get a schedule tab of its own
        // A library of up to this many calc sheets gets a tab for each when the workbook is made. A larger one gets a
        // template's tab when a mark on 1 Connections uses the template (a workbook of 130 tabs helps no one).
        public static int TabsUpFront = 20;
        const string Waiting = "A calc of its own, with no tab yet";
        // what a schedule column can be fed by -> the library binding it becomes
        public static readonly string[][] Sources =
        {
            new[] { Typed, "" }, new[] { Own, "" },
            new[] { "Fx", "load:Fx" }, new[] { "Fy", "load:Fy" }, new[] { "Fz", "load:Fz" },
            new[] { "Mx", "load:Mx" }, new[] { "My", "load:My" }, new[] { "Mz", "load:Mz" },
            new[] { "Load case", "case:id" }, new[] { "Load case title", "case:title" },
            new[] { "Beam number", "pkg:this.Member" }, new[] { "Node", "pkg:this.Node" }, new[] { "Beam section", "pkg:this.Section" },
            new[] { "Framed-into member", "pkg:support.Member" }, new[] { "Framed-into section", "pkg:support.Section" }
        };
        // (the columns a job rarely needs sit together, so that they fold behind one +: ModelFolded, TemplateWhere,
        // TemplateAdvanced, OutputFolded, ModelsFolded)
        static readonly string[] ModelCols = { "Beam ID", "Section", "Node I", "Node J", "Shape", "Frames into I", "Frames into J", "Connection I", "Connection J",
            "Connection I (2)", "Connection J (2)", "Connection I (3)", "Connection J (3)", "Comment" };
        // ---- the connections of a beam end (the engineer, 2026-12-09: up to three; it was one, and a weld check and an
        // anchorage check at one end could not both be chosen). The first is in "Connection I" / "Connection J" as
        // before; the second and the third are in columns of their own behind a + (ModelMore).
        public const int EndConnections = 3;
        public static string ConnCol(string e, int n) { return "Connection " + e + (n <= 1 ? "" : " (" + n.ToString(CultureInfo.InvariantCulture) + ")"); }
        static readonly string[] ModelMore = { "Connection I (2)", "Connection J (2)", "Connection I (3)", "Connection J (3)" };
        // the connections chosen at one end of a row of 2 Beam ends: each place (1 to 3) that holds a name, with it
        internal static List<KeyValuePair<int, string>> ConnsAt(Dictionary<string, string> b, string e)
        {
            var list = new List<KeyValuePair<int, string>>();
            for (int n = 1; n <= EndConnections; n++)
            {
                string m = V(b, ConnCol(e, n));
                if (m.Length > 0) list.Add(new KeyValuePair<int, string>(n, m));
            }
            return list;
        }
        static int ConnCount(Dictionary<string, string> b) { return ConnsAt(b, "I").Count + ConnsAt(b, "J").Count; }
        // The row of a template's tab of beam ends for one connection at a beam end, among the rows the tab has: the row
        // of this beam, end and connection; else a row of this beam end whose connection is none of the end's own now
        // (the connection was changed for another of the template: what was typed stays with the beam end, as when an
        // end had one row). atEnd: the connections of this template at the end; taken: rows given to another of them.
        internal static Dictionary<string, string> EndRow(List<Dictionary<string, string>> rows, string beam, string e, string mark, List<string> atEnd, HashSet<Dictionary<string, string>> taken)
        {
            var mine = rows.Where(r => V(r, "Beam").Trim() == beam.Trim() && (V(r, "End").Trim().ToUpperInvariant() == "J" ? "J" : "I") == e && !taken.Contains(r)).ToList();
            return mine.FirstOrDefault(r => Same(V(r, "Connection"), mark)) ?? mine.FirstOrDefault(r => !atEnd.Any(m => Same(V(r, "Connection"), m)));
        }
        // (Node I and Node J are shown since 2026-12-09: the test users looked for a beam's nodes to tell its ends apart)
        static readonly string[] ModelFolded = { "Shape", "Frames into I", "Frames into J" };
        // On 1 Connections a name typed under New name is the connection's from the next refresh, everywhere (Renames)
        public const string NewNameCol = "New name";
        static readonly string[] LibCols = { "Connection", "Template", "Description", NewNameCol };
        // The load sets of a template (Setup Templates) and of a load case (3 Load cases): a column of each. Until
        // 2026-12-10 it was headed Basis and took LRFD or ASD; a workbook saved so is read as it is (HeadNow).
        public const string LoadSetsCol = "Load sets", LoadSetsWas = "Basis";
        static readonly string[] TemplateCols = { "Template", "Short name", "Loads", LoadSetsCol, "Sign map", "Forces", "Makes a model", "Model macro", "Force unit", "Moment unit",
            "Load table at", "Load table columns", "Max rows", "Input cells", "Left out cells", "Result cells", "Notes", "ID", "File", "Sheet", "Sha256", "Beam ends tab" };
        static readonly string[] TemplateAdvanced = { "Load table at", "Load table columns", "Max rows", "Input cells", "Left out cells", "Result cells" };
        static readonly string[] TemplateWhere = { "ID", "File", "Sheet", "Sha256", "Beam ends tab" };
        static readonly string[] OutputFolded = { "Sheet", "Cell", "Label cell", "Label", "File" };
        static readonly string[] ModelsFolded = { "Save the model as", "Full path to paste", "Folder" };
        // what a refresh keeps of a Templates row, of a 2 Beam ends row and of a 3 Load cases row is everything but these
        static readonly string[] TemplateKept = { "Loads", LoadSetsCol, "Sign map", "Forces", "Makes a model", "Model macro", "Load table at", "Load table columns", "Max rows", "Force unit", "Moment unit", "Input cells", "Left out cells", "Result cells", "Notes" };
        // what a saved Templates row does not carry to a calc now set up on another of its sheets: these were of that sheet
        static readonly string[] MovedFresh = { "Loads", "Load table at", "Load table columns", "Max rows", "Force unit", "Moment unit" };
        static readonly string[] ModelFixed = { "Beam ID", "Node I", "Node J", "Section", "Shape" };
        static readonly string[] CaseFixed = { "LC", "Title", "Kind" };
        public const string Blank = "(blank)";      // typed in a schedule cell: empty the template's cell
        // what a template's forces are: the member end's own, or the support reaction at the member end's joint
        public const string EndForces = "Member end forces", SupportReaction = "Support reaction";
        // the rows a template gets: Envelope (the largest and smallest of each force with what acts with it), All cases,
        // one row with the largest of each force (not concurrent; for a table of one governing row a beam end), or two
        // rows, the largest of each force and the smallest of each (not concurrent; both signs of each force)
        public const string LargestRow = "Largest of each force", ExtremeRows = "Largest and smallest of each force";
        static readonly string[] EndCols = { "Beam", "End", "Node", "Connection" };

        // the register column that carries a value typed per beam end to the planner: "<template>: <heading>"
        public static string EndColumn(string template, string field) { return Xlsx.TableHeading(template + ": " + (field ?? "").Trim('[', ']', '{', '}', ' ')); }

        // the columns of a template's load table that are typed per beam end ("[Stiffened?]"), by their names
        public static List<string> TypedFields(string loadTableColumns)
        {
            return (loadTableColumns ?? "").Split(',').Select(x => x.Trim()).Where(LoadTable.IsTyped).Select(x => x.Trim('[', ']', ' ')).Distinct(StringComparer.OrdinalIgnoreCase).ToList();
        }
        // what a column of a load table can hold -> the library binding it becomes ("-": a column the tool leaves alone)
        public static readonly string[][] TableFields =
        {
            new[] { "Beam", "pkg:this.Member" }, new[] { "Node", "pkg:this.Node" }, new[] { "LC", "case:id" }, new[] { "LC title", "case:title" },
            new[] { "Fx", "load:Fx" }, new[] { "Fy", "load:Fy" }, new[] { "Fz", "load:Fz" }, new[] { "Mx", "load:Mx" }, new[] { "My", "load:My" }, new[] { "Mz", "load:Mz" },
            new[] { "Section", "pkg:this.Section" }, new[] { "Connection", "reg:Connection" }, new[] { "Mark", "reg:Type" }, new[] { "-", "" }
        };
        static readonly string[] CellCols = { "Template", "Column", "Sheet", "Cell", "Label cell", "Label", "Unit", "Kind", "List", "Template value", "File", "Formula" };
        static readonly string[] OutputCols = { "Template", "Use", "Check", "Kind", "Expect", "Per row", "Result", "Sheet", "Cell", "Label cell", "Label", "File" };
        static readonly string[] CaseCols = { "LC", "Title", "Kind", "Use", LoadSetsCol };
        static readonly string[] SheetCols = { "File", "Sheet", "Inputs", "Results", "On tab", "Fills found", "Says" };
        // The names the tabs had until 2026-12-08, each with today's. A workbook saved under the old names is read as if
        // it had the new ones (Open), so everything in it is found; the next refresh writes it under the new names.
        static readonly string[][] OldNames =
        {
            new[] { "Model Config", ModelConfig }, new[] { "Connection Lib", ConnectionLib }, new[] { "Load Cases", LoadCases },
            new[] { "Templates", TemplatesTab }, new[] { "Outputs", OutputsTab }, new[] { "Sign Maps", SignMaps },
        };

        public static XWorkbook Open(string workbook) { int renamed; return Open(workbook, 256, out renamed); }
        public static XWorkbook Open(string workbook, int maxCols) { int renamed; return Open(workbook, maxCols, out renamed); }

        // renamed: how many of its tabs still had their old name
        public static XWorkbook Open(string workbook, int maxCols, out int renamed)
        {
            XWorkbook wb = Xlsx.Read(workbook, maxCols);
            renamed = 0;
            foreach (string[] n in OldNames)
            {
                XSheet s = wb.Sheets.FirstOrDefault(x => string.Equals(x.Name, n[0], StringComparison.OrdinalIgnoreCase));
                if (s == null || wb.Sheet(n[1]) != null) continue;
                foreach (XTable t in wb.Tables) if (string.Equals(t.Sheet, s.Name, StringComparison.OrdinalIgnoreCase)) t.Sheet = n[1];
                s.Name = n[1];
                renamed++;
            }
            return wb;
        }

        static readonly string[] Reserved = { "Start", ModelConfig, ConnectionLib, TemplatesTab, SheetsTab, CellsTab, OutputsTab, SignMaps, LoadCases, ModelsTab, ListsTab, HelpTab };
        static readonly string[] ModelsCols = { "Connection", "Template", "Filled-in copy", "Save the model as", "Full path to paste", "Folder", "Note" };

        // what the Template Sheets tab of a written workbook counts, in one line ("" when it lists nothing)
        public static string SheetsLine(string workbook)
        {
            List<Dictionary<string, string>> rows = OldTab(Open(workbook), SheetsTab);
            if (rows.Count == 0) return "";
            int own = rows.Count(r => V(r, "Says").StartsWith("A calc tab of its own", StringComparison.Ordinal)),
                wait = rows.Count(r => V(r, "Says").StartsWith(Waiting, StringComparison.Ordinal)),
                part = rows.Count(r => V(r, "Says").StartsWith("Part of that calc", StringComparison.Ordinal)),
                none = rows.Count(r => V(r, "Says").StartsWith("Its inputs are on no tab", StringComparison.Ordinal));
            return I(rows.Count) + " sheets in the template workbooks: " + I(own) + " with a calc tab, " +
                (wait > 0 ? I(wait) + " whose tab is made when a connection on 1 Connections uses the template (then Refresh), " : "") + I(part) + " more whose inputs are on those tabs, " + I(none) +
                " with inputs on no tab, " + I(rows.Count - own - wait - part - none) + " with no input found (tab " + SheetsTab + " lists each)";
        }

        // ================================================================= the template tabs a project's workbook shows

        // The templates in use, in a workbook tied to a model: one with a mark chosen at a beam end (Connection I or
        // Connection J on 2 Beam ends), or with a mark on 1 Connections that has no row on its tab yet (the tab waits
        // for that row). Each -> why, in words. The tabs of the other templates are in the workbook and hidden.
        // lib: the rows of 1 Connections; config: those of 2 Beam ends; rowsOf: the marks that have a row on a
        // template's tab (null: the template has no tab).
        internal static Dictionary<string, string> InUse(IEnumerable<Dictionary<string, string>> lib, IEnumerable<Dictionary<string, string>> config, Func<string, IEnumerable<string>> rowsOf)
        {
            var use = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            var called = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var b in config)
                foreach (string e in new[] { "I", "J" })
                    foreach (var at in ConnsAt(b, e)) called.Add(at.Value);
            List<Dictionary<string, string>> marks = lib.Where(l => V(l, "Connection").Length > 0 && V(l, "Template").Length > 0).ToList();
            foreach (var l in marks)
                if (called.Contains(V(l, "Connection")) && !use.ContainsKey(V(l, "Template"))) use[V(l, "Template")] = "connection " + V(l, "Connection") + " is chosen at a beam end";
            var rows = new Dictionary<string, HashSet<string>>(StringComparer.OrdinalIgnoreCase);
            foreach (var l in marks)
            {
                string t = V(l, "Template");
                if (use.ContainsKey(t)) continue;
                HashSet<string> has;
                if (!rows.TryGetValue(t, out has))
                {
                    IEnumerable<string> on = rowsOf(t);
                    has = on == null ? null : new HashSet<string>(on.Select(x => (x ?? "").Trim()), StringComparer.OrdinalIgnoreCase);
                    rows[t] = has;
                }
                if (has != null && !has.Contains(V(l, "Connection"))) use[t] = "connection " + V(l, "Connection") + " has no row on it yet";
            }
            return use;
        }

        // the marks that have a row on a template's tab of a saved workbook (null: no such tab)
        // the marks whose row on a template's tab holds something beside the name (null: no such tab)
        static IEnumerable<string> MarksFilled(XWorkbook wb, string tab)
        {
            XSheet s = wb.Sheet(tab);
            if (s == null) return null;
            var marks = new List<string>();
            for (int r = FirstMarkRow; r < s.Rows.Count; r++)
            {
                string m = s.Text(r, 0).Trim();
                if (m.Length == 0) continue;
                for (int c = 1; c < s.Width(r); c++) if (s.Text(r, c).Length > 0) { marks.Add(m); break; }
            }
            return marks;
        }

        static IEnumerable<string> MarksOn(XWorkbook wb, string tab)
        {
            XSheet s = wb.Sheet(tab);
            if (s == null) return null;
            var marks = new List<string>();
            for (int r = FirstMarkRow; r < s.Rows.Count; r++) { string m = s.Text(r, 0).Trim(); if (m.Length > 0) marks.Add(m); }
            return marks;
        }

        // how many template tabs a written workbook shows and holds hidden, in one line ("" when none is hidden)
        public static string TabsLine(string workbook)
        {
            XWorkbook wb = Open(workbook, 4);
            int shown = 0, hidden = 0;
            foreach (var t in OldTab(wb, TemplatesTab))
            {
                XSheet s = V(t, "Template").Length == 0 ? null : wb.Sheet(V(t, "Template"));
                if (s == null) continue;
                if (s.Hidden) hidden++; else shown++;
            }
            return hidden == 0 ? "" : I(shown) + " template tab(s) shown, " + I(hidden) + " in the workbook and hidden: no beam end calls their connections (in Excel, right-click a tab and choose Unhide to look at one)";
        }

        // One calc of a template workbook: the sheet its tab is named for, and the other sheets whose inputs it takes.
        sealed class CalcSheets
        {
            public string Main = "";
            public List<string> Own = new List<string>();        // the sheets that read one another (Main among them)
            public List<string> Others = new List<string>();     // the rest of Own, and the sheets they read
        }

        // The input sheets of a template workbook, as calcs (HarvestResult.Sheets says which sheet reads which, however
        // far). Sheets that read one another are one calc: a base plate's main sheet and its anchorage sheet. A sheet
        // that is only read is a part of every calc that reads it (a sheet of shared values under six weld shapes)
        // and no calc itself. So a calc is a set of sheets that no other input sheet reads, with all it reads.
        static List<CalcSheets> Calcs(HarvestResult harvest, string template, List<string> inputSheets, Func<string, int> count) { return Calcs(harvest, template, inputSheets, count, null); }

        // table: which sheets hold a load table. The Templates row of a calc says where its load table is, on the
        // calc's own sheet: so where the table sits on a sheet the calc only reads (a sheet of anchor checks under a
        // sheet that builds a model from them), and no other calc reads that sheet, it is made the calc's main sheet.
        static List<CalcSheets> Calcs(HarvestResult harvest, string template, List<string> inputSheets, Func<string, int> count, Func<string, bool> table)
        {
            var reads = new Dictionary<string, HashSet<string>>(StringComparer.OrdinalIgnoreCase);
            foreach (string s in inputSheets)
                reads[s] = new HashSet<string>(harvest.SheetsRead(template, s).Where(r => inputSheets.Any(o => Same(o, r))), StringComparer.OrdinalIgnoreCase);
            var sets = new List<List<string>>();
            foreach (string s in inputSheets)
            {
                List<string> set = sets.FirstOrDefault(g => g.Any(o => reads[s].Contains(o) && reads[o].Contains(s)));
                if (set == null) { set = new List<string>(); sets.Add(set); }
                set.Add(s);
            }
            var calcs = new List<CalcSheets>();
            foreach (var set in sets)
            {
                if (sets.Any(o => o != set && o.Any(x => set.Any(y => reads[x].Contains(y))))) continue;      // a part of the calcs that read it
                var k = new CalcSheets();
                k.Own = set;
                k.Main = set.OrderByDescending(count).First();
                k.Others = set.Where(x => !Same(x, k.Main)).Concat(inputSheets.Where(x => !set.Contains(x) && set.Any(y => reads[y].Contains(x)))).ToList();
                calcs.Add(k);
            }
            if (table != null)
                foreach (CalcSheets k in calcs)
                {
                    if (table(k.Main)) continue;
                    var held = k.Others.Where(x => table(x) && calcs.Count(o => Same(o.Main, x) || o.Others.Any(y => Same(y, x))) == 1).ToList();
                    if (held.Count != 1) continue;
                    k.Others = new[] { k.Main }.Concat(k.Others.Where(x => !Same(x, held[0]))).ToList();
                    k.Main = held[0];
                }
            return calcs;
        }

        // ================================================================= writing the tabs

        // what fills a column to start with, where the template's author said so by a heading ("template\ncolumn" ->
        // Node, Beam number, Fx ...): read by Schedule while one workbook's tabs are built
        [ThreadStatic] static Dictionary<string, string> _sources;
        // the tabs of the saved workbook that the last Sheets wrote under another name (a template renamed, and its
        // tab of beam ends): they are not tabs that went missing
        [ThreadStatic] static HashSet<string> _renamed;
        public static bool WasRenamed(string tab) { return _renamed != null && _renamed.Contains(tab); }
        // the templates this refresh took out of the workbook (their tabs are not written, and that is said once)
        [ThreadStatic] static HashSet<string> _retired;
        public static bool WasRetired(string tab) { return _retired != null && (_retired.Contains(tab) || _retired.Any(t => Same((t.Length > 26 ? t.Substring(0, 26).Trim() : t) + " ends", tab))); }

        // The cells of a saved workbook that sit to the right of a tab's table, on the tabs a refresh writes again: a
        // refresh carries what is in the tables (a column of the engineer's own inside one too), and nothing beside
        // them. Each as "tab!cell (its text)". Not on Start, Help or the tool's own tabs, which hold nothing typed
        // outside their tables' cells.
        public static List<string> Outside(XWorkbook old)
        {
            var list = new List<string>();
            if (old == null) return list;
            foreach (XSheet s in old.Sheets)
            {
                if (Same(s.Name, "Start") || Same(s.Name, HelpTab) || Same(s.Name, SheetsTab) || Same(s.Name, CellsTab) || Same(s.Name, ListsTab)) continue;
                var tables = old.Tables.Where(t => Same(t.Sheet, s.Name)).ToList();
                if (tables.Count == 0) continue;
                int right = tables.Max(t => t.Right);
                for (int r = 0; r < s.Rows.Count; r++)
                {
                    string[] row = s.Rows[r];
                    if (row == null) continue;
                    for (int c = right + 1; c < row.Length; c++)
                    {
                        string v = (row[c] ?? "").Trim();
                        if (v.Length > 0) list.Add(s.Name + "!" + Xlsx.Ref(r, c) + " (" + (v.Length > 30 ? v.Substring(0, 30) + " ..." : v) + ")");
                    }
                }
            }
            return list;
        }

        // ================================================================= the set-up taken from the master again
        // (2026-12-09, the engineer's choice: the set-up, and the connections the project does not have.) While a
        // master is given, a refresh of a project's workbook takes from it:
        //   - how each template is set up: its row on Setup Templates (Loads, Load sets, Sign map, Forces, the load table,
        //     the units, the cells given by hand), the Source and Unit rows of its tab, and what its rows on Setup
        //     Results say (Use, Check, Kind, Expect, Per row); the sign maps; a template the project does not have;
        //   - each connection the master names and the project does not, with its row of values.
        // A connection the project already has is not touched: its template, its values and where it is used are the
        // project's. A template is known in both by its file and sheet.
        [ThreadStatic] static XWorkbook _master;
        [ThreadStatic] static Dictionary<string, string> _masterTab;      // file + "\n" + sheet -> the template's tab in the master
        [ThreadStatic] static HashSet<string> _masterNew;                 // the connections this refresh brings from the master

        public static void WithMaster(XWorkbook master)
        {
            _master = master;
            _masterTab = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            _masterNew = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        }

        public static void NoMaster() { _master = null; _masterTab = null; _masterNew = null; }

        static readonly string[] ResultKept = { "Use", "Check", "Kind", "Expect", "Per row" };

        static void TakeFromMaster(List<Dictionary<string, string>> oldTemplates, List<Dictionary<string, string>> oldLib, List<Dictionary<string, string>> oldOuts, List<Dictionary<string, string>> oldMaps, List<string> notes)
        {
            var nameOf = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);       // a template's name in the master -> in the project
            var fresh = new List<string>();
            int setUp = 0, results = 0, maps = 0;
            foreach (var mt in OldTab(_master, TemplatesTab))
            {
                string mname = V(mt, "Template");
                if (mname.Length == 0) continue;
                _masterTab[V(mt, "File") + "\n" + V(mt, "Sheet")] = mname;
                var pt = oldTemplates.FirstOrDefault(x => V(x, "Template").Length > 0 && Same(V(x, "File"), V(mt, "File")) && Same(V(x, "Sheet"), V(mt, "Sheet")));
                if (pt != null)
                {
                    nameOf[mname] = V(pt, "Template");
                    var differs = TemplateKept.Where(k => V(pt, k) != V(mt, k)).ToList();
                    if (differs.Count == 0) continue;
                    foreach (string k in differs) pt[k] = V(mt, k);
                    setUp++;
                    notes.Add("template " + V(pt, "Template") + ": " + string.Join(", ", differs.ToArray()) + " on " + TemplatesTab + " " + (differs.Count == 1 ? "is" : "are") + " the master's now");
                    continue;
                }
                // a template the master has and the project does not: its row comes across (under a number of its own
                // where the project already uses the master's)
                var row = Strip(mt);
                if (oldTemplates.Any(x => (V(mt, "ID").Length > 0 && Same(V(x, "ID"), V(mt, "ID"))) || Same(V(x, "Template"), mname)))
                {
                    row["ID"] = "";
                    row["Template"] = V(mt, "Short name").Length > 0 ? V(mt, "Short name") : mname;
                }
                oldTemplates.Add(row);
                nameOf[mname] = V(row, "Template");
                fresh.Add(mname);
            }
            foreach (var mo in OldTab(_master, OutputsTab))
            {
                string pn;
                if (!nameOf.TryGetValue(V(mo, "Template"), out pn)) continue;
                var po = oldOuts.FirstOrDefault(x => Same(V(x, "Template"), pn) && Same(V(x, "Sheet"), V(mo, "Sheet")) && Same(V(x, "Cell"), V(mo, "Cell")));
                if (po == null) { var row = Strip(mo); row["Template"] = pn; oldOuts.Add(row); if (!fresh.Any(f => Same(f, V(mo, "Template")))) results++; continue; }
                bool differs = false;
                foreach (string k in ResultKept) if (V(po, k) != V(mo, k)) { po[k] = V(mo, k); differs = true; }
                if (differs) results++;
            }
            foreach (var mm in OldTab(_master, SignMaps))
            {
                string frame = V(mm, "Frame");
                if (frame.Length == 0) continue;
                int k = oldMaps.FindIndex(x => Same(V(x, "Frame"), frame));
                var row = Strip(mm);
                if (k < 0) { oldMaps.Add(row); maps++; }
                else if (row.Any(kv => V(oldMaps[k], kv.Key) != kv.Value)) { oldMaps[k] = row; maps++; }
            }
            foreach (var ml in OldTab(_master, ConnectionLib))
            {
                string c = V(ml, "Connection").Trim();
                if (c.Length == 0 || oldLib.Any(x => Same(V(x, "Connection").Trim(), c))) continue;
                var row = Strip(ml);
                row.Remove(NewNameCol);
                string pn;
                if (nameOf.TryGetValue(V(ml, "Template"), out pn)) row["Template"] = pn;
                oldLib.Add(row);
                _masterNew.Add(c);
            }
            if (fresh.Count > 0) notes.Add("from the master: " + I(fresh.Count) + " template(s) the project did not have: " + string.Join(", ", fresh.Take(8).ToArray()) + (fresh.Count > 8 ? " ..." : ""));
            if (results > 0) notes.Add("from the master: " + I(results) + " row(s) of " + OutputsTab + " (Use, Check, Kind, Expect, Per row) are the master's now");
            if (maps > 0) notes.Add("from the master: " + I(maps) + " sign map(s) are the master's now");
            if (_masterNew.Count > 0) notes.Add("from the master: " + I(_masterNew.Count) + " connection(s) the project did not have, each with its row of values: " + string.Join(", ", _masterNew.OrderBy(x => x, StringComparer.OrdinalIgnoreCase).Take(12).ToArray()) + (_masterNew.Count > 12 ? " ..." : ""));
            notes.Add("from the master: the set-up of " + I(setUp) + " template(s) on " + TemplatesTab + " changed. The connections the project already had, and everything of its model, are as they were");
        }

        // a template's tab as the saved workbook has it, with what the master says of it while its set-up is taken
        // again: the Source and Unit of each heading, and the rows of the connections that come from the master
        static ScheduleCarry CarryOf(XSheet tab, string file, string sheet)
        {
            ScheduleCarry c = ScheduleCarry.Read(tab);
            string mtab;
            if (_master == null || !_masterTab.TryGetValue(file + "\n" + sheet, out mtab)) return c;
            ScheduleCarry m = ScheduleCarry.Read(_master.Sheet(mtab));
            if (m == null) return c;
            m.Rows.RemoveAll(r => !_masterNew.Contains(V(r, "Connection").Trim()));
            if (c == null) return m;
            int changed = 0;
            foreach (var kv in m.Source) { string was; if (!c.Source.TryGetValue(kv.Key, out was) || was != kv.Value) changed++; c.Source[kv.Key] = kv.Value; }
            foreach (var kv in m.Unit) { string was; if (!c.Unit.TryGetValue(kv.Key, out was) || was != kv.Value) changed++; c.Unit[kv.Key] = kv.Value; }
            foreach (var r in m.Rows) if (!c.Rows.Any(x => Same(V(x, "Connection").Trim(), V(r, "Connection").Trim()))) c.Rows.Add(r);
            if (changed > 0 && _masterSaid != null) _masterSaid.Add("tab " + mtab + ": " + I(changed) + " cell(s) of its Source and Unit rows are the master's now");
            return c;
        }
        [ThreadStatic] static List<string> _masterSaid;

        // pkg and harvest may each be null (no .anl yet, no templates yet): their tabs are written empty
        public static List<XOutSheet> Sheets(AnalysisPackage pkg, HarvestResult harvest) { return Sheets(pkg, harvest, null, "", null, null); }

        // old: the saved workbook being refreshed (null: a new workbook). What was filled in is carried over: the marks,
        // the connection at each beam end, every schedule row with its Source and Unit rows, the Templates settings, the
        // results chosen on Setup Results, the sign maps and the load-case choices. A template is known again by its file and
        // sheet, a beam by its number, a schedule column by its heading. templatesDir: where the template files are, for
        // a template whose input or result cells the engineer gave. notes: what a refresh has to say.
        public static List<XOutSheet> Sheets(AnalysisPackage pkg, HarvestResult harvest, XWorkbook old, string templatesDir, List<string> notes)
        {
            return Sheets(pkg, harvest, old, templatesDir, notes, null);
        }

        // how: what kind of workbook is written (SheetsOptions; null: a workbook with no model that shows every tab).
        // The four switches were positional parameters until 2026-12-09.
        public static List<XOutSheet> Sheets(AnalysisPackage pkg, HarvestResult harvest, XWorkbook old, string templatesDir, List<string> notes, SheetsOptions how)
        {
            if (how == null) how = new SheetsOptions();
            bool withoutModel = how.WithoutModel, project = how.Project, setupShown = how.SetupShown, manualModels = how.ManualModels;
            if (notes == null) notes = new List<string>();
            var sheets = new List<XOutSheet>();
            var names = new HashSet<string>(Reserved, StringComparer.OrdinalIgnoreCase);
            var templates = new List<Dictionary<string, string>>();
            var cells = new List<Dictionary<string, string>>();
            var outputs = new List<Dictionary<string, string>>();
            var schedules = new List<XOutSheet>();
            var sheetRows = new List<Dictionary<string, string>>();
            _sources = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            if (old != null) ApplyRenames(old, notes);
            List<Dictionary<string, string>> oldTemplates = OldTab(old, TemplatesTab), oldCells = OldTab(old, CellsTab), oldLib = OldTab(old, ConnectionLib),
                oldModel = OldTab(old, ModelConfig), oldOuts = OldTab(old, OutputsTab), oldMaps = OldTab(old, SignMaps), oldCases = OldTab(old, LoadCases);
            _masterSaid = notes;
            if (_master != null && old != null) TakeFromMaster(oldTemplates, oldLib, oldOuts, oldMaps, notes);
            if (withoutModel)
            {
                int ends = oldModel.Sum(b => (ConnsAt(b, "I").Count > 0 ? 1 : 0) + (ConnsAt(b, "J").Count > 0 ? 1 : 0));
                if (oldModel.Count > 0) notes.Add(oldModel.Count + " beam(s) of the project's model are left behind (" + ends + " beam end(s) had a connection): " + ModelConfig + " is filled from each project's own model");
                if (oldCases.Count > 0) notes.Add(oldCases.Count + " load case(s) of the project's model are left behind: " + LoadCases + " is filled from each project's own model");
                oldModel = new List<Dictionary<string, string>>();
                oldCases = new List<Dictionary<string, string>>();
            }
            // Each template has an ID that never changes (T001, T002 ...) and a short name of the engineer's. Its tab, and
            // every place that names the template, is called by both: "T012 Short name". A saved workbook is brought
            // to that here, before anything is looked up by name: a template with no ID yet takes the next number and
            // keeps the name it had as its short name; one whose short name was edited takes its new name; and the
            // rows of 1 Connections, Outputs and Template Cells that name it follow. origOf: the tab a template has
            // in the saved workbook.
            var origOf = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            _renamed = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            _retired = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            _lists = new List<KeyValuePair<string, List<string>>>();
            int nextId = 1, numberedNow = 0;
            foreach (var t in oldTemplates) { Match m = Regex.Match(V(t, "ID"), @"^T(\d+)$"); if (m.Success) nextId = Math.Max(nextId, int.Parse(m.Groups[1].Value, Inv) + 1); }
            var idsSeen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var t in oldTemplates)
            {
                string was = V(t, "Template");
                if (was.Length == 0) continue;
                string id = V(t, "ID");
                bool had = Regex.IsMatch(id, @"^T\d+$") && idsSeen.Add(id);
                if (!had) { id = "T" + nextId.ToString("000", Inv); nextId++; idsSeen.Add(id); numberedNow++; }
                string shortName = t.ContainsKey("Short name") ? V(t, "Short name") : was;
                string now = TabName((id + " " + shortName).Trim(), names);
                t["ID"] = id; t["Short name"] = shortName; t["Template"] = now;
                origOf[now] = was;
                if (Same(now, was)) continue;
                _renamed.Add(was);
                foreach (var list in new[] { oldLib, oldOuts, oldCells })
                    foreach (var r in list) if (Same(V(r, "Template"), was)) r["Template"] = now;
                if (had) notes.Add("template " + was + " is now " + now + " (its short name on Setup Templates): its tab and the rows that name it are renamed");
            }
            if (numberedNow > 0) notes.Add(numberedNow + " template(s) were given an ID (T001 ...): each tab is now named by its ID and its short name, which starts as the name it had, and 1 Connections and Setup Results name it so. Edit a Short name on Setup Templates and run Refresh to rename one");
            Func<string, XSheet> oldTabOf = n => old == null ? null : old.Sheet(origOf.ContainsKey(n) ? origOf[n] : n);
            var found = new HashSet<string>(StringComparer.OrdinalIgnoreCase);        // the old templates found again
            var books = new Dictionary<string, TemplateBook>(StringComparer.OrdinalIgnoreCase);
            // which templates get a tab: all of a small library; of a large one those a mark uses, or whose tab has rows
            bool every = harvest == null || harvest.Inputs.Select(x => V(x, "Template") + "\n" + V(x, "Sheet")).Distinct().Count() + harvest.Tables.Count <= TabsUpFront;
            var inUse = new HashSet<string>(oldLib.Select(x => V(x, "Template")).Where(x => x.Length > 0), StringComparer.OrdinalIgnoreCase);
            var waiting = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

            if (harvest != null) Progress.Begin("tabs", "Setting up the tabs", harvest.Templates.Count);
            if (harvest != null)
                foreach (var h in harvest.Templates)
                {
                    string hid = V(h, "Template");
                    Progress.Next("tabs", V(h, "File"));
                    var ins = harvest.Inputs.Where(x => V(x, "Template") == hid && !(V(x, "Kind") == "table" && V(x, "PerCase") == "Y")).ToList();
                    var all = ins.GroupBy(x => V(x, "Sheet")).ToList();
                    // a sheet with a load table (a header row of beam / node / case / force names over rows to fill)
                    var tables = new List<LoadTable>();
                    List<string> withCells = harvest.SheetsWithCells(hid);
                    foreach (string sh in withCells)
                    {
                        LoadTable lt = LoadTable.Find(harvest, hid, sh);
                        if (lt != null) tables.Add(lt);
                    }
                    // The calc tabs. The workbook's calcs are found from which sheet reads which (Calcs): one tab per
                    // calc, named for its sheet with a load table, else the one with the most inputs, carrying the
                    // inputs of its other sheets too, so that a mark's one row reaches every input of its calc. Two
                    // sheets that do not read one another are two calcs, each with its own tab, inputs and results,
                    // also when each has a load table (a workbook with a load table used to be taken as one calc: its
                    // tabs then held one another's inputs and results). A calc with only a constant or two, no load
                    // table and no result found gets no tab, unless it is all the workbook has.
                    var plans = new List<KeyValuePair<string, LoadTable>>();       // sheet, its load table (null: none)
                    var parts = new Dictionary<string, List<string>>(StringComparer.OrdinalIgnoreCase);      // a tab's sheet -> the calc's other input sheets
                    var count = all.ToDictionary(g => g.Key, g => g.Count(), StringComparer.OrdinalIgnoreCase);
                    List<string> order = harvest.SheetsOf(hid);
                    Func<string, int> pos = x => { int k = order.FindIndex(o => Same(o, x)); return k < 0 ? int.MaxValue : k; };
                    {
                        Func<string, int> inputsOf = x => count.ContainsKey(x) ? count[x] : 0;
                        Func<string, LoadTable> tableOn = x => tables.FirstOrDefault(tb => Same(tb.Sheet, x));
                        var calcSheets = count.Keys.Concat(tables.Select(x => x.Sheet)).Distinct(StringComparer.OrdinalIgnoreCase).OrderBy(pos).ToList();
                        List<CalcSheets> calcs = Calcs(harvest, hid, calcSheets, x => (tableOn(x) != null ? 100000 : 0) + inputsOf(x), x => tableOn(x) != null);
                        Func<CalcSheets, int> total = k => inputsOf(k.Main) + k.Others.Sum(inputsOf);
                        Func<CalcSheets, bool> result = k => harvest.Outputs.Any(o => V(o, "Template") == hid && k.Own.Any(x => Same(x, V(o, "Sheet"))));
                        var big = calcs.Where(k => tableOn(k.Main) != null || total(k) >= MinInputs || result(k)).ToList();
                        if (big.Count == 0 && calcs.Count > 0) big.Add(calcs.OrderByDescending(total).First());
                        foreach (CalcSheets k in big.OrderBy(k => pos(k.Main)))
                        {
                            plans.Add(new KeyValuePair<string, LoadTable>(k.Main, tableOn(k.Main)));
                            parts[k.Main] = k.Others.OrderBy(pos).ToList();
                        }
                    }
                    // A sheet the saved workbook holds as a template stays one, whatever is found on it now. Except where
                    // that sheet is now a part of another calc of the workbook (a calc is set up on its sheet with the
                    // table of forces: the saved row may name another of its sheets):
                    //   - the calc has no row of its own yet: the saved row becomes the calc's (movedTo), with its
                    //     ID, its name and what was typed on its tab;
                    //   - the calc has its row, and nothing was set up on the saved one (no mark uses it, its tab has
                    //     no row): the saved row is taken off Templates.
                    var movedTo = new Dictionary<string, Dictionary<string, string>>(StringComparer.OrdinalIgnoreCase);     // a calc's sheet -> the saved row it takes
                    foreach (var was in oldTemplates.Where(x => Same(V(x, "File"), V(h, "File")) && V(x, "Template").Length > 0))
                    {
                        string ws = V(was, "Sheet"), wname = V(was, "Template");
                        if (plans.Any(p => Same(p.Key, ws)) || !withCells.Any(x => Same(x, ws))) continue;
                        string host = parts.Where(kv => kv.Value.Any(o => Same(o, ws))).Select(kv => kv.Key).FirstOrDefault();
                        if (host != null && !movedTo.ContainsKey(host) && !oldTemplates.Any(x => Same(V(x, "File"), V(h, "File")) && Same(V(x, "Sheet"), host) && V(x, "Template").Length > 0))
                        {
                            movedTo[host] = was;
                            notes.Add("template " + wname + ": its calc is now set up on sheet " + host + " of " + V(h, "File") + " (the sheet with its table of forces); it was on sheet " + ws + ". Its tab keeps what was typed");
                            continue;
                        }
                        bool setUp = inUse.Contains(wname) || (oldTabOf(wname) != null && ScheduleCarry.Read(oldTabOf(wname)).Rows.Count > 0);
                        if (host != null && !setUp)
                        {
                            found.Add(wname);
                            notes.Add("template " + wname + " (" + V(h, "File") + ", sheet " + ws + ") is taken off " + TemplatesTab + ": that sheet is filled in as a part of the calc of sheet " + host);
                            continue;
                        }
                        plans.Add(new KeyValuePair<string, LoadTable>(withCells.First(x => Same(x, ws)), null));
                    }
                    // A workbook on which nothing was found (its inputs have another colour, and no formula reads a
                    // typed cell) still gets its row and its tab: the tab says that no input was found and what to do.
                    // It was missing from the workbook, with nothing to point at (2026-12-09).
                    if (plans.Count == 0 && order.Count > 0)
                    {
                        string first = harvest.Outputs.Where(o => V(o, "Template") == hid).Select(o => V(o, "Sheet")).FirstOrDefault(x => order.Any(o => Same(o, x))) ?? order[0];
                        plans.Add(new KeyValuePair<string, LoadTable>(order.First(o => Same(o, first)), null));
                    }
                    var inputSheets = new HashSet<string>(plans.Select(x => x.Key).Concat(parts.Values.SelectMany(x => x)), StringComparer.OrdinalIgnoreCase);
                    var made = new List<string[]>();        // sheet, the name of its tab
                    foreach (var pl in plans)
                    {
                        string sheet = pl.Key;
                        LoadTable table = pl.Value;
                        List<string> others = parts.ContainsKey(sheet) ? parts[sheet] : new List<string>();
                        Dictionary<string, string> kept = oldTemplates.FirstOrDefault(x => Same(V(x, "File"), V(h, "File")) && Same(V(x, "Sheet"), sheet) && V(x, "Template").Length > 0 && !found.Contains(V(x, "Template")));
                        // (a saved row that named another sheet of this calc: its load table settings were of that sheet)
                        bool moved = kept == null && movedTo.ContainsKey(sheet);
                        if (moved) kept = movedTo[sheet];
                        // its ID (the next number, for a template new to the workbook) and its short name: the workbook's
                        // name, with the sheet's when it has several calc tabs and both fit beside the ID (else the sheet's)
                        const int room = 26;        // of a tab's 31 characters, after "T012 "
                        string name, tid, shortName;
                        if (kept != null) { name = V(kept, "Template"); tid = V(kept, "ID"); shortName = V(kept, "Short name"); found.Add(name); }
                        else
                        {
                            tid = "T" + nextId.ToString("000", Inv); nextId++;
                            shortName = plans.Count == 1 ? hid : (hid.Length + sheet.Length + 1 <= room ? hid + " " + sheet : sheet);
                            if (shortName.Length > room) shortName = shortName.Substring(0, room).Trim();
                            name = TabName(tid + " " + shortName, names);
                            found.Add(name);
                            if (old != null) notes.Add("new template: " + name + " (" + V(h, "File") + ", sheet " + sheet + "): its tab is added");
                        }
                        var t = Row("Template", name, "ID", tid, "Short name", shortName, "File", V(h, "File"), "Sheet", sheet, "Sha256", V(h, "Sha256"), "Loads", table == null ? "Envelope" : "All cases", LoadSetsCol, "", "Sign map", "IDENTITY", "Forces", EndForces);
                        // a macro workbook with a sheet named for STAAD is taken to write a STAAD model from its filled-in copy
                        t["Makes a model"] = Regex.IsMatch(V(h, "File"), @"\.xl[st]m$", RegexOptions.IgnoreCase) && order.Any(x => x.IndexOf("STAAD", StringComparison.OrdinalIgnoreCase) >= 0) ? "Y" : "";
                        if (table != null)
                        {
                            t["Load table at"] = table.At; t["Load table columns"] = string.Join(", ", table.Fields.ToArray());
                            t["Max rows"] = table.MaxRows > 0 ? I(table.MaxRows) : ""; t["Force unit"] = table.ForceUnit; t["Moment unit"] = table.MomentUnit;
                        }
                        if (kept != null)
                        {
                            foreach (string k in TemplateKept) if (kept.ContainsKey(k) && !(moved && MovedFresh.Contains(k))) t[k] = V(kept, k);
                            foreach (var kv in kept) if (kv.Key != "__row" && !TemplateCols.Any(c => Same(c, kv.Key))) t[kv.Key] = kv.Value ?? "";     // a column of the engineer's own
                            if (V(kept, "Sha256").Length > 0 && !Same(V(kept, "Sha256"), V(h, "Sha256")))
                                notes.Add("template " + name + ": " + V(h, "File") + " has changed since the workbook was set up; its cells were read again");
                        }
                        templates.Add(t);
                        made.Add(new[] { sheet, name });
                        if (!every && !inUse.Contains(name) && !(oldTabOf(name) != null && ScheduleCarry.Read(oldTabOf(name)).Rows.Count > 0))
                        {
                            waiting.Add(name);
                            continue;
                        }

                        // the inputs: the cells the engineer gave on the Setup Templates tab, else what harvest found on the
                        // tab's own sheet, then on the calc's other sheets
                        IEnumerable<Dictionary<string, string>> mine = ins.Where(x => V(x, "Sheet") == sheet)
                            .Concat(others.SelectMany(o => ins.Where(x => Same(V(x, "Sheet"), o))));
                        string why;
                        ScheduleCarry carry = kept == null || old == null ? null : CarryOf(oldTabOf(name), V(h, "File"), sheet);
                        // A column the engineer deleted from the saved tab stays deleted (a cell of the template that
                        // carries the input fill and is no input: a line of instructions). Template Cells says which
                        // columns the tab was written with: a typed one the tab no longer has is taken as deleted, and
                        // its cell joins 'Left out cells' on Setup Templates, where clearing it brings the column back. Not
                        // when the tab holds a heading the tool did not write: a heading that was changed is not a
                        // deleted column (check says so). Nor when the tab has no heading at all.
                        var wasOn = oldCells.Where(x => Same(V(x, "Template"), name)).ToList();
                        // the cells given by hand follow their labels where the template's rows or columns have moved
                        // (only where the file is not the one this workbook was last refreshed against, by its SHA-256:
                        // a template that has not changed is not opened for it. 2026-12-09)
                        bool fileChanged = kept != null && !Same(V(kept, "Sha256"), V(h, "Sha256"));
                        if (kept != null && wasOn.Count > 0 && fileChanged && V(t, "Input cells").Length + V(t, "Left out cells").Length > 0)
                        {
                            TemplateBook tb = Book(books, templatesDir, V(h, "File"));
                            if (V(t, "Input cells").Length > 0) t["Input cells"] = FollowGiven(V(t, "Input cells"), "Input cells", false, tb, hid, sheet, wasOn, name, V(h, "File"), notes);
                            if (V(t, "Left out cells").Length > 0) t["Left out cells"] = FollowGiven(V(t, "Left out cells"), "Left out cells", true, tb, hid, sheet, wasOn, name, V(h, "File"), notes);
                        }
                        wasOn = wasOn.Where(x => V(x, "Kind") != LeftKind).ToList();       // (from here on: the columns)
                        if (carry != null) foreach (var x in wasOn.Where(x => V(x, "Kind") == LoadKind)) carry.TableHeads.Add(V(x, "Column"));
                        if (carry != null && carry.Heads.Count > 0 && wasOn.Count > 0)
                        {
                            var gone = wasOn.Where(x => V(x, "Kind") != LoadKind && !carry.Heads.Contains(V(x, "Column"), Xlsx.Headings)).ToList();
                            var strange = carry.Heads.Where(hd => !wasOn.Any(x => Xlsx.Headings.Equals(V(x, "Column"), hd))).ToList();
                            // (a heading the engineer set right by hand, to what the template says for that cell, is
                            // the same column: neither deleted nor a heading of their own)
                            foreach (var g in gone.ToList())
                            {
                                var found0 = ins.FirstOrDefault(x => Same(V(x, "Sheet"), V(g, "Sheet")) && Same(V(x, "Cell"), V(g, "Cell")));
                                string says = found0 == null ? "" : Xlsx.TableHeading(V(found0, "Name").Length > 0 ? V(found0, "Name") : Regex.Replace(V(found0, "GuardText"), @"\s+", " ").Trim());
                                string mineNow = says.Length == 0 ? null : strange.FirstOrDefault(hd => Xlsx.Headings.Equals(hd, says));
                                if (mineNow == null) continue;
                                gone.Remove(g); strange.Remove(mineNow);
                            }
                            if (gone.Count > 0 && strange.Count == 0)
                            {
                                var add = gone.Select(x => (Same(V(x, "Sheet"), sheet) ? "" : V(x, "Sheet") + "!") + (V(x, "Cell").IndexOf(':') >= 0 ? "table " : "") + V(x, "Cell")).ToList();
                                t["Left out cells"] = string.Join(", ", new[] { V(t, "Left out cells") }.Where(x => x.Length > 0).Concat(add).ToArray());
                                notes.Add("tab " + name + ": " + gone.Count + " column(s) were deleted from it (" + string.Join(", ", gone.Select(x => "'" + V(x, "Column") + "'").ToArray()) + "): they stay off, and their cells are listed in 'Left out cells' on " + TemplatesTab + " (" + string.Join(", ", add.ToArray()) + "). Clear a cell from that list to bring its column back");
                            }
                            else if (gone.Count > 0)
                                notes.Add("tab " + name + ": " + gone.Count + " of its column(s) are not on it (" + string.Join(", ", gone.Select(x => "'" + V(x, "Column") + "'").ToArray()) + "), and it holds heading(s) the tool did not write (" + string.Join(", ", strange.Select(x => "'" + x + "'").ToArray()) + "): a heading that was changed is not a deleted column, so the columns are put back. To leave a column out, delete it and change no heading");
                        }
                        if (V(t, "Input cells").Length > 0)
                        {
                            // "also ..." adds the cells to what harvest found (less the ones a given cell or block covers)
                            string cellsText = V(t, "Input cells");
                            bool also = Also(ref cellsText);
                            List<Dictionary<string, string>> given = GivenInputs(Book(books, templatesDir, V(h, "File")), hid, sheet, cellsText, out why);
                            if (given == null) notes.Add("template " + name + ": its 'Input cells' are not used (" + why + "); the inputs found in the template are kept");
                            else mine = also ? mine.Where(x => !given.Any(g => Covers(g, x))).ToList().Concat(given) : given;
                        }
                        if (V(t, "Left out cells").Length > 0)
                        {
                            List<string[]> outs = ParseCells(V(t, "Left out cells"), sheet, out why);
                            if (outs == null) notes.Add("template " + name + ": its 'Left out cells' are not used (" + why + ")");
                            else
                            {
                                var left = outs.Select(x => Row("Sheet", x[0], "Cell", x[1])).ToList();
                                mine = mine.Where(x => !left.Any(g => Covers(g, x))).ToList();
                                // each with the label beside it now, for the next refresh to compare (Template Cells)
                                TemplateBook lb = Book(books, templatesDir, V(h, "File"));
                                foreach (string[] x in outs)
                                {
                                    string[] g = lb == null ? null : GuardOf(lb, hid, lb.Sheet(x[0]), x[1], true);
                                    cells.Add(Row("Template", name, "Column", "", "Sheet", x[0], "Cell", x[1], "Label cell", g == null ? "" : g[0], "Label", g == null ? "" : g[1], "Kind", LeftKind));
                                }
                            }
                        }
                        var cols = new List<Dictionary<string, string>>();
                        // a column's name is its heading in an Excel table: one line, within 255 characters, and no
                        // two alike (Xlsx.TableHeading, Xlsx.Headings)
                        var used = new HashSet<string>(Xlsx.Headings) { "Connection" };
                        foreach (var i in mine)
                        {
                            string label = Regex.Replace(V(i, "GuardText"), @"\s+", " ").Trim();
                            string col = label.Length == 0 ? (V(i, "Kind") == "table" ? "Table " + V(i, "Cell") : V(i, "Cell")) : label;
                            if (V(i, "Sheet") != sheet) col = V(i, "Sheet") + ": " + col;      // another sheet of the workbook
                            // the name the engineer gave it, or its heading in a template read from its coloured cells
                            // (said with its sheet only where another column already has the name)
                            if (V(i, "Name").Length > 0) col = V(i, "Sheet") != sheet && used.Contains(V(i, "Name")) ? V(i, "Sheet") + ": " + V(i, "Name") : V(i, "Name");
                            col = Xlsx.TableHeading(col);
                            string plain = col;
                            for (int n = 1; !used.Add(col); n++)
                                col = Xlsx.TableHeading(plain, " [" + V(i, "Cell") + "]" + (n == 1 ? "" : " (" + I(n) + ")"));
                            if (V(i, "Source").Length > 0) _sources[name + "\n" + col] = V(i, "Source");
                            var c = Row("Template", name, "Column", col, "Sheet", V(i, "Sheet"), "Cell", V(i, "Cell"), "Label cell", V(i, "GuardCell"), "Label", V(i, "GuardText"),
                                "Unit", V(i, "Unit"), "Kind", V(i, "Kind"), "List", V(i, "List"), "Template value", V(i, "Example"), "Formula", V(i, "Formula"));
                            c["Description"] = V(i, "Description");      // (for the cell's note; not a column of Template Cells)
                            c["ListValues"] = V(i, "ListValues"); c["ListDepends"] = V(i, "ListDepends");     // (for its drop-down)
                            cols.Add(c); cells.Add(c);
                            // a cell that holds a formula, offered since the workbook was saved: said once
                            if (kept != null && wasOn.Count > 0 && V(i, "Formula").Length > 0 && !wasOn.Any(x => Same(V(x, "Sheet"), V(i, "Sheet")) && Same(V(x, "Cell"), V(i, "Cell"))))
                                notes.Add("tab " + name + ": column '" + col + "' is new: its cell (" + V(i, "Sheet") + "!" + V(i, "Cell") + ") has the input fill and holds a formula (" + V(i, "Formula") + "). It is left to the template; set its Source to '" + Typed + "' to type it for each connection");
                        }
                        // A column whose heading is read differently now (its label was taken from a hidden column)
                        // is the same column: it is known by its cell, and keeps what was typed under its old heading
                        if (carry != null)
                            foreach (var c in cols)
                            {
                                string now = V(c, "Column");
                                if (carry.Heads.Contains(now, Xlsx.Headings)) continue;
                                var was = wasOn.FirstOrDefault(x => V(x, "Kind") != LoadKind && Same(V(x, "Sheet"), V(c, "Sheet")) && Same(V(x, "Cell"), V(c, "Cell")));
                                if (was == null || !carry.Heads.Contains(V(was, "Column"), Xlsx.Headings) || cols.Any(o => Xlsx.Headings.Equals(V(o, "Column"), V(was, "Column")))) continue;
                                carry.Rename(V(was, "Column"), now);
                                notes.Add("tab " + name + ": column '" + V(was, "Column") + "' is now '" + now + "' (cell " + V(c, "Sheet") + "!" + V(c, "Cell") + ", as its label reads in the template); what was typed under it is kept");
                            }
                        // The columns of a table the tool writes (the template's load table) come after the ones typed:
                        // each with its heading in the template and, in the Source row, what fills it. The tab is where
                        // that is said from here on; "Load table columns" and the two units on Setup Templates repeat it.
                        int tc0, tr0;
                        if (table != null && table.Columns.Count > 0 && Same(V(t, "Load table at"), table.At) && Xlsx.ParseRef(table.At, out tc0, out tr0))
                        {
                            bool had = oldCells.Any(x => Same(V(x, "Template"), name) && V(x, "Kind") == LoadKind);     // the saved tab showed the table
                            string[] was = V(t, "Load table columns").Split(',').Select(x => x.Trim()).ToArray();     // as the Templates row had it
                            var fields = new List<string>();
                            string fu = "", mu = "";
                            foreach (LoadColumn tcol in table.Columns.OrderBy(x => x.Offset))
                            {
                                string at1 = Xlsx.Ref(tr0, tc0 + tcol.Offset), head = Regex.Replace(tcol.Heading, @"\s+", " ").Trim();
                                string col = Xlsx.TableHeading(head.Length == 0 ? "Table column " + at1 : head);
                                string plain = col;
                                for (int n = 1; !used.Add(col); n++)
                                    col = Xlsx.TableHeading(plain, " [" + at1 + "]" + (n == 1 ? "" : " (" + I(n) + ")"));
                                // what fills it: the tab's own Source row; in a workbook saved before the tab showed the
                                // table, the Templates row as it was; else what the heading reads as
                                // (a column whose heading is read differently now keeps its Source, Unit and values)
                                if (had && carry != null && !carry.Heads.Contains(col, Xlsx.Headings))
                                {
                                    var wasCol = wasOn.FirstOrDefault(x => V(x, "Kind") == LoadKind && Same(V(x, "Cell"), at1));
                                    if (wasCol != null && carry.Heads.Contains(V(wasCol, "Column"), Xlsx.Headings) && !table.Columns.Any(o => Xlsx.Headings.Equals(Xlsx.TableHeading(Regex.Replace(o.Heading, @"\s+", " ").Trim()), V(wasCol, "Column"))))
                                    {
                                        carry.Rename(V(wasCol, "Column"), col);
                                        notes.Add("tab " + name + ": column '" + V(wasCol, "Column") + "' is now '" + col + "' (cell " + at1 + ", as its heading reads in the template); its Source and what was typed under it are kept");
                                    }
                                }
                                string field = !had && kept != null && tcol.Offset < was.Length && was[tcol.Offset].Length > 0 ? was[tcol.Offset] : tcol.Field;
                                string source = TableSource(field);
                                if (had && carry != null && carry.Source.ContainsKey(col) && carry.Source[col].Trim().Length > 0) source = carry.Source[col].Trim();
                                string f1 = TableField(source, col) ?? "-";
                                bool force = Regex.IsMatch(f1, "^F[xyz]$"), moment = Regex.IsMatch(f1, "^M[xyz]$");
                                string unit = force ? V(t, "Force unit") : moment ? V(t, "Moment unit") : tcol.Unit;
                                if (unit.Length == 0) unit = tcol.Unit;
                                if (had && carry != null && carry.Unit.ContainsKey(col) && carry.Unit[col].Trim().Length > 0) unit = carry.Unit[col].Trim();
                                while (fields.Count < tcol.Offset) fields.Add("-");
                                fields.Add(f1);
                                if (force && fu.Length == 0) fu = unit;
                                if (moment && mu.Length == 0) mu = unit;
                                var crow = Row("Template", name, "Column", col, "Sheet", sheet, "Cell", at1, "Label cell", tcol.LabelCell, "Label", tcol.Heading,
                                    "Unit", unit, "Kind", LoadKind, "List", tcol.List.Replace("\n", ","), "Template value", tcol.Example);
                                crow["ListValues"] = tcol.List;
                                cells.Add(crow);
                                var shown = new Dictionary<string, string>(crow, StringComparer.OrdinalIgnoreCase);
                                shown["Source"] = source;
                                cols.Add(shown);
                            }
                            t["Load table columns"] = string.Join(", ", fields.ToArray());
                            if (fu.Length > 0) t["Force unit"] = fu;
                            if (mu.Length > 0) t["Moment unit"] = mu;
                        }
                        if (cols.Count == 0)
                            notes.Add("tab " + name + ": no input was found on sheet " + sheet + " of " + V(h, "File") + " (no cell with the input fill that holds a typed value), so the tab has no column. If its inputs have another colour, give it as Input fill on the Start tab; else list them in Input cells on the Setup Templates tab; then run Refresh");
                        schedules.Add(Schedule(name, V(h, "File"), sheet, cols, schedules.Count + 1, V(t, "Load table at").Length > 0, carry, notes,
                            old == null ? null : oldLib.Where(x => Same(V(x, "Template"), name)).Select(x => V(x, "Connection"))));

                        // the results: the rows the saved workbook holds, then the cells the engineer gave, else what
                        // harvest found: of this calc's sheets, and of the workbook's sheets that take no input (solver
                        // flags)
                        var before = oldOuts.Where(x => kept != null && Same(V(x, "Template"), name)).Select(Strip).ToList();
                        // (a row saved while a workbook with a load table was one calc: the result of another calc
                        // sheet is on that sheet's own tab, and is taken off this one)
                        if (V(t, "Result cells").Length == 0)
                        {
                            var foreign = before.Where(x => plans.Any(p => !Same(p.Key, sheet) && Same(p.Key, V(x, "Sheet"))) && !others.Any(o => Same(o, V(x, "Sheet")))).ToList();
                            foreach (var grp in foreign.GroupBy(x => V(x, "Sheet"), StringComparer.OrdinalIgnoreCase))
                                notes.Add(OutputsTab + ": " + grp.Count() + " result(s) of sheet " + grp.Key + " were listed under " + name + " and are taken off it: that sheet is a calc of its own, with its own tab");
                            before = before.Except(foreign).ToList();
                        }
                        if (fileChanged && before.Count > 0) FollowResults(before, Book(books, templatesDir, V(h, "File")), name, V(h, "File"), notes);
                        outputs.AddRange(before);
                        List<Dictionary<string, string>> results = null;
                        if (V(t, "Result cells").Length > 0)
                        {
                            results = GivenOutputs(Book(books, templatesDir, V(h, "File")), hid, sheet, V(t, "Result cells"), out why);
                            if (results == null) notes.Add("template " + name + ": its 'Result cells' are not used (" + why + "); the results found in the template are kept");
                        }
                        bool chosen = results != null;
                        List<Dictionary<string, string>> found1 = results ?? harvest.Outputs.Where(x => V(x, "Template") == hid && (V(x, "Sheet") == sheet || others.Any(o => Same(o, V(x, "Sheet"))) || !inputSheets.Contains(V(x, "Sheet")))).ToList();
                        // the one result that reads as the governing DCR starts with Use = Y. When several read that way
                        // it is not the tool's to choose: none is marked, and check asks for one
                        Func<Dictionary<string, string>, string> resultName = o => V(o, "Output").Length > 0 ? V(o, "Output") : V(o, "Cell");
                        var governing = found1.Where(o => V(o, "Kind") == "dcr" && Regex.IsMatch(resultName(o), @"\b(govern\w*|overall|max(imum)?)\b", RegexOptions.IgnoreCase)).ToList();
                        if (governing.Count > 1 && governing.Count(o => V(o, "Sheet") == sheet) == 1) governing = governing.Where(o => V(o, "Sheet") == sheet).ToList();      // the tab's own sheet speaks first
                        foreach (var o in found1)
                        {
                            Dictionary<string, string> same = before.FirstOrDefault(x => Same(V(x, "Sheet"), V(o, "Sheet")) && Same(V(x, "Cell"), V(o, "Cell")));
                            if (same != null)
                            {
                                if (chosen && V(same, "Use").Length == 0) same["Use"] = "Y";
                                // a label found to be calculated since the row was saved: checked by its formula from
                                // now on, and the result no longer called by what the label happened to read
                                if (TemplateBook.IsFormulaGuard(V(o, "GuardText")) && !TemplateBook.IsFormulaGuard(V(same, "Label")) && Same(V(same, "Label cell"), V(o, "GuardCell")))
                                {
                                    string was = V(same, "Result"), now = resultName(o);
                                    same["Label"] = V(o, "GuardText");
                                    if (!Same(was, now))
                                    {
                                        if (Same(V(same, "Check"), was)) same["Check"] = now;
                                        same["Result"] = now;
                                    }
                                    notes.Add(OutputsTab + ": " + name + ", '" + was + "': its label in the template is calculated, so it is checked by its formula from now on" + (Same(was, now) ? "" : ", and the result is called '" + now + "' (rename it in Check as you like)"));
                                }
                                continue;
                            }
                            string result = resultName(o);
                            bool governs = chosen || (governing.Count == 1 && ReferenceEquals(governing[0], o));
                            // beside a table the tool writes, each ratio column is a check of its own, one value a row
                            bool rowCheck = !chosen && V(o, "PerRow") == "Y" && V(o, "Kind") == "dcr";
                            if (rowCheck) governs = true;
                            outputs.Add(Row("Template", name, "Use", governs ? "Y" : "", "Check", governs ? (chosen || rowCheck ? result : "DCR") : "", "Kind", V(o, "Kind"), "Expect", V(o, "Expect"), "Per row", V(o, "PerRow"),
                                "Result", result, "Sheet", V(o, "Sheet"), "Cell", V(o, "Cell"), "Label cell", V(o, "GuardCell"), "Label", V(o, "GuardText")));
                        }
                    }

                    // every sheet of the workbook, and what became of it: the Template Sheets tab
                    foreach (string sh in (order.Count > 0 ? order : withCells))
                    {
                        int nIn = harvest.Inputs.Count(x => V(x, "Template") == hid && Same(V(x, "Sheet"), sh)), nOut = harvest.Outputs.Count(x => V(x, "Template") == hid && Same(V(x, "Sheet"), sh));
                        LoadTable its = tables.FirstOrDefault(x => Same(x.Sheet, sh));
                        if (its != null) nIn += its.Columns.Count;      // the columns of its table are inputs too: the tool's
                        var own = made.Where(m => Same(m[0], sh)).Select(m => m[1]).ToList();
                        var carried = made.Where(m => parts.ContainsKey(m[0]) && parts[m[0]].Any(o => Same(o, sh))).Select(m => m[1]).ToList();
                        string says;
                        if (own.Count > 0 && own.All(x => waiting.Contains(x)))
                            says = Waiting + ": it is made when a connection on 1 Connections uses template " + own[0] + ". Add the connection there, then run Refresh." + (its == null ? "" : " It is a table of load rows the tool writes.");
                        else if (own.Count > 0 && carried.Count > 0)
                            says = "Part of that calc: its inputs are columns of tab " + string.Join(", ", carried.ToArray()) + ", headed '" + sh + ": ...'. It also keeps the tab of its own that the workbook had: to drop that tab, delete its row on Setup Templates.";
                        else if (own.Count > 0)
                        {
                            List<string> with = parts.ContainsKey(sh) ? parts[sh] : new List<string>();
                            says = "A calc tab of its own" + (with.Count > 0 ? ", which also holds the inputs of the sheets it works with: " + string.Join(", ", with.ToArray()) : "") + "." +
                                (its == null ? "" : " It is a table of load rows (from " + its.At + ", " + I(its.MaxRows) + " rows): the tool writes a row for each beam end, and the tab shows the table's columns with what fills each.");
                            // (a workbook on which nothing was found has its tab all the same: said here too)
                            if (nIn == 0 && its == null && with.Count == 0)
                                says = "A calc tab of its own, with no input found. If its inputs have a colour of their own (Fills found), add it to Input fill on the Start tab; else give the cells in Input cells on Setup Templates, as '" + sh + "'!B5. Then run Refresh.";
                        }
                        else if (carried.Count > 0) says = "Part of that calc: its inputs are columns of the tab, headed '" + sh + ": ...'.";
                        else if (nIn > 0) says = "Its inputs are on no tab: no calc tab reads this sheet, and with so few inputs and no result found it does not look like a calc. For a tab of its own, add a row on Setup Templates with this File and Sheet and a Template name, then run Refresh.";
                        else says = "No input found" + (nOut > 0 ? " (its results are on Setup Results)" : "") + ". If its inputs have a colour of their own (Fills found), add it to Input fill on the Start tab; else give the cells in Input cells on Setup Templates, as '" + sh + "'!B5. Then run Refresh.";
                        // the fill colours of the sheet, the most used first: "FFFF99 x12 (inputs); DDEBF7 x30"
                        string fills = string.Join("; ", harvest.Fills.Where(f => f[0] == hid && Same(f[1], sh)).Where(f => f[3] != "0" || f[5] == "Y")
                            .Select(f => f[2] + " x" + f[3] + (f[5] == "Y" ? " (inputs)" : "")).Take(8).ToArray());
                        sheetRows.Add(Row("File", V(h, "File"), "Sheet", sh, "Inputs", I(nIn), "Results", I(nOut), "On tab", string.Join(", ", own.Concat(carried).Distinct(StringComparer.OrdinalIgnoreCase).ToArray()), "Fills found", fills, "Says", says));
                    }
                }

            // the templates of the saved workbook that were not found again: kept as they were, tab and all
            foreach (var was in oldTemplates)
            {
                string name = V(was, "Template");
                if (name.Length == 0 || found.Contains(name)) continue;
                found.Add(name);
                templates.Add(Strip(was));
                // (Template Cells also holds the cells left out of the template's inputs, with no column name, for a
                // refresh to compare: they are carried with the rest and are no column of the tab. 2026-12-09: Setup
                // made a column of each, and the writer stopped on a table heading that was blank)
                var kept = oldCells.Where(x => Same(V(x, "Template"), name)).Select(Strip).ToList();
                cells.AddRange(kept);
                var cols = kept.Where(x => V(x, "Kind") != LeftKind).ToList();
                outputs.AddRange(oldOuts.Where(x => Same(V(x, "Template"), name)).Select(Strip));
                schedules.Add(Schedule(name, V(was, "File"), V(was, "Sheet"), cols, schedules.Count + 1, V(was, "Load table at").Length > 0, CarryOf(oldTabOf(name), V(was, "File"), V(was, "Sheet")), notes,
                    old == null ? null : oldLib.Where(x => Same(V(x, "Template"), name)).Select(x => V(x, "Connection"))));
                if (harvest != null) notes.Add("template " + name + ": " + V(was, "File") + ", sheet " + V(was, "Sheet") + ", was not found in the templates folder; its tab is kept as it was. To take it out of the workbook for good, delete its row on " + TemplatesTab + " and run Refresh");
            }
            RetireGone(harvest, old, found, oldCells, oldOuts, oldLib, oldTabOf, notes);
            // a result row that names no template the workbook ever had is the engineer's: kept
            outputs.AddRange(oldOuts.Where(x => !found.Contains(V(x, "Template")) && !_retired.Contains(V(x, "Template"))).Select(Strip));

            var beams = new List<Dictionary<string, string>>();
            sheets.Add(BeamEndsSheet(pkg, old, oldModel, schedules, beams, notes));

            sheets.Add(ConnectionsSheet(oldLib));

            // ---- a tab of beam ends for each template whose load table has columns typed per beam end: a row for every
            // beam end that calls one of its marks (2 Beam ends and 1 Connections as they were saved), what was typed
            // kept by beam and end
            int ek = 0;
            foreach (var t in templates)
            {
                List<string> typed = TypedFields(V(t, "Load table columns"));
                string tname = V(t, "Template");
                if (typed.Count == 0 || !schedules.Any(x => Same(x.Name, tname))) { t["Beam ends tab"] = ""; continue; }
                // (the tab of beam ends is named after the template, and follows it when the template is renamed: what
                // was typed is read from the tab as the saved workbook names it)
                Dictionary<string, string> saved = oldTemplates.FirstOrDefault(x => Same(V(x, "Template"), tname));
                string tab = TabName((tname.Length > 26 ? tname.Substring(0, 26).Trim() : tname) + " ends", names);
                XSheet was = old == null ? null : (saved != null && V(saved, "Beam ends tab").Length > 0 ? old.Sheet(V(saved, "Beam ends tab")) : null) ?? old.Sheet(tab);
                t["Beam ends tab"] = tab;
                if (was != null && !Same(was.Name, tab)) _renamed.Add(was.Name);
                // (a row is a beam end and one connection of this template at it: an end with two of them has two rows.
                // What was typed is kept by beam, end and connection; a row whose connection has since been changed for
                // another of this template is kept by its beam end, as when an end had one row)
                var kept = OldTab(old, was == null ? tab : was.Name).Where(r => V(r, "Beam").Length > 0).ToList();
                var marks = new HashSet<string>(oldLib.Where(x => Same(V(x, "Template"), tname)).Select(x => V(x, "Connection")).Where(x => x.Length > 0), StringComparer.OrdinalIgnoreCase);
                var erows = new List<Dictionary<string, string>>();
                var listed = new HashSet<Dictionary<string, string>>();
                foreach (var b in beams)
                    foreach (string e in new[] { "I", "J" })
                    {
                        List<string> mine = ConnsAt(b, e).Select(x => x.Value).Where(m => marks.Contains(m)).Distinct(StringComparer.OrdinalIgnoreCase).ToList();
                        foreach (string mark in mine)
                        {
                            var row = Row("Beam", V(b, "Beam ID"), "End", e, "Node", V(b, "Node " + e), "Connection", mark);
                            Dictionary<string, string> had = EndRow(kept, V(b, "Beam ID"), e, mark, mine, listed);
                            foreach (string f in typed) row[f] = had == null ? "" : V(had, f);
                            erows.Add(row);
                            if (had != null) listed.Add(had);
                        }
                    }
                // (a saved row of a beam end that no longer calls a connection of this template goes with it: said,
                // with what it held, where it held something)
                foreach (var gone in kept)
                {
                    if (listed.Contains(gone)) continue;
                    var kv = new KeyValuePair<string, Dictionary<string, string>>("", gone);
                    var held = typed.Where(f => V(kv.Value, f).Length > 0).Select(f => f + " = " + V(kv.Value, f)).ToList();
                    if (held.Count > 0)
                        notes.Add("tab " + tab + ": beam " + V(kv.Value, "Beam") + ", end " + V(kv.Value, "End") + " does not call a connection of this template now: its row is gone, with what it held (" + string.Join(", ", held.Take(6).ToArray()) + (held.Count > 6 ? " ..." : "") + ")");
                }
                ek++;
                var ecols = EndCols.Concat(typed).ToArray();
                XOutSheet es = WorkbookTables.Sheet(tab, "tblEnds" + I(ek), ecols, erows,
                    "The values of template " + tname + " that differ from one beam end to the next: one row per beam end that calls one of its connections. Refresh lists the beam ends again from 2 Beam ends and keeps what is typed here. A blank cell leaves the template's cell empty.",
                    c => (c == "Beam" || c == "End") ? ColumnKind.Key : (c == "Node" || c == "Connection") ? ColumnKind.Reference : ColumnKind.Input);
                foreach (string c in new[] { "Beam", "Node" }) WorkbookTables.Numbers(es, Array.IndexOf(ecols, c), "0");
                es.FreezeCols = 2;
                // (a column of the template's table whose cells have a drop-down keeps it here)
                for (int c = EndCols.Length; c < ecols.Length; c++)
                {
                    var from = cells.FirstOrDefault(x => Same(V(x, "Template"), tname) && V(x, "Kind") == LoadKind && Same(LoadTable.Typed(V(x, "Column")).Trim('[', ']', ' '), ecols[c]));
                    string list = from == null ? null : ListFormula(V(from, "ListValues"), tname + ": " + ecols[c]);
                    if (list != null) Validate(es, Xlsx.ColName(c) + "3:" + Xlsx.ColName(c) + "2000", list, false);
                }
                for (int c = 0; c < ecols.Length; c++)
                    Hints.Column(es, c, 1, 2, ecols[c], c < EndCols.Length
                        ? "The beam end this row is for, and its connection, as 2 Beam ends has them. Written by the tool: Refresh lists the beam ends again."
                        : "The value of '" + ecols[c] + "' for this beam end: it goes on this beam end's rows of the template's table. Blank = the cell is left empty.");
                Needs.Ends(es, EndCols.Length, ecols.Length - 1);
                int at = schedules.FindIndex(x => Same(x.Name, tname));
                schedules.Insert(at < 0 ? schedules.Count : at + 1, es);
            }

            // a column of a load table turned to "Typed per beam end" waits for the refresh that gives it its column on
            // the tab of beam ends (cs/Needs.cs): said on its Source cell
            foreach (var t in templates)
            {
                string tname = V(t, "Template");
                XOutSheet sch = schedules.FirstOrDefault(x => Same(x.Name, tname));
                if (sch == null) continue;
                string ends = V(t, "Beam ends tab").Length > 0 ? V(t, "Beam ends tab") : TabName((tname.Length > 26 ? tname.Substring(0, 26).Trim() : tname) + " ends", names);
                object[] head = sch.Rows[HeaderRow];
                foreach (var c in cells.Where(x => Same(V(x, "Template"), tname) && V(x, "Kind") == LoadKind))
                    for (int k = 1; k < head.Length; k++)
                        if (Shown(head, k) == V(c, "Column")) { Needs.PerEnd(sch, k, V(c, "Column"), LoadTable.Typed(V(c, "Column")).Trim('[', ']', ' '), ends); break; }
            }

            // ---- Templates
            XOutSheet tt = WorkbookTables.Sheet(TemplatesTab, "tblConfigTemplates", TemplateCols, templates,
                "One row per calc template (a tab of a template workbook), each with a schedule tab of the same name (in a library of more than 20, the tab is made when a connection on 1 Connections uses the template: add the connection, then run Refresh). Loads: Envelope (the largest and smallest of each force with what acts with it) or All cases. Basis: LRFD or ASD when the template takes only one. Sign map: a row of Setup Sign maps (IDENTITY = the member end's forces as they are). Forces: Member end forces (of the beam end the connection sits at), or Support reaction (the reaction at that beam end's joint, in the same axes: for an anchorage where more than the column lands on the base; the joint must be a support, with its reactions printed for the cases in use). Load table at: the first cell of the template's table of load rows (blank = none); its columns in order (Beam, Node, LC, LC title, Fx to Mz, Section, Connection, Mark, or - for a column to leave alone); how many rows it holds; the units it takes. Where the template's tab shows the table's columns (the last ones on it), what fills a column and its unit are changed on that tab, in its Source and Unit rows: 'Load table columns' and the two units here are then written by the tool. Input cells / Result cells: only when the columns found for the template are not the ones you want: list its input cells and result cells yourself (B4, B6:B9, Sheet2!C3; 'table B5:C12' for a block typed as one table; 'Anchors = table B5:C12' to name the column; start with the word also to add the cells to the ones found instead of replacing them), then run Refresh. A cell given here is an address: when rows are put into the template or taken out, a refresh follows the label that was beside the cell and corrects the address, and says so. Where it cannot tell where the cell went (the label is gone, or stands in two places) it puts a " + ParkMark + " before the entry and does not use it; check then stops the template's calcs: look at the template, correct the address if the cell has moved, and take the " + ParkMark + " away. The same holds for Left out cells.",
                c => c == "Template" ? ColumnKind.Key : (c == "ID" || c == "File" || c == "Sheet" || c == "Sha256") ? ColumnKind.Reference : ColumnKind.Input);
            tt.Width(Array.IndexOf(TemplateCols, "Load table columns"), 48);
            tt.Width(Array.IndexOf(TemplateCols, "Input cells"), 40); tt.Width(Array.IndexOf(TemplateCols, "Result cells"), 30); tt.Width(Array.IndexOf(TemplateCols, "Left out cells"), 26);
            WorkbookTables.Numbers(tt, Array.IndexOf(TemplateCols, "Max rows"), "0");
            WorkbookTables.Text(tt, Array.IndexOf(TemplateCols, "Input cells")); WorkbookTables.Text(tt, Array.IndexOf(TemplateCols, "Result cells")); WorkbookTables.Text(tt, Array.IndexOf(TemplateCols, "Left out cells"));
            int tn = 2 + Math.Max(templates.Count, 1);
            string lcol = Xlsx.ColName(Array.IndexOf(TemplateCols, "Loads")), bcol = Xlsx.ColName(Array.IndexOf(TemplateCols, LoadSetsCol));
            Validate(tt, lcol + "3:" + lcol + tn, "\"Envelope,All cases," + LargestRow + "," + ExtremeRows + "\"", true);
            // (the set names in the workbook, to pick one from; a cell takes any names, several with commas)
            string setList = SetList(templates, oldCases);
            Validate(tt, bcol + "3:" + bcol + tn, setList, false);
            string mcol = Xlsx.ColName(Array.IndexOf(TemplateCols, "Makes a model"));
            Validate(tt, mcol + "3:" + mcol + tn, "\"Y\"", false);
            string fc = Xlsx.ColName(Array.IndexOf(TemplateCols, "Forces"));
            Validate(tt, fc + "3:" + fc + tn, "\"" + EndForces + "," + SupportReaction + "\"", true);
            tt.Width(Array.IndexOf(TemplateCols, "Forces"), 20);
            Hints.Table(tt, "tblConfigTemplates", TemplateCols);
            Fold(tt, TemplateCols, TemplateAdvanced, true);
            Fold(tt, TemplateCols, TemplateWhere, true);
            // Where a template's own tab shows its load table, the table's columns and units on this tab are written by
            // the tool: shown as such. Where the table is said only here, those cells are the engineer's, and needed.
            int tcAt = Array.IndexOf(TemplateCols, "Load table at"), tcCols = Array.IndexOf(TemplateCols, "Load table columns"), tcFu = Array.IndexOf(TemplateCols, "Force unit"), tcMu = Array.IndexOf(TemplateCols, "Moment unit");
            var echo = new XStyle(); echo.Fill = Palette.Muted[0]; echo.Color = Palette.Muted[1]; echo.Border = true;
            var saidHere = new List<int>();
            for (int i = 0; i < templates.Count; i++)
            {
                string tn1 = V(templates[i], "Template");
                if (!schedules.Any(x => Same(x.Name, tn1))) continue;       // no tab yet: asked for when it is made
                if (cells.Any(x => Same(V(x, "Template"), tn1) && V(x, "Kind") == LoadKind))
                    foreach (int c in new[] { tcCols, tcFu, tcMu }) tt.Rows[2 + i][c] = new XCell(V(templates[i], TemplateCols[c]), echo);
                else saidHere.Add(2 + i);
            }
            Needs.Templates(tt, tcAt, tcCols, Array.IndexOf(TemplateCols, "Max rows"), tcFu, tcMu, saidHere);
            sheets.Add(tt);

            // ---- Models: the STAAD models that are written from filled-in copies, a row per mark whose template
            // makes a model. The tab is only there when a template does. It says where each model is saved, under
            // the name of its filled-in copy (Models.cs); the state of the files is in the summary, which every run
            // writes. Nothing on the tab is read back.
            var makers = templates.Where(x => V(x, "Makes a model").StartsWith("Y", StringComparison.OrdinalIgnoreCase)).ToList();
            if (makers.Count > 0)
            {
                // the revision is the model's name: the package's folder, named for the .anl
                string rev = pkg == null ? "" : Path.GetFileName((pkg.Folder ?? "").TrimEnd('\\', '/'));
                if (rev.Length == 0 && pkg != null) rev = Path.GetFileNameWithoutExtension(pkg.Source ?? "");
                string under = CalcRunner.FilledFolder + "\\";
                var mrows = new List<Dictionary<string, string>>();
                var paths = new List<string[]>();       // per row: the copy and the model, from the workbook's folder ("" none)
                foreach (var m in oldLib)
                {
                    string mark = V(m, "Connection");
                    var maker = makers.FirstOrDefault(x => Same(V(x, "Template"), V(m, "Template")));
                    if (mark.Length == 0 || maker == null) continue;
                    var row = Row("Connection", mark, "Template", V(maker, "Template"));
                    if (rev.Length == 0) { row["Note"] = "No model is read yet (Run all reads it): the names are given once it is"; paths.Add(new[] { "", "" }); }
                    else if (V(maker, "Load table at").Length == 0)
                    {
                        row["Note"] = "This template has no table of load rows: it gives a calc, and a model, for each beam end that calls the connection. The summary's Models tab lists each";
                        row["Folder"] = Models.Folder;
                        paths.Add(new[] { "", "" });
                    }
                    else
                    {
                        string name = Models.FileBase(V(maker, "Template"), mark, mark, 1);
                        row["Filled-in copy"] = name + Path.GetExtension(V(maker, "File")).ToLowerInvariant();
                        row["Save the model as"] = name + ".std";
                        row["Folder"] = Models.Folder;
                        paths.Add(new[] { under + row["Filled-in copy"], under + Models.Folder + "\\" + row["Save the model as"] });
                    }
                    mrows.Add(row);
                }
                XOutSheet md = WorkbookTables.Sheet(ModelsTab, "tblModels", ModelsCols, mrows,
                    "The STAAD models of this project: one for each connection whose template makes a model ('Makes a model' = Y on " + TemplatesTab + "). After the calcs have run (Run all): open the connection's filled-in copy, run its macro, and save the model under the name given here, in the folder " + Models.Folder + " (the full path can be pasted into the macro's save box). Run all says which models wait, and the summary's Models tab lists them. Written again by every Refresh: a connection added since is listed at the next one. Nothing here is read back.",
                    c => c == "Connection" ? ColumnKind.Key : ColumnKind.Reference);
                var link = new XStyle(); link.Underline = true; link.Color = "FF0563C1"; link.Border = true;
                int cCopy = Array.IndexOf(ModelsCols, "Filled-in copy"), cPath = Array.IndexOf(ModelsCols, "Full path to paste"), cDir = Array.IndexOf(ModelsCols, "Folder");
                for (int i = 0; i < mrows.Count; i++)
                {
                    if (rev.Length > 0) md.Rows[2 + i][cDir] = new XCell(new XFormula("HYPERLINK(" + Palette.Q(under + Models.Folder) + "," + Palette.Q(Models.Folder) + ")", Models.Folder), link);
                    if (paths[i][0].Length == 0) continue;
                    md.Rows[2 + i][cCopy] = new XCell(new XFormula("HYPERLINK(" + Palette.Q(paths[i][0]) + "," + Palette.Q(V(mrows[i], "Filled-in copy")) + ")", V(mrows[i], "Filled-in copy")), link);
                    // the workbook's own folder, then the model's place below it (a workbook not saved yet: as it is)
                    md.Rows[2 + i][cPath] = new XCell(new XFormula("IFERROR(LEFT(CELL(\"filename\",$A$1),FIND(\"[\",CELL(\"filename\",$A$1))-1)&" + Palette.Q(paths[i][1]) + "," + Palette.Q(paths[i][1]) + ")", paths[i][1]), Palette.Data(ColumnKind.Reference));
                }
                md.Width(0, 22); md.Width(1, 34); md.Width(cCopy, 44); md.Width(Array.IndexOf(ModelsCols, "Save the model as"), 44); md.Width(cPath, 70); md.Width(cDir, 14); md.Width(Array.IndexOf(ModelsCols, "Note"), 60);
                Hints.Table(md, "tblModels", ModelsCols);
                Fold(md, ModelsCols, ModelsFolded, !manualModels);
                sheets.Insert(sheets.FindIndex(x => x.Name == ConnectionLib) + 1, md);
            }

            // ---- Template Sheets: every sheet of every template workbook, and the tab that holds its inputs
            if (harvest == null) sheetRows.AddRange(OldTab(old, SheetsTab).Select(Strip));
            XOutSheet ts = WorkbookTables.Sheet(SheetsTab, "tblTemplateSheets", SheetCols, sheetRows,
                "Every sheet of every template workbook, and what the tool made of it. Written again by every Refresh; nothing here is read back. A sheet that needs an input and has nothing in 'On tab' was not picked up: its row says what to do.",
                c => (c == "File" || c == "Sheet") ? ColumnKind.Key : ColumnKind.Reference);
            foreach (string c in new[] { "Inputs", "Results" }) WorkbookTables.Numbers(ts, Array.IndexOf(SheetCols, c), "0");
            ts.Width(Array.IndexOf(SheetCols, "Says"), 90);
            Hints.Table(ts, "tblTemplateSheets", SheetCols);
            sheets.Add(ts);

            // ---- a project's workbook shows the tabs of the templates in use; the others are in it, hidden
            if (project)
            {
                // (a row with a name and nothing else, as a refresh writes it for a connection new on 1 Connections, is
                // no row yet: its tab is shown for it to be filled)
                Dictionary<string, string> use = InUse(oldLib, beams, tname =>
                {
                    XOutSheet sch = schedules.FirstOrDefault(x => Same(x.Name, tname));
                    return sch == null ? null : Enumerable.Range(FirstMarkRow, Math.Max(0, sch.Rows.Count - FirstMarkRow))
                        .Where(r => sch.Rows[r] != null && Enumerable.Range(1, Math.Max(0, sch.Rows[r].Length - 1)).Any(k => Shown(sch.Rows[r], k).Length > 0))
                        .Select(r => Shown(sch.Rows[r], 0)).Where(x => x.Length > 0);
                });
                foreach (var t in templates)
                {
                    string tname = V(t, "Template"), ends = V(t, "Beam ends tab");
                    if (tname.Length == 0 || use.ContainsKey(tname)) continue;
                    foreach (XOutSheet sch in schedules.Where(x => Same(x.Name, tname) || (ends.Length > 0 && Same(x.Name, ends)))) sch.Hidden = true;
                }
            }
            sheets.AddRange(schedules);

            // ---- Template Cells, Outputs, Setup Sign maps, 3 Load cases
            // (each row says its template's file too: a tab's name is an ID and a short name)
            var fileOf = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            foreach (var t in templates) fileOf[V(t, "Template")] = V(t, "File");
            foreach (var r in cells.Concat(outputs)) { string f; r["File"] = fileOf.TryGetValue(V(r, "Template"), out f) ? f : ""; }
            XOutSheet tc = WorkbookTables.Sheet(CellsTab, "tblTemplateCells", CellCols, cells,
                "Where each schedule column goes in its template, as harvest found it or as the Setup Templates tab gives it. For reference: the tool reads this tab, so leave it as it is.",
                c => (c == "Template" || c == "Column") ? ColumnKind.Key : ColumnKind.Reference);
            Hints.Table(tc, "tblTemplateCells", CellCols);
            sheets.Add(tc);
            XOutSheet os = WorkbookTables.Sheet(OutputsTab, "tblConfigOutputs", OutputCols, outputs,
                "What is read back from each template. Use = Y on the results you want. Check: the summary column it goes in (several results may share one: the largest counts). Kind: dcr (a ratio, judged against the DCR limit), status (OK / NG), health (a flag that must equal Expect), value (reported as it is). Per row = Y for a result beside a load table (one per row; give its first cell). A result harvest did not find can be added as a row below.",
                c => c == "Template" ? ColumnKind.Key : (c == "Use" || c == "Check" || c == "Kind" || c == "Expect" || c == "Per row") ? ColumnKind.Input : ColumnKind.Reference);
            int on = 2 + Math.Max(outputs.Count, 1);
            Validate(os, "B3:B" + (on + 200), "\"Y,N\"", true);
            Validate(os, "D3:D" + (on + 200), "\"" + string.Join(",", LibrarySchema.OutputKinds) + "\"", true);
            Validate(os, "F3:F" + (on + 200), "\"Y,N\"", true);
            Hints.Table(os, "tblConfigOutputs", OutputCols);
            Fold(os, OutputCols, OutputFolded, true);
            Needs.Outputs(os, Array.IndexOf(OutputCols, "Use"), Array.IndexOf(OutputCols, "Kind"), Array.IndexOf(OutputCols, "Expect"));
            sheets.Add(os);
            XOutSheet sm = WorkbookTables.Sheet(SignMaps, "tblSignMaps", LibrarySchema.FrameColumns, oldMaps.Select(Strip).ToList(),
                "Only when a template's axes differ from the member end's. A member end's forces are in its own axes: x along the member away from the joint, y the member's local y, z = x cross y, STAAD's sign. A row says which of them each template force is, e.g. Fx = +Fz. Action on_connection reverses all six. Confirmed = Y once checked by hand. The Fx to Mz cells are formatted as text, so -Fz stays as typed.",
                c => c == "Frame" ? ColumnKind.Key : ColumnKind.Input);
            Palette.TypedKeyColumn(sm, 0, 2);
            for (int k = 1; k <= 6; k++) WorkbookTables.Text(sm, k);
            // drop-downs that take any value: what is typed already stays as it is
            foreach (string[] pick in new[] { new[] { "Mirror", "Y,N" }, new[] { "Action", "on_member,on_connection" }, new[] { "Confirmed", "Y,N" } })
            {
                string col = Xlsx.ColName(Array.IndexOf(LibrarySchema.FrameColumns, pick[0]));
                Validate(sm, col + "3:" + col + "2000", "\"" + pick[1] + "\"", false);
            }
            Hints.Table(sm, "tblSignMaps", LibrarySchema.FrameColumns);
            sheets.Add(sm);
            var cases = new List<Dictionary<string, string>>();
            sheets.Add(CasesSheet(pkg, old, oldCases, cases, notes, setList));
            if (_lists.Count > 0) sheets.Add(ListsSheet());
            // ---- a template's tab: its set-up rows (Source, Unit, Template value) and the columns of its table that the
            // tool fills are folded where the template is set up elsewhere (a project made from a master)
            bool setUpHere = !project || setupShown;
            foreach (var t in templates)
            {
                string tname = V(t, "Template");
                XOutSheet sch = schedules.FirstOrDefault(x => Same(x.Name, tname));
                if (sch == null || sch.Rows.Count <= HeaderRow) continue;
                sch.GroupRows(SourceRow, ValueRow, !setUpHere);
                var loadHeads = new HashSet<string>(cells.Where(x => Same(V(x, "Template"), tname) && V(x, "Kind") == LoadKind).Select(x => V(x, "Column")), Xlsx.Headings);
                object[] head = sch.Rows[HeaderRow];
                for (int a = 1; a < head.Length; a++)
                {
                    if (!loadHeads.Contains(Shown(head, a))) continue;
                    int b = a;
                    while (b + 1 < head.Length && loadHeads.Contains(Shown(head, b + 1))) b++;
                    sch.GroupCols(a, b, !setUpHere);
                    a = b;
                }
            }
            List<XOutSheet> sorted = ByRole(sheets, schedules, project, setupShown, project || pkg != null || beams.Count > 0 || cases.Count > 0);
            // (the Help tab lists the tabs in their order, and sits after the last tab that is the engineer's to read)
            int toolAt = sorted.FindIndex(x => Same(x.Name, SheetsTab) || Same(x.Name, CellsTab) || Same(x.Name, ListsTab));
            sorted.Insert(toolAt < 0 ? sorted.Count : toolAt, HelpSheet(sorted, schedules, templates));
            return sorted;
        }

        // ================================================================= parts of Sheets that stand on their own
        // (lifted out of it on 2026-12-09, with nothing changed: it was 960 lines)

        // ---- a template that is retired (2026-12-09: there was no way to take one out). Its file is no longer
        // in the templates folder and the engineer deleted its row on Setup Templates: its tab, its result rows
        // and what the tool keeps of its cells are left out of the workbook, and that is said. The copy of the
        // workbook from before the refresh holds them. (With its file still in the folder it is read as new.)
        static void RetireGone(HarvestResult harvest, XWorkbook old, HashSet<string> found, List<Dictionary<string, string>> oldCells, List<Dictionary<string, string>> oldOuts,
            List<Dictionary<string, string>> oldLib, Func<string, XSheet> oldTabOf, List<string> notes)
        {
            if (harvest != null && old != null)
                foreach (string gone in oldCells.Select(x => V(x, "Template")).Concat(oldOuts.Select(x => V(x, "Template"))).Where(x => x.Length > 0).Distinct(StringComparer.OrdinalIgnoreCase).ToList())
                {
                    if (found.Contains(gone) || _renamed.Contains(gone) || oldTabOf(gone) == null) continue;
                    _retired.Add(gone);
                    int nres = oldOuts.Count(x => Same(V(x, "Template"), gone));
                    var still = oldLib.Where(x => Same(V(x, "Template"), gone) && V(x, "Connection").Length > 0).Select(x => V(x, "Connection")).ToList();
                    notes.Add("template " + gone + " is retired: it has no row on " + TemplatesTab + " and its file is not in the templates folder. Its tab" + (nres > 0 ? " and its " + I(nres) + " row(s) on " + OutputsTab : "") +
                        " are left out of the workbook; the copy from before this refresh holds them" +
                        (still.Count > 0 ? ". Connection " + string.Join(", ", still.Take(8).ToArray()) + (still.Count > 8 ? " ..." : "") + " still name" + (still.Count == 1 ? "s" : "") + " it on " + ConnectionLib + ": give " + (still.Count == 1 ? "it" : "them") + " another template, or clear the row" : ""));
                }
        }

        // ---- 2 Beam ends: a row a beam of the model, with what was chosen and typed for it kept by its number; a saved
        // row that is no beam of the model is kept at the end while it holds a connection. beams: the rows, for the caller.
        static XOutSheet BeamEndsSheet(AnalysisPackage pkg, XWorkbook old, List<Dictionary<string, string>> oldModel, List<XOutSheet> schedules, List<Dictionary<string, string>> beams, List<string> notes)
        {
            var oldBeam = new Dictionary<string, Dictionary<string, string>>(StringComparer.OrdinalIgnoreCase);
            foreach (var b in oldModel) if (V(b, "Beam ID").Length > 0 && !oldBeam.ContainsKey(V(b, "Beam ID"))) oldBeam[V(b, "Beam ID")] = b;
            if (pkg != null)
            {
                var added = new List<string>();
                var usedRows = new HashSet<Dictionary<string, string>>();       // the saved rows that are a beam of the model
                foreach (PkgMember m in pkg.Members.Values.OrderBy(x => x.Id))
                {
                    PkgEnd a = pkg.End(m.NodeA, m.Id, "A"), b = pkg.End(m.NodeB, m.Id, "B");
                    int fa = a == null ? 0 : Register.GuessSupport(pkg, a), fb = b == null ? 0 : Register.GuessSupport(pkg, b);
                    var row = Row("Beam ID", I(m.Id), "Node I", I(m.NodeA), "Node J", I(m.NodeB), "Section", m.Section, "Shape", m.Family,
                        "Frames into I", fa == 0 ? "" : I(fa), "Frames into J", fb == 0 ? "" : I(fb));
                    Dictionary<string, string> was;
                    if (oldBeam.TryGetValue(I(m.Id), out was))
                    {
                        usedRows.Add(was);
                        foreach (var kv in was) if (kv.Key != "__row" && !ModelFixed.Any(c => Same(c, kv.Key))) row[kv.Key] = (kv.Value ?? "").Trim();
                    }
                    else if (old != null) added.Add(I(m.Id));
                    beams.Add(row);
                }
                if (added.Count > 0) notes.Add(added.Count + " beam(s) of the model are new on 2 Beam ends: " + string.Join(", ", added.Take(15).ToArray()) + (added.Count > 15 ? " ..." : ""));
                // A saved row that is no beam of the model (its number was typed over, the model was renumbered, the beam
                // was taken out), or a second row of one. While it holds a connection it is kept, at the end of the
                // tab: a connection is never dropped with its row. Check stops on it (not in the model; two rows) until
                // the connection has been given to the right beam or the row cleared. A row with no connection goes,
                // and what else it held is said.
                foreach (var b in oldModel)
                {
                    if (usedRows.Contains(b)) continue;
                    string idText = V(b, "Beam ID");
                    var typedHere = b.Where(kv => kv.Key != "__row" && (kv.Value ?? "").Trim().Length > 0 && !ModelFixed.Any(c => Same(c, kv.Key)) && !Same(kv.Key, "Frames into I") && !Same(kv.Key, "Frames into J")).ToList();
                    int id;
                    bool number = int.TryParse(idText, NumberStyles.Integer, Inv, out id);
                    if (ConnCount(b) == 0)
                    {
                        if (typedHere.Count > 0)
                            notes.Add((number ? "beam " + id : "a row of " + ModelConfig + " with no beam number (" + idText + ")") + (number && pkg.Members.ContainsKey(id) ? " had a second row on " + ModelConfig : " is no longer in the model") +
                                ": the row had no connection and is dropped, with what it held (" + string.Join(", ", typedHere.Take(4).Select(kv => kv.Key + " = " + kv.Value.Trim()).ToArray()) + ")");
                        else if (number && !pkg.Members.ContainsKey(id)) notes.Add("beam " + id + " is no longer in the model: its row, which had no connection, is dropped");
                        continue;
                    }
                    var ghost = Row("Beam ID", idText);
                    foreach (var kv in typedHere) ghost[kv.Key] = kv.Value.Trim();
                    beams.Add(ghost);
                    string had = string.Join(", ", new[] { "I", "J" }.SelectMany(e => ConnsAt(b, e).Select(x => x.Value + " at end " + e)).ToArray());
                    string holds = had.Length > 0 ? "with " + had : "with what was typed on it";
                    if (number && pkg.Members.ContainsKey(id))
                        notes.Add("beam " + id + " has a second row on " + ModelConfig + ": it is kept at the end of the tab, " + holds + ". Keep one of the two rows and clear the other");
                    else
                        notes.Add((idText.Length == 0 ? "a row of " + ModelConfig + " with no beam number" : "beam " + idText + " is not a beam of the model (its number typed over, the model renumbered, or the beam taken out)") +
                            ": its row is kept at the end of " + ModelConfig + ", " + holds + ". Give that to the right beam, then clear the row");
                }
            }
            else beams.AddRange(oldModel.Select(Strip));
            XOutSheet mc = WorkbookTables.Sheet(ModelConfig, "tblModelConfig", ModelCols, beams,
                "One row per beam of the model. Choose the connection at each end (a name from 1 Connections; blank = no calc there). A second or third connection at the same end: the columns behind the + after Connection J. Frames into: the member that end connects to (a first guess; correct it).",
                c => c == "Beam ID" ? ColumnKind.Key : (c == "Node I" || c == "Node J" || c == "Section" || c == "Shape") ? ColumnKind.Reference : ColumnKind.Input);
            foreach (string c in new[] { "Beam ID", "Node I", "Node J", "Frames into I", "Frames into J" }) WorkbookTables.Numbers(mc, Array.IndexOf(ModelCols, c), "0");
            int last = 2 + Math.Max(beams.Count, 1) + 2000;
            int lastConn = Array.IndexOf(ModelCols, ModelMore[ModelMore.Length - 1]);
            Validate(mc, Xlsx.ColName(Array.IndexOf(ModelCols, "Connection I")) + "3:" + Xlsx.ColName(lastConn) + last, "'" + ConnectionLib + "'!$A$3:$A$2000", true);
            // the nodes, the shape and the framed-into members are folded: open where a template reads the framed-into member
            bool into = schedules.Any(x => x.Rows.Count > SourceRow && x.Rows[SourceRow] != null && Enumerable.Range(0, x.Rows[SourceRow].Length).Any(k => Shown(x.Rows[SourceRow], k).StartsWith("Framed-into", StringComparison.OrdinalIgnoreCase)));
            Fold(mc, ModelCols, ModelFolded, !into);
            // the second and third connection of an end are folded: open once one of them is used
            Fold(mc, ModelCols, ModelMore, !beams.Any(b => ModelMore.Any(c => V(b, c).Length > 0)));
            Hints.Table(mc, "tblModelConfig", ModelCols);
            Needs.ModelConfig(mc, Array.IndexOf(ModelCols, "Connection I"), lastConn, pkg == null ? -1 : Array.IndexOf(ModelCols, "Node I"));
            return mc;
        }

        // ---- 1 Connections: the names the engineer gives, each with its template
        // The rows are written in the order of their names (2026-12-29), a number inside a name by its size, so that
        // the list 2 Beam ends picks from has the connections of one kind together: names start with what is joined
        // (NamingCard). A row with no name yet comes last. The order the rows were typed in is not kept.
        static XOutSheet ConnectionsSheet(List<Dictionary<string, string>> oldLib)
        {
            List<Dictionary<string, string>> byName = oldLib.Select(Strip)
                .OrderBy(r => V(r, "Connection").Length == 0 ? 1 : 0).ThenBy(r => V(r, "Connection").ToUpperInvariant(), NaturalComparer.Instance).ToList();
            XOutSheet cl = WorkbookTables.Sheet(ConnectionLib, "tblConnectionLib", LibCols, byName,
                "One row per connection: a name of your own, and the template it uses. A connection is one template plus one row of values on that template's tab; two connections may share a template. Add rows below. "
                + "Name it by what is joined, the check, and which one (W-BP WLD F5: the Help tab has the codes). A refresh puts the rows in the order of their names. To rename a connection, type its new name under " + NewNameCol + ".",
                c => c == "Connection" ? ColumnKind.Key : ColumnKind.Input);
            Palette.TypedKeyColumn(cl, 0, 2);
            Validate(cl, "B3:B2000", "'" + TemplatesTab + "'!$A$3:$A$500", true);
            cl.Width(0, 22); cl.Width(1, 34); cl.Width(2, 60); cl.Width(3, 22);
            Hints.Table(cl, "tblConnectionLib", LibCols);
            Needs.ConnectionLib(cl);
            return cl;
        }

        // The names of the load sets in the workbook as a list to pick from: those the templates take, then those the
        // load cases are in; LRFD and ASD while there is none. (Excel takes 255 characters for such a list.)
        static string SetList(List<Dictionary<string, string>> templates, List<Dictionary<string, string>> cases)
        {
            var names = new List<string>();
            foreach (var r in templates.Concat(cases))
                foreach (string n in LoadSets.Of(V(r, LoadSetsCol)))
                    if (!names.Contains(n, StringComparer.OrdinalIgnoreCase) && n.IndexOf('"') < 0) names.Add(n);
            if (names.Count == 0) { names.Add("LRFD"); names.Add("ASD"); }
            var sb = new System.Text.StringBuilder();
            foreach (string n in names)
            {
                if (sb.Length + n.Length + 1 > 250) break;
                if (sb.Length > 0) sb.Append(',');
                sb.Append(n);
            }
            return "\"" + sb.ToString() + "\"";
        }

        // ---- 3 Load cases: the cases of the model, each with the Use and Load sets it had. cases: the rows, for the caller.
        static XOutSheet CasesSheet(AnalysisPackage pkg, XWorkbook old, List<Dictionary<string, string>> oldCases, List<Dictionary<string, string>> cases, List<string> notes, string setList)
        {
            if (pkg != null)
            {
                bool combos = pkg.Cases.Values.Any(c => c.HasForces && (c.Kind == "COMBINATION" || c.Kind == "REPEAT"));
                var newCases = new List<string>();
                foreach (PkgCase c in pkg.Cases.Values)
                {
                    var row = Row("LC", I(c.Id), "Title", c.Title, "Kind", c.Kind + (c.Method.Length > 0 ? " " + c.Method : ""),
                        "Use", c.HasForces && (!combos || c.Kind == "COMBINATION" || c.Kind == "REPEAT") ? "Y" : "N", LoadSetsCol, "");
                    Dictionary<string, string> was = oldCases.FirstOrDefault(x => V(x, "LC") == I(c.Id));
                    if (was != null) { foreach (var kv in was) if (kv.Key != "__row" && !CaseFixed.Any(k => Same(k, kv.Key))) row[kv.Key] = (kv.Value ?? "").Trim(); }
                    else if (old != null && old.Sheet(LoadCases) != null) newCases.Add(I(c.Id));
                    cases.Add(row);
                }
                if (newCases.Count > 0) notes.Add(newCases.Count + " load case(s) of the model are new on 3 Load cases (look at their Use): " + string.Join(", ", newCases.Take(20).ToArray()) + (newCases.Count > 20 ? " ..." : ""));
            }
            else cases.AddRange(oldCases.Select(Strip));
            XOutSheet lc = WorkbookTables.Sheet(LoadCases, "tblConfigCases", CaseCols, cases,
                "The load cases the calcs take: Use = Y. Load sets: the sets a case is in, by name (LRFD, Seismic); a template that names sets takes only the cases in one of them. SRSS and ABS combinations carry no real signs: think before using them where uplift or tension matters.",
                c => c == "LC" ? ColumnKind.Key : (c == "Use" || c == LoadSetsCol) ? ColumnKind.Input : ColumnKind.Reference);
            int cn = 2 + Math.Max(cases.Count, 1);
            WorkbookTables.Numbers(lc, 0, "0");
            Validate(lc, "D3:D" + cn, "\"Y,N\"", true);
            Validate(lc, "E3:E" + cn, setList, false);
            lc.FreezeCols = 2;      // the case and its title
            Hints.Table(lc, "tblConfigCases", CaseCols);
            Needs.LoadCases(lc, Array.IndexOf(CaseCols, "Use"));
            return lc;
        }

        // ================================================================= one line of help a tab; the rest on the Help tab

        // Each tab opens with one line that says what to do on it. What the tab said there at length is kept on the Help
        // tab, a row a tab, so nothing is lost; a cell's own note still shows when the cell is selected. The tool's own
        // tabs keep their text (they are hidden).
        static XOutSheet HelpSheet(List<XOutSheet> sheets, List<XOutSheet> schedules, List<Dictionary<string, string>> templates)
        {
            var rows = new List<Dictionary<string, string>>();
            foreach (XOutSheet s in sheets)
            {
                if (s.Rows.Count == 0 || s.Rows[0] == null || s.Rows[0].Length == 0) continue;
                string full = Shown(s.Rows[0], 0);
                string brief = Brief(s.Name, full, schedules, templates);
                if (brief == null || full.Length == 0) continue;
                rows.Add(Row("Tab", s.Name, "In short", brief, "In full", full));
                s.Rows[0][0] = new XCell(brief, Palette.Note());
                if (Same(s.Name, ConnectionLib)) rows.Add(Row("Tab", NamingTitle, "In short", NamingShort, "In full", NamingCard));
            }
            string[] cols = { "Tab", "In short", "In full" };
            XOutSheet h = WorkbookTables.Sheet(HelpTab, "tblHelp", cols, rows,
                "What each tab is for: the one line it opens with, and the same at length. On any tab, select a cell for a note on what it takes.",
                c => c == "Tab" ? ColumnKind.Key : ColumnKind.Reference);
            var wrap = Palette.Data(ColumnKind.Reference); wrap.Wrap = true; wrap.VAlign = "top";
            var key = Palette.Data(ColumnKind.Key); key.VAlign = "top";
            for (int r = 0; r < rows.Count; r++)
            {
                h.Rows[2 + r][0] = new XCell(V(rows[r], "Tab"), key);
                h.Rows[2 + r][1] = new XCell(V(rows[r], "In short"), wrap);
                h.Rows[2 + r][2] = new XCell(V(rows[r], "In full"), wrap);
            }
            h.Width(0, 30); h.Width(1, 70); h.Width(2, 150);
            Palette.OneHeader(h);
            return h;
        }

        // the one line a tab opens with (null: the tab keeps what it says)
        static string Brief(string name, string full, List<XOutSheet> schedules, List<Dictionary<string, string>> templates)
        {
            if (Same(name, ModelConfig)) return "Choose a connection at each beam end that needs a calc (Connection I, Connection J). Blank = no calc there. More than one at an end: the columns behind the +.";
            if (Same(name, ConnectionLib)) return "One row per connection: a name of your own (what is joined, the check, which one: W-BP WLD F5) and the template it uses. Then give it a row on that template's tab.";
            if (Same(name, LoadCases)) return "The load cases of the model. Use = Y for the ones that count. Load sets: the sets a case is in, for templates that take only some.";
            if (Same(name, TemplatesTab)) return "One row per calc template, set up once: how it takes its loads, which load sets, its units, whether it makes a STAAD model.";
            if (Same(name, OutputsTab)) return "What is read back from each template. Use = Y on the results to report.";
            if (Same(name, SignMaps)) return "How a template's force directions follow from the beam end's. IDENTITY leaves them as they are.";
            if (Same(name, ModelsTab)) return "The STAAD models written from these calcs: one per connection whose template makes a model.";
            if (!schedules.Any(x => Same(x.Name, name))) return null;
            if (!templates.Any(t => Same(V(t, "Template"), name)))
                return "One row per beam end that calls a connection of this template: what differs from one beam end to the next. A blank cell leaves the template's cell empty.";
            // (a tab with no input found says so, and what to do, first)
            const string none = "NO INPUT WAS FOUND";
            if (full.StartsWith(none, StringComparison.Ordinal))
            {
                int end = full.IndexOf("Then run Refresh.", StringComparison.Ordinal);
                return end < 0 ? full : full.Substring(0, end + "Then run Refresh.".Length);
            }
            return full.StartsWith("This template is a table of load rows", StringComparison.Ordinal)
                ? "One row per connection that uses this template. The tool writes a row of the template's table for each beam end that calls the connection: the table's own columns come last, and it fills them."
                : "One row per connection that uses this template. A blank cell keeps the template's own value.";
        }

        // the columns named, where they sit side by side on the tab, folded behind one + (closed: not shown until it is clicked)
        static void Fold(XOutSheet s, string[] columns, string[] folded, bool closed)
        {
            int first = Array.IndexOf(columns, folded[0]), lastCol = Array.IndexOf(columns, folded[folded.Length - 1]);
            if (first < 0 || lastCol - first != folded.Length - 1) return;
            s.GroupCols(first, lastCol, closed);
        }

        // ================================================================= the tabs by role

        public const string YoursTab = "FFD9A400";      // the colour of a tab the engineer fills in (a set-up tab is teal)

        // The tabs in the order a job is worked, coloured and shown by what they are for:
        //   yours     1 Connections, 2 Beam ends, 3 Load cases, the template tabs and their tabs of beam ends
        //   set-up    Templates, Outputs, Setup Sign maps: once per template. A project that is set up in a master holds
        //             them hidden (setupShown false)
        //   Models    a list for reference
        //   the tool's own   Template Sheets, Template Cells, Lists: always hidden (read by the tool, for troubleshooting)
        // A workbook with no model (a master) holds 2 Beam ends and 3 Load cases hidden: they are filled from a model.
        // A hidden tab is a full tab: kept, checked and used; in Excel, right-click a tab and choose Unhide.
        static List<XOutSheet> ByRole(List<XOutSheet> sheets, List<XOutSheet> schedules, bool project, bool setupShown, bool hasModel)
        {
            var order = new List<string> { ConnectionLib, ModelConfig, LoadCases, TemplatesTab, OutputsTab, SignMaps };
            order.AddRange(schedules.Select(x => x.Name));
            order.AddRange(new[] { ModelsTab, SheetsTab, CellsTab, ListsTab });
            var sorted = new List<XOutSheet>();
            foreach (string n in order)
            {
                XOutSheet s = sheets.FirstOrDefault(x => Same(x.Name, n));
                if (s != null && !sorted.Contains(s)) sorted.Add(s);
            }
            sorted.AddRange(sheets.Where(x => !sorted.Contains(x)));
            foreach (XOutSheet s in sorted)
            {
                bool setup = Same(s.Name, TemplatesTab) || Same(s.Name, OutputsTab) || Same(s.Name, SignMaps);
                // (Template Sheets is shown where the templates are set up: it says what became of each sheet, and why one has no tab)
                bool tool = (Same(s.Name, SheetsTab) && project) || Same(s.Name, CellsTab) || Same(s.Name, ListsTab);
                bool model = Same(s.Name, ModelConfig) || Same(s.Name, LoadCases);
                bool yours = Same(s.Name, ConnectionLib) || model || schedules.Contains(s);
                if (tool || (setup && project && !setupShown) || (model && !hasModel)) s.Hidden = true;
                if (setup) s.TabColor = Palette.Teal;
                else if (yours) s.TabColor = YoursTab;
                Palette.OneHeader(s);
            }
            return sorted;
        }

        // a tab of the saved workbook as rows by heading (none when there is no saved workbook, or no such tab)
        static List<Dictionary<string, string>> OldTab(XWorkbook old, string tab)
        {
            return old == null || old.Sheet(tab) == null ? new List<Dictionary<string, string>>() : Tab(old, tab, new ExpandResult());
        }

        // a template file, opened once (null when it is not there or cannot be read)
        static TemplateBook Book(Dictionary<string, TemplateBook> books, string templatesDir, string file)
        {
            TemplateBook b;
            if (books.TryGetValue(file, out b)) return b;
            b = null;
            if (!string.IsNullOrEmpty(templatesDir) && file.Length > 0)
            {
                string path = Path.Combine(templatesDir, file);
                if (File.Exists(path)) { try { b = TemplateBook.Open(path); } catch (Exception) { b = null; } }
            }
            books[file] = b;
            return b;
        }

        // "B4, B6:B9, Anchors!C3, Anchors = table Anchors!B5:C12": the cells an engineer gives for a template. Each
        // entry: the sheet, the reference (a cell; a range kept whole when it is a table), "table" or "", and the name
        // given before an = sign ("" when none: the cell's label names it). A range that is not a table is its cells,
        // row by row. null with a reason when an entry is not a cell or a range.
        public static List<string[]> ParseCells(string text, string defaultSheet, out string why)
        {
            why = "";
            var list = new List<string[]>();
            int parked = 0;
            foreach (string raw in (text ?? "").Split(new[] { ',', ';', '\n', '\r' }, StringSplitOptions.RemoveEmptyEntries))
            {
                string item = raw.Trim(), given = "";
                if (item.Length == 0) continue;
                if (item.StartsWith(ParkMark, StringComparison.Ordinal)) { parked++; continue; }      // set aside until the engineer has looked
                int eq = item.IndexOf('=');
                if (eq > 0) { given = item.Substring(0, eq).Trim(); item = item.Substring(eq + 1).Trim(); }
                bool table = Regex.IsMatch(item, @"\btable\b", RegexOptions.IgnoreCase);
                if (table) item = Regex.Replace(item, @"\(?\btable\b\)?", "", RegexOptions.IgnoreCase).Trim();
                Match m = Regex.Match(item, @"^(?:(?:'((?:[^']|'')+)'|([^'!]+))!)?\$?([A-Za-z]{1,3})\$?(\d+)(?::\$?([A-Za-z]{1,3})\$?(\d+))?$");
                int c0, r0, c1, r1;
                if (!m.Success || !Xlsx.ParseRef(m.Groups[3].Value + m.Groups[4].Value, out c0, out r0) || r0 < 0)
                { why = "'" + raw.Trim() + "' is not a cell or a range (write B4, B6:B9 or Sheet2!C3)"; return null; }
                string sheet = m.Groups[1].Success ? m.Groups[1].Value.Replace("''", "'") : (m.Groups[2].Success ? m.Groups[2].Value.Trim() : defaultSheet);
                c1 = c0; r1 = r0;
                if (m.Groups[5].Success && (!Xlsx.ParseRef(m.Groups[5].Value + m.Groups[6].Value, out c1, out r1) || r1 < r0 || c1 < c0))
                { why = "'" + raw.Trim() + "' is not a range from its top left cell to its bottom right"; return null; }
                if (table && (r1 > r0 || c1 > c0)) { list.Add(new[] { sheet, Xlsx.Ref(r0, c0) + ":" + Xlsx.Ref(r1, c1), "table", given }); continue; }
                if ((long)(r1 - r0 + 1) * (c1 - c0 + 1) > 500) { why = "'" + raw.Trim() + "' is more than 500 cells: a block of that size is a table (write 'table " + item + "')"; return null; }
                for (int r = r0; r <= r1; r++)
                    for (int c = c0; c <= c1; c++) list.Add(new[] { sheet, Xlsx.Ref(r, c), "", r1 > r0 || c1 > c0 ? "" : given });
            }
            if (list.Count == 0 && parked == 0) { why = "no cell is given"; return null; }
            return list;
        }

        // the entries of a list of cells that are set aside (marked with a ?), as typed without the mark
        public static List<string> Parked(string text)
        {
            Also(ref text);
            return (text ?? "").Split(new[] { ',', ';', '\n', '\r' }, StringSplitOptions.RemoveEmptyEntries).Select(x => x.Trim())
                .Where(x => x.StartsWith(ParkMark, StringComparison.Ordinal)).Select(x => x.Substring(ParkMark.Length).Trim()).ToList();
        }

        static string Flat(string s) { return Regex.Replace(s ?? "", @"\s+", " ").Trim(); }

        // What guards a cell given by hand: the cell of its label and the label, as harvest reads them. A cell that is
        // left out and has no label is guarded by what it holds itself (a line of instructions). null: no such cell.
        static string[] GuardOf(TemplateBook b, string id, TSheet s, string cell, bool leftOut)
        {
            int c, r;
            if (s == null || !Xlsx.ParseRef(cell.Split(':')[0], out c, out r)) return null;
            Dictionary<string, string> d = Harvest.InputAt(b, id, s, r, c);
            string gc = V(d, "GuardCell"), gt = V(d, "GuardText");
            if (gt.Trim().Length == 0 && leftOut) { gc = Xlsx.Ref(r, c); gt = TemplateBook.TextOf(s, r, c); }
            return new[] { gc, gt };
        }

        // The cells an engineer gave by hand (Input cells, Left out cells) are addresses, and an address does not
        // follow its cell when rows or columns are put into the template or taken out: a value typed for one input
        // would be written into another, with nothing said (found by the test users, 2026-12-08). Template Cells keeps
        // the label that sat beside each such cell at the last refresh, and each entry is held against it:
        //   - the same label is beside the cell: the entry stands;
        //   - the label is found in one other place, and the cell that far from it reads that label as its own: the
        //     entry follows it (its address is corrected, and it is said);
        //   - the label is nowhere, or in several places: the tool cannot tell, and does not guess. The entry is set
        //     aside with a ? before it: it is not used, what was typed for it is kept on the tab, and Check stops the
        //     template's calcs until the engineer has looked and taken the ? away.
        // An entry with no label saved (a cell with nothing beside it, a workbook from before) cannot be held against
        // anything and stands. Returns the text for the Setup Templates tab.
        static string FollowGiven(string text, string column, bool leftOut, TemplateBook b, string id, string sheet, List<Dictionary<string, string>> wasOn, string name, string file, List<string> notes)
        {
            if (b == null) return text;
            string rest = text;
            bool also = Also(ref rest);
            string lead = also ? text.Substring(0, text.Length - rest.Length) : "";
            var entries = rest.Split(new[] { ',', ';', '\n', '\r' }, StringSplitOptions.RemoveEmptyEntries).Select(x => x.Trim()).Where(x => x.Length > 0).ToList();
            bool changed = false;
            for (int k = 0; k < entries.Count; k++)
            {
                string raw = entries[k], why;
                if (raw.StartsWith(ParkMark, StringComparison.Ordinal)) continue;
                List<string[]> items = ParseCells(raw, sheet, out why);
                if (items == null || items.Count == 0) continue;        // (not a cell: said where the list is read)
                TSheet s = b.Sheet(items[0][0]);
                if (s == null) continue;
                // what each of its cells was guarded by, and whether it still is
                int dr = 0, dc = 0, moved = 0, lost = 0, same = 0;
                string wasLabel = "", nowLabel = "", wasAt = "", places = "";
                foreach (string[] it in items)
                {
                    var saved = wasOn.FirstOrDefault(x => (V(x, "Kind") == LeftKind) == leftOut && V(x, "Kind") != LoadKind && Same(V(x, "Sheet"), it[0]) && Same(V(x, "Cell"), it[1]));
                    if (saved == null || Flat(V(saved, "Label")).Length == 0 || V(saved, "Label cell").IndexOf('!') >= 0) continue;
                    string[] now = GuardOf(b, id, s, it[1], leftOut);
                    if (now != null && string.Equals(Flat(now[1]), Flat(V(saved, "Label")), StringComparison.OrdinalIgnoreCase)) { same++; continue; }
                    int c0, r0, lc0, lr0;
                    if (!Xlsx.ParseRef(it[1].Split(':')[0], out c0, out r0) || !Xlsx.ParseRef(V(saved, "Label cell"), out lc0, out lr0)) continue;
                    if (wasLabel.Length == 0) { wasLabel = Flat(V(saved, "Label")); nowLabel = now == null ? "" : Flat(now[1]); wasAt = it[1].Split(':')[0]; }
                    // where that label is now: each place it stands, taken when the cell as far from it reads it as its own
                    var found = new List<int[]>();
                    int seen = 0;
                    foreach (TCell cell in s.Cells.Values)
                    {
                        if (!string.Equals(Flat(cell.Value), Flat(V(saved, "Label")), StringComparison.OrdinalIgnoreCase)) continue;
                        seen++;
                        int nr = r0 + (cell.Row - lr0), nc = c0 + (cell.Col - lc0);
                        if (nr < 0 || nc < 0) continue;
                        string[] g = GuardOf(b, id, s, Xlsx.Ref(nr, nc), leftOut);
                        if (g != null && string.Equals(Flat(g[1]), Flat(V(saved, "Label")), StringComparison.OrdinalIgnoreCase)) found.Add(new[] { cell.Row - lr0, cell.Col - lc0 });
                    }
                    if (places.Length == 0) places = seen == 0 ? "that label is nowhere on sheet " + s.Name + " now" : seen == 1 ? "that label is on the sheet, but not beside a cell as it was" : "that label is in " + I(seen) + " places on the sheet";
                    if (found.Count != 1) { lost++; continue; }
                    if (moved > 0 && (found[0][0] != dr || found[0][1] != dc)) { lost++; continue; }        // its cells went different ways
                    dr = found[0][0]; dc = found[0][1]; moved++;
                }
                if (moved == 0 && lost == 0) continue;
                // (a range whose cells do not all follow the one way is not moved in part)
                if (lost > 0 || (same > 0 && moved > 0))
                {
                    entries[k] = ParkMark + raw;
                    changed = true;
                    notes.Add("template " + name + ": '" + raw + "' in '" + column + "' on " + TemplatesTab + " may no longer be the cell it was given for. The label beside " + wasAt + " was '" + wasLabel + "', and " +
                        (nowLabel.Length == 0 ? "there is none now" : "is '" + nowLabel + "' now") + "; " + places + ". The entry is marked with a " + ParkMark + " and is not used until you have looked: open " + file +
                        ", correct the address if the cell has moved, then take the " + ParkMark + " away and run Refresh." + (leftOut ? "" : " What was typed for it stays on the tab."));
                    continue;
                }
                string follows = Shifted(raw, dr, dc);
                if (follows == null) { entries[k] = ParkMark + raw; changed = true; notes.Add("template " + name + ": '" + raw + "' in '" + column + "' on " + TemplatesTab + " has moved in " + file + " and its address could not be written again: it is marked with a " + ParkMark + ". Correct it, then take the " + ParkMark + " away"); continue; }
                entries[k] = follows;
                changed = true;
                notes.Add("template " + name + ": the cell given in '" + column + "' as '" + raw + "' has moved in " + file + " (its label '" + wasLabel + "' moved, " + Way(dr, dc) + "): the entry is now '" + follows + "'" +
                    (leftOut ? "" : ", and what was typed for it is kept"));
            }
            return changed ? lead + string.Join(", ", entries.ToArray()) : text;
        }

        // The saved rows of Setup Results of one template, each held against the template as it is now (2026-12-09).
        // A result is a cell beside a label. When rows or columns were put into the template, the label is no longer
        // where the row says: where it now stands in exactly one place, with a formula as far from it as the result
        // was, the row follows it (its Cell and Label cell are written again, its Use, Check and Expect stay) and that
        // is said. Where the label is gone or stands in several such places the row is left as it is, and said: Check
        // stops on it, as before. A row with no label, or with a label the template works out, is not looked at.
        static void FollowResults(List<Dictionary<string, string>> rows, TemplateBook b, string name, string file, List<string> notes)
        {
            if (b == null) return;
            foreach (var x in rows)
            {
                string label = Flat(V(x, "Label")), at = V(x, "Label cell"), cell = V(x, "Cell");
                if (label.Length == 0 || TemplateBook.IsFormulaGuard(V(x, "Label")) || at.Length == 0 || at.IndexOf('!') >= 0 || cell.IndexOf(':') >= 0) continue;
                TSheet sh = b.Sheet(V(x, "Sheet"));
                int c0, r0, lc0, lr0;
                if (sh == null || !Xlsx.ParseRef(cell, out c0, out r0) || !Xlsx.ParseRef(at, out lc0, out lr0)) continue;
                TCell there = sh.Get(lr0, lc0);
                if (there != null && string.Equals(Flat(there.Value), label, StringComparison.OrdinalIgnoreCase)) continue;      // where it was
                var found = new List<int[]>();
                int seen = 0;
                foreach (TCell k in sh.Cells.Values)
                {
                    if (!string.Equals(Flat(k.Value), label, StringComparison.OrdinalIgnoreCase)) continue;
                    seen++;
                    int nr = r0 + (k.Row - lr0), nc = c0 + (k.Col - lc0);
                    if (nr < 0 || nc < 0) continue;
                    TCell res = sh.Get(nr, nc);
                    if (res != null && res.IsFormula) found.Add(new[] { k.Row - lr0, k.Col - lc0 });
                }
                string what = OutputsTab + ": " + name + ", '" + V(x, "Result") + "'";
                if (found.Count == 1 && !rows.Any(o => !ReferenceEquals(o, x) && Same(V(o, "Sheet"), V(x, "Sheet")) && Same(V(o, "Cell"), Xlsx.Ref(r0 + found[0][0], c0 + found[0][1]))))
                {
                    string now = Xlsx.Ref(r0 + found[0][0], c0 + found[0][1]);
                    x["Cell"] = now; x["Label cell"] = Xlsx.Ref(lr0 + found[0][0], lc0 + found[0][1]);
                    notes.Add(what + ": its cell has moved in " + file + " (its label '" + Short(label, 40) + "' moved, " + Way(found[0][0], found[0][1]) + "): the row now reads " + now + " and keeps its Use and Check");
                }
                else
                    notes.Add(what + " (" + cell + "): the label it was read with, '" + Short(label, 40) + "', is no longer at " + at + " in " + file + ", and " +
                        (seen == 0 ? "is nowhere on sheet " + sh.Name + " now" : found.Count == 0 ? "no formula stands beside it as the result did" : "it stands in " + I(seen) + " places") +
                        ". The row is left as it is: correct its Cell and Label cell on " + OutputsTab + ", or clear its Use");
            }
        }

        static string Way(int dr, int dc)
        {
            var parts = new List<string>();
            if (dr != 0) parts.Add(I(Math.Abs(dr)) + " row(s) " + (dr > 0 ? "down" : "up"));
            if (dc != 0) parts.Add(I(Math.Abs(dc)) + " column(s) " + (dc > 0 ? "right" : "left"));
            return string.Join(" and ", parts.ToArray());
        }

        // an entry of a list of cells with its address moved by rows and columns; what is before the address (a name,
        // a sheet, the word table) stays as typed. null when the address is not found in it or would leave the sheet
        static string Shifted(string raw, int dr, int dc)
        {
            int from = Math.Max(raw.LastIndexOf('!'), raw.LastIndexOf('=')) + 1;
            Match m = Regex.Match(raw.Substring(from), @"(?<![A-Za-z0-9_])(\$?)([A-Za-z]{1,3})(\$?)(\d+)(?::(\$?)([A-Za-z]{1,3})(\$?)(\d+))?(?![A-Za-z0-9_])");
            if (!m.Success) return null;
            int c0, r0, c1, r1;
            if (!Xlsx.ParseRef(m.Groups[2].Value + m.Groups[4].Value, out c0, out r0)) return null;
            c1 = c0; r1 = r0;
            if (m.Groups[6].Success && !Xlsx.ParseRef(m.Groups[6].Value + m.Groups[8].Value, out c1, out r1)) return null;
            if (r0 + dr < 0 || c0 + dc < 0) return null;
            string now = Xlsx.Ref(r0 + dr, c0 + dc) + (m.Groups[6].Success ? ":" + Xlsx.Ref(r1 + dr, c1 + dc) : "");
            return raw.Substring(0, from + m.Index) + now + raw.Substring(from + m.Index + m.Length);
        }

        // the inputs an engineer gave for a template, as harvest would list them; null with a reason
        static List<Dictionary<string, string>> GivenInputs(TemplateBook b, string id, string sheet, string text, out string why)
        {
            if (b == null) { why = "the template file could not be read"; return null; }
            List<string[]> items = ParseCells(text, sheet, out why);
            if (items == null) return null;
            var list = new List<Dictionary<string, string>>();
            foreach (string[] it in items)
            {
                TSheet s = b.Sheet(it[0]);
                if (s == null) { why = "the template has no sheet '" + it[0] + "'"; return null; }
                int c0, r0, c1, r1;
                string[] ends = it[1].Split(':');
                Xlsx.ParseRef(ends[0], out c0, out r0);
                Xlsx.ParseRef(ends[ends.Length - 1], out c1, out r1);
                // one cell that holds a formula is taken: it is left to the template until its Source says it is typed
                // (its value then takes the formula's place). Not a cell of a block, and not an array's formula.
                string holds = "";
                for (int r = r0; r <= r1; r++)
                    for (int c = c0; c <= c1; c++)
                    {
                        TCell x = s.Get(r, c);
                        if (x == null || !x.IsFormula) continue;
                        if (it[2] == "table" || x.FormulaKind == "array" || x.FormulaKind == "dataTable")
                        { why = s.Name + "!" + Xlsx.Ref(r, c) + " holds a formula" + (it[2] == "table" ? ": a block typed as a table is cells that are typed" : " of an array: it cannot be typed over"); return null; }
                        holds = "=" + x.Formula;
                    }
                Dictionary<string, string> d = Harvest.InputAt(b, id, s, r0, c0);      // a table: the label and the unit of its first cell
                d["Name"] = it[3];
                if (holds.Length > 0) { d["Formula"] = holds; d["Source"] = Own; d["Found"] = "given, holds a formula"; }
                if (it[2] != "table") { list.Add(d); continue; }
                d["Cell"] = it[1]; d["Kind"] = "table"; d["List"] = "";
                var lines = new List<string>();
                for (int r = r0; r <= r1; r++)
                {
                    var vals = new List<string>();
                    for (int c = c0; c <= c1; c++) vals.Add(TemplateBook.TextOf(s, r, c).Trim());
                    if (vals.All(v => v.Length == 0)) break;
                    lines.Add(string.Join(", ", vals.ToArray()));
                }
                d["Example"] = string.Join("; ", lines.ToArray());
                list.Add(d);
            }
            return list;
        }

        // "also B4, table B37:D44" (or a leading +): the cells are added to the ones found, not put in their place
        static bool Also(ref string text)
        {
            Match m = Regex.Match(text ?? "", @"^\s*(also\b\s*:?|\+)\s*", RegexOptions.IgnoreCase);
            if (!m.Success) return false;
            text = text.Substring(m.Length);
            return true;
        }

        // a given input (a cell, or a block typed as a table) takes the place of this found one: the same cell, or a
        // cell inside the block
        static bool Covers(Dictionary<string, string> given, Dictionary<string, string> found)
        {
            if (!Same(V(given, "Sheet"), V(found, "Sheet"))) return false;
            int c, r, c0, r0, c1, r1;
            if (!Xlsx.ParseRef(V(found, "Cell"), out c, out r)) return Same(V(given, "Cell"), V(found, "Cell"));
            string[] ends = V(given, "Cell").Split(':');
            if (!Xlsx.ParseRef(ends[0], out c0, out r0) || !Xlsx.ParseRef(ends[ends.Length - 1], out c1, out r1)) return false;
            return r >= r0 && r <= r1 && c >= c0 && c <= c1;
        }

        // the results an engineer gave for a template; null with a reason
        static List<Dictionary<string, string>> GivenOutputs(TemplateBook b, string id, string sheet, string text, out string why)
        {
            if (b == null) { why = "the template file could not be read"; return null; }
            List<string[]> items = ParseCells(text, sheet, out why);
            if (items == null) return null;
            var list = new List<Dictionary<string, string>>();
            foreach (string[] it in items)
            {
                TSheet s = b.Sheet(it[0]);
                if (s == null) { why = "the template has no sheet '" + it[0] + "'"; return null; }
                if (it[2] == "table") { why = "a result is one cell (" + it[1] + " is a block)"; return null; }
                int c0, r0;
                Xlsx.ParseRef(it[1], out c0, out r0);
                Dictionary<string, string> o = Harvest.OutputAt(b, id, s, r0, c0);
                if (it[3].Length > 0) o["Output"] = it[3];
                list.Add(o);
            }
            return list;
        }

        // a saved schedule tab: its headings with their Source and Unit, and the rows typed on it
        sealed class ScheduleCarry
        {
            public readonly List<string> Heads = new List<string>();
            // the headings that were columns of the template's own table (the tool's): one the template no longer
            // has is not kept for its Source, which was the table's and not a choice typed for an input
            public readonly HashSet<string> TableHeads = new HashSet<string>(Xlsx.Headings);
            public readonly Dictionary<string, string> Source = new Dictionary<string, string>(Xlsx.Headings);
            public readonly Dictionary<string, string> Unit = new Dictionary<string, string>(Xlsx.Headings);
            public readonly List<Dictionary<string, string>> Rows = new List<Dictionary<string, string>>();

            // a saved column under the heading it has from now on
            public void Rename(string was, string now)
            {
                int k = Heads.FindIndex(h => Xlsx.Headings.Equals(h, was));
                if (k < 0 || Source.ContainsKey(now)) return;
                Heads[k] = now;
                Source[now] = Source[was]; Source.Remove(was);
                Unit[now] = Unit[was]; Unit.Remove(was);
                foreach (var r in Rows) { string v; if (r.TryGetValue(was, out v)) { r.Remove(was); r[now] = v; } }
            }

            public static ScheduleCarry Read(XSheet s)
            {
                if (s == null) return null;
                var c = new ScheduleCarry();
                var at = new List<int>();
                for (int k = 1; s.Text(HeaderRow, k).Length > 0; k++)
                {
                    // a heading written before the 255-character limit was kept is cut the way a new one is. Two that
                    // are alike (a workbook from before headings were compared widely) are both kept, the second numbered
                    string text = s.Text(HeaderRow, k), h = Xlsx.TableHeading(text);
                    if (h.Length == 0) continue;
                    for (int n = 2; c.Source.ContainsKey(h); n++) h = Xlsx.TableHeading(text, " (" + n.ToString(Inv) + ")");
                    c.Heads.Add(h); at.Add(k);
                    c.Source[h] = SourceNow(s.Text(SourceRow, k)); c.Unit[h] = s.Text(UnitRow, k);
                }
                int blank = 0;
                for (int r = FirstMarkRow; r < s.Rows.Count && blank < 50; r++)
                {
                    var d = new Dictionary<string, string>(Xlsx.Headings);
                    d["Connection"] = s.Text(r, 0);
                    bool any = d["Connection"].Length > 0;
                    for (int k = 0; k < at.Count; k++) { string v = s.Text(r, at[k]); d[c.Heads[k]] = v; if (v.Length > 0) any = true; }
                    if (!any) { blank++; continue; }
                    blank = 0;
                    c.Rows.Add(d);
                }
                return c;
            }
        }

        // a typed value as a cell holds it: a number when it reads as one
        // The Unit of a column whose input takes text as well as a number: Check then does not hold what is typed there
        // against the kind of the template's own value. It is one of the tool's units already (Units, Dimension.Text):
        // a value with it is written as typed, a number unconverted.
        public const string TextUnit = "text";

        public static bool TakesText(string unit)
        {
            Unit u;
            return !string.IsNullOrEmpty(unit) && Units.TryParse(unit.Trim(), out u) && u.Dim == Dimension.Text;
        }

        // a typed value reads as a number (as the run writes it: a point before the decimals, no thousands mark)
        public static bool IsNumber(string v)
        {
            double d;
            return double.TryParse((v ?? "").Trim(), NumberStyles.Float, Inv, out d);
        }

        static string Short(string v, int max) { v = v ?? ""; return v.Length <= max ? v : v.Substring(0, max) + " ..."; }

        static object CellValue(string v)
        {
            double d;
            if (Regex.IsMatch(v ?? "", @"^-?(\d+\.?\d*|\.\d+)([eE][+\-]?\d+)?$") && double.TryParse(v, NumberStyles.Float, Inv, out d)) return d;
            return v ?? "";
        }

        // one template's schedule: Source / Unit / template value rows, the header, then a row per mark. carry: the
        // tab as it was saved (a refresh): its rows, and the Source and Unit of the headings it shares with cols
        static XOutSheet Schedule(string name, string file, string sheet, List<Dictionary<string, string>> cols, int index, bool table, ScheduleCarry carry, List<string> notes)
        {
            return Schedule(name, file, sheet, cols, index, table, carry, notes, null);
        }

        // marks: the connections 1 Connections gives this template (null: none known). One that has no row on the tab
        // gets one, its name written and its cells left to fill: the engineer does not type the name a second time
        // (2026-12-09; the test users typed each connection again, and found a run later that a row was missing).
        static XOutSheet Schedule(string name, string file, string sheet, List<Dictionary<string, string>> cols, int index, bool table, ScheduleCarry carry, List<string> notes, IEnumerable<string> marks)
        {
            cols = new List<Dictionary<string, string>>(cols);
            if (carry != null)
            {
                var have = new HashSet<string>(cols.Select(c => V(c, "Column")), Xlsx.Headings);
                foreach (string h in carry.Heads)
                {
                    if (have.Contains(h)) continue;
                    // (kept while it holds a value, or a Source that reads the model and was chosen: neither is dropped
                    // unsaid. A Source the tool itself proposes for that heading, such as Fx for "Fx (kip)", was no choice)
                    string so0 = carry.Source.ContainsKey(h) ? carry.Source[h].Trim() : "", un0 = carry.Unit.ContainsKey(h) ? carry.Unit[h].Trim() : "";
                    bool values = carry.Rows.Any(r => V(r, h).Length > 0);
                    bool reads = so0.Length > 0 && !Same(so0, Typed) && !Same(so0, Own) && !carry.TableHeads.Contains(h) && !Same(so0, GuessSource(h, "", un0)) && !IsGuess(so0);
                    if (!values && !reads) continue;
                    cols.Add(Row("Column", h));
                    notes.Add("tab " + name + ": column '" + h + "' is no longer an input of the template (renamed or moved in the template?). It is kept at the end with " +
                        (values ? "its values" : "its Source (" + so0 + ")") + ": move " + (values ? "them" : "it") + " to the right column, then delete it");
                }
            }
            var s = new XOutSheet(name);
            var label = new XStyle(); label.Bold = true; label.Color = Palette.GreyText;
            var grey = Palette.Data(ColumnKind.Reference);
            var input = Palette.Data(ColumnKind.Input);
            var text = Palette.Data(ColumnKind.Input); text.NumFmt = "@";      // a table is kept as typed (it may start with a minus sign)
            // what the tab holds is said first: the note is one long line, and only its start is in view
            int nLoad = cols.Count(c => V(c, "Kind") == LoadKind), nTyped = cols.Count - nLoad;
            string lead = table
                ? "This template is a table of load rows: a connection is ONE copy of it, and the tool writes a row for each beam end that calls the connection" +
                    (nLoad > 0 ? ". The last columns are the table's own (behind a + where the template is set up in a master): Source says what the tool writes in each (change it there). Nothing is typed under one, unless its Source is " + Typed + ": then the connection's value goes on every row of its table. " : " (its columns are on the Setup Templates tab). ") +
                    (nTyped > 0 ? "The other columns are typed once per connection. " : "Give each connection its row. ")
                : nTyped == 0
                    ? "NO INPUT WAS FOUND on this sheet of the template: no cell with the input fill that holds a typed value. If its inputs have another colour, give it as Input fill on the Start tab; else list its cells in Input cells on the Setup Templates tab (B4, B6:B9). Then run Refresh. "
                    : "";
            s.Add(new XCell(lead + "One row per connection that uses " + file + ", sheet " + sheet + ". Every input of the template is a column: fill the ones typed here, leave a cell blank to keep the template's own value (" + Blank + " empties the cell). Source says where a column's value comes from; a force needs its Unit. A table column holds a block of the template in one cell: its rows separated by ; and the values of a row by , (1.5, 1.5; 1.5, 10.5).", Palette.Note()));
            var src = new List<object> { new XCell("Source", label) };
            var unit = new List<object> { new XCell("Unit", label) };
            var val = new List<object> { new XCell("Template value", label) };
            var head = new List<object> { new XCell("Connection", Palette.Header(ColumnKind.Key)) };
            var mine = new List<bool>();        // a column whose cells the mark's row fills (not a table column the tool writes)
            foreach (var c in cols)
            {
                string h = V(c, "Column");
                bool load = V(c, "Kind") == LoadKind;
                string so = carry != null && carry.Source.ContainsKey(h) ? carry.Source[h] : "", un = carry != null && carry.Unit.ContainsKey(h) ? carry.Unit[h] : "";
                // a column of the template's load table: the caller has settled what fills it
                if (load && c.ContainsKey("Source")) { so = V(c, "Source"); un = V(c, "Unit"); }
                string first;
                if (load) first = Own;
                else if (_sources == null || !_sources.TryGetValue(name + "\n" + h, out first) || !Sources.Any(x => Same(x[0], first)))
                {
                    first = GuessSource(V(c, "Label"), V(c, "Cell"), V(c, "Unit"));
                    // (a single cell with a label that reads as a value of the model: offered, to be confirmed)
                    if (Same(first, Typed) && V(c, "Kind") != "table" && V(c, "Cell").IndexOf(':') < 0)
                    {
                        string reading = LabelGuess(V(c, "Label").Length > 0 ? V(c, "Label") : h, V(c, "Unit"), V(c, "Template value"));
                        if (reading.Length > 0) first = reading;
                    }
                }
                src.Add(new XCell(so.Length > 0 ? so : first, input));
                mine.Add(!load || Same(so.Length > 0 ? so : first, Typed));
                unit.Add(new XCell(un.Length > 0 ? un : V(c, "Unit"), input));
                val.Add(new XCell(V(c, "Template value"), grey));
                head.Add(new XCell(h, Palette.Header(load ? ColumnKind.Reference : ColumnKind.Input)));
            }
            s.Add(src.ToArray()); s.Add(unit.ToArray()); s.Add(val.ToArray()); s.Add(head.ToArray());
            int rows = 0;
            if (carry != null)
                foreach (var r in carry.Rows)
                {
                    var cells = new object[cols.Count + 1];
                    cells[0] = new XCell(V(r, "Connection"), Palette.TypedKey());
                    for (int i = 0; i < cols.Count; i++)
                        cells[i + 1] = V(cols[i], "Kind") == LoadKind ? new XCell(CellValue(V(r, V(cols[i], "Column"))), mine[i] ? input : grey)
                            : V(cols[i], "Kind") == "table" ? new XCell(V(r, V(cols[i], "Column")), text) : new XCell(CellValue(V(r, V(cols[i], "Column"))), input);
                    s.Add(cells);
                    rows++;
                }
            if (marks != null)
            {
                var has = new HashSet<string>(carry == null ? new string[0] : carry.Rows.Select(r => V(r, "Connection").Trim()), StringComparer.OrdinalIgnoreCase);
                var added = new List<string>();
                foreach (string mk in marks.Select(x => (x ?? "").Trim()).Where(x => x.Length > 0))
                {
                    if (!has.Add(mk)) continue;
                    var row = new object[cols.Count + 1];
                    row[0] = new XCell(mk, Palette.TypedKey());
                    for (int i = 1; i < row.Length; i++) row[i] = new XCell("", !mine[i - 1] ? grey : V(cols[i - 1], "Kind") == "table" ? text : input);
                    s.Add(row);
                    rows++;
                    added.Add(mk);
                }
                if (added.Count > 0 && notes != null)
                    notes.Add("tab " + name + ": a row is added for connection " + string.Join(", ", added.Take(12).ToArray()) + (added.Count > 12 ? " ..." : "") + " (named on " + ConnectionLib + ", with no row here yet): fill in its values");
            }
            if (rows == 0)
            {
                var first = new object[cols.Count + 1];
                first[0] = new XCell("", Palette.TypedKey());
                for (int i = 1; i < first.Length; i++) first[i] = new XCell("", !mine[i - 1] ? grey : V(cols[i - 1], "Kind") == "table" ? text : input);
                s.Add(first);
                rows = 1;
            }
            s.RowHeights[HeaderRow] = 30;
            var t = new XOutTable();
            t.Name = "tblSchedule" + index.ToString(Inv); t.Top = HeaderRow; t.Left = 0; t.Right = cols.Count; t.Bottom = HeaderRow + rows; t.Style = Palette.TableStyle;
            s.Tables.Add(t);
            string lastCol = Xlsx.ColName(Math.Max(cols.Count, 1));
            // the Source choices, and their note: one drop-down for each run of columns of a kind (the ones typed or
            // fed for the mark; the columns of the template's table)
            for (int a = 0; a < Math.Max(cols.Count, 1); )
            {
                bool load = a < cols.Count && V(cols[a], "Kind") == LoadKind;
                int b = a;
                while (b + 1 < cols.Count && (V(cols[b + 1], "Kind") == LoadKind) == load) b++;
                string run = Xlsx.ColName(a + 1) + (SourceRow + 1) + ":" + Xlsx.ColName(b + 1) + (SourceRow + 1);
                Validate(s, run, "\"" + string.Join(",", (load ? TableSources : Sources).Select(x => x[0]).ToArray()) + "\"", true);
                Hints.Range(s, run, "Source", load
                    ? "What goes in this column of the template's table, on each beam end's row. " + Typed + ": the connection's value, from its row below. " + PerEnd + ": on the tab of beam ends (Refresh makes it). " + Own + ": left alone."
                    : "Where this column's value comes from. " + Typed + ": the connection's row below. " + Own + ": the template is left as it is. Fx to Mz, Beam number ...: filled in from the model for each calc. A choice ending in ? waits for you to confirm it.");
                a = b + 1;
            }
            Validate(s, "A" + (FirstMarkRow + 1) + ":A2000", "'" + ConnectionLib + "'!$A$3:$A$2000", false);
            for (int i = 0; i < cols.Count; i++)
            {
                // the drop-down the cell has in the template (any value is still taken: a blank keeps the template's own)
                string list = ListFormula(V(cols[i], "ListValues"), name + ": " + V(cols[i], "Column"));
                if (list != null) Validate(s, Xlsx.ColName(i + 1) + (FirstMarkRow + 1) + ":" + Xlsx.ColName(i + 1) + "2000", list, false);
                s.Width(i + 1, Math.Min(30, Math.Max(V(cols[i], "Kind") == LoadKind ? 20 : 12, V(cols[i], "Column").Length + 3)));      // wide enough for "Typed per beam end"
            }
            s.Width(0, 18);
            s.FreezeRows = HeaderRow + 1; s.FreezeCols = 1;

            // the notes shown beside a selected cell: what it is, and what is expected in it
            Hints.Range(s, "B" + (UnitRow + 1) + ":" + lastCol + (UnitRow + 1), "Unit",
                "The unit of this column's values, as the template expects them. A column that takes a force or a moment of the model needs one, such as kip, kN, kip-in, kip-ft or kN-m. " + TextUnit + ": the input takes text as well as a number.");
            Hints.Range(s, "B" + (ValueRow + 1) + ":" + lastCol + (ValueRow + 1), "Template value", "The value the template holds now, for reference. Written by the tool: a change here is not read.");
            Hints.Column(s, 0, HeaderRow, FirstMarkRow, "Connection", "A name from the 1 Connections tab whose Template is this tab: one row a connection. The same connection may sit at many beam ends on 2 Beam ends.");
            for (int i = 0; i < cols.Count; i++)
            {
                var c = cols[i];
                string cell = V(c, "Cell"), own = V(c, "Template value");
                string where = cell.Length == 0 ? "" : "Template cell " + (V(c, "Sheet").Length == 0 || Same(V(c, "Sheet"), sheet) ? "" : "'" + V(c, "Sheet") + "'!") + cell + ". ";
                string hint = cell.Length == 0 ? "No longer an input of the template. Move its values to the column they belong in, then delete this column."
                    : V(c, "Kind") == LoadKind ? where.Replace("Template cell", "A column of the template's table, from cell") + "Filled on each beam end's row as Source (row 2) says. Type here only when Source is " + Typed + ": the connection's value, written on every row of its table."
                    : V(c, "Kind") == "table" ? TableHint(where, V(c, "Description"))
                    : V(c, "ListDepends").Length > 0 ? DependsHint(where, V(c, "ListDepends"), V(c, "List"))
                    : where + "The connection's value for this input, used when Source (row 2) is " + Typed + ". Blank = the template's own value" + (own.Length > 0 && own.Length <= 40 ? " (" + own + ")" : "") + ". " + Blank + " = empty the cell.";
                Hints.Column(s, i + 1, HeaderRow, FirstMarkRow, V(c, "Column"), hint);
            }
            // what a cell still needs, or that it is not read, as the Source row and the marks are chosen
            Needs.Template(s, name, cols.Select(c => V(c, "Kind") == LoadKind).ToList());
            return s;
        }

        // The drop-downs of a workbook whose choices do not fit a validation: used by -> its choices, in the order met.
        // Sheets writes them as the Lists tab, a column each (ListsSheet).
        [ThreadStatic] static List<KeyValuePair<string, List<string>>> _lists;

        // The choices of a drop-down (a line each) as Excel takes them: typed into the validation where they fit
        // (255 characters, no comma or quote in a choice), else a column of the Lists tab. null: no choices.
        static string ListFormula(string values, string usedBy)
        {
            var vals = (values ?? "").Split('\n').Select(x => x.Trim()).Where(x => x.Length > 0).Distinct().ToList();
            if (vals.Count == 0) return null;
            string typed = "\"" + string.Join(",", vals.ToArray()) + "\"";
            if (typed.Length <= 255 && !vals.Any(x => x.IndexOf(',') >= 0 || x.IndexOf('"') >= 0)) return typed;
            if (_lists == null) return null;
            int k = _lists.FindIndex(l => l.Value.SequenceEqual(vals));
            if (k < 0) { _lists.Add(new KeyValuePair<string, List<string>>(usedBy, vals)); k = _lists.Count - 1; }
            string col = Xlsx.ColName(k);
            return "'" + ListsTab + "'!$" + col + "$3:$" + col + "$" + I(2 + vals.Count);
        }

        static XOutSheet ListsSheet()
        {
            var s = new XOutSheet(ListsTab);
            s.Add(new XCell("The choices of the drop-downs that do not fit in a cell's validation (more than 255 characters, or a comma in a choice): one column a list, as read from the templates. Written by the tool at every Refresh; nothing here is read back.", Palette.Note()));
            var head = new object[_lists.Count];
            for (int k = 0; k < _lists.Count; k++) head[k] = new XCell(Xlsx.TableHeading("List " + I(k + 1) + ", first used by " + _lists[k].Key), Palette.Header(ColumnKind.Reference));
            s.Add(head);
            int rows = _lists.Max(l => l.Value.Count);
            var grey = Palette.Data(ColumnKind.Reference);
            for (int r = 0; r < rows; r++)
            {
                var cells = new object[_lists.Count];
                for (int k = 0; k < _lists.Count; k++) cells[k] = r < _lists[k].Value.Count ? new XCell(CellValue(_lists[k].Value[r]), grey) : null;
                s.Add(cells);
            }
            for (int k = 0; k < _lists.Count; k++) s.Width(k, 34);
            s.FreezeRows = 2;
            return s;
        }

        // the note of an input whose drop-down in the template is worked out from other cells: typed here, with the
        // choices as the template stands, as far as a note's 255 characters go
        static string DependsHint(string where, string formula, string choices)
        {
            string f = formula.Length > 40 ? formula.Substring(0, 37) + "..." : formula;
            string head = where + "Type the connection's value: in the template its list depends on other cells (" + f + "), so there is no drop-down here.";
            string tail = " Blank = the template's own value.";
            const string mid = " As the template stands: ";
            int room = 255 - head.Length - tail.Length - mid.Length - 1;
            if (choices.Length == 0 || room < 12) return head + tail;
            string c = choices.Replace(",", ", ");
            if (c.Length > room) c = c.Substring(0, room - 3).TrimEnd(',', ' ') + "...";
            return head + mid + c + "." + tail;
        }

        // the note of a block typed as one table: how it is typed and, as far as a note's 255 characters go, its columns
        // (desc: "a block of 6 rows: x (in), y (in)", as harvest describes it)
        static string TableHint(string where, string desc)
        {
            string head = where + "A block of cells, typed here as one table: rows separated by ; and values by , such as 2, 2; 2, 10.";
            string tail = " Rows you do not give are emptied. Blank = the template's own block.";
            int k = (desc ?? "").IndexOf(": ", StringComparison.Ordinal);
            string names = k > 0 && desc.StartsWith("a block of ", StringComparison.Ordinal) ? desc.Substring(k + 2).Trim() : "";
            const string mid = " Its columns: ";
            int room = 255 - head.Length - tail.Length - mid.Length - 1;
            if (names.Length == 0 || room < 12) return head + tail;
            if (names.Length > room) names = names.Substring(0, room - 3).TrimEnd(',', ' ') + "...";
            return head + mid + names + "." + tail;
        }

        // ---- the live check of the force units, for the Start tab: one row per template tab. Formula counts the force
        // columns of the tab whose Unit is blank, and the missing units of its load table on the Setup Templates tab
        // What the Start tab counts as the tabs are filled in, each a formula (no "=") on the tabs as they are written:
        // the beams and load cases of the model, the load cases in use, the connections named, the beam ends with a
        // connection; for each template tab the connections of 1 Connections that use it and have no row on it; for
        // each tab of beam ends the cells typed per beam end that are empty.
        public sealed class StartCounts
        {
            public string Beams = "0", Cases = "0", CasesUsed = "0", Connections = "0", Ends = "0";
            // the templates a connection uses that report no result (no row of Setup Results with Use = Y), and make no model
            public string NoResult = "0";
            public readonly List<string> NoRow = new List<string>(), EmptyEnds = new List<string>();
            public bool ModelShown, CasesShown;      // 2 Beam ends and 3 Load cases are shown (a workbook with no model holds them hidden)
        }

        public static StartCounts Counts(List<XOutSheet> sheets)
        {
            var c = new StartCounts();
            Func<string, string> q = tab => "'" + tab.Replace("'", "''") + "'!";
            Func<string, XOutSheet> tabOf = n => sheets.FirstOrDefault(x => x.Name == n);
            XOutSheet mc = tabOf(ModelConfig), lc = tabOf(LoadCases), lib = tabOf(ConnectionLib), tt = tabOf(TemplatesTab);
            if (mc != null)
            {
                string i = Xlsx.ColName(Array.IndexOf(ModelCols, "Connection I")), j = Xlsx.ColName(Array.IndexOf(ModelCols, ModelMore[ModelMore.Length - 1]));
                c.Beams = "COUNT(" + q(ModelConfig) + "$A$3:$A$5000)";
                c.Ends = "COUNTA(" + q(ModelConfig) + "$" + i + "$3:$" + j + "$5000)";
                c.ModelShown = !mc.Hidden;
            }
            if (lc != null)
            {
                string use = Xlsx.ColName(Array.IndexOf(CaseCols, "Use"));
                c.Cases = "COUNTA(" + q(LoadCases) + "$A$3:$A$2000)";
                c.CasesUsed = "COUNTIF(" + q(LoadCases) + "$" + use + "$3:$" + use + "$2000,\"Y*\")";
                c.CasesShown = !lc.Hidden;
            }
            if (lib != null) c.Connections = "COUNTA(" + q(ConnectionLib) + "$A$3:$A$2000)";
            if (lib == null || tt == null) return c;
            XOutSheet ot = tabOf(OutputsTab);
            if (ot != null)
            {
                string tA = q(TemplatesTab) + "$A$3:$A$500", model = Xlsx.ColName(Array.IndexOf(TemplateCols, "Makes a model")), use = Xlsx.ColName(Array.IndexOf(OutputCols, "Use"));
                c.NoResult = "SUMPRODUCT((" + tA + "<>\"\")*(COUNTIF(" + q(ConnectionLib) + "$B$3:$B$2000," + tA + ")>0)*(COUNTIFS(" + q(OutputsTab) + "$A$3:$A$2000," + tA + "," + q(OutputsTab) + "$" + use + "$3:$" + use + "$2000,\"Y*\")=0)*(LEFT(" +
                    q(TemplatesTab) + "$" + model + "$3:$" + model + "$500,1)<>\"Y\"))";
            }
            int ends = Array.IndexOf(TemplateCols, "Beam ends tab");
            string marks = q(ConnectionLib) + "$A$3:$A$2000", uses = q(ConnectionLib) + "$B$3:$B$2000";
            for (int r = 2; r < tt.Rows.Count; r++)
            {
                string name = Shown(tt.Rows[r], 0);
                XOutSheet sch = name.Length == 0 ? null : tabOf(name);
                if (sch == null) continue;
                // a connection of this template with no row on its tab, or (where the tab has a cell to type) with a
                // row that names it and holds nothing else: what a refresh writes for a connection new on 1 Connections
                string lacking = "SUMPRODUCT((" + uses + "=\"" + name.Replace("\"", "\"\"") + "\")*(" + marks + "<>\"\")*(COUNTIF(" + q(name) + "$A$" + I(FirstMarkRow + 1) + ":$A$2000," + marks + ")=0))";
                int lastCol = sch.Rows.Count > HeaderRow && sch.Rows[HeaderRow] != null ? sch.Rows[HeaderRow].Length - 1 : 0;
                bool toType = false;
                if (sch.Rows.Count > FirstMarkRow && sch.Rows[FirstMarkRow] != null)
                    for (int k = 1; k < sch.Rows[FirstMarkRow].Length && !toType; k++)
                    {
                        var x = sch.Rows[FirstMarkRow][k] as XCell;
                        toType = x != null && x.Style != null && x.Style.Fill == Palette.PaleYellow;
                    }
                if (toType && lastCol >= 1)
                {
                    // (a one for each column, written out: it was TRANSPOSE(COLUMN(B1:L1)^0), which Excel before 365
                    // works out as an array only in an array formula, so the count read #VALUE! there and LibreOffice,
                    // which the tests calculate with, did not show it. Found on the engineer's master, 2026-12-09.)
                    string row1 = I(FirstMarkRow + 1), L = Xlsx.ColName(lastCol);
                    string ones = "{" + string.Join(";", Enumerable.Repeat("1", lastCol).ToArray()) + "}";
                    lacking += "+SUMPRODUCT((" + q(name) + "$A$" + row1 + ":$A$2000<>\"\")*(MMULT(--(" + q(name) + "$B$" + row1 + ":$" + L + "$2000<>\"\")," + ones + ")=0))";
                }
                c.NoRow.Add(lacking);
                XOutSheet es = ends < 0 ? null : tabOf(Shown(tt.Rows[r], ends));
                if (es == null || es.Rows.Count < 2 || es.Rows[1] == null || es.Rows[1].Length <= EndCols.Length) continue;
                string first = Xlsx.ColName(EndCols.Length), last = Xlsx.ColName(es.Rows[1].Length - 1);
                c.EmptyEnds.Add("SUMPRODUCT((" + q(es.Name) + "$A$3:$A$2000<>\"\")*(" + q(es.Name) + "$" + first + "$3:$" + last + "$2000=\"\"))");
            }
            return c;
        }

        public sealed class UnitCheck
        {
            public string Tab = "", Formula = "";
            public int Missing;
            public bool Used;       // a mark on 1 Connections uses the template
        }

        public static List<UnitCheck> UnitChecks(List<XOutSheet> sheets)
        {
            var list = new List<UnitCheck>();
            XOutSheet tt = sheets.FirstOrDefault(s => s.Name == TemplatesTab);
            if (tt == null) return list;
            int at = Array.IndexOf(TemplateCols, "Load table at"), fields = Array.IndexOf(TemplateCols, "Load table columns"),
                fu = Array.IndexOf(TemplateCols, "Force unit"), mu = Array.IndexOf(TemplateCols, "Moment unit");
            for (int r = 2; r < tt.Rows.Count; r++)
            {
                string name = Shown(tt.Rows[r], 0);
                XOutSheet sch = name.Length == 0 ? null : sheets.FirstOrDefault(s => s.Name == name);
                // (a tab the workbook holds hidden is not listed: nothing uses its template, and a link cannot open it)
                if (sch == null || sch.Hidden) continue;
                var u = new UnitCheck();
                u.Tab = name;
                XOutSheet lib = sheets.FirstOrDefault(s => s.Name == ConnectionLib);
                for (int k = 2; lib != null && k < lib.Rows.Count && !u.Used; k++) u.Used = Same(Shown(lib.Rows[k], 1), name) && Shown(lib.Rows[k], 0).Length > 0;
                string q = "'" + name.Replace("'", "''") + "'!", t = "'" + TemplatesTab + "'!", row = (r + 1).ToString(Inv);
                string forces = "{\"Fx\",\"Fy\",\"Fz\",\"Mx\",\"My\",\"Mz\"}";
                // a tab that shows its load table's columns holds their units too: the Templates row only repeats them
                XOutSheet ct = sheets.FirstOrDefault(s => s.Name == CellsTab);
                int kind = Array.IndexOf(CellCols, "Kind");
                bool onTab = ct != null && ct.Rows.Skip(2).Any(x => Same(Shown(x, 0), name) && Shown(x, kind) == LoadKind);
                u.Formula = "SUMPRODUCT(ISNUMBER(MATCH(" + q + "$B$" + (SourceRow + 1) + ":$XFD$" + (SourceRow + 1) + "," + forces + ",0))*(" + q + "$B$" + (UnitRow + 1) + ":$XFD$" + (UnitRow + 1) + "=\"\"))" +
                    (onTab ? "" :
                    "+IF(" + t + "$" + Xlsx.ColName(at) + "$" + row + "=\"\",0," +
                    "IF(AND(" + t + "$" + Xlsx.ColName(fu) + "$" + row + "=\"\",SUMPRODUCT(--ISNUMBER(SEARCH({\"Fx\",\"Fy\",\"Fz\"}," + t + "$" + Xlsx.ColName(fields) + "$" + row + ")))>0),1,0)+" +
                    "IF(AND(" + t + "$" + Xlsx.ColName(mu) + "$" + row + "=\"\",SUMPRODUCT(--ISNUMBER(SEARCH({\"Mx\",\"My\",\"Mz\"}," + t + "$" + Xlsx.ColName(fields) + "$" + row + ")))>0),1,0))");
                // the same count, from what is being written (what the cell shows before Excel calculates it)
                object[] src = sch.Rows[SourceRow], un = sch.Rows[UnitRow];
                for (int c = 1; c < src.Length; c++)
                    if (Regex.IsMatch(Shown(src, c), "^[FM][xyz]$") && Shown(un, c).Length == 0) u.Missing++;
                if (!onTab && Shown(tt.Rows[r], at).Length > 0)
                {
                    if (Shown(tt.Rows[r], fu).Length == 0 && Regex.IsMatch(Shown(tt.Rows[r], fields), "F[xyz]", RegexOptions.IgnoreCase)) u.Missing++;
                    if (Shown(tt.Rows[r], mu).Length == 0 && Regex.IsMatch(Shown(tt.Rows[r], fields), "M[xyz]", RegexOptions.IgnoreCase)) u.Missing++;
                }
                list.Add(u);
            }
            return list;
        }

        // the text of a cell being written
        static string Shown(object[] row, int col)
        {
            if (row == null || col < 0 || col >= row.Length || row[col] == null) return "";
            XCell x = row[col] as XCell;
            object v = x != null ? x.Value : row[col];
            return v == null ? "" : Convert.ToString(v, Inv).Trim();
        }

        // ================================================================= what changed since the workbook was set up

        // Said before it bites: template files the Setup Templates tab does not list, lists with another content or no longer
        // finds; beams and load cases of the model the tabs lack; cells given on the Setup Templates tab that the tabs do not
        // hold yet. Each is put right by a refresh. files: the template workbooks of the templates folder.
        public static List<string> Drift(string workbook, AnalysisPackage pkg, string templatesDir, IEnumerable<string> files)
        {
            var notes = new List<string>();
            int oldNames;
            XWorkbook wb = Open(workbook, 64, out oldNames);
            if (wb.Sheet(TemplatesTab) == null) return notes;
            if (oldNames > 0) notes.Add("the tabs have the names they had before (Model Config, Connection Lib ...): a refresh gives them today's (" + ModelConfig + ", " + ConnectionLib + " ...) and keeps what is on them");
            List<Dictionary<string, string>> templates = OldTab(wb, TemplatesTab), cellRows = OldTab(wb, CellsTab), outs = OldTab(wb, OutputsTab);
            if (files != null && !string.IsNullOrEmpty(templatesDir))
            {
                var there = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                List<string> all = files.ToList();
                Progress.Begin("check", "Checking the template files", all.Count);
                foreach (string f in all)
                {
                    Progress.Next("check", Path.GetFileName(f));
                    if (!Harvest.Readable.Contains(Path.GetExtension(f).ToLowerInvariant())) continue;
                    string rel = Harvest.Relative(f, templatesDir);
                    there.Add(rel);
                    var rows = templates.Where(t => Same(V(t, "File"), rel)).ToList();
                    if (rows.Count == 0) { notes.Add("the templates folder has a template the workbook does not know: " + rel); continue; }
                    string sha = null;
                    try { sha = SharedFile.Sha256(f); } catch (Exception) { sha = null; }
                    if (sha != null && rows.Any(t => V(t, "Sha256").Length > 0 && !Same(V(t, "Sha256"), sha)))
                        notes.Add("template " + rel + " has changed since the workbook was set up (its cells may have moved)");
                }
                foreach (string rel in templates.Select(t => V(t, "File")).Where(f => f.Length > 0).Distinct(StringComparer.OrdinalIgnoreCase))
                    if (!there.Contains(rel)) notes.Add("template " + rel + " is on the Setup Templates tab but not in the templates folder");
            }
            Progress.End("check");
            if (pkg != null)
            {
                var have = new HashSet<string>(OldTab(wb, ModelConfig).Select(b => V(b, "Beam ID")));
                var beams = pkg.Members.Keys.OrderBy(k => k).Select(I).Where(k => !have.Contains(k)).ToList();
                if (beams.Count > 0) notes.Add(beams.Count + " beam(s) of the model have no row on " + ModelConfig + ": " + string.Join(", ", beams.Take(15).ToArray()) + (beams.Count > 15 ? " ..." : ""));
                var known = new HashSet<string>(OldTab(wb, LoadCases).Select(c => V(c, "LC")));
                var cases = pkg.Cases.Values.Where(c => c.HasForces).Select(c => I(c.Id)).Where(k => !known.Contains(k)).ToList();
                if (cases.Count > 0) notes.Add(cases.Count + " load case(s) of the model are not on " + LoadCases + ": " + string.Join(", ", cases.Take(20).ToArray()) + (cases.Count > 20 ? " ..." : ""));
            }
            foreach (var t in templates)
            {
                string name = V(t, "Template"), why;
                if (name.Length == 0) continue;
                if (V(t, "Input cells").Length > 0)
                {
                    string cellsText = V(t, "Input cells");
                    bool also = Also(ref cellsText);
                    List<string[]> given = ParseCells(cellsText, V(t, "Sheet"), out why);
                    var held = new HashSet<string>(cellRows.Where(c => Same(V(c, "Template"), name)).Select(c => V(c, "Sheet") + "!" + V(c, "Cell")), StringComparer.OrdinalIgnoreCase);
                    if (given == null) notes.Add("template " + name + ": 'Input cells': " + why);
                    else if ((!also && given.Count != held.Count) || given.Any(g => !held.Contains(g[0] + "!" + g[1]))) notes.Add("template " + name + ": its 'Input cells' are not the columns of its tab yet");
                }
                if (V(t, "Result cells").Length > 0)
                {
                    List<string[]> given = ParseCells(V(t, "Result cells"), V(t, "Sheet"), out why);
                    var held = new HashSet<string>(outs.Where(c => Same(V(c, "Template"), name)).Select(c => V(c, "Sheet") + "!" + V(c, "Cell")), StringComparer.OrdinalIgnoreCase);
                    if (given == null) notes.Add("template " + name + ": 'Result cells': " + why);
                    else if (given.Any(g => !held.Contains(g[0] + "!" + g[1]))) notes.Add("template " + name + ": its 'Result cells' are not on the " + OutputsTab + " tab yet");
                }
            }
            // what the engineer chose in the workbook that a refresh has to follow (the check answers each of these with
            // "run Refresh"): a mark of a template that has no tab yet; a column typed per beam end that the
            // template's tab of beam ends does not hold; a beam end that calls a mark and has no row on that tab
            List<Dictionary<string, string>> lib = OldTab(wb, ConnectionLib), config = OldTab(wb, ModelConfig);
            var cellOf = new Dictionary<string, Dictionary<string, string>>(StringComparer.OrdinalIgnoreCase);
            foreach (var c in cellRows) cellOf[V(c, "Template") + "\n" + V(c, "Column")] = c;
            foreach (var t in templates)
            {
                string name = V(t, "Template");
                if (name.Length == 0) continue;
                var marks = new HashSet<string>(lib.Where(x => Same(V(x, "Template"), name)).Select(x => V(x, "Connection")).Where(x => x.Length > 0), StringComparer.OrdinalIgnoreCase);
                if (marks.Count == 0) continue;
                XSheet s = wb.Sheet(name);
                if (s == null) { notes.Add("template " + name + " is used by a connection on " + ConnectionLib + " and has no tab yet"); continue; }
                string[] tabFields, tabUnits, tabCols;
                int[] tabAt;
                TabTable(s, t, name, cellOf, new ExpandResult(), out tabFields, out tabUnits, out tabCols, out tabAt);
                List<string> perEnd = TypedFields(tabFields != null ? string.Join(", ", tabFields) : V(t, "Load table columns"));
                if (perEnd.Count == 0) continue;
                string tab = V(t, "Beam ends tab");
                XSheet es = tab.Length == 0 ? null : wb.Sheet(tab);
                if (es == null) { notes.Add("template " + name + " has columns typed per beam end (" + string.Join(", ", perEnd.ToArray()) + ") and no tab of beam ends yet"); continue; }
                var heads = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                for (int c = 0; es.Text(1, c).Trim().Length > 0; c++) heads.Add(es.Text(1, c).Trim());
                var lacking = perEnd.Where(f => !heads.Contains(f)).ToList();
                if (lacking.Count > 0) notes.Add(tab + ": no column yet for " + string.Join(", ", lacking.Select(f => "'" + f + "'").ToArray()) + ", typed per beam end");
                var have = OldTab(wb, tab).Where(r => V(r, "Beam").Length > 0).ToList();
                var missing = new List<string>();
                foreach (var b in config)
                    foreach (string e in new[] { "I", "J" })
                    {
                        if (V(b, "Beam ID").Trim().Length == 0) continue;
                        List<string> mine = ConnsAt(b, e).Select(x => x.Value).Where(m => marks.Contains(m)).Distinct(StringComparer.OrdinalIgnoreCase).ToList();
                        var taken = new HashSet<Dictionary<string, string>>();
                        foreach (string mark in mine)
                        {
                            Dictionary<string, string> row = EndRow(have, V(b, "Beam ID").Trim(), e, mark, mine, taken);
                            if (row == null) missing.Add(V(b, "Beam ID").Trim() + " " + e + (mine.Count > 1 ? " (" + mark + ")" : ""));
                            else taken.Add(row);
                        }
                    }
                if (missing.Count > 0)
                    notes.Add(tab + ": " + missing.Count + " beam end(s) that call a connection of this template have no row yet: " + string.Join(", ", missing.Take(15).ToArray()) + (missing.Count > 15 ? " ..." : ""));
            }
            // a tab the workbook holds hidden whose template is now in use (InUse): a refresh shows it. A tab that is
            // shown and no longer in use is not said: it starts no refresh, and the next one hides it.
            Dictionary<string, string> use = InUse(lib, config, tname => MarksFilled(wb, tname));
            foreach (var t in templates)
            {
                string name = V(t, "Template"), why;
                if (name.Length == 0 || !use.TryGetValue(name, out why)) continue;
                XSheet s = wb.Sheet(name);
                if (s != null && s.Hidden) notes.Add("tab " + name + " is hidden, and " + why);
            }
            // a new name typed for a connection: a refresh gives it, everywhere
            int nameAt, newAt;
            foreach (Rename x in Renames(wb, out nameAt, out newAt))
            {
                if (string.Equals(x.Was, x.Now, StringComparison.Ordinal)) continue;
                if (x.Why.Length > 0) notes.Add("connection " + x.Was + " cannot take the new name '" + x.Now + "' typed on " + ConnectionLib + ": " + x.Why);
                else notes.Add("connection " + (x.Was.Length == 0 ? "in row " + I(x.Row + 1) : x.Was) + " has a new name on " + ConnectionLib + " (" + x.Now + "): a refresh gives it");
            }
            // a connection named on 1 Connections with no row on its template's tab: a refresh writes the row
            foreach (var t in templates)
            {
                string name = V(t, "Template");
                IEnumerable<string> on = name.Length == 0 ? null : MarksOn(wb, name);
                if (on == null) continue;
                var has = new HashSet<string>(on.Select(x => (x ?? "").Trim()), StringComparer.OrdinalIgnoreCase);
                var lacks = lib.Where(l => Same(V(l, "Template"), name) && V(l, "Connection").Length > 0 && !has.Contains(V(l, "Connection"))).Select(l => V(l, "Connection")).ToList();
                if (lacks.Count > 0) notes.Add("connection " + string.Join(", ", lacks.Take(12).ToArray()) + (lacks.Count > 12 ? " ..." : "") + " has no row on tab " + name + " yet: a refresh writes it");
            }
            return notes;
        }

        // The rows of every template's tab that name a connection and hold nothing else: "tab|connection". What a
        // refresh has just added is in this list after it and was not before: Run all stops once for those rows.
        public static List<string> EmptyRows(string workbook)
        {
            var list = new List<string>();
            XWorkbook wb = Open(workbook, 256);
            if (wb.Sheet(TemplatesTab) == null) return list;
            foreach (string name in OldTab(wb, TemplatesTab).Select(t => V(t, "Template")).Where(x => x.Length > 0))
            {
                XSheet s = wb.Sheet(name);
                if (s == null) continue;
                ScheduleCarry c = ScheduleCarry.Read(s);
                if (c == null) continue;
                foreach (var r in c.Rows)
                {
                    string mk = V(r, "Connection").Trim();
                    if (mk.Length == 0) continue;
                    if (!c.Heads.Any(h => V(r, h).Trim().Length > 0)) list.Add(name + "|" + mk);
                }
            }
            return list;
        }

        // The cells typed per beam end that are still blank, on every template's tab of beam ends: "tab|beam|end|column".
        // Run all compares the list before and after its refresh: what is new was listed by that refresh, and the
        // engineer has not had a chance to fill it in.
        public static List<string> BlankEndCells(string workbook)
        {
            var blank = new List<string>();
            XWorkbook wb = Open(workbook, 64);
            if (wb.Sheet(TemplatesTab) == null) return blank;
            foreach (string tab in OldTab(wb, TemplatesTab).Select(t => V(t, "Beam ends tab")).Where(x => x.Length > 0).Distinct(StringComparer.OrdinalIgnoreCase))
            {
                XSheet es = wb.Sheet(tab);
                if (es == null) continue;
                var cols = new List<string>();
                for (int c = 0; es.Text(1, c).Trim().Length > 0; c++) cols.Add(es.Text(1, c).Trim());
                foreach (var r in OldTab(wb, tab))
                {
                    if (V(r, "Beam").Trim().Length == 0) continue;
                    foreach (string f in cols.Where(x => !EndCols.Contains(x, StringComparer.OrdinalIgnoreCase)))
                        if (V(r, f).Trim().Length == 0) blank.Add(tab + "|" + V(r, "Beam").Trim() + "|" + (V(r, "End").Trim().ToUpperInvariant() == "J" ? "J" : "I") + "|" + f);
                }
            }
            return blank;
        }

        // how many beam ends of 2 Beam ends have a connection (Run all stops for them to be chosen while there is none)
        public static int MarkedEnds(string workbook)
        {
            XWorkbook wb = Open(workbook, 64);
            int n = 0;
            foreach (var b in OldTab(wb, ModelConfig)) n += ConnCount(b);
            return n;
        }

        // a template some connection uses takes support reactions (so the model's results have to hold them)
        public static bool TakesReactions(string workbook)
        {
            XWorkbook wb = Open(workbook, 64);
            var used = new HashSet<string>(OldTab(wb, ConnectionLib).Where(c => V(c, "Connection").Length > 0).Select(c => V(c, "Template")), StringComparer.OrdinalIgnoreCase);
            return OldTab(wb, TemplatesTab).Any(t => used.Contains(V(t, "Template")) && Same(V(t, "Forces"), SupportReaction));
        }

        // a column whose label or name is one of the six force names takes that force, unless its unit says it is
        // something else (Fy (ksi) is a yield strength); the rest are typed
        public static string GuessSource(string label, string cell, string unit) { return SourceWords.Guess(label, cell, unit); }

        // ---- a Source read out of a column's label, for the engineer to confirm (2026-12-09, from the test users: an
        // input named "Axial force" in kip was left as typed, and its calc ran on the template's own value).
        // The Source cell then holds the reading with GuessMark after it, and looks like a cell that is still needed:
        //   "Fx ?"            the label says axial (or "Mx ?" for torsion, "Beam section ?" for the beam's section):
        //                     one reading, offered;
        //   "Fy or Fz ?"      the label says shear ("My or Mz ?" for a moment): which axis is the template's to say,
        //                     so nothing is offered (the engineer's choice: a guess only where it cannot be read two ways).
        // Nothing is calculated for the template until the cell holds a choice of the list: the reading, another, or
        // "Typed here". A label that names a capacity, a stress or a dimension is no demand of the model: no reading.
        public const string GuessMark = " ?";

        public static bool IsGuess(string source) { return (source ?? "").TrimEnd().EndsWith("?", StringComparison.Ordinal); }

        // the reading without its mark: "Fx", "Fy or Fz"
        public static string GuessOf(string source) { return (source ?? "").TrimEnd().TrimEnd('?').Trim(); }

        static readonly Regex NoDemand = new Regex(@"\b(capacity|strength|resistance|allowable|available|nominal|permissible|stress|area|modulus|inertia|ratio|factor|lag|plane|planes|coefficient|limit|yield|rupture|length|thickness|width|depth|height|spacing|pitch|gage|gauge|edge|distance|plate|tab|bolt|bolts|weld|welds|eccentricity|arm|diameter|grade|type|check|utili[sz]ation)\b", RegexOptions.IgnoreCase);
        static readonly Regex SectionName = new Regex(@"^(W|S|M|HP|C|MC|L|WT|MT|ST|HSS|PIPE|TS|2L|UB|UC|IPE|HE[ABM]?|PFC|RHS|SHS|CHS)\s*\d", RegexOptions.IgnoreCase);

        // label: the input's label in the template; unit: its unit where one was read; own: the template's own value
        public static string LabelGuess(string label, string unit, string own)
        {
            string t = Regex.Replace(label ?? "", @"\s+", " ").Trim();
            if (t.Length == 0) return "";
            Unit u = null;
            bool known = !string.IsNullOrEmpty(unit) && Units.TryParse(unit, out u);
            string mine = (own ?? "").Trim();
            // the beam's section: a label that says section, shape or size over a value that reads as a rolled shape
            if (!known && Regex.IsMatch(t, @"\b(section|shape|size|profile|member)\b", RegexOptions.IgnoreCase) && SectionName.IsMatch(mine))
                return (Regex.IsMatch(t, @"\b(support\w*|column|girder|carrying|framed)\b", RegexOptions.IgnoreCase) ? "Beam section or Framed-into section" : "Beam section") + GuessMark;
            if (NoDemand.IsMatch(t)) return "";
            bool number = mine.Length == 0 || IsNumber(mine);
            bool force = known ? u.Dim == Dimension.Force : number, moment = known ? u.Dim == Dimension.Moment : number;
            if (force && Regex.IsMatch(t, @"\baxial\b", RegexOptions.IgnoreCase)) return "Fx" + GuessMark;
            if (moment && Regex.IsMatch(t, @"\b(torsion|torsional|torque)\b", RegexOptions.IgnoreCase)) return "Mx" + GuessMark;
            if (force && Regex.IsMatch(t, @"\bshear\b", RegexOptions.IgnoreCase)) return "Fy or Fz" + GuessMark;
            if (moment && Regex.IsMatch(t, @"\b(moment|bending)\b", RegexOptions.IgnoreCase)) return "My or Mz" + GuessMark;
            return "";
        }

        static void Validate(XOutSheet s, string sqref, string list, bool strict)
        {
            var v = new XValidation();
            v.Sqref = sqref; v.List = list; v.Strict = strict;
            s.Validations.Add(v);
        }

        // a tab name Excel takes (31 characters, none of : \ / ? * [ ]), unique in the workbook
        static string TabName(string wanted, HashSet<string> used)
        {
            string b = Regex.Replace(wanted ?? "", @"[:\\/?*\[\]']", " ").Trim();
            if (b.Length == 0) b = "Template";
            if (b.Length > 31) b = b.Substring(0, 31).Trim();
            string n = b;
            for (int i = 2; !used.Add(n); i++)
            {
                string x = " " + i.ToString(Inv);
                n = (b.Length + x.Length > 31 ? b.Substring(0, 31 - x.Length) : b) + x;
            }
            return n;
        }

        // ================================================================= reading them back

        // the saved workbook -> outDir\library\text\*.csv and outDir\Connection_Register.xlsx (both generated)
        public static ExpandResult Expand(string workbook, AnalysisPackage pkg, string outDir, string dcrLimit) { return Expand(workbook, pkg, outDir, dcrLimit, ""); }

        // templatesDir (optional): where the template files are, to read the heading above each load-table column as its guard
        public static ExpandResult Expand(string workbook, AnalysisPackage pkg, string outDir, string dcrLimit, string templatesDir)
        {
            var res = new ExpandResult();
            XWorkbook wb = Open(workbook, 2048);
            var tableMarks = new HashSet<string>(StringComparer.OrdinalIgnoreCase);     // marks whose template takes a load table: one calc each
            // a template whose load table has columns typed per beam end: its tab of beam ends, and those columns
            var typedOf = new Dictionary<string, KeyValuePair<string, List<string>>>(StringComparer.OrdinalIgnoreCase);
            var modes = new HashSet<string>(StringComparer.OrdinalIgnoreCase);      // the calculated labels already read back
            // what a mark's row holds for the columns of its template's table that are typed once per mark: mark -> register column -> value
            var markValues = new Dictionary<string, Dictionary<string, string>>(StringComparer.OrdinalIgnoreCase);
            var rows = new Dictionary<string, List<Dictionary<string, string>>>(StringComparer.OrdinalIgnoreCase);
            foreach (TableDef t in LibrarySchema.Tables) rows[t.Name] = new List<Dictionary<string, string>>();

            List<Dictionary<string, string>> templates = Tab(wb, TemplatesTab, res), cellRows = Tab(wb, CellsTab, res), lib = Tab(wb, ConnectionLib, res),
                model = Tab(wb, ModelConfig, res), outs = Tab(wb, OutputsTab, res), maps = Tab(wb, SignMaps, res), cases = Tab(wb, LoadCases, res);
            var cellOf = new Dictionary<string, Dictionary<string, string>>(StringComparer.OrdinalIgnoreCase);
            foreach (var c in cellRows) cellOf[V(c, "Template") + "\n" + V(c, "Column")] = c;
            var frames = new HashSet<string>(maps.Select(m => V(m, "Frame")).Where(f => f.Length > 0), StringComparer.OrdinalIgnoreCase) { "IDENTITY" };
            foreach (var m in maps.Where(x => V(x, "Frame").Length > 0)) rows["tblFrames"].Add(Strip(m));

            // ---- marks
            var markTemplate = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            // a connection that is named on the tab and has no template yet (or one that is not there): said once,
            // here, and not again as "not on the tab" wherever it is used
            var noTemplate = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var r in lib)
            {
                string mark = V(r, "Connection"), tpl = V(r, "Template");
                if (mark.Length == 0) { if (tpl.Length > 0) res.Error(ConnectionLib, "row " + Xl(r) + " has a template but no connection name"); continue; }
                if (markTemplate.ContainsKey(mark)) { res.Error(ConnectionLib, "connection " + mark + " is listed twice"); continue; }
                if (tpl.Length == 0) { noTemplate.Add(mark); res.Error(ConnectionLib, "connection " + mark + " has no template: choose one in the Template column"); continue; }
                if (!templates.Any(t => Same(V(t, "Template"), tpl))) { noTemplate.Add(mark); res.Error(ConnectionLib, "connection " + mark + ": no template '" + tpl + "' on the Setup Templates tab"); continue; }
                markTemplate[mark] = tpl;
            }
            res.Marks = markTemplate.Count;

            // ---- templates and their schedules
            Progress.Begin("expand", "Reading the workbook's tabs", templates.Count);
            foreach (var t in templates)
            {
                string name = V(t, "Template");
                Progress.Next("expand", name);
                if (name.Length == 0) continue;
                var mine = markTemplate.Where(kv => Same(kv.Value, name)).Select(kv => kv.Key).ToList();
                XSheet s = wb.Sheet(name);
                if (s == null) { if (mine.Count > 0) res.Error(ConnectionLib, "connection " + string.Join(", ", mine.Take(5).ToArray()) + (mine.Count > 5 ? " ..." : "") + " uses template " + name + ", which has no tab yet: run Refresh to make it, then give the connection its row there"); continue; }
                if (mine.Count == 0)
                {
                    // a template no connection uses is left alone; a row on its tab still has to name a known mark
                    for (int r = FirstMarkRow, blanks = 0; r < s.Rows.Count && blanks < 50; r++)
                    {
                        string mark = s.Text(r, 0).Trim();
                        if (mark.Length == 0) { blanks++; continue; }
                        blanks = 0;
                        string of;
                        if (!markTemplate.TryGetValue(mark, out of)) { if (!noTemplate.Contains(mark)) res.Error(name, "row " + (r + 1) + ": connection '" + mark + "' is not on the " + ConnectionLib + " tab"); }
                        else res.Error(name, "row " + (r + 1) + ": connection " + mark + " uses template " + of + " (" + ConnectionLib + "), so its row belongs on that tab");
                    }
                    continue;
                }
                // an entry of the cells given by hand that a refresh set aside (FollowGiven): nothing of this template
                // is calculated until the engineer has looked at it
                foreach (string given in new[] { "Input cells", "Left out cells" })
                {
                    List<string> parked = Parked(V(t, given));
                    if (parked.Count > 0)
                        res.Error(TemplatesTab, "template " + name + ": '" + given + "' has " + (parked.Count == 1 ? "an entry" : I(parked.Count) + " entries") + " marked with a " + ParkMark + " (" + string.Join(", ", parked.Take(4).ToArray()) + (parked.Count > 4 ? " ..." : "") +
                            "). The template's layout changed under " + (parked.Count == 1 ? "it" : "them") + " and a refresh could not tell where the cell went: open the template, correct the address if the cell has moved, take the " + ParkMark + " away, then run Refresh");
                }
                string frame = V(t, "Sign map").Length == 0 ? "IDENTITY" : V(t, "Sign map");
                if (!frames.Contains(frame)) res.Error(TemplatesTab, "template " + name + ": no sign map '" + frame + "' on the Setup Sign maps tab");
                string forces = V(t, "Forces").Length == 0 ? EndForces : V(t, "Forces");
                if (!Same(forces, EndForces) && !Same(forces, SupportReaction)) res.Error(TemplatesTab, "template " + name + ": Forces is '" + EndForces + "' or '" + SupportReaction + "' (got '" + forces + "')");
                string loads = V(t, "Loads").Length == 0 ? "Envelope" : V(t, "Loads");
                if (!Same(loads, "Envelope") && !Same(loads, "All cases") && !Same(loads, LargestRow) && !Same(loads, ExtremeRows))
                    res.Error(TemplatesTab, "template " + name + ": Loads is Envelope, All cases, " + LargestRow + " or " + ExtremeRows + " (got '" + loads + "')");
                // the columns of its load table: as the tab's Source row has them, where the tab shows the table; else
                // as "Load table columns" on Setup Templates lists them
                string[] tabFields, tabUnits, tabCols;
                int[] tabAt;
                TabTable(s, t, name, cellOf, res, out tabFields, out tabUnits, out tabCols, out tabAt);
                var perMark = new List<KeyValuePair<int, string>>();      // a table column typed once per mark: its column on the tab, its heading
                for (int k = 0; tabFields != null && k < tabFields.Length; k++)
                    if (LoadTable.IsMarkTyped(tabFields[k])) perMark.Add(new KeyValuePair<int, string>(tabAt[k], tabCols[k]));
                List<string> perEnd = TypedFields(tabFields != null ? string.Join(", ", tabFields) : V(t, "Load table columns"));
                if (perEnd.Count > 0) typedOf[name] = new KeyValuePair<string, List<string>>(V(t, "Beam ends tab"), perEnd);
                bool makesModel = V(t, "Makes a model").StartsWith("Y", StringComparison.OrdinalIgnoreCase);
                var trow = Row("Template", name, "File", V(t, "File"), "Sha256", V(t, "Sha256"), "Shape", "single_case", "Basis", LoadSets.Text(LoadSets.Of(V(t, LoadSetsCol))), "Model", makesModel ? "Y" : "", "ModelMacro", makesModel ? V(t, "Model macro") : "");
                rows["tblTemplates"].Add(trow);
                res.Templates++;
                if (V(t, "Load table at").Length > 0)
                {
                    trow["Shape"] = "case_table";
                    foreach (string mk in mine) tableMarks.Add(mk);
                    LoadTableInputs(t, name, templatesDir, rows["tblInputs"], trow, res, tabFields, tabUnits, tabCols);
                }

                // the columns
                var typed = new List<KeyValuePair<int, string[]>>();     // column index -> param name, unit
                var blocks = new List<KeyValuePair<int, string[]>>();    // a table column: column index -> sheet, range, unit, heading
                bool support = false;
                // whether anything of the model's forces goes into this template, and the typed columns that look like
                // a load by their unit (a calc that takes none runs on what is typed, the same for every load case)
                bool takesForce = V(t, "Load table at").Length > 0;
                var loadish = new List<string>();
                for (int c = 1; s.Text(HeaderRow, c).Trim().Length > 0; c++)
                {
                    string col = s.Text(HeaderRow, c).Trim(), source = s.Text(SourceRow, c).Trim(), unit = s.Text(UnitRow, c).Trim();
                    Dictionary<string, string> cell;
                    if (!cellOf.TryGetValue(name + "\n" + col, out cell)) { res.Error(name, "column '" + col + "' is not one of the template's inputs (was its heading changed? see " + CellsTab + ")"); continue; }
                    if (V(cell, "Kind") == LoadKind) continue;        // a column of the template's load table: read above
                    if (source.Length == 0) source = Typed;
                    if (Same(source, Own)) continue;
                    if (IsGuess(source))
                    {
                        string g = GuessOf(source);
                        bool one = g.IndexOf(" or ", StringComparison.Ordinal) < 0;
                        res.Error(name, "column '" + col + "': " + (one ? "its Source is read from the label and not confirmed yet (" + g + "?)" : "its label reads as a value of the model, and the tool cannot tell which (" + g + "?)") +
                            ": choose " + (one ? g : "one") + " in the column's Source row, or '" + Typed + "' if its value is typed (the + above the headings opens the row)");
                        continue;
                    }
                    string[] known = Sources.FirstOrDefault(x => Same(x[0], source));
                    if (known == null) { res.Error(name, "column '" + col + "': Source '" + source + "' is not one of the choices"); continue; }
                    if (unit.Length > 0) { Unit u0; if (!Units.TryParse(unit, out u0)) { res.Error(name, "column '" + col + "': '" + unit + "' is not a unit CalcFlow knows"); continue; } }
                    if (V(cell, "Cell").IndexOf(':') >= 0)
                    {
                        // a block of the template typed as one table: an input per cell, each mark's table spread over them
                        if (!Same(source, Typed)) { res.Error(name, "column '" + col + "' is a table (" + V(cell, "Cell") + "): its Source is '" + Typed + "'"); continue; }
                        int bc0, br0, bc1, br1;
                        string[] ends = V(cell, "Cell").Split(':');
                        if (ends.Length != 2 || !Xlsx.ParseRef(ends[0], out bc0, out br0) || !Xlsx.ParseRef(ends[1], out bc1, out br1) || br0 < 0 || br1 < br0 || bc1 < bc0)
                        { res.Error(CellsTab, "template " + name + ", column '" + col + "': '" + V(cell, "Cell") + "' is not a range"); continue; }
                        for (int br = br0; br <= br1; br++)
                            for (int bc = bc0; bc <= bc1; bc++)
                            {
                                var bi = Row("Template", name, "Sheet", V(cell, "Sheet"), "Cell", Xlsx.Ref(br, bc), "Unit", unit, "Binding", "param:" + ParamName(V(t, "Sheet"), V(cell, "Sheet"), Xlsx.Ref(br, bc)), "PerCase", "N", "Required", "N");
                                bi["GuardCell"] = V(cell, "Label cell"); bi["GuardText"] = V(cell, "Label");      // the block's one label guards each of its cells
                                rows["tblInputs"].Add(bi);
                            }
                        blocks.Add(new KeyValuePair<int, string[]>(c, new[] { V(cell, "Sheet"), V(cell, "Cell"), unit, col }));
                        continue;
                    }
                    var input = Row("Template", name, "Sheet", V(cell, "Sheet"), "Cell", V(cell, "Cell"), "GuardCell", V(cell, "Label cell"), "GuardText", V(cell, "Label"), "Unit", unit);
                    // the cell holds a formula in the template, and the engineer chose to fill it: said to the plan
                    if (V(cell, "Formula").Length > 0) input["Overwrites"] = "Y";
                    if (Same(source, Typed))
                    {
                        string param = ParamName(V(t, "Sheet"), V(cell, "Sheet"), V(cell, "Cell"));
                        input["Binding"] = "param:" + param; input["PerCase"] = "N"; input["Required"] = "N";
                        typed.Add(new KeyValuePair<int, string[]>(c, new[] { param, unit, col, V(cell, "Kind"), V(cell, "Template value") }));
                        Unit lu;
                        if (unit.Length > 0 && Units.TryParse(unit, out lu) && (lu.Dim == Dimension.Force || lu.Dim == Dimension.Moment)) loadish.Add("'" + col + "' (" + unit + ")");
                    }
                    else
                    {
                        if (known[1].StartsWith("load:", StringComparison.Ordinal)) takesForce = true;
                        input["Binding"] = known[1]; input["Required"] = "Y";
                        input["PerCase"] = known[1].StartsWith("load:", StringComparison.Ordinal) || known[1].StartsWith("case:", StringComparison.Ordinal) ? "Y" : "N";
                        if (known[1].StartsWith("load:", StringComparison.Ordinal) && unit.Length == 0)
                            res.Error(name, "column '" + col + "' takes " + source + ": give its unit in the Unit row (kip, lbf, kN; kip-in, kip-ft, kN-m ...)");
                        if (known[1].StartsWith("pkg:support.", StringComparison.Ordinal)) support = true;
                    }
                    rows["tblInputs"].Add(input);
                }
                // (found by the test users, 2026-12-08: a check ran on the template's own 20 kip at every beam end, and
                // nothing said that no force of the model went into it)
                if (!takesForce && loadish.Count > 0)
                    res.Warn(name, "no column of this template takes a force of the model, so its calcs run on what is typed, the same for every beam end and load case. " +
                        (loadish.Count == 1 ? "Column " + loadish[0] + " is typed and has" : "Columns " + string.Join(", ", loadish.Take(6).ToArray()) + " are typed and have") +
                        " a force unit: if the model's force belongs there, choose Fx ... Mz in the column's Source row (the + above the headings opens it)");

                // the rows: one per mark
                var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                int blankRun = 0;
                for (int r = FirstMarkRow; r < s.Rows.Count && blankRun < 50; r++)
                {
                    string mark = s.Text(r, 0).Trim();
                    if (mark.Length == 0) { blankRun++; continue; }
                    blankRun = 0;
                    string of;
                    if (!markTemplate.TryGetValue(mark, out of)) { if (!noTemplate.Contains(mark)) res.Error(name, "row " + (r + 1) + ": connection '" + mark + "' is not on the " + ConnectionLib + " tab"); continue; }
                    if (!Same(of, name)) { res.Error(name, "row " + (r + 1) + ": connection " + mark + " uses template " + of + " (" + ConnectionLib + "), so its row belongs on that tab"); continue; }
                    if (!seen.Add(mark)) { res.Error(name, "connection " + mark + " has two rows: keep one"); continue; }
                    foreach (var tc in typed)
                    {
                        string v = s.Text(r, tc.Key).Trim();
                        // text where the template's cell holds a number (2026-12-09: it was found at the run only, as
                        // #VALUE! with no input named; "0,625" was taken for 625 by the program that calculates)
                        // An input that takes text as well says so in its Unit row: text (the engineer's choice,
                        // 2026-12-09, when the check stopped a real input whose template value is a number).
                        if (v.Length > 0 && tc.Value[3] == "number" && !Same(v, Blank) && !IsNumber(v) && !TakesText(tc.Value[1]))
                        {
                            res.Error(name, "connection " + mark + ", column '" + tc.Value[2] + "': '" + Short(v, 40) + "' is text, and the template's cell holds a number" + (tc.Value[4].Length > 0 && tc.Value[4].Length <= 24 ? " (" + tc.Value[4] + ")" : "") +
                                ": type a number, with a point before the decimals (0.625), or " + Blank + " to empty the cell. If this input takes text as well, type " + TextUnit + " in the column's Unit row (the + above the headings opens it)");
                            continue;
                        }
                        if (v.Length > 0) rows["tblParams"].Add(Row("Type", mark, "Step", "", "Param", tc.Value[0], "Default", v, "Unit", tc.Value[1], "Notes", tc.Value[2]));
                    }
                    foreach (var bk in blocks) TableParams(s.Text(r, bk.Key), bk.Value, V(t, "Sheet"), mark, name, r + 1, rows["tblParams"], res);
                    foreach (var pm in perMark)
                    {
                        string v = s.Text(r, pm.Key).Trim();
                        if (v.Length == 0) res.Warn(name, "connection " + mark + ": '" + pm.Value + "' is blank, so its cells in the template's table are left empty");
                        if (!markValues.ContainsKey(mark)) markValues[mark] = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                        markValues[mark][EndColumn(name, LoadTable.MarkTyped(pm.Value))] = v.Length == 0 ? Blank : v;
                    }
                    rows["tblTypes"].Add(Row("Type", mark, "Description", V(lib.First(x => Same(V(x, "Connection"), mark)), "Description"), "Slots", support ? "support" : ""));
                    rows["tblSteps"].Add(Row("Type", mark, "Step", "1", "Template", name, "Demand", Same(loads, "All cases") ? "per_combo" : Same(loads, LargestRow) ? "abs_envelope" : Same(loads, ExtremeRows) ? "minmax_envelope" : "concurrent_envelope", "Slot", Same(forces, SupportReaction) ? LibrarySchema.ReactionSlot : "this", "Frame", frame));
                }
                foreach (string mark in mine.Where(x => !seen.Contains(x)))
                    res.Error(name, "connection " + mark + " has no row on this tab: add one (" + ConnectionLib + " says it uses this template)");

                // what is read back
                int used = 0;
                foreach (var o in outs.Where(x => Same(V(x, "Template"), name) && V(x, "Use").StartsWith("Y", StringComparison.OrdinalIgnoreCase)))
                {
                    used++;
                    string kind = V(o, "Kind").ToLowerInvariant();
                    if (kind == "health" && V(o, "Expect").Length == 0) res.Error(OutputsTab, name + ", " + V(o, "Result") + ": a health result needs Expect (the value it must have, e.g. TRUE)");
                    rows["tblOutputs"].Add(Row("Template", name, "Sheet", V(o, "Sheet"), "Cell", V(o, "Cell"), "GuardCell", V(o, "Label cell"), "GuardText", V(o, "Label"),
                        "Output", V(o, "Result"), "Kind", kind, "Check", V(o, "Check").Length > 0 ? V(o, "Check") : V(o, "Result"), "Expect", V(o, "Expect"),
                        "PerCase", V(o, "Per row").StartsWith("Y", StringComparison.OrdinalIgnoreCase) ? "Y" : "N"));
                    // what a calculated label reads in each calc is read back beside its result (once a label)
                    if (TemplateBook.IsFormulaGuard(V(o, "Label")) && V(o, "Label cell").Length > 0 && modes.Add(name + "\n" + V(o, "Sheet") + "\n" + V(o, "Label cell")))
                        rows["tblOutputs"].Add(Row("Template", name, "Sheet", V(o, "Sheet"), "Cell", V(o, "Label cell"), "GuardCell", V(o, "Label cell"), "GuardText", V(o, "Label"),
                            "Output", ModeOutput(V(o, "Sheet"), V(o, "Label cell")), "Kind", "value", "Check", "", "Expect", "", "PerCase", "N"));
                }
                if (used == 0 && mine.Count > 0 && !makesModel) res.Error(OutputsTab, "template " + name + " has no result with Use = Y: nothing would be read back");
            }

            Progress.End("expand");

            // ---- a workbook with no model (a master): its set-up is what there is to check. Nothing is written.
            if (pkg == null)
            {
                int idle = templates.Count(t => V(t, "Template").Length > 0 && !markTemplate.Values.Any(x => Same(x, V(t, "Template"))));
                if (markTemplate.Count == 0) res.Warn(ConnectionLib, "no connection is named yet: there is nothing to check. Name each connection and choose its template");
                else if (idle > 0) res.Warn(TemplatesTab, I(idle) + " template(s) have no connection yet: their set-up is not checked until one uses them");
                HiddenNotes(wb, res);
                return res;
            }

            // ---- 2 Beam ends -> the register: every member end of the model, and for an end with connections a row for
            // each of them (2026-12-09: up to three at an end), each with its mark and an id of its own
            var marked = new Dictionary<string, List<string[]>>(StringComparer.Ordinal);     // "member|A" -> each connection: mark, frames into, comment, place
            var inConfig = new HashSet<int>();
            foreach (var b in model)
            {
                int id, ni, nj;
                if (!int.TryParse(V(b, "Beam ID"), NumberStyles.Integer, Inv, out id)) { if (ConnCount(b) > 0) res.Error(ModelConfig, "row " + Xl(b) + " has a connection but no Beam ID"); continue; }
                if (!inConfig.Add(id)) { res.Error(ModelConfig, "beam " + id + " has two rows: keep one"); continue; }
                PkgMember m;
                bool known = pkg.Members.TryGetValue(id, out m);
                foreach (string e in new[] { "I", "J" })
                {
                    List<KeyValuePair<int, string>> at = ConnsAt(b, e);
                    if (at.Count == 0) continue;
                    if (!known) { res.Error(ModelConfig, "beam " + id + " is not in the model (renumbered or removed?), but has connection " + string.Join(", ", at.Select(x => x.Value).ToArray()) + " at end " + e); continue; }
                    int node = e == "I" ? m.NodeA : m.NodeB;
                    string into = V(b, "Frames into " + e);
                    var here = new List<string[]>();
                    foreach (var c in at)
                    {
                        string mark = c.Value;
                        if (!markTemplate.ContainsKey(mark)) { if (!noTemplate.Contains(mark)) res.Error(ModelConfig, "beam " + id + ", end " + e + ": connection '" + mark + "' is not on the " + ConnectionLib + " tab"); continue; }
                        if (here.Any(x => Same(x[0], mark))) { res.Error(ModelConfig, "beam " + id + ", end " + e + ": connection " + mark + " is chosen twice at this end: clear one of the two cells"); continue; }
                        here.Add(new[] { mark, into, V(b, "Comment"), I(c.Key) });
                    }
                    if (here.Count == 0) continue;
                    int fi;
                    if (into.Length > 0 && (!int.TryParse(into, NumberStyles.Integer, Inv, out fi) || pkg.EndAt(node, fi) == null))
                        res.Error(ModelConfig, "beam " + id + ", end " + e + ": 'Frames into' " + into + " is not a member at joint " + node);
                    marked[I(id) + "|" + (e == "I" ? "A" : "B")] = here;
                }
                if (known && int.TryParse(V(b, "Node I"), NumberStyles.Integer, Inv, out ni) && int.TryParse(V(b, "Node J"), NumberStyles.Integer, Inv, out nj) && (ni != m.NodeA || nj != m.NodeB))
                    res.Warn(ModelConfig, "beam " + id + " runs from joint " + m.NodeA + " to " + m.NodeB + " in the model, not " + ni + " to " + nj + " as on its row (a new revision?): ends I and J follow the model");
            }
            // what was typed per beam end, by template: the rows of the template's tab of beam ends
            var typedRows = new Dictionary<string, List<Dictionary<string, string>>>(StringComparer.OrdinalIgnoreCase);
            foreach (var kv in typedOf)
            {
                var ofEnds = new List<Dictionary<string, string>>();
                typedRows[kv.Key] = ofEnds;
                if (kv.Value.Key.Length == 0 || wb.Sheet(kv.Value.Key) == null)
                { res.Error(TemplatesTab, "template " + kv.Key + " has columns typed per beam end (" + string.Join(", ", kv.Value.Value.ToArray()) + ") and no tab of beam ends yet: run Refresh, then fill the tab in"); continue; }
                XSheet es = wb.Sheet(kv.Value.Key);
                var heads = new HashSet<string>(Xlsx.Headings);
                for (int c = 0; es.Text(1, c).Trim().Length > 0; c++) heads.Add(es.Text(1, c).Trim());
                var lacking = kv.Value.Value.Where(f => !heads.Contains(f)).ToList();
                if (lacking.Count > 0)
                    res.Error(kv.Value.Key, "template " + kv.Key + " now has " + string.Join(", ", lacking.Select(f => "'" + f + "'").ToArray()) + " typed per beam end, and this tab has no column for it yet: run Refresh, then fill it in");
                foreach (var r in Tab(wb, kv.Value.Key, res))
                    if (V(r, "Beam").Length > 0) ofEnds.Add(r);
            }
            var conns = new List<Dictionary<string, string>>();
            foreach (PkgEnd e in pkg.Ends.Values.OrderBy(x => x.Node).ThenBy(x => x.Member).ThenBy(x => x.End, StringComparer.Ordinal))
            {
                List<string[]> list;
                if (!marked.TryGetValue(I(e.Member) + "|" + e.End, out list))
                {
                    conns.Add(Row("Connection", RegisterSchema.ConnectionId(e.Node, e.Member, e.End), "Node", I(e.Node), "Member", I(e.Member), "End", e.End, "Type", "", "Support", "", "Group", "", "Comment", ""));
                    continue;
                }
                string letter = e.End == "B" ? "J" : "I";
                var given = new HashSet<Dictionary<string, string>>();       // the rows of beam-end tabs given to a connection of this end
                foreach (string[] mk in list)
                {
                    var conn = Row("Connection", RegisterSchema.ConnectionId(e.Node, e.Member, e.End, int.Parse(mk[3], Inv)), "Node", I(e.Node), "Member", I(e.Member), "End", e.End,
                        "Type", mk[0], "Support", mk[1], "Group", tableMarks.Contains(mk[0]) ? mk[0] : "", "Comment", mk[2]);
                    string tplOf;
                    KeyValuePair<string, List<string>> typed;
                    if (markTemplate.TryGetValue(mk[0], out tplOf) && typedOf.TryGetValue(tplOf, out typed) && typedRows[tplOf].Count + (wb.Sheet(typed.Key) == null ? 0 : 1) > 0)
                    {
                        string where = "beam " + I(e.Member) + ", end " + letter;
                        // (the connections of this template at this end: each has its own row on the template's tab)
                        string t0 = tplOf;
                        List<string> same = list.Select(x => x[0]).Where(x => markTemplate.ContainsKey(x) && Same(markTemplate[x], t0)).ToList();
                        Dictionary<string, string> mine1 = EndRow(typedRows[tplOf], I(e.Member), letter, mk[0], same, given);
                        if (mine1 == null) res.Error(typed.Key, where + " calls " + mk[0] + " and has no row on this tab: run Refresh, then fill its row in");
                        else given.Add(mine1);
                        foreach (string f in typed.Value)
                        {
                            string v = mine1 == null ? "" : V(mine1, f);
                            if (mine1 != null && v.Length == 0) res.Warn(typed.Key, where + (same.Count > 1 ? " (" + mk[0] + ")" : "") + ": '" + f + "' is blank, so its cell in the template is left empty");
                            conn[EndColumn(tplOf, f)] = v.Length == 0 ? Blank : v;
                        }
                    }
                    // a table column typed once per mark: every beam end that calls the mark carries the mark's value
                    Dictionary<string, string> ofMark;
                    if (markValues.TryGetValue(mk[0], out ofMark)) foreach (var mv in ofMark) conn[mv.Key] = mv.Value;
                    conns.Add(conn);
                }
            }
            var missing = pkg.Members.Keys.Where(k => !inConfig.Contains(k)).OrderBy(k => k).ToList();
            if (missing.Count > 0)
                res.Warn(ModelConfig, missing.Count + " member(s) of the model have no row (new in this revision?): " + string.Join(", ", missing.Take(15).Select(I).ToArray()) + (missing.Count > 15 ? " ..." : "") + ". Copy them from Model_Data.xlsx, tab Members");
            res.Connections = marked.Count;
            if (marked.Count == 0) res.Error(ModelConfig, "no beam end has a connection yet: choose a connection in Connection I or Connection J");

            // ---- written: the library text and the register
            res.LibraryFolder = Path.Combine(outDir, "library");
            string text = Path.Combine(res.LibraryFolder, Library.TextFolder);
            Directory.CreateDirectory(text);
            foreach (TableDef t in LibrarySchema.Tables) Library.WriteCsv(Path.Combine(text, t.File), t, rows[t.Name]);
            var combos = cases.Where(c => V(c, "LC").Length > 0)
                .Select(c => Row("LC", V(c, "LC"), "Title", V(c, "Title"), "Kind", V(c, "Kind"), "Use", V(c, "Use").StartsWith("Y", StringComparison.OrdinalIgnoreCase) ? "Y" : "N", "Basis", LoadSets.Text(LoadSets.Of(V(c, LoadSetsCol))))).ToList();
            if (!combos.Any(c => c["Use"] == "Y")) res.Error(LoadCases, "no load case has Use = Y");
            LoadSetProblems(templates, rows["tblTemplates"], combos.Where(c => c["Use"] == "Y").ToList(), res);
            var settings = new List<Dictionary<string, string>>
            {
                Row("Setting", "DcrLimit", "Value", string.IsNullOrEmpty(dcrLimit) ? "1.0" : dcrLimit),
                Row("Setting", "GoverningK", "Value", "5"),
                Row("Setting", "Package", "Value", pkg.Folder)
            };
            res.RegisterPath = Path.Combine(outDir, "Connection_Register.xlsx");
            if (File.Exists(res.RegisterPath)) File.Delete(res.RegisterPath);
            Register.WriteTables(res.RegisterPath, conns, new List<Dictionary<string, string>>(), combos, settings, markTemplate.Keys.ToList());
            HiddenNotes(wb, res);
            return res;
        }

        // a line about a tab the workbook holds hidden says so (a project's workbook shows the template tabs in use)
        static void HiddenNotes(XWorkbook wb, ExpandResult res)
        {
            foreach (string[] p in res.Problems)
            {
                XSheet on = wb.Sheet(p[1]);
                if (on != null && on.Hidden) p[2] += " (this tab is hidden: in Excel, right-click a tab and choose Unhide)";
            }
        }

        // the name of a typed cell's parameter: c_B4, and c_Sheet2_B4 on another sheet of the workbook
        static string ParamName(string templateSheet, string sheet, string cell)
        {
            return "c_" + (sheet.Length == 0 || Same(sheet, templateSheet) ? "" : Regex.Replace(sheet, @"[^A-Za-z0-9]+", "_") + "_") + cell;
        }

        // a table typed in one cell ("1.5, 1.5; 1.5, 10.5": rows separated by ; or a line break, values by ,) -> a value
        // for every cell of its block; the cells it does not reach are emptied. block: sheet, range, unit, heading
        static void TableParams(string text, string[] block, string templateSheet, string mark, string tab, int xlRow, List<Dictionary<string, string>> pars, ExpandResult res)
        {
            if (text.Trim().Length == 0) return;      // nothing typed: the template's own block stays
            int c0, r0, c1, r1;
            string[] ends = block[1].Split(':');
            Xlsx.ParseRef(ends[0], out c0, out r0);
            Xlsx.ParseRef(ends[1], out c1, out r1);
            int wide = c1 - c0 + 1, high = r1 - r0 + 1;
            var lines = new List<string[]>();
            if (!Same(text, Blank))
                foreach (string line in text.Split(new[] { ';', '\n', '\r' }, StringSplitOptions.RemoveEmptyEntries))
                {
                    if (line.Trim().Length == 0) continue;
                    string[] vals = line.Split(',', '\t').Select(x => x.Trim()).ToArray();
                    if (vals.Length != wide)
                    { res.Error(tab, "row " + xlRow + ", column '" + block[3] + "': a row of its table holds " + vals.Length + " value(s) (" + line.Trim() + "); the template's block " + block[1] + " is " + wide + " wide"); return; }
                    lines.Add(vals);
                }
            if (lines.Count > high)
            { res.Error(tab, "row " + xlRow + ", column '" + block[3] + "': its table has " + lines.Count + " rows; the template's block " + block[1] + " holds " + high); return; }
            for (int r = 0; r < high; r++)
                for (int c = 0; c < wide; c++)
                {
                    string v = r < lines.Count && lines[r][c].Length > 0 ? lines[r][c] : Blank;
                    pars.Add(Row("Type", mark, "Step", "", "Param", ParamName(templateSheet, block[0], Xlsx.Ref(r0 + r, c0 + c)), "Default", v, "Unit", v == Blank ? "" : block[2], "Notes", block[3]));
                }
        }

        // the load table of a Templates row -> one per-row input for each of its columns
        // The columns of a template's load table as its tab has them: for each place in the table, the field its Source
        // stands for ("-" where the tab has no column), its Unit, its heading on the tab and its column there. All null when the tab
        // does not show the table (a workbook from before it did, or a table given by hand on Setup Templates).
        static void TabTable(XSheet s, Dictionary<string, string> t, string name, Dictionary<string, Dictionary<string, string>> cellOf, ExpandResult res, out string[] fields, out string[] units, out string[] heads, out int[] at)
        {
            fields = null; units = null; heads = null; at = null;
            int c0, r0;
            if (s == null || !Xlsx.ParseRef(V(t, "Load table at"), out c0, out r0)) return;
            var found = new List<string[]>();       // offset, field, unit, heading
            for (int c = 1; s.Text(HeaderRow, c).Trim().Length > 0; c++)
            {
                string col = s.Text(HeaderRow, c).Trim();
                Dictionary<string, string> cell;
                int cc, cr;
                if (!cellOf.TryGetValue(name + "\n" + col, out cell) || V(cell, "Kind") != LoadKind || !Xlsx.ParseRef(V(cell, "Cell"), out cc, out cr) || cc < c0) continue;
                string source = s.Text(SourceRow, c).Trim();
                string f = source.Length == 0 ? "-" : TableField(source, col);
                if (f == null)
                {
                    res.Error(name, "column '" + col + "' is a column of the template's table: its Source is one of " + string.Join(", ", TableSources.Select(x => x[0]).ToArray()) + " (got '" + source + "')");
                    f = "-";
                }
                found.Add(new[] { I(cc - c0), f, s.Text(UnitRow, c).Trim(), col, I(c) });
            }
            if (found.Count == 0) return;
            int n = found.Max(x => int.Parse(x[0], Inv)) + 1;
            fields = Enumerable.Repeat("-", n).ToArray(); units = Enumerable.Repeat("", n).ToArray(); heads = Enumerable.Repeat("", n).ToArray(); at = new int[n];
            foreach (var x in found) { int k = int.Parse(x[0], Inv); fields[k] = x[1]; units[k] = x[2]; heads[k] = x[3]; at[k] = int.Parse(x[4], Inv); }
        }

        // tabFields, tabUnits, tabCols: the table's columns as the template's tab has them (TabTable); null: as the
        // Templates row lists them
        static void LoadTableInputs(Dictionary<string, string> t, string name, string templatesDir, List<Dictionary<string, string>> inputs, Dictionary<string, string> trow, ExpandResult res,
            string[] tabFields, string[] tabUnits, string[] tabCols)
        {
            string at = V(t, "Load table at"), sheet = V(t, "Sheet");
            int col, row;
            if (!Regex.IsMatch(at, @"^\$?[A-Za-z]{1,3}\$?\d+$") || !Xlsx.ParseRef(at, out col, out row) || row < 0)
            { res.Error(TemplatesTab, "template " + name + ": 'Load table at' is the first cell of the table, like B12 (got '" + at + "')"); return; }
            int max;
            if (!int.TryParse(V(t, "Max rows"), NumberStyles.Integer, Inv, out max) || max <= 0)
                res.Error(TemplatesTab, "template " + name + ": give 'Max rows', the number of load rows its table holds");
            else trow["MaxCases"] = I(max);
            bool onTab = tabFields != null;
            string[] fields = onTab ? tabFields : V(t, "Load table columns").Split(',').Select(x => x.Trim()).ToArray();
            if (fields.Length == 0 || fields.All(f => f.Length == 0)) { res.Error(TemplatesTab, "template " + name + ": give 'Load table columns', the table's columns in order (Beam, Node, LC, Fx ...)"); return; }
            TemplateBook book = null;
            if (!string.IsNullOrEmpty(templatesDir))
            {
                string file = Path.Combine(templatesDir, V(t, "File"));
                if (File.Exists(file)) { try { book = TemplateBook.Open(file); } catch (Exception) { book = null; } }
            }
            TSheet ts = book == null ? null : book.Sheet(sheet);
            bool any = false;
            for (int k = 0; k < fields.Length; k++)
            {
                string f = fields[k];
                if (f.Length == 0 || f == "-") continue;
                if (!onTab && LoadTable.IsMarkTyped(f)) { res.Error(TemplatesTab, "template " + name + ": load table column " + f + " is typed once per connection, which needs the table's columns on the template's tab: run Refresh"); continue; }
                string[] known = LoadTable.IsTyped(f) || LoadTable.IsMarkTyped(f) ? new[] { f, "reg:" + EndColumn(name, f) } : TableFields.FirstOrDefault(x => Same(x[0], f));
                if (known == null) { res.Error(TemplatesTab, "template " + name + ": load table column '" + f + "' is not one of " + string.Join(", ", TableFields.Select(x => x[0]).ToArray()) + ", or a name of your own in square brackets for a column typed per beam end, like [Stiffened?]"); continue; }
                bool force = known[1].StartsWith("load:F", StringComparison.Ordinal), moment = known[1].StartsWith("load:M", StringComparison.Ordinal);
                string unit = force ? V(t, "Force unit") : moment ? V(t, "Moment unit") : "";
                if (onTab && (force || moment)) unit = tabUnits[k];
                if ((force || moment) && unit.Length == 0)
                {
                    if (onTab) res.Error(name, "column '" + tabCols[k] + "' takes " + known[0] + ": give its unit in the Unit row (kip, lbf, kN; kip-in, kip-ft, kN-m ...)");
                    else res.Error(TemplatesTab, "template " + name + ": its load table takes " + known[0] + ": give the '" + (force ? "Force unit" : "Moment unit") + "' (kip, kN ...; kip-in, kip-ft, kN-m ...)");
                    continue;
                }
                if (unit.Length > 0) { Unit u; if (!Units.TryParse(unit, out u)) { res.Error(onTab ? name : TemplatesTab, (onTab ? "column '" + tabCols[k] + "'" : "template " + name) + ": '" + unit + "' is not a unit CalcFlow knows"); continue; } }
                var input = Row("Template", name, "Sheet", sheet, "Cell", Xlsx.Ref(row, col + k), "Unit", unit, "Binding", known[1], "PerCase", "Y", "Required", "Y");
                // the heading above the column guards it, when the template is at hand
                // (the nearest text within four rows: under a heading merged over two rows the cell right above is empty)
                for (int up = 1; ts != null && up <= 4 && row - up >= 0; up++)
                {
                    string head = TemplateBook.TextOf(ts, row - up, col + k);
                    if (head.Trim().Length == 0) continue;
                    input["GuardCell"] = Xlsx.Ref(row - up, col + k); input["GuardText"] = head;
                    break;
                }
                inputs.Add(input);
                any = true;
            }
            if (!any) res.Error(onTab ? name : TemplatesTab, onTab ? "no column of the template's table is filled by the tool: choose what fills them in the Source row (Beam number, Fx ...)" : "template " + name + ": its load table has no column the tool fills");
        }

        // The load sets, held against one another (2026-12-10). A set name typed two ways would leave a case out of a
        // calc without a word, so:
        //   - a template in use whose sets no case in use is in: an error when every case names a set (it would get
        //     no case), a warning when some name none (it gets those, as every template does);
        //   - a case all of whose sets no template takes, while templates do take sets: a warning (the templates that
        //     name sets leave it out).
        // templates: every row of Setup Templates; inUse: the templates that are calculated, as the library has them;
        // used: the load cases with Use = Y, as the register has them.
        static void LoadSetProblems(List<Dictionary<string, string>> templates, List<Dictionary<string, string>> inUse, List<Dictionary<string, string>> used, ExpandResult res)
        {
            if (used.Count == 0) return;
            int blank = used.Count(c => LoadSets.Of(c["Basis"]).Count == 0);
            foreach (var t in inUse)
            {
                List<string> want = LoadSets.Of(V(t, "Basis"));
                if (want.Count == 0 || used.Any(c => LoadSets.Shares(want, LoadSets.Of(c["Basis"])))) continue;
                string sets = "'" + string.Join("', '", want.ToArray()) + "'";
                if (blank == 0) res.Error(LoadCases, "template " + V(t, "Template") + ": no load case in use is in its load set" + (want.Count == 1 ? " " : "s ") + sets);
                else res.Warn(LoadCases, "template " + V(t, "Template") + ": no load case in use is in its load set" + (want.Count == 1 ? " " : "s ") + sets + "; it gets only the " + I(blank) + " load case(s) that name no set");
            }
            var taken = new List<string>();
            foreach (var t in templates) foreach (string n in LoadSets.Of(V(t, LoadSetsCol))) if (!taken.Contains(n, StringComparer.OrdinalIgnoreCase)) taken.Add(n);
            if (taken.Count == 0) return;
            var stray = new Dictionary<string, List<string>>(StringComparer.OrdinalIgnoreCase);     // the sets of such a case -> the cases
            foreach (var c in used)
            {
                List<string> has = LoadSets.Of(c["Basis"]);
                if (has.Count == 0 || LoadSets.Shares(taken, has)) continue;
                string key = LoadSets.Text(has);
                if (!stray.ContainsKey(key)) stray[key] = new List<string>();
                stray[key].Add(c["LC"]);
            }
            foreach (var kv in stray)
                res.Warn(LoadCases, "load case" + (kv.Value.Count == 1 ? " " : "s ") + string.Join(", ", kv.Value.Take(20).ToArray()) + (kv.Value.Count > 20 ? " ..." : "") + (kv.Value.Count == 1 ? " is" : " are") + " in the load set '" + kv.Key
                    + "', which no template takes (the templates take " + LoadSets.Text(taken) + "); the templates that name sets leave " + (kv.Value.Count == 1 ? "it" : "them") + " out");
        }

        // ================================================================= naming a connection, and renaming one

        // How a connection is named (the engineer's choice, 2026-12-29): what is joined first, so that the list on
        // 2 Beam ends, which is in the order of the names, has the weld and the anchorage of one kind of joint side
        // by side; then the check; then which one: a weld size, the anchors, a running number, or the detail and mark
        // of a drawing. The card is a row of the Help tab; the tool reads nothing out of a name.
        public const string NamingTitle = "Naming a connection";
        public const string NamingShort = "What is joined, the check, which one: W-BP WLD F5 is a W column on its base plate, the weld, a 5/16 fillet. The list on 2 Beam ends is in the order of the names.";
        public const string NamingCard =
            "A name has three parts with a space between them: what is joined, the check, which one.\n" +
            "1. WHAT IS JOINED: the member, a hyphen, what it is fixed to. W-W = a W or I shape to a W shape. WT-W = a WT to a W. W-SP = a shape to a shear plate. W-BP = a shape to its base plate. BP = a base plate on its anchors. Other shapes the same way: HSS, L, C, PL.\n" +
            "2. THE CHECK: WLD = a weld. ANC = an anchorage. One short code for each kind of calc you add.\n" +
            "3. WHICH ONE: the weld size as F and its sixteenths of an inch (F5 = a 5/16 fillet); the anchors as how many x their size (4x0.75); a running number where nothing short tells two apart (01, 02); for a connection of a drawing detail, D, the detail and its mark (D7-A).\n" +
            "EXAMPLES: W-W WLD F5, WT-W WLD F4, W-SP WLD F4, W-BP WLD F5, BP ANC 4x0.75, W-BP WLD D7-A, W-W WLD 01.\n" +
            "A column base is two connections, its weld and its anchorage: W-BP WLD F5 and BP ANC 4x0.75, both at the same beam end (the second under Connection I (2) or Connection J (2)).\n" +
            "A name is part of the file names of its calcs: keep it short, and leave out / \\ : * ? \" < > |.\n" +
            "TO RENAME a connection, type its new name under New name on 1 Connections. The next refresh (Run all does one) gives it that name there, on its template's tab and at every beam end, and its calcs run once more under the new name.";

        sealed class Rename
        {
            public int Row;                             // of 1 Connections, 0-based
            public string Was = "", Now = "", Why = ""; // Why: why the new name cannot be given ("" when it can)
        }

        // a name as it is kept: no space at its ends, one between its parts
        static string TidyName(string s) { return string.Join(" ", (s ?? "").Split(new[] { ' ', '\t', '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries)); }

        // The new names that wait on 1 Connections, a row each. One is not given when another connection has that name
        // or is given it too: two connections of one name would be one to every tab that calls it.
        static List<Rename> Renames(XWorkbook wb, out int nameCol, out int newCol)
        {
            var list = new List<Rename>();
            nameCol = -1; newCol = -1;
            XSheet s = wb == null ? null : wb.Sheet(ConnectionLib);
            if (s == null) return list;
            for (int c = 0; s.Text(1, c).Length > 0; c++)
            {
                if (Same(s.Text(1, c), "Connection")) nameCol = c;
                else if (Same(s.Text(1, c), NewNameCol)) newCol = c;
            }
            if (nameCol < 0 || newCol < 0) return list;
            var names = new Dictionary<int, string>();      // every row that names a connection: its name as saved
            for (int r = 2, blank = 0; r < s.Rows.Count && blank < 50; r++)
            {
                string was = TidyName(s.Text(r, nameCol)), now = TidyName(s.Text(r, newCol));
                if (was.Length == 0 && now.Length == 0) { blank++; continue; }
                blank = 0;
                if (was.Length > 0) names[r] = was;
                if (now.Length == 0) continue;
                var x = new Rename();
                x.Row = r; x.Was = was; x.Now = now;
                list.Add(x);
            }
            // (one that is not given leaves its row with the name it had, which may be the name another was to take:
            // looked at again until nothing changes)
            for (bool again = true; again; )
            {
                again = false;
                var final = new Dictionary<int, string>(names);
                foreach (Rename x in list) if (x.Why.Length == 0) final[x.Row] = x.Now;
                foreach (Rename x in list)
                {
                    if (x.Why.Length > 0) continue;
                    int other = final.Where(kv => kv.Key != x.Row && Same(kv.Value, x.Now)).Select(kv => kv.Key).DefaultIfEmpty(-1).First();
                    if (other < 0) continue;
                    // (the other is said by its name: a refresh puts the rows in another order)
                    bool has = names.ContainsKey(other) && Same(names[other], x.Now);
                    x.Why = has ? "another connection has that name" : (names.ContainsKey(other) ? "connection " + names[other] : "another connection") + " is given that name too";
                    again = true;
                }
            }
            return list;
        }

        // The new names given in the saved workbook as it was read, before a refresh looks anything up by name: on
        // 1 Connections, on the rows of the templates' tabs, at the beam ends and on the tabs of beam ends. The rest of
        // the refresh then carries everything under the new name as if it had always been typed. The cell under New
        // name is cleared; one that cannot be given stays, and is said.
        static void ApplyRenames(XWorkbook old, List<string> notes)
        {
            int nameCol, newCol;
            List<Rename> waiting = Renames(old, out nameCol, out newCol);
            if (waiting.Count == 0) return;
            XSheet lib = old.Sheet(ConnectionLib);
            var map = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);     // the name it had -> the name it has now
            foreach (Rename x in waiting)
            {
                if (x.Why.Length > 0)
                {
                    notes.Add("connection " + x.Was + " is NOT renamed to '" + x.Now + "': " + x.Why + ". Type another under " + NewNameCol + " on " + ConnectionLib + ", or clear the cell");
                    continue;
                }
                lib.Set(x.Row, newCol, "");
                if (string.Equals(x.Was, x.Now, StringComparison.Ordinal)) continue;
                lib.Set(x.Row, nameCol, x.Now);
                if (x.Was.Length > 0) map[x.Was] = x.Now;
            }
            if (map.Count == 0) return;
            var rowsOf = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);     // the new name -> the rows of templates' tabs renamed
            var endsOf = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);     // the new name -> the beam ends renamed
            Func<XSheet, int, int, bool> rename = (s, r, c) =>
            {
                string now;
                if (!map.TryGetValue(TidyName(s.Text(r, c)), out now)) return false;
                s.Set(r, c, now);
                return true;
            };
            // the beam ends: every column that holds a connection
            XSheet ends = old.Sheet(ModelConfig);
            if (ends != null)
                for (int c = 0; ends.Text(1, c).Length > 0; c++)
                {
                    if (!ends.Text(1, c).StartsWith("Connection ", StringComparison.OrdinalIgnoreCase)) continue;
                    for (int r = 2; r < ends.Rows.Count; r++)
                        if (rename(ends, r, c)) { string n = ends.Text(r, c); endsOf[n] = (endsOf.ContainsKey(n) ? endsOf[n] : 0) + 1; }
                }
            // the templates' tabs (the connection is the first cell of its row) and their tabs of beam ends (a column)
            foreach (var t in Tab(old, TemplatesTab, new ExpandResult()))
            {
                string tname = V(t, "Template");
                XSheet tab = tname.Length == 0 ? null : old.Sheet(tname);
                if (tab != null)
                    for (int r = FirstMarkRow; r < tab.Rows.Count; r++)
                        if (rename(tab, r, 0)) { string n = tab.Text(r, 0); rowsOf[n] = (rowsOf.ContainsKey(n) ? rowsOf[n] : 0) + 1; }
                XSheet et = tname.Length == 0 ? null : (V(t, "Beam ends tab").Length > 0 ? old.Sheet(V(t, "Beam ends tab")) : null) ?? old.Sheet((tname.Length > 26 ? tname.Substring(0, 26).Trim() : tname) + " ends");
                if (et == null) continue;
                for (int c = 0; et.Text(1, c).Length > 0; c++)
                {
                    if (!Same(et.Text(1, c), "Connection")) continue;
                    for (int r = 2; r < et.Rows.Count; r++) rename(et, r, c);
                }
            }
            foreach (var kv in map)
            {
                int rows = rowsOf.ContainsKey(kv.Value) ? rowsOf[kv.Value] : 0, at = endsOf.ContainsKey(kv.Value) ? endsOf[kv.Value] : 0;
                notes.Add("connection " + kv.Key + " is now " + kv.Value + ": renamed on " + ConnectionLib + (rows > 0 ? ", on its template's tab" : "") + (at > 0 ? " and at " + I(at) + " beam end" + (at == 1 ? "" : "s") : "")
                    + ". Its calcs run once more under the new name");
            }
        }

        // ---- small helpers

        // a heading as it is called now: one of before reads as today's (Basis became Load sets on 2026-12-10)
        static string HeadNow(string tab, string head)
        {
            return (tab == TemplatesTab || tab == LoadCases) && string.Equals(head, LoadSetsWas, StringComparison.OrdinalIgnoreCase) ? LoadSetsCol : head;
        }

        // a tab's rows by its cells: the header is its second row, the rows run until 50 blank ones. Read this way, a
        // row typed or pasted below the table counts even where Excel did not grow the table over it.
        static List<Dictionary<string, string>> Tab(XWorkbook wb, string tab, ExpandResult res)
        {
            var list = new List<Dictionary<string, string>>();
            XSheet s = wb.Sheet(tab);
            if (s == null) { res.Error(tab, "the " + tab + " tab is missing from the workbook"); return list; }
            var head = new List<string>();
            for (int c = 0; s.Text(1, c).Trim().Length > 0; c++) head.Add(HeadNow(tab, s.Text(1, c).Trim()));
            int blank = 0;
            for (int r = 2; r < s.Rows.Count && blank < 50; r++)
            {
                var d = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                bool any = false;
                for (int c = 0; c < head.Count; c++) { string v = s.Text(r, c); d[head[c]] = v; if (v.Trim().Length > 0) any = true; }
                if (!any) { blank++; continue; }
                blank = 0;
                d["__row"] = (r + 1).ToString(Inv);
                list.Add(d);
            }
            return list;
        }

        static Dictionary<string, string> Strip(Dictionary<string, string> r)
        {
            var d = new Dictionary<string, string>(r, StringComparer.OrdinalIgnoreCase);
            d.Remove("__row");
            return d;
        }

        static string Xl(Dictionary<string, string> r) { string v; return r.TryGetValue("__row", out v) ? v : "?"; }
        static bool Same(string a, string b) { return string.Equals((a ?? "").Trim(), (b ?? "").Trim(), StringComparison.OrdinalIgnoreCase); }
        static string V(Dictionary<string, string> r, string k) { string v; return r.TryGetValue(k, out v) ? (v ?? "").Trim() : ""; }
        static string I(int n) { return n.ToString(Inv); }

        static Dictionary<string, string> Row(params string[] kv)
        {
            var d = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            for (int i = 0; i + 1 < kv.Length; i += 2) d[kv[i]] = kv[i + 1];
            return d;
        }
    }
}

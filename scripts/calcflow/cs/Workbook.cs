// Workbook.cs -- the engineer's workbook (CalcFlow.xlsx) and its launchers.
// The workbook is CalcFlow's front door: a Start tab whose link cells run the steps. Excel buttons would need macros
// (an .xlsm), which production machines block, so each step is a .cmd launcher beside the workbook and the Start tab
// links to it; where links to files are blocked too, the launcher is double-clicked. This is the pattern of Pluto's
// pipe and frame workbooks (scripts/arms/workbook/WbRun.cs, WbStart.cs), copied here because CalcFlow compiles apart
// from Pluto's batch.
//   WriteNew   CalcFlow.xlsx (Start: the steps, the link cells, the settings table tblStart) and the launchers,
//              written once: an existing workbook is never overwritten (once saved, only Excel writes it)
//   Settings   tblStart read back (the saved file, also while Excel has it open)
//   Refresh    the one time a saved workbook is written again, and only when asked: it is rebuilt around the model
//              and the templates folder as they are now, with everything that was filled in carried over
//              (ProjectBook.Sheets), and the workbook as it was is kept beside it under a dated name. Excel must
//              have closed it.
// The Start tab also checks the force units as they are typed (formula cells: no step has to run).
// What a launcher writes goes into other files (Model_Data.xlsx ...): no script can add tabs to a workbook that is
// open in Excel. C# 5 (Windows PowerShell 5.1 Add-Type, warnings are errors).

using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;

namespace CalcFlow
{
    public sealed class RefreshResult
    {
        public string Workbook = "", Backup = "";
        public int Cleared;                  // the copies from before earlier refreshes that were cleared away
        public readonly List<string> Notes = new List<string>();
        // the notes that say something typed is not in the refreshed workbook, without their mark
        public List<string> Lost { get { return Notes.Where(n => n.StartsWith(ProjectBook.NotCarried, StringComparison.Ordinal)).Select(n => n.Substring(ProjectBook.NotCarried.Length)).ToList(); } }
        public List<string> Said { get { return Notes.Where(n => !n.StartsWith(ProjectBook.NotCarried, StringComparison.Ordinal)).ToList(); } }
    }

    public static class EngineerWorkbook
    {
        public const string FileName = "CalcFlow.xlsx";
        public const string AnlSetting = "Anl file";

        public const string TemplatesSetting = "Templates folder", LimitSetting = "DCR limit", FillSetting = "Input fill";
        // STAAD on the models written from filled-in copies (cs/Models.cs): by hand, or by Run calcs; its engine; what
        // follows the model's name on its command line
        public const string RunStaadSetting = "Run STAAD", StaadProgramSetting = "STAAD program", StaadOptionsSetting = "STAAD options";
        // the models written by hand (the template's macro, run by the engineer), or by the tool running that macro
        public const string WriteModelsSetting = "Write models";
        // whether a project's workbook shows the tabs a template is set up on (Templates, Outputs, Setup Sign maps)
        public const string SetupTabsSetting = "Set-up tabs";
        // the master a project was set up from (written by Setup; blank where a project was made on its own)
        public const string MasterSetting = "Master workbook";
        // The one launcher written beside a workbook since 2026-12-08: the menu (CalcFlow.ps1 menu). The six of before
        // (Run all.cmd, Refresh config.cmd, Check.cmd, Run calcs.cmd, Post-process ANL.cmd, Run STAAD.cmd) are no longer
        // written and never deleted: the ones in a folder still work, and stay until they are removed by hand.
        public const string MenuLauncher = "CalcFlow.cmd";
        // where a refresh keeps the workbook as it was (beside the workbook until 2026-12-08)
        public const string BackupFolder = "backups";
        public const string FrameSetting = "Frame workbook";
        // a project set up from a master workbook (CalcFlow.ps1 master, setup): the launcher written beside the master,
        // to be copied into a project's folder
        public const string SetupLauncher = "Setup.cmd";

        // the workbook and its launchers in dir; script: the full path of CalcFlow.ps1. pkg (the model read from the
        // .anl) fills 2 Beam ends and 3 Load cases, harvest (the templates learned) the schedule tabs; either may be
        // null. Returns the files written.
        public static string[] WriteNew(string dir, string script, AnalysisPackage pkg, HarvestResult harvest, string templatesDir)
        {
            return WriteNew(dir, script, pkg, harvest, templatesDir, "");
        }

        // frameWorkbook: the Frame workbook setting to start with ("" none)
        public static string[] WriteNew(string dir, string script, AnalysisPackage pkg, HarvestResult harvest, string templatesDir, string frameWorkbook)
        {
            Directory.CreateDirectory(dir);
            string wb = Path.Combine(dir, FileName);
            if (File.Exists(wb)) throw new Exception(wb + " exists: the workbook is yours once written and is never overwritten.");
            // (a workbook made around a model, or for a frame workbook, is a project's: it shows the template tabs in use)
            // a workbook made new is set up in itself: its set-up tabs are shown
            List<XOutSheet> tabs = ProjectBook.Sheets(pkg, harvest, null, "", null, new SheetsOptions { Project = pkg != null || !string.IsNullOrEmpty(frameWorkbook) });
            Progress.End("tabs");
            var settings = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            settings[TemplatesSetting] = templatesDir ?? "";
            settings[FillSetting] = string.Join(", ", Harvest.InputFills.ToArray());
            if (!string.IsNullOrEmpty(frameWorkbook)) settings[FrameSetting] = frameWorkbook;
            bool models = tabs.Any(x => x.Name == ProjectBook.ModelsTab);
            var sheets = new List<XOutSheet> { StartSheet(settings, ProjectBook.UnitChecks(tabs), models, tabs, pkg != null || !string.IsNullOrEmpty(frameWorkbook)) };
            sheets.AddRange(tabs);
            Progress.Begin("write", "Writing the workbook", sheets.Count);
            XlsxWriter.Write(wb, sheets, null);
            Progress.End("write");
            var files = new List<string> { wb };
            files.AddRange(WriteLaunchers(dir, script, models));
            return files.ToArray();
        }

        // A project's workbook written from the master (a CalcFlow.xlsx with no model, whose templates and marks are
        // set up once for every project), with its Frame workbook setting typed in. It is written the way a refresh
        // writes a workbook, from what the master holds as it was last saved (read also while Excel has it open), so
        // everything set up in the master comes across; and, being a project's, it shows the template tabs in use and
        // holds the others hidden (ProjectBook.InUse): right after Setup none is in use. The templates folder is not
        // read. The master is not changed. Never over an existing workbook. notes: what did not come across.
        public static string CopyFromMaster(string master, string dir, string frameWorkbook) { return CopyFromMaster(master, dir, frameWorkbook, null); }

        public static string CopyFromMaster(string master, string dir, string frameWorkbook, List<string> notes)
        {
            if (notes == null) notes = new List<string>();
            Directory.CreateDirectory(dir);
            string wb = Path.Combine(dir, FileName);
            if (File.Exists(wb)) throw new Exception(wb + " exists: the workbook is yours once written and is never overwritten.");
            XWorkbook old = ProjectBook.Open(master, 2048);
            Dictionary<string, string> settings = Settings(master);
            if (!string.IsNullOrEmpty(frameWorkbook))
            {
                if (!settings.ContainsKey(FrameSetting)) throw new Exception("the master (" + master + ") has no '" + FrameSetting + "' setting on its Start tab: it was made before Run all. Run its Refresh once, then set the project up again.");
                settings[FrameSetting] = frameWorkbook;
            }
            string tdir;
            if (!settings.TryGetValue(TemplatesSetting, out tdir)) tdir = "";
            // (what a template needs set up once is set up in the master: the project holds those tabs hidden)
            settings[SetupTabsSetting] = "Hidden";
            settings[MasterSetting] = Path.GetFullPath(master);
            List<XOutSheet> tabs = ProjectBook.Sheets(null, null, old, tdir ?? "", notes, new SheetsOptions { Project = true, SetupShown = false, ManualModels = ManualModels(settings) });
            Progress.End("tabs");
            bool models = tabs.Any(x => x.Name == ProjectBook.ModelsTab);
            var sheets = new List<XOutSheet> { StartSheet(settings, ProjectBook.UnitChecks(tabs), models, tabs, true) };
            sheets.AddRange(tabs);
            var mine = new HashSet<string>(sheets.Select(s => s.Name), StringComparer.OrdinalIgnoreCase);
            foreach (XSheet s in old.Sheets)
                if (!mine.Contains(s.Name) && !ProjectBook.WasRenamed(s.Name) && !string.Equals(s.Name, ProjectBook.ModelsTab, StringComparison.OrdinalIgnoreCase) && !string.Equals(s.Name, ProjectBook.ListsTab, StringComparison.OrdinalIgnoreCase))
                    notes.Add("tab '" + s.Name + "' of the master is not one of CalcFlow's: it is not in the project's workbook");
            Progress.Begin("write", "Writing the workbook", sheets.Count);
            XlsxWriter.Write(wb, sheets, null);
            Progress.End("write");
            return wb;
        }

        // The master made from a project's workbook: everything set up in it that does not depend on a model (the
        // Setup Templates and Setup Results tabs, the marks and their inputs, the sign maps, the settings), without the project's
        // model (ProjectBook.Sheets, withoutModel) and with no frame workbook or .anl named. The project's workbook is
        // read as it was last saved and is not changed. harvest: the templates as they are now (null: the template tabs
        // as the project has them). notes: what is left behind, and what a refresh would say.
        public static string[] MasterFrom(string source, string dir, string script, HarvestResult harvest, string templatesDir, List<string> notes)
        {
            Directory.CreateDirectory(dir);
            string wb = Path.Combine(dir, FileName);
            if (File.Exists(wb)) throw new Exception(wb + " exists: the master is yours once written and is never overwritten.");
            XWorkbook old = ProjectBook.Open(source, 2048);
            Dictionary<string, string> settings = Settings(source);
            settings[FrameSetting] = "";
            settings[AnlSetting] = "";
            settings[SetupTabsSetting] = "Shown";      // (a master is where the templates are set up)
            settings[MasterSetting] = "";
            if (!string.IsNullOrEmpty(templatesDir)) settings[TemplatesSetting] = templatesDir;
            List<XOutSheet> tabs = ProjectBook.Sheets(null, harvest, old, templatesDir ?? "", notes, new SheetsOptions { WithoutModel = true });
            Progress.End("tabs");
            bool models = tabs.Any(x => x.Name == ProjectBook.ModelsTab);
            var sheets = new List<XOutSheet> { StartSheet(settings, ProjectBook.UnitChecks(tabs), models, tabs, false) };
            sheets.AddRange(tabs);
            var mine = new HashSet<string>(sheets.Select(s => s.Name), StringComparer.OrdinalIgnoreCase);
            foreach (XSheet s in old.Sheets)
                if (!mine.Contains(s.Name) && !ProjectBook.WasRenamed(s.Name) && !string.Equals(s.Name, ProjectBook.ModelsTab, StringComparison.OrdinalIgnoreCase) && !string.Equals(s.Name, ProjectBook.ListsTab, StringComparison.OrdinalIgnoreCase)) notes.Add("tab '" + s.Name + "' is not one of CalcFlow's, or belongs to the project's model: it is not in the master");
            Progress.Begin("write", "Writing the workbook", sheets.Count);
            XlsxWriter.Write(wb, sheets, null);
            Progress.End("write");
            var files = new List<string> { wb };
            files.AddRange(WriteLaunchers(dir, script, models));
            return files.ToArray();
        }

        // Setup.cmd beside the master: copied into a project's folder and double-clicked there, it sets the folder up
        // (CalcFlow.ps1 setup) from this master and, where no master is there, this templates folder.
        public static string WriteSetup(string dir, string script, string master, string templatesDir)
        {
            var sb = new StringBuilder();
            sb.Append("@echo off\n");
            sb.Append("rem CalcFlow: sets the folder this file is in up as a project. Written beside the master workbook\n");
            sb.Append("rem (CalcFlow.ps1 master): copy it into a project's folder and double-click it there.\n");
            sb.Append("title CalcFlow - Setup\n");
            sb.Append("echo " + Echo("Sets this folder up as a project: the frame workbook (written from the STAAD model, the .std, that is here),") + "\n");
            sb.Append("echo " + Echo(FileName + " as a copy of the master, and every launcher. Nothing that is here already is written over.") + "\n");
            sb.Append("echo.\n");
            sb.Append("\"%SystemRoot%\\System32\\WindowsPowerShell\\v1.0\\powershell.exe\" -NoProfile -ExecutionPolicy Bypass -File \"" + Bat(script) +
                "\" setup -Out \"%~dp0.\" -Master \"" + Bat(master) + "\" -Templates \"" + Bat(templatesDir) + "\"\n");
            sb.Append("echo.\n");
            sb.Append("pause\n");
            return WriteLauncher(dir, SetupLauncher, sb.ToString());
        }

        public static string[] WriteNew(string dir, string script) { return WriteNew(dir, script, null, null, ""); }

        // a project's workbook shows its set-up tabs unless its Start tab says Hidden (a workbook saved before the
        // setting was there shows them)
        public static bool SetupShown(IDictionary<string, string> settings)
        {
            string v;
            return settings == null || !settings.TryGetValue(SetupTabsSetting, out v) || !(v ?? "").Trim().StartsWith("H", StringComparison.OrdinalIgnoreCase);
        }

        // the plate models are written by hand unless the Start tab's "Write models" says Automatic
        public static bool ManualModels(IDictionary<string, string> settings)
        {
            string v;
            return settings == null || !settings.TryGetValue(WriteModelsSetting, out v) || !(v ?? "").Trim().StartsWith("auto", StringComparison.OrdinalIgnoreCase);
        }

        // a workbook tied to a model: its Start tab names a frame workbook or an .anl (a master names neither)
        public static bool IsProject(IDictionary<string, string> settings)
        {
            string v;
            return settings != null && ((settings.TryGetValue(FrameSetting, out v) && (v ?? "").Trim().Length > 0) || (settings.TryGetValue(AnlSetting, out v) && (v ?? "").Trim().Length > 0));
        }

        // A refresh of a project's workbook that takes the set-up from the master again (ProjectBook.TakeFromMaster):
        // how each template is set up, and the connections the project does not have. The master is read as it was
        // last saved and is not changed. Everything else is a refresh: the workbook as it was is kept in backups.
        public static RefreshResult TakeSetup(string workbook, string master, string script, AnalysisPackage pkg, HarvestResult harvest, string templatesDir)
        {
            if (!File.Exists(master)) throw new Exception("No such master workbook: " + master);
            if (string.Equals(Path.GetFullPath(master), Path.GetFullPath(workbook), StringComparison.OrdinalIgnoreCase)) throw new Exception("The master is this workbook itself: give the master the project was set up from.");
            if (IsProject(Settings(master))) throw new Exception(Path.GetFileName(master) + " in " + Path.GetDirectoryName(master) + " is a project's workbook (its Start tab names a model), not a master.");
            ProjectBook.WithMaster(ProjectBook.Open(master, 2048));
            try { return Refresh(workbook, script, pkg, harvest, templatesDir); }
            finally { ProjectBook.NoMaster(); }
        }

        // The saved workbook written again around the model (pkg, may be null: 2 Beam ends and 3 Load cases stay as
        // they are) and the templates (harvest, may be null: the template tabs stay as they are). Everything filled in
        // is carried over; the workbook as it was is kept beside it. Refused while Excel has it open.
        public static RefreshResult Refresh(string workbook, string script, AnalysisPackage pkg, HarvestResult harvest, string templatesDir)
        {
            if (!File.Exists(workbook)) throw new Exception("No such workbook: " + workbook);
            if (SharedFile.IsLocked(workbook)) throw new Exception(Path.GetFileName(workbook) + " is open in Excel: save and close it, then refresh.");
            var res = new RefreshResult();
            res.Workbook = workbook;
            XWorkbook old = ProjectBook.Open(workbook, 2048);
            Dictionary<string, string> settings = Settings(workbook);
            List<XOutSheet> tabs = ProjectBook.Sheets(pkg, harvest, old, templatesDir ?? "", res.Notes, new SheetsOptions { Project = pkg != null || IsProject(settings), SetupShown = SetupShown(settings), ManualModels = ManualModels(settings) });
            Progress.End("tabs");
            bool models = tabs.Any(x => x.Name == ProjectBook.ModelsTab);
            var sheets = new List<XOutSheet> { StartSheet(settings, ProjectBook.UnitChecks(tabs), models, tabs, pkg != null || IsProject(settings)) };
            sheets.AddRange(tabs);
            var mine = new HashSet<string>(sheets.Select(s => s.Name), StringComparer.OrdinalIgnoreCase);
            foreach (XSheet s in old.Sheets)
                if (!mine.Contains(s.Name) && !ProjectBook.WasRenamed(s.Name) && !string.Equals(s.Name, ProjectBook.ModelsTab, StringComparison.OrdinalIgnoreCase) && !string.Equals(s.Name, ProjectBook.ListsTab, StringComparison.OrdinalIgnoreCase)) 
                {
                    // (a tab the tool wrote and writes no more: a template's tab of beam ends once no column of it is
                    // typed per beam end, a template's own tab. Not the engineer's, and said as a note)
                    bool wasTools = old.Tables.Any(t => string.Equals(t.Sheet, s.Name, StringComparison.OrdinalIgnoreCase) && (t.Name.StartsWith("tblEnds", StringComparison.OrdinalIgnoreCase) || t.Name.StartsWith("tblSchedule", StringComparison.OrdinalIgnoreCase)));
                    if (ProjectBook.WasRetired(s.Name)) continue;      // (said with its template, by the tabs)
                    if (wasTools) res.Notes.Add("tab '" + s.Name + "' is not written any more: nothing of its template calls for it now. What was on it is in the copy of the workbook from before");
                    else res.Notes.Add(ProjectBook.NotCarried + "tab '" + s.Name + "' is not one of CalcFlow's: a refresh writes the tool's tabs only, and it is not in the refreshed workbook");
                }
            // what was typed beside a table goes with the tab it was on
            List<string> beside = ProjectBook.Outside(old);
            if (beside.Count > 0)
                res.Notes.Add(ProjectBook.NotCarried + beside.Count + " cell(s) typed beside a table: " + string.Join(", ", beside.Take(8).ToArray()) + (beside.Count > 8 ? " ..." : "") +
                    ". A refresh keeps what is in a tab's table (a column of your own inside it too), and nothing next to it");
            string dir = Path.GetDirectoryName(workbook), tmp = Path.Combine(dir, "~refresh-" + Path.GetFileName(workbook));
            Progress.Begin("write", "Writing the workbook", sheets.Count);
            XlsxWriter.Write(tmp, sheets, null);
            Progress.End("write");
            // (kept out of the project's folder, which a copy per refresh would fill; none is ever deleted)
            string keep = Path.Combine(Path.Combine(dir, "calcflow"), BackupFolder);
            Directory.CreateDirectory(keep);
            string stem = Path.GetFileNameWithoutExtension(workbook) + " (before refresh " + DateTime.Now.ToString("yyyy-MM-dd HHmmss", System.Globalization.CultureInfo.InvariantCulture);
            res.Backup = Path.Combine(keep, stem + ").xlsx");
            // (a second refresh within the second, as a quick machine can make: its copy is numbered, none is written over)
            for (int n = 2; File.Exists(res.Backup); n++) res.Backup = Path.Combine(keep, stem + " " + n.ToString(System.Globalization.CultureInfo.InvariantCulture) + ").xlsx");
            File.Move(workbook, res.Backup);
            File.Move(tmp, workbook);
            // the copies from before earlier refreshes: the newest are kept, the others cleared away (the engineer's
            // choice, 2026-12-09: they were never removed, three to six a day)
            try
            {
                // (with the copies Setup keeps when it changes a setting: "(before setup ...)")
                var copies = Directory.GetFiles(keep, Path.GetFileNameWithoutExtension(workbook) + " (before *).xlsx")
                    .OrderByDescending(f => File.GetLastWriteTimeUtc(f)).ThenByDescending(f => f, StringComparer.OrdinalIgnoreCase).ToList();
                foreach (string past in copies.Skip(KeptBackups)) { try { File.Delete(past); res.Cleared++; } catch (IOException) { } catch (UnauthorizedAccessException) { } }
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
            if (!string.IsNullOrEmpty(script)) WriteLaunchers(dir, script, models);
            return res;
        }

        public const string FolderNoteName = "What is in this folder.txt";

        // A note in <project>\calcflow that says what each folder there is and which may be deleted (2026-12-09: the
        // test users could not tell the records of the runs from what is written again). Written when it is not
        // there or reads differently.
        public static void FolderNote(string projectDir)
        {
            try
            {
                string dir = Path.Combine(projectDir, "calcflow");
                if (!Directory.Exists(dir)) return;
                string text = string.Join("\r\n", new[] {
                    "CalcFlow keeps its own files here. Yours are beside this folder: " + FileName + ", " + Summary.LatestName + " (the latest results),",
                    "the folder " + CalcRunner.FilledFolder + " (the filled-in copy of each calc) and Model_Data.xlsx. In " + CalcRunner.FilledFolder + ": " + Models.Folder,
                    "holds the plate models, " + Pdfs.Folder + " the calcs printed to PDF (the menu's 8), " + CalcRunner.RetiredFolder + " the copies of calcs taken out of",
                    "the workbook, and " + CalcRunner.EarlierFolder + " the copies of a model before this one (moved there when the model's name changes).",
                    "",
                    "Keep:",
                    "  data      the record of every calc's last run. Without it every calc runs again.",
                    "  records   what each filled-in copy was run with (a small file a calc).",
                    "  reports   the summary of each day (the latest is " + Summary.LatestName + ", beside the workbook).",
                    "  backups   " + FileName + " as it was before each refresh; the newest " + KeptBackups.ToString(System.Globalization.CultureInfo.InvariantCulture) + " are kept.",
                    "  current-package.txt   which of the model's results are in use.",
                    "",
                    "May be deleted at any time (each is written again when it is needed):",
                    "  package   the model's results as read from STAAD's output.",
                    "  generated, plan   what Check makes of the workbook.",
                    "  run       the workbooks of a run in progress.",
                    "  logs      every line of each run.",
                    "" });
                string path = Path.Combine(dir, FolderNoteName);
                if (!File.Exists(path) || File.ReadAllText(path) != text) File.WriteAllText(path, text, new UTF8Encoding(false));
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }

        // how many copies of the workbook from before a refresh are kept (the engineer's choice, 2026-12-09)
        public const int KeptBackups = 20;

        // the launchers again (a moved repo: their path to CalcFlow.ps1 is the one at write time)
        public static string[] WriteLaunchers(string dir, string script)
        {
            // (the launcher for STAAD is written where the workbook lists models)
            bool models = false;
            try { string wb = Path.Combine(dir, FileName); models = File.Exists(wb) && Xlsx.Read(wb, 2).Sheet(ProjectBook.ModelsTab) != null; }
            catch (IOException) { }
            return WriteLaunchers(dir, script, models);
        }

        // models: kept for the callers of before (the menu itself looks whether the workbook lists models)
        public static string[] WriteLaunchers(string dir, string script, bool models)
        {
            return new[] { WriteLauncher(dir, MenuLauncher, MenuText(script)) };
        }

        // the menu's launcher: CalcFlow.ps1 menu on the workbook beside it, in a window that closes at Quit and stays
        // when the tool ends in an error before its menu (a repo that moved)
        public static string MenuText(string script)
        {
            var sb = new StringBuilder();
            sb.Append("@echo off\n");
            sb.Append("rem CalcFlow: the menu of " + FileName + ", the workbook beside this file (Run all, Refresh, Check ...).\n");
            sb.Append("rem Written with the workbook; CalcFlow.ps1 launchers writes it again if the repo moved.\n");
            sb.Append("title CalcFlow\n");
            sb.Append("\"%SystemRoot%\\System32\\WindowsPowerShell\\v1.0\\powershell.exe\" -NoProfile -ExecutionPolicy Bypass -File \"" + Bat(script) +
                "\" menu -Workbook \"%~dp0" + FileName + "\"\n");
            sb.Append("if not %errorlevel%==0 pause\n");
            return sb.ToString();
        }

        // what a step of the Start tab shows while it cannot start yet
        public const string NotYet = "-";

        // settings: the values of tblStart to write (a new workbook: the templates folder; a refresh: what was saved).
        // checks: the template tabs whose force units the tab watches
        // The Start tab: a checklist. One link opens the menu (CalcFlow.cmd); under it a row a step, each with where it
        // is done and a live count of how far it is (ProjectBook.Counts); then, folded shut, the settings, what the
        // colours mean, and the force units tab by tab.
        // settings: the values of tblStart to write (a new workbook: the templates folder; a refresh: what was saved).
        // checks: the template tabs whose force units the tab watches. tabs: the workbook's other tabs, as written.
        // project: the workbook is tied to a model (a master's steps are fewer: there is nothing to choose at a beam end).
        static XOutSheet StartSheet(Dictionary<string, string> settings, List<ProjectBook.UnitCheck> checks, bool models, List<XOutSheet> tabs, bool project)
        {
            Func<string, string, string> saved = (k, d) => { string v; return settings != null && settings.TryGetValue(k, out v) && v != null ? v : d; };
            var s = new XOutSheet("Start");
            s.SummaryAbove = true;      // a folded block opens from the + beside its title
            var body = new XStyle(); body.Wrap = true; body.VAlign = "top";
            var plain = new XStyle(); plain.VAlign = "top";
            var link = new XStyle(); link.Bold = true; link.Underline = true; link.Color = "FF0563C1"; link.Size = 12; link.VAlign = "top";
            var button = new XStyle(); button.Bold = true; button.Underline = true; button.Color = "FF0563C1"; button.Size = 14; button.VAlign = "center";
            var head = Palette.Header(ColumnKind.Tool);
            var state = new XStyle(); state.Bold = true; state.HAlign = "center"; state.Border = true;
            var cellB = new XStyle(); cellB.Border = true;
            var title = Palette.Title();
            ProjectBook.StartCounts cnt = ProjectBook.Counts(tabs ?? new List<XOutSheet>());
            Func<string, string> q = tab => "'" + tab.Replace("'", "''") + "'!";
            Func<string, XCell> where = tab =>
            {
                XOutSheet there = (tabs ?? new List<XOutSheet>()).FirstOrDefault(x => x.Name == tab);
                return there == null || there.Hidden ? new XCell(tab, cellB) : new XCell(new XFormula("HYPERLINK(\"#" + q(tab) + "A1\",\"" + tab + "\")", tab), link);
            };

            s.Add(new XCell("CalcFlow", title));
            s.Add(new XCell(project
                ? "Steel connection calcs from one STAAD model. Save this workbook, then open the menu: Run all does every step that is due and stops where you are needed."
                : "A workbook with no model: what every project shares is set up here once (the templates, the connections and their values). A project is made from it with Setup.cmd.", Palette.Note()));
            s.Add();
            // ---- the one link: the menu. A link cannot choose a step, so the cell says which key runs what
            string first = project ? "Run all" : "Refresh the workbook";
            s.Add("", new XCell(new XFormula("HYPERLINK(\"" + MenuLauncher + "\",\"\u25B6  " + first + "\")", "\u25B6  " + first), button),
                new XCell("Opens " + MenuLauncher + ", the menu: press Enter there for " + first + "." +
                    (project ? " It also has Refresh, Check only, and the frame model's STAAD file and 3D view." : "") +
                    " Excel asks before it opens it: choose Yes. If links to files are blocked here, double-click " + MenuLauncher + " in this workbook's folder.", body));
            s.Merges.Add("C" + s.Rows.Count + ":D" + s.Rows.Count);
            s.RowHeights[s.Rows.Count - 1] = 62;
            s.Add();

            // ---- the steps, each with where it is done and how far it is (formulas: they follow what is typed)
            // hidden helper columns hold a count a template tab or a tab of beam ends: H connections with no row, I empty cells
            // (from the tab's first row down, written at the end: they add no row of their own above the steps)
            s.HiddenCols.Add(7); s.HiddenCols.Add(8);
            string noRow = cnt.NoRow.Count == 0 ? "0" : "SUM($H$1:$H$" + cnt.NoRow.Count + ")";
            string emptyEnds = cnt.EmptyEnds.Count == 0 ? "0" : "SUM($I$1:$I$" + cnt.EmptyEnds.Count + ")";
            // (the units table further down: its Missing column, summed over the tabs a connection uses)
            // A step that cannot start yet shows a dash, not "ok" (2026-12-09: with nothing named, "every connection has
            // its row" read as done). can: what the step waits for ("" nothing); wait: what Now says meanwhile.
            var stepRows = new List<object[]>();      // done?, step, where, now
            Action<string, string, string, string, XCell, string, string> stepRow = (can, wait, done, what, at, now, nowText) =>
                stepRows.Add(new object[] {
                    new XCell(new XFormula(can.Length == 0 ? "IF(" + done + ",\"ok\",\"to do\")" : "IF(" + can + ",IF(" + done + ",\"ok\",\"to do\"),\"" + NotYet + "\")", can.Length == 0 ? "to do" : NotYet), state),
                    new XCell(what, cellB), at,
                    new XCell(new XFormula(can.Length == 0 ? now : "IF(" + can + "," + now + ",\"" + wait + "\")", can.Length == 0 ? nowText : wait), cellB) });
            if (project)
                stepRow("", "", cnt.Beams + ">0", "The model is read", new XCell("Run all does it", cellB),
                    "IF(" + cnt.Beams + "=0,\"not read yet: Run all\"," + cnt.Beams + "&\" beams, \"&" + cnt.Cases + "&\" load cases\")", "not read yet: Run all");
            stepRow("", "", cnt.Connections + ">0", "Name your connections, and the template each uses", where(ProjectBook.ConnectionLib),
                cnt.Connections + "&\" connection(s)\"", "0 connection(s)");
            stepRow(cnt.Connections + ">0", "once a connection is named", noRow + "=0", "Give each connection its row of values on its template's tab",
                new XCell(project ? "the template tabs (Run all brings up the ones in use)" : "the template tabs", cellB),
                "IF(" + noRow + "=0,\"every connection has its row\"," + noRow + "&\" connection(s) still to fill in\")", "every connection has its row");
            XOutSheet setupTab = (tabs ?? new List<XOutSheet>()).FirstOrDefault(x => x.Name == ProjectBook.TemplatesTab);
            if (setupTab != null && !setupTab.Hidden)
                stepRow("", "", "COUNTA(" + q(ProjectBook.TemplatesTab) + "$A$3:$A$2000)>0", "Set up each template once: how it takes its loads, the results to report", where(ProjectBook.TemplatesTab),
                    "COUNTA(" + q(ProjectBook.TemplatesTab) + "$A$3:$A$2000)&\" template(s)\"", "0 template(s)");
            // (2026-12-09: four of eight templates of a test user reported nothing, and only Check said so)
            stepRow(cnt.Connections + ">0", "once a connection is named", cnt.NoResult + "=0", "Each template in use reports a result (Use = Y)", where(ProjectBook.OutputsTab),
                "IF(" + cnt.NoResult + "=0,\"every template in use reports a result\"," + cnt.NoResult + "&\" template(s) in use report nothing\")", "every template in use reports a result");
            if (project)
            {
                stepRow("AND(" + cnt.Beams + ">0," + cnt.Connections + ">0)", "once the model is read and a connection is named", cnt.Ends + ">0", "Choose a connection at each beam end that needs a calc", where(ProjectBook.ModelConfig),
                    cnt.Ends + "&\" beam end(s) with a connection\"", "0 beam end(s) with a connection");
                if (cnt.EmptyEnds.Count > 0)
                    stepRow(cnt.Ends + ">0", "once a beam end has a connection", emptyEnds + "=0", "Fill in what differs from one beam end to the next", new XCell("the tabs named '... ends'", cellB),
                        "IF(" + emptyEnds + "=0,\"nothing empty\"," + emptyEnds + "&\" cell(s) empty\")", "nothing empty");
                stepRow(cnt.Cases + ">0", "once the model is read", cnt.CasesUsed + ">0", "Mark the load cases that count (Use = Y)", where(ProjectBook.LoadCases),
                    cnt.CasesUsed + "&\" of \"&" + cnt.Cases + "&\" in use\"", "0 of 0 in use");
            }
            s.Add(new XCell("", head), new XCell("Your steps", head), new XCell("Where", head), new XCell("Now", head));
            int stepTop = s.Rows.Count + 1;
            foreach (object[] r in stepRows) s.Add(r);
            // (the units row is written once the units table below has its place)
            int unitsStep = s.Rows.Count;
            s.Add(new XCell("", state), new XCell("Give each force its unit", cellB), new XCell("the template tabs (their Unit row)", cellB), new XCell("", cellB));
            int stepBottom = s.Rows.Count;
            Palette.Highlight(s, "A" + stepTop + ":A" + stepBottom, "ok", Palette.Good);
            Palette.Highlight(s, "A" + stepTop + ":A" + stepBottom, "to do", Palette.Need);          // the look of a cell that is still needed
            s.Add();
            // the results, where a project has them: the latest summary, beside this workbook (2026-12-09)
            if (project)
                s.Add("", new XCell(new XFormula("HYPERLINK(\"" + Summary.LatestName + "\",\"The results: " + Summary.LatestName + "\")", "The results: " + Summary.LatestName), link),
                    new XCell("Written by Run all once the calcs have run, beside this workbook. The filled-in copy of each calc is in the folder " + CalcRunner.FilledFolder + ".", cellB));
            s.Add("", new XCell(new XFormula("HYPERLINK(\"#" + q(ProjectBook.HelpTab) + "A1\",\"What each tab is for: the Help tab\")", "What each tab is for: the Help tab"), link));

            // ---- the settings, folded (open while the templates folder is not given: nothing can be set up without it)
            s.Add();
            s.Add(new XCell("Settings", title), new XCell("the frame workbook, the templates folder, the limit, STAAD (click the + to open)", Palette.Note()));
            int top = s.Rows.Count;
            s.Add(new XCell("Setting", Palette.Header(ColumnKind.Key)), new XCell("Value", Palette.Header(ColumnKind.Input)), new XCell("Notes", Palette.Header(ColumnKind.Reference)));
            Action<string, string, string> setting = (k, v, n) =>
            {
                s.Add(new XCell(k, Palette.Data(ColumnKind.Key)), new XCell(v, Palette.Data(ColumnKind.Input)), new XCell(n, Palette.Data(ColumnKind.Reference)));
                Hints.Range(s, Xlsx.Ref(s.Rows.Count - 1, 1), k, n);
            };
            setting(FrameSetting, saved(FrameSetting, ""), "For Run all: the frame workbook the STAAD model is written from (Pluto's frame workbook, the .xlsx the model is kept in). A name without a folder is looked for beside this workbook. Blank: Run all starts from the " + AnlSetting + " below.");
            setting(AnlSetting, saved(AnlSetting, ""), "The STAAD .anl to read. Leave blank to be asked for it each time. A name without a folder is looked for beside this workbook.");
            setting(TemplatesSetting, saved(TemplatesSetting, ""), "The folder that holds the calc template workbooks.");
            Palette.When(s, "B" + s.Rows.Count, "B" + s.Rows.Count + "=\"\"", Palette.Need);      // no template tab can be made without it
            setting(LimitSetting, saved(LimitSetting, "1.0"), "A DCR above this is flagged in the summary.");
            setting(FillSetting, saved(FillSetting, ""), "Yellow cells are always taken as the cells to fill in. Where your templates colour them otherwise, add that fill here: six hex digits (several: with commas), as the Template Sheets tab lists them under Fills found. Then run Refresh.");
            setting(SetupTabsSetting, saved(SetupTabsSetting, "Shown"), "The tabs a template is set up on once: Setup Templates, Setup Results, Setup Sign maps. Hidden: in the workbook but not shown, as in a project made from a master. Shown: for a workbook that is set up in itself. Takes effect at the next Refresh.");
            if (project)
                setting(MasterSetting, saved(MasterSetting, ""), "The master this project was set up from: Setup writes its full path here. The menu's 'Take the master's set-up' reads it. Blank: the project was made on its own.");
            XValidation setup = s.Validations.First(x => x.Sqref == "B" + s.Rows.Count);
            setup.List = "\"Shown,Hidden\""; setup.Strict = true;
            setting(WriteModelsSetting, saved(WriteModelsSetting, "Manual"), "For a template that makes a STAAD model. Manual: you open each filled-in copy and run its macro. Automatic: Run all does it, in an Excel of its own that you will see: it runs the template's macro on the copy, types the model's place into the macro's Save As window and presses OK on its message. The template is not changed. A window it does not know is not answered: that model is left for you, with a log beside the calc records (calcflow\\data\\models). Needs Excel.");
            XValidation write = s.Validations.First(x => x.Sqref == "B" + s.Rows.Count);
            write.List = "\"Manual,Automatic\""; write.Strict = true;
            setting(RunStaadSetting, saved(RunStaadSetting, "Manual"), "Manual: Run all says which models wait for STAAD, and you run them (the menu's Run STAAD on the plate models). Automatic: Run all also runs STAAD on every model that is written and has no results yet, or older ones.");
            // (its note is on the cell already: the same validation takes the two choices)
            XValidation pick = s.Validations.First(x => x.Sqref == "B" + s.Rows.Count);
            pick.List = "\"Manual,Automatic\""; pick.Strict = true;
            setting(StaadProgramSetting, saved(StaadProgramSetting, ""), "The full path of STAAD's engine, " + Staad.Engine + " (in the STAAD\\SProStaad folder of the installation). Blank: the environment variable " + Flow.StaadVariable + " when it is set (the frame workbook's own Run STAAD launcher reads it too), else looked for under Program Files\\Bentley\\Engineering, the newest.");
            setting(StaadOptionsSetting, saved(StaadOptionsSetting, "/s"), "What follows the model's name on STAAD's command line. /s: the engine's window closes at the end of the run. /h: the engine runs hidden.");
            var t = new XOutTable();
            // (down to the last setting written, however many there are)
            t.Name = "tblStart"; t.Top = top; t.Left = 0; t.Right = 2; t.Bottom = s.Rows.Count - 1; t.Style = Palette.TableStyle;
            s.Tables.Add(t);
            s.GroupRows(top, s.Rows.Count - 1, saved(TemplatesSetting, "").Trim().Length > 0);

            // ---- what the colours of a cell say (cs/Needs.cs sets them from what is chosen on the tabs), folded
            s.Add();
            s.Add(new XCell("Colours", title), new XCell("what the colour of a cell says (click the + to open)", Palette.Note()));
            int ltop = s.Rows.Count;
            s.Add(new XCell("", body), new XCell("A cell changes colour as you choose things on the tabs. Check says the same in words.", Palette.Note()));
            foreach (string[] l in Needs.Legend)
            {
                var swatch = new XStyle(); swatch.Fill = l[0]; swatch.Color = l[1]; swatch.Bold = true; swatch.Border = true; swatch.HAlign = "center"; swatch.VAlign = "top";
                s.Add(new XCell(l[2], swatch), new XCell(l[3], body));
                s.Merges.Add("B" + s.Rows.Count + ":D" + s.Rows.Count);
                s.RowHeights[s.Rows.Count - 1] = l[3].Length > 150 ? 34 : 18;
            }
            s.GroupRows(ltop, s.Rows.Count - 1, true);

            // ---- the force units, checked as they are typed, tab by tab; folded while none is missing
            s.Add();
            s.Add(new XCell("Force units", title), new XCell("tab by tab: each column that takes a force of the model needs its Unit (click the + to open)", Palette.Note()));
            int utop = s.Rows.Count;
            s.Add(new XCell("", body), new XCell("Checked as you type, for every template a connection uses: each column that takes a force of the model (Source Fx to Mz) needs its Unit, and so does a load table on the Setup Templates tab. The forces are converted from the model's units to the unit you give.", Palette.Note()));
            int ctop = s.Rows.Count;
            s.Add(new XCell("Units", Palette.Header(ColumnKind.Tool)), new XCell("Template tab", Palette.Header(ColumnKind.Key)), new XCell("Says", Palette.Header(ColumnKind.Tool)), new XCell("Missing", Palette.Header(ColumnKind.Tool)));
            var center = new XStyle(); center.HAlign = "center"; center.Bold = true; center.Border = true;
            foreach (ProjectBook.UnitCheck c in checks ?? new List<ProjectBook.UnitCheck>())
            {
                int r = s.Rows.Count + 1;
                string tab = c.Tab.Replace("\"", "\"\"");
                const string ok = "every force it takes has its unit", unused = "no connection uses this template yet",
                    fix = " force unit(s) missing: fill the Unit row of the tab, or the Force unit and Moment unit of its row on the Setup Templates tab";
                s.Add(new XCell(new XFormula("IF(COUNTIF('" + ProjectBook.ConnectionLib + "'!$B$3:$B$2000,\"" + tab + "\")=0,\"Not used\",IF(D" + r + "=0,\"OK\",\"Fix\"))", !c.Used ? "Not used" : c.Missing == 0 ? "OK" : "Fix"), center),
                    new XCell(new XFormula("HYPERLINK(\"#'" + tab.Replace("'", "''") + "'!A1\",\"" + tab + "\")", c.Tab), link),
                    new XCell(new XFormula("IF(A" + r + "=\"Not used\",\"" + unused + "\",IF(D" + r + "=0,\"" + ok + "\",D" + r + "&\"" + fix + "\"))", !c.Used ? unused : c.Missing == 0 ? ok : c.Missing + fix), body),
                    new XCell(new XFormula(c.Formula, c.Missing.ToString(System.Globalization.CultureInfo.InvariantCulture)), body));
            }
            if (checks == null || checks.Count == 0) s.Add("", new XCell("(no template tab yet)", body), "", "");
            int cbottom = s.Rows.Count;
            Palette.Highlight(s, "A" + (ctop + 2) + ":A" + cbottom, "OK", Palette.Good);
            Palette.Highlight(s, "A" + (ctop + 2) + ":A" + cbottom, "Fix", Palette.Bad);
            Palette.Highlight(s, "A" + (ctop + 2) + ":A" + cbottom, "Not used", Palette.Muted);
            s.GroupRows(utop, s.Rows.Count - 1, !(checks ?? new List<ProjectBook.UnitCheck>()).Any(c => c.Used && c.Missing > 0));
            // the units step, now that the table has its rows: what is missing on the tabs a connection uses
            string missing = checks == null || checks.Count == 0 ? "0" : "SUMIF($A$" + (ctop + 2) + ":$A$" + cbottom + ",\"Fix\",$D$" + (ctop + 2) + ":$D$" + cbottom + ")";
            // (a dash while no connection uses a template: there is no unit to give yet)
            string inUse = checks == null || checks.Count == 0 ? "0" : "COUNTIF($A$" + (ctop + 2) + ":$A$" + cbottom + ",\"OK\")+COUNTIF($A$" + (ctop + 2) + ":$A$" + cbottom + ",\"Fix\")";
            bool any = (checks ?? new List<ProjectBook.UnitCheck>()).Any(c => c.Used);
            s.Rows[unitsStep][0] = new XCell(new XFormula("IF(" + inUse + "=0,\"" + NotYet + "\",IF(" + missing + "=0,\"ok\",\"to do\"))", any ? "ok" : NotYet), state);
            s.Rows[unitsStep][3] = new XCell(new XFormula("IF(" + inUse + "=0,\"once a connection uses a template\",IF(" + missing + "=0,\"none missing\"," + missing + "&\" unit(s) missing\"))", any ? "none missing" : "once a connection uses a template"), cellB);
            // the helper cells of the counts, in the two hidden columns
            for (int k = 0; k < Math.Max(cnt.NoRow.Count, cnt.EmptyEnds.Count); k++)
            {
                while (s.Rows.Count <= k) s.Add();
                object[] was = s.Rows[k] ?? new object[0];
                var row = new object[Math.Max(9, was.Length)];
                for (int x = 0; x < was.Length; x++) row[x] = was[x];
                // (an array formula: the count multiplies a matrix, which every Excel then works out as one)
                if (k < cnt.NoRow.Count) { var nr = new XFormula(cnt.NoRow[k], "0"); nr.Array = true; row[7] = nr; }
                if (k < cnt.EmptyEnds.Count) row[8] = new XFormula(cnt.EmptyEnds[k], "0");
                s.Rows[k] = row;
            }
            s.Width(0, 17); s.Width(1, 64); s.Width(2, 36); s.Width(3, 46);
            s.Landscape = true; s.FitToWidth = true;
            Palette.OneHeader(s);
            return s;
        }

        // tblStart of a workbook: setting -> value (empty when the table is not there)
        public static Dictionary<string, string> Settings(string workbook)
        {
            var d = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            XWorkbook wb = Xlsx.Read(workbook);
            List<Dictionary<string, string>> rows = wb.TableRows("tblStart");
            if (rows == null) return d;
            foreach (var r in rows)
            {
                string k, v;
                if (r.TryGetValue("Setting", out k) && !string.IsNullOrEmpty(k)) d[k.Trim()] = r.TryGetValue("Value", out v) ? (v ?? "").Trim() : "";
            }
            return d;
        }

        // One setting of the Start tab changed in a workbook that is there, and nothing else of it: the one cell is
        // written in place (the workbook is not built again, as a refresh builds it), and the workbook as it was is
        // kept in calcflow\backups first, named for Setup. Excel calculates the workbook in full when it next opens
        // it, so that whatever reads the setting follows. Returns the copy's path. Throws when the Start tab has no
        // such setting, or the workbook cannot be written (open in Excel).
        public static string SetSetting(string workbook, string key, string value)
        {
            XWorkbook wb = Xlsx.Read(workbook);
            XTable t = wb.Table("tblStart");
            XSheet s = t == null ? null : wb.Sheet(t.Sheet);
            int cs = t == null ? -1 : Array.FindIndex(t.Columns, c => string.Equals(c, "Setting", StringComparison.OrdinalIgnoreCase));
            int cv = t == null ? -1 : Array.FindIndex(t.Columns, c => string.Equals(c, "Value", StringComparison.OrdinalIgnoreCase));
            int row = -1;
            if (s != null && cs >= 0 && cv >= 0)
                for (int r = t.Top + 1; r <= t.Bottom - t.TotalsRows && row < 0; r++)
                    if (string.Equals(s.Text(r, t.Left + cs).Trim(), key, StringComparison.OrdinalIgnoreCase)) row = r;
            if (row < 0) throw new Exception(Path.GetFileName(workbook) + " has no '" + key + "' setting on its Start tab");
            string dir = Path.GetDirectoryName(Path.GetFullPath(workbook)), tmp = Path.Combine(dir, "~setup-" + Path.GetFileName(workbook));
            XlsxPatch.Write(workbook, tmp, new[] { new CellWrite(t.Sheet, Xlsx.Ref(row, t.Left + cv), value) }, true);
            string keep = Path.Combine(Path.Combine(dir, "calcflow"), BackupFolder);
            Directory.CreateDirectory(keep);
            string stem = Path.GetFileNameWithoutExtension(workbook) + " (before setup " + DateTime.Now.ToString("yyyy-MM-dd HHmmss", System.Globalization.CultureInfo.InvariantCulture);
            string backup = Path.Combine(keep, stem + ").xlsx");
            for (int n = 2; File.Exists(backup); n++) backup = Path.Combine(keep, stem + " " + n.ToString(System.Globalization.CultureInfo.InvariantCulture) + ").xlsx");
            try { File.Move(workbook, backup); }
            catch { if (File.Exists(tmp)) File.Delete(tmp); throw; }
            File.Move(tmp, workbook);
            return backup;
        }

        // CRLF, the console's code page
        static string WriteLauncher(string dir, string fileName, string text)
        {
            string p = Path.Combine(dir, fileName);
            File.WriteAllText(p, text.Replace("\n", "\r\n"), Encoding.Default);
            return p;
        }

        // inside quotes on a batch line only % is special
        static string Bat(string s) { return (s ?? "").Replace("%", "%%"); }

        // an echo line: the characters cmd would act on are escaped
        static string Echo(string s)
        {
            var sb = new StringBuilder();
            foreach (char c in s ?? "")
            {
                if (c == '%') sb.Append("%%");
                else if ("^&|<>()".IndexOf(c) >= 0) sb.Append('^').Append(c);
                else sb.Append(c);
            }
            return sb.ToString();
        }
    }
}

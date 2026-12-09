// Models.cs -- the STAAD models a project's calcs are written from. A template marked "Makes a model" (a base plate
// workbook whose macro writes a plate model) is filled in and calculated like any calc; its filled-in copy is then
// opened by the engineer, its macro run, and the model saved as
//
//   <project>\FilledInCalcs\STD Models\<template>_<mark>.std
//
// under the name of the filled-in copy. STAAD writes the model's results beside it (<the same name>.anl). This file
// says, for every such calc, where those files go and how they stand:
//   the .std   Missing | Out of date (the calc ran again after the model was written) | Up to date
//   the .anl   Missing | Out of date (the model was written again after its analysis)  | Up to date
// and what to do next, in words. Nothing here runs a macro: writing the model stays the engineer's, since the
// template's macro asks where to save.
//
// Staad runs STAAD's engine on the models that wait for it, one at a time, as Bentley's help gives the command
// ("STAAD Engine Command Line Syntax"):
//   "<install>\STAAD\SProStaad\SProStaad.exe" STAAD "<model>.std" /s
// in the model's folder. The engine runs without the program's window and writes <model>.anl beside the model;
// /s closes the engine's own window at the end. Each run has a deadline, and its results are read for STAAD's
// closing line and for its error and warning lines.
// C# 5 (Windows PowerShell 5.1 Add-Type, warnings are errors).

using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;

namespace CalcFlow
{
    // one of a model's largest plate results: a von Mises or principal stress, or a bending moment per unit width,
    // with where it is (the Pluto lib's AnlPlateReader reads them from the model's .anl)
    public sealed class ModelStress
    {
        public const string Centre = "Centre", Corner = "Corner";
        public string Point = "";                   // Centre | Corner: the points it is the largest of
        public string Quantity = "", Unit = "", Face = "";
        public double Value;
        public int Element, Joint, LoadCase;       // Joint 0: the element's centre
        public string At { get { return Joint > 0 ? "joint " + Joint.ToString(CultureInfo.InvariantCulture) : "centre"; } }
    }

    public sealed class ModelRow
    {
        public string Calc = "", Mark = "", Template = "";
        public int Step;
        public string Copy = "";            // the filled-in copy the model is written from (full path; "" not there yet)
        public string StdName = "", Std = "", Anl = "";       // the model's name, its full path, its results' full path
        public string Macro = "";           // the template's macro that writes it ("" = the one on its buttons)
        public string StdState = "", AnlState = "", Next = "";
        public string AnlSays = "";         // how STAAD's results end ("" no results): ended normally, 0 errors, 2 warnings
        public bool AnlOk;                  // the results are up to date, reach their end and hold no error
        // the largest plate results of the model, as last read from its .anl (empty: not read, or none to read)
        public readonly List<ModelStress> Stress = new List<ModelStress>();
        public string StressProblem = "";   // why there is none ("" there is, or the results were not read yet)
        public readonly List<string> StressNotes = new List<string>();
        // what was read held against the maxima STAAD prints under each stress table ("" not read, or no stress)
        public string StressCheck = "";
        // the largest von Mises stress of either face over the element centres, or over the corners (NaN: the
        // model prints no such table, or its results were not read)
        public double VonMisesAt(string point)
        {
            var v = Stress.Where(x => string.Equals(x.Point, point, StringComparison.OrdinalIgnoreCase) && x.Quantity.StartsWith("Von Mises", StringComparison.OrdinalIgnoreCase)).Select(x => x.Value).ToList();
            return v.Count == 0 ? double.NaN : v.Max();
        }
        public bool Waiting { get { return Next.Length > 0; } }
        // the calc has run and its model is not written, or was written before the calc ran again: writing it is what
        // it waits for (by hand, or by the tool when Write models is Automatic)
        public bool NeedsWriting { get { return Copy.Length > 0 && (StdState == Models.Missing || StdState == Models.Old); } }
        // the model is written and its results are missing or older than it: STAAD is what it waits for
        public bool NeedsStaad { get { return StdState == Models.Current && (AnlState == Models.Missing || AnlState == Models.Old); } }
    }

    public static class Models
    {
        public const string Folder = "STD Models";
        public const string Missing = "Missing", Old = "Out of date", Current = "Up to date";

        // <project>\FilledInCalcs\STD Models, for the work folder <project>\calcflow: the models of the model in
        // use (those of a model before it go with its filled-in copies, to FilledInCalcs\Earlier\<its name>)
        public static string Dir(string workDir)
        {
            return Path.Combine(CalcRunner.FilledDirOf(workDir), Folder);
        }

        // the model's name for a calc step: the name of its filled-in copy
        public static string FileBase(string template, string mark, string calc, int step)
        {
            var j = new CalcJob();
            j.Template = template; j.Type = mark; j.Calc = calc; j.Step = step;
            return CalcRunner.RecordBase(j);
        }

        // a file of the folder by its name, whatever the case of its letters (STAAD writes .ANL); null: not there
        static string Find(string dir, string name)
        {
            if (!Directory.Exists(dir)) return null;
            return Directory.GetFiles(dir).FirstOrDefault(f => string.Equals(Path.GetFileName(f), name, StringComparison.OrdinalIgnoreCase));
        }

        // every calc step of the plan whose template makes a model, with the state of its files. make: the folder
        // is made when there is such a calc (the engineer saves into it).
        public static List<ModelRow> Build(PlanSet plan, Library lib, string workDir, string rev, bool make)
        {
            var rows = new List<ModelRow>();
            string dir = Dir(workDir);
            CalcStateStore st = CalcStateStore.Load(Path.Combine(Path.Combine(workDir, "data"), "calc-state.csv"));
            foreach (var c in plan.Calcs)
            {
                string calc = PlanSet.V(c, "Calc"), type = PlanSet.V(c, "Type");
                foreach (LibStep s in PlanSet.Steps(lib, type))
                {
                    LibTemplate tpl;
                    if (!lib.Templates.TryGetValue(s.Template, out tpl) || !tpl.Model) continue;
                    var m = new ModelRow();
                    m.Calc = calc; m.Mark = type.Length > 0 ? type : calc; m.Template = s.Template; m.Step = s.Step;
                    m.StdName = FileBase(s.Template, type, calc, s.Step) + ".std";
                    m.Std = Path.Combine(dir, m.StdName);
                    m.Anl = Path.Combine(dir, Path.ChangeExtension(m.StdName, ".anl"));
                    m.Macro = tpl.ModelMacro;
                    rows.Add(m);

                    // the calc's own run comes first: a model is written from its filled-in copy
                    CalcState was = st.Get(calc, s.Step);
                    bool ran = was != null && string.Equals(was.Rev, rev, StringComparison.OrdinalIgnoreCase) && was.Result != "FAILED" && was.Records.Length > 0;
                    if (ran)
                    {
                        string rec = was.Records.Split('|')[0];
                        string full = Path.GetFullPath(Path.Combine(workDir, rec.Replace('\\', Path.DirectorySeparatorChar)));
                        if (File.Exists(full)) m.Copy = full; else ran = false;
                    }
                    if (!ran)
                    {
                        m.Next = PlanSet.V(c, "Status") == "Ready" ? "Run calcs first: you then write the model from the calc's filled-in copy, with its macro" : "The calc is not ready (see Check); you write the model from its filled-in copy once it has run";
                        continue;
                    }
                    string copyName = Path.GetFileName(m.Copy);
                    string std = Find(dir, m.StdName), anl = Find(dir, Path.GetFileName(m.Anl));
                    if (std != null) m.Std = std;
                    if (anl != null) m.Anl = anl;
                    DateTime lastRun;
                    bool timed = DateTime.TryParseExact(was.LastRun, "yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture, DateTimeStyles.None, out lastRun);
                    if (std == null)
                    {
                        m.StdState = Missing;
                        m.Next = "Open " + copyName + ", run its macro, and save the model as " + m.StdName + " in " + Folder;
                        continue;
                    }
                    // (the calc's time is kept to the second: a model written in that same second is not older)
                    if (timed && File.GetLastWriteTime(std) < lastRun)
                    {
                        m.StdState = Old;
                        m.Next = "The calc ran again after the model was written: open " + copyName + ", run its macro, and save over " + m.StdName;
                        if (anl != null) m.AnlState = Old;
                        continue;
                    }
                    m.StdState = Current;
                    if (anl == null) { m.AnlState = Missing; m.Next = "Run " + m.StdName + " in STAAD (its results are read from " + Path.GetFileName(m.Anl) + " beside it)"; }
                    else if (File.GetLastWriteTimeUtc(anl) < File.GetLastWriteTimeUtc(std)) { m.AnlState = Old; m.Next = "The model was written again after its analysis: run " + m.StdName + " in STAAD again"; }
                    else
                    {
                        m.AnlState = Current;
                        AnlVerdict says = Staad.Verdict(anl);
                        m.AnlSays = says.Text;
                        m.AnlOk = says.Ok;
                        if (says.Ok) LoadStress(workDir, m);
                        if (says.Ok && m.StressProblem.Length > 0) m.Next = "Its results give no plate stress: " + m.StressProblem;
                        if (!says.Ok) m.Next = "STAAD's results (" + Path.GetFileName(anl) + ") " + (says.Ended ? "hold " + says.Errors.ToString(CultureInfo.InvariantCulture) + " error(s)" : "do not reach their end") + ": look at the model, write it again, and run it";
                    }
                }
            }
            if (make && rows.Count > 0) Directory.CreateDirectory(dir);
            return rows;
        }

        // ---- the largest plate results of a model, kept beside the calc state: data\models\<model>.stress.csv.
        // The command line reads them from the .anl with the Pluto lib (which this batch cannot name) and hands them
        // over as text; they are read again only when the .anl is newer than the file.
        // (Point since 2026-12-03: the centres and the corners apart. A file kept without it is read again.)
        public static readonly string[] StressHeader = { "Kind", "Point", "Quantity", "Value", "Unit", "Element", "Joint", "Face", "Load Case", "Text" };

        // where what happened when the tool wrote a model is kept: data\models\<model>.macro.log
        public static string MacroLog(string workDir, ModelRow m)
        {
            return Path.Combine(Path.Combine(Path.Combine(workDir, "data"), "models"), Path.GetFileNameWithoutExtension(m.StdName) + ".macro.log");
        }

        public static string StressPath(string workDir, ModelRow m)
        {
            return Path.Combine(Path.Combine(Path.Combine(workDir, "data"), "models"), Path.GetFileNameWithoutExtension(m.StdName) + ".stress.csv");
        }

        // the model's results are there and its stresses were not read from them yet
        public static bool StressDue(string workDir, ModelRow m)
        {
            if (!m.AnlOk || !File.Exists(m.Anl)) return false;
            string p = StressPath(workDir, m);
            return !File.Exists(p) || File.GetLastWriteTimeUtc(p) < File.GetLastWriteTimeUtc(m.Anl) || !KeptAsToday(p);
        }

        // the kept file has today's columns
        static bool KeptAsToday(string path)
        {
            using (var sr = new StreamReader(path))
            {
                string head = sr.ReadLine() ?? "";
                return ("," + head + ",").IndexOf(",Point,", StringComparison.OrdinalIgnoreCase) >= 0;
            }
        }

        // values: point, quantity, value, unit, element, joint, face, load case (as text, a row each). check: how the
        // reading stands against STAAD's own maxima ("" none to say)
        public static void WriteStress(string workDir, ModelRow m, IList<string[]> values, IList<string> problems, IList<string> notes, string check)
        {
            var rows = new List<object[]>();
            foreach (string[] v in values ?? new List<string[]>())
                rows.Add(new object[] { "value", v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7], "" });
            foreach (string p in problems ?? new List<string>()) rows.Add(new object[] { "problem", "", "", "", "", "", "", "", "", p });
            foreach (string n in notes ?? new List<string>()) rows.Add(new object[] { "note", "", "", "", "", "", "", "", "", n });
            if (!string.IsNullOrEmpty(check)) rows.Add(new object[] { "check", "", "", "", "", "", "", "", "", check });
            string path = StressPath(workDir, m);
            Directory.CreateDirectory(Path.GetDirectoryName(path));
            Csv.Write(path, StressHeader, rows);
        }

        static void LoadStress(string workDir, ModelRow m)
        {
            string p = StressPath(workDir, m);
            if (!File.Exists(p) || File.GetLastWriteTimeUtc(p) < File.GetLastWriteTimeUtc(m.Anl) || !KeptAsToday(p)) return;
            foreach (var r in Csv.ReadTable(p))
            {
                string kind = PlanSet.V(r, "Kind");
                if (kind == "check") { m.StressCheck = PlanSet.V(r, "Text"); continue; }
                if (kind == "problem") { m.StressProblem = (m.StressProblem.Length > 0 ? m.StressProblem + "; " : "") + PlanSet.V(r, "Text"); continue; }
                if (kind == "note") { m.StressNotes.Add(PlanSet.V(r, "Text")); continue; }
                var s = new ModelStress();
                s.Point = PlanSet.V(r, "Point");
                s.Quantity = PlanSet.V(r, "Quantity"); s.Unit = PlanSet.V(r, "Unit"); s.Face = PlanSet.V(r, "Face");
                double.TryParse(PlanSet.V(r, "Value"), NumberStyles.Float, CultureInfo.InvariantCulture, out s.Value);
                int.TryParse(PlanSet.V(r, "Element"), NumberStyles.Integer, CultureInfo.InvariantCulture, out s.Element);
                int.TryParse(PlanSet.V(r, "Joint"), NumberStyles.Integer, CultureInfo.InvariantCulture, out s.Joint);
                int.TryParse(PlanSet.V(r, "Load Case"), NumberStyles.Integer, CultureInfo.InvariantCulture, out s.LoadCase);
                m.Stress.Add(s);
            }
        }

        // A calc carried to a new revision of the frame model with its inputs unchanged takes its model and the
        // model's results with it, each with the time it had (so that neither reads as newer than it is). from: the
        // STD Models of the folder the earlier revision's copies were set aside in; to: the one in use.
        public static void Carry(string from, string to, string name)
        {
            if (!Directory.Exists(from) || string.Equals(from, to, StringComparison.OrdinalIgnoreCase)) return;
            foreach (string ext in new[] { ".std", ".anl" })
            {
                string src = Find(from, name + ext);
                if (src == null) continue;
                Directory.CreateDirectory(to);
                string dst = Path.Combine(to, Path.GetFileName(src));
                File.Copy(src, dst, true);
                File.SetLastWriteTimeUtc(dst, File.GetLastWriteTimeUtc(src));
            }
        }
    }

    // how a STAAD output file ends
    public sealed class AnlVerdict
    {
        public bool Ended;
        public int Errors, Warnings;
        public bool Ok { get { return Ended && Errors == 0; } }
        public string Text
        {
            get
            {
                return (Ended ? "ended normally" : "did not reach its end") + ", " + Errors.ToString(CultureInfo.InvariantCulture) + (Errors == 1 ? " error" : " errors") +
                    ", " + Warnings.ToString(CultureInfo.InvariantCulture) + (Warnings == 1 ? " warning" : " warnings");
            }
        }
    }

    public sealed class StaadResult
    {
        public ModelRow Model;
        public bool Ok;
        public string Message = "";
        public double Seconds;
    }

    public static class Staad
    {
        public const string Engine = "SProStaad.exe";

        static readonly Regex Flag = new Regex(@"^\s*\*+\s*(ERROR|WARNING)", RegexOptions.IgnoreCase);

        // STAAD's closing line, and its lines that start with stars and ERROR or WARNING
        public static AnlVerdict Verdict(string anl)
        {
            var v = new AnlVerdict();
            foreach (string line in File.ReadLines(anl))
            {
                if (line.IndexOf("END OF THE STAAD", StringComparison.OrdinalIgnoreCase) >= 0) { v.Ended = true; continue; }
                Match m = Flag.Match(line);
                if (!m.Success) continue;
                if (char.ToUpperInvariant(m.Groups[1].Value[0]) == 'E') v.Errors++; else v.Warnings++;
            }
            return v;
        }

        // The engine to run. given: the path on the Start tab (the engine itself, or a folder it is under); blank:
        // looked for where STAAD.Pro installs, the newest. "" when there is none.
        public static string Find(string given)
        {
            string g = (given ?? "").Trim().Trim('"');
            if (g.Length > 0)
            {
                if (File.Exists(g)) return Path.GetFullPath(g);
                if (!Directory.Exists(g)) return "";
                return Newest(SafeFiles(g, Engine, true));
            }
            var found = new List<string>();
            var roots = new List<string>();
            foreach (string name in new[] { "ProgramW6432", "ProgramFiles", "ProgramFiles(x86)" })
            {
                string root = Environment.GetEnvironmentVariable(name);
                if (!string.IsNullOrEmpty(root) && !roots.Contains(root, StringComparer.OrdinalIgnoreCase)) roots.Add(root);
            }
            foreach (string root in roots)
            {
                string eng = Path.Combine(Path.Combine(root, "Bentley"), "Engineering");
                if (!Directory.Exists(eng)) continue;
                foreach (string d in SafeDirs(eng, "STAAD.Pro*"))
                    found.AddRange(SafeFiles(d, Engine, true));
            }
            return Newest(found);
        }

        static string Newest(IEnumerable<string> files)
        {
            return files.OrderByDescending(f => File.GetLastWriteTimeUtc(f)).FirstOrDefault() ?? "";
        }

        static string[] SafeDirs(string dir, string pattern)
        {
            try { return Directory.GetDirectories(dir, pattern); }
            catch (IOException) { return new string[0]; }
            catch (UnauthorizedAccessException) { return new string[0]; }
        }

        static string[] SafeFiles(string dir, string pattern, bool deep)
        {
            try { return Directory.GetFiles(dir, pattern, deep ? SearchOption.AllDirectories : SearchOption.TopDirectoryOnly); }
            catch (IOException) { return new string[0]; }
            catch (UnauthorizedAccessException) { return new string[0]; }
        }

        // STAAD on each model, one at a time, in the model's folder. options: what follows the model's name ("/s").
        // A run that has not ended after timeoutSeconds is stopped. log: a line a model, as it ends.
        public static List<StaadResult> Run(string program, string options, IList<ModelRow> models, int timeoutSeconds, Action<string> log)
        {
            var list = new List<StaadResult>();
            Progress.Begin("staad", "Running STAAD", models.Count);
            foreach (ModelRow m in models)
            {
                Progress.Next("staad", m.StdName);
                StaadResult r = One(program, options, m, timeoutSeconds);
                list.Add(r);
                if (log != null) log((r.Ok ? "ok       " : "failed   ") + m.StdName + ": " + r.Message + " (" + r.Seconds.ToString("0", CultureInfo.InvariantCulture) + " s)");
            }
            Progress.End("staad");
            return list;
        }

        static StaadResult One(string program, string options, ModelRow m, int timeoutSeconds)
        {
            var r = new StaadResult();
            r.Model = m;
            var clock = Stopwatch.StartNew();
            string dir = Path.GetDirectoryName(m.Std), name = Path.GetFileName(m.Std);
            DateTime before = File.GetLastWriteTimeUtc(m.Std);
            // the results there before the run: a model that did not change keeps its time, so results newer than
            // the model are this run's only when they were written again (as StaadEngine, scripts/arms)
            string anlName = Path.ChangeExtension(name, ".anl");
            string old = Results(dir, anlName);
            DateTime? oldTime = old == null ? (DateTime?)null : File.GetLastWriteTimeUtc(old);
            try
            {
                var psi = new ProcessStartInfo();
                psi.FileName = program;
                psi.Arguments = "STAAD \"" + name + "\"" + (string.IsNullOrEmpty(options) ? "" : " " + options.Trim());
                psi.WorkingDirectory = dir;
                psi.UseShellExecute = false;
                using (Process p = Process.Start(psi))
                {
                    if (!p.WaitForExit(Math.Max(1, timeoutSeconds) * 1000))
                    {
                        try { p.Kill(); } catch (InvalidOperationException) { } catch (System.ComponentModel.Win32Exception) { }
                        r.Message = "STAAD had not ended after " + Span(timeoutSeconds) + " and was stopped";
                        r.Seconds = clock.Elapsed.TotalSeconds;
                        return r;
                    }
                }
            }
            catch (Exception ex)
            {
                r.Message = "STAAD could not be started (" + program + "): " + ex.Message;
                r.Seconds = clock.Elapsed.TotalSeconds;
                return r;
            }
            r.Seconds = clock.Elapsed.TotalSeconds;
            string anl = Results(dir, anlName);
            DateTime now = anl == null ? DateTime.MinValue : File.GetLastWriteTimeUtc(anl);
            bool same = anl != null && oldTime.HasValue && now == oldTime.Value;
            if (anl == null || now < before || same)
            {
                r.Message = "STAAD ended and wrote no results (" + anlName + " is " + (anl == null ? "not there" : now < before ? "older than the model" : "as it was before the run") + ")";
                return r;
            }
            m.Anl = anl;
            AnlVerdict v = Verdict(anl);
            r.Ok = v.Ok;
            r.Message = v.Text;
            return r;
        }

        // the results of a model in its folder, whatever the case of the name STAAD gave them (null: none)
        public static string Results(string dir, string anlName)
        {
            return Directory.GetFiles(dir).FirstOrDefault(f => string.Equals(Path.GetFileName(f), anlName, StringComparison.OrdinalIgnoreCase));
        }

        static string Span(int seconds)
        {
            return seconds >= 120 ? (seconds / 60).ToString(CultureInfo.InvariantCulture) + " minutes" : seconds.ToString(CultureInfo.InvariantCulture) + " seconds";
        }
    }
}

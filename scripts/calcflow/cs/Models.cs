// Models.cs -- the STAAD models a project's calcs are written from. A template marked "Makes a model" (a base plate
// workbook whose macro writes a plate model) is filled in and calculated like any calc; its filled-in copy is then
// opened by the engineer, its macro run, and the model saved as
//
//   <project>\FilledInCalcs\<anl name>\STD Models\<template>_<mark>.std
//
// under the name of the filled-in copy. STAAD writes the model's results beside it (<the same name>.anl). This file
// says, for every such calc, where those files go and how they stand:
//   the .std   Missing | Out of date (the calc ran again after the model was written) | Up to date
//   the .anl   Missing | Out of date (the model was written again after its analysis)  | Up to date
// and what to do next, in words. Nothing here runs a macro or STAAD.
// C# 5 (Windows PowerShell 5.1 Add-Type, warnings are errors).

using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;

namespace CalcFlow
{
    public sealed class ModelRow
    {
        public string Calc = "", Mark = "", Template = "";
        public int Step;
        public string Copy = "";            // the filled-in copy the model is written from (full path; "" not there yet)
        public string StdName = "", Std = "", Anl = "";       // the model's name, its full path, its results' full path
        public string StdState = "", AnlState = "", Next = "";
        public bool Waiting { get { return Next.Length > 0; } }
    }

    public static class Models
    {
        public const string Folder = "STD Models";
        public const string Missing = "Missing", Old = "Out of date", Current = "Up to date";

        // <project>\FilledInCalcs\<rev>\STD Models, for the work folder <project>\calcflow
        public static string Dir(string workDir, string rev)
        {
            var r = new CalcRunner(workDir, rev, "");
            return Path.Combine(r.FilledDir, Folder);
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
            string dir = Dir(workDir, rev);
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
                        m.Next = PlanSet.V(c, "Status") == "Ready" ? "Run calcs: the model is written from the calc's filled-in copy" : "The calc is not ready (see Check); the model is written from its filled-in copy";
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
                    else m.AnlState = Current;
                }
            }
            if (make && rows.Count > 0) Directory.CreateDirectory(dir);
            return rows;
        }

        // A calc carried to a new revision of the frame model with its inputs unchanged takes its model and the
        // model's results with it, each with the time it had (so that neither reads as newer than it is).
        public static void Carry(string workDir, string fromRev, string toRev, string name)
        {
            string from = Dir(workDir, fromRev), to = Dir(workDir, toRev);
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
}

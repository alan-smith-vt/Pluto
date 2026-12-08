using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;

// Flow -- what Run all does next (CalcFlow.ps1 all). Each step of a project runs only when it is due, and the rules
// are here, as plain functions on files, so that they are tested without STAAD or Excel:
//
//   FrameBase   where the frame workbook's outputs go: beside it, under the name its own launchers write them
//   FrameWorkbooks   the frame workbooks of a folder (Setup takes the one that is there, or writes one from the
//                    folder's STAAD model: StdModels)
//   StdDue      the STAAD model (.std) is to be written again from the frame workbook, and why ("": it is not)
//   Prints      what a .std prints after its analysis; Missing: the rows to add for what CalcFlow reads
//   StaadDue    the model has no results, or older ones
//   ReadDue     the results were not read for this workbook yet, or have changed since
//   Left/Leave  what a refresh did not settle, so that the same notes do not start a refresh on every run
//
// The frame workbook is Pluto's (scripts/frame/Build-Frame.ps1 on branch pipestress, merged here): its runner writes
// the .std and, beside it, <base>.build.json, which says the workbook and the .std it was written from and as.
namespace CalcFlow
{
    // what a STAAD input prints after its analysis, of what CalcFlow reads from the results
    public sealed class StdPrints
    {
        public bool Analysis;           // it has an analysis command
        public bool MemberForces;       // PRINT MEMBER FORCES in the members' own axes, or PRINT ANALYSIS RESULTS
        public bool GlobalForces;       // PRINT MEMBER FORCES GLOBAL (not what the calcs take)
        public bool Reactions;          // PRINT SUPPORT REACTIONS, or PRINT ANALYSIS RESULTS
    }

    public static class Flow
    {
        // the engine's path for a machine, read by the frame workbook's Run STAAD launcher too
        public const string StaadVariable = "PLUTO_STAAD";
        // the sheet of the frame workbook that holds what follows the analysis, and the rows that print what is read
        public const string RunSheet = "STAAD run";
        public const string ForcesRow = "PRINT MEMBER FORCES ALL", ReactionsRow = "PRINT SUPPORT REACTIONS";

        static bool Same(string a, string b) { return string.Equals((a ?? "").Trim(), (b ?? "").Trim(), StringComparison.OrdinalIgnoreCase); }

        static string Js(string json, string key)
        {
            Match m = Regex.Match(json ?? "", "\"" + Regex.Escape(key) + "\"\\s*:\\s*\"((?:[^\"\\\\]|\\\\.)*)\"");
            return m.Success ? m.Groups[1].Value : "";
        }

        // The workbook is one of Pluto's frame workbooks: it has the sheets a frame model is kept on. (Told by its
        // sheets, since this batch cannot name the frame workbook's own reader.)
        public static bool IsFrameWorkbook(string path)
        {
            try
            {
                XWorkbook wb = Xlsx.Read(path, 2);
                return wb.Sheet("Joints") != null && wb.Sheet("Frames") != null && wb.Sheet(RunSheet) != null;
            }
            catch (Exception) { return false; }
        }

        // the frame workbooks of a folder, by name (CalcFlow's own workbooks, their copies and Excel's lock files apart)
        public static List<string> FrameWorkbooks(string folder)
        {
            var list = new List<string>();
            if (!Directory.Exists(folder)) return list;
            foreach (string f in Directory.GetFiles(folder, "*.xlsx").OrderBy(x => Path.GetFileName(x), StringComparer.OrdinalIgnoreCase))
            {
                string n = Path.GetFileName(f);
                if (n.StartsWith("~$", StringComparison.Ordinal)) continue;
                if (n.StartsWith(Path.GetFileNameWithoutExtension(EngineerWorkbook.FileName), StringComparison.OrdinalIgnoreCase)) continue;
                if (n.StartsWith(Path.GetFileNameWithoutExtension(ModelData.FileName), StringComparison.OrdinalIgnoreCase)) continue;
                if (IsFrameWorkbook(f)) list.Add(f);
            }
            return list;
        }

        // the STAAD models (.std) of a folder, by name: where no frame workbook is there yet, Setup writes one from the
        // project's model
        public static List<string> StdModels(string folder)
        {
            var list = new List<string>();
            if (!Directory.Exists(folder)) return list;
            foreach (string f in Directory.GetFiles(folder).OrderBy(x => Path.GetFileName(x), StringComparer.OrdinalIgnoreCase))
                if (string.Equals(Path.GetExtension(f), ".std", StringComparison.OrdinalIgnoreCase) && !IsKeptCopy(f)) list.Add(f);
            return list;
        }

        // "<name> (before 2026-12-07 101500).std": a model as it was before the frame workbook wrote over it, kept by the
        // frame runner. It is not the project's model.
        public static bool IsKeptCopy(string std)
        {
            return Regex.IsMatch(Path.GetFileName(std) ?? "", @" \(before \d{4}-\d{2}-\d{2} \d{6}\)\.std$", RegexOptions.IgnoreCase);
        }

        // <folder>\<name> of the frame workbook's outputs. Its own "<name> - std.cmd" says the name (the workbook's,
        // or <name>_edit beside the SAP file it was made from); with no launcher there, the workbook's name.
        public static string FrameBase(string frameWorkbook)
        {
            string full = Path.GetFullPath(frameWorkbook), dir = Path.GetDirectoryName(full) ?? "", name = Path.GetFileNameWithoutExtension(full);
            // (the frame workbook's own launcher says the name: its menu "<name>.cmd" since 2026-12-08, "<name> - std.cmd"
            // before; a project that has neither writes under the workbook's own name)
            string outName = name, cmd = Path.Combine(dir, name + " - std.cmd");
            if (!File.Exists(cmd)) cmd = Path.Combine(dir, name + ".cmd");
            if (File.Exists(cmd))
            {
                Match m = Regex.Match(File.ReadAllText(cmd, Encoding.Default), "-Out \"%~dp0([^\"]+)\"");
                string said = m.Success ? m.Groups[1].Value.Replace("%%", "%") : "";
                if (said.Length > 0 && said.IndexOfAny(new[] { '\\', '/', ':' }) < 0) outName = said;
            }
            return Path.Combine(dir, outName);
        }

        // Why the .std of a frame workbook is to be written again ("": it is the workbook's, as it was written).
        public static string StdDue(string frameWorkbook, string basePath)
        {
            string std = basePath + ".std", stamp = basePath + ".build.json";
            if (!File.Exists(std)) return "it is not written yet";
            Match m = Regex.Match(File.Exists(stamp) ? File.ReadAllText(stamp) : "", "\"std\"\\s*:\\s*\\{([^{}]*)\\}");
            if (!m.Success) return "nothing says which workbook it was written from";
            if (!Same(Js(m.Groups[1].Value, "inputSha256"), SharedFile.Sha256(frameWorkbook))) return "the frame workbook has changed since it was written";
            if (!Same(Js(m.Groups[1].Value, "sha256"), SharedFile.Sha256(std))) return "it was changed since it was written";
            return "";
        }

        // a word of a STAAD command, which may be cut to its first letters (PRINT, PRIN, PRI)
        static bool Word(string[] t, int i, string three)
        {
            return i < t.Length && t[i].StartsWith(three, StringComparison.OrdinalIgnoreCase);
        }

        // What a .std prints, counted after its first analysis command (a print before it has no results to print).
        public static StdPrints Prints(string std)
        {
            var p = new StdPrints();
            foreach (string raw in File.ReadLines(std))
            {
                string line = raw.Trim();
                if (line.Length == 0 || line[0] == '*') continue;
                string[] t = line.Split(new[] { ' ', '\t' }, StringSplitOptions.RemoveEmptyEntries);
                if (Word(t, 0, "PRI"))
                {
                    if (!p.Analysis) continue;
                    if (Word(t, 1, "MEM") && Word(t, 2, "FOR"))
                    {
                        if (t.Any(x => x.StartsWith("GLO", StringComparison.OrdinalIgnoreCase))) p.GlobalForces = true; else p.MemberForces = true;
                    }
                    else if (Word(t, 1, "SUP") && Word(t, 2, "REA")) p.Reactions = true;
                    else if (Word(t, 1, "ANA") && Word(t, 2, "RES")) { p.MemberForces = true; p.Reactions = true; }
                    continue;
                }
                // PERFORM ANALYSIS, PDELTA ... ANALYSIS, PERFORM CABLE ANALYSIS ...
                if (t.Skip(1).Any(x => x.StartsWith("ANAL", StringComparison.OrdinalIgnoreCase))) p.Analysis = true;
            }
            return p;
        }

        // What is missing of what CalcFlow reads, each as a line that says what to do in the frame workbook
        // (reactions: a template in use takes support reactions). Empty: the results will hold what is read.
        public static List<string> Missing(StdPrints p, bool reactions)
        {
            var list = new List<string>();
            const string row = "On the frame workbook's " + RunSheet + " sheet add a row: Action = PRINT, Text = ";
            if (!p.Analysis) { list.Add("the model has no analysis command: nothing would be calculated"); return list; }
            if (!p.MemberForces)
                list.Add("no member forces are printed" + (p.GlobalForces ? " in the members' own axes (PRINT MEMBER FORCES GLOBAL is not what the calcs take)" : "") +
                         ", and the beam end forces are read from them. " + row + ForcesRow);
            if (reactions && !p.Reactions)
                list.Add("no support reactions are printed, and a template in use takes them. " + row + ReactionsRow);
            return list;
        }

        // the results of a model: <name>.anl beside it, whatever its case (null: none)
        public static string AnlOf(string std)
        {
            string full = Path.GetFullPath(std);
            return Staad.Results(Path.GetDirectoryName(full) ?? "", Path.ChangeExtension(Path.GetFileName(full), ".anl"));
        }

        // Why STAAD is to run on a model ("": its results are there and not older than it).
        public static string StaadDue(string std)
        {
            string anl = AnlOf(std);
            if (anl == null) return "it has no results yet";
            if (File.GetLastWriteTimeUtc(anl) < File.GetLastWriteTimeUtc(std)) return "its results are older than the model";
            return "";
        }

        // Why an .anl is to be read for a project ("": it is the one that was read last, unchanged). projectDir: the
        // folder of CalcFlow.xlsx; what was read is the package its calcflow\current-package.txt names.
        public static string ReadDue(string projectDir, string anl)
        {
            string work = Path.Combine(projectDir, "calcflow"), ptr = Path.Combine(work, "current-package.txt");
            if (!File.Exists(ptr)) return "no results have been read for this workbook yet";
            string name = File.ReadAllText(ptr).Trim();
            string man = Path.Combine(Path.Combine(Path.Combine(work, "package"), name), "manifest.json");
            if (!File.Exists(man)) return "what was read last is not there any more";
            if (!Same(name, Path.GetFileNameWithoutExtension(anl))) return "the results read last are another file's (" + name + ")";
            if (!Same(Js(File.ReadAllText(man), "sourceSha256"), SharedFile.Sha256(anl))) return "the results have changed since they were read";
            return "";
        }

        static string LeftPath(string projectDir) { return Path.Combine(Path.Combine(Path.Combine(projectDir, "calcflow"), "data"), "flow-left.txt"); }

        // the notes the last refresh of Run all did not settle (it is not started again for these alone)
        public static HashSet<string> Left(string projectDir)
        {
            var set = new HashSet<string>(StringComparer.Ordinal);
            string p = LeftPath(projectDir);
            if (File.Exists(p)) foreach (string l in File.ReadAllLines(p)) if (l.Trim().Length > 0) set.Add(l.Trim());
            return set;
        }

        public static void Leave(string projectDir, IEnumerable<string> notes)
        {
            string p = LeftPath(projectDir);
            List<string> lines = (notes ?? new string[0]).Select(n => (n ?? "").Replace("\r", " ").Replace("\n", " ").Trim()).Where(n => n.Length > 0).ToList();
            if (lines.Count == 0) { if (File.Exists(p)) File.Delete(p); return; }
            Directory.CreateDirectory(Path.GetDirectoryName(p));
            File.WriteAllLines(p, lines.ToArray());
        }
    }
}

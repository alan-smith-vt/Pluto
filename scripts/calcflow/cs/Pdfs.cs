// Pdfs.cs -- the filled-in calcs printed to PDF (2026-12-09, asked by the engineer). For each calc the project uses
// whose template reports a result (Use = Y on Setup Results), each tab of its filled-in copy that holds a reported
// result is printed, a PDF of its own, as the template prints it (the tab's own print area and page set-up). A
// reported result is a ratio, a status or a value; a flag that only says the calc worked (Kind = health) is not
// one, so a solver tab that holds nothing else is not printed:
//
//   <project>\FilledInCalcs\PDF\<the filled-in copy's name>.pdf
//
// The copy's name says the template and the connection. Where a copy has results on more than one tab, each PDF
// adds its tab: "<copy> - <tab>.pdf". A template workbook with several calc tabs is several templates here, so
// only the tabs the project uses come out, and nothing else of the workbook.
//
// A PDF is printed when it is missing or older than its copy. It never outlives the copy it was printed from:
// the runner removes it when the calc is written again, and moves it with the copy when the calc is taken out of
// the workbook (No longer used) or its model gets a new name (Earlier\<name>\PDF); a calc carried to the new
// model takes its PDF along (Run.cs).
//
// Printing itself is Excel's, in a child stage with a deadline (stages\Print-Pdfs.ps1). Where there is no Excel,
// LibreOffice prints: it prints every tab of a workbook, so it is handed a copy in which no other tab has anything
// to print (XlsxPatch.OnlySheet).
// C# 5 (Windows PowerShell 5.1 Add-Type, warnings are errors).

using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;

namespace CalcFlow
{
    // one tab of one filled-in copy, and the PDF it is printed to
    public sealed class PdfJob
    {
        public string Calc = "", Template = "", Copy = "", Sheet = "", Pdf = "", State = "", Problem = "";
        public int Step;
        public string Name { get { return Path.GetFileName(Pdf); } }
        public bool Due { get { return Problem.Length == 0 && State != Pdfs.Current; } }
    }

    public sealed class PdfPlan
    {
        public readonly List<PdfJob> Jobs = new List<PdfJob>();
        // calc steps that have no PDF: not run on this model (or not ready), ended invalid or failed, a template that
        // reports no result, a filled-in copy that is not there
        public int NotRun, NotOk, NoResult, NoCopy;
        // PDFs named after a copy of the plan that are no tab's of it now (a result no longer reported)
        public readonly List<string> Strays = new List<string>();
    }

    public static class Pdfs
    {
        public const string Folder = "PDF";
        public const string Missing = "Missing", Old = "Out of date", Current = "Up to date";
        const string Sep = " - ";
        const int MaxPath = 259;        // what Windows takes for a file's full name

        // <project>\FilledInCalcs\PDF, for the work folder <project>\calcflow
        public static string Dir(string workDir) { return Path.Combine(CalcRunner.FilledDirOf(workDir), Folder); }

        // the PDF of a tab of a copy: the copy's name, and the tab when the copy prints more than one
        public static string FileName(string copyBase, string sheet, bool several)
        {
            return copyBase + (several ? Sep + CalcRunner.SafeName((sheet ?? "").Trim()) : "") + ".pdf";
        }

        // the PDFs in a folder that were printed from a copy of this name
        public static List<string> Of(string dir, string copyBase)
        {
            if (!Directory.Exists(dir)) return new List<string>();
            return Directory.GetFiles(dir, "*.pdf").Where(f => IsOf(Path.GetFileNameWithoutExtension(f), n => string.Equals(n, copyBase, StringComparison.OrdinalIgnoreCase))).ToList();
        }

        // a PDF's name (without .pdf) is a copy's name, or one followed by " - <tab>": true when isCopy says so of
        // the name or of what stands before one of its " - "
        public static bool IsOf(string pdfName, Func<string, bool> isCopy)
        {
            if (isCopy(pdfName)) return true;
            for (int at = pdfName.IndexOf(Sep, StringComparison.Ordinal); at > 0; at = pdfName.IndexOf(Sep, at + 1, StringComparison.Ordinal))
                if (isCopy(pdfName.Substring(0, at))) return true;
            return false;
        }

        // Every tab to print, with how its PDF stands. jobs: the ready calc steps of the plan (CalcJob.FromPlan), each
        // with the results it reads; rev: the model in use.
        public static PdfPlan Build(IList<CalcJob> jobs, string workDir, string rev)
        {
            var plan = new PdfPlan();
            string dir = Dir(workDir), filled = CalcRunner.FilledDirOf(workDir);
            CalcStateStore st = CalcStateStore.Load(Path.Combine(Path.Combine(workDir, "data"), "calc-state.csv"));
            var wanted = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            var bases = new List<string>();
            foreach (CalcJob j in jobs)
            {
                if (j.Problem.Length > 0) { plan.NotRun++; continue; }
                var sheets = new List<string>();
                foreach (OutputRead r in j.Reads)
                    if (r.Out.Kind != "health" && !sheets.Contains(r.Sheet, StringComparer.OrdinalIgnoreCase)) sheets.Add(r.Sheet);
                if (sheets.Count == 0) { plan.NoResult++; continue; }
                CalcState s = st.Get(j.Calc, j.Step);
                if (s == null || !string.Equals(s.Rev, rev, StringComparison.OrdinalIgnoreCase)) { plan.NotRun++; continue; }
                if (s.Result != "OK") { plan.NotOk++; continue; }
                var recs = s.Records.Split(new[] { '|' }, StringSplitOptions.RemoveEmptyEntries);
                if (recs.Length == 0) { plan.NoCopy++; continue; }
                foreach (string r in recs)
                {
                    string full = Path.GetFullPath(Path.Combine(workDir, r.Replace('\\', Path.DirectorySeparatorChar)));
                    // (a copy kept somewhere else than FilledInCalcs itself is of an earlier way: its step runs again first)
                    if (!File.Exists(full) || !string.Equals(Path.GetDirectoryName(full), filled, StringComparison.OrdinalIgnoreCase)) { plan.NoCopy++; continue; }
                    string b = Path.GetFileNameWithoutExtension(full);
                    if (!bases.Contains(b, StringComparer.OrdinalIgnoreCase)) bases.Add(b);
                    foreach (string sheet in sheets)
                    {
                        var p = new PdfJob();
                        p.Calc = j.Calc; p.Step = j.Step; p.Template = j.Template; p.Copy = full; p.Sheet = sheet;
                        p.Pdf = Path.Combine(dir, FileName(b, sheet, sheets.Count > 1));
                        if (!wanted.Add(p.Name)) continue;
                        if (p.Pdf.Length > MaxPath)
                            p.Problem = "its path has " + p.Pdf.Length.ToString(CultureInfo.InvariantCulture) + " characters, more than Windows takes (" + MaxPath.ToString(CultureInfo.InvariantCulture) + "): shorten the template's Short name, the connection's name or the path of the project folder";
                        p.State = !File.Exists(p.Pdf) ? Missing : File.GetLastWriteTimeUtc(p.Pdf) < File.GetLastWriteTimeUtc(full) ? Old : Current;
                        plan.Jobs.Add(p);
                    }
                }
            }
            foreach (string b in bases)
                foreach (string f in Of(dir, b))
                    if (!wanted.Contains(Path.GetFileName(f)) && !plan.Strays.Contains(f)) plan.Strays.Add(f);
            return plan;
        }

        // A calc carried to a new model with its inputs unchanged takes the PDFs of its copy along, each with the time
        // it had. from: the PDF folder its copy was set aside with; to: the one in use.
        public static void Carry(string from, string to, string copyBase)
        {
            if (string.Equals(from, to, StringComparison.OrdinalIgnoreCase)) return;
            foreach (string src in Of(from, copyBase))
            {
                Directory.CreateDirectory(to);
                string dst = Path.Combine(to, Path.GetFileName(src));
                File.Copy(src, dst, true);
                File.SetLastWriteTimeUtc(dst, File.GetLastWriteTimeUtc(src));
            }
        }

        // One tab printed by LibreOffice, for a machine without Excel: LibreOffice prints every tab of a workbook, so
        // it is given a copy in which only this one has something to print (the filled-in copy itself is only read).
        public static void PrintWithLibreOffice(string soffice, PdfJob job, string tmpDir, string profileDir, int timeoutSeconds)
        {
            Directory.CreateDirectory(tmpDir);
            string one = Path.Combine(tmpDir, "tab" + Path.GetExtension(job.Copy).ToLowerInvariant()), made = Path.Combine(tmpDir, "tab.pdf");
            try
            {
                XlsxPatch.OnlySheet(job.Copy, one, job.Sheet);
                if (File.Exists(made)) File.Delete(made);
                LibreOffice.Convert(soffice, new[] { one }, tmpDir, "pdf", profileDir, timeoutSeconds);
                Directory.CreateDirectory(Path.GetDirectoryName(job.Pdf));
                if (File.Exists(job.Pdf)) File.Delete(job.Pdf);
                File.Move(made, job.Pdf);
            }
            finally
            {
                if (File.Exists(one)) File.Delete(one);
                if (File.Exists(made)) File.Delete(made);
            }
        }
    }
}

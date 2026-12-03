using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;

// StaadEngine -- STAAD.Pro's analysis engine run on a .std, and how the run ended, read from its output (.anl).
// For Build-Frame.ps1 -RunStaad (the frame workbook's "run STAAD" launcher). No STAAD.Pro window is driven: the
// engine is a program of its own, started the way Bentley documents it,
//     "<...>\SProStaad.exe" STAAD "<model>.std" /s
// in the model's folder; /s closes the engine's own log window at its end. That command ran on STAAD.Pro 2025 on the
// production machine on 2026-12-02, from the CalcFlow tool (branch CalcFlow, scripts/calcflow/cs/Models.cs, class
// Staad): this is the same finding, starting and reading, kept here so that one class can run STAAD for both. C# 5.
//
//   Find(given)     the engine: given (its path, or a folder it is under), else the newest under
//                   <Program Files>\Bentley\Engineering\STAAD.Pro*; "" when there is none
//   Run(...)        one run, waited for; a run that has not ended after the timeout is stopped
//   Verdict(anl)    STAAD's closing line, and its lines that start with stars and ERROR or WARNING
//
// Not known yet: what the engine leaves in the .anl of a model it stops on (no failing model has been run). The
// reading counts the flagged lines and looks for the closing line, so a run that stopped early reads as not ended.

// how a STAAD output file ended
public sealed class StaadVerdict
{
    public const int Kept = 50;                 // flagged lines kept of each kind (all are counted)
    public bool Ended;
    public int Errors, Warnings;
    public readonly List<string> ErrorLines = new List<string>(), WarningLines = new List<string>();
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

// one run of the engine
public sealed class StaadRun
{
    public bool Ok;                 // the run ended, wrote its output, and the output has no error
    public bool Started, TimedOut;
    public string Program = "", Arguments = "", Folder = "";
    public string Anl;              // the output file, when the run wrote one
    public StaadVerdict Verdict;    // its reading, when there is one
    public string Message = "";     // how it ended, in words
    public double Seconds;
}

public static class StaadEngine
{
    public const string Program = "SProStaad.exe";
    public const string DefaultOptions = "/s";

    static readonly Regex Flag = new Regex(@"^\s*\*+\s*(ERROR|WARNING)", RegexOptions.IgnoreCase);

    public static StaadVerdict Verdict(string anl)
    {
        var v = new StaadVerdict();
        foreach (string line in File.ReadLines(anl))
        {
            if (line.IndexOf("END OF THE STAAD", StringComparison.OrdinalIgnoreCase) >= 0) { v.Ended = true; continue; }
            Match m = Flag.Match(line);
            if (!m.Success) continue;
            bool error = char.ToUpperInvariant(m.Groups[1].Value[0]) == 'E';
            if (error) v.Errors++; else v.Warnings++;
            List<string> keep = error ? v.ErrorLines : v.WarningLines;
            if (keep.Count < StaadVerdict.Kept) keep.Add(line.Trim());
        }
        return v;
    }

    public static string Find(string given)
    {
        string g = (given ?? "").Trim().Trim('"');
        if (g.Length > 0)
        {
            if (File.Exists(g)) return Path.GetFullPath(g);
            if (!Directory.Exists(g)) return "";
            return Newest(SafeFiles(g, Program));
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
            foreach (string d in SafeDirs(eng, "STAAD.Pro*")) found.AddRange(SafeFiles(d, Program));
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

    static string[] SafeFiles(string dir, string pattern)
    {
        try { return Directory.GetFiles(dir, pattern, SearchOption.AllDirectories); }
        catch (IOException) { return new string[0]; }
        catch (UnauthorizedAccessException) { return new string[0]; }
    }

    // the command line after the program: the word STAAD, the model's name, the options
    public static string Arguments(string std, string options)
    {
        string o = (options ?? "").Trim();
        return "STAAD \"" + Path.GetFileName(std) + "\"" + (o.Length == 0 ? "" : " " + o);
    }

    // STAAD on one model, in the model's folder, waited for. options: what follows the model's name ("/s").
    public static StaadRun Run(string program, string options, string std, int timeoutSeconds)
    {
        var r = new StaadRun();
        string full = Path.GetFullPath(std), name = Path.GetFileName(full);
        r.Program = program;
        r.Arguments = Arguments(full, options);
        r.Folder = Path.GetDirectoryName(full) ?? "";
        int seconds = Math.Max(1, timeoutSeconds);
        var clock = Stopwatch.StartNew();
        DateTime before = File.GetLastWriteTimeUtc(full);
        // the results there before the run: a model that did not change keeps its time (Build-Frame leaves such a
        // .std as it is), so results newer than the model are this run's only when they were written again
        string anlName = Path.ChangeExtension(name, ".anl");
        string old = Results(r.Folder, anlName);
        DateTime? oldTime = old == null ? (DateTime?)null : File.GetLastWriteTimeUtc(old);
        try
        {
            var psi = new ProcessStartInfo();
            psi.FileName = program;
            psi.Arguments = r.Arguments;
            psi.WorkingDirectory = r.Folder;
            psi.UseShellExecute = false;
            using (Process p = Process.Start(psi))
            {
                r.Started = true;
                if (!p.WaitForExit((int)Math.Min(int.MaxValue, (long)seconds * 1000)))
                {
                    try { p.Kill(); } catch (InvalidOperationException) { } catch (System.ComponentModel.Win32Exception) { }
                    r.TimedOut = true;
                    r.Message = "STAAD had not ended after " + Span(seconds) + " and was stopped";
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
        string anl = Results(r.Folder, anlName);
        DateTime now = anl == null ? DateTime.MinValue : File.GetLastWriteTimeUtc(anl);
        bool same = anl != null && oldTime.HasValue && now == oldTime.Value;
        if (anl == null || now < before || same)
        {
            r.Message = "STAAD ended and wrote no results (" + anlName + " is " + (anl == null ? "not there" : now < before ? "older than the model" : "as it was before the run") + ")";
            return r;
        }
        r.Anl = anl;
        r.Verdict = Verdict(anl);
        r.Ok = r.Verdict.Ok;
        r.Message = r.Verdict.Text;
        return r;
    }

    static string Results(string folder, string anlName)
    {
        return Directory.GetFiles(folder).FirstOrDefault(f => string.Equals(Path.GetFileName(f), anlName, StringComparison.OrdinalIgnoreCase));
    }

    public static string Span(int seconds)
    {
        return seconds >= 120 ? (seconds / 60).ToString(CultureInfo.InvariantCulture) + " minutes" : seconds.ToString(CultureInfo.InvariantCulture) + " seconds";
    }
}

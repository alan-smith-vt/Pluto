using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;

// MemberChecks -- STAAD's member code check results of a model, as the frame .anl reader left them in the package
// (codechecks.csv: a row per member per CHECK CODE command; prints.csv: the commands; members.csv: the members).
// Nothing is judged here: a member's status is STAAD's own, as printed (the engineer, 2026-12-03).
//
//   Checks    every check: a row per member per CHECK CODE command (Model_Data.xlsx's Code Check tab and the design
//             summary's Member checks tab are both these rows)
//   Members   a row per member of the model, with its governing check: the largest ratio over every CHECK CODE of
//             the file. Its status is FAIL where any check says FAIL, else PASS where one says PASS, else NOT DESIGNED;
//             a member the file holds no code check result of says Not checked (no CHECK CODE covers it, or STAAD
//             printed none for it).
// C# 5 (Windows PowerShell 5.1 Add-Type, warnings are errors).
namespace CalcFlow
{
    public sealed class MemberCheckSet
    {
        public bool Any;        // the model's results hold code check rows
        public readonly List<Dictionary<string, string>> Checks = new List<Dictionary<string, string>>();
        public readonly List<Dictionary<string, string>> Members = new List<Dictionary<string, string>>();
        public int Pass, Fail, NotDesigned, NotChecked;
        // the largest ratio of the model, and where
        public double MaxRatio = double.NaN;
        public string MaxMember = "", MaxCritical = "", MaxCase = "", MaxStatus = "";
    }

    public static class MemberChecks
    {
        public const string NotChecked = "Not checked", Failing = "FAIL", Passing = "PASS", NotDesigned = "NOT DESIGNED";
        public static readonly string[] CheckColumns = { "Member", "Check", "Command", "Load list", "Code", "Profile", "Status", "Ratio", "Governs", "Critical", "LC", "Location",
            "Axial", "FX", "FY", "FZ", "MX", "MY", "MZ", "Force unit", "Length unit", "Note" };
        public static readonly string[] MemberColumns = { "Member", "Section", "Status", "Ratio", "Critical", "LC", "Location", "Code", "Check", "Checks", "Failed", "Note" };

        static readonly CultureInfo Inv = CultureInfo.InvariantCulture;
        static string V(Dictionary<string, string> r, string k) { string v; return r.TryGetValue(k, out v) ? (v ?? "") : ""; }
        static long Key(string s) { long v; return long.TryParse(s, NumberStyles.Integer, Inv, out v) ? v : long.MaxValue; }
        static List<Dictionary<string, string>> Table(string folder, string file)
        {
            string p = Path.Combine(folder ?? "", file);
            return File.Exists(p) ? Csv.ReadTable(p) : new List<Dictionary<string, string>>();
        }

        static Dictionary<string, string> Row(params string[] kv)
        {
            var d = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            for (int i = 0; i + 1 < kv.Length; i += 2) d[kv[i]] = kv[i + 1];
            return d;
        }

        public static MemberCheckSet Load(string packageFolder)
        {
            var set = new MemberCheckSet();
            List<Dictionary<string, string>> checks = Table(packageFolder, "codechecks.csv");
            if (checks.Count == 0) return set;
            set.Any = true;
            var command = new Dictionary<string, Dictionary<string, string>>();
            foreach (var p in Table(packageFolder, "prints.csv")) command[V(p, "Order")] = p;

            // a member's largest ratio over every CHECK CODE of the file
            var worst = new Dictionary<string, Dictionary<string, string>>();
            foreach (var r in checks)
            {
                double ratio, old;
                if (!double.TryParse(V(r, "Ratio"), NumberStyles.Float, Inv, out ratio)) continue;
                Dictionary<string, string> w;
                if (!worst.TryGetValue(V(r, "Member"), out w) || !double.TryParse(V(w, "Ratio"), NumberStyles.Float, Inv, out old) || ratio > old) worst[V(r, "Member")] = r;
            }
            foreach (var r in checks.OrderBy(x => Key(V(x, "Member"))).ThenBy(x => Key(V(x, "Print"))))
            {
                Dictionary<string, string> c, w;
                command.TryGetValue(V(r, "Print"), out c);
                set.Checks.Add(Row("Member", V(r, "Member"), "Check", V(r, "Print"), "Command", c == null ? "" : V(c, "Command"), "Load list", c == null ? "" : V(c, "LoadList"),
                    "Code", V(r, "Code"), "Profile", V(r, "Profile"), "Status", V(r, "Status"), "Ratio", V(r, "Ratio"),
                    "Governs", worst.TryGetValue(V(r, "Member"), out w) && ReferenceEquals(w, r) ? "Y" : "", "Critical", V(r, "Critical"), "LC", V(r, "LC"),
                    "Location", V(r, "Location"), "Axial", V(r, "Axial"), "FX", V(r, "FX"), "FY", V(r, "FY"), "FZ", V(r, "FZ"), "MX", V(r, "MX"), "MY", V(r, "MY"), "MZ", V(r, "MZ"),
                    "Force unit", V(r, "Force unit"), "Length unit", V(r, "Length unit"), "Note", V(r, "Note")));
            }

            // a row per member of the model, and one for a member the checks name that the model's list does not have
            var section = new Dictionary<string, string>();
            var ids = new List<string>();
            foreach (var m in Table(packageFolder, "members.csv")) { string id = V(m, "Member"); if (id.Length > 0 && !section.ContainsKey(id)) { section[id] = V(m, "Section"); ids.Add(id); } }
            var byMember = checks.GroupBy(r => V(r, "Member")).ToDictionary(g => g.Key, g => g.ToList());
            foreach (string id in byMember.Keys) if (!section.ContainsKey(id)) { section[id] = ""; ids.Add(id); }
            foreach (string id in ids.OrderBy(Key))
            {
                List<Dictionary<string, string>> mine;
                if (!byMember.TryGetValue(id, out mine))
                {
                    set.NotChecked++;
                    set.Members.Add(Row("Member", id, "Section", section[id], "Status", NotChecked, "Checks", "0", "Failed", "0", "Note", "the file holds no code check result of this member"));
                    continue;
                }
                Dictionary<string, string> g;
                if (!worst.TryGetValue(id, out g)) g = mine[0];
                int failed = mine.Count(r => V(r, "Status") == Failing);
                string status = failed > 0 ? Failing : mine.Any(r => V(r, "Status") == Passing) ? Passing : V(g, "Status").Length > 0 ? V(g, "Status") : NotDesigned;
                string note = V(g, "Note");
                if (V(g, "Status") != status) note = (note.Length > 0 ? note + "; " : "") + "the check with the largest ratio says " + V(g, "Status") + ": the tab of every check has the others";
                if (status == Failing) set.Fail++; else if (status == Passing) set.Pass++; else set.NotDesigned++;
                set.Members.Add(Row("Member", id, "Section", section[id].Length > 0 ? section[id] : V(g, "Profile"), "Status", status, "Ratio", V(g, "Ratio"), "Critical", V(g, "Critical"),
                    "LC", V(g, "LC"), "Location", V(g, "Location"), "Code", V(g, "Code"), "Check", V(g, "Print"),
                    "Checks", mine.Count.ToString(Inv), "Failed", failed.ToString(Inv), "Note", note));
                double ratio;
                if (double.TryParse(V(g, "Ratio"), NumberStyles.Float, Inv, out ratio) && (double.IsNaN(set.MaxRatio) || ratio > set.MaxRatio))
                {
                    set.MaxRatio = ratio; set.MaxMember = id; set.MaxCritical = V(g, "Critical"); set.MaxCase = V(g, "LC"); set.MaxStatus = status;
                }
            }
            return set;
        }
    }
}

// Said.cs -- a problem as the closing block of a run says it: where it is, what is wrong, how to fix it (2026-12-09).
// Check's messages are one sentence each ("beam 4, end I: connection 'X' is not on the 1 Connections tab";
// "column 'Axial force' takes Fx: give its unit in the Unit row"). They are kept as they are, for the log and for
// what reads them; this class takes one apart for the screen:
//   - what stands before the first colon and only names a place (row 6; beam 4, end I; template T; column 'X';
//     connection M-1) goes with the tab into Where;
//   - of the rest, what follows its first colon is the fix; where a message has none, the fix is one known for it;
//   - the note that a tab is hidden goes into Where.
// The planner's problems carry a code: the ones an engineer meets are said in the workbook's words, with the tab
// to go to. C# 5 (Windows PowerShell 5.1 Add-Type, warnings are errors).

using System;
using System.Collections.Generic;
using System.Text.RegularExpressions;

namespace CalcFlow
{
    public static class Said
    {
        public const string HiddenNote = " (this tab is hidden: in Excel, right-click a tab and choose Unhide)";

        // the words that make the start of a message a statement, not the name of a place
        static readonly Regex Says = new Regex(@"\s(has|have|is|are|uses|takes|now|calls|holds|runs|needs)\s", RegexOptions.IgnoreCase);
        static readonly Regex Place = new Regex(@"^(row|beam|template|column|connection)\b", RegexOptions.IgnoreCase);

        // a fix for a message that does not say one: the first whose pattern is found in it
        static readonly string[][] Known =
        {
            new[] { @"is not in the model", "Give the connection to the right beam on 2 Beam ends, then clear this row." },
            new[] { @"is not on the 1 Connections tab", "Choose a connection from the list in the cell, or add this one to 1 Connections." },
            new[] { @"is listed twice|has two rows", "Keep one of the two rows." },
            new[] { @"has no result with Use = Y", "On Setup Results, put Y in Use for each result to report." },
            new[] { @"no load case has Use = Y", "On 3 Load cases, put Y in Use for the cases that count." },
            new[] { @"no load case in use is in (the|its) load set", "On 3 Load cases, type the set's name under Load sets for each case the template takes; or clear the template's Load sets on Setup Templates, and it takes every case in use." },
            new[] { @"which no template takes", "Correct the name under Load sets, or give it to a template on Setup Templates." },
            new[] { @"has a template but no connection name", "Type the connection's name in column A, or clear the row." },
            new[] { @"no template '.*' on the Setup Templates tab", "Choose the template from the list in the Template column." },
            new[] { @"has a connection but no Beam ID", "Give the connection to a beam of the model, then clear this row." },
            new[] { @"is not one of the template's inputs", "Move what is under it to the right column, then delete the column. If you renamed the heading, put its own name back." },
            new[] { @"Source '.*' is not one of the choices", "Choose the Source from the list in its cell." },
            new[] { @"is not a unit CalcFlow knows", "Type a unit such as kip, lbf, kN, in, ft, mm, kip-in, kip-ft or kN-m." },
            new[] { @"so its row belongs on that tab", "Move the row to that template's tab, or change the connection's template on 1 Connections." },
            new[] { @"is not a member at joint", "Type the number of a member that meets this beam at that joint, or clear the cell." },
        };

        static string Cap(string s) { s = (s ?? "").Trim(); return s.Length == 0 ? s : char.ToUpperInvariant(s[0]) + s.Substring(1); }

        static string Stop(string s) { s = (s ?? "").Trim(); return s.Length == 0 || s.EndsWith(".", StringComparison.Ordinal) || s.EndsWith("?", StringComparison.Ordinal) ? s : s + "."; }

        // a problem of the workbook: { where, what, fix }
        public static string[] Parts(string tab, string message)
        {
            string m = (message ?? "").Trim(), where = "Tab " + tab, fix = "";
            bool hidden = m.EndsWith(HiddenNote, StringComparison.Ordinal);
            if (hidden) m = m.Substring(0, m.Length - HiddenNote.Length).Trim();
            int at = m.IndexOf(": ", StringComparison.Ordinal);
            if (at > 0)
            {
                string head = m.Substring(0, at);
                if (Place.IsMatch(head) && !Says.IsMatch(head + " ")) { where += ", " + head; m = m.Substring(at + 2).Trim(); at = m.IndexOf(": ", StringComparison.Ordinal); }
            }
            if (at > 0) { fix = m.Substring(at + 2).Trim(); m = m.Substring(0, at).Trim(); }
            else
                foreach (string[] k in Known)
                    if (Regex.IsMatch(m, k[0], RegexOptions.IgnoreCase)) { fix = k[1]; break; }
            if (hidden) where += " (the tab is hidden: in Excel, right-click a tab and choose Unhide)";
            return new[] { where, Stop(Cap(m)), Stop(Cap(fix)) };
        }

        // a problem of the plan: { where, what, fix }. templatesTab ... : the names of the tabs to send the engineer to
        public static string[] PlanParts(string calc, string code, string message)
        {
            // (a beam end's calc is named as the workbook names the beam end: "Beam 3, end J")
            string words = RegisterSchema.IdWords(calc ?? "");
            string m = (message ?? "").Trim(), where = calc != null && calc.Length > 0 ? (words != calc ? Cap(words) : "Calc " + calc) : "The plan", fix = "";
            switch ((code ?? "").ToUpperInvariant())
            {
                case "OUTPUT_NOT_FORMULA":
                    where = "Tab " + ProjectBook.OutputsTab + (calc != null && calc.Length > 0 ? ", template " + calc : "");
                    m = "A result's cell holds no formula in the template now (" + m + "). The template's rows may have moved.";
                    fix = "Correct the result's Cell and Label cell on " + ProjectBook.OutputsTab + ", as the template has them now.";
                    break;
                case "GUARD_MOVED":
                    where = (calc != null && calc.Length > 0 ? "Template " + calc : "A template");
                    m = "A cell is no longer beside the label it was read with (" + m + "). The template's layout has changed.";
                    fix = "Run Refresh, which reads the template again. For a result, correct its Cell on " + ProjectBook.OutputsTab + ".";
                    break;
                case "TEMPLATE_CHANGED":
                    where = "The templates folder";
                    m = "A template file has changed since the workbook was last refreshed (" + Regex.Replace(m, @"\s*\(?put its SHA-256.*$", "", RegexOptions.IgnoreCase).Trim().TrimEnd(':', ';', ',') + ").";
                    fix = "Run Refresh: it reads the template again and keeps what you typed.";
                    break;
                case "TEMPLATE_MISSING":
                case "TEMPLATE_UNREADABLE":
                    where = "Tab Start, Templates folder";
                    m = "A template file is not in the templates folder, or cannot be read (" + m + ").";
                    fix = "Put the file back, or correct 'Templates folder' on the Start tab; then run Refresh.";
                    break;
                case "BAD_BINDING":
                case "LIBRARY":
                    m = Regex.Replace(m, @"tbl\w+ row \d+:\s*", "");
                    if (Regex.IsMatch(m, @"is a (force|moment), the cell's unit", RegexOptions.IgnoreCase))
                    {
                        where = "A template's tab, the Unit row";
                        m = "A column's unit does not fit what fills it (" + m + ").";
                        fix = "Give a force unit (kip, kN ...) to a column filled by Fx, Fy or Fz, and a moment unit (kip-in, kip-ft, kN-m ...) to one filled by Mx, My or Mz.";
                    }
                    break;
                case "REACTIONS_MISSING":
                    fix = "Print the support reactions in the STAAD model (PRINT SUPPORT REACTION), run it again, then Run all.";
                    break;
                case "FORCES_MISSING":
                    fix = "Print the member forces in the STAAD model (PRINT MEMBER FORCES), run it again, then Run all.";
                    break;
                case "NO_LOAD_SET":
                    where = "Tab " + ProjectBook.LoadCases;
                    fix = "To keep a load case out of a template it is not for, type its set's name under " + ProjectBook.LoadSetsCol + ".";
                    break;
                case "NO_CASES":
                case "NO_COMBOS":
                    where = "Tab " + ProjectBook.LoadCases;
                    fix = "Put Y in Use for the load cases that count.";
                    break;
            }
            return new[] { where, Stop(Cap(m)), Stop(Cap(fix)) };
        }
    }
}

// LoadTable.cs -- a template's table of forces (the rows the tool writes, one a beam end or load case): what it is, how
// its columns are named, and how it is found on a sheet that has no coloured inputs. With it, the words of a Source
// cell that name a table's columns. On its own since 2026-12-10 (it was in ProjectBook.cs): the template reader
// (Harvest.cs, TemplateMap.cs) is made of this, and what is kept of a reading is held to the sources the reader is
// made of (Import-CalcFlow.ps1, Get-CfReaderFiles).
// C# 5 (Windows PowerShell 5.1 Add-Type, warnings are errors).

using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.RegularExpressions;

namespace CalcFlow
{
    public sealed class LoadColumn
    {
        public int Offset;
        public string Field = "", Heading = "", Unit = "", Example = "", LabelCell = "";
        public string List = "";        // the choices of its cells' drop-down in the template, a line each ("" none)
    }

    public sealed class LoadTable
    {
        public string Template = "", Sheet = "", At = "", ForceUnit = "", MomentUnit = "";
        public readonly List<string> Fields = new List<string>();
        public readonly List<LoadColumn> Columns = new List<LoadColumn>();      // the columns that have a heading, for the template's tab
        public int MaxRows;

        // a column of a load table that is typed per beam end, as "Load table columns" writes it: [Stiffened?]
        public static string Typed(string heading) { return "[" + Regex.Replace(heading ?? "", @"[\[\],]+", " ").Trim() + "]"; }
        public static bool IsTyped(string field) { return field != null && field.Length > 2 && field[0] == '[' && field[field.Length - 1] == ']'; }
        // a column typed once per mark, the same on every row of the mark's table: {Grade}
        public static string MarkTyped(string heading) { return "{" + Regex.Replace(heading ?? "", @"[\[\]{},]+", " ").Trim() + "}"; }
        public static bool IsMarkTyped(string field) { return field != null && field.Length > 2 && field[0] == '{' && field[field.Length - 1] == '}'; }

        // the field a heading names ("" when none): Fx (kip) -> Fx, MEMBER -> Beam, Joint -> Node, Load Case -> LC
        public static string FieldOf(string heading, out string unit)
        {
            unit = "";
            string h = heading ?? "";
            Match m = Regex.Match(h, @"[\(\[]\s*([^\)\]]+?)\s*[\)\]]");
            if (m.Success) { unit = m.Groups[1].Value; h = h.Substring(0, m.Index); }
            h = Regex.Replace(h, @"[\s._#:]+", " ").Trim().ToUpperInvariant();
            switch (h)
            {
                case "FX": return "Fx"; case "FY": return "Fy"; case "FZ": return "Fz";
                case "MX": return "Mx"; case "MY": return "My"; case "MZ": return "Mz";
                case "BEAM": case "BEAM NO": case "BEAM ID": case "MEMBER": case "MEMBER NO": case "MEMB": case "LINE": return "Beam";
                case "NODE": case "JOINT": case "JT": return "Node";
                case "LC": case "LOAD": case "LOAD CASE": case "CASE": case "COMB": case "LOAD COMB": case "COMBINATION": return "LC";
                case "SECTION": case "SIZE": case "PROFILE": return "Section";
                default: return "";
            }
        }

        // the load table of a template sheet: the one found among its coloured cells, else (a template read the old
        // way) the one its headings give (On); null when there is none
        public static LoadTable Find(HarvestResult h, string template, string sheet)
        {
            // a template read from its coloured cells has the tables found there, and no other
            if (h.Coloured.Contains(template)) return h.Tables.FirstOrDefault(x => x.Template == template && x.Sheet == sheet);
            return h.Found.FirstOrDefault(x => x.Template == template && x.Sheet == sheet);
        }

        // The load table a sheet's headings give: the first row with three or more force headings side by side; null
        // when there is none. Read from the sheet itself as the workbook is read (until 2026-12-10 from a row kept
        // for every cell of every template, which was most of what a refresh held and most of its time).
        public static LoadTable On(TSheet s)
        {
            string sheet = s.Name;
            var at = new Dictionary<long, string>();            // (row, col) -> the cell's text
            var rowsUsed = new HashSet<int>();
            var calculated = new HashSet<long>();               // the cells that hold a formula
            foreach (TCell c in s.Cells.Values)
            {
                int col = c.Col, row = c.Row;
                if (row < 0) continue;
                rowsUsed.Add(row);
                string v = (c.Value ?? "").Trim();
                if (c.IsFormula) calculated.Add(((long)row << 20) | (uint)col);
                else if (v.Length > 0) at[((long)row << 20) | (uint)col] = v;
            }
            foreach (int row in rowsUsed.OrderBy(x => x))
            {
                var heads = at.Where(kv => (int)(kv.Key >> 20) == row).ToDictionary(kv => (int)(kv.Key & 0xFFFFF), kv => kv.Value);
                string u;
                // a run of named headings in adjacent columns that holds three or more forces (Fx | value | Fy | value is
                // a column of inputs with their labels, not a table) over cells that are typed, not calculated (forces
                // the template works out per bolt or per weld segment are its own table)
                int first = -1, last = -1;
                foreach (int c0 in heads.Keys.OrderBy(x => x))
                {
                    if (FieldOf(heads[c0], out u).Length == 0 || (heads.ContainsKey(c0 - 1) && FieldOf(heads[c0 - 1], out u).Length > 0)) continue;
                    int c1 = c0, forces = 0;
                    while (heads.ContainsKey(c1) && FieldOf(heads[c1], out u).Length > 0)
                    {
                        string f0 = FieldOf(heads[c1], out u);
                        if (f0.Length == 2 && (f0[0] == 'F' || f0[0] == 'M'))
                        {
                            if (calculated.Contains(((long)(row + 1) << 20) | (uint)c1)) { forces = -1000; }
                            forces++;
                        }
                        c1++;
                    }
                    if (forces >= 3) { first = c0; last = c1 - 1; break; }
                }
                if (first < 0) continue;
                var t = new LoadTable();
                t.Sheet = sheet; t.At = Xlsx.Ref(row + 1, first);
                for (int c = first; c <= last; c++)
                {
                    string f = heads.ContainsKey(c) ? FieldOf(heads[c], out u) : "";
                    u = ""; if (heads.ContainsKey(c)) FieldOf(heads[c], out u);
                    t.Fields.Add(f.Length == 0 ? "-" : f);
                    if (heads.ContainsKey(c))
                    {
                        var lc = new LoadColumn();
                        string below;
                        lc.Offset = c - first; lc.Field = f.Length == 0 ? "-" : f; lc.Heading = Regex.Replace(heads[c], @"\s+", " ").Trim(); lc.Unit = u; lc.LabelCell = Xlsx.Ref(row, c);
                        lc.Example = at.TryGetValue(((long)(row + 1) << 20) | (uint)c, out below) ? below : "";
                        t.Columns.Add(lc);
                    }
                    Unit parsed;
                    if (f.Length == 2 && u.Length > 0 && Units.TryParse(u, out parsed))
                    {
                        if (f[0] == 'F' && t.ForceUnit.Length == 0) t.ForceUnit = u;
                        if (f[0] == 'M' && t.MomentUnit.Length == 0) t.MomentUnit = u;
                    }
                }
                // its rows: the consecutive rows below the heading that hold anything (sample data, or formulas beside)
                int n = 0;
                while (rowsUsed.Contains(row + 1 + n)) n++;
                t.MaxRows = n;
                return t;
            }
            return null;
        }
    }

    // The words of a Source cell that the reader itself needs: what a column of a table the tool writes can hold, and
    // a force read out of a heading. ProjectBook holds the rest of what a Source can be, and gives these under its own
    // name (ProjectBook.Typed, TableField, GuessSource ...).
    public static class SourceWords
    {
        public const string Typed = "Typed here", Own = "Template's own value", PerEnd = "Typed per beam end";
        // the connection's name written into a column of a template's table. Until 2026-12-09 the choice read
        // "Connection mark" (the word is "connection" throughout now); a workbook saved with it is read as before.
        public const string ConnectionName = "Connection name", ConnectionNameWas = "Connection mark";

        public static readonly string[][] TableSources =
        {
            new[] { PerEnd, "" }, new[] { Typed, "" }, new[] { Own, "-" },
            new[] { "Beam number", "Beam" }, new[] { "Node", "Node" }, new[] { "Load case", "LC" }, new[] { "Load case title", "LC title" },
            new[] { "Fx", "Fx" }, new[] { "Fy", "Fy" }, new[] { "Fz", "Fz" }, new[] { "Mx", "Mx" }, new[] { "My", "My" }, new[] { "Mz", "Mz" },
            new[] { "Beam section", "Section" }, new[] { "Connection id", "Connection" }, new[] { ConnectionName, "Mark" }
        };

        // a Source as it reads now (a choice whose wording changed)
        public static string Now(string source) { return Same((source ?? "").Trim(), ConnectionNameWas) ? ConnectionName : source ?? ""; }

        // the field a Source choice stands for in a table column headed heading (null: not a choice)
        public static string TableField(string source, string heading)
        {
            source = Now(source);
            if (Same(source, PerEnd)) return LoadTable.Typed(heading);
            if (Same(source, Typed)) return LoadTable.MarkTyped(heading);
            string[] k = TableSources.FirstOrDefault(x => Same(x[0], source));
            return k == null ? null : k[1];
        }

        // a force of the member end that a label or a cell's name names outright (Fx, My_top, "Fz (kip)"): the Source
        // it gives, else Typed. A unit of the other dimension (a moment unit beside Fx) leaves it typed.
        public static string Guess(string label, string cell, string unit)
        {
            Unit u = null;
            bool known = !string.IsNullOrEmpty(unit) && Units.TryParse(unit, out u);
            foreach (string t in new[] { (label ?? "").Trim(), (cell ?? "").Trim() })
            {
                Match m = Regex.Match(t, @"^([FM][xyz])(?:[_\s(,].*)?$", RegexOptions.IgnoreCase);
                if (!m.Success) continue;
                bool force = char.ToUpperInvariant(m.Groups[1].Value[0]) == 'F';
                if (known && u.Dim != (force ? Dimension.Force : Dimension.Moment)) return Typed;
                return (force ? "F" : "M") + m.Groups[1].Value.Substring(1).ToLowerInvariant();
            }
            return Typed;
        }

        static bool Same(string a, string b) { return string.Equals((a ?? "").Trim(), (b ?? "").Trim(), StringComparison.OrdinalIgnoreCase); }
    }
}

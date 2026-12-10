// HarvestBook.cs -- the workbooks the harvest and map steps write from what the reader found: harvest.xlsx with a
// layout workbook per template (every cell as it was read), and the preview of the coloured cells. They were in
// Harvest.cs and TemplateMap.cs until 2026-12-10: the reader's sources now hold the reading alone, and stand on their
// own (what is kept of a reading is held to them: Import-CalcFlow.ps1, Get-CfReaderFiles).
// C# 5 (Windows PowerShell 5.1 Add-Type, warnings are errors).

using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;

namespace CalcFlow
{
    public static partial class Harvest
    {
        // a sheet of a layout workbook holds at most this many cells (Excel holds 1,048,576 rows; the rest are split off)
        public static int LayoutRowsPerSheet = 1000000;

        // harvest.xlsx: the drafts as tables with the calc library's columns (paste them into the library, or start a
        // library from them) and an index of the layouts; every template's layout in harvest-layout\<Template>.xlsx beside
        // it, one sheet per template sheet (split when longer than a sheet holds). Returns the files written.
        public static string[] WriteWorkbook(HarvestResult r, string path)
        {
            var written = new List<string>();
            string layoutDir = Path.Combine(Path.GetDirectoryName(Path.GetFullPath(path)), "harvest-layout");
            var index = new List<Dictionary<string, string>>();
            foreach (var t in r.Templates)
            {
                string id = t["Template"];
                var rows = r.Layout.Where(x => x["Template"] == id).ToList();
                var sheets = new List<XOutSheet>();
                var names = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                int k = 0;
                foreach (var g in rows.GroupBy(x => x["Sheet"]))
                {
                    var all = g.ToList();
                    for (int part = 0; part * LayoutRowsPerSheet < all.Count || (part == 0 && all.Count == 0); part++)
                    {
                        var chunk = all.Skip(part * LayoutRowsPerSheet).Take(LayoutRowsPerSheet).ToList();
                        string suffix = part == 0 ? "" : " (" + (part + 1).ToString(CultureInfo.InvariantCulture) + ")";
                        string name = SheetName(g.Key, suffix, names);
                        k++;
                        XOutSheet s = WorkbookTables.Sheet(name, "tblLayout" + k.ToString(CultureInfo.InvariantCulture), LayoutColumns, chunk,
                            "template " + id + ", sheet " + g.Key + (part > 0 ? " (part " + (part + 1) + ")" : "") + ": every cell as harvest read it",
                            c => Palette.KindOf("tblLayout", c));
                        Library.Highlights(s, "tblLayout", LayoutColumns, chunk.Count);
                        sheets.Add(s);
                    }
                }
                string file = Path.Combine(layoutDir, SafeFile(id) + ".xlsx");
                var d = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                d["Template"] = id; d["File"] = "harvest-layout/" + SafeFile(id) + ".xlsx";
                d["Sheets"] = string.Join(", ", rows.Select(x => x["Sheet"]).Distinct().ToArray());
                d["Cells"] = rows.Count.ToString(CultureInfo.InvariantCulture);
                d["Inputs"] = r.Inputs.Count(x => x["Template"] == id).ToString(CultureInfo.InvariantCulture);
                d["Outputs"] = r.Outputs.Count(x => x["Template"] == id).ToString(CultureInfo.InvariantCulture);
                index.Add(d);
                if (sheets.Count == 0) continue;
                Directory.CreateDirectory(layoutDir);
                XlsxWriter.Write(file, sheets, null);
                written.Add(file);
            }
            var book = new List<XOutSheet>();
            book.Add(WorkbookTables.Sheet("Templates", "tblHarvestTemplates", LibrarySchema.TemplateColumns, r.Templates, "templates found"));
            XOutSheet ins = WorkbookTables.Sheet("Inputs", "tblHarvestInputs", LibrarySchema.InputColumns, r.Inputs, "fill in Binding for every input the calc needs; delete the rest");
            book.Add(ins);
            XOutSheet outs = WorkbookTables.Sheet("Outputs", "tblHarvestOutputs", LibrarySchema.OutputColumns, r.Outputs, "keep the DCRs and checks to read back; set Check and, for solver checks, Kind health and Expect");
            Library.Highlights(outs, "tblOutputs", LibrarySchema.OutputColumns, r.Outputs.Count);
            book.Add(outs);
            book.Add(WorkbookTables.Sheet("Layouts", "tblHarvestLayouts", new[] { "Template", "File", "Sheets", "Cells", "Inputs", "Outputs" }, index,
                "each template's cells, one workbook per template beside this one (harvest-layout)"));
            if (r.Skipped.Count > 0)
            {
                var sk = r.Skipped.Select(x => { var d = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase); d["File"] = x[0]; d["Why"] = x[1]; return d; }).ToList();
                book.Add(WorkbookTables.Sheet("Skipped", "tblHarvestSkipped", new[] { "File", "Why" }, sk, "files harvest could not read", c => c == "File" ? ColumnKind.Key : ColumnKind.Reference));
            }
            XlsxWriter.Write(path, book, null);
            // a layout left from an earlier harvest of a template no longer there would read as current: it goes
            if (Directory.Exists(layoutDir))
                foreach (string old in Directory.GetFiles(layoutDir, "*.xlsx"))
                    if (!written.Contains(old, StringComparer.OrdinalIgnoreCase)) File.Delete(old);
            written.Insert(0, Path.GetFullPath(path));
            return written.ToArray();
        }

        // a sheet name Excel takes (31 characters, none of : \ / ? * [ ]), unique in the workbook
        static string SheetName(string name, string suffix, HashSet<string> used)
        {
            string b = Regex.Replace(name ?? "", @"[:\\/?*\[\]]", "_").Trim();
            if (b.Length == 0) b = "Sheet";
            string n = (b.Length + suffix.Length > 31 ? b.Substring(0, 31 - suffix.Length) : b) + suffix;
            for (int i = 2; !used.Add(n); i++)
            {
                string x = " " + i.ToString(CultureInfo.InvariantCulture);
                n = (b.Length + suffix.Length + x.Length > 31 ? b.Substring(0, 31 - suffix.Length - x.Length) : b) + suffix + x;
            }
            return n;
        }

        static string SafeFile(string id) { return Regex.Replace(id, @"[^A-Za-z0-9_\-]+", "-"); }
    }

    public static partial class TemplateMap
    {
        // ---- the preview workbook: what was found in every template, for the engineer to look over
        public static List<XOutSheet> Sheets(List<KeyValuePair<string, TemplateMapResult>> templates)
        {
            var inputs = new List<Dictionary<string, string>>();
            var fills = new List<Dictionary<string, string>>();
            var summary = new List<Dictionary<string, string>>();
            Func<int, string> n = i => i.ToString(CultureInfo.InvariantCulture);
            foreach (var t in templates)
            {
                foreach (MapBlock b in t.Value.Blocks)
                    foreach (MapColumn c in b.Columns)
                    {
                        var d = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                        d["Template"] = t.Key; d["Sheet"] = b.Sheet; d["Block"] = b.Range;
                        d["Shape"] = b.Shape + (b.Rows > 1 ? " of " + n(b.Rows) + " rows" : "") + (b.LoadRows ? ", written by the tool" : "");
                        d["Cells"] = c.Cells; d["Heading"] = c.Heading; d["Under"] = c.Group; d["Unit"] = c.Unit; d["Holds now"] = c.Example; d["Filled by"] = c.FilledBy;
                        d["Look at"] = c.Check; d["Notes"] = c.Notes;
                        inputs.Add(d);
                    }
                foreach (var bySheet in t.Value.Blocks.GroupBy(x => x.Sheet))
                {
                    var d = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                    d["Template"] = t.Key; d["Sheet"] = bySheet.Key;
                    d["Single inputs"] = n(bySheet.Where(x => x.Rows == 1).Sum(x => x.Columns.Count));
                    d["Tables to type"] = n(bySheet.Count(x => x.Rows > 1 && !x.LoadRows));
                    d["Tables the tool writes"] = n(bySheet.Count(x => x.LoadRows));
                    d["To look at"] = n(bySheet.Sum(x => x.Columns.Count(c => c.Check.Length > 0)));
                    d["Notes"] = string.Join("; ", t.Value.Notes.Where(x => x.StartsWith(bySheet.Key + ": ", StringComparison.Ordinal)).Select(x => x.Substring(bySheet.Key.Length + 2)).ToArray());
                    summary.Add(d);
                }
                foreach (string note in t.Value.Notes.Where(x => !t.Value.Blocks.Any(bk => x.StartsWith(bk.Sheet + ": ", StringComparison.Ordinal))))
                {
                    int cut = note.IndexOf(": ", StringComparison.Ordinal);
                    var d = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                    d["Template"] = t.Key; d["Sheet"] = cut > 0 ? note.Substring(0, cut) : ""; d["Single inputs"] = "0"; d["Tables to type"] = "0"; d["Tables the tool writes"] = "0"; d["To look at"] = "0";
                    d["Notes"] = cut > 0 ? note.Substring(cut + 2) : note;
                    summary.Add(d);
                }
                foreach (MapFill f in t.Value.Fills)
                {
                    var d = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                    d["Template"] = t.Key; d["Sheet"] = f.Sheet; d["Fill"] = f.Fill; d["Cells"] = n(f.Cells); d["Formula cells"] = n(f.Formulas);
                    d["Taken as inputs"] = f.Input ? "Y" : "N"; d["First cell"] = f.Example;
                    fills.Add(d);
                }
            }
            var sheets = new List<XOutSheet>();
            string[] scols = { "Template", "Sheet", "Single inputs", "Tables to type", "Tables the tool writes", "To look at", "Notes" };
            XOutSheet ss = WorkbookTables.Sheet("Templates", "tblMapTemplates", scols, summary,
                "One row per template sheet that has inputs: how many, and how many the tool is unsure of (To look at). Start with the rows where that is not 0: on the tab Inputs found, filter the column Look at.",
                c => (c == "Template" || c == "Sheet") ? ColumnKind.Key : ColumnKind.Reference);
            foreach (string c in new[] { "Single inputs", "Tables to type", "Tables the tool writes", "To look at" }) WorkbookTables.Numbers(ss, Array.IndexOf(scols, c), "0");
            ss.Width(Array.IndexOf(scols, "Notes"), 70);
            sheets.Add(ss);
            string[] icols = { "Template", "Sheet", "Block", "Shape", "Cells", "Heading", "Under", "Unit", "Holds now", "Filled by", "Look at", "Notes" };
            XOutSheet si = WorkbookTables.Sheet("Inputs found", "tblMapInputs", icols, inputs,
                "A look at what the tool reads as inputs in each template: the cells filled yellow that hold no formula, in blocks of cells that touch. One row per cell, or per column of a list or table. 'Filled by' is the tool's first answer to the one question it will ask about each. Nothing here is used yet: it is for looking over.",
                c => (c == "Template" || c == "Sheet" || c == "Block") ? ColumnKind.Key : c == "Filled by" ? ColumnKind.Input : ColumnKind.Reference);
            si.Width(Array.IndexOf(icols, "Heading"), 34); si.Width(Array.IndexOf(icols, "Under"), 30); si.Width(Array.IndexOf(icols, "Filled by"), 26); si.Width(Array.IndexOf(icols, "Look at"), 34);
            sheets.Add(si);
            string[] fcols = { "Template", "Sheet", "Fill", "Cells", "Formula cells", "Taken as inputs", "First cell" };
            XOutSheet sf = WorkbookTables.Sheet("Fills", "tblMapFills", fcols, fills,
                "Every fill colour found on each template sheet (red, green, blue as six hex digits), with the cells that carry it. Only the yellow family is taken as inputs. A colour with N here that marks cells you fill in is what the tool is missing.",
                c => (c == "Template" || c == "Sheet") ? ColumnKind.Key : ColumnKind.Reference);
            foreach (string c in new[] { "Cells", "Formula cells" }) WorkbookTables.Numbers(sf, Array.IndexOf(fcols, c), "0");
            sheets.Add(sf);
            return sheets;
        }
    }
}

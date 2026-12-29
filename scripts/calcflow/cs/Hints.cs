// Hints.cs -- the note Excel shows beside a cell when it is selected: what the cell is, and what is expected in it.
// It is the input message of a data validation, as in the pipe-review workbooks: no macro, no comment shapes. A
// cell holds one validation, so a column that already has a drop-down gets its note on that validation, and a
// drop-down that spans several columns is split into one a column. Excel's limits are kept by the writer (a title of
// 32 characters, a text of 255). The heading cell of a column says the same as the cells under it.
// C# 5 (Windows PowerShell 5.1 Add-Type, warnings are errors).

using System;
using System.Collections.Generic;
using System.Linq;

namespace CalcFlow
{
    public static class Hints
    {
        const int LastRow = 1999;       // notes reach row 2000, like the drop-downs

        // the note of one column: its cells from firstRow down (0-based), and its heading cell (headRow; -1: none)
        public static void Column(XOutSheet s, int col, int headRow, int firstRow, string title, string text)
        {
            if (string.IsNullOrEmpty(text) || col < 0) return;
            if (headRow >= 0) Add(s, Xlsx.Ref(headRow, col), title, text);
            for (int i = 0; i < s.Validations.Count; i++)
            {
                XValidation v = s.Validations[i];
                int r1, c1, r2, c2;
                if (!Rect(v.Sqref, out r1, out c1, out r2, out c2) || col < c1 || col > c2 || LastRow < r1 || firstRow > r2) continue;
                if (c1 != c2)
                {
                    s.Validations.RemoveAt(i);
                    for (int c = c1; c <= c2; c++)
                    {
                        var one = new XValidation();
                        one.Sqref = Xlsx.Ref(r1, c) + ":" + Xlsx.Ref(r2, c); one.List = v.List; one.Strict = v.Strict; one.PromptTitle = v.PromptTitle; one.Prompt = v.Prompt;
                        s.Validations.Insert(i + c - c1, one);
                    }
                    v = s.Validations[i + col - c1];
                }
                v.PromptTitle = title; v.Prompt = text;
                return;
            }
            Add(s, Xlsx.Ref(firstRow, col) + ":" + Xlsx.Ref(Math.Max(LastRow, firstRow), col), title, text);
        }

        // the note of a range given as it is ("B2:AZ2"): on the drop-down of exactly that range when there is one
        public static void Range(XOutSheet s, string sqref, string title, string text)
        {
            if (string.IsNullOrEmpty(text)) return;
            XValidation v = s.Validations.FirstOrDefault(x => string.Equals(x.Sqref, sqref, StringComparison.OrdinalIgnoreCase));
            if (v != null) { v.PromptTitle = title; v.Prompt = text; }
            else Add(s, sqref, title, text);
        }

        // every column of a tab written by WorkbookTables.Sheet (a note row, the headings in row 2, the rows from 3)
        public static void Table(XOutSheet s, string table, IList<string> cols)
        {
            Dictionary<string, string> notes;
            if (!Notes.TryGetValue(table, out notes)) return;
            string all;
            notes.TryGetValue("*", out all);
            for (int c = 0; c < cols.Count; c++)
            {
                string text;
                if (!notes.TryGetValue(cols[c], out text)) text = all;
                Column(s, c, 1, 2, cols[c], text);
            }
        }

        static void Add(XOutSheet s, string sqref, string title, string text)
        {
            var v = new XValidation();
            v.Sqref = sqref; v.List = ""; v.Strict = false; v.PromptTitle = title; v.Prompt = text;
            s.Validations.Add(v);
        }

        static bool Rect(string sqref, out int r1, out int c1, out int r2, out int c2)
        {
            r1 = c1 = r2 = c2 = 0;
            if (string.IsNullOrEmpty(sqref) || sqref.IndexOf(' ') >= 0) return false;
            string[] p = sqref.Split(':');
            if (!Xlsx.ParseRef(p[0], out c1, out r1)) return false;
            if (p.Length < 2 || !Xlsx.ParseRef(p[1], out c2, out r2)) { c2 = c1; r2 = r1; }
            return true;
        }

        const string Tool = " Written by the tool: a change here is not read, and the next Refresh writes it again.";

        static Dictionary<string, string> D(params string[] kv)
        {
            var d = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            for (int i = 0; i + 1 < kv.Length; i += 2) d[kv[i]] = kv[i + 1];
            return d;
        }

        // table -> column -> the note ("*": every column the table does not name)
        static readonly Dictionary<string, Dictionary<string, string>> Notes = new Dictionary<string, Dictionary<string, string>>(StringComparer.OrdinalIgnoreCase)
        {
            { "tblModelConfig", D(
                "Beam ID", "The member's number in the STAAD model." + Tool,
                "Node I", "The joint at the member's start (end I)." + Tool,
                "Node J", "The joint at the member's end (end J)." + Tool,
                "Section", "The section as the model names it." + Tool,
                "Shape", "The family of the section (W, HSS, L ...)." + Tool,
                "Connection I", "Pick the connection at end I: a name from the 1 Connections tab. Blank = no connection calc at this end.",
                "Connection J", "Pick the connection at end J: a name from the 1 Connections tab. Blank = no connection calc at this end.",
                "Connection I (2)", "A second connection at end I, where the end has more than one calc (a weld and an anchorage, say): a name from the 1 Connections tab. Blank = none.",
                "Connection J (2)", "A second connection at end J, where the end has more than one calc: a name from the 1 Connections tab. Blank = none.",
                "Connection I (3)", "A third connection at end I: a name from the 1 Connections tab. Blank = none.",
                "Connection J (3)", "A third connection at end J: a name from the 1 Connections tab. Blank = none.",
                "Frames into I", "The number of the member that end I connects to (its support). A first guess by the tool: correct it where it is wrong. Blank = it connects to no member, as at a base plate.",
                "Frames into J", "The number of the member that end J connects to (its support). A first guess by the tool: correct it where it is wrong. Blank = it connects to no member, as at a base plate.",
                "Comment", "Your own note on this beam. Kept by Refresh. The calcs do not use it.") },
            { "tblConnectionLib", D(
                "Connection", "A short name of your own: what is joined, the check, which one. W-BP WLD F5 = a W column on its base plate, the weld, a 5/16 fillet. BP ANC 4x0.75. From a detail: W-BP WLD D7-A. The codes are on the Help tab. 2 Beam ends picks from this column.",
                "Template", "Pick the calc template this connection uses: a row of the Setup Templates tab. Then give the connection its row on the tab of that name.",
                "Description", "What the connection is, in your own words. For the reader: the calcs do not use it.",
                "New name", "To rename this connection, type its new name here. The next refresh (Run all does one) gives it that name here, on its template's tab and at every beam end, and clears this cell. A name another connection has is not given.") },
            { "tblConfigTemplates", D(
                "Template", "The template's name, which is also the name of its tab: its ID and its short name." + Tool,
                "ID", "The template's number in this workbook. It never changes, so a template can be renamed." + Tool,
                "Short name", "A name of your own for this template, shown after its ID. Edit it, then run Refresh: the tab and every row that names the template are renamed. An ID and name take 31 characters at most.",
                "File", "The template workbook, under the Templates folder set on the Start tab." + Tool,
                "Sheet", "The sheet of that workbook this calc is named for. The tab may hold inputs of its other sheets too: see the Template Sheets tab." + Tool,
                "Sha256", "The file's fingerprint when it was learned. Check says when the file has changed since." + Tool,
                "Loads", "Envelope: the case of each force's largest and smallest, with what acts with it. All cases: every case in use. Largest of each force: one row, each at its largest size with its sign. Largest and smallest of each force: two rows. Neither is at one time.",
                "Load sets", "The load sets this template takes, by name, separated by commas (LRFD, Seismic): it gets the load cases in use that are in one of them on 3 Load cases. Blank = every case in use.",
                "Sign map", "Which member-end force each force of the template is: the name of a row of the Setup Sign maps tab. IDENTITY = the member end's forces as they are.",
                "Forces", "Member end forces: of the beam end the connection sits at. Support reaction: the reaction at that beam end's joint, for an anchorage where more than the column lands on the base.",
                "Makes a model", "Y for a template whose macro writes a model (a STAAD plate model) from its filled-in copy: all its load rows are then kept in one copy, and it needs no result to read back. Blank for an ordinary calc.",
                "Model macro", "For a template that makes a model, with Write models = Automatic on Start: the macro that writes the model, as its button calls it (WriteModel, or Module1.WriteModel). Blank = the one macro on the workbook's buttons; the run lists them if several.",
                "Load table at", "Only for a template that takes a table of load rows: the table's first cell, such as A2. Blank = the template takes one load case at a time.",
                "Load table columns", "The load table's columns in order: Beam, Node, LC, Fx to Mz, Section, - to leave one alone, [name] typed per beam end, {name} typed per connection. Where the template's tab shows these columns, change its Source row: the tool then writes this cell.",
                "Max rows", "How many rows the load table holds. More rows than this are calculated in several fills of the template.",
                "Force unit", "The unit of the forces in the load table, such as kip or kN. Where the template's tab shows the table's columns, it is the Unit row there that counts.",
                "Moment unit", "The unit of the moments in the load table, such as kip-in or kN-m. Where the template's tab shows the table's columns, it is the Unit row there that counts.",
                "Input cells", "Only when the inputs found are not the ones wanted: the cells to fill, such as B5:B12, F5 or Anchors = table B37:D44. Start with the word also to add to the ones found. Then run Refresh. A ? before a cell: check its address, then take the ? away.",
                "Left out cells", "Cells with the input fill that are not inputs (a line of instructions), such as B3 or Notes!C7. Delete a column from the template's tab and Refresh lists its cell here; clear it to bring the column back. A ? before a cell: check it, then take the ? away.",
                "Result cells", "Only when the results found are not the ones wanted: the cells to read back, such as H98:H107 or DCR = F44. Then run Refresh.",
                "Notes", "Your own note on this template. Kept by Refresh.",
                "Beam ends tab", "The tab where the values this template takes per beam end are typed (the columns in square brackets of its load table). Blank = it has none." + Tool) },
            { "tblTemplateSheets", D(
                "*", "What became of this sheet of a template workbook: the inputs and results found on it, and the tab that holds its inputs." + Tool,
                "Fills found", "The fill colours of the sheet's typed cells, with how many: (inputs) marks those taken as inputs. To take another, add it to Input fill on the Start tab." + Tool,
                "Says", "What the tool made of this sheet, and what to do when it needs an input that was not picked up." + Tool) },
            { "tblModels", D(
                "*", "A STAAD model written from a connection's filled-in copy: where its file goes." + Tool,
                "Filled-in copy", "The connection's filled-in copy, made when the calcs run (Run all): open it and run its macro to write the model." + Tool,
                "Save the model as", "The name to save the model under. Run all looks for this name in the folder STD Models." + Tool,
                "Full path to paste", "The model's full path, worked out from where this workbook is: copy it into the file name box of the macro's save window." + Tool,
                "Folder", "The folder the models are saved in, beside the filled-in copies. Run all makes it." + Tool) },
            { "tblTemplateCells", D(
                "*", "Where each column of a template's tab goes in the template workbook. The tool writes this tab and reads it back: leave it as it is. To change the cells, use Input cells on the Setup Templates tab.") },
            { "tblConfigOutputs", D(
                "Template", "The template the result belongs to. For a result you add by hand: the template's name as on the Setup Templates tab.",
                "Use", "Y = read this result back after every calc. Blank or N = not read.",
                "Check", "The column of the summary this result goes in. Results with the same Check count as one check: the largest governs.",
                "Kind", "dcr: a ratio, judged against the DCR limit. status: a verdict as text (OK, PASS, ADEQUATE and the like pass; any other text is NG). health: a flag that must equal Expect, else the calc is invalid. value: reported as it is.",
                "Expect", "Only for Kind = health: what the cell must show for the calc to count, such as TRUE.",
                "Per row", "Y for a result beside a load table: one value per table row, Cell being its first cell. Blank otherwise.",
                "Result", "The result's name, from its label in the template. For a result you add by hand: any name.",
                "Sheet", "The sheet of the template workbook the result is on.",
                "Cell", "The cell, or the cell's name, the result is read from.",
                "Label cell", "The cell that holds the result's label. The tool checks the label before it reads the result, so a cell that moved is caught. Blank = not checked.",
                "Label", "The label expected in Label cell.") },
            { "tblSignMaps", D(
                "Frame", "A name of your own for this map: the Sign map column of the Setup Templates tab picks it. IDENTITY always exists and needs no row.",
                "Fx", "Which member-end force is the template's Fx: +Fx, -Fy, +Fz ... End axes: x along the member away from the joint, y the member's local y, z = x cross y.",
                "Fy", "Which member-end force is the template's Fy: +Fx, -Fy, +Fz ... End axes: x along the member away from the joint, y the member's local y, z = x cross y.",
                "Fz", "Which member-end force is the template's Fz: +Fx, -Fy, +Fz ... End axes: x along the member away from the joint, y the member's local y, z = x cross y.",
                "Mx", "Which member-end moment is the template's Mx: +Mx, -My, +Mz ... The moments follow the forces: where Fx = +Fz, Mx = +Mz (a mirrored map takes the opposite sign).",
                "My", "Which member-end moment is the template's My: +Mx, -My, +Mz ... The moments follow the forces: where Fy = +Fy, My = +My (a mirrored map takes the opposite sign).",
                "Mz", "Which member-end moment is the template's Mz: +Mx, -My, +Mz ... The moments follow the forces: where Fz = +Fx, Mz = +Mx (a mirrored map takes the opposite sign).",
                "Mirror", "Y only when the template's axes are a mirror image of the member end's (a left-handed set): the moments then take the opposite sign. Blank or N otherwise.",
                "Action", "on_member: the forces as STAAD prints them, acting on the member end. on_connection: the opposite, acting on the connection (all six reversed).",
                "Confirmed", "Y once you have checked this map by hand against the template's own sketch. For your record.",
                "Notes", "Your own note on this map.") },
            { "tblConfigCases", D(
                "LC", "The load case or combination number in the model." + Tool,
                "Title", "The case's title in the model." + Tool,
                "Kind", "What the case is in the model: a primary case, a REPEAT LOAD, or a combination and how it combines." + Tool,
                "Use", "Y = the calcs take this load case. N = left out.",
                "Load sets", "The sets this case is in, by name, separated by commas (LRFD, Seismic). A template that names sets on Setup Templates takes only the cases in one of them. Blank = taken by every template.") }
        };
    }
}

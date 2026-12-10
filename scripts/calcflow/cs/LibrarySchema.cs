// LibrarySchema.cs -- the tables of the calc library and their columns (Library.cs reads and writes them). On its own
// since 2026-12-10: the template reader (Harvest.cs) drafts rows in these columns, and what is kept of a reading is
// held to the sources the reader is made of (Import-CalcFlow.ps1, Get-CfReaderFiles).
// C# 5 (Windows PowerShell 5.1 Add-Type, warnings are errors).

using System;

namespace CalcFlow
{
    public sealed class TableDef
    {
        public string Name = "", Sheet = "", File = "", Note = "";
        public string[] Columns = new string[0];
        public string[] Keys = new string[0];
    }

    public static class LibrarySchema
    {
        public static readonly string[] TemplateColumns = { "Template", "File", "Sha256", "Shape", "MaxCases", "Basis", "Calculation", "Model", "ModelMacro", "Notes" };
        public static readonly string[] InputColumns = { "Template", "Sheet", "Cell", "GuardCell", "GuardText", "Unit", "PerCase", "Binding", "Required", "Overwrites", "Notes", "Example", "Kind", "List", "Description", "Found" };
        public static readonly string[] OutputColumns = { "Template", "Sheet", "Cell", "GuardCell", "GuardText", "Output", "Kind", "Check", "Expect", "PerCase", "Notes", "Example", "Formula", "Found" };
        public static readonly string[] FrameColumns = { "Frame", "Fx", "Fy", "Fz", "Mx", "My", "Mz", "Mirror", "Action", "Confirmed", "Notes" };
        public static readonly string[] TypeColumns = { "Type", "Description", "Slots", "Notes" };
        public static readonly string[] StepColumns = { "Type", "Step", "Template", "Demand", "Slot", "Frame", "Notes" };
        public static readonly string[] ParamColumns = { "Type", "Step", "Param", "Default", "Unit", "Notes" };
        public static readonly string[] SectionColumns = { "Section", "Prop", "Value", "Unit", "Notes" };

        public static readonly TableDef[] Tables =
        {
            Def("tblTemplates", "Templates", "templates.csv", TemplateColumns, new[] { "Template" },
                "one row per locked calc workbook: its file (relative to the templates folder), its SHA-256 (the tool refuses a different file), its shape (single_case: one case in fixed cells; case_table: a block of case rows; multi_connection: many connections in rows)"),
            Def("tblInputs", "Inputs", "inputs.csv", InputColumns, new[] { "Template", "Sheet", "Cell" },
                "one row per input cell (or defined name). GuardCell / GuardText: the label the tool checks before it writes. Binding: where the value comes from (see Guide)"),
            Def("tblOutputs", "Outputs", "outputs.csv", OutputColumns, new[] { "Template", "Sheet", "Cell" },
                "one row per result read back. Kind: dcr (a demand / capacity ratio, summarised by Check), status (OK / NG), health (a solver flag that must equal Expect), value"),
            Def("tblFrames", "Frames", "frames.csv", FrameColumns, new[] { "Frame" },
                "sign maps from a member end's forces (end axes: x along the member away from the joint, y the member's local y, z = x cross y; STAAD's sign) to a template's axes, e.g. Fx = +Fz. Action on_connection negates (the force on the connection). Confirmed = Y once an engineer has checked it"),
            Def("tblTypes", "Types", "types.csv", TypeColumns, new[] { "Type" },
                "one row per connection type. Slots: the member ends besides this one that its bindings name (e.g. support)"),
            Def("tblSteps", "Steps", "steps.csv", StepColumns, new[] { "Type", "Step" },
                "the calcs a type runs, in order: a template each, its demand mode, whose end forces (Slot, default this) and through which Frame"),
            Def("tblParams", "Params", "params.csv", ParamColumns, new[] { "Type", "Step", "Param" },
                "parameter defaults per type (Step blank = every step); a connection's override in the register wins"),
            Def("tblSections", "Sections", "sections.csv", SectionColumns, new[] { "Section", "Prop" },
                "section properties for fn:prop(slot, prop), one row per section and property")
        };

        public static readonly string[] Shapes = { "single_case", "case_table", "multi_connection" };
        public static readonly string[] Demands = { "per_combo", "concurrent_envelope", "abs_envelope", "minmax_envelope", "governing_set" };
        // a step's Slot says whose forces it takes: "this" (the connection's own member end), a slot of the type (the
        // member it frames into), or "reaction": the support reaction at the connection's joint, in its member end's axes
        public const string ReactionSlot = "reaction";
        public static readonly string[] OutputKinds = { "dcr", "status", "health", "value" };
        public static readonly string[] Components = { "Fx", "Fy", "Fz", "Mx", "My", "Mz" };

        static TableDef Def(string name, string sheet, string file, string[] cols, string[] keys, string note)
        {
            var t = new TableDef();
            t.Name = name; t.Sheet = sheet; t.File = file; t.Columns = cols; t.Keys = keys; t.Note = note;
            return t;
        }

        public static TableDef Table(string name)
        {
            foreach (TableDef t in Tables) if (string.Equals(t.Name, name, StringComparison.OrdinalIgnoreCase)) return t;
            return null;
        }
    }
}

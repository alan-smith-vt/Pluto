using System;
using System.Collections.Generic;
using System.IO;

// PipeWorkbookRun  --  running the build from the pipe workbook (2026-10-23; the mechanism is the kit's WbRun since
// 2026-11-05). Build-Pipe.ps1 writes one launcher beside every workbook it writes (-Xlsx, -NewWorkbook, -Refresh,
// -Launchers), and the Start sheet links to it:
//   "<name>.cmd"   Build-Pipe.ps1 -In <name>.xlsx -Menu: the runner's menu (the .cii for CAESAR II, the viewer files,
//                  the 3D viewer), as the frame workbook's (2026-12-29)
// Until then there were two, one per step ("<name> - preview.cmd", -Preview -Watch, and "<name> - cii.cmd", -Cii
// -Preview): they are no longer written, and the ones in a folder are left where they are.
// Outputs are "<name>_edit" when the workbook was made from a .cii of the same name in the same folder.
// C# 5, one global batch (prefix Pipe).

public sealed class PipeWorkbookRun : WbRun
{
    // the menu's steps, as Build-Pipe.ps1 -Menu runs them
    public const string CiiStep = "-Cii -Preview", PreviewStep = "-Preview", ViewStep = "-View";

    // the workbook at xlsxPath, the Pluto repo at repoRoot, the file the model came from (null for a new model)
    public static PipeWorkbookRun For(string xlsxPath, string repoRoot, string sourcePath)
    {
        var r = new PipeWorkbookRun();
        r.Place(xlsxPath, repoRoot, Path.Combine("scripts", "caesar", "Build-Pipe.ps1"), sourcePath, ".cii");
        return r;
    }

    // the menu's launcher (the kit's: WbRun.MenuText, ForeignMenu, WriteMenu)
    public string MenuText() { return MenuText("Build-Pipe.ps1", "CAESAR II, the 3D viewer"); }

    public List<string> WriteLaunchers() { return WriteMenu(MenuText()); }
}

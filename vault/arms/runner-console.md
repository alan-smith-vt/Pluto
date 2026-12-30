---
title: The runners' console
status: current
created: 2026-12-30
---

*↑ [[vault/Pluto Home|Home]] › [[vault/arms/Arms map|Arms map]]*

# The runners' console

What `Build-Pipe.ps1` and `Build-Frame.ps1` show in their window, and so what the pipe and frame workbooks' menus
show: `scripts/lib/Console.ps1`, with the menu and the viewer's lines in `scripts/lib/WorkbookRun.ps1`. Since
2026-12-30 it is laid out as CalcFlow's console is, so that the tools read alike. The same day `Run-Caesar.ps1`,
`Run-StaadFrame.ps1` and `Run-Sap.ps1` took it too.

**State:** checked under PowerShell 7 with the colours off. Not yet seen in Windows PowerShell 5.1's own window, where
the colours and the wait line show.

> [!info]- What a run looks like
> ```text
> ==============================================================
>  Pluto  -  CAESAR II file, Viewer files   <folder>   30 Dec 09:12
> ==============================================================
>   1  Workbook          read  line.xlsx: 125 elements, 112 restraints; made from line.cii
>        - elements changed (1):
>            element 1990-2000: DX 0 -> 30
>   2  CAESAR II file    written  line.cii
>   3  Checks            0 error(s), 1 warning(s), 0 notice(s), 1 info
>        ! the restraint at node 2480 connects to node 2481, which is on no element ...
>   4  Viewer files      written  line.bin + line.features.json
> --------------------------------------------------------------
>  DONE   3 files written, no warnings, 1.3 s
> --------------------------------------------------------------
>  The .cii and the viewer files show the same model.
>  What to do
>    1. In CAESAR II: File > Import > CAESAR II Neutral File, then line.cii.
>  Full log: line.build.log
> ```
> A run that cannot go on:
> ```text
>   1  Workbook          STOPPED
> --------------------------------------------------------------
>  STOPPED: line.xlsx has 2 things to correct
> --------------------------------------------------------------
>   1  Elements!B6
>      "abc" is not a number
>   2  Elements row 8 (E7)
>      the bend radius must be positive, a name (LR, SR, Long, Short, 3D, 5D), or a code CAESAR wrote
>  What to do
>    1. Correct that in line.xlsx, save it, then run this again.
> ```

> [!info]- The parts
> - **The title:** the tool, what the run makes, the folder's name, the time.
> - **One line a step,** numbered: the input read, the model (frame), each file written, the checks (pipe), STAAD's run
>   and SAP2000 (frame), the launcher, the viewer. Its outcome is green when done now, grey when there was nothing to
>   do ("up to date"), yellow when it waits or has something to look at, red when it stopped.
> - **Under a step:** what it has to say (`-`), and its warnings (`!`). The first eight; the rest are in the log.
> - **The closing block,** between two rules, as CalcFlow's:
>   - **DONE** and the tally (files written, notes, warnings, the time); yellow when there are warnings;
>   - **WAITING FOR YOU:** writing over a `.std` needs a yes and there is no window to ask in (exit code 3);
>   - **STOPPED:** with its list, each item as where and what: a workbook's cells that do not read, what STAAD or SAP
>     cannot take exactly, how a file changed outside differs.
>
>   Under it: the plain lines of the run, its notes by phase (the first six of each), **What to do** as numbered
>   steps, and where the log is.
> - **The log:** `<base>.build.log` beside the outputs, written anew by each run. It holds every working line, the ones
>   the plain form prints (`[read   ] ...`, `[notice ] ...`), and the layout's own lines. `-Detail` (or
>   `PLUTO_DETAIL=1`) shows the working lines on the screen as well. A run that writes no file (a check, `-Compare`)
>   keeps no log and shows them.
> - **A save built again** (`-Watch`, or the viewer following the workbook with `-View`): a line with the time, the
>   steps without the lines under them, and one closing line. A save that does not build says STOPPED with its list;
>   the last good files stay.
> - **The menu** (`-Menu`, the workbook's launcher): each choice in colour with its name and what it does. A step
>   closes with its own block, and the menu waits for Enter before it comes back.
> - **Before the title** (switches that do not go together, an input that is not there): one red line, `STOPPED: why`.
> - **Not laid out:** the frame runner's probes (`-Probe`, `-StdProbe`, `-ProbeCheck`). Their lines show under their
>   tags, as every run's did before.
> - **`Run-Caesar.ps1`:** the job, the results (load cases, what each file gave), the viewer files, the viewer; its
>   own menu for a job's results ([[vault/arms/caesar-to-viewer|caesar-to-viewer]]).
> - **`Run-StaadFrame.ps1`:** STAAD's output read, the viewer files. The reader's own progress bars are replaced by a
>   wait line; a file it cannot hold stops with each reason as an item.
> - **`Run-Sap.ps1`:** SAP2000, the model opened, the analysis, each file written, SAP's warnings. Its log is kept
>   only with `-Export`, beside what that writes.
> - `NO_COLOR` turns the colours off. `PLUTO_CONSOLE=tidy` or `=plain` forces a form.

> [!info]- For a program: the plain form, which did not change
> With the output redirected or piped, a runner prints one `[step   ] text` line per message and a last line
> `RESULT {json}` (`{"error": ...}` with exit code 1; `{"needsYes": true ...}` with exit code 3). CalcFlow runs
> `Build-Frame.ps1` this way and reads those lines.
>
> Thirty-six runs of both runners, kept from before the layout, give the same lines and exit codes after it: workbooks
> written, files written, a workbook with errors, a file changed outside, refusals, a yes that is needed, STAAD run
> with a stand-in for the engine (ending well, with an error, not found), refresh, the launcher, a new workbook.
>
> The three `Run-*` runners: twelve runs kept from before give the same step lines, the same `RESULT` and the same
> exit codes. For a program their steps run with no error handling added around them, so an error is the one it
> always was. `Run-Sap.ps1` ran against a made-up SAP session here, not SAP2000 itself.
>
> The menu's own lines are for a person in both forms: its head and its prompt are worded anew.

> [!info]- For whoever writes a runner
> | Call | What it does |
> |---|---|
> | `Say <step> <text>` | a working line: the plain form's line; laid out, to the log (`warn` also waits for the step written next, `refuse` and `notice` for the closing block) |
> | `Start-Run <what> <dir> <logBase>` | the title; the log opened; from here the run is laid out |
> | `Begin-Step <name>` | the step in hand: a failure writes `<name>  STOPPED` |
> | `Write-Step <name> <outcome> <kind> [subs]` | one line a step; kind `ok`, `same`, `wait`, `stop`, `off` |
> | `Write-StepFrom <name> <verb> <summary> <kind>` | a step from a reader's summary of several lines |
> | `Hold-Sub`, `Hold-Item`, `Note-Problems` | a line for the next step; an item for a stop's list; a workbook's problems (`WbProblems`) |
> | `Add-Tell`, `Add-Next` | a plain line and a thing to do, for the closing block of a run that ends well |
> | `Result <json> <first> [tail]` | the end: `RESULT {json}`, or the block DONE |
> | `Fail <message> [do]` | the error: `RESULT {"error"}`, or the block STOPPED; exit 1 |
> | `Stop-Build`, `Start-Rebuild` | a save that does not build, and a save built again, while the run goes on |
| `Open-RunLog <logBase>` | the log opened later, by a runner that learns where its files go as it runs |
| `Write-MenuHead`, `Write-MenuItems`, `Read-MenuAnswer`, `Invoke-MenuStep`, `Wait-MenuEnter` | the menu's parts (`WorkbookRun.ps1`), for a runner with a menu of its own |
> | `Close-Run <kind> <head> <lines> <items> <do>` | the closing block itself |
>
> The names follow CalcFlow's (`Write-CfStep`, `Write-CfSub`, `Close-Cf`, `Start-CfRun`). A runner's parameters are
> script variables, and PowerShell's names take no account of capitals: the console's state must not be named as a
> parameter is (the working lines' switch is `-Detail`, so its state is `ShowWork`).

> [!info]- With CalcFlow
> - CalcFlow's own run of the frame runner reads the plain form: nothing changes for it.
> - CalcFlow's menu runs the frame runner's `-Std` and `-View` in its window, in the tidy form. They now close with a
>   block of their own, as CalcFlow's verbs do, and CalcFlow's menu still adds its line after them ("ended without an
>   error"). That line can go, as it does for CalcFlow's own verbs.

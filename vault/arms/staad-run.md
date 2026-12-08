---
title: Running STAAD from the frame workbook
status: draft
created: 2026-12-03
---

*↑ [[vault/Pluto Home|Home]] › [[vault/arms/Arms map|Arms map]]*

# Running STAAD from the frame workbook

The frame workbook's menu has a step that writes the model's `.std` and runs STAAD.Pro's analysis on it ("Write it
and run STAAD"), the way another writes the `.s2k` and opens it in SAP. The run is waited for, and the report says how
it ended. Code: `scripts/arms/StaadEngine.cs`, used by `scripts/frame/Build-Frame.ps1 -RunStaad`. The workbook:
[[vault/arms/frame-workbook|frame-workbook]]. The `.std` it writes: [[vault/format/frame-to-staad|frame-to-staad]].

**State (2026-12-03):** built and checked with a stand-in program for the engine. Not yet run on the production
machine's STAAD from this runner. The command itself ran there on 2026-12-02 from the CalcFlow tool.

> [!info]- How to run it
> - **From the workbook:** the Start sheet's `Open the menu` link, or `<base>.cmd` beside the workbook, then choice 2
>   (2026-12-08; before, a launcher of its own, `<base> - run STAAD.cmd`, which still works where it is). An older
>   workbook gets the menu from the Start sheet's Refresh command.
> - **By hand:**
>
>   ```
>   powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts\frame\Build-Frame.ps1 -In "<project dir>\rack.xlsx" -Std -RunStaad
>   ```
>
>   Any input `Build-Frame` reads will do (`.s2k`, `.frame.json`, a `.std`). `-RunStaad` turns `-Std` on.
> - **Switches:**
>   - `-StaadProgram <path or folder>`: the engine, or a folder it is under. The environment variable `PLUTO_STAAD`
>     does the same for the menu, which passes no switch.
>   - `-StaadOptions`: what follows the model's name (default `/s`).
>   - `-StaadSeconds`: how long a run may take before it is stopped (default 1800).
> - Not with `-Watch`: it would run STAAD on every save.

> [!info]- What it does
> 1. Every output asked for is written first. The `.std` follows `-Std`'s rules: exact or refused, and an existing
>    `.std` changed in STAAD since needs `-Force`.
> 2. The engine is found: `SProStaad.exe`, the newest under `<Program Files>\Bentley\Engineering\STAAD.Pro*`, unless
>    a path is given.
> 3. It is started in the model's folder as Bentley documents it:
>
>    ```
>    "<...>\SProStaad.exe" STAAD "<base>.std" /s
>    ```
>
>    No STAAD.Pro window is driven. The engine's own log window shows the run; `/s` closes it at the end.
> 4. The runner waits. A run that has not ended after `-StaadSeconds` is stopped.
> 5. `<base>.anl` is read for how the run ended:
>    - STAAD's closing line (`END OF THE STAAD.Pro RUN`);
>    - its lines that start with stars and `ERROR` or `WARNING`, counted. The first eight of each are shown.
> 6. The report's last lines say how STAAD ended and where the `.anl` is. `RESULT` carries a `staad` entry: `ok`,
>    `errors`, `warnings`, `anl`, `program`, `seconds`.

> [!info]- When a run is the runner's error
> The runner ends with an error (exit code 1) and says which of these it was:
> - the engine was not found, or is not at the path given;
> - STAAD could not be started;
> - the run had not ended in time and was stopped;
> - STAAD ended and wrote no `.anl`, or left the one that was there: older than the model, or as it was before the
>   run. The second matters since an unchanged `.std` is left as it is and keeps its time (2026-12-03): results
>   newer than the model can still be an earlier run's;
> - the `.anl` has an error line, or does not reach its closing line.
>
> In each case the `.std` is written and can be opened in STAAD.Pro itself. Warnings alone are not an error.

> [!info]- One way of running STAAD, for CalcFlow too
> The CalcFlow tool (branch `CalcFlow`, `scripts/calcflow/cs/Models.cs`, class `Staad`) runs STAAD on the plate
> models its calcs write. `StaadEngine` finds, starts and reads the engine the same way, and gives the same words for
> how a run ended. The two are the same code in two places, and a change to one goes to the other: CalcFlow's C#
> (`scripts/calcflow/cs`) is compiled by itself, apart from `scripts/lib` and `scripts/arms`, so its class cannot
> call this one. CalcFlow's Run all (branch `CalcFlow`) writes the frame's `.std` with `Build-Frame.ps1 -Std` and
> runs STAAD on it with its own class, only when the results are older than the model.

> [!info]- Not known, not built
> - **Not known:** what the engine leaves in the `.anl` of a model it stops on. No failing model has been run. A run
>   that stopped early should read as "did not reach its end".
> - **Not built:** STAAD's results in the viewer straight from the menu. The report names the command
>   (`scripts\staad\Run-StaadFrame.ps1 -Anl <the .anl>`, [[vault/arms/staad-frame-to-viewer|staad-frame-to-viewer]]).
>   Chaining it waits for that runner's own first run on the production machine.
> - **Not built:** the engine's path as a workbook setting. It is a machine's path, not the model's, so it is a
>   switch and an environment variable.
> - **Checked here with a stand-in only** (Linux, PowerShell 7): a run that ends well, one with an error line, one
>   that writes nothing, one that does not end, a missing engine. Windows PowerShell 5.1 and STAAD itself are for
>   the production machine.

---
title: CalcFlow reviewed by four test users (2026-12-08): what worked, what did not, faults, suggestions
status: current
created: 2026-12-08
---

*↑ [[vault/Pluto Home|Home]] › [[vault/audits/Audits map|Audits map]]*

# CalcFlow reviewed by four test users

Asked for by the engineer on 2026-12-08, once the fifth part of the cleanup was pushed (`a86b98f`): give the tool to
review agents as test users, tell them what it is for and what it does and not why each thing was decided, and have
them say what worked, what did not, and what would make it easier and quicker to use and to follow.

**What was taken (the engineer, 2026-12-09), in this order:** the faults that touch a result or its record; the
console, with the review's points on it; fewer runs to a first summary and a warning for a calc that takes nothing
from the model; compiling the engine once.

**Then the rest, the same day:** every other suggestion, in six rounds of the builder's ordering, except the stamp
inside each filled-in copy ([[vault/decisions/2026-12-09-calcflow-review-rounds|2026-12-09-calcflow-review-rounds]]).

> [!info]- What has been done about it
> - **The faults, 2026-12-09** ([[vault/decisions/2026-12-09-calcflow-nothing-dropped-unsaid|2026-12-09-calcflow-nothing-dropped-unsaid]]):
>   - a cell given by hand follows its label, or is set aside with a `?`;
>   - every copy of a batch is kept, a beam end's Records cell is a link to a copy that holds its rows, and the summary has a tab of the copies;
>   - a row of `2 Beam ends` that holds a connection and is no beam of the model stays until it is cleared;
>   - a beam end's row that goes is said with what it held; a column with a Source that reads the model is kept;
>   - what is typed beside a table, and a tab that is not the tool's, are listed as not carried, the refresh ends on it, and Run all stops;
>   - a calc that stays invalid is said by every run; a check named "Status" no longer stops the summary;
>   - "(0 note(s) above)" is gone.
> - **The console, 2026-12-09** ("What a run shows" in [[vault/calcflow/calcflow-workbook|calcflow-workbook]]): a title, a line a step and a closing block, the working lines in a log; each problem as where, what and fix, the plan's in the workbook's words; `DONE` coloured by the result, with the count of beam ends; how many calcs ran and how many were up to date; a refresh that could not read a template file says so in its step line; the names of things that are no longer there are gone.
> - **Fewer runs and a quicker start, 2026-12-09** ("Fewer runs to a first summary" in [[vault/calcflow/calcflow-workbook|calcflow-workbook]]): a refresh writes each connection's row; Run all waits once for the rows it wrote and lists with them what Check would stop on; Check warns when a template in use takes no force of the model; the engine is compiled once and kept.
> - **Round 1, results that can be checked, 2026-12-09:** the summary reads as the workbook does (the connection's name, beam, end I or J, node; the tool's columns folded); a `Forces used` tab; the reader's notes on Problems; `Design_Summary.xlsx` beside the workbook, linked from Start; a note in `calcflow` on what may be deleted; the newest 20 backups kept; a calc that is no longer in the workbook leaves the summary and its copy is set apart.
> - **Round 2, wrong or missing inputs, 2026-12-09:** a Source read from the label is written with a `?` and waits to be confirmed (axial, torsion, the beam's section; a shear or a moment gets no reading and waits too); Check says text typed where the template holds a number, which also keeps `0,625` out of a calc; the calcs that are ready run when the plan cannot make another; a connection with no template is said once.
> - **Round 3, the Start tab and the wording, 2026-12-09:** a step that cannot start shows a dash and what it waits for; `Node I` and `Node J` are shown; "connection" in place of "mark" in the cell notes, Check and the console; a beam end named as beam and end I or J in the closing block.
> - **Round 4, setting up the master, 2026-12-09:** a row and a tab for every template workbook, `Template Sheets` shown in a master with the fills found; `Input fill` adds to yellow; Check works on a master; a verdict in words is found, and Start counts the templates that report nothing; a result's row follows its label; a template can be retired; a project can take the master's set-up again, with the connections it lacks.
> - **Round 5, speed, 2026-12-09:** a refresh opens only the template workbooks that changed; the calcs run in the process that checked them; Excel is started once for 200 workbooks; the newest 20 backups are kept. **Left:** Run all still starts a process for each of its other steps, and a refresh still writes the workbook whenever it runs.
> - **Round 6, the code, 2026-12-09:** what nothing called is out; `New-Master.cmd` makes a master; `CalcFlow.ps1` is three files and `ProjectBook.Sheets` a quarter shorter, with one options object. The verbs the tests use are kept. The loop over the templates in `Sheets` is as it was.
> - **Not taken:** a stamp in each filled-in copy.

> [!info]- How it was done
> - Four agents, each with one part of the process: a new engineer's first project; the owner of the template
>   library setting up a master; a project in the middle of its life, with changes and mistakes; speed, what the
>   user is handed, and the code.
> - Each was told not to read `vault/` or the git history, walked its part as a user on made-up templates and a
>   made-up model of seven members, then read the code. None changed the repo.
> - On Linux: LibreOffice calculated, a stand-in handed back canned STAAD results, and cells were typed into the
>   workbooks by a script. **Nothing was seen in Excel**, and the templates whose macro writes a plate model were
>   not run.
> - A fault below says who met it and whether the code was read afterwards to confirm it. "Confirmed in the code"
>   is a reading, not a second run.

> [!info]- What worked
> - **Every stop says what to do,** by tab and column, and ends with "Save, then run Run all again". The lines of
>   Run all say what was skipped and why.
> - **The Start tab's counts were right** once calculated, and at one stop said more than the console did.
> - **Templates are read well.** Inputs found by their fill had the right label, unit and drop-down; both batch
>   tables were wholly right (beam, node, the six forces, units, the columns per beam end, the ratios in use); a
>   template with nothing coloured was guessed four of four.
> - **Caught while typing:** a name twice (red); no template, no row, a blank value per beam end, a force with no
>   unit, no load case in use (orange, each counted on Start); drop-downs refuse an unknown name.
> - **Only what changed is calculated again:** one value changed ran 2 of 6 calcs; a templates folder moved and
>   named again ran none.
> - **A refresh keeps what is typed in the tables,** through five rounds of template changes; a renamed label is
>   followed by its cell and a moved cell by its label; Check's label guard caught every moved result.
> - **It puts itself right:** the results file or the whole `calcflow` folder deleted, a run killed in the middle,
>   a workbook under the tab names from before: the next Run all dealt with each.
> - **The tool's own work scales:** Check on 370 beam ends and 31 cases in 0.6 s, a refresh on 500 beams in 0.3 s.

> [!info]- Faults
> **A value in the wrong place, or dropped without a word**
> - **A cell given by hand in `Input cells` is not followed when the template's rows move.** Named cells given with
>   `also`, a row inserted in the template, a refresh: Check says 0 errors, one input's value is written into the
>   cell now at another's address, and a third input is dropped. Met by the library owner. Confirmed in the code:
>   the addresses typed are taken again at each refresh, with no label kept to compare.
> - **A beam's number typed over, or a model renumbered, drops the row's connection.** The refresh says "beam 77 is
>   no longer in the model: its row is dropped (it had ...)" and then "everything you had filled in is carried
>   over", done, exit 0; the summary is one beam end short. Met by the mid-project user. Confirmed in the code.
> - **On a tab of beam ends, a beam number typed over loses the row's value;** nothing says so. Mid-project user.
> - **A refresh drops what is typed beside the tables** (a cell to the right of a table, on Help) and says 0 notes.
>   Mid-project user. It follows from the workbook being written anew around its tables.
> - **A column with a Source and no values is dropped** when its cell is not found for one refresh. Library owner.
>
> **What comes out cannot be checked**
> - **A batch with more rows than its table holds keeps one filled-in copy.** The beam ends in the other chunks are
>   in no copy, some of them over the limit, and the summary's Records cell names the kept copy for them all. Met
>   by two reviewers independently. Confirmed in the code (`Run.cs` keeps the copy with the governing case;
>   `Summary.cs` gives every beam end the calc's records). The ratios are read from every chunk.
> - **The Records path in the summary does not lead to the copy:** it is written from `calcflow\`, the summary is in
>   `calcflow\reports\`, and it is text, not a link. Speed reviewer.
>
> **A wrong verdict**
> - **An invalid calc stops Run all once; the next Run all, with nothing changed, says every step is up to date and
>   done.** Mid-project user. Confirmed in the code: what failed is counted only among the calcs run this time.
> - **A refresh prints an error for a file it cannot read and ends "without an error".** Library owner.
> - **"done" in green with 9 of 13 beam ends over the limit.** Speed reviewer.
>
> **A run stopped by a name**
> - **A check named "Status" stops the summary** (its table then has two columns Excel takes for one). Library
>   owner. Confirmed in the code.
>
> **Said wrongly**
> - "(0 note(s) above)" under four notes; "connection X is not on the 1 Connections tab" for one that is there with
>   no template; a template with inputs of another colour gets no tab and no row while the console says its inputs
>   are guessed, and the hidden Template Sheets tab points at rows that do not exist.
> - Names of things that are no longer there: `Start tab, "Refresh"`, "Run calcs", "Post-process .ANL", `-All`.
>
> **To look at in Excel before believing**
> - `0,625` typed as text was calculated as 625. In Excel the cell would show 625 as soon as it is typed, so this
>   may be the sandbox's.

> [!info]- Suggestions, by what they would save
> **Fewer runs before the first summary** (it took four or five; two can go)
> - A refresh writes each new connection's row on its template's tab, in place of the user typing the name again.
> - A stop lists everything Check would, not only the first thing: the missing rows were found a run later.
> - The calcs that are ready run when another is blocked (one removed template file stopped three ready ones).
>
> **A calc that takes nothing from the model should say so**
> - A lone input named "Axial force" in kip is left as typed: only a label that is literally Fx to Mz is offered a
>   Source. In a project the Source row is folded away, and the calc ran on the template's own value with every
>   step "ok". Two reviewers met it. Suggested: offer a Source from words such as axial, shear, moment and section,
>   marked as a guess; and Check warns when a template in use takes no force of the model.
>
> **Results an engineer can check and sign**
> - Every beam end's filled-in copy kept and linked; a stamp inside each copy (beam end, load case, forces, the
>   sign rule, the date). The J end's forces are turned for the template and only a hidden tab's help says so.
> - The summary in the workbook's words: Connection for the engineer's own name (it is under "Type" today), Beam,
>   end I/J (it says A/B); the forces used and the reader's warnings in it; the internal columns moved aside.
> - One place for the result: a fixed summary beside the workbook, opened after a run, linked from Start; a note
>   in `calcflow\` on what may be deleted.
> - Each run ends with what it did (calculated, left alone, dropped), kept in a log.
>
> **Messages in the user's words**
> - Problems from the layer under Check come out in its words ("LIBRARY: tblInputs row 9 ...", "put its SHA-256 in
>   tblTemplates", "TEMPLATE_MISSING" with no mention of the Start setting). Say them by tab and column.
> - Text in a number cell is found only at the run, as "#VALUE!" with no input named: Check compares what is typed
>   with the kind of the template's own value.
> - One vocabulary: connection (the notes and console say mark), beam and end I/J (the run and summary say member
>   and end A/B), "case" for a load case only.
>
> **Setting up the master**
> - Every template workbook gets a row and a tab, also with no input found; Template Sheets shown in a master.
> - `Input fill` adds to yellow instead of replacing it, and the colours found are listed in the master.
> - A Check for the master (it answers "run Post-process .ANL first" today).
> - Results: a text verdict other than OK or NG is not found, though a run accepts it; four of eight templates had
>   no result in use and nothing said so on Start.
> - Saved result rows matched again to a changed template by label; how to retire a template; taking the set-up
>   from the master again in a project that exists (large).
>
> **Speed**
> - Compile the C# once and keep it, keyed by the sources: about 2 s a start here, more with the Pluto lib, and a
>   Run all is three to eight starts. A Run all with nothing changed took 7 s for half a second of work.
> - One process for a Run all; the frame runner asked once; one Excel for a run (a new one every 50 workbooks
>   today).
> - A refresh reads only the templates that changed (26 s for 30 large ones, all read every time).
> - Fewer rewrites of the workbook and a limit on the backups kept (3 to 6 a day, none ever removed).
>
> **The Start tab**
> - Steps that cannot start yet show a dash, not "ok"; the step for the template tabs says Run all brings them up;
>   a last row links the summary.
> - `2 Beam ends` folds Node I and Node J away, so an end is chosen without seeing which joint it is.
>
> **The code**
> - `CalcFlow.ps1` is one switch whose arms exit, so Run all starts itself again for each step and passes its
>   switches on by three hand-kept lists; `ProjectBook.Sheets` is 762 lines with nine positional parameters; a
>   refresh is decided by comparing the sentences of notes.
> - Not reached by any launcher or menu: the old launcher texts, a conversion helper, the verbs `harvest`,
>   `library-*`, `register-new`, `plan`. `master`, the first step of all, has no launcher.

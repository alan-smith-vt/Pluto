---
title: The filled-in calcs are printed to PDF from the menu, one PDF for each result tab
status: current
created: 2026-12-09
---

*↑ [[vault/Pluto Home|Home]] › [[vault/decisions/Decisions map|Decisions map]]*

## Decision

Asked by the engineer on 2026-12-09: a way to print to PDF every tab of the filled-in calcs that holds a result
reported in the CalcFlow workbook, into `FilledInCalcs\PDF\`. Four things were put to them in a dialog, and they chose:

- **One PDF for each relevant tab.** Not one for each filled-in workbook with its tabs as pages. In their words: a
  template workbook with separate calcs on three tabs, of which the project uses two, gives two PDFs, each of its
  own tab; named by the workbook and the connection; only the calcs the project uses whose templates list outputs.
- **A menu item.** Not a setting that prints at the end of Run all, and not always with Run all.
- **As the template prints.** The tab's own print area, orientation, scaling and page breaks; not forced to one
  page wide.
- **A PDF is removed at once** when its calc is written again. Not kept until the next print.

## What is printed

- **Which calcs:** every calc step of the plan that has run on the model in use and came out (not invalid, not
  failed), whose template has a reported result (`Use` = Y on `Setup Results`).
- **Which tabs:** the tabs of its filled-in copy that hold such a result. A reported result is a ratio, a status or
  a value. A flag that only says the calc worked (`Kind` = health) is not one: a solver tab that holds nothing else
  is not printed. *My choice, not asked: say if those tabs are wanted too.*
- **A template is one calc tab of a workbook,** so a workbook with several calc tabs gives each calc its own tab
  and nothing else of the workbook.
- **The name:** the filled-in copy's own, which says the template and the connection
  (`T012 Short name_M-1.pdf`). Where one copy has reported results on more than one tab, each PDF adds its tab
  (`T012 Short name_M-1 - Tab name.pdf`).
- **When:** a PDF is printed when it is missing or older than its copy (`pdf -All` prints every one).

## How it works

> [!info]- The step (`CalcFlow.ps1 pdf`, the menu's 8; `PdfPrint.ps1`, `cs/Pdfs.cs`)
> - It reads the plan of the last run and the record of the runs, lists the tabs (`Pdfs.Build`) and prints the ones
>   that are due. It calculates nothing.
> - **Excel prints** (`stages/Print-Pdfs.ps1`, a child process with a deadline, as for the calcs): one Excel for the
>   batch, each copy opened read-only once and closed without saving, each tab exported by
>   `Worksheet.ExportAsFixedFormat` with its print areas kept. A hidden tab is shown for the print, in memory only.
>   The PDF is written beside its place and moved there when it is whole.
> - **Where there is no Excel, LibreOffice prints.** It prints every tab of a workbook, hidden ones too, and has no
>   way to name one from its command line. So it is handed a copy of the workbook in which every other tab's print
>   area is one empty cell (`XlsxPatch.OnlySheet`): a tab with nothing to print gives no page.
> - **What it says:** how many tabs of how many calcs, how many printed and how many were up to date; and what has
>   no PDF and why (not run on this model, did not come out, no filled-in copy). A PDF that could not be printed
>   is listed in the closing block with the reason.
> - **A PDF named after a copy that is no tab's of it now** (a result no longer reported) is cleared away by the
>   step. A file in the folder that is not named after a copy is left alone.

> [!info]- A PDF follows its filled-in copy (`cs/Run.cs`)
> - **The calc is written again:** its PDFs are deleted with its earlier copies (`ClearFilled`). One that cannot be
>   deleted, open in a viewer, is left: it is older than the new copy, so the next print writes over it.
> - **The calc is taken out of the workbook:** its PDFs go with the copy to `No longer used`.
> - **The model gets a new name:** the PDFs go with the copies to `FilledInCalcs\Earlier\<name>\PDF\`. A calc carried
>   to the new model has its PDFs copied back, and copy and PDF keep the times they had, so none is due.

## Verification

- Tests on made-up templates (`Pdf.Tests`, `Console.Tests`): which tabs and names; two tabs of one copy; a PDF
  printed by LibreOffice holds its tab's heading and no other tab's; due, up to date, a stray; removed on a rerun;
  moved on a retire; set aside and carried on a new model name; the verb's screen, the menu's line, and the step
  before any calc has run.
- The stage that prints with Excel was run here against a stand-in for Excel (its own flow: each tab to its PDF, a
  hidden tab shown, a missing tab and a copy that does not open listed, nothing saved).
- The full suite on a copy of the tree: 350 tests, 0 failed; then that stand-in test added, and `Pdf.Tests` (12) and
  `Console.Tests` (17) run again, 0 failed. Both strict C# 5 compiles.
- **Not run: Excel.** The stage has not printed with Excel anywhere: no Excel here. Its script parses, its flow ran
  on the stand-in, and the calls are the ones Excel documents, but a first print on the production machine is the
  test. Things that
  could differ there: a tab with no print area and a wide table (it prints over as many pages as Excel makes of
  it), a workbook whose structure is protected with a hidden result tab (the tab cannot be shown, and the PDF is
  listed as not printed), and a machine with no printer set up at all (Excel lays pages out against a printer).
- Nothing of the engineer's templates is in the tests: the fixtures are made up.

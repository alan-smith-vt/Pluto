# ModelWrite.ps1 -- one STAAD model written from a calc's filled-in copy, as a step that either leaves the model
# written or leaves things as they were. Functions only; nothing runs on load.
#
#   Invoke-CfModelWrite   the step around any writer: a model that is there is set aside first, the writer runs, and
#                         then either the model is there (the old one is deleted) or it is not (what was written is
#                         removed and the old one is put back). A log is written either way. Used by the Write-Models
#                         stage, and by CalcFlow.ps1 with a program in place of Excel (the tests).
#   Invoke-CfMacroWrite   the writer of the stage: an Excel of its own, visible, with macros on for this run only; the
#                         filled-in copy opened read-only; the template's macro run; the windows it opens answered by
#                         CalcFlow.MacroWatcher (cs\Win32.cs); the copy closed without saving. Windows and Excel only.
#   Select-CfModelMacro   which macro: the one named on the Setup Templates tab (Model macro), else the one macro that the
#                         workbook's buttons call.
# The template is never changed: its macro runs as it is, on the copy.

function Get-CfInnerMessage($ErrorRecord) {
    $e = $ErrorRecord.Exception
    while ($e.InnerException) { $e = $e.InnerException }
    return $e.Message
}

function Invoke-CfModelWrite {
    param(
        [Parameter(Mandatory)][string]$Std,           # the model's full path
        [Parameter(Mandatory)][string]$LogPath,       # where what happened is written
        [Parameter(Mandatory)][scriptblock]$Write,    # writes the model; given the list of log lines to add to; may throw
        [string]$What = ''
    )
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add(("{0}  writing {1}{2}" -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'), $Std, $What))
    $ok = $false; $message = ''; $aside = ''; $began = $null; $dir = ''
    try {
        $dir = Split-Path -Parent $Std
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
        # (a macro asked to save over a file that is there would ask whether to replace it)
        if (Test-Path -LiteralPath $Std) {
            $aside = $Std + '.before'
            if (Test-Path -LiteralPath $aside) { Remove-Item -LiteralPath $aside -Force }
            Move-Item -LiteralPath $Std -Destination $aside
            $lines.Add('the model that was there is set aside')
        }
        $began = (Get-Date).AddSeconds(-2)
        & $Write $lines
        if (-not (Test-Path -LiteralPath $Std -PathType Leaf)) { $message = "no model was written at $Std" }
        elseif ((Get-Item -LiteralPath $Std).Length -eq 0) { $message = 'the model was written empty' }
        else { $ok = $true }
    }
    catch { $message = Get-CfInnerMessage $_ }
    try {
        if ($ok) {
            if ($aside -and (Test-Path -LiteralPath $aside)) { Remove-Item -LiteralPath $aside -Force }
            $lines.Add('written')
        }
        else {
            if (Test-Path -LiteralPath $Std) { Remove-Item -LiteralPath $Std -Force }
            if ($aside -and (Test-Path -LiteralPath $aside)) {
                Move-Item -LiteralPath $aside -Destination $Std
                $lines.Add('the model that was there is put back')
            }
            # (a model saved under another name, or with an ending added to it, is said: it is left where it is)
            if ($began -and $dir -and (Test-Path -LiteralPath $dir)) {
                $other = @(Get-ChildItem -LiteralPath $dir -File | Where-Object { $_.LastWriteTime -ge $began -and $_.FullName -ne $Std -and $_.FullName -ne $aside } | ForEach-Object { $_.Name })
                if ($other.Count -gt 0) { $lines.Add("written in the model's folder during this: $($other -join ', ')") }
            }
            $lines.Add("not written: $message")
        }
    }
    catch { $lines.Add("while putting things back: $(Get-CfInnerMessage $_)") }
    try {
        $logDir = Split-Path -Parent $LogPath
        if (-not (Test-Path -LiteralPath $logDir)) { New-Item -ItemType Directory -Force -Path $logDir | Out-Null }
        [IO.File]::WriteAllLines($LogPath, [string[]]$lines.ToArray())
    }
    catch { }
    return [pscustomobject]@{ Ok = $ok; Message = $message; Log = $LogPath }
}

# the macro a button's OnAction names, without the workbook it may be given with ('Book.xlsm'!Module1.WriteModel)
function Get-CfMacroName([string]$OnAction) {
    $a = "$OnAction".Trim()
    $bang = $a.LastIndexOf('!')
    if ($bang -ge 0) { $a = $a.Substring($bang + 1) }
    return $a.Trim()
}

function Select-CfModelMacro {
    param([Parameter(Mandatory)]$Workbook, [string]$Macro)
    $found = New-Object System.Collections.Generic.List[object]
    foreach ($ws in $Workbook.Worksheets) {
        $sheet = [string]$ws.Name
        # a drawn button or a shape with a macro assigned
        try {
            foreach ($sh in $ws.Shapes) {
                $a = ''
                try { $a = [string]$sh.OnAction } catch { }
                if ($a) { $found.Add([pscustomobject]@{ Name = (Get-CfMacroName $a); Sheet = $sheet; What = ("the button '{0}' on sheet '{1}'" -f [string]$sh.Name, $sheet) }) }
            }
        }
        catch { }
        # a command button of the control toolbox: its code is the sheet's own <name>_Click
        try {
            foreach ($o in $ws.OLEObjects()) {
                $id = ''
                try { $id = [string]$o.progID } catch { }
                if ($id -like 'Forms.CommandButton*') { $found.Add([pscustomobject]@{ Name = ("{0}.{1}_Click" -f [string]$ws.CodeName, [string]$o.Name); Sheet = $sheet; What = ("the command button '{0}' on sheet '{1}'" -f [string]$o.Name, $sheet) }) }
            }
        }
        catch { }
    }
    if ($Macro -and $Macro.Trim()) {
        $want = Get-CfMacroName $Macro
        $hit = @($found | Where-Object { $_.Name -eq $want -or $_.Name -like "*.$want" })
        $sheet = ''
        if ($hit.Count -gt 0) { $sheet = $hit[0].Sheet }
        return [pscustomobject]@{ Name = $want; Sheet = $sheet; Why = "'Model macro' on the Setup Templates tab" }
    }
    $names = @($found | ForEach-Object { $_.Name } | Sort-Object -Unique)
    if ($names.Count -eq 1) {
        $one = @($found | Where-Object { $_.Name -eq $names[0] })[0]
        return [pscustomobject]@{ Name = $one.Name; Sheet = $one.Sheet; Why = $one.What }
    }
    if ($names.Count -eq 0) { throw ("no button with a macro was found in {0}: give the macro's name as 'Model macro' on the Setup Templates tab" -f [string]$Workbook.Name) }
    throw ("{0} macros are on buttons of {1}: {2}. Give the one that writes the model as 'Model macro' on the Setup Templates tab." -f $names.Count, [string]$Workbook.Name, ($names -join ', '))
}

function Invoke-CfMacroWrite {
    param(
        [Parameter(Mandatory)][string]$Copy,     # the filled-in copy (its macros are the template's)
        [Parameter(Mandatory)][string]$Std,      # where the model goes: typed into the macro's Save As window
        [string]$Macro,                          # 'Model macro' of the template ('' = the one macro on its buttons)
        [Parameter(Mandatory)]$Lines,            # log lines to add to
        [string]$Heartbeat, [string]$Step = 'writing a model', [int]$Seconds = 300
    )
    $xl = $null; $wb = $null; $watch = $null
    try {
        $xl = New-CfExcel -Visible
        # for this run only: the workbook's macros are let run, and its events (the calc stage keeps both off)
        try { $xl.App.AutomationSecurity = 1 } catch { $Lines.Add("  macros could not be switched on for this Excel: $(Get-CfInnerMessage $_)") }
        try { $xl.App.EnableEvents = $true } catch { }
        # (the watcher stops a macro that does not end; the parent's own deadline is the backstop behind it)
        Set-CfHeartbeat -Path $Heartbeat -Step $Step -Seconds ($Seconds + 60) -KillPid $xl.Pid
        $Lines.Add(("  Excel {0}, process {1}" -f [string]$xl.App.Version, $xl.Pid))
        $watch = New-Object CalcFlow.MacroWatcher -ArgumentList @([int]$xl.Pid, $Std)
        $watch.MaxSeconds = $Seconds
        $watch.Start()
        $wb = Open-CfWorkbook -Excel $xl -Path $Copy -ReadOnly
        $pick = Select-CfModelMacro -Workbook $wb -Macro $Macro
        $Lines.Add(("  macro: {0} ({1})" -f $pick.Name, $pick.Why))
        if ($pick.Sheet) {
            try { $wb.Worksheets.Item($pick.Sheet).Activate() }
            catch { $Lines.Add(("  sheet '{0}' could not be shown: {1}" -f $pick.Sheet, (Get-CfInnerMessage $_))) }
        }
        $ref = "'" + ([string]$wb.Name).Replace("'", "''") + "'!" + $pick.Name
        # (from here on a window with a box to type in is the macro's Save As window)
        $watch.Armed = $true
        [void]$xl.App.Run($ref)
        $Lines.Add('  the macro ended')
    }
    catch {
        # (a window that was not answered stopped that Excel: the reason is the window, not the call that failed)
        if ($watch -and $watch.Aborted) { throw $watch.Why }
        throw (Get-CfInnerMessage $_)
    }
    finally {
        if ($watch) {
            $watch.Stop()
            foreach ($l in $watch.Log) { $Lines.Add("  $l") }
        }
        if ($wb) { try { $wb.Close($false) } catch { } }
        Close-CfExcel $xl
    }
    if ($watch.Aborted) { throw $watch.Why }
}

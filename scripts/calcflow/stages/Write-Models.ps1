<#
  Child stage (Windows PowerShell 5.1, STA): the STAAD models of a batch of calcs written by their templates' own
  macros. For each model: an Excel of its own (visible, macros on for it only), the calc's filled-in copy opened
  read-only, the macro run, its Save As window and its one-button messages answered (CalcFlow.MacroWatcher), the copy
  closed without saving. A model either ends up written or is left as it was (..\ModelWrite.ps1); one that fails is
  listed in the result with why, and the rest go on. Every model has its log.
  Plan (JSON): Models (Copy, Std, Macro, Log), SecondsPerModel. Result: Ok, Done (names), Failed (Name, Message, Log).
#>
param([Parameter(Mandatory)][string]$Plan)
$ErrorActionPreference = 'Stop'
$cf = Split-Path -Parent $PSScriptRoot
. (Join-Path $cf 'Import-CalcFlow.ps1')
. (Join-Path $cf 'Stage.ps1')
. (Join-Path $cf 'ExcelCom.ps1')
. (Join-Path $cf 'ModelWrite.ps1')
Import-CalcFlowEngine
$p = Read-CfJson -Path $Plan
$result = @{ Ok = $false; Done = @(); Failed = @(); Message = '' }
$done = New-Object System.Collections.Generic.List[string]
$failed = New-Object System.Collections.Generic.List[object]
$per = 300
if ($p.SecondsPerModel) { $per = [int]$p.SecondsPerModel }
try {
    $all = @($p.Models)
    $n = 0
    foreach ($m in $all) {
        $n++
        $name = [IO.Path]::GetFileName([string]$m.Std)
        $step = "writing {0} ({1} of {2})" -f $name, $n, $all.Count
        Set-CfHeartbeat -Path $p.Heartbeat -Step $step -Seconds 120
        $copy = [string]$m.Copy; $std = [string]$m.Std; $macro = [string]$m.Macro
        $r = Invoke-CfModelWrite -Std $std -LogPath ([string]$m.Log) -What (" from {0}, by its macro" -f [IO.Path]::GetFileName($copy)) -Write {
            param($lines)
            Invoke-CfMacroWrite -Copy $copy -Std $std -Macro $macro -Lines $lines -Heartbeat $p.Heartbeat -Step $step -Seconds $per
        }
        if ($r.Ok) { $done.Add($name) }
        else { $failed.Add(@{ Name = $name; Message = $r.Message; Log = $r.Log }) }
        # (the result is kept as it grows: a stage stopped part-way still says what it did)
        $result.Done = $done.ToArray(); $result.Failed = $failed.ToArray()
        Write-CfJson -Path $p.ResultFile -Object $result
    }
    $result.Ok = $true
}
catch {
    $result.Message = $_.Exception.Message
}
finally {
    $result.Done = $done.ToArray()
    $result.Failed = $failed.ToArray()
    Write-CfJson -Path $p.ResultFile -Object $result
}
if (-not $result.Ok) { exit 1 }
exit 0

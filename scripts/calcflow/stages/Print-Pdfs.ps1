<#
  Child stage (Windows PowerShell 5.1, STA): Excel prints tabs of filled-in calcs to PDF, one PDF a tab. One Excel
  for the batch (no links, no macros, alerts off). Each filled-in copy is opened read-only once and closed without
  saving; each of its tabs is exported as the template prints it (the tab's own print area, orientation, scaling and
  page breaks). A tab that is hidden is shown for the print, in memory only. The PDF is written under a name of its
  own beside its place and moved there when it is whole, so a print that fails leaves the PDF that was there.
  A tab that cannot be printed is listed in the result with why, and the rest go on. A heartbeat before every tab
  lets the parent stop exactly this Excel if it stops answering.
  Plan (JSON): Items (Copy, Sheet, Pdf), SecondsPerTab. Result: Ok, Version, Done (PDF names), Failed (Pdf, Message).
#>
param([Parameter(Mandatory)][string]$Plan)
$ErrorActionPreference = 'Stop'
$cf = Split-Path -Parent $PSScriptRoot
. (Join-Path $cf 'Import-CalcFlow.ps1')
. (Join-Path $cf 'Stage.ps1')
. (Join-Path $cf 'ExcelCom.ps1')
Import-CalcFlowEngine
$p = Read-CfJson -Path $Plan
$result = @{ Ok = $false; Version = ''; Done = @(); Failed = @(); Message = '' }
$done = New-Object System.Collections.Generic.List[string]
$failed = New-Object System.Collections.Generic.List[object]
$xl = $null
$per = 180
if ($p.SecondsPerTab) { $per = [int]$p.SecondsPerTab }
try {
    Set-CfHeartbeat -Path $p.Heartbeat -Step 'starting Excel' -Seconds 120
    $xl = New-CfExcel
    $result.Version = [string]$xl.App.Version
    $items = @($p.Items)
    # the tabs of one copy together, in the order given: the copy is opened once
    $copies = New-Object System.Collections.Generic.List[string]
    foreach ($it in $items) { if (-not $copies.Contains([string]$it.Copy)) { $copies.Add([string]$it.Copy) } }
    $n = 0
    foreach ($copy in $copies) {
        $mine = @($items | Where-Object { [string]$_.Copy -eq $copy })
        $wb = $null
        try {
            Set-CfHeartbeat -Path $p.Heartbeat -Step ("opening {0}" -f [IO.Path]::GetFileName($copy)) -Seconds $per -KillPid $xl.Pid
            $wb = Open-CfWorkbook -Excel $xl -Path $copy -ReadOnly
            foreach ($it in $mine) {
                $n++
                $pdf = [string]$it.Pdf; $want = [string]$it.Sheet
                $name = [IO.Path]::GetFileName($pdf)
                $part = Join-Path (Split-Path -Parent $pdf) ('~printing ' + $name)
                try {
                    Set-CfHeartbeat -Path $p.Heartbeat -Step ("printing {0} ({1} of {2})" -f $name, $n, $items.Count) -Seconds $per -KillPid $xl.Pid
                    $ws = $null
                    foreach ($s in $wb.Worksheets) { if ([string]$s.Name -eq $want) { $ws = $s } }
                    # (a tab named with a space at its end is still that tab)
                    if (-not $ws) { foreach ($s in $wb.Worksheets) { if (([string]$s.Name).Trim() -eq $want.Trim()) { $ws = $s } } }
                    if (-not $ws) { throw ("{0} has no tab '{1}'" -f [IO.Path]::GetFileName($copy), $want) }
                    # -1 = xlSheetVisible: a hidden tab cannot be printed; the copy is closed without saving
                    if ([int]$ws.Visible -ne -1) { $ws.Visible = -1 }
                    if (-not (Test-Path -LiteralPath (Split-Path -Parent $pdf))) { New-Item -ItemType Directory -Path (Split-Path -Parent $pdf) | Out-Null }
                    if (Test-Path -LiteralPath $part) { Remove-Item -LiteralPath $part -Force }
                    # ExportAsFixedFormat(Type, Filename, Quality, IncludeDocProperties, IgnorePrintAreas): 0 = xlTypePDF,
                    # 0 = xlQualityStandard; the print areas are kept (IgnorePrintAreas = false)
                    Invoke-CfCom { $ws.ExportAsFixedFormat(0, $part, 0, $true, $false) } | Out-Null
                    if (-not (Test-Path -LiteralPath $part)) { throw 'Excel wrote no PDF (a tab with nothing on it prints no page)' }
                    if (Test-Path -LiteralPath $pdf) { Remove-Item -LiteralPath $pdf -Force }
                    Move-Item -LiteralPath $part -Destination $pdf
                    $done.Add($name)
                }
                catch {
                    $failed.Add(@{ Pdf = $name; Message = $_.Exception.Message })
                    if (Test-Path -LiteralPath $part) { Remove-Item -LiteralPath $part -Force -ErrorAction SilentlyContinue }
                }
                # (the result is kept as it grows: a stage stopped part-way still says what it did)
                $result.Done = $done.ToArray(); $result.Failed = $failed.ToArray()
                Write-CfJson -Path $p.ResultFile -Object $result
            }
        }
        catch {
            # the copy did not open: none of its tabs is printed
            $why = $_.Exception.Message
            foreach ($it in $mine) {
                $name = [IO.Path]::GetFileName([string]$it.Pdf)
                $said = $done.Contains($name)
                foreach ($f in $failed) { if ($f.Pdf -eq $name) { $said = $true } }
                if (-not $said) { $n++; $failed.Add(@{ Pdf = $name; Message = $why }) }
            }
        }
        finally {
            if ($wb) { try { $wb.Close($false) } catch { } }
        }
    }
    $result.Ok = $true
}
catch {
    $result.Message = $_.Exception.Message
}
finally {
    Close-CfExcel $xl
    $result.Done = $done.ToArray()
    $result.Failed = $failed.ToArray()
    Write-CfJson -Path $p.ResultFile -Object $result
}
if (-not $result.Ok) { exit 1 }
exit 0

# EndConnections.Tests.ps1 -- more than one connection at a beam end (the engineer, 2026-12-09: a weld check and an
# anchorage check at one member end). On 2 Beam ends an end has three cells: Connection I / J as before, and a second
# and a third behind a +. Each is a calc of its own with an id of its own (the first has the beam end's id as when an
# end had one; the others add their place: J1-M1A.2), its own filled-in copy and its own row in the summary, whose
# totals count connections. A template's tab of beam ends, for values typed per beam end, has a row for each
# connection of the template at an end: that part is in TemplateMap.Tests. Every name and number is made up.

$dir = New-TestDir 'endconnections'
$anl = Join-Path $script:Fixtures 'frame-demo.anl'
$lib = Join-Path $dir 'library'
New-Item -ItemType Directory -Force -Path $lib | Out-Null
$y = New-Object CalcFlow.XStyle; $y.Fill = 'FFFFFF99'
# two one-sheet templates: a tie (ratio 0.4 as it stands) and an anchor (0.2)
foreach ($t in @(@('Tie Check.xlsx', 30, 12, '0.4'), @('Anchor Check.xlsx', 50, 10, '0.2'))) {
    $s = New-Object CalcFlow.XOutSheet 'Check'
    $s.Set(1, 0, 'Capacity (kip)'); $s.Set(1, 1, (New-Object CalcFlow.XCell $t[1], $y))
    $s.Set(2, 0, 'Demand (kip)'); $s.Set(2, 1, (New-Object CalcFlow.XCell $t[2], $y))
    $s.Set(3, 0, 'Governing ratio'); $s.Set(3, 1, (New-Object CalcFlow.XFormula 'B3/B2', $t[3]))
    [CalcFlow.XlsxWriter]::Write((Join-Path $lib $t[0]), [CalcFlow.XOutSheet[]]@($s), $null)
}
$proj = Join-Path $dir 'proj'
$wb = Join-Path $proj 'CalcFlow.xlsx'
function Set-Cells([string]$File, [object[]]$Cells) { $t = $File + '.tmp'; Save-Cells $File $t $Cells; Move-Item -LiteralPath $t -Destination $File -Force }
function Invoke-CfShown {
    $was = $env:CALCFLOW_DETAIL
    [Environment]::SetEnvironmentVariable('CALCFLOW_DETAIL', $null)
    try { return @(Invoke-CfCli @args) } finally { $env:CALCFLOW_DETAIL = $was }
}
function Get-Closing($Lines) { $k = [Array]::IndexOf([string[]]$Lines, ('-' * 62)); if ($k -lt 0) { return @() }; return @($Lines[$k..($Lines.Count - 1)]) }
function Get-Steps($Lines) { return @($Lines | Where-Object { $_ -match '^ {1,2}\d+  \S' }) }
function Get-State { return @([CalcFlow.Csv]::ReadTable((Join-Path $proj 'calcflow/data/calc-state.csv'))) }
function Get-Copies { return @(Get-ChildItem -LiteralPath (Join-Path $proj 'FilledInCalcs') -Filter '*.xlsx' -ErrorAction SilentlyContinue | ForEach-Object { $_.Name } | Sort-Object) }
$new = Invoke-CfCli new -Out $proj -Anl $anl -Templates $lib
Copy-Item -LiteralPath $anl -Destination (Join-Path $proj 'frame-demo.anl')
$st = [CalcFlow.Xlsx]::Read($wb).Sheet('Start')
$row = @(0..60 | Where-Object { $st.Text($_, 0) -eq 'Anl file' })[0] + 1
Set-Cells $wb @(, @('Start', "B$row", 'frame-demo.anl'))
$names = @([CalcFlow.Xlsx]::Read($wb).TableRows('tblConfigTemplates') | ForEach-Object { $_['Template'] })
$anchor = @($names | Where-Object { $_ -like '*Anchor*' })[0]
$tie = @($names | Where-Object { $_ -like '*Tie*' })[0]

Test '2 Beam ends has a second and a third connection for each end, behind a + that is closed while none is used' {
    Assert-Equal $LASTEXITCODE 0 ($new -join "`n")
    Assert-True ([bool]$anchor -and [bool]$tie) ($names -join ', ')
    $b = [CalcFlow.Xlsx]::Read($wb)
    Assert-Equal (@(7..13 | ForEach-Object { $b.Sheet('2 Beam ends').Text(1, $_) }) -join ' | ') 'Connection I | Connection J | Connection I (2) | Connection J (2) | Connection I (3) | Connection J (3) | Comment'
    Assert-Equal ([CalcFlow.ProjectBook]::ConnCol('I', 1) + ' / ' + [CalcFlow.ProjectBook]::ConnCol('J', 3)) 'Connection I / Connection J (3)'
    # (the workbook keeps Excel's rules with the six cells and their drop-down)
    Assert-Equal ([CalcFlow.XlsxCheck]::Tables($wb) + [CalcFlow.XlsxCheck]::Validations($wb)).Count 0
    Assert-Equal ([CalcFlow.RegisterSchema]::ConnectionId(1, 4, 'A', 1) + ' ' + [CalcFlow.RegisterSchema]::ConnectionId(1, 4, 'A', 2) + ' ' + [CalcFlow.RegisterSchema]::ConnectionId(1, 4, 'A', 3)) 'J1-M4A J1-M4A.2 J1-M4A.3'
    Assert-Equal ([CalcFlow.RegisterSchema]::IdWords('J1-M4A') + ' / ' + [CalcFlow.RegisterSchema]::IdWords('J1-M4A.2') + ' / ' + [CalcFlow.RegisterSchema]::IdWords('CLIP-1')) 'beam 4, end I / beam 4, end I, connection 2 / CLIP-1'
}

Test 'three connections at one beam end, two of them of one template: each is a calc of its own, with its own filled-in copy and its own row in the summary; the totals count connections' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    # beam 1, end I: a tie, an anchor and a second tie; beam 2, end J: the anchor again
    Set-Cells $wb @(
        @('1 Connections', 'A3', 'TC-1'), @('1 Connections', 'B3', $tie), @('1 Connections', 'A4', 'AN-1'), @('1 Connections', 'B4', $anchor), @('1 Connections', 'A5', 'TC-2'), @('1 Connections', 'B5', $tie),
        @('2 Beam ends', 'H3', 'TC-1'), @('2 Beam ends', 'J3', 'AN-1'), @('2 Beam ends', 'L3', 'TC-2'), @('2 Beam ends', 'I4', 'AN-1'))
    # (the first Run all writes each connection its row on its template's tab, and waits once for them)
    $o = Invoke-CfShown all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    # the capacity of the second tie, so that the two ties differ: 48 (12 / 48 = 0.25)
    $b = [CalcFlow.Xlsx]::Read($wb)
    $t = $b.Sheet($tie)
    $r2 = @(0..20 | Where-Object { $t.Text($_, 0) -eq 'TC-2' })[0]
    Assert-True ($r2 -gt 0) 'the second tie has its row'
    Set-Cells $wb @(, @($tie, ((Get-Col $b $tie 'Capacity (kip)' 5) + ($r2 + 1)), 48))
    # the columns behind the + are open now that they hold something
    Assert-Equal "$($b.Sheet('2 Beam ends').Text(2, 9))|$($b.Sheet('2 Beam ends').Text(2, 11))" 'AN-1|TC-2'
    $o = Invoke-CfShown all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    $steps = Get-Steps $o
    Assert-Equal @($steps | Where-Object { $_ -like '*Check *' })[0].Trim() '4  Check             ok   3 connection(s), 2 beam end(s), 4 calc(s) ready'
    Assert-Match @($steps | Where-Object { $_ -like '*Calcs *' })[0] '^  5  Calcs             4 run   \d+\.\d s$'
    foreach ($line in '       ok       TC-1         beam 1, end I      ratio 0.40', '       ok       TC-2         beam 1, end I      ratio 0.25', '       ok       AN-1         beam 1, end I      ratio 0.20', '       ok       AN-1         beam 2, end J      ratio 0.20') {
        Assert-Equal @($o | Where-Object { $_ -eq $line }).Count 1 "$line`n$($o -join "`n")"
    }
    Assert-Equal (Get-Closing $o)[1] ' DONE   4 connection(s) ok'
    # a calc for each, the first with the beam end's id as when an end had one, the others with their place
    $state = Get-State
    Assert-Equal (@($state | ForEach-Object { "$($_['Calc'])=$($_['Template'])" } | Sort-Object) -join ' | ') (@("J1-M1A=$tie", "J1-M1A.2=$anchor", "J1-M1A.3=$tie", "J3-M2B=$anchor" | Sort-Object) -join ' | ')
    Assert-Equal ((Get-Copies) -join ' | ') (@("${tie}_TC-1_J1-M1A.xlsx", "${anchor}_AN-1_J1-M1A.2.xlsx", "${tie}_TC-2_J1-M1A.3.xlsx", "${anchor}_AN-1_J3-M2B.xlsx" | Sort-Object) -join ' | ')
    # the summary: a row a connection at a beam end
    $sum = [CalcFlow.Xlsx]::Read((Join-Path $proj 'Design_Summary.xlsx'))
    $rows = @($sum.TableRows('tblSummaryConnections') | Where-Object { $_['Status'] -ne 'Excluded' })
    Assert-Equal (@($rows | ForEach-Object { "$($_['Connection']) $($_['Beam'])$($_['End']) $($_['Status'])" } | Sort-Object) -join ' | ') 'AN-1 1I OK | AN-1 2J OK | TC-1 1I OK | TC-2 1I OK'
    $ov = $sum.Sheet('Overview')
    $at = @(0..60 | Where-Object { $ov.Text($_, 1) -eq 'Connections at beam ends' -or $ov.Text($_, 0) -eq 'Connections at beam ends' })
    Assert-Equal $at.Count 1 'the Overview counts connections at beam ends'
    Assert-Match $sum.Sheet('Connections').Text(0, 0) '^4 connections at beam ends: 4 OK, '
    # the next run has nothing to do
    $o = Invoke-CfShown all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal @(Get-Steps $o | Where-Object { $_ -like '*Calcs *' })[0] '  5  Calcs             up to date'
}

Test 'a connection keeps its id while the one before it at the end is taken away: it is not calculated again, and the one taken away is retired by its beam end' {
    if (-not [CalcFlow.LibreOffice]::Find()) { Write-Host '        (no LibreOffice here: skipped)' -ForegroundColor DarkGray; return }
    $before = Get-Copies
    Set-Cells $wb @(, @('2 Beam ends', 'H3', ''))
    $o = Invoke-CfShown all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
    Assert-Equal @(Get-Steps $o | Where-Object { $_ -like '*Calcs *' })[0] '  5  Calcs             up to date' 'the second and third keep their ids, so nothing runs'
    Assert-Equal @($o | Where-Object { $_ -like "       - no longer in the workbook, and out of the summary: beam 1, end I ($tie). Their filled-in*" }).Count 1 ($o -join "`n")
    Assert-Equal (Get-Closing $o)[1] ' DONE   3 connection(s) ok'
    Assert-Equal (@(Get-State | ForEach-Object { $_['Calc'] } | Sort-Object) -join ' ') 'J1-M1A.2 J1-M1A.3 J3-M2B'
    Assert-Equal ((Get-Copies) -join ' | ') (@($before | Where-Object { $_ -ne "${tie}_TC-1_J1-M1A.xlsx" }) -join ' | ')
    Assert-True (Test-Path -LiteralPath (Join-Path $proj "FilledInCalcs/No longer used/${tie}_TC-1_J1-M1A.xlsx"))
    # taking away a later one retires it by its place
    Set-Cells $wb @(, @('2 Beam ends', 'L3', ''))
    $o = Invoke-CfShown all -Workbook $wb -Engine libreoffice -NoOpen
    Assert-Equal @($o | Where-Object { $_ -like "       - no longer in the workbook, and out of the summary: beam 1, end I, connection 3 ($tie).*" }).Count 1 ($o -join "`n")
    Assert-Equal (Get-Closing $o)[1] ' DONE   2 connection(s) ok'
}

Test 'check stops on a connection chosen twice at one end, and on a name in the second or third cell that is not on 1 Connections' {
    Set-Cells $wb @(@('2 Beam ends', 'H3', 'AN-1'), @('2 Beam ends', 'L3', 'XX-9'), @('2 Beam ends', 'K4', 'AN-1'))
    $o = Invoke-CfCli check -Workbook $wb
    Assert-Equal $LASTEXITCODE 1 ($o -join "`n")
    Assert-Match ($o -join "`n") '\[fix  \] 2 Beam ends: beam 1, end I: connection AN-1 is chosen twice at this end: clear one of the two cells'
    Assert-Match ($o -join "`n") "\[fix  \] 2 Beam ends: beam 1, end I: connection 'XX-9' is not on the 1 Connections tab"
    Assert-Match ($o -join "`n") '\[fix  \] 2 Beam ends: beam 2, end J: connection AN-1 is chosen twice at this end'
    # put right: one name once at each end
    Set-Cells $wb @(@('2 Beam ends', 'H3', ''), @('2 Beam ends', 'L3', ''), @('2 Beam ends', 'K4', ''))
    $o = Invoke-CfCli check -Workbook $wb
    Assert-Equal $LASTEXITCODE 0 ($o -join "`n")
}

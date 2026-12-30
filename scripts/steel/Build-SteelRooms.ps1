<#
.SYNOPSIS
  The steel of one or more rooms -> one viewer model (<out>.bin + <out>.features.json). No ducts, no SAP.

.DESCRIPTION
  Reads the steel CSV (Export-Recipe's output), picks the steel of the rooms, and draws it with its joints, hinges
  and open ends (SteelRoomView.cs). Windows PowerShell 5.1. Usage: vault/arms/steel-csv-to-viewer.md.

  The members tagged with a room give the room's box; every member in the box is taken, whatever its own tag (many
  have none). -PadFt / -PadZFt grow the box in plan / in height. -TagOnly takes the tagged members alone.

  -Room takes one room or a list. A room also takes the members it shares ('R1' takes 'R1/R2'), and a * at the end
  takes every room starting with it ('R1*'). Quote the rooms: PowerShell reads some bare codes as numbers. A room
  that finds no steel stops the run.

.EXAMPLE
  .\Build-SteelRooms.ps1 -Room 'R101'
  .\Build-SteelRooms.ps1 -Room 'R101', 'R20*'              # one model of several rooms
  .\Build-SteelRooms.ps1 -Room 'R101' -PadZFt 12           # the box reaches 12 ft further up and down
  .\Build-SteelRooms.ps1 -Room 'R101' -Refresh             # run the steel recipe first (production machine)
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string[]] $Room,
    [string] $Csv = 'C:\Temp\steel.csv',
    [switch] $Refresh,
    [double] $PadFt = 1,
    [double] $PadZFt = 1,
    [switch] $TagOnly,
    [string] $Recipe = 'steel',
    [string] $OutDir = 'C:\Temp\steel-rooms',
    [string] $Name,                                        # file name; default = the rooms
    [ValidateSet('contact', 'centreline')][string] $Snap = 'contact'
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\arms\Import-Arms.ps1')
$requests = [SteelRoomView]::Parse($Room)                  # a bad request stops before any query runs

if ($Refresh) {
    $voyager = Join-Path $PSScriptRoot '..\voyager'
    . (Join-Path $voyager 'Import-SqlExplorer.ps1')
    & (Join-Path $voyager 'Export-Recipe.ps1') -Recipe $Recipe -Out $Csv
}
if (-not (Test-Path $Csv)) { throw "no steel CSV at $Csv (-Refresh runs the recipe; -Csv names another file)" }
$Csv = (Resolve-Path $Csv).Path

if (-not $Name) {
    $Name = 'steel_' + (($requests | ForEach-Object { $_ -replace '\*$', 'x' }) -join '_')
    if ($Name.Length -gt 60) { $Name = $Name.Substring(0, 60) + "_$($requests.Count)rooms" }
}
$Name = $Name -replace '[^\w\-]', '-'
$null = New-Item -ItemType Directory -Force $OutDir
$out = Join-Path (Resolve-Path $OutDir).Path $Name

$s = New-Object 'SteelModel+Settings'; $s.SnapMode = $Snap
$o = New-Object 'SteelRoomView+Options'; $o.Region = -not $TagOnly; $o.PadFt = $PadFt; $o.PadZFt = $PadZFt
Write-Host ("steel CSV: {0} ({1:yyyy-MM-dd HH:mm})" -f $Csv, (Get-Item $Csv).LastWriteTime)
$r = [SteelRoomView]::Build($Csv, $requests.ToArray(), $out, "steel/$Name", $s, $o)
$r.Lines | ForEach-Object { Write-Host $_ }
Write-Host ("snap: {0}" -f $Snap)
Write-Host ("viewer: {0}" -f $r.BinPath)
Write-Host ("        {0}" -f $r.SidecarPath)

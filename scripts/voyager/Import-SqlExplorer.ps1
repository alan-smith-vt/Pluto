# Import-SqlExplorer.ps1 - compile and wire up SqlExplorer.cs in a PS 5.1 session.
#
# No arguments. Connection settings come from config.json next to this script
# (copy config.example.json -> config.json and fill it in; config.json is gitignored).
#
# Dot-source it:   . .\Import-SqlExplorer.ps1
# Then:            Invoke-Sql "SELECT TOP 10 name FROM sys.tables"

$configPath = Join-Path $PSScriptRoot "config.json"
if (-not (Test-Path $configPath)) {
    throw "Missing $configPath - copy config.example.json to config.json and fill in server/database."
}
$config = Get-Content $configPath -Raw | ConvertFrom-Json

foreach ($key in @("server", "database")) {
    if ([string]::IsNullOrWhiteSpace($config.$key)) {
        throw "config.json is missing required key '$key'."
    }
}
$timeout = 15
if ($config.PSObject.Properties.Name -contains "connectTimeoutSeconds") {
    $timeout = [int]$config.connectTimeoutSeconds
}

# Types can't be redefined in a session - skip Add-Type if already loaded.
if (-not ("Voyager.SqlExplorer" -as [type])) {
    $csPath = Join-Path $PSScriptRoot "SqlExplorer.cs"
    $atlasPath = Join-Path $PSScriptRoot "Atlas.cs"
    $recipePath = Join-Path $PSScriptRoot "RecipeSql.cs"
    $paths = @($csPath)
    if (Test-Path $atlasPath) { $paths += $atlasPath }   # Atlas must compile in the SAME Add-Type call
    if ((Test-Path $atlasPath) -and (Test-Path $recipePath)) { $paths += $recipePath }   # uses Atlas roles
    Add-Type -Path $paths -ReferencedAssemblies "System.Data", "System.Xml", "System.Web.Extensions"
}

[Voyager.SqlExplorer]::ConnectionString =
    "Server=$($config.server);Database=$($config.database);Integrated Security=true;Connect Timeout=$timeout;"

if ($config.PSObject.Properties.Name -contains "commandTimeoutSeconds") {
    [Voyager.SqlExplorer]::CommandTimeoutSeconds = [int]$config.commandTimeoutSeconds
}

function Invoke-Sql {
    param([Parameter(Mandatory = $true)][string]$Sql)
    # DataTable unrolls row-by-row on the pipeline, so Format-Table/Export-Csv just work.
    [Voyager.SqlExplorer]::QueryReadOnly($Sql)
}

function Invoke-SqlScalar {
    param([Parameter(Mandatory = $true)][string]$Sql)
    [Voyager.SqlExplorer]::Scalar($Sql)
}

# Class map for the atlas (names, HTML colors, noExpand) from classids.json next to this script.
# Edit the JSON, then re-run Import-AtlasClassMap to reload without restarting the session.
function Import-AtlasClassMap {
    param([string]$Path = (Join-Path $PSScriptRoot "classids.json"))
    if (-not (Test-Path $Path)) { Write-Warning "No class map at $Path - atlas will print bare classids."; return }
    $map = Get-Content $Path -Raw | ConvertFrom-Json
    if ($map.PSObject.Properties.Name -contains "defaultColor") { [Voyager.Atlas]::DefaultColor = [string]$map.defaultColor }
    $n = 0
    foreach ($prop in $map.classes.PSObject.Properties) {
        $c = $prop.Value
        $noExpand = $false
        if ($c.PSObject.Properties.Name -contains "noExpand") { $noExpand = [bool]$c.noExpand }
        [Voyager.Atlas]::SetClass([int]$prop.Name, [string]$c.name, [string]$c.color, $noExpand)
        $n++
    }
    $r = 0
    if ($map.PSObject.Properties.Name -contains "roles") {
        foreach ($prop in $map.roles.PSObject.Properties) { [Voyager.Atlas]::Roles[$prop.Name] = [int]$prop.Value; $r++ }
    }
    Write-Host "Atlas class map: $n classids, $r roles loaded from $Path"
}
Import-AtlasClassMap

# Classid by role name (classids.json "roles"; no classid is hard-coded in the scripts). Throws when the role is
# missing so a script never runs a query against a guessed class.
function Get-VoyagerRole {
    param([Parameter(Mandatory = $true)][string]$Name)
    $c = [Voyager.Atlas]::Role($Name)
    if ($c -lt 0) { throw "classids.json has no role '$Name' - add it under `"roles`" (see classids.example.json), then Import-AtlasClassMap." }
    return $c
}

# Relation labels: relations.json next to this script (GITIGNORED - it holds real GUIDs, production box only).
# Shape: { "G_A": "<guid>", "G_B": "<guid>", ... }  -> atlas prints --G_A--> instead of the GUID.
function Import-AtlasRelationMap {
    param([string]$Path = (Join-Path $PSScriptRoot "relations.json"))
    if (-not (Test-Path $Path)) { Write-Host "No relations.json - atlas prints relation GUIDs bare."; return }
    $map = Get-Content $Path -Raw | ConvertFrom-Json
    $n = 0
    foreach ($prop in $map.PSObject.Properties) {
        $g = ([string]$prop.Value).Trim().ToLowerInvariant()
        if ($g -match '^[0-9a-f-]{36}$') { [Voyager.Atlas]::RelationLabels[$g] = [string]$prop.Name; $n++ }
    }
    Write-Host "Atlas relation map: $n labels loaded from $Path"
}
Import-AtlasRelationMap

# Atlas plant prefix (<plant>_MDB.dbo.*): config.json "plant" when given, else the database name minus its
# _MDB / _RDB / _CDB suffix (e.g. "ABC_MDB" -> "ABC"). Setting [Voyager.Atlas]::Plant by hand still overrides.
$plant = $null
if ($config.PSObject.Properties.Name -contains "plant" -and -not [string]::IsNullOrWhiteSpace($config.plant)) { $plant = ([string]$config.plant).Trim() }
elseif ([string]$config.database -match '^(.+)_(MDB|RDB|CDB)$') { $plant = $Matches[1] }
if ($plant) { [Voyager.Atlas]::Plant = $plant; Write-Host "Atlas plant: $plant" }
else { Write-Host "Atlas plant not set: add `"plant`" to config.json (database '$($config.database)' has no _MDB/_RDB/_CDB suffix)." }

# Neighborhood atlas: Invoke-Atlas -Oid <guid> [-Hops 2] [-OneWay] [-OutDir C:\Temp\atlas]  (production box: only C:\Temp is writable)
# Prints the text tree; writes <OutDir>\atlas-<oid8>.html / .csv / .nodes.csv.
function Invoke-Atlas {
    param(
        [Parameter(Mandatory = $true)][string]$Oid,
        [int]$Hops = 2,
        [switch]$OneWay,
        [string]$OutDir = "C:\Temp\atlas"
    )
    if ([Voyager.Atlas]::Plant -eq "<plant>") { throw "Atlas plant unknown: add `"plant`": `"<prefix of <prefix>_MDB>`" to config.json and re-import, or set [Voyager.Atlas]::Plant." }
    if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir | Out-Null }
    $r = [Voyager.Atlas]::Explore($Oid, $Hops, -not $OneWay)
    $stem = Join-Path (Resolve-Path $OutDir) ("atlas-" + $Oid.Substring(0, 8))
    [Voyager.Atlas]::WriteHtml($r, "$stem.html")
    [Voyager.Atlas]::WriteCsv($r, "$stem.csv")
    [Voyager.Atlas]::Report($r)
    Write-Host "Wrote $stem.html / .csv / .nodes.csv"
    $r
}

Write-Host "SqlExplorer ready against $($config.server)/$($config.database). Use Invoke-Sql / Invoke-SqlScalar."

# Compiled.Tests.ps1 -- the engine compiled once and kept (Import-CalcFlow.ps1, 2026-12-09): the first start writes
# the assembly to a folder of the user's own under a name made from the sources, every start after loads it, a
# changed source gives another name, and where the kept assembly cannot be used the sources are compiled in memory
# as they always were. Each start is a PowerShell of its own here, as each step of a run is.

$dir = New-TestDir 'compiled'
$cache = Join-Path $dir 'cache'
$import = Join-Path $script:CalcFlow 'Import-CalcFlow.ps1'
# one start: where the engine's assembly was loaded from ('' when it was compiled in memory)
function Get-EngineHome([hashtable]$Env) {
    $exe = (Get-Process -Id $PID).Path
    $was = @{}
    foreach ($k in $Env.Keys) { $was[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $Env[$k]) }
    try { return ("$(& $exe -NoProfile -Command ". '$import'; Import-CalcFlowEngine; [CalcFlow.Xlsx].Assembly.Location")").Trim() }
    finally { foreach ($k in $Env.Keys) { [Environment]::SetEnvironmentVariable($k, $was[$k]) } }
}

Test 'the first start writes the assembly under a name made from the sources, and the next loads that file' {
    $a = Get-EngineHome @{ CALCFLOW_CACHE = $cache; CALCFLOW_NO_CACHE = $null }
    $kept = @(Get-ChildItem -LiteralPath $cache -Filter 'CalcFlow-*.dll')
    Assert-Equal $kept.Count 1
    Assert-Match $kept[0].Name '^CalcFlow-[0-9a-f]{20}\.dll$'
    Assert-Equal $a $kept[0].FullName 'the engine is the kept assembly'
    $stamp = $kept[0].LastWriteTimeUtc
    $b = Get-EngineHome @{ CALCFLOW_CACHE = $cache; CALCFLOW_NO_CACHE = $null }
    Assert-Equal $b $kept[0].FullName
    Assert-Equal @(Get-ChildItem -LiteralPath $cache).Count 1 'nothing else is left in the folder'
    Assert-Equal (Get-Item -LiteralPath $kept[0].FullName).LastWriteTimeUtc $stamp 'and it is not written again'
}

Test 'with CALCFLOW_NO_CACHE the sources are compiled in memory, as they always were' {
    Assert-Equal (Get-EngineHome @{ CALCFLOW_CACHE = $cache; CALCFLOW_NO_CACHE = '1' }) ''
}

Test 'a kept assembly that does not load is taken away and the sources are compiled; the next start writes it again' {
    $kept = @(Get-ChildItem -LiteralPath $cache -Filter 'CalcFlow-*.dll')[0].FullName
    [IO.File]::WriteAllText($kept, 'not an assembly')
    Assert-Equal (Get-EngineHome @{ CALCFLOW_CACHE = $cache; CALCFLOW_NO_CACHE = $null }) '' 'compiled in memory this once'
    Assert-True (-not (Test-Path -LiteralPath $kept)) 'the file that did not load is gone'
    Assert-Equal (Get-EngineHome @{ CALCFLOW_CACHE = $cache; CALCFLOW_NO_CACHE = $null }) $kept
    Assert-True ((Get-Item -LiteralPath $kept).Length -gt 100000) 'written again'
}

Test 'the name follows the sources: the same files give the same name, a changed one another' {
    . $import
    $src = Join-Path $dir 'src'
    New-Item -ItemType Directory -Force -Path $src | Out-Null
    $one = Join-Path $src 'A.cs'; $two = Join-Path $src 'B.cs'
    [IO.File]::WriteAllText($one, 'class A { }'); [IO.File]::WriteAllText($two, 'class B { }')
    $k1 = Get-CfSourcesKey @($one, $two)
    Assert-Equal (Get-CfSourcesKey @($one, $two)) $k1
    [IO.File]::WriteAllText($two, 'class B { int x; }')
    Assert-True ((Get-CfSourcesKey @($one, $two)) -ne $k1) 'a changed source'
    [IO.File]::WriteAllText($two, 'class B { }')
    Assert-Equal (Get-CfSourcesKey @($one, $two)) $k1 'the sources as they were: the name as it was'
    Assert-True ((Get-CfSourcesKey @($one)) -ne $k1) 'a file fewer'
}

# ---- what is kept of a template reading follows the reader's own sources (2026-12-10): an update of the tool that
# does not touch the reader leaves every reading in place
$csDir = Join-Path $script:CalcFlow 'cs'
$allCs = @(Get-ChildItem -LiteralPath $csDir -Filter '*.cs' | Sort-Object Name | ForEach-Object { $_.FullName })

Test 'the reader''s sources compile on their own: nothing outside them can change what a reading holds' {
    . $import
    $names = @(Get-CfReaderNames)
    $reader = @(Get-CfReaderFiles $allCs)
    Assert-Equal $reader.Count $names.Count 'every source of the list is in the folder'
    Assert-True ($reader.Count -lt $allCs.Count) 'and the reader is a part of the engine, not all of it'
    $out = Join-Path $dir 'reader-alone.dll'
    $list = (@($reader | ForEach-Object { "'" + $_.Replace("'", "''") + "'" }) -join ', ')
    $refs = ''
    if ($PSVersionTable.PSEdition -ne 'Core') { $refs = " -ReferencedAssemblies 'System.IO.Compression', 'System.IO.Compression.FileSystem', 'System.Xml', 'System.Xml.Linq', 'System.Core'" }
    # (a PowerShell of its own: the engine's types are loaded in this one)
    $exe = (Get-Process -Id $PID).Path
    $said = @(& $exe -NoProfile -Command "try { Add-Type -Path @($list)$refs -OutputAssembly '$out' -OutputType Library -ErrorAction Stop; 'compiled' } catch { 'FAILED: ' + `$_.Exception.Message }") -join "`n"
    Assert-Equal $said 'compiled' 'a source of the reader needs something outside the list: add that source to Get-CfReaderNames (Import-CalcFlow.ps1)'
    Assert-True ((Get-Item -LiteralPath $out).Length -gt 50000) 'the reader as an assembly of its own'
}

Test 'a reading is kept under the reader''s sources: a change elsewhere in the engine keeps it, a change in the reader does not' {
    . $import
    $copy = Join-Path $dir 'cs-copy'
    New-Item -ItemType Directory -Force -Path $copy | Out-Null
    Copy-Item -Path (Join-Path $csDir '*.cs') -Destination $copy
    $files = @(Get-ChildItem -LiteralPath $copy -Filter '*.cs' | Sort-Object Name | ForEach-Object { $_.FullName })
    $key = Get-CfSourcesKey (Get-CfReaderFiles $files)
    Assert-True ($key -ne (Get-CfSourcesKey $files)) 'not the name of the whole engine'
    # the workbook's code changes, as most updates of the tool do
    foreach ($other in 'ProjectBook.cs', 'Workbook.cs', 'Run.cs', 'Plan.cs', 'HarvestBook.cs') { Add-Content -LiteralPath (Join-Path $copy $other) -Value '// changed' }
    Assert-Equal (Get-CfSourcesKey (Get-CfReaderFiles $files)) $key 'the readings stay'
    # the reader changes
    foreach ($one in Get-CfReaderNames) {
        $f = Join-Path $copy $one
        $was = [IO.File]::ReadAllBytes($f)
        Add-Content -LiteralPath $f -Value '// changed'
        Assert-True ((Get-CfSourcesKey (Get-CfReaderFiles $files)) -ne $key) "$one is a source of the reader"
        [IO.File]::WriteAllBytes($f, $was)
        Assert-Equal (Get-CfSourcesKey (Get-CfReaderFiles $files)) $key
    }
    # a source of the list that is not in the folder: every source counts again
    Remove-Item -LiteralPath (Join-Path $copy 'XlsxCheck.cs')
    $fewer = @(Get-ChildItem -LiteralPath $copy -Filter '*.cs' | Sort-Object Name | ForEach-Object { $_.FullName })
    Assert-Equal @(Get-CfReaderFiles $fewer).Count $fewer.Count
}

Test 'a start gives the template reader the version made from its own sources' {
    . $import
    $exe = (Get-Process -Id $PID).Path
    $was = [Environment]::GetEnvironmentVariable('CALCFLOW_CACHE'); $off = [Environment]::GetEnvironmentVariable('CALCFLOW_NO_CACHE')
    [Environment]::SetEnvironmentVariable('CALCFLOW_CACHE', $cache); [Environment]::SetEnvironmentVariable('CALCFLOW_NO_CACHE', $null)
    try { $said = @(& $exe -NoProfile -Command ". '$import'; Import-CalcFlowEngine; [CalcFlow.Harvest]::KeepVersion; [CalcFlow.Harvest]::KeepDir") }
    finally { [Environment]::SetEnvironmentVariable('CALCFLOW_CACHE', $was); [Environment]::SetEnvironmentVariable('CALCFLOW_NO_CACHE', $off) }
    Assert-Equal "$($said[0])" (Get-CfSourcesKey (Get-CfReaderFiles $allCs))
    Assert-Equal "$($said[1])" (Join-Path (Split-Path -Parent $cache) 'templates') 'kept beside the engine''s folder'
}

Test 'a folder that cannot be used leaves the engine as it always was' {
    $file = Join-Path $dir 'not-a-folder'
    [IO.File]::WriteAllText($file, 'x')
    Assert-Equal (Get-EngineHome @{ CALCFLOW_CACHE = $file; CALCFLOW_NO_CACHE = $null }) ''
}

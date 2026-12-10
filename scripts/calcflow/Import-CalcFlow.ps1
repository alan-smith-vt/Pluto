# Import-CalcFlow.ps1 -- loads CalcFlow's C# once per PowerShell session. Dot-source it, then call:
#   Import-CalcFlowEngine   scripts\calcflow\cs\*.cs (namespace CalcFlow: the .xlsx reader / writer without Excel,
#                           CSV records, calc run state, the Excel window -> process id helper)
#   Import-PlutoLib         Pluto's one C# batch, scripts\lib + scripts\arms, which holds the STAAD .anl readers
#                           (AnlFrameReader): compiled through scripts\lib\Config.ps1. Development only:
#                           $env:PLUTO_DLL names a prebuilt assembly instead (as scripts\frame\Build-Frame.ps1 does);
#                           that is how the tests run under PowerShell 7 on Linux.
# Windows PowerShell 5.1 compiles as C# 5 with warnings as errors (the .NET Framework compiler); PowerShell 7
# compiles the CalcFlow sources with Roslyn. A type cannot be unloaded: after editing C#, start a new session.
# Adapted from pipe-review (src/Engine.ps1 at d4b33aa, 2026-11-06).

# ---- compiled once, and kept (2026-12-09) -------------------------------------------------------------------------
# Every step of a run is a PowerShell of its own, and each compiled the C# again: about two seconds a start for
# CalcFlow's sources, more for the Pluto lib. The assembly is now written once to a folder of the user's own
# (<LocalApplicationData>\CalcFlow\engine) under a name made from the sources themselves, and loaded from there by
# every start after: a changed source gives another name, so what is loaded is always what the sources say. Where the
# folder cannot be used, the assembly cannot be written or does not load, the sources are compiled in memory as they
# always were. CALCFLOW_NO_CACHE = 1 turns it off; CALCFLOW_CACHE names another folder to keep it in.

function Get-CfEngineCache {
    if ($env:CALCFLOW_NO_CACHE -eq '1') { return '' }
    try {
        if ($env:CALCFLOW_CACHE) { $dir = $env:CALCFLOW_CACHE; [void][IO.Directory]::CreateDirectory($dir); return $dir }
        $base = [Environment]::GetFolderPath('LocalApplicationData')
        if (-not $base) { return '' }
        $dir = Join-Path (Join-Path $base 'CalcFlow') 'engine'
        [void][IO.Directory]::CreateDirectory($dir)
        return $dir
    }
    catch { return '' }
}

# a name for these sources as they are now, on this PowerShell: the same files give the same name
function Get-CfSourcesKey([string[]]$Files) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $ms = New-Object IO.MemoryStream
        $w = New-Object IO.BinaryWriter $ms
        $w.Write(("v1 {0} {1} {2}" -f $PSVersionTable.PSEdition, $PSVersionTable.PSVersion, [Environment]::Version))
        foreach ($f in $Files) {
            $bytes = [IO.File]::ReadAllBytes($f)
            $w.Write([IO.Path]::GetFileName($f)); $w.Write($bytes.Length); $w.Write($bytes)
        }
        $w.Flush()
        $hash = $sha.ComputeHash($ms.ToArray())
    }
    finally { $sha.Dispose() }
    return (-join ($hash[0..9] | ForEach-Object { $_.ToString('x2') }))
}

# The assembly kept for these sources loaded, written first when it is not there. Refs: what the compiler is given
# beside its own (none: its own). Returns the assembly's path, or '' when it could not be done this way (the caller
# then compiles as it always did).
function Import-CfCompiled([string]$Stem, [string[]]$Files, [string[]]$Refs) {
    $dir = Get-CfEngineCache
    if (-not $dir) { return '' }
    try {
        $dll = Join-Path $dir ('{0}-{1}.dll' -f $Stem, (Get-CfSourcesKey $Files))
        if (-not (Test-Path -LiteralPath $dll)) {
            $tmp = '{0}.{1}.tmp' -f $dll, $PID
            if ($Refs -and $Refs.Count -gt 0) { Add-Type -Path $Files -ReferencedAssemblies $Refs -OutputAssembly $tmp -OutputType Library -ErrorAction Stop }
            else { Add-Type -Path $Files -OutputAssembly $tmp -OutputType Library -ErrorAction Stop }
            # (another start may have written it meanwhile: its copy is the same, and is the one loaded)
            try { [IO.File]::Move($tmp, $dll) } catch { try { [IO.File]::Delete($tmp) } catch { } }
            # the assemblies of sources as they were before are cleared away, a month on
            foreach ($old in @(Get-ChildItem -LiteralPath $dir -Filter ($Stem + '-*.dll') -ErrorAction SilentlyContinue)) {
                if ($old.FullName -ne $dll -and $old.LastWriteTimeUtc -lt [DateTime]::UtcNow.AddDays(-30)) { try { [IO.File]::Delete($old.FullName) } catch { } }
            }
        }
        if (-not (Test-Path -LiteralPath $dll)) { return '' }
        Add-Type -Path $dll -ErrorAction Stop
        return $dll
    }
    catch {
        # (an assembly that is there and does not load is taken away, so that the next start writes it again)
        try { if ($dll -and (Test-Path -LiteralPath $dll)) { [IO.File]::Delete($dll) } } catch { }
        return ''
    }
}

function Import-CalcFlowEngine {
    if ('CalcFlow.Xlsx' -as [type]) { return }
    $csDir = Join-Path $PSScriptRoot 'cs'
    $files = @(Get-ChildItem -LiteralPath $csDir -Filter '*.cs' | Sort-Object Name | ForEach-Object { $_.FullName })
    if ($files.Count -eq 0) { throw "No C# sources found in $csDir" }
    if ($PSVersionTable.PSEdition -eq 'Core') {
        if (-not (Import-CfCompiled 'CalcFlow' $files @())) { Add-Type -Path $files -ErrorAction Stop }
    }
    else {
        Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
        $refs = @('System.IO.Compression', 'System.IO.Compression.FileSystem', 'System.Xml', 'System.Xml.Linq', 'System.Core')
        if (-not (Import-CfCompiled 'CalcFlow' $files $refs)) { Add-Type -Path $files -ReferencedAssemblies $refs -ErrorAction Stop }
    }
    Set-CfTemplatesKept $files
}

# What is read of each template workbook is kept beside the compiled engine (2026-12-09), in ...\CalcFlow\templates:
# a refresh then opens only the workbooks that changed. Each is kept under the workbook's own SHA-256 and the version
# of the reader, so a workbook that changes, or a reader that changes, is read again. Turned off with the engine's
# own switch (CALCFLOW_NO_CACHE = 1). Files not used for 60 days are cleared away.
#
# The version of the reader is the sources the reader is made of, and no other (2026-12-10). Until then it was every
# source of the engine, so each update of the tool read every template again, whatever the update had changed. The
# names below are the reader: these files compile on their own (Compiled.Tests.ps1 holds that), so nothing outside
# them can change what a reading holds. A source the reader comes to need is added here, or that test fails.
function Get-CfReaderNames {
    return @('Harvest.cs', 'LibrarySchema.cs', 'LoadTable.cs', 'Progress.cs', 'Template.cs', 'TemplateMap.cs', 'Units.cs', 'Xlsx.cs', 'XlsxCheck.cs')
}

# the reader's sources among these files; all of them when one of the names is not there (the list is then out of
# step with the folder, and every source counts as it did before)
function Get-CfReaderFiles([string[]]$Files) {
    $names = Get-CfReaderNames
    $found = @($Files | Where-Object { $names -contains [IO.Path]::GetFileName($_) })
    if ($found.Count -ne $names.Count) { return $Files }
    return $found
}

function Set-CfTemplatesKept([string[]]$Files) {
    try {
        $engine = Get-CfEngineCache
        if (-not $engine) { [CalcFlow.Harvest]::KeepDir = ''; return }
        # (beside the engine's folder, whichever that is; made when the first reading is kept)
        $dir = Join-Path (Split-Path -Parent $engine.TrimEnd('\', '/')) 'templates'
        [CalcFlow.Harvest]::KeepDir = $dir
        [CalcFlow.Harvest]::KeepVersion = Get-CfSourcesKey (Get-CfReaderFiles $Files)
        if (-not (Test-Path -LiteralPath $dir -PathType Container)) { return }
        # (once a day at most: a file in the folder says when it was last looked through)
        $mark = Join-Path $dir 'cleared.txt'
        if (-not (Test-Path -LiteralPath $mark) -or (Get-Item -LiteralPath $mark).LastWriteTimeUtc -lt [DateTime]::UtcNow.AddDays(-1)) {
            [IO.File]::WriteAllText($mark, 'the readings of template workbooks not used for 60 days are cleared away')
            foreach ($old in @(Get-ChildItem -LiteralPath $dir -Filter '*.bin' -ErrorAction SilentlyContinue)) {
                if ($old.LastWriteTimeUtc -lt [DateTime]::UtcNow.AddDays(-60)) { try { [IO.File]::Delete($old.FullName) } catch { } }
            }
        }
    }
    catch { try { [CalcFlow.Harvest]::KeepDir = '' } catch { } }
}

function Import-PlutoLib {
    if ('AnlFrameReader' -as [type]) { return }
    if ($env:PLUTO_DLL) {
        Add-Type -Path $env:PLUTO_DLL
        return
    }
    $lib = Join-Path (Split-Path -Parent $PSScriptRoot) 'lib'
    # Windows PowerShell: the batch scripts\lib\Config.ps1 compiles (the lib and the arms, with its references), kept
    # as the engine is. The steps this one starts (the frame workbook's runner among them, which reads PLUTO_DLL)
    # then load the same assembly in place of compiling it again.
    if ($PSVersionTable.PSEdition -ne 'Core') {
        try {
            $csFiles = @(Get-ChildItem -Path $lib, (Join-Path $lib '..\arms') -Recurse -Filter *.cs | Sort-Object FullName | Select-Object -ExpandProperty FullName)
            $excelAssembly = [System.Reflection.Assembly]::LoadWithPartialName('Microsoft.Office.Interop.Excel')
            if ($csFiles.Count -gt 0 -and $excelAssembly) {
                $refAssemblies = @($excelAssembly.Location, 'System.Console', 'System.IO', 'System.Collections', 'System.Numerics', 'System.Numerics.Vectors', 'System.Web.Extensions',
                    'System.Net.Http', 'System.Xml', 'System.Xml.Linq', 'System.IO.Compression', 'System.IO.Compression.FileSystem')
                $dll = Import-CfCompiled 'Pluto' $csFiles $refAssemblies
                if ($dll -and ('AnlFrameReader' -as [type])) { $env:PLUTO_DLL = $dll; return }
            }
        }
        catch { }
        if ('AnlFrameReader' -as [type]) { return }
    }
    . (Join-Path $lib 'Config.ps1')
}

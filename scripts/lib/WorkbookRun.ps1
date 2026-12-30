# What the workbook runners share (scripts\frame\Build-Frame.ps1, scripts\caesar\Build-Pipe.ps1; 2026-12-29, from
# Build-Frame.ps1): the workbook's launcher and menu, and Pluto's viewer served with the model. Windows PowerShell 5.1.
# Dot-sourced after Console.ps1 (Say, Paint, Q), so these functions read the runner's own names when they are called:
#   Write-Menu <run>             the launcher "<name>.cmd" written and said; $script:MenuWhat names the menu's steps
#   Write-MenuHead, Write-MenuItems, Read-MenuAnswer, Invoke-MenuStep, Wait-MenuEnter
#                                the menu's parts, for a runner with a menu of its own (Run-Caesar.ps1)
#   Run-Menu <runner> <steps> <more> <ends>
#                                -Menu: asks for a number until Q, each choice the runner again in a process of its
#                                own. Reads $inPath, $outBase. Sets $script:menuRan
#   Show-Viewer                  -View: the viewer opened on the model and served until Enter, as a step of the
#                                run's report (Console.ps1: Write-Step; a save followed is a short block of its own). Reads $repoRoot, $binFile
#                                and $scFile (the model's two files), $inPath, $kind, $NoOpen, $ViewSeconds, $ViewPort and
#                                $script:builtFrom (Input-State when the input was read); calls the runner's Update-View
#                                (the two files written again; sets $script:viewBuilt) and Innermost. Sets
#                                $script:viewJson, the RESULT's "view" part

# the workbook's menu ("<name>.cmd"), written beside it and said on one line. With -MenuLauncher (a host project's own
# menu) none is written. A file of that name no runner of Pluto's wrote is left as it is. $script:menuFile: the file
# written, or $null. The launchers of before (one per step: the frame workbook's five until 2026-12-08, the pipe
# workbook's two until 2026-12-29) are neither written nor deleted.
function Write-Menu($run) {
    $script:menuFile = $null
    if (-not $run.OwnMenu) {
        Say "menu" ("no launcher written: the Start sheet's link opens {0}, the project's own menu (-MenuLauncher)" -f $run.MenuCmd)
        Write-Step "Launcher" ("none of its own: the Start sheet's link opens {0}, the project's menu" -f $run.MenuCmd) "same"
        return
    }
    if ($run.ForeignMenu()) {
        Say "warn" ("{0} is not this runner's writing (another file of the menu's name): it is left as it is, and the menu is not written. Rename it, then run -Launchers" -f [IO.Path]::Combine($run.Folder, $run.MenuCmd))
        Write-Step "Launcher" ("not written: {0} is another file of that name" -f $run.MenuCmd) "wait"
        return
    }
    $script:menuFile = @($run.WriteLaunchers())[0]
    Say "write" ("{0}: the workbook's menu ({1}); double-click it, or use the Start sheet's link" -f $script:menuFile, $script:MenuWhat)
    Write-Step "Launcher" ("written  {0}" -f $run.MenuCmd) "ok"
    Add-Next ("Double-click {0} for the workbook's menu ({1}), or use the link on its Start sheet." -f $run.MenuCmd, $script:MenuWhat)
}

# The workbook's menu (-Menu), what its launcher runs: it asks for a number until Q. Each choice is the runner again, in
# a process of its own (so nothing loads here), with that step's switches, the menu's -In and -Out and $more (what the
# menu was given, for every step). $steps: @(number, title, switches, what it does) each, numbered from 1; $ends: what
# to say of a step's exit code that is neither 0 nor 1 (code -> text). Sets $script:menuRan, a JSON object per step run
# ({"choice":..,"code":..}). Its lines go to the window, and nothing is returned (a caller that took its value would
# take the steps' reports with it, and they would no longer show as they come).
# Laid out as CalcFlow's menu is (2026-12-30): the choice in colour, its name, what it does; a step closes with a
# block of its own (DONE, WAITING FOR YOU, STOPPED), so the menu adds nothing to that and waits for Enter.
function Run-Menu([string]$runner, $steps, $more, $ends) {
    $piped = $false
    try { $piped = [Console]::IsInputRedirected } catch { }
    $script:menuRan = @()
    # (a step knows it was chosen from the menu: what it says to do next names the menu's choices)
    $env:PLUTO_MENU = "1"
    while ($true) {
        Write-MenuHead ([IO.Path]::GetFileName($inPath)) ([IO.Path]::GetDirectoryName($inPath)) @()
        Write-MenuItems $steps
        $answer = Read-MenuAnswer ("Type a number (1 to {0}) or Q, then Enter: " -f $steps[$steps.Count - 1][0]) $piped
        if ($null -eq $answer) { break }                       # the input ended: no one to choose
        if ($answer -match '^(q|quit|exit)$') { break }
        $pick = $null
        foreach ($m in $steps) { if ($m[0] -eq $answer) { $pick = $m } }
        if (-not $pick) { if ($answer) { Write-Host (Paint ("""{0}"" is not on the menu." -f $answer) "33") }; continue }
        # a choice is this runner with its switches, the menu's -In and -Out and $more; or, with a fifth part, another
        # script with arguments of its own (@{ Script; Args; Menu }: Menu says it is a menu itself, which needs no
        # "Press Enter" after it)
        $other = $(if ($pick.Count -gt 4) { $pick[4] } else { $null })
        if ($other) { $stepArgs = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", $other.Script) + @($other.Args) }
        else { $stepArgs = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", $runner, "-In", $inPath, "-Out", $outBase) + $pick[2] + $more }
        Invoke-MenuStep $stepArgs $pick[1] $piped $ends
        $script:menuRan += ("{""choice"":" + (Q $pick[0]) + ",""code"":" + $script:menuCode + "}")
        if (-not $piped -and -not ($other -and $other.Menu)) { if (-not (Wait-MenuEnter)) { break } }
    }
}

# the menu's head: what it is for, the folder, and lines of its own (dim)
function Write-MenuHead([string]$name, [string]$dir, [string[]]$lines) {
    $hue = (-not $env:NO_COLOR)
    Write-Host ""
    if ($hue) { Write-Host ("Pluto  " + $name) -ForegroundColor White; Write-Host ("  in  " + $dir) -ForegroundColor DarkGray }
    else { Write-Host ("Pluto  " + $name); Write-Host ("  in  " + $dir) }
    foreach ($l in @($lines)) { if ($l) { if ($hue) { Write-Host ("  " + $l) -ForegroundColor DarkGray } else { Write-Host ("  " + $l) } } }
    Write-Host ""
}

# the menu's choices: @(number, title, switches, what it does) each, then Q
function Write-MenuItems($steps) {
    $hue = (-not $env:NO_COLOR)
    foreach ($m in $steps) {
        $what = $(if ($m.Count -gt 3) { [string]$m[3] } else { "" })
        if ($hue) {
            Write-Host ("  {0}  " -f $m[0]) -NoNewline -ForegroundColor Cyan
            Write-Host ("{0,-30}" -f $m[1]) -NoNewline -ForegroundColor White
            Write-Host $what -ForegroundColor DarkGray
        } else { Write-Host (("  {0}  {1,-30}{2}" -f $m[0], $m[1], $what).TrimEnd()) }
    }
    if ($hue) { Write-Host "  Q  " -NoNewline -ForegroundColor Cyan; Write-Host "Quit" -ForegroundColor White } else { Write-Host "  Q  Quit" }
    Write-Host ""
}

# an answer typed at a prompt, trimmed; $null when the input has ended (a piped answer does not show by itself)
function Read-MenuAnswer([string]$prompt, [bool]$piped) {
    Write-Host -NoNewline $prompt
    $answer = [Console]::In.ReadLine()
    if ($null -eq $answer) { Write-Host ""; return $null }
    if ($piped) { Write-Host $answer }
    return $answer.Trim()
}

# A step run in this window, as a process of its own: its report shows as it comes, and it asks its own questions here
# (with the menu's input piped there is no one to ask, and the step gets an input that has ended). Its exit code is
# left in $script:menuCode: nothing is returned, for a caller that took a value would take the step's report with
# it. How it ended is in its own closing block; a step whose report a program reads (the output piped: no block)
# is said here, by its exit code, and so is an end the step itself did not report.
function Invoke-MenuStep($stepArgs, [string]$title, [bool]$piped, $ends) {
    $ps = (Get-Process -Id $PID).Path
    $script:menuCode = 1
    Write-Host ""
    $code = 1
    try {
        if ($piped) { $null | & $ps @stepArgs } else { & $ps @stepArgs }
        $code = $LASTEXITCODE
    } catch { Write-Host (Paint ("The step did not start: {0}" -f $_.Exception.Message) "31") }
    if (-not $script:Tidy) {
        Write-Host ""
        if ($code -eq 0) { Write-Host (Paint ("Finished without an error: {0}." -f $title) "32") }
        elseif ($ends -and $ends.ContainsKey($code)) { Write-Host (Paint $ends[$code] "33") }
        else { Write-Host (Paint ("Stopped with an error (exit code {1}): {0}. Its lines above say why." -f $title, $code) "31") }
    }
    elseif ($code -ne 0 -and $code -ne 1 -and -not ($ends -and $ends.ContainsKey($code))) {
        Write-Host ""
        Write-Host (Paint ("{0}: stopped (exit code {1})." -f $title, $code) "31")
    }
    $script:menuCode = $code
}

# "Press Enter to go back to the menu."; $false when the input has ended
function Wait-MenuEnter {
    Write-Host ""
    if (-not $env:NO_COLOR) { Write-Host "Press Enter to go back to the menu. " -NoNewline -ForegroundColor DarkGray } else { Write-Host "Press Enter to go back to the menu. " -NoNewline }
    return ($null -ne [Console]::In.ReadLine())
}

# ---- -View: Pluto's viewer with the model just written ----
# A page opened as a file may not read the files beside it, so the viewer and the model are served to this machine
# only: http://localhost:<port>/ gives the repo's viewer\ folder, and /model/<name> the model's two files (no other
# file of the model's folder). The viewer loads them from its address (index.html?bin=...&features=...) and can
# read them again (Reload, Auto-reload: a HEAD for each file's time and size).
# A workbook is followed while its viewer is served (the frame workbook 2026-12-09, the pipe workbook 2026-12-29): a
# save of it writes the two files again (the runner's Update-View), and the viewer is opened with Auto-reload on, so
# the model shown follows the workbook.

# the state of the input that a save changes: its time and size ("" when it is not there). A runner that follows
# several files (Run-Caesar.ps1: the .cii and its results workbooks) names them in $script:FollowFiles, and what to
# call them in $script:FollowName
function Input-State {
    $files = $(if ($script:FollowFiles) { @($script:FollowFiles) } else { @($inPath) })
    $parts = @()
    foreach ($f in $files) {
        $fi = New-Object IO.FileInfo($f)
        if (-not $fi.Exists) { return "" }
        $parts += ("{0}|{1}" -f $fi.LastWriteTimeUtc.Ticks, $fi.Length)
    }
    return ($parts -join ";")
}

# a file's bytes, read while another program may hold it open or write it again
function Read-Served([string]$p) {
    $fs = New-Object IO.FileStream($p, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
    try { $ms = New-Object IO.MemoryStream; $fs.CopyTo($ms); return ,$ms.ToArray() } finally { $fs.Dispose() }
}

# a port nothing listens on
function Free-Port {
    $l = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0)
    $l.Start()
    try { return ([Net.IPEndPoint]$l.LocalEndpoint).Port } finally { $l.Stop() }
}

# the listener, started: on -ViewPort, else on a free port (three tries: another program may take the port between the
# look and the start). Sets $script:served (the listener) and $script:servedPort; throws when none starts.
# (Not $script:viewPort: PowerShell's names take no account of capitals, and that is the -ViewPort parameter.)
function Start-ViewListener {
    $script:served = $null; $script:servedPort = 0
    $last = $null
    for ($try = 0; $try -lt 3; $try++) {
        $port = $(if ($ViewPort -gt 0) { $ViewPort } else { Free-Port })
        $l = New-Object Net.HttpListener
        try {
            $l.Prefixes.Add(("http://localhost:{0}/" -f $port))
            $l.Start()
            $script:served = $l; $script:servedPort = $port
            return
        } catch {
            $last = $_
            try { $l.Close() } catch { }
            if ($ViewPort -gt 0) { break }
        }
    }
    throw $last
}

# one request answered: GET or HEAD of a viewer file or of one of the model's two; anything else is not found
function Answer-View($context, [string]$viewerDir, $modelFiles) {
    $req = $context.Request; $res = $context.Response
    try {
        # the path as the browser sent it (a name with a % in it stays exact), without its query
        $path = $req.RawUrl
        if (-not $path -or -not $path.StartsWith("/")) { $path = $req.Url.AbsolutePath }
        $at = $path.IndexOf('?'); if ($at -ge 0) { $path = $path.Substring(0, $at) }
        $path = [Uri]::UnescapeDataString($path)
        if ($path -eq "/") { $path = "/index.html" }
        $file = $null
        if ($modelFiles.ContainsKey($path)) { $file = $modelFiles[$path] }
        elseif (-not $path.StartsWith("/model/")) {
            $sep = [IO.Path]::DirectorySeparatorChar
            $full = [IO.Path]::GetFullPath([IO.Path]::Combine($viewerDir, $path.TrimStart('/').Replace('/', $sep)))
            if ($full.StartsWith($viewerDir + $sep, [StringComparison]::OrdinalIgnoreCase)) { $file = $full }
        }
        if ($req.HttpMethod -ne "GET" -and $req.HttpMethod -ne "HEAD") { $res.StatusCode = 405 }
        elseif (-not $file -or -not (Test-Path -LiteralPath $file -PathType Leaf)) { $res.StatusCode = 404 }
        else {
            $types = @{ ".html" = "text/html; charset=utf-8"; ".js" = "text/javascript; charset=utf-8"; ".css" = "text/css; charset=utf-8"; ".json" = "application/json" }
            $type = $types[[IO.Path]::GetExtension($file).ToLowerInvariant()]
            $res.ContentType = $(if ($type) { $type } else { "application/octet-stream" })
            # never from the browser's cache: the model is written again, and so is the viewer
            $res.Headers["Cache-Control"] = "no-store"
            $info = New-Object IO.FileInfo($file)
            $res.Headers["Last-Modified"] = $info.LastWriteTimeUtc.ToString("r")
            if ($req.HttpMethod -eq "HEAD") { $res.ContentLength64 = $info.Length }
            else {
                $bytes = Read-Served $file
                $res.ContentLength64 = $bytes.Length
                $res.OutputStream.Write($bytes, 0, $bytes.Length)
            }
        }
    } catch { try { $res.StatusCode = 500 } catch { } }
    finally { try { $res.Close() } catch { } }
}

# The viewer shown, then served until Enter (-ViewSeconds: until then; with no window to press Enter in, 60 s).
# Where the listener does not start: the viewer opened as a file, the model's folder opened, the two files named.
# -NoOpen opens nothing. Sets $script:viewJson, the RESULT's "view" part; its lines go to the report (not captured)
function Show-Viewer {
    $viewerDir = [IO.Path]::Combine($repoRoot, "viewer")
    $index = [IO.Path]::Combine($viewerDir, "index.html")
    if (-not (Test-Path -LiteralPath $index -PathType Leaf)) { throw (New-Object InvalidOperationException(("Pluto's viewer is not at {0}; the viewer files are written" -f $index))) }
    $folder = [IO.Path]::GetDirectoryName($binFile)
    $binName = [IO.Path]::GetFileName($binFile); $scName = [IO.Path]::GetFileName($scFile)
    $why = ""
    try { Start-ViewListener } catch { $why = Innermost $_ }
    if (-not $script:served) {
        Say "view" ("The viewer cannot be served on this machine ({0}): {1}." -f $why, $(if ($NoOpen) { "open it as a file, " + $index } else { "it is opened as a file" })) "33"
        if (-not $NoOpen) {
            foreach ($target in @($index, $folder)) { try { Start-Process -FilePath $target } catch { Say "view" ("{0} did not open: open it yourself" -f $target) "33" } }
        }
        Say "view" ("In the viewer, Choose files... and pick {0} and {1} together, in the model's folder: {2}" -f $binName, $scName, $folder)
        Write-Step "3D viewer" $(if ($NoOpen) { "not served, and not opened (-NoOpen)" } else { "opened as a file: it cannot be served on this machine" }) "wait" @(
            $why, ("In the viewer, Choose files... and pick {0} and {1} together, in {2}" -f $binName, $scName, $folder))
        $script:viewJson = "{""served"":false,""url"":null,""why"":" + (Q $why) + ",""viewer"":" + (Q $index) + "}"
        return
    }
    $listener = $script:served
    try {
        # the viewer reads its address once (bin=model/<name>), then asks for that: the name is escaped for both
        $modelFiles = @{ ("/model/" + $binName) = $binFile; ("/model/" + $scName) = $scFile }
        $url = "http://localhost:{0}/index.html?bin=model/{1}&features=model/{2}" -f $script:servedPort, [Uri]::EscapeDataString([Uri]::EscapeDataString($binName)), [Uri]::EscapeDataString([Uri]::EscapeDataString($scName))
        # a workbook is followed while this serves: the viewer opens with Auto-reload on
        $follow = ($kind -eq "xlsx") -or [bool]$script:FollowFiles
        $followName = $(if ($script:FollowName) { $script:FollowName } else { [IO.Path]::GetFileName($inPath) })
        if ($follow) { $url += "&auto=1" }
        Say "view" ("Pluto's viewer with {0}: {1}" -f $binName, $url)
        if (-not $NoOpen) { try { Start-Process -FilePath $url } catch { Say "view" ("No browser opened ({0}): open the address above yourself." -f (Innermost $_)) "33" } }
        $window = $false
        try { $window = -not [Console]::IsInputRedirected } catch { }
        $limit = $ViewSeconds
        if ($limit -le 0 -and -not $window) { $limit = 60 }
        if ($limit -gt 0) { Say "view" ("This run serves it for {0} s, then stops." -f $limit) }
        else { Say "view" "This window serves it: press Enter here to stop. (The viewer keeps what it shows, and can no longer reload.)" }
        if ($follow -and $script:FollowFiles) { Say "view" ("It follows {0}: when one is saved again, the viewer shows the model a few seconds later." -f $followName) }
        elseif ($follow) { Say "view" ("It follows {0}: save the workbook, and the viewer shows the model as saved a few seconds later." -f [IO.Path]::GetFileName($inPath)) }
        Write-Step "3D viewer" $(if ($NoOpen) { "served, and nothing opened (-NoOpen): open its address in a browser" } else { "open in your browser, with {0}" -f $binName }) "ok" @(
            $url,
            $(if ($limit -gt 0) { "Served for {0} s, then it stops." -f $limit } else { "This window serves it: press Enter here to stop." }),
            $(if ($follow -and $script:FollowFiles) { "It follows {0}: when one is saved again, the viewer shows the model a few seconds later." -f $followName }
              elseif ($follow) { "It follows {0}: save the workbook, and the viewer shows the model a few seconds later." -f $followName } else { "" }))
        # (keys typed before this line are not an answer to it)
        if ($window) { try { while ([Console]::KeyAvailable) { $null = [Console]::ReadKey($true) } } catch { } }
        $clock = [Diagnostics.Stopwatch]::StartNew(); $answered = 0
        # the workbook as the model shown was built from; a state seen that differs, and since when (a save must hold
        # still before it is read: Excel writes the file in steps)
        $built = $script:builtFrom; $seen = $null; $seenAt = 0.0; $looked = 0.0; $updates = 0
        $next = $listener.GetContextAsync()
        while ($true) {
            $ready = $false
            try { $ready = $next.Wait(200) } catch { break }      # the listener ended
            if ($ready) { Answer-View $next.Result $viewerDir $modelFiles; $answered++; $next = $listener.GetContextAsync() }
            if ($limit -gt 0 -and $clock.Elapsed.TotalSeconds -ge $limit) { break }
            if ($follow -and ($clock.Elapsed.TotalSeconds - $looked) -ge 0.5) {
                $looked = $clock.Elapsed.TotalSeconds
                $state = Input-State
                if (-not $state -or $state -eq $built) { $seen = $null }
                elseif ($state -ne $seen) { $seen = $state; $seenAt = $looked }
                elseif (($looked - $seenAt) -ge 0.6) {
                    $built = $state; $seen = $null
                    Say "view" ("{0} -- {1} saved: the viewer's files are written again" -f [DateTime]::Now.ToString("HH:mm:ss"), $followName)
                    Start-Rebuild ("{0}  {1} saved" -f [DateTime]::Now.ToString("HH:mm:ss"), $followName) ", or the viewer's Checks"
                    Update-View
                    if ($script:viewBuilt) { $updates++ }
                }
            }
            if ($window) {
                $enter = $false
                try { while ([Console]::KeyAvailable) { if ([Console]::ReadKey($true).Key -eq [ConsoleKey]::Enter) { $enter = $true } } }
                catch { $window = $false; if ($limit -le 0) { $limit = [int]$clock.Elapsed.TotalSeconds + 60 } }      # no keys to read after all
                if ($enter) { break }
            }
        }
        Say "view" ("No longer served ({0} request{1} answered{2})." -f $answered, $(if ($answered -eq 1) { "" } else { "s" }), $(if ($updates -gt 0) { "; the viewer's files written again {0} time{1}" -f $updates, $(if ($updates -eq 1) { "" } else { "s" }) } else { "" }))
        # (the run's own closing block follows: a build made again closed in one line, this one in full)
        $script:Compact = $false
        Add-Tell ("The viewer is no longer served ({0} request{1} answered{2})." -f $answered, $(if ($answered -eq 1) { "" } else { "s" }), $(if ($updates -gt 0) { "; its files written again {0} time{1}" -f $updates, $(if ($updates -eq 1) { "" } else { "s" }) } else { "" }))
        $script:viewJson = "{""served"":true,""url"":" + (Q $url) + ",""port"":" + $script:servedPort + ",""requests"":" + $answered + ",""follows"":" + $(if ($follow) { "true" } else { "false" }) + ",""updates"":" + $updates + "}"
    } finally {
        try { $listener.Stop() } catch { }
        try { $listener.Close() } catch { }
        $script:served = $null
    }
}

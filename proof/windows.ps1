# PROOF ONLY: the Windows proof's steps after the setup (see .github/workflows/xplat-proof.yml).
# Every step records its output and exit code under out\ and goes on, so one run shows them all.
#   pwsh proof/windows.ps1 hello|uiprobe|final|wsl
param([string]$Step)
$ErrorActionPreference = 'Continue'
$W = $env:GITHUB_WORKSPACE
$OUT = Join-Path $W 'out'
New-Item -ItemType Directory -Force -Path "$OUT\shots", "$OUT\logs" | Out-Null

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class Win {
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f, int dx, int dy, uint d, UIntPtr e);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h, int x, int y, int w, int hh, bool repaint);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] public static extern bool SystemParametersInfo(uint a, uint b, IntPtr c, uint d);
    [DllImport("user32.dll")] public static extern bool SystemParametersInfo(uint a, uint b, out int c, uint d);
    public struct RECT { public int L, T, R, B; }
}
"@
[void][Win]::SetProcessDPIAware()
# The runner draws an outline while a window is dragged (SPI_GETDRAGFULLWINDOWS 0): turn on
# "Show window contents while dragging", as a desktop has it, so a drag resizes the window live.
$full = 0; [void][Win]::SystemParametersInfo(0x0026, 0, [ref]$full, 0)
if ($full -eq 0) { [void][Win]::SystemParametersInfo(0x0025, 1, [IntPtr]::Zero, 0x2) }
$full2 = 0; [void][Win]::SystemParametersInfo(0x0026, 0, [ref]$full2, 0)

function Shot([string]$name) {
    try {
        $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
        $bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
        $bmp.Save("$OUT\shots\$name.png", [System.Drawing.Imaging.ImageFormat]::Png)
        $g.Dispose(); $bmp.Dispose()
    } catch { "shot $name failed: $_" | Add-Content "$OUT\logs\shots.txt" }
}

function Note([string]$file, [string]$text) { $text | Add-Content "$OUT\logs\$file"; Write-Host $text }

function Start-Gui([string]$exe, [string[]]$argv, [string]$log, [string]$cwd = $W) {
    $p = Start-Process -FilePath $exe -WorkingDirectory $cwd -PassThru -RedirectStandardOutput "$OUT\logs\$log-out.txt" -RedirectStandardError "$OUT\logs\$log-err.txt"
    $null = $p.Handle
    $p
}

function Window-Of($p, [int]$waitS = 30) {
    for ($i = 0; $i -lt $waitS * 2; $i++) {
        $p.Refresh()
        if ($p.HasExited) { return [IntPtr]::Zero }
        if ($p.MainWindowHandle -ne [IntPtr]::Zero) { return $p.MainWindowHandle }
        Start-Sleep -Milliseconds 500
    }
    [IntPtr]::Zero
}

function Rect-Of([IntPtr]$h) { $r = New-Object Win+RECT; [void][Win]::GetWindowRect($h, [ref]$r); $r }

# Drags the window's bottom-right corner by (dx, dy) with the left button held, as a person would:
# Windows runs its modal size loop meanwhile (upstream #2074). Screenshots in the middle of it.
function Drag-Corner([IntPtr]$h, [int]$dx, [int]$dy, [string]$prefix) {
    [void][Win]::SetForegroundWindow($h); Start-Sleep -Milliseconds 300
    $r = Rect-Of $h
    $x = $r.R - 4; $y = $r.B - 4
    [void][Win]::SetCursorPos($x, $y); Start-Sleep -Milliseconds 200
    [Win]::mouse_event(0x0002, 0, 0, 0, [UIntPtr]::Zero)   # left down
    Start-Sleep -Milliseconds 200
    $steps = 30
    for ($i = 1; $i -le $steps; $i++) {
        [void][Win]::SetCursorPos($x + [int]($dx * $i / $steps), $y + [int]($dy * $i / $steps))
        [Win]::mouse_event(0x0001, 0, 0, 0, [UIntPtr]::Zero) # a move event as well
        Start-Sleep -Milliseconds 60
        if ($i -eq [int]($steps / 2)) { Shot "$prefix-drag-mid" }
    }
    Start-Sleep -Milliseconds 800
    Shot "$prefix-drag-held"
    [Win]::mouse_event(0x0004, 0, 0, 0, [UIntPtr]::Zero)   # left up
    Start-Sleep -Milliseconds 1500
    Shot "$prefix-drag-released"
    $r2 = Rect-Of $h
    "rect before $($r.L),$($r.T),$($r.R),$($r.B) after $($r2.L),$($r2.T),$($r2.R),$($r2.B)"
}

function Close-Gui($p, [string]$log) {
    if ($p.HasExited) { Note "$log-exit.txt" "already exited: $($p.ExitCode)"; return }
    [void]$p.CloseMainWindow()
    if (-not $p.WaitForExit(15000)) { Note "$log-exit.txt" "did not close in 15 s; killed"; $p.Kill(); [void]$p.WaitForExit(5000) }
    Note "$log-exit.txt" "exit $($p.ExitCode)"
}

$scr = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
Note "screen.txt" "drag full windows $full -> $full2; screen $($scr.Width)x$($scr.Height); session $([System.Diagnostics.Process]::GetCurrentProcess().SessionId); interactive $([Environment]::UserInteractive)"

switch ($Step) {
'hello' {
    Push-Location "$W\proof\hello"
    & blood build hello.main -o "$OUT\hello.exe" *> "$OUT\logs\hello-build.txt"; Note "hello-build.txt" "build exit $LASTEXITCODE"
    $env:XPLAT_TMP = $env:RUNNER_TEMP -replace '\\', '/'
    & "$OUT\hello.exe" *> "$OUT\logs\hello-run.txt"; Note "hello-run.txt" "exit $LASTEXITCODE"
    Pop-Location
    Get-Content "$OUT\logs\hello-build.txt", "$OUT\logs\hello-run.txt"
}
'uiprobe' {
    Push-Location "$W\proof\uiprobe"
    & blood pkg fetch *> "$OUT\logs\uiprobe-fetch.txt"; Note "uiprobe-fetch.txt" "fetch exit $LASTEXITCODE"
    & blood build uiprobe.main -o "$OUT\uiprobe.exe" *> "$OUT\logs\uiprobe-build.txt"; Note "uiprobe-build.txt" "build exit $LASTEXITCODE"
    Pop-Location
    Get-Content "$OUT\logs\uiprobe-build.txt" | Select-Object -Last 30
    if (-not (Test-Path "$OUT\uiprobe.exe")) { break }
    Shot "win-desktop-before"
    $p = Start-Gui "$OUT\uiprobe.exe" @() "uiprobe"
    $h = Window-Of $p
    Note "uiprobe-steps.txt" "window handle $h exited $($p.HasExited)"
    Start-Sleep -Seconds 6
    Shot "win-uiprobe"
    if ($h -ne [IntPtr]::Zero) {
        Note "uiprobe-steps.txt" (Drag-Corner $h 340 -260 "win-uiprobe")
        # A resize without the modal loop, for comparison.
        [void][Win]::MoveWindow($h, 40, 20, 420, 740, $true); Start-Sleep -Milliseconds 400; Shot "win-uiprobe-move-0.4s"; Start-Sleep -Seconds 2; Shot "win-uiprobe-move"
    }
    Close-Gui $p "uiprobe"
    Get-Content "$OUT\logs\uiprobe-*.txt"
    # Once more with the software adapter forced, as ui's own CI runs it.
    $env:BLOOD_UI_FORCE_WARP = '1'
    $p = Start-Gui "$OUT\uiprobe.exe" @() "uiprobe-warp"
    $h = Window-Of $p
    Start-Sleep -Seconds 6
    Shot "win-uiprobe-warp"
    Close-Gui $p "uiprobe-warp"
    Remove-Item Env:BLOOD_UI_FORCE_WARP
}
'final' {
    Push-Location $W
    & blood pkg fetch *> "$OUT\logs\final-fetch.txt"; Note "final-fetch.txt" "fetch exit $LASTEXITCODE"
    & blood build final.main -o "$W\final.exe" *> "$OUT\logs\final-build.txt"; Note "final-build.txt" "build exit $LASTEXITCODE"
    Get-Content "$OUT\logs\final-build.txt" | Select-Object -Last 40
    if (-not (Test-Path "$W\final.exe")) { Pop-Location; break }
    $FH = "C:\fhome"
    New-Item -ItemType Directory -Force -Path "$FH\proj", "$FH\.final" | Out-Null
    $env:HOME = $FH -replace '\\', '/'
    $env:FINAL_DEBUG = '1'; $env:FINAL_FRAMES = '1'; $env:FINAL_THEME = 'dark'
    function Inject([string[]]$lines) { [System.IO.File]::WriteAllText("$FH\.final\inject", (($lines -join "`n") + "`n")) }
    # Final's folder() and is_folder() read $PWD and take only paths starting with "/" (a Final
    # defect off POSIX, run 51788369095: "there is no command or folder C:/fhome/proj"), and its
    # fonts are found from the working directory since resources_dir() cuts at "/" only.
    $env:PWD = 'C:/fhome/proj'
    $p = Start-Gui "$W\final.exe" @() "final"
    $h = Window-Of $p 40
    Note "final-steps.txt" "window handle $h exited $($p.HasExited)"
    Start-Sleep -Seconds 10
    Shot "win-final-first"
    Inject @("new"); Start-Sleep -Seconds 3; Shot "win-final-new"
    Inject @("models"); Start-Sleep -Seconds 2; Shot "win-final-models"
    Inject @("key escape"); Start-Sleep -Seconds 1
    Inject @("gallery"); Start-Sleep -Seconds 4; Shot "win-final-gallery"
    Inject @("move 500 400", "wheel -1500"); Start-Sleep -Seconds 2; Shot "win-final-gallery-2"
    Inject @("gallery"); Start-Sleep -Seconds 1
    if ($h -ne [IntPtr]::Zero) { Note "final-steps.txt" (Drag-Corner $h -260 -160 "win-final") }
    Start-Sleep -Seconds 2
    Close-Gui $p "final"
    Copy-Item "$FH\.final\frames" "$OUT\logs\final-home-frames.txt" -ErrorAction SilentlyContinue
    Copy-Item "$FH\.final\server.log" "$OUT\logs\final-home-server.log.txt" -ErrorAction SilentlyContinue
    Get-ChildItem -Force -Recurse $FH | Out-File "$OUT\logs\final-home-ls.txt"
    Get-Content "$OUT\logs\final-*.txt" -ErrorAction SilentlyContinue | Select-Object -First 200
    Pop-Location
}
'wsl' {
    # Only what costs nothing: is WSL there, and does it have a distribution.
    $wsl = Get-Command wsl.exe -ErrorAction SilentlyContinue
    Note "wsl.txt" "wsl.exe: $($wsl.Source)"
    if ($wsl) {
        $o = & wsl.exe --status 2>&1 | Out-String; Note "wsl.txt" "--status (exit $LASTEXITCODE): $($o -replace "`0", '')"
        $o = & wsl.exe -l -q 2>&1 | Out-String; Note "wsl.txt" "-l -q (exit $LASTEXITCODE): $($o -replace "`0", '')"
    }
}
}
exit 0

# Final's own Windows installer, run, opened and updated on a machine that has nothing of Final's, of a runner alone: it
# installs for whoever runs it and ends by removing it.
#
#   powershell -ExecutionPolicy Bypass -File release/windows_proof.ps1 <dist> <later dist> <folder for pictures>
#
# Both are `marrow build`'s, of one key made for this and of the address http://127.0.0.1:8123/ (`gate.yml` makes them), the
# second with a later --build-number. A scratch HOME, and no agent of any kind.
param([string] $one, [string] $two, [string] $pictures)
$ErrorActionPreference = 'Stop'
$scratch = Join-Path ([IO.Path]::GetTempPath()) "final-proof-$PID"
New-Item -ItemType Directory -Force $pictures, "$scratch\.final", "$scratch\project" | Out-Null
$env:HOME = (Get-Item $scratch).FullName.Replace('\', '/'); $env:FINAL_DEBUG = '1'; $env:FINAL_TERMINAL = 'none'; $env:FINAL_TRASH = ''
$place = "$env:LOCALAPPDATA\Programs\Final"; $exe = "$place\current\final.exe"
function Windows-Of { , @(Get-Process final -ErrorAction Ignore | Where-Object { $_.Path -eq $exe -and $_.MainWindowHandle -ne 0 }) }
function Servers { , @(Get-CimInstance Win32_Process -Filter "Name='final.exe'" | Where-Object { $_.CommandLine -like '*--serve*' }) }
function Build-Of { (Get-Content "$place\current\about.json" -Raw | ConvertFrom-Json).build }
function Say([string] $word) { Set-Content "$scratch\.final\inject.new" $word; Move-Item -Force "$scratch\.final\inject.new" "$scratch\.final\inject" }
function Picture([string] $name) {
  Add-Type -AssemblyName System.Windows.Forms, System.Drawing
  $b = [Windows.Forms.Screen]::PrimaryScreen.Bounds; $p = New-Object Drawing.Bitmap $b.Width, $b.Height
  [Drawing.Graphics]::FromImage($p).CopyFromScreen($b.Location, [Drawing.Point]::Empty, $b.Size); $p.Save((Join-Path $pictures "$name.png"))
}
function Fail([string] $what) { Picture 'failed'; Get-Content "$scratch\.final\server.log" -ErrorAction Ignore; Get-CimInstance Win32_Process -Filter "Name='final.exe'" | ForEach-Object { $_.CommandLine }; throw "does not hold: $what" }
function Until([string] $what, [scriptblock] $is, [int] $seconds = 60) {
  foreach ($i in 1..($seconds * 2)) { if (& $is) { "  $what"; return }; Start-Sleep -Milliseconds 500 }
  Fail $what
}

'the installer'
$r = Start-Process (Get-Item "$one\*.exe").FullName -ArgumentList '/S' -Wait -PassThru
if ($r.ExitCode -ne 0 -or -not (Test-Path $exe)) { Fail "it installs ($($r.ExitCode))" }
$was = Build-Of; "  it installs for the person alone, build $was"
if (-not (Get-ChildItem "$env:APPDATA\Microsoft\Windows\Start Menu" -Recurse -Filter 'Final.lnk')) { Fail 'it is in the Start menu' }
Start-Process $exe -WorkingDirectory "$scratch\project"
Until 'its window opens' { (Windows-Of).Count -eq 1 }
Until 'one server runs, from the person''s own folder' { (Servers).Count -eq 1 -and (Servers)[0].CommandLine -like '*.final*bin*' -and (Test-Path "$scratch\.final\final.db") } 30
Start-Sleep 3; Picture 'installed'
$server = (Servers)[0].ProcessId
[void] (Windows-Of)[0].CloseMainWindow()
Until 'the window closes' { (Windows-Of).Count -eq 0 } 20
if ((Servers).ProcessId -ne $server) { Fail 'the server outlives the window' }; '  the server outlives the window'
$said = & "$scratch\.local\bin\final.exe" projects 2>&1 | Out-String
if ($LASTEXITCODE -ne 0) { Fail "the command answers: $said" }; '  the command answers'

'its update'
$feed = Start-Process python -ArgumentList '-m', 'http.server', '8123', '--bind', '127.0.0.1' -WorkingDirectory $two -PassThru -WindowStyle Hidden -RedirectStandardError "$scratch\feed.log"
Start-Process $exe -WorkingDirectory "$scratch\project"
Until 'its window opens' { (Windows-Of).Count -eq 1 }
Until 'it joins the server that runs' { (Servers).Count -eq 1 -and (Servers)[0].ProcessId -eq $server } 20
Say 'updates'
Until 'it finds and fetches the later one' { Select-String -Path "$scratch\feed.log" -Pattern '\.zip' -Quiet } 90
Start-Sleep 10; Picture 'ready'
Say 'updatenow'
Until 'the later one stands in its place' { (Build-Of) -ne $was } 90
Until 'it opens again' { (Windows-Of).Count -eq 1 } 90
Until 'one server runs' { (Servers).Count -eq 1 }
Start-Sleep 3; Picture 'updated'
$feed.Kill()

'its removal'
[void] (Windows-Of)[0].CloseMainWindow()
Until 'the window closes' { (Windows-Of).Count -eq 0 } 20
Servers | ForEach-Object { Stop-Process -Force -Id $_.ProcessId }
Start-Process "$place\uninstall.exe" -ArgumentList '/S' -Wait
Until 'it is gone' { -not (Test-Path $exe) } 30
'proof: Final installs, opens, updates itself and goes on Windows'

# What an app in Blood with a window is built with on the Windows machine of a CI, x64: the version of Blood asked for, clang, and
# Visual Studio's C tools, which have to be there: a developer prompt's variables are looked up and left for the steps after.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File install-windows.ps1 -Version 0.0.30
#
# What is found goes into the files that GITHUB_PATH and GITHUB_ENV name, as GitHub has it. For another CI, name two of your own.
param([Parameter(Mandatory)][string] $Version)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
if ($Version -notmatch '^\d{1,6}(\.\d{1,6}){2}$') { throw "$Version is no version of Blood" }
if (-not $env:GITHUB_PATH -or -not $env:GITHUB_ENV) { throw 'GITHUB_PATH and GITHUB_ENV name the files that take what is found' }
# Begun from a newer PowerShell it is told of that one's modules, and then finds not even its own Get-FileHash.
$env:PSModulePath = "$PSHOME\Modules"
# Windows PowerShell begins with a TLS that servers no longer speak.
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$to = Join-Path $env:LOCALAPPDATA "blood-$Version"
New-Item -ItemType Directory -Force $to | Out-Null
function Add-Line([string] $File, [string] $Line) { [IO.File]::AppendAllText($File, "$Line`n") }
function Get-File([string] $From, [string] $Name, [string] $Sum) {
  $file = Join-Path $to $Name
  foreach ($try in 1..3) {
    try { Invoke-WebRequest -UseBasicParsing -Uri "$From/$Name" -OutFile $file; break } catch { if ($try -eq 3) { throw }; Start-Sleep 5 }
  }
  if ($Sum -and (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $Sum) { Remove-Item $file; throw "$Name is not the file that is known by its SHA-256" }
  $file
}

# Blood, held to the sums of its own release.
$from = "https://github.com/anomalyco/blood/releases/download/v$Version"
$name = "blood-$Version-windows-x86_64.zip"
$sums = @(Get-Content (Get-File $from 'SHA256SUMS.txt' '') | Where-Object { $_ -match "^[0-9a-f]{64} [ *]$([regex]::Escape($name))$" })
if ($sums.Count -ne 1) { throw "Blood $Version has no $name in its sums" }
Expand-Archive -LiteralPath (Get-File $from $name $sums[0].Substring(0, 64)) -DestinationPath (Join-Path $to 'got') -Force
$blood = Get-ChildItem (Join-Path $to 'got') -Recurse -Filter blood.exe | Select-Object -First 1
& $blood.FullName --version
if ($LASTEXITCODE) { throw "Blood $Version does not start here" }
Add-Line $env:GITHUB_PATH $blood.DirectoryName

# clang and its linker: the machine's own from 19 on, else LLVM's own installer.
$own = (Get-Command clang, lld-link -ErrorAction SilentlyContinue).Count -eq 2 -and ((& clang --version | Select-Object -First 1) -match 'version (\d+)') -and [int] $Matches[1] -ge 19
if (-not $own) {
  $llvm = Get-File 'https://github.com/llvm/llvm-project/releases/download/llvmorg-19.1.7' 'LLVM-19.1.7-win64.exe' 'f19ae5bc4823ac69ec01dc2ded503ec80a04ad2208dda1595d1f0413c148ef90'
  $done = Start-Process $llvm -ArgumentList '/S', "/D=$to\llvm" -Wait -PassThru
  if ($done.ExitCode) { throw "LLVM's installer ended with $($done.ExitCode)" }
  Add-Line $env:GITHUB_PATH "$to\llvm\bin"
}

# mkdir, cp and the rest, which marrow's steps are: Git for Windows has them, off the PATH.
$git = Get-Command git -ErrorAction SilentlyContinue
if (-not $git) { throw 'Git for Windows is not here' }
if (-not (Get-Command cygpath -ErrorAction SilentlyContinue)) {
  $tools = @('..\usr\bin', '..\..\usr\bin') | ForEach-Object { Join-Path (Split-Path $git.Source) $_ } | Where-Object { Test-Path (Join-Path $_ 'cygpath.exe') } | Select-Object -First 1
  if (-not $tools) { $tools = "$env:ProgramFiles\Git\usr\bin" }
  if (-not (Test-Path (Join-Path $tools 'cygpath.exe'))) { throw 'this git is not the whole Git for Windows: it has no usr\bin' }
  Add-Line $env:GITHUB_PATH ([IO.Path]::GetFullPath($tools))
}

# What a developer prompt of Visual Studio has more than this one.
$where = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = if (Test-Path $where) { & $where -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath }
if (-not $vs) { throw 'Visual Studio, or its Build Tools, with C++ is not on this machine' }
$before = @{}
Get-ChildItem env: | ForEach-Object { $before[$_.Name] = $_.Value }
$said = & "$env:SystemRoot\System32\cmd.exe" /s /c "`"$vs\VC\Auxiliary\Build\vcvars64.bat`" >nul && set"
if (-not ($said -match '^VCToolsRedistDir=')) { throw 'Visual Studio is here without its C runtime to give along' }
foreach ($line in $said) {
  $key, $value = $line -split '=', 2
  if ($value -and $before[$key] -ne $value -and $key -notin 'PATH', 'PROMPT') { Add-Line $env:GITHUB_ENV "$key=$value" }
}
'ready: ./marrow doctor'

# launcher/build.ps1
# Build "Valorant Optimizer.exe" tu launcher\Launcher.cs bang csc.exe cua .NET Framework 4.x.
# Chay: powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\launcher\build.ps1
param([string]$OutFile = "")

$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $PSCommandPath
$root = Split-Path -Parent $here
if ([string]::IsNullOrWhiteSpace($OutFile)) { $OutFile = Join-Path $root 'Valorant Optimizer.exe' }

$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
if (-not (Test-Path $csc)) { throw 'Khong tim thay csc.exe (can .NET Framework 4.x).' }

$src  = Join-Path $here 'Launcher.cs'
$icon = Join-Path $root 'assets\app.ico'

$cscArgs = @(
    '/nologo',
    '/target:winexe',
    '/platform:anycpu',
    '/optimize+',
    '/codepage:65001',
    ('/out:' + $OutFile),
    ('/win32icon:' + $icon),
    '/reference:System.dll',
    '/reference:System.Core.dll',
    '/reference:System.Windows.Forms.dll',
    '/reference:System.IO.Compression.dll',
    '/reference:System.IO.Compression.FileSystem.dll',
    $src
)

& $csc @cscArgs
if ($LASTEXITCODE -ne 0) { throw "csc.exe that bai (exit $LASTEXITCODE)." }
$f = Get-Item $OutFile
Write-Host ("[OK] Da build: {0} ({1} bytes)" -f $f.FullName, $f.Length)
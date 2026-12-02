$ErrorActionPreference = 'Stop'
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$vsRoot = & $vswhere -latest -products Microsoft.VisualStudio.Product.BuildTools -version '[17.0,18.0)' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $vsRoot) { throw 'VS 2022 MSVC x64 Build Tools was not found.' }

$qmake = 'C:/Qt/6.8.3/msvc2022_64/bin/qmake.exe'
$deploy = 'C:/Qt/6.8.3/msvc2022_64/bin/windeployqt.exe'
$source = Join-Path $PSScriptRoot 'capture_control.pro'
$output = Join-Path $PSScriptRoot 'build-msvc64'
$vcvars = Join-Path $vsRoot 'VC/Auxiliary/Build/vcvars64.bat'
$qtBin = Split-Path -Parent $qmake
New-Item -ItemType Directory -Force -Path $output | Out-Null

$commands = @(
    '@echo off'
    "call ""$vcvars"""
    'if errorlevel 1 exit /b 1'
    "set ""PATH=$qtBin;%PATH%"""
    """$qmake"" ""$source"" -spec win32-msvc CONFIG+=release CONFIG-=debug"
    'if errorlevel 1 exit /b 1'
    'nmake /nologo'
    'if errorlevel 1 exit /b 1'
    """$deploy"" --release --no-translations --no-compiler-runtime release\capture_control.exe"
    'exit /b %ERRORLEVEL%'
)
$batch = Join-Path $output 'build.cmd'
Set-Content -LiteralPath $batch -Value $commands -Encoding ascii

Push-Location -LiteralPath $output
try {
    & cmd.exe /d /c $batch 2>&1 | Tee-Object -FilePath 'build.log'
    if ($LASTEXITCODE -ne 0) { throw "Build failed, exit code $LASTEXITCODE." }
} finally {
    Pop-Location
}
Get-Item -LiteralPath (Join-Path $output 'release/capture_control.exe') |
    Format-List FullName, Length, LastWriteTime

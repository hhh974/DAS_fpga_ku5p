$ErrorActionPreference = 'Stop'
$vswhere = Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Microsoft Visual Studio/Installer/vswhere.exe'
$vsRoot = & $vswhere -latest -products Microsoft.VisualStudio.Product.BuildTools -version '[17.0,18.0)' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $vsRoot) { throw 'VS 2022 MSVC x64 Build Tools was not found.' }
$qtBin = 'C:/Qt/6.8.3/msvc2022_64/bin'
$out = Join-Path $PSScriptRoot 'build-msvc64'
New-Item -ItemType Directory -Force -Path $out | Out-Null
$batch = Join-Path $out 'run.cmd'
$commands = @(
    '@echo off'
    "call ""$(Join-Path $vsRoot 'VC/Auxiliary/Build/vcvars64.bat')"""
    'if errorlevel 1 exit /b 1'
    "set ""PATH=$qtBin;%PATH%"""
    """$qtBin/qmake.exe"" ""$(Join-Path $PSScriptRoot 'pipeline_tests.pro')"" -spec win32-msvc CONFIG+=release CONFIG-=debug"
    'if errorlevel 1 exit /b 1'
    'nmake /nologo'
    'if errorlevel 1 exit /b 1'
    'release\pipeline_tests.exe'
    'exit /b %ERRORLEVEL%'
)
Set-Content -LiteralPath $batch -Value $commands -Encoding ascii
Push-Location -LiteralPath $out
try {
    & cmd.exe /d /c $batch 2>&1 | Tee-Object -FilePath 'test.log'
    if ($LASTEXITCODE -ne 0) { throw "Tests failed, exit code $LASTEXITCODE." }
} finally { Pop-Location }

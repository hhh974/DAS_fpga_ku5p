param([switch]$Rebuild)

$ErrorActionPreference = 'Stop'
$qtBin = 'C:/Qt/6.8.3/msvc2022_64/bin'
$exe = Join-Path $PSScriptRoot 'build-msvc64/release/capture_control.exe'
$sources = @(Get-ChildItem -LiteralPath $PSScriptRoot -File |
    Where-Object Extension -in @('.cpp', '.h', '.pro'))
$newerSource = $sources | Where-Object {
    -not (Test-Path -LiteralPath $exe) -or $_.LastWriteTime -gt (Get-Item -LiteralPath $exe).LastWriteTime
}
if ($Rebuild -or -not (Test-Path -LiteralPath $exe) -or $newerSource) {
    & (Join-Path $PSScriptRoot 'build.ps1')
}

$vswhere = Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Microsoft Visual Studio/Installer/vswhere.exe'
$vsRoot = & $vswhere -latest -products Microsoft.VisualStudio.Product.BuildTools -version '[17.0,18.0)' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $vsRoot) { throw 'VS 2022 Build Tools was not found.' }
$redistRoot = Join-Path $vsRoot 'VC/Redist/MSVC'
$crt = Get-ChildItem -LiteralPath $redistRoot -Directory |
    Where-Object { $_.Name -match '^\d+\.\d+\.\d+$' } |
    Sort-Object { [version]$_.Name } -Descending |
    ForEach-Object { Join-Path $_.FullName 'x64/Microsoft.VC143.CRT' } |
    Where-Object { Test-Path -LiteralPath $_ } |
    Select-Object -First 1
if (-not $crt) { throw 'MSVC x64 redistributable DLL directory was not found.' }

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$packages = Join-Path $PSScriptRoot 'packages'
$runtime = Join-Path $packages "H7_CaptureControl_Win64_$stamp"
$source = Join-Path $packages "H7_CaptureControl_Source_$stamp"
if ((Test-Path -LiteralPath $runtime) -or (Test-Path -LiteralPath $source)) {
    throw 'Package directory already exists. Run the command again with a new timestamp.'
}
New-Item -ItemType Directory -Force -Path $packages | Out-Null
New-Item -ItemType Directory -Path $runtime, $source | Out-Null
$runtimeExe = Join-Path $runtime 'capture_control.exe'
Copy-Item -LiteralPath $exe -Destination $runtimeExe

# 只部署运行时依赖，发布目录中不混入 .obj、Makefile 等中间文件。
$previousPath = $env:PATH
try {
    $sdkRoot = Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Windows Kits/10/bin'
    $sdkBin = Get-ChildItem -LiteralPath $sdkRoot -Directory |
        Where-Object { $_.Name -match '^10\.\d+\.\d+\.\d+$' } |
        Sort-Object { [version]$_.Name } -Descending |
        ForEach-Object { Join-Path $_.FullName 'x64' } |
        Where-Object { Test-Path -LiteralPath (Join-Path $_ 'dxcompiler.dll') } |
        Select-Object -First 1
    $env:PATH = "$qtBin;$sdkBin;$previousPath"
    & (Join-Path $qtBin 'windeployqt.exe') --release --no-translations --no-compiler-runtime $runtimeExe
    if ($LASTEXITCODE -ne 0) { throw "windeployqt failed: $LASTEXITCODE" }
} finally {
    $env:PATH = $previousPath
}
Get-ChildItem -LiteralPath $crt -File -Filter '*.dll' |
    Copy-Item -Destination $runtime
Set-Content -LiteralPath (Join-Path $runtime 'qt.conf') -Encoding ascii -Value @(
    '[Paths]', 'Prefix=.', 'Plugins=.'
)

$instructions = @'
KU5P 采集上位机 / Windows x64

运行
解压整个文件夹，双击 capture_control.exe。请保持 DLL 和子目录与程序一起。
运行包包含 Qt 6.8.3 和 MSVC x64 运行库，可在 Windows 10/11 x64 上使用。

采集
点击“开始采集”，选择一个新的 .bin 文件。
数据模式默认为“幅度 / 相位”，可选择“原始 CHA（int16）”。
窗口样点数默认为 5000 点（10 µs），可设置为 8～251200 点，必须是 8 的倍数。
触发延迟默认为 0，每单位 4 ns，支持 0～4294967295 个周期。
开始前软件依次写 user BAR 的 0x08、0x0C、0x14，读回确认后再向 0x00 写 1；采集中参数锁定。
命令序号增加不代表窗口配置完成，软件等待 ADC 活动/武装状态及新帧长度后才确认运行。
START 后等待外部同步触发。幅相每点保存 16 位幅度和 16 位相位，共 4 字节。
原始 CHA 将 14 位补码符号扩展为小端 int16，每点保存 2 字节。
原始模式默认 5000 点：DMA 每帧读 10016 字节槽，写盘线程去除末尾 16 字节零，文件每帧为 10000 字节。
写盘线程按批量就地压紧后写文件，不把每帧拆成单独的文件写入；DMA 读取地址仍按完整 DDR 槽跨度前进。
两种文件均无帧头。原始模式文件不包含 DDR 尾部填充，帧边界由本次窗口样点数确定。
主机接收缓冲默认为 4096 MiB，DMA 批量上限可选择 4 或 8 MiB。
批量按完整帧合并并在 DDR 环尾拆分，实际请求长度可以略小于所选上限。
点击“结束采集”后，等待 FPGA 收尾、DMA 读取和写盘完成。
写入中的文件扩展名为 .partial，正常完成后重命名为目标 .bin，并生成 .json 采集记录。
JSON 的 dataMode/protocolVersion 标记数据格式；frameBytes/fileFrameBytes 是文件每帧字节数，
ddrSlotBytes/blockBytes 是 DDR 槽跨度，paddingBytesPerSlot 是每槽去除的字节数。
receivedBytes/savedBytes 统计有效数据，dmaBytes 统计包含填充的 C2H 字节。
原始 int16 解码时直接按 N 个样点分帧；有效样点数不能从 DDR 槽跨度反推。
若主机缓冲耗尽，软件会发送 STOP 并继续排空完整数据。

硬件连接
目标机采集需要已连接的 KU5P 设备和匹配的 XDMA Windows 驱动。
支持设备 ID 10EE:9038 / 10EE:9034，使用 user、c2h_0、h2c_0 节点。
需要当前支持 0x14 DATA_MODE 的外部触发窗口固件：幅相状态协议为 2，原始为 3。
软件核对版本、flags.bit14、槽跨度及已发布帧数；旧固定块固件或不含模式寄存器的旧 bit 不能使用本版本。
本运行包不包含 XDMA 驱动，启动界面本身无需连接设备。

验证范围
可运行源码包中的 tests/run-tests.ps1 验证模拟寄存器、窗口协议和写盘流程。
真实采集吞吐和完整硬件链路仍需在目标机验证。

协议限制
本进程能处理 32 位块计数回卷，并在正常停启之间保留扩展游标。
新进程启动采集前须复位 FPGA 采集链。邮箱只有低32位，非初始游标会被拒绝，避免猜测高位导致错址读取。
STOP/START 不清零累计游标；同一进程内可以正常停启和处理计数回卷。
改变窗口长度或数据模式前必须读完旧帧并完成 ACK；同一进程若有遗留帧，先用原模式和原样点数读取。
同长度恢复时，JSON 的 pendingFramesAtStart 表示遗留帧数量，新延迟仅适用于新采集帧。
原始模式绕过算法流水线，相同触发延迟不保证和幅相模式对应同一个 ADC 输入时刻。

Qt 发布工具说明
https://doc.qt.io/qt-6.8/windows-deployment.html
'@
Set-Content -LiteralPath (Join-Path $runtime '使用说明.txt') -Encoding utf8 -Value $instructions

$sourceFiles = @(
    'capture_control.pro', 'main.cpp',
    'capture_window.cpp', 'capture_window.h',
    'capture_pipeline.cpp', 'capture_pipeline.h',
    'capture_protocol.cpp', 'capture_protocol.h',
    'xdma_user.cpp', 'xdma_user.h',
    'build.ps1', 'package.ps1'
)
foreach ($name in $sourceFiles) {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination $source
}
$testSource = Join-Path $source 'tests'
New-Item -ItemType Directory -Path $testSource | Out-Null
foreach ($name in @('pipeline_tests.cpp', 'pipeline_tests.pro', 'run-tests.ps1')) {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot "tests/$name") -Destination $testSource
}
Set-Content -LiteralPath (Join-Path $source '编译与打包.txt') -Encoding utf8 -Value @'
开发环境
Qt 6.8.3 MSVC 2022 64-bit、Qt Creator、VS 2022 Build Tools（C++ x64 + Windows SDK）。

打开工程
Qt Creator 打开 capture_control.pro，选择 MSVC 2022 64-bit Kit。

命令行
在本目录运行 PowerShell 命令。
.\build.ps1             编译 Release x64
.\tests\run-tests.ps1   运行无硬件回归
.\package.ps1          打包当前 Release，源码更新时自动编译
.\package.ps1 -Rebuild  重新编译后打包

Qt 安装位置
build.ps1、package.ps1 和 tests/run-tests.ps1 默认使用 C:/Qt/6.8.3/msvc2022_64。
若安装位置不同，修改脚本中的 qtBin / qmake / deploy 路径。
产物输出到 packages 目录，源码包包含源码与脚本，运行包包含 EXE、Qt 插件和 MSVC DLL。
'@

foreach ($required in @(
    'capture_control.exe', 'Qt6Core.dll', 'Qt6Gui.dll', 'Qt6Widgets.dll',
    'platforms/qwindows.dll', 'msvcp140.dll', 'msvcp140_1.dll', 'msvcp140_2.dll',
    'vcruntime140.dll', 'vcruntime140_1.dll'
)) {
    if (-not (Test-Path -LiteralPath (Join-Path $runtime $required))) {
        throw "Required runtime dependency is missing: $required"
    }
}

Compress-Archive -LiteralPath $runtime -DestinationPath "$runtime.zip" -CompressionLevel Optimal
Compress-Archive -LiteralPath $source -DestinationPath "$source.zip" -CompressionLevel Optimal
Get-Item -LiteralPath "$runtime.zip", "$source.zip" |
    Select-Object FullName, Length

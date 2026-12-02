$ErrorActionPreference = 'Stop'
$buildRoot = (Resolve-Path -LiteralPath 'D:/vbuild/H7_20261203_cdc').Path
$runRoot = (Resolve-Path -LiteralPath (Join-Path $buildRoot 'project_1.runs')).Path
$backupRoot = [IO.Path]::GetFullPath((Join-Path $buildRoot 'copied_run_state_backup'))
if (-not $backupRoot.StartsWith($buildRoot + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Backup path escapes build root.' }
if (Test-Path -LiteralPath $backupRoot) { throw 'Run-state backup already exists.' }
if (@(Get-CimInstance Win32_Process | Where-Object { $_.Name -eq 'vivado.exe' }).Count -ne 0) { throw 'A Vivado process is still running; refusing state reset.' }
$moves = foreach ($runName in @('synth_1', 'impl_1', '.jobs')) {
    $sourcePath = (Resolve-Path -LiteralPath (Join-Path $runRoot $runName)).Path
    $targetPath = [IO.Path]::GetFullPath((Join-Path $backupRoot $runName))
    if (-not $sourcePath.StartsWith($runRoot + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Source path escapes run root.' }
    if (-not $targetPath.StartsWith($backupRoot + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Target path escapes backup root.' }
    [PSCustomObject]@{Source=$sourcePath;Target=$targetPath}
}
$moves | ConvertTo-Json | Set-Content -LiteralPath 'D:/vivado_project/H7_KU5P/_report/b5/run_state_moves.json' -Encoding UTF8
New-Item -ItemType Directory -Path $backupRoot | Out-Null
foreach ($move in $moves) { Move-Item -LiteralPath $move.Source -Destination $move.Target }
Write-Output 'Moved only copied top/implementation/job state into a verified local backup; completed IP runs retained.'

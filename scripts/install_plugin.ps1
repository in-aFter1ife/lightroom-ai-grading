# 将 AntigravityLR.lrplugin 安装/同步到 Lightroom Classic 自动加载目录
$ErrorActionPreference = "Stop"

$skillRoot = Split-Path -Parent $PSScriptRoot
$src = Join-Path $skillRoot "plugin\AntigravityLR.lrplugin"
$modulesDir = Join-Path $env:APPDATA "Adobe\Lightroom\Modules"
$dst = Join-Path $modulesDir "AntigravityLR.lrplugin"
$bridgeDir = Join-Path $env:LOCALAPPDATA "AntigravityLR"

if (-not (Test-Path $src)) {
    Write-Error "未找到插件源码目录: $src"
}

if (-not (Test-Path $modulesDir)) {
    New-Item -ItemType Directory -Path $modulesDir -Force | Out-Null
}
if (-not (Test-Path $bridgeDir)) {
    New-Item -ItemType Directory -Path $bridgeDir -Force | Out-Null
}

if (Test-Path $dst) {
    Remove-Item -Path $dst -Recurse -Force
}

Copy-Item -Path $src -Destination $dst -Recurse -Force

Write-Host "插件已安装到: $dst" -ForegroundColor Green
Write-Host "本地通信目录: $bridgeDir" -ForegroundColor Cyan
Write-Host "提示：重启 Lightroom Classic 后插件会自动启用；若 Lightroom 已打开，可在「文件 → 增效工具管理器」中点击重新载入。" -ForegroundColor Yellow

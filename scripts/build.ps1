# scripts/build.ps1 —— Brew-Lab Windows 构建入口（Hugo only）
#
# 知识库 / Quartz 已迁到 Blog/Cheese-Lib，这里只构建博客。
param()

$ErrorActionPreference = "Stop"
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}

$Root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
Set-Location $Root

$HugoExe = "C:\Users\Windows\hugo\hugo.exe"
if (-not (Test-Path $HugoExe)) { $HugoExe = "hugo" }

Write-Host "== Hugo =="
& $HugoExe --source $Root --destination public --minify
if ($LASTEXITCODE -ne 0) { throw "hugo 构建失败(退出码 $LASTEXITCODE)" }

Write-Host "== 完成 =="

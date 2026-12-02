# scripts/build.ps1 —— Windows(VM108)上的构建入口,等价于 scripts/build.sh
#
#   1) 知识库内容:白名单为空时只放首页(wiki/home.md → 临时目录的 index.md)
#   2) Hugo 生成博客到 public\
#   3) Quartz 把知识库渲染到 public\cheese-lib\
#   4) 抽出顶栏/底部栏样式 + 注入每一页
#   5) 把 public\cheese-lib 同步到 static\cheese-lib,让 hugo server 预览也能看到
#
# 用法(在仓库根目录):
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\build.ps1
#
# 注:Cloudflare Pages 上仍然用 scripts/build.sh(bash);这个脚本只是让本机 108 也能出完整站点。

param(
  [switch]$SkipNpmInstall,
  [switch]$NoStaticCopy,
  [switch]$NoProxyGuide
)

$ErrorActionPreference = "Stop"
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}

# ---- 工具链(免安装版,放在 C:\tools)----
$NodeDir = "C:\tools\node"
$PyExe   = "C:\tools\python\python.exe"
$HugoExe = "C:\Users\Windows\hugo\hugo.exe"

if (Test-Path $NodeDir) { $env:PATH = "$NodeDir;" + $env:PATH }
$env:PATH = "$NodeDir;" + $env:PATH

function Step($n, $msg) { Write-Host "== [$n] $msg ==" }

$Root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
Set-Location $Root

# ---- 1) 知识库内容 ----
Step "1/5" "知识库内容"
$ContentDir = Join-Path $env:TEMP ("quartz-content-" + [guid]::NewGuid().ToString("N").Substring(0, 8))
New-Item -ItemType Directory -Force $ContentDir | Out-Null
$HomeMd = Join-Path $Root "wiki\home.md"
if (Test-Path $HomeMd) { Copy-Item $HomeMd (Join-Path $ContentDir "index.md") -Force; Write-Host "  + 首页 wiki/home.md -> index.md" }

# 白名单里有内容时,用 Git Bash 跑 scripts\wiki-sync.sh(需要 CHEESELIB_DEPLOY_KEY)
$Manifest = Join-Path $Root "wiki\content.manifest"
$entries = @()
if (Test-Path $Manifest) {
  $entries = Get-Content $Manifest | ForEach-Object { ($_ -replace '#.*$', '').Trim() } | Where-Object { $_ }
}
if ($entries.Count -gt 0) {
  Write-Host "  白名单 $($entries.Count) 条,调用 wiki-sync.sh"
  $bash = "C:\Program Files\Git\bin\bash.exe"
  $env:WIKI_CONTENT_DIR = $ContentDir
  & $bash "$Root\scripts\wiki-sync.sh"
  if ($LASTEXITCODE -ne 0) { throw "wiki-sync.sh 失败(退出码 $LASTEXITCODE)" }
}
else {
  Write-Host "  白名单为空:本次不发布任何笔记,/cheese-lib/ 只有首页"
}

# ---- 1b) 网络代理指南:拉 fork 仓库的 docs/ 当做一个系列 ----
if (-not $NoProxyGuide) {
  Step "1b/5" "网络代理指南"
  $GitExe    = "C:\Program Files\Git\cmd\git.exe"
  $ProxyRepo = "https://github.com/Mix-Coffee/network-proxy-guide.git"
  $ProxyDir  = Join-Path $ContentDir "网络代理指南"
  $tmpProxy  = Join-Path $env:TEMP ("proxy-guide-" + [guid]::NewGuid().ToString("N").Substring(0,8))
  # git 会把进度写到 stderr,而 $ErrorActionPreference='Stop' 会把原生 stderr 当成终止错误 → 临时放宽
  $prevEap = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  & $GitExe clone --quiet --depth 1 --filter=blob:none --sparse $ProxyRepo $tmpProxy 2>$null
  $cloneCode = $LASTEXITCODE
  if ($cloneCode -eq 0) { & $GitExe -C $tmpProxy sparse-checkout set docs 2>$null }
  $ErrorActionPreference = $prevEap
  if ($cloneCode -ne 0) { throw "克隆 network-proxy-guide 失败(退出码 $cloneCode)" }
  New-Item -ItemType Directory -Force $ProxyDir | Out-Null
  Copy-Item -Recurse -Force (Join-Path $tmpProxy "docs\*") $ProxyDir
  $sha = (& $GitExe -C $tmpProxy rev-parse --short HEAD).Trim()

  # 系列首页:补一行出处与许可(CC BY-NC-SA 4.0 要求署名)
  $idx = Join-Path $ProxyDir "index.md"
  $head = @'
---
title: 网络代理指南
---

> 本系列来自 [Mix-Coffee/network-proxy-guide](https://github.com/Mix-Coffee/network-proxy-guide)(fork 自 [ihmily/network-proxy-guide](https://github.com/ihmily/network-proxy-guide))。
> 原作者:科学上网完全指南 · 许可:[CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/deed.zh)

'@
  $body = if (Test-Path $idx) { Get-Content $idx -Raw -Encoding UTF8 } else { "" }
  Set-Content -Path $idx -Value ($head + $body) -Encoding UTF8 -NoNewline

  & $PyExe "$Root\scripts\convert-mkdocs.py" $ProxyDir
  & $PyExe "$Root\scripts\fix-book-order.py" $ProxyDir
  Remove-Item -Recurse -Force $tmpProxy -ErrorAction SilentlyContinue
  Write-Host "  + docs/ -> 网络代理指南/($sha)"
}

# ---- 2) Hugo ----
Step "2/5" "Hugo"
& $HugoExe --source $Root --destination public --minify
if ($LASTEXITCODE -ne 0) { throw "hugo 构建失败(退出码 $LASTEXITCODE)" }

# ---- 3) Quartz ----
Step "3/5" "Quartz"
Push-Location (Join-Path $Root "wiki")
try {
  if (-not $SkipNpmInstall -or -not (Test-Path "node_modules")) {
    & "$NodeDir\npm.cmd" install --no-audit --no-fund
    if ($LASTEXITCODE -ne 0) { throw "npm install 失败(退出码 $LASTEXITCODE)" }
  }
  & "$NodeDir\npx.cmd" quartz build -d $ContentDir -o (Join-Path $Root "public\cheese-lib")
  if ($LASTEXITCODE -ne 0) { throw "quartz build 失败(退出码 $LASTEXITCODE)" }
}
finally { Pop-Location }

# ---- 4) 顶栏 / 底部栏 ----
Step "4/5" "顶栏 / 底部栏"
& $PyExe "$Root\scripts\extract-chrome-css.py" (Join-Path $Root "public")
& $PyExe "$Root\scripts\inject-blog-chrome.py" (Join-Path $Root "public")

# ---- 5) hugo server 预览用的静态副本 ----
if (-not $NoStaticCopy) {
  Step "5/5" "同步到 static\ 供 hugo server 预览"
  $src = Join-Path $Root "public\cheese-lib"
  $dst = Join-Path $Root "static\cheese-lib"
  if (Test-Path $dst) { Remove-Item -Recurse -Force $dst }
  New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null
  Copy-Item -Recurse -Force $src $dst
  $cssSrc = Join-Path $Root "public\css\wiki-chrome.css"
  if (Test-Path $cssSrc) { Copy-Item $cssSrc (Join-Path $Root "static\css\wiki-chrome.css") -Force }
  & $PyExe "$Root\scripts\make-pretty-preview.py" $dst
  Write-Host "  + public\cheese-lib → static\cheese-lib"
}

# ---- 6) 预览服务自检:构建会重写 public/ 与 static/,hugo server 偶尔会卡在报错状态
#         (整站 500 "Hugo Server: Error"),探一下,挂了就重启计划任务 ----
try {
  $probe = $null
  try { $probe = (Invoke-WebRequest -UseBasicParsing -Uri "http://127.0.0.1:1313/posts/" -TimeoutSec 8).StatusCode } catch { $probe = 500 }
  if ($probe -ne 200) {
    Write-Host "  ! 预览服务返回 $probe,重启 Hugo Blog Preview"
    Stop-ScheduledTask -TaskName "Hugo Blog Preview" -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
    Get-Process hugo -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
    Start-ScheduledTask -TaskName "Hugo Blog Preview"
    Start-Sleep -Seconds 10
    try { $again = (Invoke-WebRequest -UseBasicParsing -Uri "http://127.0.0.1:1313/posts/" -TimeoutSec 10).StatusCode } catch { $again = 500 }
    Write-Host "  + 重启后状态 $again"
  } else {
    Write-Host "  + 预览服务正常(200)"
  }
} catch { Write-Host "  ! 预览服务自检失败: $($_.Exception.Message)" }

Remove-Item -Recurse -Force $ContentDir -ErrorAction SilentlyContinue
Write-Host "== 完成 =="

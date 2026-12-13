#!/usr/bin/env bash
# scripts/build.sh —— 站点构建入口(Cloudflare Pages / Linux 用;Windows 本地用 build.ps1)
#
#   1)   从私有仓库 Obsidian 拉白名单笔记到仓库外的临时目录(白名单为空时只有首页)
#   1b)  从 fork 的 network-proxy-guide 拉 docs/,当「网络代理指南」系列
#   2)   Hugo 生成博客到临时目录
#   3)   Quartz 把知识库渲染到临时目录
#   3b)  整体替换 public/,再合并 Hugo 与 Quartz 的产物
#   4)   从博客产物里抽顶栏/底栏的 CSS 和 HTML,注入知识库每一页
#   5)   给 public/cheese-lib 补干净 URL 副本(CF 的 clean-URLs 兜底)
#
# 顺序:Hugo 和 Quartz 各写自己的临时目录,最后一起替换 public/。
# 这样既能清掉已删除文章留下的旧文件,也不会让 Hugo 清掉 cheese-lib。
#
# 笔记为什么放仓库外:Quartz 会读 .gitignore,一旦内容目录被 ignore 掉,
# 就会「解析 0 篇」并静默出空站(实测);用临时目录最稳,既不进仓库也不被忽略。
#
# 可用环境变量:
#   PYTHON=python       指定 python 可执行文件(默认 python3)
#   NO_PROXY_GUIDE=1    跳过「网络代理指南」
#   NO_PRETTY=1         跳过干净 URL 副本
#   WIKI_CONTENT_DIR    内容目录(默认临时目录;设为已存在目录时不会被删除)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

PY="${PYTHON:-python3}"
PROXY_REPO="${PROXY_REPO:-https://github.com/Mix-Coffee/network-proxy-guide.git}"

WIKI_TMP=""
if [ -n "${WIKI_CONTENT_DIR:-}" ]; then
  WORK="$WIKI_CONTENT_DIR"
else
  WORK="$(mktemp -d)"
  WIKI_TMP="$WORK"
fi
HUGO_OUT="$(mktemp -d)"
QUARTZ_OUT="$(mktemp -d)"
cleanup() {
  rm -rf "$HUGO_OUT" "$QUARTZ_OUT"
  if [ -n "$WIKI_TMP" ]; then
    rm -rf "$WIKI_TMP"
  fi
}
trap cleanup EXIT
export WIKI_CONTENT_DIR="$WORK"

echo "== [1/5] 知识库白名单 =="
bash scripts/wiki-sync.sh

if [ "${NO_PROXY_GUIDE:-0}" != "1" ]; then
  echo "== [1b/5] 网络代理指南 =="
  TMP_PROXY="$(mktemp -d)"
  git clone --quiet --depth 1 --filter=blob:none --sparse "$PROXY_REPO" "$TMP_PROXY"
  git -C "$TMP_PROXY" sparse-checkout set docs
  PROXY_DIR="$WORK/网络代理指南"
  mkdir -p "$PROXY_DIR"
  cp -R "$TMP_PROXY/docs/." "$PROXY_DIR/"
  SHA="$(git -C "$TMP_PROXY" rev-parse --short HEAD)"

  # 系列首页:补出处与许可(上游是 CC BY-NC-SA 4.0,要求署名)
  {
    printf -- '---\ntitle: 网络代理指南\n---\n\n'
    printf '> 本系列来自 [Mix-Coffee/network-proxy-guide](https://github.com/Mix-Coffee/network-proxy-guide)(fork 自 [ihmily/network-proxy-guide](https://github.com/ihmily/network-proxy-guide))。\n'
    printf '> 原作者:科学上网完全指南 · 许可:[CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/deed.zh)\n\n'
    cat "$PROXY_DIR/index.md" 2>/dev/null || true
  } > "$PROXY_DIR/.index.tmp"
  mv "$PROXY_DIR/.index.tmp" "$PROXY_DIR/index.md"

  "$PY" scripts/convert-mkdocs.py "$PROXY_DIR"
  "$PY" scripts/fix-book-order.py "$PROXY_DIR"
  rm -rf "$TMP_PROXY"
  echo "  + docs/ -> 网络代理指南/($SHA)"
fi

echo "== [2/5] Hugo =="
hugo --source . --destination "$HUGO_OUT" --minify

echo "== [3/5] Quartz =="
if [ "$(find "$WIKI_CONTENT_DIR" -name '*.md' | wc -l)" -gt 0 ]; then
  cd wiki
  npm install --no-audit --no-fund
  npx quartz plugin install --from-config || echo "WARN: 插件同步失败,继续"
  npx quartz build -d "$WIKI_CONTENT_DIR" -o "$QUARTZ_OUT"
  cd "$ROOT"
else
  echo "知识库内容为空,跳过 Quartz"
fi

echo "== [3b/5] 合并 Hugo + Quartz 产物 =="
rm -rf "$ROOT/public"
mkdir -p "$ROOT/public"
cp -a "$HUGO_OUT/." "$ROOT/public/"
rm -rf "$ROOT/public/cheese-lib"
mkdir -p "$ROOT/public/cheese-lib"
cp -a "$QUARTZ_OUT/." "$ROOT/public/cheese-lib/"

# 知识库子站的 CNAME 由 static 提供；Quartz 输出目录里没有，手动补回
if [ -f "$ROOT/static/cheese-lib/CNAME" ]; then
  cp "$ROOT/static/cheese-lib/CNAME" "$ROOT/public/cheese-lib/CNAME"
fi

echo "== [4/5] 顶栏 / 底部栏 =="
"$PY" scripts/extract-chrome-css.py public
"$PY" scripts/inject-blog-chrome.py public

if [ "${NO_PRETTY:-0}" != "1" ]; then
  echo "== [5/5] 干净 URL 副本 =="
  "$PY" scripts/make-pretty-preview.py "$ROOT/public/cheese-lib"
fi

echo "== 完成 =="

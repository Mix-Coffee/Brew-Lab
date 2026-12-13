#!/usr/bin/env bash
# scripts/wiki-sync.sh —— 从私有仓库 Obsidian 拉取白名单里的笔记
#
# 输出目录默认是 wiki/content/,但正式构建请用 WIKI_CONTENT_DIR 指到仓库外面的临时目录:
# 笔记原文不应该出现在工作区里(Quartz 会读 .gitignore,把内容目录 ignore 掉会导致 0 篇被解析)。
#
# 凭据(二选一):
#   OBSIDIAN_DEPLOY_KEY = 只读 deploy key 的私钥全文(CI 里由 Cloudflare Pages 加密环境变量注入)
#   CHEESELIB_DEPLOY_KEY = 旧变量名,仍兼容;新部署请改用 OBSIDIAN_DEPLOY_KEY
#   不设置时:用当前 ssh-agent / 默认密钥(本机调试用)
#
# 仓库地址可用 OBSIDIAN_REPO 覆盖(兼容旧 CHEESELIB_REPO):
#   OBSIDIAN_REPO=/path/to/local/clone bash scripts/wiki-sync.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MANIFEST="${1:-$ROOT/wiki/content.manifest}"
DEST="${WIKI_CONTENT_DIR:-$ROOT/wiki/content}"
REPO="${OBSIDIAN_REPO:-${CHEESELIB_REPO:-git@github.com:Mix-Coffee/Obsidian.git}}"
DEPLOY_KEY="${OBSIDIAN_DEPLOY_KEY:-${CHEESELIB_DEPLOY_KEY:-}}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# ---- 1. 凭据:私钥写到临时文件(0600),只活到本次构建结束 ----
if [ -n "$DEPLOY_KEY" ]; then
  printf '%s\n' "$DEPLOY_KEY" > "$TMP/id"
  chmod 600 "$TMP/id"
  export GIT_SSH_COMMAND="ssh -i $TMP/id -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=/dev/null"
fi

# ---- 2. 读白名单 ----
mapfile -t PATHS < <(sed 's/#.*//' "$MANIFEST" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//' | grep -v '^$' || true)

# 目标目录每次都重建;白名单为空时就只剩首页
rm -rf "$DEST"
mkdir -p "$DEST"

# ---- 3. 首页:仓库里那份公开的 home.md 当作 content/index.md ----
if [ -f "$ROOT/wiki/home.md" ]; then
  cp "$ROOT/wiki/home.md" "$DEST/index.md"
  echo "  + 首页 wiki/home.md → index.md"
fi

if [ "${#PATHS[@]}" -eq 0 ]; then
  echo "白名单为空:本次不发布任何笔记,/cheese-lib/ 只有首页"
  exit 0
fi

# ---- 4. 稀疏克隆:只取白名单里的目录,不拉整库历史 ----
echo "== 拉取白名单目录(${#PATHS[@]} 条)=="
git clone --depth 1 --filter=blob:none --sparse "$REPO" "$TMP/repo" >/dev/null 2>&1
git -C "$TMP/repo" sparse-checkout set "${PATHS[@]}" >/dev/null

# ---- 5. 复制到目标目录 ----
for p in "${PATHS[@]}"; do
  p="${p%/}"
  if [ -e "$TMP/repo/$p" ]; then
    cp -R "$TMP/repo/$p" "$DEST/"
    echo "  + $p"
  else
    echo "  ! 白名单路径在仓库里不存在,已跳过: $p" >&2
  fi
done
echo "== 已就绪 $(find "$DEST" -name '*.md' | wc -l) 篇 =="

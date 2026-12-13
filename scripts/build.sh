#!/usr/bin/env bash
# scripts/build.sh —— Brew-Lab 构建入口（Hugo only）
#
# 知识库 / Quartz 已迁到独立项目 Blog/Cheese-Lib，这里只构建博客。
# Cloudflare Pages 和 Linux 本地共用这个入口。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [ -z "${HUGO:-}" ]; then
  if command -v hugo >/dev/null 2>&1; then
    HUGO="hugo"
  elif [ -x "$(dirname "$ROOT")/tools/hugo" ]; then
    HUGO="$(dirname "$ROOT")/tools/hugo"
  else
    echo "找不到 hugo；请把 hugo 放进 work/tools/ 或设置 HUGO" >&2
    exit 1
  fi
fi

OUT="$(mktemp -d)"
cleanup() {
  rm -rf "$OUT"
}
trap cleanup EXIT

echo "== [1/2] Hugo =="
"$HUGO" --source . --destination "$OUT" --minify

echo "== [2/2] 替换 public =="
rm -rf "$ROOT/public"
mkdir -p "$ROOT/public"
cp -a "$OUT/." "$ROOT/public/"

echo "== 完成 =="

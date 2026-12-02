#!/usr/bin/env python3
"""给 Hugo 本地预览补上「干净 URL」。

Quartz 把每页输出成 <slug>.html,站内链接却是没有后缀的 /a/b/c。
Cloudflare Pages 自带 clean-URLs,本地 Hugo 服务器不会补,所以在
static/cheese-lib 里额外生成 a/b/c/index.html 副本。

⚠️ 副本比原页面深一层目录,Quartz 的相对资源路径(../../index-xxx.css)
   以及 JS 运行时 fetch 的索引文件都会解析错 —— 于是页面变成无样式白板、
   探索树和搜索都空掉。
   修法:在副本里注入 <base href="../">,把所有相对路径锚回原目录,
   而不是逐个改写 href/src(JS 里拼出来的路径改不到)。

只处理预览用的 static/ 目录,不影响发布产物 public/cheese-lib。

用法: python make-pretty-preview.py <目录>
"""
import re
import sys
from pathlib import Path

SKIP = {"index.html", "404.html"}
HEAD = re.compile(r"<head[^>]*>", re.I)


def add_base(html):
    if re.search(r"<base\b", html, re.I):
        return html
    m = HEAD.search(html)
    if not m:
        return html
    return html[: m.end()] + '<base href="../">' + html[m.end():]


def main(argv):
    if not argv:
        print("用法: make-pretty-preview.py <目录>")
        return 2
    root = Path(argv[0])
    if not root.is_dir():
        print("目录不存在: %s" % root)
        return 1
    made = 0
    for page in sorted(root.rglob("*.html")):
        if page.name in SKIP:
            continue
        if page.parent.name == page.stem:      # 已经是 x/x/index.html 这种
            continue
        target = page.parent / page.stem / "index.html"
        if target.exists():
            target.unlink()
        target.parent.mkdir(parents=True, exist_ok=True)
        html = page.read_text(encoding="utf-8", errors="replace")
        target.write_text(add_base(html), encoding="utf-8")
        made += 1
    print("  + 预览干净 URL:%d 个(已注入 base href)" % made)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

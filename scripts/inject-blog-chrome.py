#!/usr/bin/env python3
"""把博客的顶部导航栏 / 底部导航栏注入 Quartz 产出的每一页。

思路:博客和知识库同域同源,顶栏底部栏的 HTML/CSS/JS 直接复用博客构建产物,
不重写一遍,改样式时两边永远一致。

- 顶栏   = public/index.html 里的 <header class=header>…</header>
- 底部栏 = public/index.html 里的 <div class=bnav-wrap>…</div>
- 样式   = 主题的 main.min.<hash>.css + /css/custom.css
- 脚本   = /js/bnav-drag.js、/js/note-player.js

用法:python3 scripts/inject-blog-chrome.py [public 目录] [--check]
"""
import glob
import hashlib
import os
import re
import sys

TARGET_SUBDIR = "cheese-lib"


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


HUGO_CREDIT = re.compile(
    r"<span>\s*Powered by\s*<a[^>]*>\s*Hugo\s*</a>\s*</span>", re.I
)


def quartz_version(root):
    """Quartz 版本号从 wiki/package.json 现读 —— 每次构建都重新取,
    以后 `npm install quartz@x.y.z` 升级了,页脚会自动跟着变,不用手改。"""
    try:
        import json

        with open(os.path.join(root, "wiki", "package.json"), encoding="utf-8") as f:
            return json.load(f).get("version")
    except Exception:
        return None


def extract_chrome(public, root):
    """从博客首页里取出顶栏和底部栏的 HTML 片段"""
    src = read(os.path.join(public, "index.html"))

    m = re.search(r"<header class=header>.*?</header>", src, re.S)
    if not m:
        raise SystemExit("没找到顶栏:public/index.html 里没有 <header class=header>")
    header = m.group(0)

    start = src.find("<div class=bnav-wrap>")
    if start < 0:
        raise SystemExit("没找到底部栏:public/index.html 里没有 <div class=bnav-wrap>")
    # bnav-wrap 是 </body> 前最后一个大块,取到它自己的收尾 </div> 为止
    tail = src.find("</body>", start)
    chunk = src[start:tail]
    # 从后往前找配对:bnav-wrap 的闭合一定在 chunk 末尾的若干 </div> 里
    depth, end = 0, None
    for tag in re.finditer(r"<div\b|</div>", chunk):
        depth += 1 if tag.group(0) == "<div" else -1
        if depth == 0:
            end = tag.end()
            break
    if end is None:
        raise SystemExit("底部栏的结构没配对,中止")
    bnav = chunk[:end]

    # 底部署名:博客那句 "Powered by Hugo" 换成 Quartz(只换知识库这边,
    # 博客自己的页面仍是 Hugo)。版本号现读 wiki/package.json。
    ver = quartz_version(root)
    if ver:
        credit = f'<span>Created with <a href="https://quartz.jzhao.xyz/">Quartz v{ver}</a></span>'
        bnav, n = HUGO_CREDIT.subn(credit, bnav)
        if n:
            print(f"底部署名 → Created with Quartz v{ver}")
        else:
            print("  ! 没在底部栏里匹配到 \"Powered by Hugo\",署名未替换")

    # 关键:顶栏/底部栏里的链接要绕开 Quartz 的 SPA 路由。
    # 否则从知识库点 logo 回博客时,Quartz 会在自己的页面里"就地换内容",
    # 博客那套 JS(菜单按钮、主题切换)根本没重新跑,回到首页后菜单就点不动了。
    header = re.sub(r"<a\b", '<a data-router-ignore="1"', header)
    bnav = re.sub(r"<a\b", '<a data-router-ignore="1"', bnav)

    return header, bnav


def asset_version(public, rel):
    """文件内容短哈希 —— 样式/脚本改了以后浏览器不会再拿旧缓存"""
    path = os.path.join(public, rel.split("?")[0].lstrip("/").replace("/", os.sep))
    try:
        with open(path, "rb") as f:
            return hashlib.sha1(f.read()).hexdigest()[:8]
    except OSError:
        return "0"


def stylesheet_hrefs(public, page):
    """只引用抽出来的 chrome 样式(整站点样式会把 Quartz 自己的布局改坏)"""
    rel = "/css/wiki-chrome.css"
    return [f"{rel}?v={asset_version(public, rel)}"]


def inject(html, header, bnav, hrefs, ver=None):
    links = "".join(f'<link rel="stylesheet" href="{h}">' for h in hrefs)
    ver = ver or {}
    scripts = "".join(
        f'<script src="/js/{name}?v={ver.get(name, "0")}" defer></script>'
        for name in ("note-player.js", "bnav-drag.js", "wiki-chrome.js")
    )
    if "</head>" not in html or "</body>" not in html:
        return None
    html = html.replace("</head>", links + "</head>", 1)
    html = re.sub(r"(<body\b[^>]*>)", r"\1" + header.replace("\\", "\\\\"), html, count=1)
    html = html.replace("</body>", bnav + scripts + "</body>", 1)
    return html


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    check_only = "--check" in sys.argv
    public = os.path.abspath(args[0] if args else "public")

    root = os.path.join(public, TARGET_SUBDIR)
    pages = sorted(glob.glob(os.path.join(root, "**", "*.html"), recursive=True))
    if not pages:
        print(f"没有可注入的页面({root}),跳过")
        return 0

    header, bnav = extract_chrome(public, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    hrefs = stylesheet_hrefs(public, read(os.path.join(public, "index.html")))
    ver = {n: asset_version(public, "/js/" + n) for n in ("note-player.js", "bnav-drag.js", "wiki-chrome.js")}
    missing = [h for h in hrefs if h.startswith("/") and not os.path.exists(os.path.join(public, h.split("?")[0].lstrip("/")))]

    print(f"顶栏 {len(header)} 字节 / 底部栏 {len(bnav)} 字节")
    print(f"样式: {', '.join(hrefs)}")
    if missing:
        print(f"  ! 这些样式文件还不存在(稍后生成): {', '.join(missing)}")
    if check_only:
        print(f"待注入页面 {len(pages)} 个(检查模式,未写入)")
        return 0

    done = skipped = 0
    for path in pages:
        html = read(path)
        if '<header class="header">' in html or "<header class=header>" in html:
            skipped += 1
            continue
        out = inject(html, header, bnav, hrefs, ver)
        if out is None:
            skipped += 1
            continue
        with open(path, "w", encoding="utf-8") as f:
            f.write(out)
        done += 1

    print(f"注入完成:{done} 页,跳过 {skipped} 页")
    return 0


if __name__ == "__main__":
    sys.exit(main())

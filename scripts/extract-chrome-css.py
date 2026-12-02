#!/usr/bin/env python3
"""从博客的两份样式表里抽出「顶栏 / 底部栏」用到的规则,生成 /css/wiki-chrome.css。

为什么不直接引用 main.min.css + custom.css:
  那两份是整站样式,挂到 Quartz 上会把知识库自己的背景、侧栏、字号全改掉
  (实测整页变成博客的黄色底、左侧文件树撑成大方块)。
所以只挑跟顶栏/底部栏有关的规则,加上主题的颜色变量,单独成一份。

用法:python3 scripts/extract-chrome-css.py <public 目录>
输出:<public>/css/wiki-chrome.css
"""
import glob
import os
import re
import sys

# 顶栏 / 底部栏相关的选择器
KEEP = re.compile(
    r"\.header|\.logo|\.menu\b|\.submenu|\.dropdown|\.bnav|\.nav-arrow|"
    r"\.header-note|\.theme-toggle|\.not-selectable|\.footnote|\.footer__|"
    # 音乐控件弹出的播放器面板:顶栏那个音符图标点开的就是它。
    # 它的样式全挂在 .mp-pop 下面,不抽的话面板会以无样式的块级元素铺满整页
    r"\.mp-pop"
)
# 这些选择器只要出现就整块保留(主题的颜色/字体变量)
ALWAYS = re.compile(r"^\s*(:root|html\[data-theme|\[data-theme|@font-face)")


def read(p):
    with open(p, encoding="utf-8") as f:
        return f.read()


def split_rules(css):
    """把 CSS 拆成 [(prelude, body)] ,保持顺序;@media 之类的 body 里还是原文

    注意:先把注释整段删掉再拆。custom.css 里有两条注释本身带 { }(在讲主题的
    .dropdown-content / button 规则),不删的话括号计数会错位,后面的规则整片丢失
    —— 表现就是底部胶囊塌成 2×2(变量定义丢了)。
    """
    css = re.sub(r"/\*.*?\*/", "", css, flags=re.S)
    out, i, n = [], 0, len(css)
    depth = 0
    buf_start = i
    prelude = ""
    while i < n:
        c = css[i]
        if c == "{":
            if depth == 0:
                prelude = css[buf_start:i].strip()
                body_start = i + 1
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                out.append((prelude, css[body_start:i]))
                buf_start = i + 1
        i += 1
    return out


def filter_block(prelude, body):
    """返回需要保留的内容(可能为空)"""
    head = prelude.strip()
    # @font-face / @keyframes 必须先于 @-规则的通用处理判断:
    # 它们的花括号里是声明或关键帧,不是嵌套规则;当成 @media 去递归会把内容全丢掉
    # —— 表现就是顶栏字体回退、logo 后面那个方块光标不闪。
    if ALWAYS.match(head) or head.startswith("@keyframes") or head.startswith("@-webkit-keyframes"):
        return f"{prelude}{{{body}}}"
    if head.startswith("@"):
        # @media / @supports / @layer:递归过滤内部规则
        kept = []
        for p, b in split_rules(body):
            sub = filter_block(p, b)
            if sub:
                kept.append(sub)
        if not kept:
            return ""
        return f"{prelude}{{{''.join(kept)}}}"
    if KEEP.search(head):
        return f"{prelude}{{{body}}}"
    return ""


def main():
    public = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else "public")
    theme_css = sorted(glob.glob(os.path.join(public, "main.min.*.css")))
    custom = os.path.join(public, "css", "custom.css")
    sources = theme_css[:1] + ([custom] if os.path.exists(custom) else [])
    if not sources:
        raise SystemExit("找不到 main.min.*.css / css/custom.css")

    pieces = [
        "/* 由 scripts/extract-chrome-css.py 自动生成,勿手改。\n"
        " * 只含博客顶栏 / 底部栏的规则 + 主题颜色变量。*/\n"
    ]
    for src in sources:
        css = read(src)
        kept = [s for s in (filter_block(p, b) for p, b in split_rules(css)) if s]
        pieces.append(f"\n/* ---- {os.path.basename(src)} ---- */\n")
        pieces.append("\n".join(kept))

    os.makedirs(os.path.join(public, "css"), exist_ok=True)
    out = os.path.join(public, "css", "wiki-chrome.css")
    glue = os.path.join(os.path.dirname(os.path.abspath(__file__)), "chrome-glue.css")
    if os.path.exists(glue):
        pieces.append("\n/* ---- chrome-glue.css ---- */\n")
        pieces.append(read(glue))
    with open(out, "w", encoding="utf-8") as f:
        f.write("\n".join(pieces))
    print(f"生成 {out} ({os.path.getsize(out)} 字节,来自 {len(sources)} 份样式表)")


if __name__ == "__main__":
    main()

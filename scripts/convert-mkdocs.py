#!/usr/bin/env python3
"""把 MkDocs Material 的专有语法转成 Quartz(标准 Markdown)能渲染的写法。

只动三类东西,其余原样保留:
  1) 提示框  !!! note "标题" / ??? warning      ->  引用块 + 粗体标题
  2) 标签页  === "标签名"                        ->  粗体小标题 + 去掉缩进
  3) 属性列表 { .md-button } / {: .class }       ->  删掉

用法: python convert-mkdocs.py <目录> [<目录> ...]
"""
import re
import sys
from pathlib import Path

ADMON_START = re.compile(r"^(!!!|\?\?\?\+?)\s*([A-Za-z_-]+)\s*(?:\"([^\"]*)\")?\s*$")
TAB_START = re.compile(r"^===\s*\"([^\"]*)\"\s*$")
ATTR_LIST = re.compile(r"\s*(?:\{[^}]*\}|(?:\{:)[^}]*\})\s*$")


def indent_of(line):
    return len(line) - len(line.lstrip(" "))


def take_block(lines, i, base_indent):
    """取走从 i 开始、缩进 > base_indent 的连续正文,返回 (去缩进后的行, 下一行下标)"""
    out = []
    j = i
    while j < len(lines):
        line = lines[j]
        if not line.strip():
            out.append("")
            j += 1
            continue
        if indent_of(line) > base_indent:
            out.append(line[min(len(line), base_indent + 4):])
            j += 1
            continue
        break
    while out and not out[-1].strip():
        out.pop()
    return out, j


def to_blockquote(title, body):
    quoted = ["> **%s**" % title] if title else []
    if quoted:
        quoted.append(">")
    for line in body:
        quoted.append("> " + line if line.strip() else ">")
    return quoted


def convert(text):
    lines = text.split("\n")
    out = []
    i = 0
    while i < len(lines):
        line = lines[i]

        m = ADMON_START.match(line.rstrip())
        if m:
            kind, title = m.group(2), m.group(3)
            body, j = take_block(lines, i + 1, indent_of(line))
            out.extend(to_blockquote(title or kind, body))
            out.append("")
            i = j
            continue

        m = TAB_START.match(line.rstrip())
        if m:
            body, j = take_block(lines, i + 1, indent_of(line))
            out.append("**%s**" % m.group(1))
            out.append("")
            out.extend(body)
            out.append("")
            i = j
            continue

        out.append(ATTR_LIST.sub("", line))
        i += 1

    # 收一下多余空行
    cleaned = []
    for line in out:
        if line.strip() == "" and cleaned and cleaned[-1].strip() == "":
            continue
        cleaned.append(line)
    return "\n".join(cleaned)


def main(argv):
    if not argv:
        print("用法: convert-mkdocs.py <目录> [<目录> ...]")
        return 2
    total = changed = 0
    for root in argv:
        for path in sorted(Path(root).rglob("*.md")):
            total += 1
            original = path.read_text(encoding="utf-8", errors="replace")
            converted = convert(original)
            if converted != original:
                path.write_text(converted, encoding="utf-8")
                changed += 1
    print("  MkDocs 语法转换:%d 篇检查,%d 篇改写" % (total, changed))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

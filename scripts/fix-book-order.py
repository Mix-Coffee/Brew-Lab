#!/usr/bin/env python3
"""把《网络代理指南》的 7 个「第X部分」目录改成数字前缀,让探索树按正确顺序排。

Quartz 的探索树按名字排序,而「一/二/三/四/五/六/七」的 Unicode 码点顺序是
一(4E00) < 七(4E03) < 三(4E09) < 二(4E8C) < 五(4E94) < 六(516D) < 四(56DB),
于是显示成 一、七、三、二、五、六、四。

做法:目录改名为「第01部分…第07部分」,同时把正文里指向旧目录名的链接一起改掉,
否则跨篇链接会全部 404。章文件名本身就是 第01章…第21章 两位数,不用动。

用法: python fix-book-order.py <书目录>
"""
import sys
from pathlib import Path

PARTS = [
    ("第一部分-基础知识篇", "第01部分-基础知识篇"),
    ("第二部分-主流协议与工具篇", "第02部分-主流协议与工具篇"),
    ("第三部分-高级配置篇", "第03部分-高级配置篇"),
    ("第四部分-服务器搭建篇", "第04部分-服务器搭建篇"),
    ("第五部分-安全与隐私篇", "第05部分-安全与隐私篇"),
    ("第六部分-故障排查篇", "第06部分-故障排查篇"),
    ("第七部分-最佳实践篇", "第07部分-最佳实践篇"),
]


def write_part_index(dirpath, title):
    """给"部分"目录补一个落地页。

    fork 的 docs/ 里这些目录只有章文件、没有 index.md,Quartz 于是生成一个
    正文为空的目录页 —— 点进去就是白板(刷新也一样),很容易被当成"打不开"。
    这里补一个列出本章的落地页。
    """
    if not dirpath.is_dir():
        return False
    chapters = sorted([p for p in dirpath.glob("*.md") if p.name != "index.md"])
    if not chapters:
        return False

    existing = dirpath / "index.md"
    if existing.exists():
        body = existing.read_text(encoding="utf-8", errors="replace")
        # 去掉 frontmatter 和标题行后如果还有实质内容,就保留原作者写的
        stripped = body
        if stripped.startswith("---"):
            end = stripped.find("\n---", 3)
            if end > 0:
                stripped = stripped[end + 4:]
        stripped = "\n".join(
            ln for ln in stripped.splitlines()
            if ln.strip() and not ln.lstrip().startswith("#")
        )
        if len(stripped.strip()) > 0:
            return False

    lines = [
        "---",
        "title: %s" % title,
        "---",
        "",
        "本部分共 %d 章。" % len(chapters),
        "",
        "## 章节目录",
        "",
    ]
    for path in chapters:
        label = path.stem.replace("-", " ", 1)
        lines.append("- [%s](%s)" % (label, path.stem))
    lines.append("")
    existing.write_text("\n".join(lines), encoding="utf-8")
    return True


def main(argv):
    if not argv:
        print("用法: fix-book-order.py <书目录>")
        return 2
    root = Path(argv[0])
    if not root.is_dir():
        print("目录不存在: %s" % root)
        return 1

    renamed = 0
    for old, new in PARTS:
        src, dst = root / old, root / new
        if src.is_dir():
            if dst.exists():
                print("  目标已存在,跳过: %s" % new)
                continue
            src.rename(dst)
            renamed += 1

    touched = 0
    for path in sorted(root.rglob("*.md")):
        text = path.read_text(encoding="utf-8", errors="replace")
        fixed = text
        for old, new in PARTS:
            fixed = fixed.replace(old, new)
        if fixed != text:
            path.write_text(fixed, encoding="utf-8")
            touched += 1

    made = 0
    for old, new in PARTS:
        title = new.replace("-", " ")
        if write_part_index(root / new, title):
            made += 1
    if write_part_index(root / "附录", "附录"):
        made += 1

    print("  目录改名:%d 个,正文链接修正:%d 篇,补齐部分目录页:%d 个" % (renamed, touched, made))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

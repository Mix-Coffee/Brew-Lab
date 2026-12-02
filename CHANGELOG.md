# 修改日志

## 2026-12-02 · 知识库(Cheese-Lib)接入 + 系列页

### 新增:知识库 `/cheese-lib/`

用 **Quartz v5.4.2** 在博客同域的子路径下做一个 Obsidian Publish 风格的阅读器。

- `wiki/` —— Quartz 源码(取自官方仓库,保留 `LICENSE.txt`)。只提交源码,`node_modules/`、`public/`、`.quartz-cache/`、`content/` 都在 `.gitignore` 里。
- `wiki/quartz.config.yaml` —— `pageTitle: Cheese-Lib`、`baseUrl: brew-lab-studio.pages.dev/cheese-lib`、`locale: zh-CN`、`enableSPA: false`(见下方"踩坑")。
- `wiki/content.manifest` —— 发布白名单,**当前为空**,即私有仓库的笔记一篇都没有对外发布。
- `wiki/home.md` —— 知识库首页文案。
- `scripts/wiki-sync.sh` —— 按白名单从私有仓库 `Mix-Coffee/Cheese-Lib` 稀疏克隆到**仓库外的临时目录**;白名单为空时只放首页,不需要任何凭据。
- `scripts/build.sh` / `scripts/build.ps1` —— 完整构建链路(Linux/CF 与 Windows 各一份,步骤一一对应):

  1. `wiki-sync.sh` 拉白名单笔记
  1b. 从 fork 的 `network-proxy-guide` 拉 `docs/`,转成「网络代理指南」系列
  2. `hugo` 生成博客 → `public/`
  3. `npx quartz build` → `public/cheese-lib/`
  4. 从博客产物抽顶栏/底栏的 CSS 与 HTML,注入知识库每一页
  5. 生成干净 URL 副本

### 新增:「网络代理指南」系列

fork 自 `ihmily/network-proxy-guide`(CC BY-NC-SA 4.0),21 章 + 附录,构建时把上游 `docs/` 整本搬进知识库。

- `scripts/convert-mkdocs.py` —— MkDocs 的提示框(`!!! note`)和标签页(`=== "x"`)转成标准 Markdown。
- `scripts/fix-book-order.py` —— 给「第一部分…第七部分」加数字前缀。Quartz 探索树按 Unicode 排中文数字,顺序会变成 一/七/三/二/五/六/四;同时给这些目录补落地页(上游只有章文件、没有 `index.md`,否则点进去是空白页)。
- `scripts/make-pretty-preview.py` —— Quartz 输出 `x.html`、站内链接是无后缀的 `/x`,给每页补一份 `x/index.html` 副本并注入 `<base href="../">`。

### 新增:顶栏 / 底栏复用

- `scripts/extract-chrome-css.py` —— 只从博客样式里抽 `.header`、`.bnav`、`.mp-pop` 相关规则,输出 `public/css/wiki-chrome.css`(不整份引入,否则会串色)。
- `scripts/inject-blog-chrome.py` —— 把博客的 `<header>` 和底部胶囊 HTML 注入知识库每个页面,链接加 `data-router-ignore`,并给资源加内容哈希做缓存破坏。
- `scripts/chrome-glue.css` —— 两边的适配层:知识库顶栏 `position: fixed`(博客不跟随)、隐藏日期/阅读时间、隐藏滚动条、禁橡皮筋、侧栏高度与底色、音乐面板定位。
- `static/js/wiki-chrome.js` —— 主题同步、补 `js-menu-ready`(否则汉堡菜单点不动)、实测顶栏/底栏高度写入 CSS 变量、手机端在胶囊里插入「≡ 探索」。
- `static/js/mermaid.min.js` —— 自托管 Mermaid 10.9.4;页面里有 ```mermaid 才按需加载(全书 108 处图)。

### 修改

- `static/js/note-player.js` —— 上一级/下一级导航栈存进 `sessionStorage`,整页跳转不丢;知识库页面没有 `.container`,pjax 换内容走不通,改为整页跳转。
- `static/css/custom.css` —— 系列页卡片布局(4 列、容器查询等比、3px 边框);全局隐藏滚动条 + 禁用 overscroll。
- `layouts/series/taxonomy.html` + `content/series/` —— 系列页按标题排序,去掉日期。
- `.gitignore` —— 增加 Quartz 的构建输入/产物、预览产物。

### 部署要求(Cloudflare Pages)

- 构建命令:`bash scripts/build.sh`
- 输出目录:`public`
- 环境变量:`NODE_VERSION=22`、`HUGO_VERSION=0.161.0`(版本要对得上本地)
- 私有笔记要发布时才需要 `CHEESELIB_DEPLOY_KEY`(只读 deploy key);当前白名单为空,不配也能构建

### 踩坑记录

- **Quartz 读 `.gitignore`** —— 内容目录一旦被 ignore,会静默"解析 0 篇"并出空站。所以笔记必须放仓库外的临时目录。
- **SPA 会把新内容追加到旧内容下面** —— 点目录树后页面高度暴增、正文被顶到视口外,看起来是整页白屏,只有刷新才正常。已关 `enableSPA`,改整页跳转。
- **`display:none` 会让移动端目录树全屏遮罩默认展开** —— 原位置的三横按钮只能用视觉隐藏,不能 `display:none`。
- **中文目录名排序** —— 依赖默认字典序一定出错,必须加数字前缀。

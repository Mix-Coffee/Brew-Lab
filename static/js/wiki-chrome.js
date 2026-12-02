/* wiki-chrome.js —— 让博客顶栏的深浅切换图标在 /cheese-lib/(Quartz)页面上也能用
 *
 * 两套约定的差别:
 *   博客主题   html[data-theme="dark"|"light"]      ← 顶栏图标/边框靠它
 *   Quartz     html[saved-theme] + body.theme-dark/theme-light
 * 但两边都用 localStorage["theme"] 存同一个值,所以这里把三样一起写,状态就不会打架。
 * Quartz 自带的 .darkmode 按钮已由 wiki-chrome.css 藏掉,切换只走顶栏这一个图标。
 */
(function () {
  var KEY = "theme";
  var root = document.documentElement;

  function apply(theme) {
    root.setAttribute("data-theme", theme); // 博客那套(顶栏图标、边框颜色)
    root.setAttribute("saved-theme", theme); // Quartz 那套
    if (document.body) {
      document.body.classList.remove("theme-dark", "theme-light");
      document.body.classList.add("theme-" + theme);
    }
    try {
      localStorage.setItem(KEY, theme);
    } catch (e) {
      /* 隐私模式下写不了就算了 */
    }
    // 通知 Quartz 的插件(代码高亮、图表等)重新取色
    document.dispatchEvent(new CustomEvent("themechange", { detail: { theme: theme } }));
  }

  function current() {
    return root.getAttribute("saved-theme") === "dark" ? "dark" : "light";
  }

  // 顶栏/胶囊的真实高度写进 CSS 变量:
  //   原来 chrome-glue.css 里硬编码桌面 71/104、手机 63/96,但主题在窄屏实际是 56 高,
  //   多出来的 7px 会变成黑条和白卡片之间的空隙;不同宽度主题高度也会变,所以直接量。
  function syncChromeVars() {
    var body = document.body;
    if (!body) return;
    var header = document.querySelector("body > .header");
    var bnav = document.querySelector("body > .bnav-wrap");
    if (header) body.style.setProperty("--chrome-top", Math.round(header.getBoundingClientRect().height) + "px");
    if (bnav) body.style.setProperty("--chrome-bottom", Math.round(bnav.getBoundingClientRect().height) + "px");
  }

  // 滚动超过顶栏高度后给顶栏铺底色(否则长文档正文会从 logo 底下穿过)
  function syncScrolled() {
    var header = document.querySelector("body > .header");
    if (!header) return;
    var threshold = header.offsetHeight - 1;
    header.classList.toggle("is-scrolled", window.scrollY > threshold);
  }

  function init() {
    // 博客那边由 menu.js / 主题 bundle 给 <html> 挂 js-menu-ready,
    // 菜单面板的 display 规则写成 `html.js-menu-ready nav.menu:not(.hidden){display:block}`。
    // Quartz 页面不加载那套脚本,这行不补的话点菜单按钮 class 变了也永远不显示。
    root.classList.add("js-menu-ready");

    var menu = document.querySelector("nav.menu");
    if (menu && !menu.dataset.chromeInit) {
      menu.dataset.chromeInit = "1";
      menu.classList.add("hidden"); // 和博客桌面初始态一致:默认收起,由底部档案盒开关
    }

    var saved = null;
    try {
      saved = localStorage.getItem(KEY);
    } catch (e) {
      /* ignore */
    }
    var preferred = window.matchMedia("(prefers-color-scheme: light)").matches ? "light" : "dark";
    apply(saved || current() || preferred);

    var btn = document.querySelector(".theme-toggle");
    if (btn && !btn.dataset.chromeBound) {
      btn.dataset.chromeBound = "1";
      var toggle = function (e) {
        e.preventDefault();
        e.stopPropagation();
        apply(current() === "dark" ? "light" : "dark");
      };
      btn.addEventListener("click", toggle);
      btn.addEventListener("keydown", function (e) {
        if (e.key === "Enter" || e.key === " ") toggle(e);
      });
    }

    // Quartz 自己的按钮被藏起来了,但它监听的导航事件还在,补一次同步
    var quartzBtn = document.querySelector(".darkmode");
    if (quartzBtn && quartzBtn.getAttribute("saved-theme") !== current()) {
      quartzBtn.setAttribute("saved-theme", current());
    }

    syncChromeVars();
    syncScrolled();
  }

  if (!window.__chromeResizeBound) {
    window.__chromeResizeBound = true;
    var rt = null;
    window.addEventListener("resize", function () {
      clearTimeout(rt);
      rt = setTimeout(function () { syncChromeVars(); syncScrolled(); }, 120);
    });
    window.addEventListener("load", syncChromeVars);
  }

  if (!window.__chromeScrollBound) {
    window.__chromeScrollBound = true;
    window.addEventListener("scroll", syncScrolled, { passive: true });
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", init);
  } else {
    init();
  }
  // Quartz 是 SPA:每次换页都会派发 nav 事件,重新绑一次
  document.addEventListener("nav", init);
})();

/* mermaid:页面里有 ```mermaid 代码块时才去加载 mermaid.min.js(3MB,别拖慢其它页),
   把 <pre><code class="language-mermaid"> 换成 <div class="mermaid"> 再交给 mermaid 渲染。
   Quartz 是 SPA,换页会派发 nav 事件,所以每次都要重新扫一遍新页面的代码块。 */
(function () {
  var loading = false, ready = false;

  function pending() {
    return document.querySelectorAll(
      "pre > code.language-mermaid, pre > code.mermaid, pre > code[class*='language-mermaid']"
    );
  }

  function render() {
    var codes = pending();
    if (!codes.length || !ready || !window.mermaid) return;
    var dark =
      document.documentElement.dataset.theme === "dark" ||
      document.documentElement.getAttribute("saved-theme") === "dark" ||
      document.body.classList.contains("theme-dark");
    try {
      window.mermaid.initialize({ startOnLoad: false, theme: dark ? "dark" : "default", securityLevel: "loose" });
    } catch (e) {}
    var nodes = [];
    Array.prototype.forEach.call(codes, function (code, i) {
      if (code.dataset.mdz === "1") return;
      code.dataset.mdz = "1";
      var box = document.createElement("div");
      box.className = "mermaid";
      box.id = "mermaid-" + Date.now() + "-" + i;
      box.textContent = code.textContent;
      var pre = code.closest("pre");
      if (pre && pre.parentNode) pre.parentNode.replaceChild(box, pre);
      nodes.push(box);
    });
    if (!nodes.length) return;
    try {
      if (window.mermaid.run) window.mermaid.run({ nodes: nodes });
      else if (window.mermaid.init) window.mermaid.init(undefined, nodes);
    } catch (e) {
      console.warn("[mermaid]", e);
    }
  }

  function ensure() {
    if (ready) { render(); return; }
    if (loading) return;
    if (!pending().length) return;
    loading = true;
    var s = document.createElement("script");
    s.src = "/js/mermaid.min.js";
    s.onload = function () { ready = true; render(); };
    s.onerror = function () { loading = false; console.warn("[mermaid] 加载失败"); };
    document.head.appendChild(s);
  }

  ensure();
  document.addEventListener("nav", function () { setTimeout(ensure, 60); });
})();

/* 手机端在底部胶囊里放一个「≡ 探索」:直接复用 Quartz 自己的图标,点击转交给它。 */
(function () {
  function injectExplorerSlot() {
    if (window.innerWidth > 800) return;
    var pill = document.querySelector(".bnav__pill");
    if (!pill || pill.querySelector(".bnav__slot--explorer")) return;
    var src = document.querySelector("button.explorer-toggle");
    if (!src) return;
    var btn = document.createElement("button");
    btn.type = "button";
    btn.className = "bnav__slot bnav__slot--explorer";
    btn.setAttribute("aria-label", "探索");
    btn.innerHTML = src.innerHTML;
    btn.addEventListener("click", function (e) {
      e.preventDefault();
      var t = document.querySelector("button.explorer-toggle");
      if (t) t.click();
    });
    // 插在最后一个分割线之前,这样 ≡ 两侧各留一条分割线(和博客的排版一致)
    var seps = pill.querySelectorAll(".bnav__sep");
    var anchor = seps.length ? seps[seps.length - 1] : pill.querySelector(".bnav__slot--bin");
    if (anchor) pill.insertBefore(btn, anchor);
    else pill.appendChild(btn);
  }
  injectExplorerSlot();
  document.addEventListener("nav", function () { setTimeout(injectExplorerSlot, 60); });
  window.addEventListener("resize", function () { setTimeout(injectExplorerSlot, 120); });
})();

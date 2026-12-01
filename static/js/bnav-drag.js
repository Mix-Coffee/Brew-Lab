/* 底部导航:拖动滑块换页(2026-12)
   参考用户日历那条底部导航的分段控件 —— 按住中间那一排左右拖,滑块跟着手指走,
   松手落到哪个图标就跳到哪一页(走站内原有的 pjax,不整页重载,音乐不断)。
   · 事件委托仍挂在 document 上:导航虽已常驻,委托写法对「脚本晚于导航加载 / 节点被手动重建」都免疫
   · 位移 < 6px 当点击处理,交给链接本身;拖拽松手后浏览器补的那次 click 要拦掉
   · 落点就是当前页(拖出去又拖回来)时不跳转,避免原地刷新
   · 只有按住「当前这一格的滑块」才能拖:按别的图标是普通点击(拖出去也不会误跳)
   · 两端(菜单 / 废纸篓)两格不响应拖拽
   · 另外兼管左端那个三横按钮的菜单开关(桌面从按钮正上方弹出,手机走顶栏锚点) */
(function () {
  var DRAG_MIN = 6;
  /* 桌面/手机的断点和站点其它地方一致(684 / 685) —— 两种弹出方式分开 */
  var MQ_DESK = window.matchMedia('(min-width: 685px)');
  var suppressClick = false;
  var st = null;
  var tap = null;                    /* 按在非当前项上的那次按下,用来判断有没有拖出去 */

  function pillEl() { return document.querySelector('.bnav__pill'); }
  function thumbEl() { return document.querySelector('.bnav__thumb'); }
  function navEl() { return document.querySelector('.bnav'); }
  function items() { return Array.prototype.slice.call(document.querySelectorAll('.bnav__item')); }

  /* 一格的距离 = 条目宽度 + flex 间距(两端数值都在 custom.css 里按端给) */
  function step() {
    var it = document.querySelector('.bnav__item');
    var p = pillEl();
    if (!it || !p) return 0;
    var cs = getComputedStyle(p);
    var gap = parseFloat(cs.columnGap || cs.gap) || 0;
    return it.getBoundingClientRect().width + gap;
  }

  /* 菜单浮在整条导航正上方居中:
     横向对准胶囊中线(胶囊本身居中于视口),纵向 = 胶囊顶边再往上留一段间距。
     间距按导航宽度同比缩:桌面 25px,手机 330/418 ≈ 0.79 → 20px。 */
  function anchorAbove(btn) {
    var menu = document.querySelector('nav.menu');
    if (!menu) return;
    var pillEl2 = document.querySelector('.bnav__pill');
    var b = btn.getBoundingClientRect();
    var ref = pillEl2 ? pillEl2.getBoundingClientRect() : b;
    var gap = MQ_DESK.matches ? 25 : 20;
    menu.style.setProperty('--menu-cx', Math.round(ref.left + ref.width / 2) + 'px');
    /* 锚在胶囊顶边(不是按钮顶边):按钮比胶囊矮一圈,按按钮算出来会少 5~10px */
    menu.style.setProperty('--menu-bottom', Math.round(window.innerHeight - ref.top + gap) + 'px');
  }

  /* 拖动中:滑块压住的那一格变高亮(白图标),其余都回普通色。
     这里同时把 is-active 摘掉 —— 滑块已经离开原位置了,原图标不应该还亮着 */
  function markNear(list, idx) {
    (list || items()).forEach(function (el, i) {
      el.classList.remove('is-active');
      el.classList.toggle('is-near', i === idx);
    });
  }
  function clearNear() {
    items().forEach(function (el) { el.classList.remove('is-near'); });
  }

  document.addEventListener('pointerdown', function (e) {
    /* 只有按住「当前这一格」的滑块才能拖 —— 滑块本身 pointer-events:none,
       按在它上面其实是按中当前那一项。按其它图标 = 普通点击,不进入拖拽 */
    var hit = e.target.closest && e.target.closest('.bnav__item.is-active, .bnav__thumb');
    if (!hit) {
      /* 按在别的图标上又拖出去了:记一笔,松手时把这次点击吞掉,免得误跳 */
      var it = e.target.closest && e.target.closest('.bnav__item');
      tap = it ? { id: e.pointerId, x: e.clientX, y: e.clientY } : null;
      return;
    }
    var p = hit.closest('.bnav__pill');
    if (!p) return;
    if (e.pointerType === 'mouse' && e.button !== 0) return;
    var n = navEl();
    var i = parseInt((n && n.style.getPropertyValue('--i')) || '0', 10);
    if (isNaN(i)) i = 0;
    /* 量测只在这里做一次:原来每个 pointermove 都调用 step()/items(),
       等于每帧都强制一次布局 —— 那才是「不跟手」的来源 */
    var s = step();
    var list = items();
    st = { p: p, x: e.clientX, base: i * s, from: i, moved: false, id: e.pointerId,
           step: s, max: (list.length - 1) * s, thumb: thumbEl(),
           items: list, hot: i };
  }, true);

  var rafId = 0, pendingX = 0;
  function flushThumb() {
    rafId = 0;
    var t = st && st.thumb;
    if (t) t.style.transform = 'translateX(' + pendingX + 'px)';
  }

  document.addEventListener('pointermove', function (e) {
    if (!st || e.pointerId !== st.id) return;
    var dx = e.clientX - st.x;
    if (!st.moved) {
      if (Math.abs(dx) < DRAG_MIN) return;
      st.moved = true;
      st.p.classList.add('is-dragging');          /* 拖拽期间关掉毛玻璃,见 CSS 注释 */
      try { st.p.setPointerCapture(e.pointerId); } catch (err) {}
    }
    if (!st.step) return;
    pendingX = Math.max(0, Math.min(st.max, st.base + dx));
    if (!rafId) rafId = requestAnimationFrame(flushThumb);   /* 一帧只写一次样式 */
    var hot = Math.round(pendingX / st.step);
    if (hot !== st.hot) { st.hot = hot; markNear(st.items, hot); }   /* 落点变了才动类名 */
  }, false);

  /* 按在「别的图标」上:拖出 6px 就把松手后那次点击吞掉(不拖还是正常点击跳转) */
  document.addEventListener('pointermove', function (e) {
    if (!tap || e.pointerId !== tap.id) return;
    if (Math.abs(e.clientX - tap.x) + Math.abs(e.clientY - tap.y) > DRAG_MIN) {
      suppressClick = true;
      tap = null;
    }
  }, false);
  document.addEventListener('pointerup', function () { tap = null; }, false);
  document.addEventListener('pointercancel', function () { tap = null; }, false);

  function finish(e, cancelled) {
    if (!st || e.pointerId !== st.id) return;
    var s = step();
    var wasMoved = st.moved, from = st.from, p = st.p, dx = e.clientX - st.x;
    var list = st.items || items();        /* st 下面要置空,先把列表拿出来 */
    st = null;
    p.classList.remove('is-dragging');
    if (rafId) { cancelAnimationFrame(rafId); rafId = 0; }
    clearNear();
    if (!wasMoved) return;                            /* 纯点击:交给链接自己 */

    var idx = from;
    if (!cancelled && s) {
      var max = (items().length - 1) * s;
      idx = Math.round(Math.max(0, Math.min(max, from * s + dx)) / s);
    }
    var t = thumbEl();
    if (t) t.style.transform = '';                    /* 交还给 --i,顺带吸附动画 */
    var n = navEl();
    if (n) n.style.setProperty('--i', idx);
    /* 高亮立刻落到目标那格,不用等 pjax 换完页再闪一下 */
    list.forEach(function (el, i) {
      el.classList.remove('is-near');
      el.classList.toggle('is-active', i === idx);
    });

    suppressClick = true;                             /* 松手后浏览器会补一次 click */
    setTimeout(function () {
      suppressClick = false;
      if (cancelled || idx === from) return;
      var its = items();
      if (its[idx]) its[idx].click();                 /* 走 pjax,不整页重载 */
    }, 0);
  }

  document.addEventListener('pointerup', function (e) { finish(e, false); }, false);
  document.addEventListener('pointercancel', function (e) { finish(e, true); }, false);

  document.addEventListener('click', function (e) {
    if (!suppressClick) return;
    suppressClick = false;
    e.preventDefault();
    e.stopPropagation();
  }, true);

  /* 左端那个三横现在是全站唯一的菜单入口(顶栏那个汉堡已经删掉):
     两端都浮在胶囊正上方 —— 中线对准胶囊中线,底边离胶囊顶边一段间距(桌面 25 / 手机 20) */
  document.addEventListener('click', function (e) {
    var btn = e.target.closest && e.target.closest('.bnav__slot--menu');
    if (!btn) return;
    var menu = document.querySelector('nav.menu');
    if (!menu) return;
    if (menu.classList.contains('hidden')) {
      anchorAbove(btn);                        /* 两端同一套:浮在导航正上方居中 */
      menu.classList.add('is-from-bottom');
      menu.classList.remove('hidden');
    } else {
      menu.classList.add('hidden');
    }
  }, false);

  /* 按钮的 aria-expanded 跟着菜单真实状态走(不管是这里点的、顶栏点的,还是点空白收起的);
     收起时顺手把底部锚定清掉,下次从顶栏打开不会跑到底下 */
  (function () {
    var menu = document.querySelector('nav.menu');
    if (!menu || !window.MutationObserver) return;
    new MutationObserver(function () {
      var b = document.querySelector('.bnav__slot--menu');
      if (b) b.setAttribute('aria-expanded', String(!menu.classList.contains('hidden')));
      if (menu.classList.contains('hidden') && menu.classList.contains('is-from-bottom')) {
        menu.classList.remove('is-from-bottom');
      }
    }).observe(menu, { attributes: true, attributeFilter: ['class'] });
  })();

  /* 鼠标在链接上按下再拖动,Chrome 会当成「拖拽这个链接」并开始原生拖放,
     中间的 pointermove 就断了 —— 这里把导航区的 dragstart 直接取消掉
     (链接上另有 draggable="false",双保险) */
  document.addEventListener('dragstart', function (e) {
    if (e.target.closest && e.target.closest('.bnav')) e.preventDefault();
  }, true);

  /* ---------- 当前项自己跟着 URL 走 ----------
     底部导航现在渲染在 .container 外面(baseof.html),pjax 换页不会再替换它 ——
     好处是位置绝对不闪;代价是服务端渲染的 --i 只在首屏对,之后得自己跟。
     pjax 用 pushState 改地址不会触发 popstate,所以把两个 history 方法包一层派事件。 */
  function normPath(p) { return p.replace(/\/+$/, '') || '/'; }

  function syncActive() {
    var nav = navEl();
    if (!nav) return;
    var here = normPath(location.pathname);
    var list = items();
    var best = -1, bestLen = -1;
    list.forEach(function (a, i) {
      var p = normPath(new URL(a.getAttribute('href'), location.origin).pathname);
      var hit = (p === '/') ? (here === '/') : (here === p || here.indexOf(p + '/') === 0);
      if (hit && p.length > bestLen) { bestLen = p.length; best = i; }
    });
    var matched = best >= 0;
    nav.classList.toggle('bnav--off', !matched);  /* 当前页不在导航里(/about/ 之类):滑块淡出 */
    if (!matched) best = 0;
    nav.style.setProperty('--i', best);
    list.forEach(function (a, i) {
      a.classList.remove('is-near');
      a.classList.toggle('is-active', matched && i === best);
      if (matched && i === best) a.setAttribute('aria-current', 'page');
      else a.removeAttribute('aria-current');
    });
  }

  (function (ps, rs) {
    history.pushState = function () {
      var r = ps.apply(this, arguments);
      document.dispatchEvent(new Event('bnav:url'));
      return r;
    };
    history.replaceState = function () {
      var r = rs.apply(this, arguments);
      document.dispatchEvent(new Event('bnav:url'));
      return r;
    };
  })(history.pushState, history.replaceState);

  document.addEventListener('bnav:url', syncActive);
  window.addEventListener('popstate', syncActive);
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', syncActive);
  } else {
    syncActive();
  }
})();

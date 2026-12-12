/**
 * 网页 ↔ ArkTS 的桥，以及注入到官方页面里的各段脚本。
 *
 * 注意：这里所有 JS 都会被拼成「一整行」再注入，
 * 所以里面**不能写 // 注释**（会把后面整段注释掉），只能用 /* *\/ 或干脆不写。
 */

export class DsBridge {
  onOverlayChanged: (open: boolean) => void = (open: boolean) => {};
  onThemeChanged: (dark: boolean) => void = (dark: boolean) => {};
  onBgChanged: (color: string) => void = (color: string) => {};
  /** 用户拒绝协议后退出应用 */
  onExitApp: () => void = () => {};
  /** 网页把导出文件的 base64 交给原生落盘 */
  onSaveFile: (b64: string, name: string) => void = (b64: string, name: string) => {};

  report(flag: string): void {
    this.onOverlayChanged(flag === '1');
  }

  reportTheme(flag: string): void {
    this.onThemeChanged(flag === '1');
  }

  reportBg(color: string): void {
    this.onBgChanged(color);
  }

  saveFile(b64: string, name: string): void {
    this.onSaveFile(b64, name);
  }

  exitApp(): void {
    this.onExitApp();
  }

}

/** 把 prefers-color-scheme 的变化同步给 ArkTS */
export const THEME_WATCHER_JS: string =
  "(function(){" +
  "  if (window.__dsThemeWatching) { return 'already'; }" +
  "  window.__dsThemeWatching = true;" +
  "  var mq = window.matchMedia('(prefers-color-scheme: dark)');" +
  "  function rep(){ try { dsbridge.reportTheme(mq.matches ? '1' : '0'); } catch (e) { } }" +
  "  if (mq.addEventListener) { mq.addEventListener('change', rep); }" +
  "  rep();" +
  "  return 'ok';" +
  "})()";

/** 周期性上报网页实际底色，供系统栏取色 */
export const BG_REPORTER_JS: string =
  "(function(){" +
  "  if (window.__dsBgWatching) { return 'already'; }" +
  "  window.__dsBgWatching = true;" +
  "  var last = '';" +
  "  function norm(c){ if (!c || c === 'rgba(0, 0, 0, 0)' || c === 'transparent') { return ''; } return c; }" +
  "  function rep(){" +
  "    var root = document.getElementById('root');" +
  "    var el = (root && root.firstElementChild) ? root.firstElementChild : document.body;" +
  "    if (!el) { return; }" +
  "    var c = norm(window.getComputedStyle(el).backgroundColor);" +
  "    if (!c && document.body) { c = norm(window.getComputedStyle(document.body).backgroundColor); }" +
  "    if (!c) { c = 'rgb(255, 255, 255)'; }" +
  "    if (c !== last) { last = c; try { dsbridge.reportBg(c); } catch (e) { } }" +
  "  }" +
  "  setInterval(rep, 150);" +
  "  rep();" +
  "  return 'ok';" +
  "})()";

/** 页面底色刷匀 + 头部/侧栏让出状态栏 */
export function buildImmersiveJs(topVp: number, bottomVp: number): string {
  const t = Math.round(topVp);
  return "(function(){" +
    "  var t = " + t + ";" +
    "  function injectCss(){" +
    "    var id = '__ds_immersive_css';" +
    "    var old = document.getElementById(id);" +
    "    if (old) { return; }" +
    "    var st = document.createElement('style');" +
    "    st.id = id;" +
    "    st.textContent = '[class*=header]{padding-top:' + t + 'px !important;box-sizing:border-box !important;}' +" +
    "      '[class*=sider]{padding-top:' + t + 'px !important;box-sizing:border-box !important;}';" +
    "    document.head.appendChild(st);" +
    "  }" +
    "  function paintBg(){" +
    "    var root = document.getElementById('root');" +
    "    var f = (root && root.firstElementChild) ? root.firstElementChild : document.body;" +
    "    if (!f) { return; }" +
    "    var c = window.getComputedStyle(f).backgroundColor;" +
    "    if (!c || c === 'rgba(0, 0, 0, 0)' || c === 'transparent') {" +
    "      c = document.body ? window.getComputedStyle(document.body).backgroundColor : '#FFFFFF';" +
    "    }" +
    "    if (c && c !== 'rgba(0, 0, 0, 0)') {" +
    "      document.documentElement.style.background = c;" +
    "      if (document.body) { document.body.style.background = c; }" +
    "    }" +
    "  }" +
    "  function apply(){ injectCss(); paintBg(); }" +
    "  window.__dsImmersive = apply;" +
    "  apply();" +
    "  setTimeout(apply, 300);" +
    "  setTimeout(apply, 1200);" +
    "  setInterval(apply, 2000);" +
    "  return 'ok';" +
    "})()";
}

/** 轮询判断是否出现了全屏弹层（决定返回键行为） */
export const OVERLAY_OBSERVER_JS: string =
  "(function(){" +
  "  if (window.__dsOverlayWatching) { return 'already'; }" +
  "  window.__dsOverlayWatching = true;" +
  "  function visible(e) {" +
  "    if (!e) { return false; }" +
  "    var s = window.getComputedStyle(e);" +
  "    if (s.display === 'none' || s.visibility === 'hidden') { return false; }" +
  "    if (parseFloat(s.opacity || '1') < 0.1) { return false; }" +
  "    var r = e.getBoundingClientRect();" +
  "    return r.width > window.innerWidth * 0.55 && r.height > window.innerHeight * 0.55;" +
  "  }" +
  "  function overlayOpen() {" +
  "    if (document.getElementById('__ds_media_overlay')) { return true; }" +
  "    var nodes = document.querySelectorAll('div,section,dialog');" +
  "    for (var i = 0; i < nodes.length; i++) {" +
  "      var e = nodes[i];" +
  "      var s = window.getComputedStyle(e);" +
  "      if (s.position !== 'fixed' && s.position !== 'absolute') { continue; }" +
  "      if (!visible(e)) { continue; }" +
  "      if (e === document.body || e === document.documentElement) { continue; }" +
  "      return true;" +
  "    }" +
  "    return false;" +
  "  }" +
  "  var last = null;" +
  "  function tick(){" +
  "    var v = overlayOpen();" +
  "    if (v !== last) { last = v; try { dsbridge.report(v ? '1' : '0'); } catch (err) { } }" +
  "  }" +
  "  setInterval(tick, 250);" +
  "  tick();" +
  "  return 'ok';" +
  "})()";

/** 关闭弹层：先拆媒体层，再试 Escape / 关闭按钮 */
export const CLOSE_OVERLAY_JS: string =
  "(function(){" +
  "  var mine = document.getElementById('__ds_media_overlay');" +
  "  if (mine) {" +
  "    if (mine.parentNode) { mine.parentNode.removeChild(mine); }" +
  "    document.documentElement.style.background = '';" +
  "    if (document.body) { document.body.style.background = ''; }" +
  "    window.__dsMediaOverlay = false;" +
  "    return 'mine';" +
  "  }" +
  "  var ev = new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', keyCode: 27, which: 27, bubbles: true });" +
  "  document.dispatchEvent(ev);" +
  "  window.dispatchEvent(ev);" +
  "  var sels = ['[class*=close]','[class*=Close]','[aria-label*=close]','[aria-label*=Close]'];" +
  "  for (var i = 0; i < sels.length; i++) {" +
  "    var els = document.querySelectorAll(sels[i]);" +
  "    for (var j = 0; j < els.length; j++) {" +
  "      var el = els[j];" +
  "      if (el && el.offsetParent !== null && el.tagName !== 'HTML') {" +
  "        try { el.click(); return 'clicked'; } catch (e) { }" +
  "      }" +
  "    }" +
  "  }" +
  "  return 'esc';" +
  "})()";

/**
 * 在「通用设置」页底部注入「思考内容自动折叠」开关。
 * 开关状态存 localStorage(ds_auto_collapse)：'1' 开（默认）/ '0' 关。
 */
export function buildThinkingToggleJs(): string {
  return "(function(){" +
    "  if (window.__dsThinkWatching) { return 'already'; }" +
    "  window.__dsThinkWatching = true;" +

    "  function pref(){ try { var v = localStorage.getItem('ds_auto_collapse'); return v === null ? '1' : v; } catch (e) { return '1'; } }" +
    "  function setPref(v){ try { localStorage.setItem('ds_auto_collapse', v); } catch (e) { } }" +

    "  function cellClasses(){" +
    "    var panel = document.querySelector('[role=tabpanel]');" +
    "    if (!panel) { return null; }" +
    "    var all = panel.querySelectorAll('div');" +
    "    for (var i = 0; i < all.length; i++) {" +
    "      var cls = (all[i].className || '') + '';" +
    "      if (cls.indexOf('cell') >= 0 && cls.indexOf('row') >= 0) {" +
    "        var text = all[i].firstElementChild;" +
    "        var label = text ? text.firstElementChild : null;" +
    "        var desc = (text && text.children.length > 1) ? text.children[1] : null;" +
    "        return {" +
    "          cell: cls," +
    "          text: text ? (text.className || '') + '' : ''," +
    "          label: label ? (label.className || '') + '' : ''," +
    "          desc: desc ? (desc.className || '') + '' : ''" +
    "        };" +
    "      }" +
    "    }" +
    "    return null;" +
    "  }" +

    "  function makeCard(cc){" +
    "    var cell = document.createElement('div');" +
    "    cell.id = '__ds_think_card';" +
    "    cell.className = cc.cell;" +
    "    var text = document.createElement('div');" +
    "    text.className = cc.text;" +
    "    var label = document.createElement('div');" +
    "    label.className = cc.label;" +
    "    label.textContent = '思考内容自动折叠';" +
    "    var desc = document.createElement('div');" +
    "    desc.className = cc.desc;" +
    "    desc.textContent = '开启后，思考结束后将自动折叠思考内容';" +
    "    text.appendChild(label); text.appendChild(desc);" +
    "    cell.appendChild(text);" +

    "    var sw = document.createElement('div');" +
    "    var on = pref() === '1';" +
    "    function paint(){" +
    "      sw.style.cssText = 'width:48px;height:28px;border-radius:14px;position:relative;flex:none;' +" +
    "        'transition:background .18s;background:' + (on ? '#34C759' : 'rgba(120,120,128,0.32)') + ';';" +
    "      sw.innerHTML = '';" +
    "      var knob = document.createElement('div');" +
    "      knob.style.cssText = 'position:absolute;top:2px;left:' + (on ? '22px' : '2px') + ';width:24px;height:24px;' +" +
    "        'border-radius:12px;background:#fff;transition:left .18s;box-shadow:0 1px 3px rgba(0,0,0,.25);';" +
    "      sw.appendChild(knob);" +
    "    }" +
    "    paint();" +
    "    sw.addEventListener('click', function(ev){" +
    "      ev.stopPropagation();" +
    "      on = !on; setPref(on ? '1' : '0'); paint(); retuneAll();" +
    "    });" +
    "    cell.appendChild(sw);" +
    "    return cell;" +
    "  }" +

    "  function activeTabText(){" +
    "    var act = document.querySelector('[role=tab][aria-selected=true]');" +
    "    if (!act) { act = document.querySelector('[role=tab][aria-selected=\"true\"]'); }" +
    "    return act ? (act.textContent || '').trim() : '';" +
    "  }" +
    "  function hideCard(){" +
    "    var card = document.getElementById('__ds_think_card');" +
    "    if (card && card.parentNode) { card.parentNode.removeChild(card); }" +
    "  }" +
    "  function syncCard(){" +
    "    var panel = document.querySelector('[role=tabpanel]');" +
    "    if (!panel) { hideCard(); return; }" +
    "    var tab = activeTabText();" +
    "    if (tab === '' || tab.indexOf('通用') < 0) { hideCard(); return; }" +
    "    var card = document.getElementById('__ds_think_card');" +
    "    if (card && card.parentNode === panel && panel.lastElementChild === card) { return; }" +
    "    var cc = cellClasses();" +
    "    if (!cc) { return; }" +
    "    if (card && card.parentNode) { card.parentNode.removeChild(card); }" +
    "    panel.appendChild(makeCard(cc));" +
    "  }" +

    "  function retuneAll(){" +
    "    var areas = document.querySelectorAll('[class*=area]');" +
    "    for (var i = 0; i < areas.length; i++) { areas[i].removeAttribute('__ds_tuned'); }" +
    "    tune();" +
    "  }" +
    "  function tune(){" +
    "    var wantOpen = pref() === '0';" +
    "    var now = pref();" +
    "    var areas = document.querySelectorAll('[class*=area]');" +
    "    for (var i = 0; i < areas.length; i++) {" +
    "      var a = areas[i];" +
    "      if (a.getAttribute('__ds_tuned') === now) { continue; }" +
    "      var title = null;" +
    "      for (var j = 0; j < a.children.length; j++) {" +
    "        if ((((a.children[j].className || '') + '') + '').indexOf('title') >= 0) { title = a.children[j]; break; }" +
    "      }" +
    "      if (!title) { continue; }" +
    "      var t = (title.textContent || '').trim();" +
    "      if (t.indexOf('已思考') !== 0) { continue; }" +
    "      var expanded = a.offsetHeight > 70;" +
    "      a.setAttribute('__ds_tuned', now);" +
    "      if (expanded !== wantOpen) { try { title.click(); } catch (e) { } }" +
    "    }" +
    "  }" +

    "  var pending = false;" +
    "  function schedule(){" +
    "    if (pending) { return; }" +
    "    pending = true;" +
    "    setTimeout(function(){ pending = false; syncCard(); tune(); }, 30);" +
    "  }" +
    "  var mo = new MutationObserver(schedule);" +
    "  mo.observe(document.body, { childList: true, subtree: true });" +
    "  syncCard();" +
    "  return 'ok';" +
    "})()";
}
export function buildMediaOverlayJs(url: string): string {
  const u = JSON.stringify(url);
  return "(function(){" +
    "  function closeAll(){" +
    "    var o = document.getElementById('__ds_media_overlay');" +
    "    if (o && o.parentNode) { o.parentNode.removeChild(o); }" +
    "    document.documentElement.style.background = '';" +
    "    if (document.body) { document.body.style.background = ''; }" +
    "    window.__dsMediaOverlay = false;" +
    "  }" +

    "  function showImg(){" +
    "    var old = document.getElementById('__ds_media_overlay');" +
    "    if (old && old.parentNode) { old.parentNode.removeChild(old); }" +
    "    document.documentElement.style.background = '#000';" +
    "    if (document.body) { document.body.style.background = '#000'; }" +
    "    var d = document.createElement('div');" +
    "    d.id = '__ds_media_overlay';" +
    "    d.style.cssText = 'position:fixed;left:0;top:0;right:0;bottom:0;width:100%;height:100%;background:#000;" +
    "z-index:2147483647;display:flex;align-items:center;justify-content:center;overflow:hidden;" +
    "-webkit-user-select:none;user-select:none;touch-action:none;';" +
    "    var img = document.createElement('img');" +
    "    img.style.cssText = 'max-width:100%;max-height:100%;object-fit:contain;transform-origin:center center;';" +
    "    img.src = " + u + ";" +
    "    d.appendChild(img);" +
    "    var scale = 1, tx = 0, ty = 0;" +
    "    function apply(){ img.style.transform = 'translate(' + tx + 'px,' + ty + 'px) scale(' + scale + ')'; }" +
    "    function dist(t){ var dx = t[0].clientX - t[1].clientX, dy = t[0].clientY - t[1].clientY; return Math.sqrt(dx*dx + dy*dy); }" +
    "    var startDist = 0, startScale = 1, dragging = false, lx = 0, ly = 0;" +
    "    d.addEventListener('touchstart', function(e){" +
    "      if (e.touches.length === 2) { startDist = dist(e.touches); startScale = scale; }" +
    "      else if (e.touches.length === 1 && scale > 1.01) { dragging = true; lx = e.touches[0].clientX; ly = e.touches[0].clientY; }" +
    "    }, { passive: false });" +
    "    d.addEventListener('touchmove', function(e){" +
    "      if (e.touches.length === 2 && startDist > 0) {" +
    "        scale = Math.min(6, Math.max(1, startScale * dist(e.touches) / startDist));" +
    "        if (scale <= 1.01) { tx = 0; ty = 0; }" +
    "        apply(); e.preventDefault();" +
    "      } else if (dragging && e.touches.length === 1) {" +
    "        tx += e.touches[0].clientX - lx; ty += e.touches[0].clientY - ly;" +
    "        lx = e.touches[0].clientX; ly = e.touches[0].clientY;" +
    "        apply(); e.preventDefault();" +
    "      }" +
    "    }, { passive: false });" +
    "    d.addEventListener('touchend', function(e){" +
    "      if (e.touches.length === 0) { dragging = false; startDist = 0; }" +
    "    }, { passive: false });" +
    "    d.addEventListener('dblclick', function(){" +
    "      scale = scale > 1.5 ? 1 : 2.5;" +
    "      if (scale === 1) { tx = 0; ty = 0; }" +
    "      apply();" +
    "    });" +
    "    document.body.appendChild(d);" +
    "    window.__dsMediaOverlay = true;" +
    "  }" +

    "  try {" +
    "    fetch(" + u + ").then(function(r){ return r.blob(); }).then(function(b){" +
    "      var t = (b.type || '').toLowerCase();" +
    "      if (t.indexOf('image') >= 0) { showImg(); }" +
    "      else { closeAll(); }" +
    "    }).catch(function(){ });" +
    "  } catch (e) { }" +
    "  return 'ok';" +
    "})()";
}












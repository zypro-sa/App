/* Zypro storefront — icons, Arabic/English, footer, WhatsApp, quote page.
   Generated data (names, descriptions, categories) is prepended as window.ZYD by build.py */
(function () {
  "use strict";
  var Z = window.ZY || {}, D = window.ZYD;
  var LS = "zy_lang";
  var lang = (function () { try { return localStorage.getItem(LS) === "en" ? "en" : "ar"; } catch (e) { return "ar"; } })();
  var EN = lang === "en";
  Z.lang = lang;

  var esc = function (s) { return String(s == null ? "" : s).replace(/[&<>"']/g, function (c) { return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]; }); };
  var t = function (ar) { return EN ? (D.ui[ar] || ar) : ar; };
  var waUrl = function (text) { return "https://wa.me/" + Z.whatsapp + (text ? "?text=" + encodeURIComponent(text) : ""); };
  var waText = function () { return EN ? "Hello, I would like to ask about Zypro services" : "السلام عليكم، أرغب بالاستفسار عن خدمات Zypro"; };
  var nameOf = function (id, fallback) { id = String(id); return (EN ? D.nameEn[id] : D.nameAr[id]) || fallback; };

  /* ---------- icons ---------- */
  function svg(key, size) {
    var p = D.icons[key] || D.icons.doc;
    return '<svg width="' + (size || 24) + '" height="' + (size || 24) + '" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + p + '</svg>';
  }
  function tileFor(id, big) {
    id = String(id);
    var icon = D.prodIcon[id] || "doc";
    var ag = D.agency[id];
    var label = ag ? ag[EN ? 1 : 0] : (D.prodCat[id] ? (EN ? (D.subcats[D.prodCat[id]] || [D.prodCat[id]])[0] : D.prodCat[id]) : "");
    return '<div class="zy-tile' + (big ? " zy-tile-lg" : "") + '"><span class="zy-tile-ic">' + svg(icon, big ? 44 : 30) + '</span>' + (label ? '<span class="zy-tile-lbl">' + esc(label) + '</span>' : "") + "</div>";
  }

  /* services whose Daftra image is a coloured Zypro tile (not a government logo) */
  var ZY_TILE = { 15: 1, 16: 1, 17: 1, 18: 1, 19: 1, 20: 1, 21: 1, 22: 1, 23: 1, 24: 1, 193: 1, 194: 1, 195: 1, 196: 1, 197: 1, 198: 1, 199: 1, 200: 1, 201: 1, 202: 1, 203: 1, 204: 1 };
  function isPlaceholder(src, id) { return !src || (id && ZY_TILE[id]) || /product_img\.svg|no[-_]?image|placeholder/i.test(src); }

  /* ---------- page transforms ---------- */
  function productCards(root) {
    (root || document).querySelectorAll(".product[data-product-id]").forEach(function (card) {
      if (card.getAttribute("data-zy")) return;
      card.setAttribute("data-zy", "1");
      var id = card.getAttribute("data-product-id");
      var img = card.querySelector("img");
      if (img && isPlaceholder(img.getAttribute("src"), id)) { var w = document.createElement("div"); w.innerHTML = tileFor(id); img.replaceWith(w.firstChild); }
      else if (img) { img.classList.add("zy-logo-img"); img.setAttribute("alt", nameOf(id, card.getAttribute("data-name") || "")); }
      var h = card.querySelector("h6");
      var nm = nameOf(id, null);
      if (h && nm) h.textContent = nm;
      if (nm) card.setAttribute("data-name", nm);
    });
  }
  function productView() {
    var m = location.pathname.match(/product_view\/(\d+)/);
    if (!m) return;
    var id = m[1];
    var sw = document.querySelector(".swiper-slider");
    var mainImg = sw && sw.querySelector("img");
    if (sw && (!mainImg || isPlaceholder(mainImg.getAttribute("src"), id))) { sw.innerHTML = tileFor(id, true); }
    else if (sw) { sw.classList.add("zy-logo-frame"); }
    var h = document.querySelector("#main-content h1");
    var nm = nameOf(id, null);
    if (h && nm) h.textContent = nm;
    var pr = document.querySelector("#main-content .product[data-name]");
    if (pr && nm) pr.setAttribute("data-name", nm);
    var d = document.querySelector(".text-pre-line");
    var cp = D.copy[id];
    if (d && cp) {
      var intro = EN ? cp[2] : cp[0], items = EN ? cp[3] : cp[1];
      d.classList.remove("text-pre-line");
      d.classList.add("zy-desc");
      d.innerHTML = "<p>" + esc(intro) + "</p>" + (items.length ? '<span class="zy-desc-h">' + t("يشمل:") + '</span><ul>' + items.map(function (x) { return '<li><i class="fas fa-check" aria-hidden="true"></i>' + esc(x) + "</li>"; }).join("") + "</ul>" : "");
    }
    if (nm) document.title = nm + " | Zypro";
  }
  function categoryHeader() {
    var m = location.search.match(/[?&]cat_id=(\d+)/);
    var sec = document.getElementById("home-slider-section");
    if (!m || !sec || !D.catCopy[m[1]]) return;
    var cc = D.catCopy[m[1]];
    var h = sec.querySelector("h1"), p = sec.querySelector("p");
    if (h) h.textContent = EN ? cc[2] : cc[0];
    if (p) p.textContent = EN ? cc[3] : cc[1];
    document.title = (EN ? cc[2] : cc[0]) + " | Zypro";
  }
  function categoryTiles() {
    document.querySelectorAll('a[href*="cat_id="] img').forEach(function (img) {
      var a = img.closest("a"); var cid = (a.getAttribute("href").match(/cat_id=(\d+)/) || [])[1];
      var c = D.cats[cid] || ["", "grid"];
      var w = document.createElement("div");
      w.innerHTML = '<div class="zy-tile zy-tile-cat"><span class="zy-tile-ic">' + svg(c[1], 34) + "</span></div>";
      img.replaceWith(w.firstChild);
    });
  }
  function cartSidebar() {
    var box = document.querySelector("#site-sidebar .cart-items");
    if (!box) return;
    var apply = function () {
      box.querySelectorAll(".cart-item[data-id]").forEach(function (it) {
        var id = it.getAttribute("data-id");
        var n = it.querySelector(".cart-item-name"); var nm = nameOf(id, null);
        if (n && nm && n.textContent !== nm) n.textContent = nm;
        var img = it.querySelector("img.cart-item-image");
        if (img && isPlaceholder(img.getAttribute("src"), id) && !it.querySelector(".zy-mini")) {
          var s = document.createElement("span"); s.className = "zy-mini"; s.innerHTML = svg(D.prodIcon[id] || "doc", 22);
          img.style.display = "none"; img.parentNode.insertBefore(s, img);
        }
      });
    };
    apply();
    new MutationObserver(apply).observe(box, { childList: true, subtree: true });
  }

  /* ---------- translation ---------- */
  function translateTree(root) {
    var walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, null);
    var n, list = [];
    while ((n = walker.nextNode())) list.push(n);
    list.forEach(function (node) {
      var p = node.parentNode; if (!p || /^(SCRIPT|STYLE|TEXTAREA)$/.test(p.nodeName)) return;
      var raw = node.nodeValue, k = raw.replace(/\s+/g, " ").trim();
      if (!k) return;
      var v = D.ui[k] || (D.subcats[k] ? D.subcats[k][0] : null) || D.catByName[k];
      if (v) node.nodeValue = raw.replace(raw.trim(), v);
    });
    root.querySelectorAll("[placeholder]").forEach(function (e) { var v = D.ui[e.getAttribute("placeholder").trim()]; if (v) e.setAttribute("placeholder", v); });
    root.querySelectorAll("[aria-label]").forEach(function (e) { var v = D.ui[e.getAttribute("aria-label").trim()]; if (v) e.setAttribute("aria-label", v); });
    root.querySelectorAll("img[alt]").forEach(function (e) { var v = D.ui[e.getAttribute("alt").trim()]; if (v) e.setAttribute("alt", v); });
  }
  function langSwitch() {
    var u = document.querySelector(".zy-user");
    if (!u || u.querySelector(".zy-lang")) return;
    var b = document.createElement("button");
    b.type = "button"; b.className = "zy-lang"; b.lang = EN ? "ar" : "en";
    b.innerHTML = EN ? '<span class="zy-lf">العربية</span><span class="zy-ls">ع</span>' : '<span class="zy-lf">English</span><span class="zy-ls">EN</span>';
    b.setAttribute("aria-label", EN ? "التبديل إلى العربية" : "Switch to English");
    b.addEventListener("click", function () { try { localStorage.setItem(LS, EN ? "ar" : "en"); } catch (e) {} location.reload(); });
    u.insertBefore(b, u.firstChild);
  }

  /* ---------- footer & WhatsApp ---------- */
  function footer() {
    if (document.querySelector(".zy-footer")) return;
    var f = document.createElement("footer");
    f.className = "zy-footer";
    f.innerHTML = '<div class="zy-wrap zy-footer-grid">'
      + '<div style="flex-basis:300px"><img src="https://cdn.jsdelivr.net/gh/zypro-sa/App@a89e3e0e555f1e6a131f665138b5f8b22f55470d/store/daftra/assets/zypro_wordmark_light.png" alt="Zypro" style="height:40px;width:auto;align-self:flex-start">'
      + '<span style="line-height:1.8">' + esc(t("Zypro لخدمات وحلول الأعمال، منشأة سعودية متخصصة في حلول متكاملة لدعم نمو الشركات وامتثالها: المعاملات الحكومية، الموارد البشرية، التأمينات، الامتثال، والاستشارات.")) + "</span></div>"
      + "<div><strong>" + t("روابط") + '</strong><a href="/home">' + t("الرئيسية") + '</a><a href="/contents/products_list">' + t("كل الخدمات") + '</a><a href="' + Z.quotePage + '">' + t("طلب عرض سعر") + '</a><a href="/contents/process_content/contact_us">' + t("تواصل معنا") + "</a></div>"
      + "<div><strong>" + t("تواصل معنا") + '</strong><a href="tel:920002001" dir="ltr" style="align-self:flex-start">920002001</a><a href="mailto:info@zypro.sa" dir="ltr" style="align-self:flex-start">info@zypro.sa</a>'
      + '<a class="zy-wa-link" href="#" style="align-self:flex-start">' + t("واتساب") + "</a><span>" + esc(t("مكتب 403، برج 101 للأعمال، طريق الملك عبدالعزيز، الجبيل")) + "</span></div></div>"
      + '<div class="zy-wrap zy-footer-copy">© ' + new Date().getFullYear() + " " + esc(t("Zypro لخدمات وحلول الأعمال. جميع الحقوق محفوظة.")) + "</div>";
    (document.getElementById("site") || document.body).appendChild(f);
  }
  function whatsapp() {
    document.querySelectorAll(".zy-wa-link").forEach(function (a) { a.href = waUrl(waText()); a.target = "_blank"; a.rel = "noopener"; });
    if (document.querySelector(".zy-wa")) return;
    var wa = document.createElement("a");
    wa.className = "zy-wa"; wa.href = waUrl(waText()); wa.target = "_blank"; wa.rel = "noopener";
    wa.setAttribute("aria-label", EN ? "Chat on WhatsApp" : "تواصل واتساب");
    wa.innerHTML = '<svg width="28" height="28" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M12 2a10 10 0 0 0-8.6 15.1L2 22l5-1.3A10 10 0 1 0 12 2zm0 18.2c-1.5 0-3-.4-4.3-1.2l-.3-.2-3 .8.8-2.9-.2-.3A8.2 8.2 0 1 1 12 20.2zm4.5-6.1c-.2-.1-1.5-.7-1.7-.8-.2-.1-.4-.1-.6.1l-.8 1c-.1.2-.3.2-.5.1a6.7 6.7 0 0 1-3.3-2.9c-.2-.4.2-.4.7-1.3.1-.2 0-.3 0-.4l-.8-1.8c-.2-.5-.4-.4-.6-.4h-.5a1 1 0 0 0-.7.3 3 3 0 0 0-.9 2.2 5.2 5.2 0 0 0 1.1 2.7 11.8 11.8 0 0 0 4.5 4c1.7.7 2.3.8 3.2.6.5-.1 1.5-.6 1.7-1.2.2-.6.2-1.1.1-1.2l-.5-.3z"/></svg>';
    document.body.appendChild(wa);
  }

  /* ---------- header menu: tidy labels and the services dropdown ---------- */
  function navTidy() {
    var nav = document.querySelector(".zy-nav");
    if (!nav) return;
    nav.querySelectorAll("a").forEach(function (a) {
      a.childNodes.forEach(function (n) { if (n.nodeType === 3 && n.nodeValue.indexOf("\u0640") !== -1) n.nodeValue = n.nodeValue.replace(/\u0640/g, ""); });
    });
    var top = Array.prototype.map.call(nav.querySelectorAll(".zy-nav>ul>li>a"), function (a) { return a.getAttribute("href") || ""; });
    nav.querySelectorAll(".dropdown-menu").forEach(function (m) {
      var links = Array.prototype.slice.call(m.querySelectorAll("a.dropdown-item"));
      if (!links.some(function (a) { return /products_list/.test(a.getAttribute("href") || ""); })) return;
      /* categories already in the top bar are not repeated in the dropdown */
      links.forEach(function (a) { var h = a.getAttribute("href"); if (top.indexOf(h) !== -1 && !a.closest("li.dropdown>a")) a.remove(); });
      var has = function (re) { return Array.prototype.some.call(m.querySelectorAll("a"), function (a) { return re.test(a.getAttribute("href") || ""); }); };
      if (!has(/cat_id=24(\D|$)/) && top.every(function (h) { return !/cat_id=24(\D|$)/.test(h); })) {
        var c = document.createElement("a"); c.className = "dropdown-item"; c.href = "/contents/products_list?cat_id=24"; c.textContent = t("الاستشارات"); m.appendChild(c);
      }
      if (!m.querySelector(".zy-all")) {
        var d = document.createElement("div"); d.className = "dropdown-divider"; m.appendChild(d);
        var all = document.createElement("a"); all.className = "dropdown-item zy-all"; all.href = "/contents/products_list"; all.textContent = t("عرض كل الخدمات"); m.appendChild(all);
      }
    });
  }

  /* ---------- favourites (saved in this browser) ---------- */
  var FK = "zy_fav";
  function favList() { try { var a = JSON.parse(localStorage.getItem(FK) || "[]"); return Array.isArray(a) ? a : []; } catch (e) { return []; } }
  function favSave(a) { try { localStorage.setItem(FK, JSON.stringify(a)); } catch (e) {} }
  function isFav(id) { return favList().some(function (x) { return String(x.id) === String(id); }); }
  function heartHTML(id) {
    var on = isFav(id);
    return '<button type="button" class="zy-heart" data-id="' + esc(id) + '" aria-pressed="' + on + '" aria-label="' + t(on ? "حذف من المفضلة" : "أضف للمفضلة") + '"><i class="' + (on ? "fas" : "far") + ' fa-heart" aria-hidden="true"></i></button>';
  }
  function paintHearts() {
    document.querySelectorAll(".zy-heart[data-id]").forEach(function (b) {
      var on = isFav(b.getAttribute("data-id"));
      b.setAttribute("aria-pressed", on);
      b.setAttribute("aria-label", t(on ? "حذف من المفضلة" : "أضف للمفضلة"));
      var i = b.querySelector("i"); if (i) i.className = (on ? "fas" : "far") + " fa-heart";
      var s = b.querySelector("span"); if (s) s.textContent = t(on ? "في المفضلة" : "أضف للمفضلة");
    });
    var n = favList().length;
    document.querySelectorAll(".zy-fav-count").forEach(function (c) { c.textContent = n ? n : ""; });
  }
  function toast(msg) {
    var el = document.createElement("div"); el.className = "zy-toast"; el.setAttribute("role", "status"); el.textContent = msg;
    document.body.appendChild(el); setTimeout(function () { el.remove(); }, 2200);
  }
  function inCart(id) { return (Z.cart || []).some(function (c) { return String(c.id) === String(id); }); }
  /* add one service to the Daftra cart through the store's own add-to-cart handler; calls are queued (Daftra rejects parallel updates) */
  var cartQ = Promise.resolve();
  function addToCart(id) {
    cartQ = cartQ.then(function () {
      return new Promise(function (res) {
        if (inCart(id)) return res();
        var host = document.createElement("div"); host.style.display = "none";
        host.innerHTML = '<div class="product" data-product-id="' + esc(id) + '" data-image="" data-price="0" data-name="' + esc(nameOf(id, "")) + '"><button type="button" class="add-to-cart-btn"></button></div>';
        document.body.appendChild(host);
        var b = host.querySelector(".add-to-cart-btn");
        if (window.jQuery) jQuery(b).trigger("click"); else b.click();
        (Z.cart = Z.cart || []).push({ id: String(id), name: nameOf(id, ""), quantity: 1, image: "" });
        setTimeout(function () { host.remove(); res(); }, 900);
      });
    });
    return cartQ;
  }
  function toggleFav(id, card) {
    var a = favList(), k = String(id), i = -1;
    a.forEach(function (x, n) { if (String(x.id) === k) i = n; });
    if (i >= 0) { a.splice(i, 1); toast(t("أُزيلت من المفضلة")); }
    else {
      var img = card && card.querySelector("img:not([style*='display: none'])");
      if (!img && /product_view/.test(location.pathname)) img = document.querySelector(".swiper-slider img");
      a.unshift({ id: k, name: (card && card.getAttribute("data-name")) || nameOf(k, ""), image: img ? img.getAttribute("src") : "" });
      toast(t("أُضيفت إلى المفضلة"));
    }
    favSave(a); paintHearts(); if (panel && panel.classList.contains("open")) renderFav();
  }
  var panel, ov;
  function renderFav() {
    var a = favList(), list = panel.querySelector(".zy-fav-list"), foot = panel.querySelector(".zy-fav-foot");
    if (!a.length) {
      list.innerHTML = '<li class="zy-fav-empty" style="display:block;border:0"><i class="far fa-heart" aria-hidden="true"></i>' + t("لا توجد خدمات في المفضلة بعد.") + "<br>" + t("اضغط على القلب في أي خدمة لحفظها هنا.") + "</li>";
      foot.style.display = "none"; return;
    }
    foot.style.display = "";
    list.innerHTML = a.map(function (x) {
      var media = isPlaceholder(x.image, x.id) ? '<span class="zy-mini">' + svg(D.prodIcon[String(x.id)] || "doc", 22) + "</span>" : '<img src="' + esc(x.image) + '" alt="">';
      var added = inCart(x.id);
      return "<li>" + media + '<a href="/contents/product_view/' + esc(x.id) + '">' + esc(nameOf(x.id, x.name)) + "</a>"
        + '<button type="button" class="zy-fav-add" data-id="' + esc(x.id) + '"' + (added ? " disabled" : "") + ">" + t(added ? "في السلة" : "أضف للسلة") + "</button>"
        + '<button type="button" class="zy-fav-rm" data-id="' + esc(x.id) + '" aria-label="' + t("حذف من المفضلة") + '"><i class="fas fa-times" aria-hidden="true"></i></button></li>';
    }).join("");
  }
  function openFav(open) {
    panel.classList.toggle("open", open); ov.classList.toggle("open", open);
    if (open) { renderFav(); panel.querySelector(".zy-fav-x").focus(); }
  }
  function favourites() {
    ov = document.createElement("div"); ov.className = "zy-fav-ov";
    panel = document.createElement("aside"); panel.className = "zy-fav-panel";
    panel.setAttribute("role", "dialog"); panel.setAttribute("aria-label", t("المفضلة"));
    panel.innerHTML = '<div class="zy-fav-head"><strong><i class="far fa-heart" aria-hidden="true" style="color:#E0475B;margin-inline-end:8px"></i>' + t("المفضلة") + '</strong><button type="button" class="zy-fav-x" aria-label="' + t("إغلاق") + '"><i class="fas fa-times" aria-hidden="true"></i></button></div>'
      + '<ul class="zy-fav-list"></ul>'
      + '<div class="zy-fav-foot"><button type="button" class="zy-btn zy-btn-navy zy-fav-all">' + t("أضف الكل للسلة") + '</button><a class="zy-btn zy-btn-green" href="' + Z.quotePage + '">' + t("طلب عرض السعر") + "</a></div>";
    document.body.appendChild(ov); document.body.appendChild(panel);
    ov.addEventListener("click", function () { openFav(false); });
    panel.querySelector(".zy-fav-x").addEventListener("click", function () { openFav(false); });
    document.addEventListener("keydown", function (e) { if (e.key === "Escape" && panel.classList.contains("open")) openFav(false); });
    panel.addEventListener("click", function (e) {
      var add = e.target.closest(".zy-fav-add"), rm = e.target.closest(".zy-fav-rm");
      if (add && !add.disabled) { add.disabled = true; add.textContent = t("في السلة"); addToCart(add.getAttribute("data-id")); }
      if (rm) toggleFav(rm.getAttribute("data-id"));
    });
    panel.querySelector(".zy-fav-all").addEventListener("click", function () {
      var ids = favList().map(function (x) { return x.id; }).filter(function (id) { return !inCart(id); });
      panel.querySelectorAll(".zy-fav-add").forEach(function (b) { b.disabled = true; b.textContent = t("في السلة"); });
      ids.forEach(function (id) { addToCart(id); });
      if (ids.length) toast(t("أُضيفت الخدمات إلى السلة"));
    });
    document.querySelectorAll(".zy-fav-btn").forEach(function (b) { b.addEventListener("click", function () { openFav(true); }); });
    document.addEventListener("click", function (e) {
      var h = e.target.closest(".zy-heart"); if (!h) return;
      e.preventDefault(); e.stopPropagation();
      toggleFav(h.getAttribute("data-id"), h.closest(".product"));
    });
    /* heart on every Daftra service card */
    var put = function (root) {
      (root || document).querySelectorAll(".product[data-product-id]").forEach(function (card) {
        if (card.querySelector(".zy-heart") || card.closest("#site-sidebar") || !card.querySelector("a[href*='product_view']")) return;
        var w = document.createElement("div"); w.innerHTML = heartHTML(card.getAttribute("data-product-id"));
        card.insertBefore(w.firstChild, card.firstChild);
      });
    };
    put();
    paintHearts();
  }

  /* ---------- AI assistant (store-chat edge function) ---------- */
  function chat() {
    var preview = false;
    try {
      if (/[?&]chat=1\b/.test(location.search)) localStorage.setItem("zy_chat_preview", "1");
      if (/[?&]chat=0\b/.test(location.search)) localStorage.removeItem("zy_chat_preview");
      preview = localStorage.getItem("zy_chat_preview") === "1";
    } catch (e) {}
    if ((!Z.chat && !preview) || document.querySelector(".zy-ai")) return;
    var endpoint = Z.chatEndpoint || String(Z.quoteEndpoint || "").replace("store-quote", "store-chat");
    var KEY = "zy_chat";
    var hist = [];
    try { hist = JSON.parse(sessionStorage.getItem(KEY) || "[]"); } catch (e) {}
    var save = function () { try { sessionStorage.setItem(KEY, JSON.stringify(hist.slice(-30))); } catch (e) {} };
    var who = null;
    try { who = JSON.parse(localStorage.getItem("zy_chat_who") || "null"); } catch (e) {}
    if (!who || !who.name || !who.company) who = null;
    var ICON = '<svg width="28" height="28" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M10 2.5c.3 0 .55.2.62.48l.9 3.6a5 5 0 0 0 3.65 3.65l3.6.9a.64.64 0 0 1 0 1.24l-3.6.9a5 5 0 0 0-3.65 3.65l-.9 3.6a.64.64 0 0 1-1.24 0l-.9-3.6a5 5 0 0 0-3.65-3.65l-3.6-.9a.64.64 0 0 1 0-1.24l3.6-.9A5 5 0 0 0 8.48 6.58l.9-3.6A.64.64 0 0 1 10 2.5z"/><path d="M18.5 1.5c.17 0 .32.11.36.28l.34 1.3a2 2 0 0 0 1.42 1.42l1.3.34a.37.37 0 0 1 0 .72l-1.3.34a2 2 0 0 0-1.42 1.42l-.34 1.3a.37.37 0 0 1-.72 0l-.34-1.3a2 2 0 0 0-1.42-1.42l-1.3-.34a.37.37 0 0 1 0-.72l1.3-.34a2 2 0 0 0 1.42-1.42l.34-1.3a.37.37 0 0 1 .36-.28z" opacity=".75"/></svg>';
    var btn = document.createElement("button");
    btn.type = "button"; btn.className = "zy-ai"; btn.innerHTML = ICON;
    btn.setAttribute("aria-label", t("مساعد Zypro"));
    var box = document.createElement("section");
    box.className = "zy-ai-panel"; box.setAttribute("role", "dialog"); box.setAttribute("aria-label", t("مساعد Zypro")); box.hidden = true;
    box.innerHTML = '<header class="zy-ai-head"><span class="zy-ai-av">' + ICON + '</span><div><strong>' + t("مساعد Zypro") + '</strong><small>' + t("يجيب عن أسئلتك حول خدماتنا") + '</small></div>'
      + '<button type="button" class="zy-ai-x" aria-label="' + t("إغلاق") + '"><i class="fas fa-times" aria-hidden="true"></i></button></header>'
      + '<div class="zy-ai-log" aria-live="polite"></div>'
      + '<form class="zy-ai-who" novalidate><p>' + t("قبل أن نبدأ، عرّفنا بنفسك:") + '</p>'
      + '<label>' + t("الاسم") + '<input name="n" maxlength="80" autocomplete="name" required></label>'
      + '<label>' + t("اسم الشركة / المؤسسة") + '<input name="c" maxlength="120" autocomplete="organization" required></label>'
      + '<small class="zy-ai-err" hidden>' + t("اكتب الاسم واسم الشركة أو المؤسسة.") + '</small>'
      + '<button type="submit" class="zy-btn zy-btn-green">' + t("ابدأ المحادثة") + '</button></form>'
      + '<form class="zy-ai-form"><input type="text" name="website" tabindex="-1" autocomplete="off" class="zy-hp" aria-hidden="true">'
      + '<textarea rows="1" maxlength="1500" placeholder="' + t("اكتب سؤالك هنا…") + '" aria-label="' + t("اكتب سؤالك هنا…") + '"></textarea>'
      + '<button type="submit" aria-label="' + t("إرسال") + '"><i class="fas fa-paper-plane" aria-hidden="true"></i></button></form>'
      + '<p class="zy-ai-note">' + t("مساعد آلي بالذكاء الاصطناعي وقد يخطئ. للتأكيد") + ' <a class="zy-wa-link" href="' + waUrl(waText()) + '" target="_blank" rel="noopener">' + t("تواصل معنا عبر واتساب") + "</a></p>";
    document.body.appendChild(btn); document.body.appendChild(box);
    var log = box.querySelector(".zy-ai-log"), form = box.querySelector(".zy-ai-form"), ta = form.querySelector("textarea"), send = form.querySelector("button[type=submit]");

    function md(txt) {
      var lines = esc(txt).replace(/\*\*(.+?)\*\*/g, "<strong>$1</strong>").split(/\n/), out = "", inList = false;
      lines.forEach(function (l) {
        var m = l.match(/^\s*(?:[-•*]|\d+[.)])\s+(.*)$/);
        if (m) { if (!inList) { out += "<ul>"; inList = true; } out += "<li>" + m[1] + "</li>"; }
        else { if (inList) { out += "</ul>"; inList = false; } if (l.trim()) out += "<p>" + l + "</p>"; }
      });
      return out + (inList ? "</ul>" : "");
    }
    function svcHTML(ids) {
      return '<div class="zy-ai-svcs">' + ids.map(function (id) {
        var added = inCart(id);
        return '<div class="zy-ai-svc"><a href="/contents/product_view/' + esc(id) + '">' + esc(nameOf(id, D.nameBase[String(id)] || "")) + "</a>"
          + '<button type="button" data-id="' + esc(id) + '"' + (added ? " disabled" : "") + ">" + t(added ? "في السلة" : "أضف للسلة") + "</button></div>";
      }).join("") + (ids.length ? '<a class="zy-ai-go" href="' + Z.quotePage + '">' + t("طلب عرض السعر") + " ←</a>" : "") + "</div>";
    }
    function render() {
      var html = "";
      box.classList.toggle("zy-ai-need", !who);
      if (!who) {
        html += '<div class="zy-ai-msg zy-ai-bot">' + md(t("أهلاً بك في Zypro! أنا المساعد الآلي، أجيب عن أسئلتك حول خدماتنا وأقترح عليك المناسب لمنشأتك.")) + "</div>";
      } else if (!hist.length) {
        html += '<div class="zy-ai-msg zy-ai-bot">' + md(t("أهلاً") + " " + who.name.split(/\s+/)[0] + "! " + t("اسألني عن أي خدمة أو اكتب وضع منشأتك وأقترح عليك الخدمات المناسبة.")) + "</div>"
          + '<div class="zy-ai-quick">' + ["أحتاج تسجيل مورد في أرامكو", "ما الخدمات التي تحتاجها منشأة جديدة؟", "أريد تجديد إقامة موظف", "ما الفرق بين الباقات؟"].map(function (q) {
            return '<button type="button">' + esc(t(q)) + "</button>"; }).join("") + "</div>";
      }
      hist.forEach(function (m) {
        html += '<div class="zy-ai-msg ' + (m.role === "user" ? "zy-ai-me" : "zy-ai-bot") + '">' + (m.role === "user" ? "<p>" + esc(m.content).replace(/\n/g, "<br>") + "</p>" : md(m.content)) + "</div>";
        if (m.services && m.services.length) html += svcHTML(m.services);
        if (m.lead) html += '<div class="zy-ai-lead"><i class="fas fa-check-circle" aria-hidden="true"></i> ' + t("سجّلنا طلبك") + (m.lead.number ? " #" + esc(m.lead.number) : "") + " · " + t("سيتواصل معك فريقنا قريباً") + "</div>";
      });
      log.innerHTML = html;
      log.scrollTop = log.scrollHeight;
    }
    function busy(on) {
      send.disabled = on; ta.disabled = on;
      var w = log.querySelector(".zy-ai-typing");
      if (on && !w) { w = document.createElement("div"); w.className = "zy-ai-msg zy-ai-bot zy-ai-typing"; w.innerHTML = "<span></span><span></span><span></span>"; log.appendChild(w); log.scrollTop = log.scrollHeight; }
      if (!on && w) w.remove();
    }
    function ask(q) {
      q = String(q || "").trim(); if (!q || !who) return;
      hist.push({ role: "user", content: q.slice(0, 1500) }); save(); render(); busy(true);
      var page = (document.querySelector("#main-content h1") || {}).textContent || document.title;
      fetch(endpoint, { method: "POST", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ messages: hist.map(function (m) { return { role: m.role, content: m.content }; }), visitor: who, lang: EN ? "en" : "ar", page: String(page).trim().slice(0, 150), website: form.website.value }) })
        .then(function (r) { return r.json().then(function (j) { return { ok: r.ok, status: r.status, j: j }; }); })
        .then(function (res) {
          if (!res.ok || !res.j.reply) throw res;
          hist.push({ role: "assistant", content: res.j.reply, services: res.j.services || [], lead: res.j.lead || null });
        })
        .catch(function (res) {
          var msg = res && res.status === 429 ? t("وصلت للحد المسموح من الرسائل مؤقتاً. حاول لاحقاً أو تواصل معنا عبر واتساب.")
            : t("تعذر الرد الآن. حاول مرة أخرى أو تواصل معنا عبر واتساب.");
          hist.push({ role: "assistant", content: msg, err: true });
        })
        .then(function () {
          hist = hist.filter(function (m, i) { return !m.err || i === hist.length - 1; });
          save(); busy(false); render(); ta.focus();
        });
    }
    function open(on) {
      box.hidden = !on; btn.classList.toggle("on", on); document.body.classList.toggle("zy-ai-open", on);
      if (on) { render(); setTimeout(function () { (who ? ta : box.querySelector(".zy-ai-who input")).focus(); }, 50); }
    }
    var wf = box.querySelector(".zy-ai-who");
    wf.addEventListener("submit", function (e) {
      e.preventDefault();
      var n = wf.n.value.trim().replace(/\s+/g, " "), c = wf.c.value.trim().replace(/\s+/g, " ");
      var ok = n.length >= 2 && c.length >= 2 && !/\d{5,}/.test(n + c);
      wf.querySelector(".zy-ai-err").hidden = ok;
      if (!ok) return;
      who = { name: n, company: c };
      try { localStorage.setItem("zy_chat_who", JSON.stringify(who)); } catch (er) {}
      render(); ta.focus();
    });
    btn.addEventListener("click", function () { open(box.hidden); });
    box.querySelector(".zy-ai-x").addEventListener("click", function () { open(false); btn.focus(); });
    document.addEventListener("keydown", function (e) { if (e.key === "Escape" && !box.hidden) open(false); });
    form.addEventListener("submit", function (e) { e.preventDefault(); var q = ta.value; ta.value = ""; ta.style.height = ""; ask(q); });
    ta.addEventListener("keydown", function (e) { if (e.key === "Enter" && !e.shiftKey) { e.preventDefault(); form.requestSubmit ? form.requestSubmit() : form.dispatchEvent(new Event("submit")); } });
    ta.addEventListener("input", function () { ta.style.height = ""; ta.style.height = Math.min(ta.scrollHeight, 120) + "px"; });
    log.addEventListener("click", function (e) {
      var q = e.target.closest(".zy-ai-quick button"); if (q) { ask(q.textContent); return; }
      var a = e.target.closest(".zy-ai-svc button");
      if (a && !a.disabled) { a.disabled = true; a.textContent = t("في السلة"); addToCart(a.getAttribute("data-id")); }
    });
  }

  /* ---------- quote page ---------- */
  function quotePage() {
    var main = document.getElementById("main-content");
    if (!main) return;
    Array.prototype.forEach.call(main.children, function (ch) { if (ch.tagName !== "SCRIPT" && ch.tagName !== "STYLE") ch.style.display = "none"; });
    document.title = (EN ? "Request a Quote" : "طلب عرض سعر") + " | Zypro";
    var items = (Z.cart || []).map(function (it) { return { id: it.id, name: nameOf(it.id, it.name), qty: it.quantity || it.qty || 1, image: it.image || "" }; });
    document.body.classList.add("zy-quote-page");
    var opened = Date.now();
    var box = document.createElement("section");
    box.className = "zy-wrap zy-q";
    main.appendChild(box);

    if (!items.length) {
      box.innerHTML = '<div class="zy-card" style="align-items:center;text-align:center;padding:48px 24px">'
        + '<h1 class="zy-h2">' + t("سلة طلب عرض السعر فارغة") + "</h1>"
        + '<p class="zy-sub">' + t("أضف خدمة أو أكثر من صفحة الخدمات، ثم ارجع هنا لإرسال طلب عرض السعر.") + "</p>"
        + '<a class="zy-btn zy-btn-green" href="/contents/products_list" style="margin-top:12px">' + t("تصفح الخدمات") + "</a></div>";
      return;
    }
    var list = items.map(function (it, i) {
      return '<article class="zy-card"><div style="display:flex;align-items:center;gap:12px">'
        + (isPlaceholder(it.image, it.id) ? '<span class="zy-mini zy-mini-lg">' + svg(D.prodIcon[String(it.id)] || "doc", 24) + "</span>" : '<img class="zy-q-logo" src="' + esc(it.image) + '" alt="">')
        + '<strong style="font-size:17px;flex:1">' + esc(it.name) + (it.qty > 1 ? " ×" + esc(it.qty) : "") + "</strong>"
        + '<button type="button" class="zy-rm" data-i="' + i + '" aria-label="' + t("حذف الخدمة") + '" style="width:44px;height:44px;border-radius:12px;border:1px solid var(--zy-line);background:#fff;color:var(--zy-muted)"><i class="fas fa-trash-alt" aria-hidden="true"></i></button></div>'
        + '<label class="zy-field">' + t("تفاصيل وملاحظات هذه الخدمة") + '<textarea rows="2" data-note="' + i + '" placeholder="' + t("مثال: أول تسجيل، أو لدينا حساب سابق ونحتاج تحديثه") + '"></textarea></label></article>';
    }).join("");
    var fld = function (label, name, extra) { return '<label class="zy-field">' + t(label) + "<input name=\"" + name + "\" " + (extra || "") + "></label>"; };
    box.innerHTML = '<div style="margin-bottom:24px"><h1 class="zy-h2" style="font-size:32px">' + t("طلب عرض سعر") + "</h1>"
      + '<p class="zy-sub">' + t("اكتب تفاصيل كل خدمة وبيانات التواصل، ويصلك عرض سعر واحد لكل الخدمات.") + "</p></div>"
      + '<div class="zy-q-grid"><div class="zy-q-items"><div style="display:flex;justify-content:space-between;align-items:center"><h2 style="margin:0;font-size:20px;font-weight:700">' + t("الخدمات المطلوبة") + ' (<span class="zy-n">' + items.length + '</span>)</h2><a href="/contents/products_list" style="font-weight:600">+ ' + t("أضف خدمة") + "</a></div>" + list + "</div>"
      + '<form class="zy-q-side" novalidate style="position:relative"><div class="zy-q-head"><h2>' + t("بيانات التواصل") + '</h2><span>' + t("نتواصل معك بعرض السعر على الجوال والبريد") + '</span></div><div class="zy-q-body">'
      + fld("اسم المنشأة", "company", 'autocomplete="organization"')
      + fld("الاسم *", "name", 'required autocomplete="name"')
      + '<div style="display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:12px">' + fld("الجوال *", "phone", 'type="tel" dir="ltr" required placeholder="05XXXXXXXX" autocomplete="tel"') + fld("المدينة", "city", 'autocomplete="address-level2"') + "</div>"
      + fld("البريد الإلكتروني", "email", 'type="email" dir="ltr" autocomplete="email"')
      + '<label class="zy-field">' + t("ملاحظات عامة") + '<textarea name="notes" rows="3" placeholder="' + t("أي تفاصيل تساعدنا في تجهيز العرض") + '"></textarea></label>'
      + '<input name="website" tabindex="-1" autocomplete="off" aria-hidden="true" style="position:absolute;top:0;inset-inline-start:0;width:1px;height:1px;padding:0;border:0;opacity:0;overflow:hidden;clip:rect(0 0 0 0);pointer-events:none">'
      + '<div class="zy-err" role="alert"></div>'
      + '<button type="submit" class="zy-btn zy-btn-green" style="font-size:18px">' + t("إرسال طلب عرض السعر") + "</button>"
      + '<span style="font-size:13px;color:var(--zy-muted);text-align:center">' + t("لا يلزم دفع الآن. يصلك العرض للموافقة أولاً.") + "</span></div></form></div>";

    box.addEventListener("click", function (e) {
      var b = e.target.closest(".zy-rm"); if (!b) return;
      var it = items[+b.getAttribute("data-i")]; if (!it) return;
      window.jQuery && jQuery.ajax({ url: "/carts/remove_from_cart/" + it.id, dataType: "JSON" });
      it.removed = true; b.closest(".zy-card").remove();
      var left = items.filter(function (x) { return !x.removed; }).length;
      box.querySelector(".zy-n").textContent = left;
      var tc = document.getElementById("totalCart"); if (tc) tc.textContent = left || "";
      if (!left) location.reload();
    });
    var form = box.querySelector("form"), err = box.querySelector(".zy-err"), btn = form.querySelector("button[type=submit]");
    form.addEventListener("submit", function (e) {
      e.preventDefault(); err.textContent = "";
      var f = form.elements, phone = f.phone.value.replace(/\D/g, "");
      if (!f.name.value.trim()) { err.textContent = t("اكتب الاسم."); f.name.focus(); return; }
      if (phone.length < 9) { err.textContent = t("اكتب رقم جوال صحيح."); f.phone.focus(); return; }
      var send = items.filter(function (x) { return !x.removed; }).map(function (x) {
        var n = box.querySelector('[data-note="' + items.indexOf(x) + '"]');
        return { id: x.id, name: D.nameAr[String(x.id)] || x.name, qty: x.qty, note: n ? n.value : "" };
      });
      btn.disabled = true; btn.textContent = t("جارٍ الإرسال...");
      fetch(Z.quoteEndpoint, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({
        company: f.company.value, name: f.name.value, phone: f.phone.value, email: f.email.value, city: f.city.value,
        notes: (EN ? "[English store] " : "") + f.notes.value, website: f.website.value, t: Math.round((Date.now() - opened) / 1000), items: send
      }) }).then(function (r) { return r.json().then(function (j) { return { ok: r.ok, j: j }; }); }).then(function (res) {
        if (!res.ok) throw new Error((res.j && res.j.error) || "server");
        send.forEach(function (x) { window.jQuery && jQuery.ajax({ url: "/carts/remove_from_cart/" + x.id, dataType: "JSON" }); });
        var tc = document.getElementById("totalCart"); if (tc) tc.textContent = "";
        var num = res.j.number ? '<strong dir="ltr">#' + esc(res.j.number) + "</strong>" : "";
        box.innerHTML = '<div class="zy-card" style="align-items:center;text-align:center;padding:56px 24px;max-width:640px;margin:0 auto">'
          + '<span style="width:80px;height:80px;border-radius:26px;background:var(--zy-green);color:var(--zy-ink);display:flex;align-items:center;justify-content:center;font-size:36px"><i class="fas fa-check" aria-hidden="true"></i></span>'
          + '<h1 class="zy-h2" style="font-size:30px">' + t("وصلنا طلبك") + "</h1>"
          + '<p class="zy-sub" style="font-size:17px;line-height:1.8">' + (num ? t("رقم الطلب") + " " + num + ". " : "") + t("سنراجع التفاصيل ونتواصل معك بعرض السعر قريباً.") + "</p>"
          + '<div style="display:flex;gap:10px;flex-wrap:wrap;justify-content:center"><a class="zy-btn zy-btn-navy" href="/home">' + t("العودة للرئيسية") + '</a><a class="zy-btn zy-btn-green" target="_blank" rel="noopener" href="' + waUrl((EN ? "Hello, I submitted a quote request" : "السلام عليكم، أرسلت طلب عرض سعر") + (res.j.number ? " #" + res.j.number : "")) + '">' + t("تابع عبر واتساب") + "</a></div></div>";
        window.scrollTo(0, 0);
      }).catch(function (x) {
        btn.disabled = false; btn.textContent = t("إرسال طلب عرض السعر");
        err.textContent = x.message === "rate_limited" ? t("أرسلت عدة طلبات خلال وقت قصير. حاول لاحقاً أو تواصل معنا عبر واتساب.") : t("تعذر إرسال الطلب. حاول مرة أخرى أو تواصل معنا عبر واتساب.");
      });
    });
  }

  window.ZYX = { EN: EN, t: t, esc: esc, svg: svg, isPlaceholder: isPlaceholder, tileFor: tileFor, nameOf: nameOf, heartHTML: heartHTML, addToCart: addToCart };

  /* ---------- run ---------- */
  function run() {
    try {
      if (/^\/(home)?$/.test(location.pathname)) document.body.classList.add("zy-home");
      var cb = document.getElementById("checkout-btn");
      if (cb) { cb.setAttribute("href", Z.quotePage); var sp = cb.querySelector("span"); if (sp) sp.textContent = t("طلب عرض السعر"); }
      document.querySelectorAll(".sort-filter option").forEach(function (o) { if (/price/i.test(o.value) || /السعر/.test(o.textContent)) o.remove(); });
      document.querySelectorAll(".sort-filter select").forEach(function (sel) { if (!sel.options.length) { var c = sel.closest(".col") || sel.closest(".sort-filter"); if (c) c.style.visibility = "hidden"; } });
      productCards(); productView(); categoryHeader(); categoryTiles(); cartSidebar();
      footer(); whatsapp(); favourites(); langSwitch(); navTidy(); chat();
      if (location.pathname.indexOf("/request_quote") !== -1) quotePage();
      if (EN) {
        document.documentElement.lang = "en"; document.documentElement.dir = "ltr";
        document.body.classList.remove("rtl"); document.body.classList.add("zy-en");
        translateTree(document.body);
        document.querySelectorAll(".zy-user span").forEach(function (sp) { sp.textContent = sp.textContent.replace(/^\s*مرحباً/, "Welcome,"); });
        if (/home/.test(location.pathname) || location.pathname === "/") document.title = "Zypro | Business Services & Solutions";
        var es = document.querySelector(".empty-cart-text"); if (es) es.textContent = "Your basket is empty";
      }
    } finally {
      document.documentElement.classList.remove("zy-pending");
    }
  }
  if (document.readyState !== "loading") run(); else document.addEventListener("DOMContentLoaded", run);
})();

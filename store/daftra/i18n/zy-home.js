/* Zypro storefront — home category rows + general services finder.
   Uses window.ZYD (data) and window.ZYX (helpers exported by zy-core.js). */
(function () {
  "use strict";
  var D = window.ZYD, X = window.ZYX, Z = window.ZY || {};
  if (!D || !X) return;
  var EN = X.EN, t = X.t, esc = X.esc, svg = X.svg;

  var ROWS = [
    { cat: 5, ar: "خدمات مميزة" },
    { cat: 1, ar: "الباقات" },
    { cat: 12, ar: "حلول الأعمال" },
    { cat: 24, ar: "الاستشارات" },
    { cat: 13, ar: "خدمات المستثمرين" },
    { cat: 11, ar: "خدمات التأمين" }
  ];

  function nm(id) { id = String(id); return (EN ? D.nameEn[id] : (D.nameAr[id] || D.nameBase[id])) || D.nameBase[id] || ""; }

  /* ---------- product card (same hooks as Daftra cards: add-to-cart works) ---------- */
  function cardHTML(p) {
    var media = X.isPlaceholder(p.image, p.id) ? X.tileFor(p.id)
      : '<img class="zy-logo-img" src="' + esc(p.image) + '" alt="' + esc(nm(p.id)) + '" loading="lazy">';
    return '<div class="zy-cardx product" data-zy="1" data-product-id="' + esc(p.id) + '" data-image="' + esc(p.image) + '" data-price="0" data-name="' + esc(nm(p.id)) + '">'
      + '<a href="/contents/product_view/' + esc(p.id) + '" class="zy-cardx-link">' + media + "<h3>" + esc(nm(p.id)) + "</h3></a>"
      + '<span class="zy-price-note">' + t("السعر حسب الطلب") + "</span>"
      + '<button type="button" class="add-to-cart-btn btn btn-primary btn-sm zy-add"><i class="fal fa-plus" aria-hidden="true"></i> ' + t("أضف لطلب عرض السعر") + "</button>"
      + "</div>";
  }
  function skeleton(n) { var s = ""; for (var i = 0; i < n; i++) s += '<div class="zy-cardx zy-skel"><span></span><span></span><span></span></div>'; return s; }

  function fetchCat(cat, limit) {
    var key = "zy_cat_" + cat + "_" + (limit || 4);
    try {
      var c = JSON.parse(sessionStorage.getItem(key) || "null");
      if (c && Date.now() - c.t < 45 * 60 * 1000) return Promise.resolve(c.list);
    } catch (e) {}
    return fetchCatNet(cat, limit).then(function (list) {
      try { sessionStorage.setItem(key, JSON.stringify({ t: Date.now(), list: list })); } catch (e) {}
      return list;
    });
  }
  function fetchCatNet(cat, limit) {
    return fetch("/contents/products_list?cat_id=" + cat + "&limit=" + (limit || 4), { credentials: "same-origin" })
      .then(function (r) { return r.text(); })
      .then(function (h) {
        var d = new DOMParser().parseFromString(h, "text/html");
        return Array.prototype.map.call(d.querySelectorAll("[data-product-id]"), function (e) {
          return { id: e.getAttribute("data-product-id"), image: e.getAttribute("data-image") || "" };
        }).slice(0, limit || 4);
      });
  }

  function homeRows() {
    var mount = document.getElementById("zy-home-rows");
    if (!mount) return;
    var html = "";
    ROWS.forEach(function (r) {
      var c = D.cats[String(r.cat)] || [r.ar, "grid"];
      html += '<section class="zy-row" data-cat="' + r.cat + '"><div class="zy-row-head">'
        + '<h2 class="zy-row-title"><span class="zy-row-ic">' + svg(c[1], 20) + "</span>" + esc(EN ? c[0] : r.ar) + "</h2>"
        + '<a class="zy-row-all" href="/contents/products_list?cat_id=' + r.cat + '">' + t("عرض الكل") + ' <span aria-hidden="true">' + (EN ? "→" : "←") + "</span></a></div>"
        + '<div class="zy-grid">' + skeleton(4) + "</div></section>";
    });
    mount.innerHTML = html;
    var load = function (sec) {
      if (sec.getAttribute("data-loaded")) return;
      sec.setAttribute("data-loaded", "1");
      fetchCat(sec.getAttribute("data-cat"), 4).then(function (list) {
        var g = sec.querySelector(".zy-grid");
        if (!list.length) { sec.remove(); return; }
        g.innerHTML = list.map(cardHTML).join("");
      }).catch(function () { sec.remove(); });
    };
    mount.querySelectorAll(".zy-row").forEach(load);
  }

  /* ---------- searchable dropdown ---------- */
  var uid = 0;
  function Combo(label, placeholder, onPick) {
    var id = "zyc" + (++uid);
    var el = document.createElement("div");
    el.className = "zy-combo";
    el.innerHTML = '<span class="zy-combo-lbl" id="' + id + 'l">' + esc(label) + "</span>"
      + '<button type="button" class="zy-combo-btn" aria-haspopup="listbox" aria-expanded="false" aria-labelledby="' + id + 'l ' + id + 'v"><span id="' + id + 'v" class="zy-combo-val">' + esc(placeholder) + '</span><i class="fas fa-chevron-down" aria-hidden="true"></i></button>'
      + '<div class="zy-combo-pop" hidden><input type="search" class="zy-combo-q" placeholder="' + t("ابحث…") + '" aria-label="' + esc(label) + '"><ul role="listbox" class="zy-combo-list"></ul></div>';
    var btn = el.querySelector(".zy-combo-btn"), pop = el.querySelector(".zy-combo-pop"), q = el.querySelector(".zy-combo-q"), ul = el.querySelector("ul"), val = el.querySelector(".zy-combo-val");
    var items = [], value = null;
    function render() {
      var s = q.value.trim().toLowerCase();
      var vis = items.filter(function (it) { return !s || it.label.toLowerCase().indexOf(s) !== -1 || (it.alt || "").toLowerCase().indexOf(s) !== -1; });
      ul.innerHTML = vis.length ? vis.map(function (it) {
        return '<li role="option" tabindex="-1" data-v="' + esc(it.value) + '" aria-selected="' + (it.value === value) + '">' + esc(it.label) + (it.hint ? '<small>' + esc(it.hint) + "</small>" : "") + "</li>";
      }).join("") : '<li class="zy-combo-empty">' + t("لا توجد نتائج") + "</li>";
    }
    function open(o) {
      pop.hidden = !o; btn.setAttribute("aria-expanded", String(o)); el.classList.toggle("open", o);
      if (o) { q.value = ""; render(); setTimeout(function () { q.focus(); }, 0); }
    }
    btn.addEventListener("click", function () { if (!btn.disabled) open(pop.hidden); });
    q.addEventListener("input", render);
    q.addEventListener("keydown", function (e) {
      if (e.key === "Escape") { open(false); btn.focus(); }
      if (e.key === "Enter") { e.preventDefault(); var f = ul.querySelector("li[data-v]"); if (f) f.click(); }
      if (e.key === "ArrowDown") { e.preventDefault(); var f2 = ul.querySelector("li[data-v]"); if (f2) f2.focus(); }
    });
    ul.addEventListener("keydown", function (e) {
      var li = e.target.closest("li"); if (!li) return;
      if (e.key === "ArrowDown" && li.nextElementSibling) { e.preventDefault(); li.nextElementSibling.focus(); }
      if (e.key === "ArrowUp") { e.preventDefault(); (li.previousElementSibling || q).focus(); }
      if (e.key === "Enter") { e.preventDefault(); li.click(); }
      if (e.key === "Escape") { open(false); btn.focus(); }
    });
    ul.addEventListener("click", function (e) {
      var li = e.target.closest("li[data-v]"); if (!li) return;
      var it = items.filter(function (x) { return x.value === li.getAttribute("data-v"); })[0];
      api.set(it ? it.value : null); open(false); btn.focus(); onPick(value);
    });
    document.addEventListener("click", function (e) { if (!el.contains(e.target)) open(false); });
    var api = {
      el: el,
      setItems: function (list) { items = list; btn.disabled = !list.length; api.set(null); },
      set: function (v) {
        value = v;
        var it = items.filter(function (x) { return x.value === v; })[0];
        val.textContent = it ? it.label : placeholder; el.classList.toggle("has", !!it);
      },
      get: function () { return value; }
    };
    return api;
  }

  /* ---------- general services finder ---------- */
  function finder(mount, compact) {
    var T = D.tax;
    var L = function (o) { return EN ? o[1] : o[0]; };
    var picked = [];   // service ids
    var box = document.createElement("section");
    box.className = "zy-finder" + (compact ? " zy-finder-compact" : "");
    box.innerHTML = '<div class="zy-finder-head"><span class="zy-finder-ic">' + svg("grid", 26) + '</span><div><h2>' + t("الخدمات العامة: اختر خدمتك") + "</h2><p>"
      + t("حدّد الجهة ثم التصنيف ثم الخدمة، أو ابحث مباشرة. يمكنك إضافة أكثر من خدمة ومن أكثر من جهة.") + "</p></div></div>"
      + '<div class="zy-finder-search"><i class="fas fa-search" aria-hidden="true"></i><input type="search" placeholder="' + t("ابحث باسم الخدمة، مثل: تجديد الإقامة") + '" aria-label="' + t("ابحث باسم الخدمة") + '"><ul class="zy-finder-hits" hidden></ul></div>'
      + '<div class="zy-finder-grid"></div>'
      + '<div class="zy-finder-actions"><button type="button" class="zy-btn zy-btn-green zy-f-add" disabled><i class="fas fa-plus" aria-hidden="true"></i> ' + t("أضف الخدمة") + "</button></div>"
      + '<div class="zy-picked" hidden><div class="zy-picked-head"><strong>' + t("الخدمات المختارة") + ' (<span class="zy-pc">0</span>)</strong></div><ul class="zy-picked-list"></ul>'
      + '<div class="zy-picked-actions"><button type="button" class="zy-btn zy-btn-navy zy-f-cart">' + t("أضف المختارة لسلة الطلب") + '</button><button type="button" class="zy-btn zy-btn-green zy-f-quote">' + t("اطلب عرض السعر") + "</button></div></div>";
    mount.appendChild(box);
    var grid = box.querySelector(".zy-finder-grid"), addBtn = box.querySelector(".zy-f-add");
    var cA = Combo(t("الجهة"), t("اختر الجهة"), function (v) { fillMains(v); });
    var cM = Combo(t("التصنيف الرئيسي"), t("اختر التصنيف"), function (v) { fillSubs(v); });
    var cS = Combo(t("التصنيف الفرعي"), t("اختر التصنيف الفرعي"), function (v) { fillServices(v); });
    var cX = Combo(t("الخدمة المطلوبة"), t("اختر الخدمة"), function () { addBtn.disabled = !cX.get(); });
    [cA, cM, cS, cX].forEach(function (c) { grid.appendChild(c.el); });
    cA.setItems(T.map(function (a, i) { return { value: String(i), label: L(a) }; }));
    cM.setItems([]); cS.setItems([]); cX.setItems([]);

    function agency() { return T[+cA.get()]; }
    function fillMains(v) {
      var a = T[+v]; cM.setItems(a ? a[3].map(function (m, i) { return { value: String(i), label: L(m) }; }) : []);
      cS.setItems([]); cX.setItems([]); addBtn.disabled = true;
      if (a && a[3].length === 1) { cM.set("0"); fillSubs("0"); }
    }
    function fillSubs(v) {
      var a = agency(), m = a && a[3][+v];
      cS.setItems(m ? m[2].map(function (s, i) { return { value: String(i), label: L(s) }; }) : []);
      cX.setItems([]); addBtn.disabled = true;
      if (m && m[2].length === 1) { cS.set("0"); fillServices("0"); }
    }
    function fillServices(v) {
      var a = agency(), m = a && a[3][+cM.get()], s = m && m[2][+v];
      cX.setItems(s ? s[2].map(function (id) { return { value: String(id), label: nm(id) }; }) : []);
      addBtn.disabled = true;
    }
    function pathOf(id) {
      for (var i = 0; i < T.length; i++) for (var j = 0; j < T[i][3].length; j++) for (var k = 0; k < T[i][3][j][2].length; k++)
        if (T[i][3][j][2][k][2].indexOf(+id) !== -1) return [i, j, k];
      return null;
    }
    function add(id) {
      id = String(id);
      if (picked.indexOf(id) === -1) picked.push(id);
      renderPicked();
    }
    function renderPicked() {
      var w = box.querySelector(".zy-picked"), ul = box.querySelector(".zy-picked-list");
      w.hidden = !picked.length; box.querySelector(".zy-pc").textContent = picked.length;
      ul.innerHTML = picked.map(function (id) {
        var p = pathOf(id), a = p ? T[p[0]] : null;
        return '<li><span class="zy-mini">' + svg(a ? a[2] : "doc", 20) + '</span><div><strong>' + esc(nm(id)) + "</strong><small>" + esc(a ? L(a) + " · " + L(a[3][p[1]][2][p[2]]) : "") + '</small></div><button type="button" class="zy-rm-p" data-id="' + id + '" aria-label="' + t("حذف الخدمة") + '"><i class="fas fa-times" aria-hidden="true"></i></button></li>';
      }).join("");
    }
    addBtn.addEventListener("click", function () { if (cX.get()) { add(cX.get()); cX.set(null); addBtn.disabled = true; } });
    box.querySelector(".zy-picked-list").addEventListener("click", function (e) {
      var b = e.target.closest(".zy-rm-p"); if (!b) return;
      picked = picked.filter(function (x) { return x !== b.getAttribute("data-id"); }); renderPicked();
    });

    /* global search across all general services */
    var all = [];
    T.forEach(function (a) { a[3].forEach(function (m) { m[2].forEach(function (s) { s[2].forEach(function (id) { all.push({ id: String(id), text: (nm(id) + " " + (D.nameBase[String(id)] || "") + " " + (D.nameEn[String(id)] || "")).toLowerCase(), where: L(a) + " · " + L(s) }); }); }); }); });
    var sIn = box.querySelector(".zy-finder-search input"), hits = box.querySelector(".zy-finder-hits");
    sIn.addEventListener("input", function () {
      var s = sIn.value.trim().toLowerCase();
      if (s.length < 2) { hits.hidden = true; return; }
      var words = s.split(/\s+/);
      var res = all.filter(function (x) { return words.every(function (w) { return x.text.indexOf(w) !== -1; }); }).slice(0, 12);
      hits.innerHTML = res.length ? res.map(function (x) { return '<li><button type="button" data-id="' + x.id + '"><strong>' + esc(nm(x.id)) + "</strong><small>" + esc(x.where) + '</small><span class="zy-hit-add">' + t("إضافة") + "</span></button></li>"; }).join("") : '<li class="zy-combo-empty">' + t("لا توجد نتائج") + "</li>";
      hits.hidden = false;
    });
    hits.addEventListener("click", function (e) { var b = e.target.closest("button[data-id]"); if (!b) return; add(b.getAttribute("data-id")); sIn.value = ""; hits.hidden = true; });
    document.addEventListener("click", function (e) { if (!box.querySelector(".zy-finder-search").contains(e.target)) hits.hidden = true; });

    /* add picked services to the Daftra cart (uses the store's own add-to-cart handler) */
    function pushToCart(done) {
      var inCart = (Z.cart || []).map(function (c) { return String(c.id); });
      var queue = picked.filter(function (id) { return inCart.indexOf(id) === -1; });
      picked = []; renderPicked();
      var host = document.createElement("div"); host.style.display = "none"; document.body.appendChild(host);
      var next = function () {
        if (!queue.length) { host.remove(); setTimeout(done || function () {}, 400); return; }
        var id = queue.shift();
        host.innerHTML = '<div class="product" data-product-id="' + id + '" data-image="" data-price="0" data-name="' + esc(nm(id)) + '"><button type="button" class="add-to-cart-btn"></button></div>';
        var b = host.querySelector(".add-to-cart-btn");
        if (window.jQuery) jQuery(b).trigger("click"); else b.click();
        (Z.cart = Z.cart || []).push({ id: id, name: nm(id), quantity: 1, image: "" });
        setTimeout(next, 900);   // one request at a time: Daftra rejects parallel cart updates
      };
      next();
    }
    box.querySelector(".zy-f-cart").addEventListener("click", function () { pushToCart(); });
    box.querySelector(".zy-f-quote").addEventListener("click", function () { pushToCart(function () { location.href = Z.quotePage; }); });
  }

  function run() {
    homeRows();
    var teaser = document.getElementById("zy-finder-home");
    if (teaser) finder(teaser, true);
    if (/products_list/.test(location.pathname) && /(^|[?&])cat_id=4(&|$)/.test(location.search)) {
      var sec = document.getElementById("products-section");
      if (sec) {
        var m = document.createElement("div"); m.className = "zy-wrap"; m.style.paddingBlock = "28px";
        sec.parentNode.insertBefore(m, sec);
        finder(m, false);
        sec.style.display = "none";
        var sub = document.querySelector("#home-slider-section #home-categories-section");
        if (sub) sub.style.display = "none";
      }
    }
  }
  if (document.readyState !== "loading") run(); else document.addEventListener("DOMContentLoaded", run);
})();

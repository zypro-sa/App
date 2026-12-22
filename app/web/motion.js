/* Zypro — منتج الفيديو الدعائي (موشن غرافيك) داخل المتصفح.
   يُستدعى من التطبيق: window.zyproMakeVideo(jsonString) → Promise<string> ('done' | 'cancelled' | 'error:...')
   يرسم المشاهد على canvas، ويمزج التعليق الصوتي (mp3 من Azure) مع المؤثرات والموسيقى، ويسجّل بـ MediaRecorder.
   يعرض نافذة فوق التطبيق: معاينة أثناء الإنتاج، ثم مشغّل الفيديو مع «تنزيل» و«مشاركة». */
(function () {
  'use strict';
  var NAVY = '#34343F', GREEN = '#18C894', WARN = '#F2994A', INK = '#141821', SOFT = '#D6D8DE', MINT_TXT = '#7FE5C4';
  var ACC_RGB = '24,200,148', ACC_LIGHT = '#3BE0AE', ACC_DARK = '#0E9C72';
  // هوية الفيديو من لوحة التحكم: اللون الأساسي ومشتقاته
  function setAccent(hex) {
    var m = /^#?([0-9a-f]{6})$/i.exec(String(hex || '').trim());
    if (!m) return;
    var n = parseInt(m[1], 16), r = n >> 16 & 255, g = n >> 8 & 255, b = n & 255;
    function mix(t, k) { return '#' + [r, g, b].map(function (c) { return Math.round(c + (t - c) * k).toString(16).padStart(2, '0'); }).join(''); }
    GREEN = '#' + m[1]; ACC_RGB = r + ',' + g + ',' + b; ACC_LIGHT = mix(255, 0.22); ACC_DARK = mix(0, 0.28); MINT_TXT = mix(255, 0.45);
  }
  var FONT = '"IBM Plex Sans Arabic", system-ui, sans-serif';

  function loadFonts() {
    if (!document.getElementById('zy-motion-font')) {
      var l = document.createElement('link');
      l.id = 'zy-motion-font'; l.rel = 'stylesheet';
      l.href = 'https://fonts.googleapis.com/css2?family=IBM+Plex+Sans+Arabic:wght@400;600;700&display=swap';
      document.head.appendChild(l);
    }
    var icons = new FontFace('ZyMaterialIcons', 'url(assets/fonts/MaterialIcons-Regular.otf)');
    document.fonts.add(icons);
    return Promise.all([
      icons.load().catch(function () {}),
      document.fonts.load('700 60px "IBM Plex Sans Arabic"').catch(function () {}),
      document.fonts.load('600 60px "IBM Plex Sans Arabic"').catch(function () {}),
      document.fonts.load('400 60px "IBM Plex Sans Arabic"').catch(function () {}),
    ]).then(function () { return new Promise(function (r) { setTimeout(r, 150); }); });
  }
  function loadImage(src) {
    return new Promise(function (res) { var i = new Image(); i.crossOrigin = 'anonymous'; i.onload = function () { res(i); }; i.onerror = function () { res(null); }; i.src = src; });
  }
  // قصّ الصمت في بداية ونهاية مقطع التعليق (ملفات TTS فيها صمت يطيل الفجوات بين المشاهد)
  function trimSilence(ac, buf) {
    if (!buf) return buf;
    var ch = buf.numberOfChannels, n = buf.length, thr = 0.012, first = n, last = 0;
    for (var c = 0; c < ch; c++) {
      var d = buf.getChannelData(c), i;
      for (i = 0; i < n; i++) if (Math.abs(d[i]) > thr) { if (i < first) first = i; break; }
      for (i = n - 1; i >= 0; i--) if (Math.abs(d[i]) > thr) { if (i > last) last = i; break; }
    }
    if (first >= last) return buf;
    var padS = Math.round(0.06 * buf.sampleRate);
    first = Math.max(0, first - padS); last = Math.min(n - 1, last + padS);
    var out = ac.createBuffer(ch, last - first + 1, buf.sampleRate);
    for (var c2 = 0; c2 < ch; c2++) out.getChannelData(c2).set(buf.getChannelData(c2).subarray(first, last + 1));
    return out;
  }
  function b64ToBuf(b64) { var s = atob(b64), a = new Uint8Array(s.length); for (var i = 0; i < s.length; i++) a[i] = s.charCodeAt(i); return a.buffer; }

  /* ---------- easing ---------- */
  function clamp(x) { return x < 0 ? 0 : x > 1 ? 1 : x; }
  function easeOut(x) { x = clamp(x); return 1 - Math.pow(1 - x, 3); }
  function easeBack(x) { x = clamp(x); var c1 = 1.70158, c3 = c1 + 1; return 1 + c3 * Math.pow(x - 1, 3) + c1 * Math.pow(x - 1, 2); }
  function appear(t, at, dur) { return easeOut((t - at) / (dur || 0.55)); }

  /* ---------- text ---------- */
  function wrap(ctx, text, maxW) {
    var words = String(text || '').split(/\s+/).filter(Boolean), lines = [], cur = '';
    words.forEach(function (w) { var t = cur ? cur + ' ' + w : w; if (ctx.measureText(t).width > maxW && cur) { lines.push(cur); cur = w; } else cur = t; });
    if (cur) lines.push(cur);
    return lines;
  }

  function Renderer(cfg, canvas, wm, durs, vdur) {
    var W = canvas.width, H = canvas.height, s = Math.min(W, H) / 1080, ctx = canvas.getContext('2d');
    var rtl = cfg.lang !== 'en', story = H > W;
    var wide = W > H * 1.2;
    // العريض 16:9: عمود محتوى بعرض ثابت في الوسط بدل سطور طويلة جدًا
    var pad = wide ? (W - 1240 * s) / 2 : 84 * s;
    var startX = rtl ? W - pad : pad;
    var starts = []; var acc = 0; durs.forEach(function (d) { starts.push(acc); acc += d; });
    this.total = acc;

    function setFont(size, weight) { ctx.font = (weight || 400) + ' ' + Math.round(size * s) + 'px ' + FONT; }
    function textLines(lines, y, size, weight, color, align, lh, alpha, dy) {
      setFont(size, weight);
      ctx.fillStyle = color; ctx.globalAlpha = alpha; ctx.direction = rtl ? 'rtl' : 'ltr';
      ctx.textAlign = align === 'center' ? 'center' : (rtl ? 'right' : 'left'); ctx.textBaseline = 'top';
      var x = align === 'center' ? W / 2 : startX;
      lines.forEach(function (l, i) { ctx.fillText(l, x, y + dy + i * size * s * lh); });
      ctx.globalAlpha = 1;
      return lines.length * size * s * lh;
    }
    function measure(text, size, weight, maxW) { setFont(size, weight); return wrap(ctx, text, maxW); }
    function circleIcon(cx, cy, d, code, t0, t, pulse, warn) {
      var P = warn ? ['#FFC27A', '#F2994A', '#C96A1E', '242,153,74'] : [ACC_LIGHT, GREEN, ACC_DARK, ACC_RGB];
      var k = easeBack((t - t0) / 0.6), a = clamp((t - t0) / 0.3);
      if (a <= 0) return;
      var r = d / 2 * (0.6 + 0.4 * k);
      ctx.globalAlpha = a;
      var halo = r * (1.28 + (pulse ? 0.05 * Math.sin((t - t0) * 2.8) : 0));
      ctx.fillStyle = 'rgba(' + P[3] + ',0.12)'; ctx.beginPath(); ctx.arc(cx, cy, halo, 0, Math.PI * 2); ctx.fill();
      var g = ctx.createRadialGradient(cx - r * .4, cy - r * .5, r * .1, cx, cy, r);
      g.addColorStop(0, P[0]); g.addColorStop(.55, P[1]); g.addColorStop(1, P[2]);
      var gl = ctx.createRadialGradient(cx, cy, r * .85, cx, cy, r + 60 * s);
      gl.addColorStop(0, 'rgba(' + P[3] + ',0.40)'); gl.addColorStop(1, 'rgba(' + P[3] + ',0)');
      ctx.fillStyle = gl; ctx.beginPath(); ctx.arc(cx, cy, r + 60 * s, 0, Math.PI * 2); ctx.fill();
      ctx.fillStyle = g; ctx.beginPath(); ctx.arc(cx, cy, r, 0, Math.PI * 2); ctx.fill();
      if (code) {
        ctx.fillStyle = INK; ctx.textAlign = 'center'; ctx.textBaseline = 'middle'; ctx.direction = 'ltr';
        ctx.font = Math.round(r * 1.0) + 'px ZyMaterialIcons';
        ctx.fillText(String.fromCodePoint(code), cx, cy + r * 0.02);
      }
      // لمعة صغيرة
      ctx.fillStyle = 'rgba(' + P[3] + ',0.7)';
      var sp = r * 0.12 * (0.8 + 0.2 * Math.sin(t * 5));
      star(cx - r * 1.25, cy - r * 0.2, sp);
      ctx.globalAlpha = 1;
    }
    function star(x, y, r) { ctx.beginPath(); for (var i = 0; i < 8; i++) { var ang = i * Math.PI / 4, rr = i % 2 ? r * .35 : r; ctx.lineTo(x + Math.cos(ang) * rr, y + Math.sin(ang) * rr); } ctx.closePath(); ctx.fill(); }
    function roundRect(x, y, w, h, r) { ctx.beginPath(); ctx.moveTo(x + r, y); ctx.arcTo(x + w, y, x + w, y + h, r); ctx.arcTo(x + w, y + h, x, y + h, r); ctx.arcTo(x, y + h, x, y, r); ctx.arcTo(x, y, x + w, y, r); ctx.closePath(); }

    // الخلفية (التدرّج والنقاط) تُرسم مرة واحدة في طبقتين ثم تُنسخ كل إطار: أخف بكثير على الجوال
    var glowCache = null, dotsCache = null, MARGIN = 40 * s;
    function buildBg() {
      glowCache = document.createElement('canvas'); glowCache.width = W; glowCache.height = H + 2 * MARGIN;
      var c = glowCache.getContext('2d');
      c.fillStyle = NAVY; c.fillRect(0, 0, W, glowCache.height);
      var gx = rtl ? W * 0.12 : W * 0.88, gy = MARGIN + H * 1.02;
      var g = c.createRadialGradient(gx, gy, 0, gx, gy, Math.max(W, H) * .65);
      g.addColorStop(0, 'rgba(' + ACC_RGB + ',0.26)'); g.addColorStop(1, 'rgba(' + ACC_RGB + ',0)');
      c.fillStyle = g; c.fillRect(0, 0, W, glowCache.height);
      dotsCache = document.createElement('canvas'); dotsCache.width = Math.ceil(340 * s); dotsCache.height = Math.ceil(310 * s);
      var d = dotsCache.getContext('2d'), gap = 26 * s;
      for (var y = gap; y < 300 * s; y += gap) for (var x = gap; x < 320 * s; x += gap) {
        var fx = rtl ? 1 - x / (320 * s) : x / (320 * s), fade = (fx + (1 - y / (300 * s))) / 2;
        d.fillStyle = 'rgba(' + ACC_RGB + ',' + (0.28 * fade).toFixed(3) + ')';
        d.beginPath(); d.arc(x, y, 4 * s * (0.4 + fade * .6), 0, Math.PI * 2); d.fill();
      }
    }
    function background(t) {
      if (!glowCache) buildBg();
      ctx.drawImage(glowCache, 0, -MARGIN - Math.sin(t * .4) * 30 * s);
      ctx.drawImage(dotsCache, rtl ? 0 : W - 320 * s, 0);
    }
    function progress(t) {
      var n = durs.length, gap = 10 * s, x0 = 40 * s, w = (W - 2 * x0 - gap * (n - 1)) / n;
      for (var i = 0; i < n; i++) {
        var x = rtl ? W - x0 - (i + 1) * w - i * gap : x0 + i * (w + gap);
        ctx.fillStyle = 'rgba(255,255,255,0.22)'; roundRect(x, PY, w, 8 * s, 4 * s); ctx.fill();
        var p = clamp((t - starts[i]) / durs[i]);
        if (p > 0) { ctx.fillStyle = '#fff'; roundRect(rtl ? x + w * (1 - p) : x, PY, w * p, 8 * s, 4 * s); ctx.fill(); }
      }
    }
    // المناطق الآمنة: تطبيقات Reels/TikTok/Snap تغطي أعلى الشاشة الطولية وأسفلها (الاسم والوصف والأزرار)
    var PY = (story ? 150 : 26) * s, FY = H - (story ? 300 : 70) * s;
    function footer(alpha) {
      if (alpha <= 0) return;
      ctx.globalAlpha = alpha;
      var y = FY;
      if (wm) { var h = 60 * s, w = wm.width * h / wm.height; ctx.drawImage(wm, rtl ? W - pad - w : pad, y - h / 2, w, h); }
      setFont(34, 600); ctx.fillStyle = '#D6D8DE'; ctx.direction = 'ltr'; ctx.textBaseline = 'middle';
      ctx.textAlign = rtl ? 'left' : 'right';
      var B = cfg.brand || {};
      if (B.contact !== false) ctx.fillText([B.url || 'www.zypro.sa', B.phone || '920002001'].filter(Boolean).join('  ·  '), rtl ? pad : W - pad, y);
      ctx.globalAlpha = 1;
    }
    // ترجمة متحركة كلمة بكلمة (تعمل والصوت مغلق): مقاطع قصيرة من ٢–٣ كلمات تظهر مع التعليق،
    // والكلمة المنطوقة الآن بالأخضر. التوقيت تقديري حسب طول كل كلمة ووقفات الفواصل داخل مدة صوت المشهد.
    var capCache = {};
    function capPlan(text, i) {
      var key = i + '|' + text;
      if (capCache[key]) return capCache[key];
      var clean = String(text).replace(/[\u064B-\u0652\u0670\u0640]/g, '');
      var words = clean.split(/\s+/).filter(Boolean);
      var wts = words.map(function (w) { return w.replace(/[^\p{L}\p{N}]/gu, '').length + 2 + (/[،,.؛;:!?؟]$/.test(w) ? 4 : 0); });
      var sum = wts.reduce(function (a, b) { return a + b; }, 0) || 1;
      var span = vdur[i] > 0 ? vdur[i] : Math.max(1, durs[i] - 0.6), acc = 0;
      var times = wts.map(function (w) { var a = acc; acc += w; return [a / sum * span, acc / sum * span]; });
      var fs = story ? 58 : 50, maxW = W - 2 * pad - 60 * s, chunks = [], cur = [];
      setFont(fs, 700);
      words.forEach(function (w, k) {
        var t = cur.map(function (x) { return words[x]; }).concat(w).join(' ');
        if (cur.length && (cur.length >= 3 || ctx.measureText(t).width > maxW)) { chunks.push(cur); cur = []; }
        cur.push(k);
        if (/[،,.؛;:!?؟]$/.test(w)) { chunks.push(cur); cur = []; }
      });
      if (cur.length) chunks.push(cur);
      return (capCache[key] = { words: words, times: times, chunks: chunks, fs: fs });
    }
    var VO_DELAY = 0.15;
    function caption(text, a, tl, i) {
      if (!cfg.captions || !text || a <= 0) return;
      var P = capPlan(text, i), tv = tl - VO_DELAY;
      if (tv < 0 || !P.words.length) return;
      // المقطع الحالي: آخر مقطع بدأت أول كلماته
      var ci = 0;
      for (var c = 0; c < P.chunks.length; c++) if (P.times[P.chunks[c][0]][0] <= tv) ci = c;
      var ch = P.chunks[ci], last = P.times[ch[ch.length - 1]][1];
      if (ci === P.chunks.length - 1 && tv > last + 0.6) return; // انتهى الكلام في هذا المشهد
      var since = tv - P.times[ch[0]][0], pop = 0.9 + 0.1 * easeBack(since / 0.22), ca = clamp(since / 0.12);
      setFont(P.fs, 700);
      var sp = ctx.measureText(' ').width, ws = ch.map(function (k) { return ctx.measureText(P.words[k]).width; });
      var lineW = ws.reduce(function (x, y) { return x + y; }, 0) + sp * (ch.length - 1);
      var fit = Math.min(1, (W - 2 * pad - 40 * s) / lineW);
      var bh = P.fs * s * 1.7, cy = FY - 90 * s - bh / 2;
      ctx.save();
      ctx.globalAlpha = a * ca;
      ctx.translate(W / 2, cy); ctx.scale(pop * fit, pop * fit);
      ctx.fillStyle = 'rgba(10,12,18,0.62)'; roundRect(-lineW / 2 - 30 * s, -bh / 2, lineW + 60 * s, bh, 22 * s); ctx.fill();
      ctx.textBaseline = 'middle'; ctx.direction = rtl ? 'rtl' : 'ltr'; ctx.textAlign = rtl ? 'right' : 'left';
      var x = rtl ? lineW / 2 : -lineW / 2;
      ch.forEach(function (k, n) {
        var on = tv >= P.times[k][0] - 0.02, now = on && tv < P.times[k][1];
        ctx.fillStyle = now ? GREEN : on ? '#fff' : 'rgba(255,255,255,0.55)';
        ctx.fillText(P.words[k], x, 2 * s);
        x += (rtl ? -1 : 1) * (ws[n] + sp);
      });
      ctx.restore();
    }

    function scene(sc, t, i) {
      // المشهد الأول يبدأ مكتملًا: الإطار الأول هو صورة الغلاف في واتساب وإنستقرام
      var tl0 = t; if (i === 0) t += 1.6;
      var fadeIn = i === 0 ? 1 : clamp(tl0 / 0.35), fadeOut = clamp((durs[i] - tl0) / 0.35), A = Math.min(fadeIn, fadeOut);
      var maxW = W - 2 * pad, D;
      ctx.save(); ctx.globalAlpha = 1;
      if (sc.k === 'hook' || sc.k === 'title') {
        var big = sc.k === 'hook';
        var tl = measure(sc.text, big ? (story ? 108 : 96) : (story ? 96 : 84), 700, maxW);
        var sl = sc.sub ? measure(sc.sub, story ? 48 : 42, 400, maxW) : [];
        D = (big ? (story ? 500 : 340) : (story ? 380 : 260)) * s;
        var tagH = sc.tag ? 70 * s : 0;
        var th = tl.length * (big ? (story ? 108 : 96) : (story ? 96 : 84)) * s * 1.28, sh = sl.length * (story ? 48 : 42) * s * 1.55;
        var gap = 50 * s, totalH = tagH + (big ? D + gap : 0) + th + (sl.length ? 24 * s + sh : 0) + (!big ? gap + D : 0);
        var y = (H - totalH) / 2 - 20 * s;
        if (sc.tag) {
          var ta = appear(t, 0.05);
          setFont(32, 600); var tw = ctx.measureText(sc.tag).width + 60 * s;
          ctx.globalAlpha = ta * A; ctx.fillStyle = 'rgba(' + ACC_RGB + ',0.18)'; roundRect(rtl ? W - pad - tw : pad, y + (1 - ta) * 20 * s, tw, 58 * s, 29 * s); ctx.fill();
          ctx.fillStyle = MINT_TXT; ctx.textAlign = 'center'; ctx.textBaseline = 'middle'; ctx.direction = rtl ? 'rtl' : 'ltr';
          ctx.fillText(sc.tag, (rtl ? W - pad - tw / 2 : pad + tw / 2), y + 29 * s + (1 - ta) * 20 * s);
          y += tagH;
        }
        if (big) { ctx.globalAlpha = A; circleIcon(W / 2, y + D / 2, D, sc.icon, 0.35, t, true); y += D + gap; }
        var a1 = appear(t, big ? 0.6 : 0.12);
        y += textLines(tl, y, big ? (story ? 108 : 96) : (story ? 96 : 84), 700, '#fff', 'start', 1.28, a1 * A, (1 - a1) * 40 * s);
        if (sl.length) { var a2 = appear(t, big ? 0.9 : 0.45); y += 24 * s + textLines(sl, y + 24 * s, story ? 48 : 42, 400, SOFT, 'start', 1.55, a2 * A, (1 - a2) * 30 * s); }
        if (!big) { ctx.globalAlpha = A; circleIcon(W / 2, y + gap + D / 2, D, sc.icon, 0.7, t, true, sc.tone === 'warn'); }
      } else if (sc.k === 'list') {
        var items = sc.items || [], hs = story ? 78 : 70, is = story ? 52 : 46;
        var hl = measure(sc.text, hs, 700, maxW);
        var cr0 = is * s * 0.78, textW = maxW - cr0 * 2 - 30 * s;
        // حجم خط واحد لكل البنود: نصغّره حتى يكفي كل بند سطران بلا قصّ
        var fs = is, rows;
        for (;;) {
          setFont(fs, 600);
          rows = items.map(function (it) { return wrap(ctx, it, textW); });
          if (fs <= is * 0.78 || rows.every(function (r) { return r.length <= 2; })) break;
          fs -= 2;
        }
        rows = rows.map(function (r) { return r.length > 2 ? [r[0], r.slice(1).join(' ')] : r; });
        var lineH = fs * s * 1.25;
        var rowHs = rows.map(function (r) { return Math.max(is * s * 1.9, r.length * lineH + is * s * 0.75); });
        var total = hl.length * hs * s * 1.3 + 50 * s + rowHs.reduce(function (a, b) { return a + b; }, 0);
        var y2 = (H - total) / 2 - 30 * s;
        var ah = appear(t, 0.1);
        y2 += textLines(hl, y2, hs, 700, '#fff', 'start', 1.3, ah * A, (1 - ah) * 30 * s) + 50 * s;
        var span = Math.max(0.5, durs[i] - 1.1);
        var rowY = y2;
        items.forEach(function (it, j) {
          var at = 0.5 + j * span / items.length, a = appear(t, at, 0.45), k = easeBack((t - at - 0.05) / 0.45);
          var cy = rowY + is * s * 0.65, cr = cr0, lines = rows[j];
          rowY += rowHs[j];
          var cx = rtl ? W - pad - cr : pad + cr;
          var isX = sc.mark === 'x';
          ctx.globalAlpha = A * clamp(k); ctx.fillStyle = isX ? WARN : GREEN; ctx.beginPath(); ctx.arc(cx, cy, cr * Math.max(0, k), 0, Math.PI * 2); ctx.fill();
          ctx.strokeStyle = INK; ctx.lineWidth = 7 * s; ctx.lineCap = 'round'; ctx.lineJoin = 'round';
          if (k > 0.3) {
            ctx.beginPath();
            if (isX) { var e = cr * .34; ctx.moveTo(cx - e, cy - e); ctx.lineTo(cx + e, cy + e); ctx.moveTo(cx + e, cy - e); ctx.lineTo(cx - e, cy + e); }
            else { ctx.moveTo(cx - cr * .42, cy + cr * .02); ctx.lineTo(cx - cr * .1, cy + cr * .34); ctx.lineTo(cx + cr * .45, cy - cr * .32); }
            ctx.stroke();
          }
          setFont(fs, 600); ctx.globalAlpha = A * a; ctx.fillStyle = '#fff'; ctx.textBaseline = 'middle'; ctx.direction = rtl ? 'rtl' : 'ltr';
          ctx.textAlign = rtl ? 'right' : 'left';
          var tx = rtl ? W - pad - cr * 2 - 30 * s : pad + cr * 2 + 30 * s;
          lines.forEach(function (ln, li) { ctx.fillText(ln, tx + (rtl ? -1 : 1) * (1 - a) * 30 * s, cy + li * lineH); });
        });
      } else if (sc.k === 'ba') {
        // قبل وبعد: بطاقتان متتاليتان؛ «قبل» باهتة بعلامة ×، ثم «بعد» خضراء بعلامة ✓
        var labs = sc.labels || {}, fsB = story ? 46 : 40, rowH = fsB * s * 1.55, cardPad = 30 * s, headH = 64 * s;
        var cards = [{ items: sc.before || [], label: labs.before || 'قبل', good: false, at: 0.15 }, { items: sc.after || [], label: labs.after || 'بعد', good: true, at: Math.max(1.2, durs[i] * 0.42) }];
        var innerW = maxW - 2 * cardPad - fsB * s * 1.6;
        setFont(fsB, 600);
        cards.forEach(function (c) { c.rows = c.items.map(function (it) { var l = wrap(ctx, it, innerW); return l.length > 2 ? [l[0], l.slice(1).join(' ')] : l; }); c.h = headH + cardPad * 2 + c.rows.reduce(function (a, r) { return a + r.length * rowH; }, 0); });
        var gapB = 36 * s, totB = cards[0].h + cards[1].h + gapB, yb = (H - totB) / 2 - 30 * s;
        cards.forEach(function (c) {
          var ca = appear(t, c.at, 0.5), col = c.good ? GREEN : WARN, rgb = c.good ? ACC_RGB : '242,153,74';
          ctx.globalAlpha = A * ca;
          var dy = (1 - ca) * 40 * s;
          ctx.fillStyle = c.good ? 'rgba(' + ACC_RGB + ',0.12)' : 'rgba(255,255,255,0.05)'; roundRect(pad, yb + dy, maxW, c.h, 26 * s); ctx.fill();
          ctx.strokeStyle = 'rgba(' + rgb + ',' + (c.good ? 0.7 : 0.35) + ')'; ctx.lineWidth = 3 * s; ctx.stroke();
          setFont(34, 700); var lw2 = ctx.measureText(c.label).width + 50 * s;
          ctx.fillStyle = col; roundRect(rtl ? W - pad - cardPad - lw2 : pad + cardPad, yb + dy + cardPad, lw2, 52 * s, 26 * s); ctx.fill();
          ctx.fillStyle = INK; ctx.textAlign = 'center'; ctx.textBaseline = 'middle'; ctx.direction = rtl ? 'rtl' : 'ltr';
          ctx.fillText(c.label, rtl ? W - pad - cardPad - lw2 / 2 : pad + cardPad + lw2 / 2, yb + dy + cardPad + 27 * s);
          var ry = yb + dy + cardPad + headH + 10 * s;
          c.rows.forEach(function (r, j) {
            var ia = appear(t, c.at + 0.3 + j * 0.28, 0.4), mx = rtl ? W - pad - cardPad - fsB * s * 0.45 : pad + cardPad + fsB * s * 0.45, my = ry + fsB * s * 0.55;
            ctx.globalAlpha = A * ca * ia;
            ctx.strokeStyle = col; ctx.lineWidth = 6 * s; ctx.lineCap = 'round'; ctx.lineJoin = 'round'; ctx.beginPath();
            var e2 = fsB * s * 0.26;
            if (c.good) { ctx.moveTo(mx - e2, my); ctx.lineTo(mx - e2 * .25, my + e2 * .8); ctx.lineTo(mx + e2 * 1.1, my - e2 * .9); }
            else { ctx.moveTo(mx - e2, my - e2); ctx.lineTo(mx + e2, my + e2); ctx.moveTo(mx + e2, my - e2); ctx.lineTo(mx - e2, my + e2); }
            ctx.stroke();
            setFont(fsB, c.good ? 700 : 500); ctx.fillStyle = c.good ? '#fff' : SOFT; ctx.textBaseline = 'top'; ctx.direction = rtl ? 'rtl' : 'ltr'; ctx.textAlign = rtl ? 'right' : 'left';
            var tx2 = rtl ? W - pad - cardPad - fsB * s * 1.6 : pad + cardPad + fsB * s * 1.6;
            r.forEach(function (ln, li) { ctx.fillText(ln, tx2 + (rtl ? -1 : 1) * (1 - ia) * 24 * s, ry + li * rowH); });
            ry += r.length * rowH;
          });
          yb += c.h + gapB;
        });
      } else if (sc.k === 'cta') {
        D = (story ? 300 : 220) * s;
        var y3 = H / 2 - D - 40 * s;
        ctx.globalAlpha = A; circleIcon(W / 2, y3 + D / 2, D, sc.icon, 0.1, t, true);
        var ac = appear(t, 0.35, 0.6), sc2 = 0.85 + 0.15 * easeBack((t - 0.35) / 0.6) + 0.02 * Math.sin(t * 4);
        setFont(story ? 60 : 54, 700); var cw = ctx.measureText(sc.text).width + 120 * s, ch = (story ? 60 : 54) * s * 2.1;
        var cy3 = y3 + D + 80 * s + ch / 2;
        ctx.save(); ctx.translate(W / 2, cy3); ctx.scale(sc2, sc2); ctx.globalAlpha = A * ac;
        ctx.fillStyle = 'rgba(' + ACC_RGB + ',0.10)'; roundRect(-cw / 2 - 26 * s, -ch / 2 - 26 * s, cw + 52 * s, ch + 52 * s, 60 * s); ctx.fill();
        ctx.fillStyle = 'rgba(' + ACC_RGB + ',0.16)'; roundRect(-cw / 2 - 12 * s, -ch / 2 - 12 * s, cw + 24 * s, ch + 24 * s, 46 * s); ctx.fill();
        ctx.fillStyle = GREEN; roundRect(-cw / 2, -ch / 2, cw, ch, 36 * s); ctx.fill();
        ctx.fillStyle = INK; ctx.textAlign = 'center'; ctx.textBaseline = 'middle'; ctx.direction = rtl ? 'rtl' : 'ltr';
        ctx.fillText(sc.text, 0, 2 * s); ctx.restore();
        var au = appear(t, 0.8);
        setFont(story ? 52 : 46, 600); ctx.globalAlpha = A * au; ctx.fillStyle = '#fff'; ctx.textAlign = 'center'; ctx.direction = 'ltr'; ctx.textBaseline = 'top';
        ctx.fillText(sc.url || (cfg.brand && cfg.brand.url) || 'www.zypro.sa', W / 2, cy3 + ch / 2 + 50 * s + (1 - au) * 20 * s);
      } else if (sc.k === 'logo') {
        var al = appear(t, 0.2, 0.8);
        if (wm) { var lw = W * (story ? .66 : .5), lh = wm.height * lw / wm.width; ctx.globalAlpha = A * al; ctx.drawImage(wm, (W - lw) / 2, H / 2 - lh / 2 - 40 * s + (1 - al) * 30 * s, lw, lh); }
        var at2 = appear(t, 0.7);
        setFont(story ? 46 : 40, 400); ctx.globalAlpha = A * at2; ctx.fillStyle = SOFT; ctx.textAlign = 'center'; ctx.textBaseline = 'top'; ctx.direction = rtl ? 'rtl' : 'ltr';
        ctx.fillText(sc.sub || '', W / 2, H / 2 + 90 * s);
      }
      ctx.restore();
      caption(sc.vo, A, tl0, i);
    }

    this.draw = function (T) {
      background(T);
      var i = 0; while (i < durs.length - 1 && T >= starts[i + 1]) i++;
      var sc = cfg.scenes[i];
      scene(sc, T - starts[i], i);
      progress(T);
      footer(sc.k === 'logo' ? 0 : 1);
    };
    this.starts = starts;
  }

  /* ---------- sound ---------- */
  function Sound(ac, dest) {
    function tone(at, f1, f2, dur, type, vol) {
      var o = ac.createOscillator(), g = ac.createGain(); o.type = type || 'sine';
      o.frequency.setValueAtTime(f1, at); o.frequency.exponentialRampToValueAtTime(f2, at + dur);
      g.gain.setValueAtTime(0, at); g.gain.linearRampToValueAtTime(vol, at + 0.01); g.gain.exponentialRampToValueAtTime(0.0001, at + dur);
      o.connect(g).connect(dest); o.start(at); o.stop(at + dur + 0.02);
    }
    function noise(at, dur, type, f1, f2, vol) {
      var n = Math.floor(ac.sampleRate * dur), b = ac.createBuffer(1, n, ac.sampleRate), d = b.getChannelData(0);
      for (var i = 0; i < n; i++) d[i] = (Math.random() * 2 - 1);
      var src = ac.createBufferSource(); src.buffer = b;
      var f = ac.createBiquadFilter(); f.type = type; f.Q.value = 1.1; f.frequency.setValueAtTime(f1, at); f.frequency.exponentialRampToValueAtTime(f2, at + dur * .9);
      var g = ac.createGain(); g.gain.setValueAtTime(0, at); g.gain.linearRampToValueAtTime(vol, at + dur * .25); g.gain.exponentialRampToValueAtTime(0.0001, at + dur);
      src.connect(f).connect(g).connect(dest); src.start(at);
    }
    this.whoosh = function (at) { noise(at, .5, 'bandpass', 400, 3200, .22); };
    this.boom = function (at) { tone(at, 150, 40, .6, 'sine', .34); noise(at, .25, 'lowpass', 900, 300, .12); };
    this.pop = function (at) { tone(at, 520, 1100, .14, 'sine', .2); tone(at + .05, 1560, 2400, .08, 'triangle', .06); };
    this.sparkle = function (at) { [2093, 2637, 3136, 3951].forEach(function (f, i) { tone(at + i * .06, f, f * 1.01, .18, 'sine', .05); }); };
    this.ding = function (at) { tone(at, 1318, 1318, .35, 'sine', .1); tone(at + .03, 1976, 1976, .25, 'sine', .05); };
    this.chime = function (at) { tone(at, 784, 784, .5, 'sine', .14); tone(at + .12, 1175, 1175, .7, 'sine', .12); tone(at + .24, 1568, 1568, .8, 'sine', .08); };
    this.hit = function (at) { noise(at, .3, 'lowpass', 1800, 600, .08); };
    this.riser = function (at, dur) {
      var o = ac.createOscillator(), g = ac.createGain(), f = ac.createBiquadFilter(); o.type = 'sawtooth';
      o.frequency.setValueAtTime(220, at); o.frequency.exponentialRampToValueAtTime(880, at + dur);
      f.type = 'lowpass'; f.frequency.setValueAtTime(600, at); f.frequency.exponentialRampToValueAtTime(4000, at + dur);
      g.gain.setValueAtTime(0, at); g.gain.linearRampToValueAtTime(.07, at + dur * .9); g.gain.linearRampToValueAtTime(0, at + dur);
      o.connect(f).connect(g).connect(dest); o.start(at); o.stop(at + dur + .05);
    };
    // موسيقى خلفية هادئة (بلا إيقاع): أوتار ناعمة تنخفض تلقائيًا تحت التعليق الصوتي
    this.ambient = function (at, total, voice) {
      var out = ac.createGain(), LO = 0.022, HI = 0.05;
      var lp = ac.createBiquadFilter(); lp.type = 'lowpass'; lp.frequency.value = 1400; lp.Q.value = 0.3;
      out.gain.setValueAtTime(0, at); out.gain.linearRampToValueAtTime(voice.length && voice[0][0] < at + 1.5 ? LO : HI, at + 1.2);
      voice.forEach(function (v) {
        out.gain.setTargetAtTime(LO, Math.max(at + 1.2, v[0] - 0.15), 0.08);
        out.gain.setTargetAtTime(HI, v[1] + 0.1, 0.25);
      });
      out.gain.setTargetAtTime(0, at + total - 1.6, 0.45);
      lp.connect(out).connect(dest);
      var chords = [[220, 277.2, 329.6, 440], [196, 246.9, 293.7, 392], [174.6, 220, 261.6, 349.2], [196, 246.9, 329.6, 392]], bar = 4;
      var oscs = [];
      chords[0].forEach(function (f, i) {
        [1, 1.004].forEach(function (det) {
          var o = ac.createOscillator(), g = ac.createGain(); o.type = i === 3 ? 'sine' : 'triangle';
          o.frequency.setValueAtTime(f * det, at); g.gain.value = i === 3 ? 0.12 : 0.22;
          o.connect(g).connect(lp); o.start(at); o.stop(at + total + 0.2); oscs.push([o, i, det]);
        });
      });
      for (var k = 1, t = at + bar; t < at + total; k++, t += bar) {
        var ch = chords[k % 4];
        oscs.forEach(function (x) { x[0].frequency.setTargetAtTime(ch[x[1]] * x[2], t, 0.6); });
      }
    };
    this.music = function (at, total) {
      var out = ac.createGain(); out.gain.setValueAtTime(0, at); out.gain.linearRampToValueAtTime(.055, at + 1.2);
      out.gain.setValueAtTime(.055, at + total - 2); out.gain.linearRampToValueAtTime(0, at + total); out.connect(dest);
      var chords = [[220, 277.2, 329.6], [196, 246.9, 293.7], [174.6, 220, 261.6], [196, 246.9, 329.6]], beat = 0.3; // 100 bpm
      var pads = chords[0].map(function (f) { var o = ac.createOscillator(); o.type = 'triangle'; o.frequency.setValueAtTime(f, at); var g = ac.createGain(); g.gain.value = .33; o.connect(g).connect(out); o.start(at); o.stop(at + total + .1); return o; });
      for (var k = 0, t = at; t < at + total; k++, t += beat) {
        var ch = chords[Math.floor(k / 8) % 4]; pads.forEach(function (o, i) { o.frequency.setTargetAtTime(ch[i], t, .2); });
        var o = ac.createOscillator(), g = ac.createGain(); o.frequency.setValueAtTime(110, t); o.frequency.exponentialRampToValueAtTime(45, t + .18);
        g.gain.setValueAtTime(k % 2 ? .06 : .12, t); g.gain.exponentialRampToValueAtTime(.0001, t + .22); o.connect(g).connect(out); o.start(t); o.stop(t + .25);
        if (k % 2) { var h = ac.createOscillator(), hg = ac.createGain(); h.type = 'square'; h.frequency.value = 6000; hg.gain.setValueAtTime(.015, t); hg.gain.exponentialRampToValueAtTime(.0001, t + .04); h.connect(hg).connect(out); h.start(t); h.stop(t + .05); }
      }
    };
  }

  /* ---------- overlay UI ---------- */
  function overlay(L) {
    var o = document.createElement('div'); o.id = 'zyv-ov';
    o.style.cssText = 'position:fixed;inset:0;z-index:99999;background:rgba(15,15,20,.88);display:flex;flex-direction:column;align-items:center;justify-content:center;gap:14px;padding:20px;font-family:' + FONT + ';color:#fff';
    o.innerHTML = '<div id="zyv-box" style="max-height:70vh;max-width:92vw;display:flex;align-items:center;justify-content:center"></div>'
      + '<div id="zyv-msg" style="font-size:16px;text-align:center;line-height:1.7"></div>'
      + '<div id="zyv-btns" style="display:flex;gap:10px;flex-wrap:wrap;justify-content:center"></div>';
    document.body.appendChild(o);
    return o;
  }
  function btn(label, primary) {
    var b = document.createElement('button'); b.textContent = label;
    b.style.cssText = 'font:600 16px ' + FONT + ';min-height:46px;padding:0 20px;border-radius:12px;cursor:pointer;border:' + (primary ? '0' : '1px solid #5B5E6B') + ';background:' + (primary ? GREEN : 'transparent') + ';color:' + (primary ? INK : '#fff');
    return b;
  }

  // يُستدعى مباشرة عند ضغط الزر (قبل أي انتظار) حتى يسمح المتصفح بتشغيل الصوت
  window.zyproPrimeAudio = function () {
    try {
      var A = window.AudioContext || window.webkitAudioContext;
      if (!window.__zyAc || window.__zyAc.state === 'closed') window.__zyAc = new A();
      window.__zyAc.resume();
    } catch (e) {}
  };

  window.zyproMakeVideo = function (json) {
    return new Promise(function (resolve) {
     try {
      var cfg; try { cfg = JSON.parse(json); } catch (e) { resolve('error:bad_config'); return; }
      var L = cfg.labels || {};
      setAccent(cfg.brand && cfg.brand.accent);
      if (!window.MediaRecorder || !HTMLCanvasElement.prototype.captureStream) { resolve('error:unsupported'); return; }
      var ov = overlay(L), box = ov.querySelector('#zyv-box'), msg = ov.querySelector('#zyv-msg'), btns = ov.querySelector('#zyv-btns');
      var cancelled = false, ac = null, outs = [];
      // إبقاء الشاشة مضاءة أثناء الإنتاج: قفل الشاشة يوقف التطبيق فيتلف التسجيل
      var wake = null;
      function keepAwake() {
        try { if (navigator.wakeLock && !wake) navigator.wakeLock.request('screen').then(function (w) { wake = w; }).catch(function () {}); } catch (e) {}
      }
      function releaseAwake() { try { if (wake) wake.release(); } catch (e) {} wake = null; }
      keepAwake();
      var recording = false;
      function onVis() {
        if (document.hidden && recording && !cancelled) {
          // خرج المستخدم أو قُفلت الشاشة أثناء التسجيل: التسجيل لن يكتمل بشكل صحيح
          cancelled = true; recording = false;
          stopAll();
          ov.remove(); finish('error:interrupted');
        }
      }
      document.addEventListener('visibilitychange', onVis);
      function finish(r) {
        document.removeEventListener('visibilitychange', onVis);
        releaseAwake();
        try { if (ac) ac.close(); } catch (e) {} window.__zyAc = null; resolve(r);
      }
      var cancel = btn(L.cancel || 'Cancel', false);
      cancel.onclick = function () { cancelled = true; stopAll(); ov.remove(); finish('cancelled'); };
      btns.appendChild(cancel);
      msg.textContent = L.preparing || 'Preparing…';

      var phone = window.matchMedia && matchMedia('(pointer: coarse)').matches && Math.min(screen.width, screen.height) < 900;
      // عدة مقاسات في تسجيل واحد: كل مقاس على لوحة خاصة، والصوت نفسه لكلها
      var base = phone ? 720 : 1080;
      function dims(f) { return f === 'square' ? [base, base] : f === 'wide' ? [Math.round(base * 16 / 9), base] : [base, Math.round(base * 16 / 9)]; }
      var fmts = (cfg.formats && cfg.formats.length ? cfg.formats : [cfg.format || 'story']).slice(0, 3);
      var outs = fmts.map(function (f) { var d = dims(f), c = document.createElement('canvas'); c.width = d[0]; c.height = d[1]; return { fmt: f, canvas: c, chunks: [] }; });
      function styleFor(c) { var Wc = c.width, Hc = c.height; return 'max-height:70vh;max-width:92vw;border-radius:18px;box-shadow:0 20px 60px rgba(0,0,0,.5);' + (Hc > Wc ? 'height:70vh;width:auto' : 'width:min(92vw,' + (Wc > Hc ? '120vh' : '70vh') + ');height:auto'); }
      var canvas = outs[0].canvas;
      canvas.style.cssText = styleFor(canvas);
      box.appendChild(canvas);
      function stopAll() { outs.forEach(function (o) { try { if (o.rec && o.rec.state !== 'inactive') o.rec.stop(); } catch (e) {} }); }

      var A = window.AudioContext || window.webkitAudioContext;
      ac = (window.__zyAc && window.__zyAc.state !== 'closed') ? window.__zyAc : new A();
      Promise.all([loadFonts(), loadImage(cfg.wordmark), Promise.all((cfg.audio || []).map(function (b) {
        if (!b) return Promise.resolve(null);
        return ac.decodeAudioData(b64ToBuf(b)).then(function (x) { return trimSilence(ac, x); }).catch(function () { return null; });
      }))]).then(function (res) {
        if (cancelled) return;
        var step = 'setup';
        try {
        var wm = res[1], bufs = res[2];
        var mins = cfg.scenes.map(function (sc) { return sc.min || 2.5; });
        var durs = cfg.scenes.map(function (sc, i) { var b = bufs[i]; return Math.max(mins[i], b ? b.duration + 0.45 : 0); });
        var vd = bufs.map(function (b) { return b ? b.duration : 0; });
        outs.forEach(function (o) { o.R = new Renderer(cfg, o.canvas, wm, durs, vd); });
        var R = outs[0].R;
        step = 'audio';
        var dest = null; try { dest = ac.createMediaStreamDestination(); } catch (e) { dest = null; }
        var mix = ac.createGain(); mix.gain.value = 0.9;
        // محدِّد في نهاية المزيج: يمنع التشويش (clipping) حين يجتمع الصوت والموسيقى والمؤثرات فيحافظ على خامة الصوت
        var lim = null;
        try { lim = ac.createDynamicsCompressor(); lim.threshold.value = -2; lim.knee.value = 0; lim.ratio.value = 20; lim.attack.value = 0.002; lim.release.value = 0.12; } catch (e) { lim = null; }
        if (dest) { if (lim) { mix.connect(lim); lim.connect(dest); } else mix.connect(dest); }
        var snd = new Sound(ac, mix);
        step = 'stream';
        var types = ['video/mp4;codecs=avc1.42E01E,mp4a.40.2', 'video/mp4;codecs=avc1,mp4a', 'video/mp4', 'video/webm;codecs=vp9,opus', 'video/webm;codecs=vp8,opus', 'video/webm'];
        var mime = types.filter(function (t) { return MediaRecorder.isTypeSupported(t); })[0] || '';
        var bps = Math.round((phone ? 5000000 : 8000000) / Math.max(1, outs.length * 0.75));
        var audioTracks = dest ? dest.stream.getAudioTracks() : [];
        step = 'recorder';
        var recErr = null;
        outs.forEach(function (o, oi) {
          // نلتقط كل إطار صراحةً (requestFrame) حتى لا يعتمد التسجيل على رسم الشاشة؛ وإلا 30 إطارًا/ث
          var stream = o.canvas.captureStream(0), vt = stream.getVideoTracks()[0];
          if (!vt || typeof vt.requestFrame !== 'function') { stream = o.canvas.captureStream(30); vt = null; }
          o.vtrack = vt;
          audioTracks.forEach(function (tr) { stream.addTrack(oi === 0 ? tr : tr.clone()); });
          // بعض نسخ سفاري ترفض الخيارات؛ نجرّب بالترتيب: بالصيغة والجودة ← بالصيغة فقط ← بلا خيارات
          var opts = [mime ? { mimeType: mime, videoBitsPerSecond: bps } : null, mime ? { mimeType: mime } : null, undefined];
          for (var k = 0; k < opts.length && !o.rec; k++) {
            if (opts[k] === null) continue;
            try { o.rec = opts[k] ? new MediaRecorder(stream, opts[k]) : new MediaRecorder(stream); } catch (e) { recErr = e; o.rec = null; }
          }
        });
        if (outs.some(function (o) { return !o.rec; })) { ov.remove(); finish('error:recorder ' + (recErr && (recErr.name || recErr.message) || '')); return; }
        var stopped = 0;
        outs.forEach(function (o) {
          o.rec.onerror = function (e) {
            if (cancelled) return; cancelled = true; stopAll();
            var er = e && (e.error || e); ov.remove(); finish('error:rec_run ' + (er && (er.name || er.message) || ''));
          };
          o.rec.ondataavailable = function (e) { if (e.data && e.data.size) o.chunks.push(e.data); };
          o.rec.onstop = function () {
            o.type = (o.rec.mimeType || mime || 'video/webm').split(';')[0];
            o.ext = o.type.indexOf('mp4') >= 0 ? 'mp4' : 'webm';
            o.blob = new Blob(o.chunks, { type: o.type });
            o.name = (cfg.fileName || 'zypro-video') + (outs.length > 1 ? '-' + o.fmt : '') + '.' + o.ext;
            if (++stopped === outs.length) showResult();
          };
        });
        function showResult() {
          recording = false;
          releaseAwake();
          if (cancelled) return;
          var urls = outs.map(function (o) { return URL.createObjectURL(o.blob); });
          box.innerHTML = '';
          var v = document.createElement('video'); v.controls = true; v.playsInline = true; v.autoplay = true;
          function preview(n) { v.src = urls[n]; v.style.cssText = styleFor(outs[n].canvas); }
          preview(0); box.appendChild(v);
          msg.textContent = (L.ready || 'Ready') + (outs[0].ext === 'webm' ? ' · ' + (L.webmNote || '') : '');
          btns.innerHTML = '';
          function save(o, url) {
            if (window.zyproSaveBlob) { window.zyproSaveBlob(o.blob, o.name); return; }
            var a = document.createElement('a'); a.href = url; a.download = o.name; document.body.appendChild(a); a.click(); a.remove();
          }
          var fl = L.formats || {};
          outs.forEach(function (o, n) {
            var b = btn((L.download || 'Download') + (outs.length > 1 ? ' ' + (fl[o.fmt] || o.fmt) : ''), n === 0);
            b.onclick = function () { preview(n); save(o, urls[n]); };
            btns.appendChild(b);
          });
          var sh = btn(L.share || 'Share', false), cl = btn(L.close || 'Close', false);
          sh.onclick = function () {
            try {
              var files = outs.map(function (o) { return new File([o.blob], o.name, { type: o.type }); });
              if (navigator.canShare && navigator.canShare({ files: files })) { navigator.share({ files: files, text: cfg.shareText || '' }).catch(function () {}); return; }
            } catch (e) {}
            outs.forEach(function (o, n) { setTimeout(function () { save(o, urls[n]); }, n * 600); });
          };
          cl.onclick = function () { ov.remove(); setTimeout(function () { urls.forEach(function (u) { URL.revokeObjectURL(u); }); }, 60000); finish('done'); };
          btns.appendChild(sh); btns.appendChild(cl);
        }

        // جدولة الصوت على ساعة AudioContext نفسها
        ac.resume().then(function () {
          var t0 = ac.currentTime + 0.4, VO_DELAY = 0.15;
          if (cfg.music) snd.ambient(t0, R.total, cfg.scenes.map(function (sc, i) {
            return bufs[i] ? [t0 + R.starts[i] + VO_DELAY, t0 + R.starts[i] + VO_DELAY + bufs[i].duration] : null;
          }).filter(Boolean));
          cfg.scenes.forEach(function (sc, i) {
            var at = t0 + R.starts[i];
            // المؤثرات: الضربة العميقة في الافتتاح، ونفس العائلة الصوتية عند الدعوة فقط
            if (cfg.sfx !== false) {
              if (i === 0) snd.boom(at);
              if (sc.k === 'cta') snd.boom(at + .25);
            }
            if (bufs[i]) { var src = ac.createBufferSource(); src.buffer = bufs[i]; var g = ac.createGain(); g.gain.value = 1.0; src.connect(g).connect(mix); src.start(at + VO_DELAY); }
          });
          // بدون تقطيع (timeslice): سفاري يكتب MP4 مقسّمًا فتقرأ برامج المشاركة أول جزء فقط (٣ ثوانٍ)
          try { outs.forEach(function (o) { o.rec.start(); }); }
          catch (e2) { cancelled = true; stopAll(); ov.remove(); finish('error:rec_start ' + (e2.name || e2.message || '')); return; }
          recording = true;
          msg.textContent = L.recording || 'Creating video…';
          // الإطارات بإيقاع الشاشة (requestAnimationFrame) لنعومة الحركة، وبمؤقّت فقط إن أُخفيت الصفحة
          // حتى لا يتعلّق التسجيل. نلتقط إطارًا كل ١/٣٠ ث بالضبط حسب ساعة الصوت.
          var lastCap = -1, FPS = 30;
          // rAF للنعومة، ومؤقّت احتياطي إن تأخّر rAF (لوحة مخفية أو جهاز مشغول)؛ أيّهما يسبق ينفّذ الإطار
          // جدولة واحدة فقط في كل مرة: ما يسبق يلغي الآخر. بدون الإلغاء كان المؤقّت المتأخر ينفّذ
          // إطارًا إضافيًا ويبدأ سلسلة جديدة، فتتضاعف الاستدعاءات حتى تنفد ذاكرة المتصفح (Out of Memory).
          var pending = false, gen = 0, rafId = 0, tmId = 0;
          function next() {
            if (pending) return; pending = true;
            var my = ++gen;
            var go = function () {
              if (!pending || my !== gen) return;
              pending = false;
              try { cancelAnimationFrame(rafId); } catch (e) {}
              clearTimeout(tmId);
              frame();
            };
            rafId = document.hidden ? 0 : requestAnimationFrame(go);
            tmId = setTimeout(go, 1000 / FPS + 4);
          }
          function frame() {
            if (cancelled) return;
            var T = ac.currentTime - t0;
            var slot = Math.floor(T * FPS);
            if (slot !== lastCap) {
              lastCap = slot;
              var TT = Math.max(0, Math.min(T, R.total - 0.001));
              outs.forEach(function (o) { o.R.draw(TT); if (o.vtrack) { try { o.vtrack.requestFrame(); } catch (e) {} } });
            }
            if (T < R.total + 0.25) next();
            else stopAll();
          }
          frame();
        }).catch(function (e) { cancelled = true; ov.remove(); finish('error:play ' + (e && (e.name || e.message) || '')); });
        } catch (e) { cancelled = true; ov.remove(); finish('error:' + step + ' ' + (e && (e.name + ': ' + e.message) || '')); }
      }).catch(function (e) { ov.remove(); finish('error:load ' + (e && e.message || '')); });
     } catch (e) {
      try { var o = document.getElementById('zyv-ov'); if (o) o.remove(); } catch (_) {}
      resolve('error:init ' + (e && (e.name + ': ' + e.message) || ''));
     }
    });
  };
})();

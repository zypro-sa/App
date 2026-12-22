// مساعد التسويق: يكتب محتوى منشور (عنوان، سطر فرعي، نقاط، دعوة، نص المنشور، وسوم) بهوية Zypro.
// يُنشر على Supabase باسم: marketing-ai  — مع تفعيل «Verify JWT» (لمن يملك صلاحية «إنشاء» في التسويق).
//
// الأسرار: ANTHROPIC_API_KEY (مطلوب) · MARKETING_MODEL (اختياري، الافتراضي claude-sonnet-5-5)
//          CHAT_CATALOG_URL (اختياري، نفس دليل الخدمات الذي يستخدمه مساعد المتجر)
//
// الطلب: { mode?: post|video, dialect?: msa|saudi, template?: service|problem|before_after|mistakes, topic, kind: offer|update|tip|general, lang: ar|en, format: square|story|wide, service_ids?: number[], current? }
//   service_ids: يُقرأ اسم الخدمة ووصفها من دفترة مباشرة (DAFTRA_API_KEY, DAFTRA_SUBDOMAIN)
// الرد:  { headline, subline, bullets[], cta, tag, source, caption, hashtags[], icon, icons[] }

import { createClient } from "jsr:@supabase/supabase-js@2";

const MODEL = Deno.env.get("MARKETING_MODEL") ?? "claude-sonnet-5-5";
const FALLBACK = Deno.env.get("CHAT_MODEL") ?? "claude-haiku-5-5";
const CATALOG_URL = Deno.env.get("CHAT_CATALOG_URL") ??
  "https://cdn.jsdelivr.net/gh/zypro-sa/App@0ab76871b163fa259951ac1b8ae41c4a9cfc6825/store/daftra/i18n/chat_catalog.txt";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const str = (v: unknown, max: number) => String(v ?? "").trim().slice(0, max);

let catalog = "";
let catalogAt = 0;
async function loadCatalog(): Promise<string> {
  if (catalog && Date.now() - catalogAt < 6 * 3600_000) return catalog;
  const r = await fetch(CATALOG_URL);
  if (!r.ok) throw new Error("catalog " + r.status);
  catalog = await r.text();
  catalogAt = Date.now();
  return catalog;
}

function daftraBase(): string | null {
  const raw = (Deno.env.get("DAFTRA_SUBDOMAIN") ?? "").trim().replace(/^https?:\/\//, "").replace(/\/.*$/, "");
  if (!raw) return null;
  return `https://${raw.includes(".") ? raw : raw + ".daftra.com"}/api2`;
}
const clean = (h: unknown) => String(h ?? "")
  .replace(/<br\s*\/?>/gi, "\n").replace(/<\/(p|li|div)>/gi, "\n").replace(/<[^>]+>/g, "")
  .replace(/&nbsp;/g, " ").replace(/&amp;/g, "&").replace(/&quot;/g, '"').replace(/&#39;/g, "'")
  .replace(/[ \t]+/g, " ").replace(/\n{3,}/g, "\n\n").trim();

/** اسم الخدمة ووصفها كما هما في دفترة */
async function daftraServices(ids: number[]): Promise<{ id: number; name: string; description: string }[]> {
  const base = daftraBase(), key = Deno.env.get("DAFTRA_API_KEY");
  if (!base || !key || !ids.length) return [];
  const out = await Promise.all(ids.map(async (id) => {
    try {
      const r = await fetch(`${base}/products/${id}.json`, { headers: { apikey: key, Accept: "application/json" } });
      if (!r.ok) return null;
      const b = await r.json();
      const p = b?.data?.Product ?? b?.data?.product ?? b?.Product ?? b?.data ?? {};
      const name = clean(p.name);
      if (!name) return null;
      return { id, name, description: clean(p.description).slice(0, 1500) };
    } catch { return null; }
  }));
  return out.filter((x): x is { id: number; name: string; description: string } => !!x);
}

const ICONS = ["document", "contract", "certificate", "verified", "stamp", "id_card", "passport", "family", "people", "worker", "handshake", "building", "factory", "oil", "construction", "store", "restaurant", "car", "truck", "health", "medical", "shield", "fire", "recycle", "food", "bank", "money", "receipt", "tax", "chart", "calendar", "clock", "globe", "gavel", "balance", "lightbulb", "rocket", "support", "laptop", "star", "bell", "announce", "checklist", "search", "location", "flag"];

const KIND: Record<string, string> = {
  offer: "منشور ترويجي لخدمة أو مجموعة خدمات، يبرز الفائدة للعميل ويدعوه لطلب الخدمة.",
  update: "تنبيه بتحديث نظامي أو إجرائي من جهة حكومية: ما الذي تغيّر، ومن يتأثر، وما المطلوب من المنشأة، ثم كيف تساعد Zypro. التزم بما ورد في الموضوع فقط ولا تضف تفاصيل نظامية غير مذكورة، وضع المصدر إن ذُكر.",
  tip: "نصيحة أو معلومة مفيدة قصيرة لأصحاب المنشآت، بنبرة تثقيفية، مع ربط خفيف بخدمة مناسبة.",
  general: "منشور عام للعلامة: مناسبة، تهنئة، أو تعريف بالشركة.",
};

const FORMAT: Record<string, string> = {
  square: "صورة مربعة (إنستغرام/لينكدإن): عنوان حتى ٧ كلمات، سطر فرعي حتى ١٤ كلمة، حتى ٣ نقاط قصيرة.",
  story: "صورة طولية (ستوري/حالة واتساب): عنوان حتى ٦ كلمات، سطر فرعي حتى ١٢ كلمة، حتى ٤ نقاط قصيرة.",
  wide: "صورة عريضة (X/لينكدإن): عنوان حتى ٨ كلمات، سطر فرعي حتى ١٢ كلمة، حتى نقطتين.",
};

const tool = {
  name: "post",
  description: "Return the post content.",
  input_schema: {
    type: "object",
    properties: {
      headline: { type: "string", description: "العنوان الرئيسي على الصورة" },
      subline: { type: "string", description: "سطر فرعي يوضح العنوان" },
      bullets: { type: "array", items: { type: "string" }, maxItems: 4, description: "نقاط قصيرة (٢–٥ كلمات)" },
      cta: { type: "string", description: "الدعوة لاتخاذ إجراء. الافتراضي: «اطلب الخدمة الآن» (بالإنجليزية: Request the service now)، ويمكن تعديلها قليلًا حسب نوع المنشور" },
      tag: { type: "string", description: "وسم صغير أعلى التصميم، مثل: خدمات مميزة أو تحديث نظامي" },
      source: { type: "string", description: "مصدر التحديث إن وُجد، وإلا فارغ" },
      caption: { type: "string", description: "نص المنشور المرافق للصورة في وسائل التواصل (٣–٦ أسطر) مع دعوة واضحة والرابط www.zypro.sa" },
      hashtags: { type: "array", items: { type: "string" }, maxItems: 6 },
      icon: { type: "string", enum: ICONS, description: "الأيقونة الرئيسية في التصميم، الأقرب لموضوع المنشور (مثل oil لأرامكو، construction للمقاولين، passport للجوازات، health للتأمين الطبي)" },
      icons: { type: "array", items: { type: "string", enum: ICONS }, maxItems: 3, description: "ثلاث أيقونات صغيرة مختلفة تكمّل الفكرة حول الأيقونة الرئيسية" },
    },
    required: ["headline", "subline", "bullets", "cta", "tag", "caption", "hashtags", "icon", "icons"],
  },
};

const videoTool = {
  name: "video",
  description: "Return the voiceover script for a short promo video built from the post.",
  input_schema: {
    type: "object",
    properties: {
      hook: { type: "string", description: "سؤال أو جملة افتتاحية قصيرة جدًا تشد الانتباه (٣–٦ كلمات) تظهر على الشاشة" },
      hook_vo: { type: "string", description: "ما يقوله المعلّق في المشهد الأول" },
      hooks: {
        type: "array",
        minItems: 3,
        maxItems: 3,
        description: "ثلاث بدايات بديلة للمشهد الأول بأساليب مختلفة، بالترتيب: question (سؤال مباشر للعميل)، number (رقم أو حقيقة لافتة صحيحة وغير مبالغ فيها، أو مدة/خطوات واضحة)، pain (مشكلة يعانيها صاحب المنشأة). كل بداية يجب أن توقف المشاهد في أول ثانية ونصف.",
        items: {
          type: "object",
          properties: {
            style: { type: "string", enum: ["question", "number", "pain"] },
            text: { type: "string", description: "النص على الشاشة (٣–٦ كلمات)" },
            vo: { type: "string", description: "ما يقوله المعلّق (جملة قصيرة)" },
          },
          required: ["style", "text", "vo"],
        },
      },
      title_vo: { type: "string", description: "ما يقوله المعلّق مع عنوان الخدمة وسطرها الفرعي (جملة أو جملتان)" },
      list_title: { type: "string", description: "عنوان قصير لمشهد النقاط، مثل: نتولّى عنك كل شيء" },
      list_vo: { type: "string", description: "جملة واحدة تذكر النقاط بالترتيب بشكل طبيعي" },
      cta_vo: { type: "string", description: "الدعوة بصوت المعلّق، تتضمن «اطلب الخدمة الآن» والموقع" },
      outro: { type: "string", description: "سطر قصير تحت الشعار، مثل: لخدمات وحلول الأعمال" },
      outro_vo: { type: "string", description: "جملة الختام بصوت المعلّق" },
      // حقول القوالب: تُملأ حسب القالب المطلوب فقط
      problem_text: { type: "string", description: "قالب مشكلة ← حل: المشكلة على الشاشة (حتى ٧ كلمات)" },
      problem_sub: { type: "string", description: "قالب مشكلة ← حل: سطر يوضح أثر المشكلة (حتى ١٢ كلمة)" },
      problem_vo: { type: "string", description: "قالب مشكلة ← حل: المعلّق يصف المشكلة" },
      solution_vo: { type: "string", description: "قالب مشكلة ← حل: المعلّق يقدم الحل مع Zypro" },
      before_items: { type: "array", items: { type: "string" }, maxItems: 3, description: "قالب قبل وبعد: ٣ نقاط قصيرة (٢–٤ كلمات) عن الوضع قبل الخدمة" },
      after_items: { type: "array", items: { type: "string" }, maxItems: 3, description: "قالب قبل وبعد: ٣ نقاط مقابلة بالترتيب عن الوضع بعد الخدمة" },
      ba_vo: { type: "string", description: "قالب قبل وبعد: المعلّق يقارن بين الحالين في جملة أو جملتين" },
      mistakes_title: { type: "string", description: "قالب ٣ أخطاء: عنوان المشهد، مثل: ٣ أخطاء تؤخر رخصتك" },
      mistakes: { type: "array", items: { type: "string" }, maxItems: 3, description: "قالب ٣ أخطاء: ثلاثة أخطاء شائعة حقيقية (٢–٥ كلمات لكل خطأ)" },
      mistakes_vo: { type: "string", description: "قالب ٣ أخطاء: المعلّق يذكر الأخطاء بالترتيب" },
      fix_vo: { type: "string", description: "قالب ٣ أخطاء: المعلّق يقول كيف تتجنبها مع Zypro" },
    },
    required: ["hook", "hook_vo", "hooks", "title_vo", "list_title", "list_vo", "cta_vo", "outro", "outro_vo"],
  },
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });
  const key = Deno.env.get("ANTHROPIC_API_KEY");
  if (!key) return json({ error: "not_configured" }, 503);

  // المالك فقط
  const auth = req.headers.get("Authorization") ?? "";
  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: auth } },
    auth: { persistSession: false },
  });
  const { data: owner, error: oerr } = await db.rpc("has_perm", { p: "marketing.add" });
  if (oerr || owner !== true) return json({ error: "forbidden" }, 403);

  // deno-lint-ignore no-explicit-any
  let body: any;
  try { body = await req.json(); } catch { return json({ error: "bad_json" }, 400); }
  const mode = body.mode === "video" ? "video" : "post";
  const topic = str(body.topic, 3000);
  const ids: number[] = (Array.isArray(body.service_ids) ? body.service_ids : [])
    .map((n: unknown) => parseInt(String(n))).filter((n: number) => n > 0).slice(0, 6);
  if (topic.length < 3 && !ids.length && mode === "post") return json({ error: "no_topic" }, 400);
  const services = await daftraServices(ids);
  const kind = KIND[body.kind] ? body.kind : "offer";
  const lang = body.lang === "en" ? "en" : "ar";
  const format = FORMAT[body.format] ? body.format : "square";

  let cat = "";
  try { cat = await loadCatalog(); } catch { /* المحتوى يُكتب بدون الدليل إن تعذّر */ }

  const system = `أنت كاتب محتوى تسويقي لشركة Zypro لخدمات وحلول الأعمال (الجبيل، المملكة العربية السعودية).
الهوية: مهنية، واضحة، موثوقة، قريبة من أصحاب المنشآت. جمل قصيرة. بلا مبالغات أو وعود غير واقعية، وبلا رموز تعبيرية في العنوان.
لا تذكر أسعارًا. الدعوة للإجراء تكون «اطلب الخدمة الآن» عبر موقعنا www.zypro.sa أو التواصل عبر واتساب 966545777785 أو 920002001.
اكتب ${lang === "en" ? "بالإنجليزية" : "بالعربية الفصحى المبسطة"}.
نوع المنشور: ${KIND[kind]}
المقاس: ${FORMAT[format]}
استخدم أسماء الخدمات وما تشمله كما في الدليل أدناه، ولا تخترع خدمات أو متطلبات.
أعد النتيجة باستدعاء الأداة post فقط.`;

  const sys = [
    { type: "text", text: system },
    ...(cat ? [{ type: "text", text: "دليل خدمات Zypro:\n" + cat, cache_control: { type: "ephemeral" } }] : []),
  ];
  const current = body.current && typeof body.current === "object" ? JSON.stringify(body.current).slice(0, 3000) : "";
  const svc = services.length
    ? "\n\nالخدمات المختارة كما هي في نظام دفترة (المصدر الأساسي للمحتوى: التزم بما فيها من وصف وما تشمله، ولا تضف ما ليس فيها):\n" +
      services.map((x) => `• ${x.name}\n${x.description || "(بلا وصف في دفترة)"}`).join("\n\n")
    : "";
  const user = `الموضوع: ${topic || "ترويج الخدمات المختارة"}` + svc +
    (current ? (mode === "video" ? `\n\nمحتوى المنشور (ابنِ عليه السيناريو):\n${current}` : `\n\nالنسخة الحالية (حسّنها مع الحفاظ على الفكرة):\n${current}`) : "");

  const isVideo = mode === "video";
  const TEMPLATES: Record<string, string> = {
    service: "قالب «عرض خدمة»: افتتاحية ← عنوان الخدمة ← النقاط ← الدعوة ← الختام. لا تملأ حقول القوالب الأخرى.",
    problem: "قالب «مشكلة ← حل»: افتتاحية ← مشهد المشكلة (problem_text, problem_sub, problem_vo) ← الحل مع Zypro بعنوان المنشور (solution_vo) ← النقاط (list_title, list_vo) ← الدعوة ← الختام. المشكلة واقعية ومحددة يعرفها صاحب المنشأة.",
    before_after: "قالب «قبل وبعد»: افتتاحية ← عنوان الخدمة (title_vo) ← مقارنة قبل/بعد (before_items, after_items, ba_vo) ← الدعوة ← الختام. كل نقطة «بعد» تقابل نقطة «قبل» بنفس الترتيب، بلا وعود غير واقعية.",
    mistakes: "قالب «٣ أخطاء شائعة»: افتتاحية ← الأخطاء الثلاثة (mistakes_title, mistakes, mistakes_vo) ← كيف تتجنبها مع Zypro بعنوان المنشور (fix_vo) ← الدعوة ← الختام. أخطاء حقيقية شائعة لا تخترع فيها أنظمة أو غرامات.",
  };
  const template = TEMPLATES[body.template] ? body.template : "service";
  const saudi = lang === "ar" && body.dialect === "saudi";
  const vSys = isVideo ? [{ type: "text", text: `اكتب سيناريو تعليق صوتي لمقطع دعائي قصير (١٥–٢٥ ثانية) بهوية Zypro، من محتوى المنشور المرفق.
${lang === "en" ? "اكتب بالإنجليزية بنبرة إعلانية واثقة وودودة." : "اكتب بالعربية الفصحى المبسطة بأسلوب المذيع الإعلاني الخليجي: كلمات مألوفة ودافئة، بلا كلمات عامية (لأن القارئ الآلي ينطق العامية بشكل غير طبيعي)، وبلا تراكيب معقدة. جمل قصيرة من ٤ إلى ٩ كلمات، وضع فاصلة حيث يتوقف المذيع للتنفس. اكتب الأرقام والاختصارات كلمات كما تُنطق، وضع التشكيل فقط على الكلمات التي قد يخطئ القارئ الآلي في نطقها."}
${TEMPLATES[template]}
${saudi ? `اللهجة: اكتب كل ما يقوله المعلّق (حقول *_vo وحقل vo في hooks) باللهجة السعودية البيضاء، كما يتكلم مذيع إعلانات سعودي شاب وواثق: كلمات سعودية مألوفة مثل «وش»، «ودك»، «تبي»، «علينا»، «خلّها»، «بكل سهولة»، بلا مبالغة في العامية وبلا كلمات خاصة بمنطقة واحدة. حافظ على نفس النبرة الواثقة الهادئة في كل المشاهد حتى الختام: بلا علامات تعجب، وبلا جمل حماسية مختلفة في النهاية، وجمل الختام بنفس طول جمل الوسط تقريبًا. هذا يلغي تعليمات الفصحى أعلاه لما يقوله المعلّق فقط. نصوص الشاشة (hook و text و العناوين) تبقى قصيرة وواضحة ويمكن أن تكون بنفس اللهجة الخفيفة.` : ""}
جمل قصيرة سهلة النطق، كل مشهد جملة أو جملتان. انطق الموقع في الختام هكذا: ${lang === "en" ? "zypro dot S A" : "زايبرو دوت إس إيه"}.
أعد النتيجة باستدعاء الأداة video فقط.` }] : [];
  const call = (model: string) => fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: { "content-type": "application/json", "x-api-key": key, "anthropic-version": "2023-06-01" },
    body: JSON.stringify({
      model, max_tokens: 2000, system: [...sys, ...vSys], tools: [isVideo ? videoTool : tool],
      // بعض النماذج الأحدث لا تقبل إجبار أداة بعينها؛ «auto» مع أداة واحدة وتعليمات صريحة يكفي
      tool_choice: { type: "auto" },
      messages: [{ role: "user", content: user }],
    }),
  });
  // إن رُفض النموذج المفضّل (غير متاح للحساب مثلًا) نستخدم النموذج الذي يعمل به مساعد المتجر
  let r = await call(MODEL);
  let detail = "";
  if (!r.ok && FALLBACK !== MODEL && [400, 403, 404].includes(r.status)) {
    detail = `${MODEL}: ${r.status} ${(await r.text()).slice(0, 300)}`;
    console.error("anthropic primary", detail);
    r = await call(FALLBACK);
  }
  if (!r.ok) {
    const t = (await r.text()).slice(0, 500);
    console.error("anthropic", r.status, t);
    return json({ error: "ai", status: r.status, detail: (detail ? detail + " | " : "") + t.slice(0, 300) }, 502);
  }
  const out = await r.json();
  // deno-lint-ignore no-explicit-any
  let use = (out.content ?? []).find((b: any) => b.type === "tool_use");
  // إن ردّ النموذج نصًا بدل الأداة نعيد المحاولة بالنموذج الاحتياطي
  if (!use && FALLBACK !== MODEL) {
    const r2 = await call(FALLBACK);
    if (r2.ok) {
      const o2 = await r2.json();
      // deno-lint-ignore no-explicit-any
      use = (o2.content ?? []).find((b: any) => b.type === "tool_use");
    }
  }
  if (!use) return json({ error: "ai_empty" }, 502);
  const i = use.input ?? {};
  if (isVideo) {
    const keys = ["hook", "hook_vo", "title_vo", "list_title", "list_vo", "cta_vo", "outro", "outro_vo",
      "problem_text", "problem_sub", "problem_vo", "solution_vo", "ba_vo", "mistakes_title", "mistakes_vo", "fix_vo"];
    const res: Record<string, string> = Object.fromEntries(keys.map((k) => [k, str(i[k], 400)]));
    // القوائم تُعاد نصًا مفصولًا بسطر جديد
    for (const k of ["before_items", "after_items", "mistakes"]) {
      res[k] = (Array.isArray(i[k]) ? i[k] : []).map((x: unknown) => str(x, 60).replace(/\n/g, " ")).filter(Boolean).slice(0, 3).join("\n");
    }
    res.template = template;
    // البدايات البديلة كمفاتيح مسطّحة: hook_a / hook_a_vo / hook_a_style ...
    (Array.isArray(i.hooks) ? i.hooks : []).slice(0, 3).forEach((h: { style?: unknown; text?: unknown; vo?: unknown }, n: number) => {
      const k = "hook_" + "abc"[n];
      const text = str(h?.text, 120);
      if (!text) return;
      res[k] = text;
      res[k + "_vo"] = str(h?.vo, 400);
      res[k + "_style"] = ["question", "number", "pain"].includes(String(h?.style)) ? String(h?.style) : "";
    });
    return json(res);
  }
  return json({
    headline: str(i.headline, 120),
    subline: str(i.subline, 200),
    bullets: (Array.isArray(i.bullets) ? i.bullets : []).map((b: unknown) => str(b, 60)).filter(Boolean).slice(0, 4),
    cta: str(i.cta, 60),
    tag: str(i.tag, 40),
    source: str(i.source, 120),
    caption: str(i.caption, 2000),
    hashtags: (Array.isArray(i.hashtags) ? i.hashtags : []).map((h: unknown) => str(h, 40).replace(/^#?/, "#").replace(/\s+/g, "_")).slice(0, 6),
    icon: ICONS.includes(i.icon) ? i.icon : "",
    icons: (Array.isArray(i.icons) ? i.icons : []).filter((k: string) => ICONS.includes(k) && k !== i.icon).slice(0, 3),
  });
});

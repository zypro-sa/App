// الترجمة التلقائية لما يكتبه المستخدمون في التطبيق — تُنشر باسم: translate
// مع إيقاف «Verify JWT» (توكنات التطبيق ES256)؛ الدالة تتحقق من المستخدم بنفسها.
//
// الأسرار: ANTHROPIC_API_KEY (مطلوب) · TRANSLATE_MODEL (اختياري، الافتراضي MARKETING_MODEL أو claude-sonnet-5-5)
//
// الطلب (POST): { target: "ar" | "en", texts: string[], style?: "legal" }   (حتى ٤٠ نصًا، كل نص حتى ٤٠٠٠ حرف؛ ٨٠٠٠ للعقود)
//   style "legal": صياغة قانونية لنصوص العقود والاتفاقيات (محرر العقود)
// الرد:         { translations: (string | null)[] }        بنفس ترتيب texts
//
// كل ترجمة تُحفظ في جدول translations فلا يُترجم النص نفسه مرة أخرى لأي مستخدم.

import { createClient } from "jsr:@supabase/supabase-js@2";

// الجودة أهم من السرعة هنا (كل نص يُترجم مرة واحدة ثم يُحفظ)
const MODEL = Deno.env.get("TRANSLATE_MODEL") ?? Deno.env.get("MARKETING_MODEL") ?? "claude-sonnet-5-5";
const RETRY_MODEL = MODEL;
// يُرفع عند تصحيح ترجمات محفوظة، فيمسح التطبيق ذاكرته على الأجهزة
const CACHE_VERSION = 4;

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (b: unknown, s = 200) =>
  new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });

async function sha256(s: string): Promise<string> {
  const buf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return Array.from(new Uint8Array(buf)).map((b) => b.toString(16).padStart(2, "0")).join("");
}

// لغة النص: عربي أو إنجليزي حسب الحروف الغالبة
function langOf(s: string): "ar" | "en" | null {
  const ar = (s.match(/[\u0600-\u06FF]/g) ?? []).length;
  const en = (s.match(/[A-Za-z]/g) ?? []).length;
  if (ar + en < 2) return null;
  return ar >= en ? "ar" : "en";
}

// صياغة العقود والاتفاقيات (محرر العقود في التطبيق)
function legalSystem(target: string, n: number): string {
  const to = target === "en" ? "English" : "Arabic";
  const from = target === "en" ? "Arabic" : "English";
  return `You are a professional legal translator for Saudi commercial contracts and agreements prepared by Zypro, a Saudi business-services company.
Translate every item from ${from} into ${to}. The items are fields of a bilingual contract (title, party names, cities, representative names and titles, article headings and article bodies). The two language versions are printed side by side, so the translation must be complete and faithful.
Rules:
- Use formal contract drafting style${target === "en" ? ' as used in bilingual Saudi contracts: "First Party", "Second Party", "the Parties", "shall" for obligations, "may" for permissions, "hereinafter referred to as", "This Agreement", "Effective Date", "Article (1)"' : ' as used in Saudi contracts: «الطرف الأول»، «الطرف الثاني»، «الطرفان»، «يلتزم»، «يحق»، «ويشار إليه فيما بعد بـ»'}.
- Translate the full meaning accurately. Do not summarise, omit, add or soften any obligation, condition, amount, period, exception or party reference.
- Keep placeholders such as [ ], [____], [date] exactly as they are, in the same position in the sentence.
- Keep numbers, amounts, percentages, dates, reference numbers, CR numbers, ID numbers, phone numbers, emails and URLs exactly as written (use Western digits 0-9 in English).
- Keep line breaks, numbering and list markers (1-, 2-, -, •, أ-, ب-) in the same structure; in English write Arabic letter markers as (a), (b), (c).
- Proper nouns: transliterate Arabic names of people, cities and districts into Latin letters (e.g. "الدمام" → "Dammam", "الخبر" → "Al Khobar", "عبدالله العجمي" → "Abdullah Al-Ajmi"). Company names: translate the legal-form words (شركة → Company, مؤسسة → Establishment, ذات مسؤولية محدودة → LLC) and transliterate the distinctive name. "Zypro" always stays "Zypro"; "شركة زدايبروا" is "Zypro Company".
- Job titles: use the standard equivalent (مدير عام → General Manager, الرئيس التنفيذي → CEO, المفوض بالتوقيع → Authorized Signatory).
- Saudi authorities and laws keep their official English names (e.g. Ministry of Commerce, Ministry of Human Resources and Social Development, Civil Transactions Law, Saudi Center for Commercial Arbitration).
- An item that is already in ${to}, or has no words, is returned unchanged.
- Never add notes or explanations. Output only the JSON array requested, with exactly ${n} items in the same order.`;
}

async function translate(key: string, target: string, texts: string[], model = MODEL, style = ""): Promise<string[]> {
  const lang = target === "en" ? "English" : "Arabic (clear Modern Standard Arabic as used in Saudi business)";
  const system = style === "legal" ? legalSystem(target, texts.length) : `You translate short business texts written by staff of Zypro, a Saudi business-services company (government transactions, licenses, HR, compliance), inside their internal app.
Translate every item into ${lang}.
Rules:
- Translate the MEANING, not word by word. Write the way a native professional would naturally phrase it in an internal work app: short, clear, idiomatic. Restructure the sentence when needed and drop filler words that only exist in the source language.
  Example: "اجتماع مع السيد اشرف من شركة Expertise بخصوص نقاش ترخيص عدد مكاتب ادارية" → "Meeting with Mr. Ashraf from Expertise to discuss licensing several administrative offices" (not "regarding discussion of the license for the number of administrative offices").
  Example: "متابعة إصدار رخصة الدفاع المدني للمستودع" → "Follow up on the Civil Defense license for the warehouse".
  Example (to Arabic): "Follow up with the client on missing documents" → "متابعة العميل بخصوص المستندات الناقصة".
- Do NOT translate the meaning of: people's names, company and brand names, platform names (Qiwa, Balady, Absher, Muqeem, GOSI, ZATCA, Mudad, Najiz...), reference numbers, codes, emails, URLs, amounts and dates. Keep Latin-script names as written and transliterate Arabic names into Latin letters when translating to English, but still translate all the other words around them (e.g. "الاجتماع مع م. عبدالله العجمي بشأن zypro" → "Meeting with Eng. Abdullah Al-Ajmi about zypro").
- Place names (cities, districts, landmarks) are proper nouns: transliterate them, never translate their words literally. Examples: "رأس تنورة" → "Ras Tanura", "الجبيل" → "Jubail", "رأس الخير" → "Ras Al Khair", "الخبر" → "Al Khobar", "الدمام" → "Dammam", "بقيق" → "Buqayq", "حفر الباطن" → "Hafar Al Batin". An item may be just a place name; treat it as one.
- The company name "Zypro" always stays "Zypro" (never "زيبرو").
- Keep line breaks, bullet markers and numbering.
- Items may mix Arabic and English (e.g. "شركة Zypro" → "Zypro company"); translate every Arabic word when translating to English.
- Every item written in ${target === "en" ? "Arabic" : "English"} MUST be translated into ${target === "en" ? "English" : "Arabic"}. Only return an item unchanged if it is already in ${target === "en" ? "English" : "Arabic"} or contains no words (numbers/codes only).
- Never add notes or explanations. Output only the JSON array requested, with exactly ${texts.length} items in the same order.`;
  const r = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: { "content-type": "application/json", "x-api-key": key, "anthropic-version": "2023-06-01" },
    body: JSON.stringify({
      model,
      max_tokens: style === "legal" ? 12000 : 4000,
      system,
      messages: [{
        role: "user",
        content: `Translate each of these ${texts.length} items into ${target === "en" ? "English" : "Arabic"}:\n\n` +
          texts.map((t, i) => `<item n="${i + 1}">\n${t}\n</item>`).join("\n") +
          `\n\nReply with ONLY a JSON array of ${texts.length} strings (the translations, same order). No other text.`,
      }],
    }),
  });
  if (!r.ok) throw new Error(`ai ${r.status} ${(await r.text()).slice(0, 300)}`);
  const out = await r.json();
  // deno-lint-ignore no-explicit-any
  const text = (out.content ?? []).filter((b: any) => b.type === "text").map((b: any) => b.text).join("");
  const m = text.match(/\[[\s\S]*\]/);
  let items: unknown[] = [];
  try { items = m ? JSON.parse(m[0]) : []; } catch { items = []; }
  if (!Array.isArray(items) || items.length !== texts.length) throw new Error(`count ${items.length}/${texts.length}: ${text.slice(0, 120)}`);
  return items.map((x: unknown) => String(x ?? "").trim());
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method" }, 405);
  const key = Deno.env.get("ANTHROPIC_API_KEY");
  if (!key) return json({ error: "not_configured" }, 503);

  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // أعضاء التطبيق فقط
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data: auth, error: authErr } = await db.auth.getUser(token);
  if (authErr || !auth.user) return json({ error: "unauthorized" }, 401);
  const { data: me } = await db.from("profiles").select("is_active").eq("id", auth.user.id).single();
  if (!me?.is_active) return json({ error: "forbidden" }, 403);

  // deno-lint-ignore no-explicit-any
  let body: any;
  try { body = await req.json(); } catch { return json({ error: "bad_json" }, 400); }
  const target = body?.target === "en" ? "en" : body?.target === "ar" ? "ar" : null;
  if (!target) return json({ error: "bad_target" }, 400);
  const style = body?.style === "legal" ? "legal" : "";
  const texts: string[] = (Array.isArray(body?.texts) ? body.texts : [])
    .slice(0, style ? 10 : 40).map((t: unknown) => String(t ?? "").slice(0, style ? 8000 : 4000));
  if (!texts.length) return json({ translations: [] });

  const hashes = await Promise.all(texts.map((t) => sha256((style ? style + "\n" : "") + target + "\n" + t)));
  const out: (string | null)[] = texts.map(() => null);
  const { data: cached } = await db.from("translations").select("hash, translated").in("hash", [...new Set(hashes)]);
  const hit = new Map((cached ?? []).map((c) => [c.hash as string, c.translated as string]));
  const miss: number[] = [];
  hashes.forEach((h, i) => {
    const v = hit.get(h);
    if (v !== undefined) out[i] = v;
    else if (texts[i].trim()) miss.push(i);
  });

  console.log("translate", JSON.stringify({ target, style, n: texts.length, cached: texts.length - miss.length, miss: miss.length }));
  if (miss.length) {
    // نترجم النصوص المختلفة فقط، على دفعات صغيرة
    const uniq = [...new Map(miss.map((i) => [hashes[i], i])).values()];
    for (let s = 0; s < uniq.length; s += 20) {
      const part = uniq.slice(s, s + 20);
      try {
        let res = await translate(key, target, part.map((i) => texts[i]), MODEL, style);
        // ترجمة مقبولة: بلغة الهدف (أحيانًا يعيد النموذج النص كما هو)
        // للإنجليزية: لا تبقى أي كلمة عربية (نصوص مختلطة مثل «شركة Zypro»)؛ للعربية: النتيجة عربية في أغلبها
        const ok = (src: string, t: string) => !!t && (target === "en"
          ? !/[\u0600-\u06FF]/.test(t)
          : (langOf(t) === "ar" || langOf(src) === "ar" || langOf(t) === null));
        const bad = part.map((i, k) => (ok(texts[i], res[k]) ? -1 : k)).filter((k) => k >= 0);
        if (bad.length) {
          try {
            // إعادة المحاولة بنموذج أقوى
            const again = await translate(key, target, bad.map((k) => texts[part[k]]), RETRY_MODEL, style);
            res = [...res];
            bad.forEach((k, j) => { res[k] = again[j]; });
          } catch (e) { console.error("translate retry", (e as Error).message); }
        }
        part.forEach((i, k) => {
          if (!ok(texts[i], res[k])) console.error("translate rejected", JSON.stringify({ src: texts[i].slice(0, 60), out: String(res[k]).slice(0, 60) }));
        });
        const rows = part.map((i, k) => ({ hash: hashes[i], target, translated: res[k] }))
          .filter((r, k) => ok(texts[part[k]], r.translated));
        if (rows.length) await db.from("translations").upsert(rows, { onConflict: "hash" });
        const byHash = new Map(rows.map((r) => [r.hash, r.translated]));
        miss.forEach((i) => { if (byHash.has(hashes[i])) out[i] = byHash.get(hashes[i])!; });
      } catch (e) {
        console.error("translate", (e as Error).message);
      }
    }
  }
  return json({ translations: out, v: CACHE_VERSION });
});

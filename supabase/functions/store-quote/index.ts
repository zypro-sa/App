// استقبال طلبات عرض السعر من متجر دفترة (zypro.daftra.com).
// تُنشر على Supabase باسم: store-quote  — مع إيقاف «Verify JWT» لأن المتجر عام.
//
// لا تحتاج أسرارًا إضافية: تستخدم SUPABASE_URL و SUPABASE_SERVICE_ROLE_KEY المتوفرة تلقائيًا.
// اختياري: STORE_ORIGINS  نطاقات مسموحة مفصولة بفواصل (الافتراضي: https://zypro.daftra.com)
//
// الطلب (POST, JSON):
//   { company, name, phone, email?, city?, notes?, items: [{id?, name, qty?, note?}], website?, t? }
//   - website: حقل مخفي لاصطياد البرامج الآلية، يجب أن يكون فارغًا
//   - t: عدد الثواني منذ فتح الصفحة (أقل من ٣ = آلي)

import { createClient } from "jsr:@supabase/supabase-js@2";

const allowed = (Deno.env.get("STORE_ORIGINS") ?? "https://zypro.daftra.com")
  .split(",").map((s) => s.trim()).filter(Boolean);

function cors(origin: string | null): Record<string, string> {
  const ok = origin && allowed.includes(origin) ? origin : allowed[0];
  return {
    "Access-Control-Allow-Origin": ok,
    "Access-Control-Allow-Headers": "content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin",
  };
}

const str = (v: unknown, max: number) => String(v ?? "").trim().slice(0, max);

async function sha256(s: string): Promise<string> {
  const buf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return Array.from(new Uint8Array(buf)).map((b) => b.toString(16).padStart(2, "0")).join("");
}

Deno.serve(async (req) => {
  const origin = req.headers.get("origin");
  const h = cors(origin);
  const json = (body: unknown, status = 200) =>
    new Response(JSON.stringify(body), { status, headers: { ...h, "Content-Type": "application/json" } });

  if (req.method === "OPTIONS") return new Response("ok", { headers: h });
  if (req.method !== "POST") return json({ error: "method" }, 405);
  if (origin && !allowed.includes(origin)) return json({ error: "origin" }, 403);

  // deno-lint-ignore no-explicit-any
  let body: any;
  try {
    body = await req.json();
  } catch {
    return json({ error: "bad_json" }, 400);
  }

  // برامج آلية: نرد بنجاح شكلي دون إنشاء شيء
  if (str(body.website, 200) !== "" || (typeof body.t === "number" && body.t < 3)) {
    return json({ ok: true, number: null });
  }

  const items = Array.isArray(body.items) ? body.items.slice(0, 30).map((it: Record<string, unknown>) => ({
    id: str(it?.id, 20),
    name: str(it?.name, 150),
    qty: Math.max(1, Math.min(999, parseInt(String(it?.qty ?? "1")) || 1)),
    note: str(it?.note, 1000),
  })).filter((it: { name: string }) => it.name !== "") : [];

  const payload = {
    company: str(body.company, 200),
    name: str(body.name, 120),
    phone: str(body.phone, 30),
    email: str(body.email, 200),
    city: str(body.city, 80),
    notes: str(body.notes, 3000),
    items,
  };

  if (!payload.name || payload.phone.replace(/\D/g, "").length < 9) return json({ error: "missing_contact" }, 400);
  if (items.length === 0) return json({ error: "no_items" }, 400);

  const ip = (req.headers.get("x-forwarded-for") ?? "").split(",")[0].trim() || "unknown";
  const ipHash = await sha256("zypro-store:" + ip);

  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false },
  });
  const { data, error } = await db.rpc("store_quote_request", { p: payload, p_ip_hash: ipHash });
  if (error) {
    const code = /rate_limited|missing_contact|no_items|too_many_items/.exec(error.message)?.[0] ?? "server";
    return json({ error: code }, code === "server" ? 500 : code === "rate_limited" ? 429 : 400);
  }
  return json({ ok: true, number: data?.number ?? null });
});

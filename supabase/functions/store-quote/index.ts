// استقبال طلبات عرض السعر من متجر دفترة (zypro.daftra.com).
// تُنشر على Supabase باسم: store-quote  — مع إيقاف «Verify JWT» لأن المتجر عام.
//
// تستخدم SUPABASE_URL و SUPABASE_SERVICE_ROLE_KEY المتوفرة تلقائيًا،
// و DAFTRA_SUBDOMAIN و DAFTRA_API_KEY (نفس أسرار المزامنة) لإنشاء مسودة عرض سعر في دفترة.
// إن لم تنجح خطوة دفترة يبقى الطلب في التطبيق ويُسجَّل السبب في الطلب.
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


// ---------------- دفترة: العميل + مسودة عرض السعر ----------------
declare const EdgeRuntime: { waitUntil(p: Promise<unknown>): void } | undefined;

function daftraBase(): string | null {
  const raw = (Deno.env.get("DAFTRA_SUBDOMAIN") ?? "").trim().replace(/^https?:\/\//, "").replace(/\/.*$/, "");
  if (!raw) return null;
  return `https://${raw.includes(".") ? raw : raw + ".daftra.com"}/api2`;
}

// deno-lint-ignore no-explicit-any
async function daftra(method: string, path: string, body?: unknown): Promise<any> {
  const base = daftraBase(), key = Deno.env.get("DAFTRA_API_KEY");
  if (!base || !key) throw new Error("أسرار دفترة غير مضافة");
  const res = await fetch(`${base}/${path}.json`, {
    method,
    headers: { apikey: key, Accept: "application/json", "Content-Type": "application/json" },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  // deno-lint-ignore no-explicit-any
  let json: any = null;
  try { json = JSON.parse(text); } catch { /* not json */ }
  if (!res.ok || (json && json.result && json.result !== "successful")) {
    const detail = json ? JSON.stringify(json.validation_errors ?? json.errors ?? json.message ?? json) : text;
    throw new Error(`دفترة ${path}: ${res.status} ${detail.slice(0, 400)}`);
  }
  return json;
}

type Item = { id: string; name: string; qty: number; note: string };

async function pushToDaftra(
  db: ReturnType<typeof createClient>,
  requestId: string,
  p: { company: string; name: string; phone: string; email: string; city: string; notes: string; items: Item[] },
) {
  const { data: req } = await db.from("requests")
    .select("id, number, description, custom, client:clients(id, name, daftra_id)").eq("id", requestId).single();
  if (!req) return;
  // deno-lint-ignore no-explicit-any
  const client = (req as any).client as { id: string; name: string; daftra_id: number | null };
  // deno-lint-ignore no-explicit-any
  const custom = ((req as any).custom ?? {}) as Record<string, unknown>;
  try {
    // ١) العميل في دفترة
    let daftraClient = client.daftra_id;
    if (!daftraClient) {
      const phone = p.phone.replace(/\D/g, "");
      const c = await daftra("POST", "clients", {
        Client: {
          type: 2,
          business_name: (p.company || p.name).slice(0, 200),
          first_name: p.name.slice(0, 100),
          phone1: phone,
          email: p.email || undefined,
          city: p.city || undefined,
          country_code: "SA",
          notes: "أُضيف من متجر Zypro الإلكتروني",
        },
      });
      daftraClient = Number(c?.id);
      if (!daftraClient) throw new Error("لم ترجع دفترة رقم العميل");
      await db.from("clients").update({ daftra_id: daftraClient }).eq("id", client.id);
    }

    // ٢) أسعار الخدمات من دفترة (السعر المسجل للخدمة، ويعدّله الموظف قبل الإرسال)
    const prices = await Promise.all(p.items.map(async (it) => {
      if (!/^\d+$/.test(it.id)) return 0;
      try {
        const r = await daftra("GET", `products/${it.id}`);
        return Number(r?.data?.Product?.unit_price ?? r?.Product?.unit_price ?? 0) || 0;
      } catch { return 0; }
    }));

    // ٣) مسودة عرض السعر (رقم الطلب في الملاحظات ليرتبط العرض بطلبه عند المزامنة)
    const notes = `طلب #${req.number} من المتجر الإلكتروني` +
      (p.notes ? `\nملاحظات العميل: ${p.notes}` : "") +
      `\nالتواصل: ${p.name} · ${p.phone}${p.email ? " · " + p.email : ""}`;
    const today = new Date();
    const iso = today.toISOString().slice(0, 10);
    const dmy = `${iso.slice(8, 10)}/${iso.slice(5, 7)}/${iso.slice(0, 4)}`;
    const fullItems = p.items.map((it, i) => ({
      ...(/^\d+$/.test(it.id) ? { product_id: Number(it.id) } : {}),
      item: it.name,
      description: it.note || "",
      unit_price: prices[i],
      quantity: it.qty || 1,
    }));
    const plainItems = p.items.map((it, i) => ({
      item: it.name + (it.note ? ` — ${it.note}` : ""),
      unit_price: prices[i],
      quantity: it.qty || 1,
    }));
    // payment_status = -1 هي «مسودة» لعروض الأسعار في دفترة (draft وحده لا يكفي)
    // دفترة تطلب بريد العميل إذا كانت طريقة الإرسال الافتراضية «بالبريد»؛ عند غيابه نضع بريد المكتب (المسودة لا تُرسل تلقائيًا)
    const clientEmail = p.email || "info@zypro.sa";
    const head = (date: string) => ({
      client_id: daftraClient, date, currency_code: "SAR", store_id: 0, draft: 1, payment_status: -1, notes,
      client_email: clientEmail, client_business_name: (p.company || p.name).slice(0, 200),
    });
    // نجرّب صيغًا متدرجة؛ دفترة لا توضح سبب الرفض دائمًا
    const variants: unknown[] = [
      { Invoice: head(iso), InvoiceItem: fullItems },
      { Invoice: head(iso), InvoiceItem: plainItems },
      { Invoice: head(dmy), InvoiceItem: plainItems },
      { Estimate: head(iso), InvoiceItem: plainItems },
    ];
    // deno-lint-ignore no-explicit-any
    let est: any = null;
    const errors: string[] = [];
    for (const body of variants) {
      try { est = await daftra("POST", "estimates", body); break; }
      catch (e) { errors.push(String((e as Error).message ?? e)); }
    }
    if (!est) throw new Error(errors.join(" | "));
    const estId = Number(est?.id);
    let estNo: string | null = null;
    try {
      const g = await daftra("GET", `estimates/${estId}`);
      estNo = String(g?.data?.Estimate?.no ?? g?.Estimate?.no ?? "") || null;
    } catch { /* ignore */ }
    await db.from("requests").update({
      custom: { ...custom, daftra_estimate_id: estId, daftra_estimate_no: estNo, daftra_error: null },
      // deno-lint-ignore no-explicit-any
      description: `${(req as any).description ?? ""}\n\nمسودة عرض السعر في دفترة: ${estNo ? "رقم " + estNo : "#" + estId}`,
    }).eq("id", requestId);
  } catch (e) {
    await db.from("requests").update({
      custom: { ...custom, daftra_error: String((e as Error).message ?? e).slice(0, 1500) },
    }).eq("id", requestId);
  }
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
  // مسودة عرض السعر في دفترة: بعد الرد على المتجر حتى لا ينتظر العميل
  if (data?.request) {
    const job = pushToDaftra(db, data.request as string, payload);
    if (typeof EdgeRuntime !== "undefined" && EdgeRuntime?.waitUntil) EdgeRuntime.waitUntil(job);
    else await job;
  }
  return json({ ok: true, number: data?.number ?? null });
});

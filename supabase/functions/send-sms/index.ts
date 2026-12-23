// رسائل SMS للعملاء عبر «تقنيات» (Taqnyat) — تُنشر باسم: send-sms
// مع إيقاف «Verify JWT» (توكنات التطبيق ES256)؛ الدالة تتحقق من المستخدم بنفسها.
//
// الأسرار:
//   TAQNYAT_API_KEY  (مطلوب) Bearer Token من حساب تقنيات ← المطورين ← Application
//   TAQNYAT_SENDER   (اختياري) اسم المرسل المعتمد، الافتراضي Zypro
//
// الطلب:
//   { action: "status" }                         → { configured, sender }
//   { action: "send", meeting_id, phones[], body, reminder?: { body, at } }
//       يرسل الآن، ويجدول التذكير لدى تقنيات في الوقت at (ISO) إن كان بعد ١٠ دقائق على الأقل
//   { action: "cancel_reminders", meeting_id }   → يلغي التذكيرات المجدولة (عند التأجيل أو الإلغاء)
// كل رسالة تُسجَّل في جدول meeting_sms.

import { createClient } from "jsr:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });
const API = "https://api.taqnyat.sa";

/** 05xxxxxxxx · 5xxxxxxxx · +9665… · 009665… → 9665xxxxxxxx؛ الأرقام الدولية الأخرى كما هي */
function normPhone(raw: unknown): string | null {
  let d = String(raw ?? "").replace(/[٠-٩]/g, (c) => String("٠١٢٣٤٥٦٧٨٩".indexOf(c))).replace(/\D/g, "");
  if (d.startsWith("00")) d = d.slice(2);
  if (d.startsWith("05") && d.length === 10) d = "966" + d.slice(1);
  else if (d.startsWith("5") && d.length === 9) d = "966" + d;
  return /^\d{9,15}$/.test(d) ? d : null;
}

/** وقت الرياض بصيغة تقنيات للجدولة: YYYY-MM-DDTHH:mm */
function riyadh(iso: Date): string {
  const t = new Date(iso.getTime() + 3 * 3600_000);
  return t.toISOString().slice(0, 16);
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method" }, 405);

  const url = Deno.env.get("SUPABASE_URL")!;
  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const authHeader = req.headers.get("Authorization") ?? "";
  const { data: auth, error: authErr } = await admin.auth.getUser(authHeader.replace(/^Bearer\s+/i, ""));
  if (authErr || !auth.user) return json({ error: "unauthorized" }, 401);
  const { data: me } = await admin.from("profiles").select("is_active").eq("id", auth.user.id).single();
  if (!me?.is_active) return json({ error: "forbidden" }, 403);

  // deno-lint-ignore no-explicit-any
  let body: any;
  try { body = await req.json(); } catch { return json({ error: "bad_json" }, 400); }
  const action = String(body?.action ?? "");
  const key = (Deno.env.get("TAQNYAT_API_KEY") ?? "").trim();
  const sender = (Deno.env.get("TAQNYAT_SENDER") ?? "Zypro").trim();
  if (action === "status") return json({ configured: !!key, sender });
  if (!key) return json({ error: "sms_not_configured" }, 503);

  // الاجتماع بصلاحيات المستخدم: من لا يرى الاجتماع لا يرسل عنه
  const userDb = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: authHeader } },
  });
  const meetingId = String(body?.meeting_id ?? "");
  const { data: m } = await userDb.from("meetings").select("id, start_at").eq("id", meetingId).maybeSingle();
  if (!m) return json({ error: "meeting_not_found" }, 404);

  const headers = { Authorization: `Bearer ${key}`, "Content-Type": "application/json; charset=UTF-8", Accept: "application/json" };
  const sendOne = async (phones: string[], text: string, at?: Date) => {
    const r = await fetch(`${API}/v1/messages`, {
      method: "POST",
      headers,
      body: JSON.stringify({ recipients: phones, body: text, sender, ...(at ? { scheduledDatetime: riyadh(at) } : {}) }),
    });
    // deno-lint-ignore no-explicit-any
    let d: any = {};
    try { d = await r.json(); } catch { /* نص غير JSON */ }
    if (!r.ok || (d.statusCode && d.statusCode >= 400)) {
      console.error("taqnyat send", r.status, JSON.stringify(d).slice(0, 300));
      const msg = String(d.message ?? "");
      const code = r.status === 401 ? "sms_auth" : /balance|رصيد/i.test(msg) ? "sms_balance" : /sender/i.test(msg) ? "sms_sender" : "sms_failed";
      return { ok: false as const, code, detail: msg.slice(0, 200) };
    }
    return { ok: true as const, id: d.messageId != null ? String(d.messageId) : null, cost: d.cost ?? null };
  };

  if (action === "send") {
    const phones = [...new Set((Array.isArray(body?.phones) ? body.phones : []).map(normPhone).filter(Boolean) as string[])].slice(0, 10);
    const text = String(body?.body ?? "").trim().slice(0, 600);
    if (!phones.length) return json({ error: "no_recipients" }, 400);
    if (!text) return json({ error: "empty_body" }, 400);

    const now = await sendOne(phones, text);
    const log = (kind: string, status: string, extra: Record<string, unknown>) =>
      admin.from("meeting_sms").insert({ meeting_id: m.id, kind, phones, body: extra.body ?? text, status, created_by: auth.user.id, ...extra });
    if (!now.ok) {
      await log("details", "failed", { error: now.code + (now.detail ? ": " + now.detail : "") });
      return json({ error: now.code, detail: now.detail }, 502);
    }
    await log("details", "sent", { taqnyat_id: now.id });

    // التذكير: يُجدول لدى تقنيات نفسها، فلا يحتاج التطبيق أن يكون مفتوحًا
    let reminder: { scheduled_at: string } | { error: string } | null = null;
    const rText = String(body?.reminder?.body ?? "").trim().slice(0, 600);
    const at = body?.reminder?.at ? new Date(String(body.reminder.at)) : null;
    if (rText && at && !isNaN(at.getTime())) {
      if (at.getTime() < Date.now() + 10 * 60_000) {
        reminder = { error: "reminder_too_soon" };
      } else {
        // تذكير سابق مجدول لنفس الاجتماع يُلغى حتى لا يصل تذكيران
        await cancelScheduled(admin, headers, m.id);
        const r = await sendOne(phones, rText, at);
        if (r.ok) {
          await log("reminder", "scheduled", { taqnyat_id: r.id, body: rText, scheduled_at: at.toISOString() });
          reminder = { scheduled_at: at.toISOString() };
        } else {
          await log("reminder", "failed", { body: rText, scheduled_at: at.toISOString(), error: r.code });
          reminder = { error: r.code };
        }
      }
    }
    return json({ ok: true, sent: phones.length, reminder });
  }

  if (action === "cancel_reminders") {
    return json({ ok: true, cancelled: await cancelScheduled(admin, headers, m.id) });
  }

  return json({ error: "bad_action" }, 400);
});

// deno-lint-ignore no-explicit-any
async function cancelScheduled(admin: any, headers: Record<string, string>, meetingId: string): Promise<number> {
  const { data: rows } = await admin.from("meeting_sms").select("id, taqnyat_id")
    .eq("meeting_id", meetingId).eq("status", "scheduled").gt("scheduled_at", new Date().toISOString());
  let n = 0;
  for (const row of rows ?? []) {
    let ok = !row.taqnyat_id;
    if (row.taqnyat_id) {
      const r = await fetch(`${API}/v1/messages/delete`, { method: "DELETE", headers, body: JSON.stringify({ deleteId: Number(row.taqnyat_id) }) });
      ok = r.ok;
      if (!ok) console.error("taqnyat delete", r.status, (await r.text()).slice(0, 200));
      else await r.body?.cancel();
    }
    if (ok) {
      await admin.from("meeting_sms").update({ status: "cancelled" }).eq("id", row.id);
      n++;
    }
  }
  return n;
}

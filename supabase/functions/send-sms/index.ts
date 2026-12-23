// رسائل الجوال التلقائية للاجتماعات عبر «تقنيات» (Taqnyat) — تُنشر باسم: send-sms
// مع إيقاف «Verify JWT» (توكنات التطبيق ES256)؛ الدالة تتحقق من المستخدم بنفسها.
//
// الأسرار:
//   TAQNYAT_API_KEY  (مطلوب) Bearer Token من حساب تقنيات ← المطورين ← Application
//   TAQNYAT_SENDER   (اختياري) اسم المرسل المعتمد، الافتراضي Zypro
//
// الطلب (يستدعيه التطبيق بعد كل حدث على الاجتماع):
//   { action: "status" }                                  → { configured, sender }
//   { action: "templates" }                               → { defaults, placeholders } النصوص الافتراضية للتعديل في التطبيق
//   { action: "event", meeting_id, event }                 event:
//       created      تحديد موعد  → العميل + المشاركون، ويُجدول التذكير
//       rescheduled  تغيير الموعد → العميل + المشاركون، ويُعاد جدولة التذكير
//       postponed    تأجيل دون موعد → العميل + المشاركون، ويُلغى التذكير
//       cancelled    لم يُعقد      → العميل + المشاركون، ويُلغى التذكير
//       done         انعقد         → شكر للعميل بعد انتهاء مدة الاجتماع (يُجدول إن لم تنتهِ بعد)
//       reopened     أُعيد مجدولًا → يُلغى ما جُدول (الشكر) ويُعاد جدولة التذكير
// التذكيرات ورسالة الشكر تُجدول لدى تقنيات نفسها (scheduledDatetime) وتُلغى عند تغيّر الاجتماع.
// المحاضر وملخصاتها تُرسل بالإيميل فقط (send-minutes)، لا بالرسائل.
// الإعدادات من org_settings: sms_enabled · sms_team · sms_thanks · sms_reminder_minutes · sms_templates (نصوص معدّلة)

import { createClient } from "jsr:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });
const API = "https://api.taqnyat.sa";
const MIN = 60_000;

/** 05xxxxxxxx · 5xxxxxxxx · +9665… · 009665… → 9665xxxxxxxx؛ الأرقام الدولية الأخرى كما هي */
function normPhone(raw: unknown): string | null {
  let d = String(raw ?? "").replace(/[٠-٩]/g, (c) => String("٠١٢٣٤٥٦٧٨٩".indexOf(c))).replace(/\D/g, "");
  if (d.startsWith("00")) d = d.slice(2);
  if (d.startsWith("05") && d.length === 10) d = "966" + d.slice(1);
  else if (d.startsWith("5") && d.length === 9) d = "966" + d;
  return /^\d{9,15}$/.test(d) ? d : null;
}
const uniq = (a: (string | null)[]) => [...new Set(a.filter(Boolean) as string[])];

/** وقت الرياض بصيغة تقنيات للجدولة: YYYY-MM-DDTHH:mm */
const riyadhStamp = (d: Date) => new Date(d.getTime() + 3 * 3600_000).toISOString().slice(0, 16);
/** التاريخ بالأرقام بتوقيت الرياض: 24-12-2026 */
const numDate = (d: Date) => riyadhStamp(d).slice(0, 10).split("-").reverse().join("-");
const dayFmt = new Intl.DateTimeFormat("ar-SA-u-ca-gregory-nu-latn", { timeZone: "Asia/Riyadh", weekday: "long", day: "numeric", month: "long" });
// النصوص الافتراضية؛ تُستبدل بما يُحفظ في org_settings.sms_templates من لوحة التحكم.
// السطر الذي يبقى بعد التعبئة عنوانًا بلا قيمة (مثل «المرجع:») يُحذف.
// لكل رسالة قالبان: عربي، وإنجليزي بمفتاح ينتهي بـ _en. العميل حسب clients.locale، والفريق حسب profiles.locale.
const PLACEHOLDERS = ["{العنوان}", "{اليوم}", "{التاريخ}", "{الوقت}", "{المكان}", "{العميل}", "{المرجع}", "{هاتف_الشركة}"];
const PLACEHOLDERS_EN = ["{TITLE}", "{DAY}", "{DATE}", "{TIME}", "{PLACE}", "{CLIENT}", "{REF}", "{PHONE}"];
const DEFAULTS: Record<string, string> = {
  created_client: "تم تحديد موعد اجتماعكم\nيوم {اليوم} الساعة {الوقت}\n{المكان}\nالمرجع: {المرجع}",
  created_team: "تمت دعوتك لاجتماع مع {العميل} في {التاريخ}\nالوقت: {الوقت}",
  rescheduled_client: "نعتذر عن تغيير الموعد، وموعد اجتماعكم الجديد:\nيوم {اليوم} الساعة {الوقت}\n{المكان}\nالمرجع: {المرجع}",
  rescheduled_team: "تغيّر موعد اجتماعك مع {العميل} إلى {التاريخ}\nالوقت: {الوقت}",
  reminder_client: "تذكير بموعد اجتماعكم\n{اليوم} الساعة {الوقت}\n{المكان}\nللتعديل: {هاتف_الشركة}",
  reminder_team: "تذكير: اجتماعك مع {العميل} في {التاريخ}\nالوقت: {الوقت}",
  postponed_client: "نعتذر، تم تأجيل اجتماعكم المقرر يوم {اليوم}، وسنتواصل معكم لتحديد موعد جديد.\nللاستفسار: {هاتف_الشركة}",
  postponed_team: "تأجّل اجتماعك مع {العميل} المقرر في {التاريخ}",
  cancelled_client: "تعذّر انعقاد اجتماعكم المقرر يوم {اليوم}\nسنتواصل معكم لترتيب موعد آخر\nالمرجع: {المرجع}",
  cancelled_team: "تعذّر انعقاد اجتماعك مع {العميل} المقرر في {التاريخ}",
  thanks_client: "سعدنا بلقائكم اليوم، شكرًا لوقتكم\nسيصلكم محضر الاجتماع على بريدكم الإلكتروني\nالمرجع: {المرجع}",
  created_client_en: "Your meeting has been scheduled\n{DAY} at {TIME}\n{PLACE}\nRef: {REF}",
  created_team_en: "You are invited to a meeting with {CLIENT} on {DATE}\nTime: {TIME}",
  rescheduled_client_en: "We apologise for the change. Your new meeting time:\n{DAY} at {TIME}\n{PLACE}\nRef: {REF}",
  rescheduled_team_en: "Your meeting with {CLIENT} moved to {DATE}\nTime: {TIME}",
  reminder_client_en: "Reminder of your meeting\n{DAY} at {TIME}\n{PLACE}\nTo reschedule: {PHONE}",
  reminder_team_en: "Reminder: your meeting with {CLIENT} on {DATE}\nTime: {TIME}",
  postponed_client_en: "We are sorry, your meeting on {DAY} has been postponed. We will contact you to set a new time.\nInquiries: {PHONE}",
  postponed_team_en: "Your meeting with {CLIENT} on {DATE} was postponed",
  cancelled_client_en: "Your meeting on {DAY} could not take place\nWe will contact you to arrange another time\nRef: {REF}",
  cancelled_team_en: "Your meeting with {CLIENT} on {DATE} did not take place",
  thanks_client_en: "It was a pleasure meeting you today, thank you for your time\nThe meeting minutes will be sent to your email\nRef: {REF}",
};
function fill(tpl: string, v: Record<string, string>): string {
  // «مع {العميل}» بلا عميل: تُحذف العبارة كلها
  for (const [k, val] of Object.entries(v)) {
    if (!val) tpl = tpl.split(` مع ${k}`).join("").split(`مع ${k}`).join("").split(` with ${k}`).join("");
  }
  return tpl.split("\n").map((line) => {
    let empty = false;
    const out = line.replace(/\{[^{}]+\}/g, (k) => {
      const val = v[k] ?? k;
      if (!val) empty = true;
      return val;
    });
    // سطر قيمته فارغة: يُحذف إن بقي عنوانًا فقط، ويُنظَّف من «مع » المعلّقة
    if (empty && (/[:：]\s*$/.test(out) || !out.trim())) return null;
    return out.replace(/ {2,}/g, " ");
  }).filter((l) => l !== null).join("\n").trim();
}

const timeFmt = new Intl.DateTimeFormat("ar-SA-u-nu-latn", { timeZone: "Asia/Riyadh", hour: "numeric", minute: "2-digit", hour12: true });
// القوالب الإنجليزية: {DAY} = Thu 24 Dec · {TIME} = 2:30 PM
const dayEn = new Intl.DateTimeFormat("en-GB", { timeZone: "Asia/Riyadh", weekday: "short", day: "numeric", month: "short" });
const timeEn = new Intl.DateTimeFormat("en-US", { timeZone: "Asia/Riyadh", hour: "numeric", minute: "2-digit", hour12: true });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method" }, 405);

  const url = Deno.env.get("SUPABASE_URL")!;
  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false, autoRefreshToken: false } });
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
  if (action === "templates") return json({ defaults: DEFAULTS, placeholders: PLACEHOLDERS, placeholders_en: PLACEHOLDERS_EN });
  if (action !== "event") return json({ error: "bad_action" }, 400);

  // الاجتماع بصلاحيات المستخدم: من لا يرى الاجتماع لا يرسل عنه
  const userDb = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: authHeader } },
  });
  const meetingId = String(body?.meeting_id ?? "");
  const { data: seen } = await userDb.from("meetings").select("id").eq("id", meetingId).maybeSingle();
  if (!seen) return json({ error: "meeting_not_found" }, 404);
  const { data: m } = await admin.from("meetings")
    .select("id, ref, title, start_at, end_at, type, location, status, client_id, client:clients(name, locale)")
    .eq("id", meetingId).single();
  const { data: cfg } = await admin.from("org_settings")
    .select("sms_enabled, sms_team, sms_thanks, sms_reminder_minutes, sms_templates, phone").eq("id", 1).maybeSingle();
  const event = String(body?.event ?? "");
  if (!key || cfg?.sms_enabled === false) return json({ ok: true, skipped: key ? "disabled" : "not_configured" });

  const headers = { Authorization: `Bearer ${key}`, "Content-Type": "application/json; charset=UTF-8", Accept: "application/json" };
  const taqnyat = async (phones: string[], text: string, at?: Date) => {
    const r = await fetch(`${API}/v1/messages`, {
      method: "POST",
      headers,
      body: JSON.stringify({ recipients: phones, body: text, sender, ...(at ? { scheduledDatetime: riyadhStamp(at) } : {}) }),
    });
    // deno-lint-ignore no-explicit-any
    let d: any = {};
    try { d = await r.json(); } catch { /* نص غير JSON */ }
    if (!r.ok || (d.statusCode && d.statusCode >= 400)) {
      console.error("taqnyat send", r.status, JSON.stringify(d).slice(0, 300));
      return { ok: false as const, error: `${r.status} ${String(d.message ?? "").slice(0, 150)}` };
    }
    return { ok: true as const, id: d.messageId != null ? String(d.messageId) : null };
  };
  const send = async (kind: string, audience: "client" | "team", phones: string[], text: string, at?: Date) => {
    if (!phones.length || !text) return;
    const r = await taqnyat(phones, text, at);
    await admin.from("meeting_sms").insert({
      meeting_id: m.id, kind, audience, phones, body: text, created_by: auth.user.id,
      status: r.ok ? (at ? "scheduled" : "sent") : "failed",
      taqnyat_id: r.ok ? r.id : null, scheduled_at: at?.toISOString() ?? null, error: r.ok ? null : r.error,
    });
  };

  // المستلمون: جهة اتصال العميل الرئيسية (أو أول جهة لها جوال) + جهات العميل المدعوة،
  // والمشاركون من الفريق
  const { data: contacts } = m.client_id
    ? await admin.from("contacts").select("id, phone, is_primary").eq("client_id", m.client_id).is("deleted_at", null).not("phone", "is", null)
    : { data: [] };
  const { data: att } = await admin.from("meeting_attendees").select("user_id, contact_id").eq("meeting_id", m.id).is("deleted_at", null);
  const invitedContacts = new Set((att ?? []).map((a) => a.contact_id).filter(Boolean));
  const withPhone = (contacts ?? []).filter((c) => normPhone(c.phone));
  const main = withPhone.find((c) => c.is_primary) ?? withPhone[0];
  const client = uniq([main ? normPhone(main.phone) : null, ...withPhone.filter((c) => invitedContacts.has(c.id)).map((c) => normPhone(c.phone))]);
  // كل أعضاء الفريق المشاركين في الاجتماع، ومنهم من نفّذ الإجراء إن كان مشاركًا
  const teamIds = (att ?? []).map((a) => a.user_id).filter(Boolean);
  const { data: team } = cfg?.sms_team !== false && teamIds.length
    ? await admin.from("profiles").select("phone, locale").in("id", teamIds).eq("is_active", true)
    : { data: [] };
  const teamOf = (lang: string) => uniq((team ?? []).filter((p) => (p.locale === "en" ? "en" : "ar") === lang).map((p) => normPhone(p.phone))).filter((p) => !client.includes(p));
  const teamAr = teamOf("ar"), teamEn = teamOf("en");
  // deno-lint-ignore no-explicit-any
  const clientLang = (m as any).client?.locale === "en" ? "en" : "ar";

  // نص الرسائل: القالب المعدّل من لوحة التحكم أو الافتراضي
  const start = new Date(m.start_at), end = new Date(m.end_at);
  const loc = String(m.location ?? "").trim();
  const vars: Record<string, string> = {
    "{العنوان}": String(m.title ?? "").slice(0, 80),
    "{اليوم}": dayFmt.format(start),
    "{التاريخ}": numDate(start),
    "{الوقت}": timeFmt.format(start),
    "{المكان}": m.type === "online" ? (loc ? `عن بُعد: ${loc}` : "عن بُعد") : m.type === "call" ? "مكالمة هاتفية" : `المكان: ${loc || "مكتب Zypro"}`,
    // deno-lint-ignore no-explicit-any
    "{العميل}": String((m as any).client?.name ?? "").slice(0, 60),
    "{المرجع}": String(m.ref ?? ""),
    "{هاتف_الشركة}": String(cfg?.phone ?? ""),
    // القوالب الإنجليزية
    "{TITLE}": String(m.title ?? "").slice(0, 80),
    "{DAY}": dayEn.format(start),
    "{DATE}": numDate(start),
    "{TIME}": timeEn.format(start),
    "{PLACE}": m.type === "online" ? (loc ? `Online: ${loc}` : "Online") : m.type === "call" ? "Phone call" : `Location: ${loc || "Zypro office"}`,
    // deno-lint-ignore no-explicit-any
    "{CLIENT}": String((m as any).client?.name ?? "").slice(0, 60),
    "{REF}": String(m.ref ?? ""),
    "{PHONE}": String(cfg?.phone ?? ""),
  };
  const custom = (cfg?.sms_templates ?? {}) as Record<string, string>;
  const text = (k: string, lang = "ar") => {
    const key = lang === "en" ? `${k}_en` : k;
    return fill(String(custom[key] ?? "").trim() || DEFAULTS[key], vars);
  };
  // رسالة العميل بلغته، ورسالة الفريق لكل عضو بلغته
  const toClient = (kind: string, k: string, at?: Date) => send(kind, "client", client, text(k, clientLang), at);
  const toTeam = async (kind: string, k: string, at?: Date) => {
    await send(kind, "team", teamAr, text(k, "ar"), at);
    await send(kind, "team", teamEn, text(k, "en"), at);
  };

  // إلغاء ما جُدول لدى تقنيات (تذكير / شكر) لهذا الاجتماع
  const cancelScheduled = async () => {
    const { data: rows } = await admin.from("meeting_sms").select("id, taqnyat_id")
      .eq("meeting_id", m.id).eq("status", "scheduled").gt("scheduled_at", new Date().toISOString());
    for (const row of rows ?? []) {
      let ok = !row.taqnyat_id;
      if (row.taqnyat_id) {
        const r = await fetch(`${API}/v1/messages/delete`, { method: "DELETE", headers, body: JSON.stringify({ deleteId: Number(row.taqnyat_id) }) });
        ok = r.ok;
        if (!ok) console.error("taqnyat delete", r.status, (await r.text()).slice(0, 200));
        else await r.body?.cancel();
      }
      if (ok) await admin.from("meeting_sms").update({ status: "cancelled" }).eq("id", row.id);
    }
  };
  const scheduleReminders = async () => {
    const lead = Number(cfg?.sms_reminder_minutes ?? 1440);
    if (!lead) return;
    const at = new Date(start.getTime() - lead * MIN);
    if (at.getTime() < Date.now() + 10 * MIN) return; // الموعد أقرب من وقت التذكير
    await toClient("reminder", "reminder_client", at);
    await toTeam("reminder", "reminder_team", at);
  };
  const already = async (kind: string) => {
    const { count } = await admin.from("meeting_sms").select("id", { count: "exact", head: true })
      .eq("meeting_id", m.id).eq("kind", kind).in("status", ["sent", "scheduled"]);
    return (count ?? 0) > 0;
  };
  const upcoming = start.getTime() > Date.now();

  switch (event) {
    case "created":
      if (!upcoming || m.status !== "scheduled" || await already("created")) break;
      await toClient("created", "created_client");
      await toTeam("created", "created_team");
      await scheduleReminders();
      break;
    case "rescheduled":
      await cancelScheduled();
      if (!upcoming || m.status !== "scheduled") break;
      await toClient("rescheduled", "rescheduled_client");
      await toTeam("rescheduled", "rescheduled_team");
      await scheduleReminders();
      break;
    case "postponed":
      await cancelScheduled();
      await toClient("postponed", "postponed_client");
      await toTeam("postponed", "postponed_team");
      break;
    case "cancelled":
      await cancelScheduled();
      await toClient("cancelled", "cancelled_client");
      await toTeam("cancelled", "cancelled_team");
      break;
    case "done": {
      if (m.status !== "done") break;
      await cancelScheduled(); // لا تذكير بعد انعقاده
      if (cfg?.sms_thanks === false || await already("thanks")) break;
      const after = new Date(end.getTime() + 5 * MIN);
      if (after.getTime() > Date.now() + 10 * MIN) await toClient("thanks", "thanks_client", after); // بعد انتهاء مدته
      else if (Date.now() - end.getTime() < 12 * 3600_000) await toClient("thanks", "thanks_client"); // انتهى قبل قليل
      break; // سُجّل انعقاده بعد أكثر من ١٢ ساعة: لا شكر متأخر
    }
    case "reopened":
      await cancelScheduled();
      if (upcoming && m.status === "scheduled") await scheduleReminders();
      break;
    default:
      return json({ error: "bad_event" }, 400);
  }
  return json({ ok: true, client: client.length, team: teamAr.length + teamEn.length, lang: clientLang });
});

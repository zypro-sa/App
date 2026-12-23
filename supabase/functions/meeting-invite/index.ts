// دعوة الاجتماع بالبريد (بطاقة بهوية Zypro) مع تأكيد الحضور — تُنشر باسم: meeting-invite
// مع إيقاف «Verify JWT»: الإرسال يتحقق من المستخدم بنفسه، والرد يتم برمز الدعوة من صفحة app.zypro.sa/rsvp.html
//
// الأسرار: SMTP_USER · SMTP_PASS (نفس حساب send-minutes، مثل meetings@zypro.sa) · (اختياري) SMTP_HOST · SMTP_PORT · MAIL_FROM_NAME
//
// الطلب:
//   { action: "send", meeting_id }                  (مستخدم التطبيق) يرسل الدعوة لجهات اتصال العميل التي لها بريد
//   { action: "view", token }                       (عام) ملخص الاجتماع وحالة الرد لصفحة الرد
//   { action: "respond", token, answer, note? }     (عام) answer: accepted | reschedule | declined — ويُشعَر الفريق

import { createClient } from "jsr:@supabase/supabase-js@2";
import nodemailer from "npm:nodemailer@6.9.16";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });
const APP = "https://app.zypro.sa";
const LOGO = `${APP}/zypro_wordmark_light.png`;
const NAVY = "#34343F", GREEN = "#18C894", INK = "#1F2430", MUTED = "#6B7280", LINE = "#E6E8EC";

const dayFmt = new Intl.DateTimeFormat("ar-SA-u-ca-gregory-nu-latn", { timeZone: "Asia/Riyadh", weekday: "long", day: "numeric", month: "long", year: "numeric" });
const timeFmt = new Intl.DateTimeFormat("ar-SA-u-nu-latn", { timeZone: "Asia/Riyadh", hour: "numeric", minute: "2-digit", hour12: true });
const esc = (s: unknown) => String(s ?? "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
const isUrl = (s: string) => /^https?:\/\//i.test(s.trim());
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

// deno-lint-ignore no-explicit-any
type Meeting = any;

function durationText(min: number): string {
  if (min <= 0) return "";
  if (min < 60) return `${min} دقيقة`;
  const h = Math.floor(min / 60), m = min % 60;
  const hs = h === 1 ? "ساعة" : h === 2 ? "ساعتان" : `${h} ساعات`;
  return m ? `${hs} و${m} دقيقة` : hs;
}

function placeOf(m: Meeting): { label: string; value: string; link?: string; linkLabel?: string } {
  const loc = String(m.location ?? "").trim();
  if (m.type === "online") {
    return { label: "الاجتماع", value: "عن بُعد", ...(isUrl(loc) ? { link: loc, linkLabel: "الانضمام إلى الاجتماع" } : loc ? { value: `عن بُعد · ${loc}` } : {}) };
  }
  if (m.type === "call") return { label: "الاجتماع", value: "مكالمة هاتفية" };
  const place = loc || "مكتب Zypro";
  return {
    label: "المكان",
    value: isUrl(place) ? "الموقع على الخريطة" : place,
    link: isUrl(place) ? place : `https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(place === "مكتب Zypro" ? "Zypro Jubail" : place)}`,
    linkLabel: "فتح الموقع في الخرائط",
  };
}

/** وقت UTC بصيغة iCalendar */
const ics = (d: Date) => d.toISOString().replace(/[-:]/g, "").replace(/\.\d{3}/, "");

function calendarFile(m: Meeting, org: string): string {
  const p = placeOf(m);
  const fold = (s: string) => s.replace(/\\/g, "\\\\").replace(/;/g, "\\;").replace(/,/g, "\\,").replace(/\n/g, "\\n");
  return [
    "BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Zypro//Meetings//AR", "CALSCALE:GREGORIAN", "METHOD:PUBLISH",
    "BEGIN:VEVENT",
    `UID:${m.id}@zypro.sa`,
    `DTSTAMP:${ics(new Date())}`,
    `DTSTART:${ics(new Date(m.start_at))}`,
    `DTEND:${ics(new Date(m.end_at))}`,
    `SUMMARY:${fold(`${m.title} · ${org}`)}`,
    `LOCATION:${fold(p.link && m.type === "online" ? p.link : p.value)}`,
    `DESCRIPTION:${fold(`${m.ref ? `المرجع: ${m.ref}\n` : ""}${p.link ?? ""}`)}`,
    "BEGIN:VALARM", "TRIGGER:-PT60M", "ACTION:DISPLAY", "DESCRIPTION:Reminder", "END:VALARM",
    "END:VEVENT", "END:VCALENDAR",
  ].join("\r\n");
}

function googleCalendarLink(m: Meeting, org: string): string {
  const p = placeOf(m);
  const q = new URLSearchParams({
    action: "TEMPLATE",
    text: `${m.title} · ${org}`,
    dates: `${ics(new Date(m.start_at))}/${ics(new Date(m.end_at))}`,
    details: m.ref ? `المرجع: ${m.ref}` : "",
    location: p.link && m.type === "online" ? p.link : p.value,
  });
  return `https://calendar.google.com/calendar/render?${q}`;
}

// deno-lint-ignore no-explicit-any
function inviteHtml(m: Meeting, invite: any, cfg: any): string {
  const start = new Date(m.start_at), end = new Date(m.end_at);
  const p = placeOf(m);
  const org = cfg?.company_name_ar || "Zypro";
  const rsvp = (a: string) => `${APP}/rsvp.html?t=${invite.token}&a=${a}`;
  const row = (label: string, value: string, extra = "") => `
    <tr>
      <td style="padding:12px 0;border-bottom:1px solid ${LINE};width:92px;vertical-align:top;color:${MUTED};font-size:13px;">${label}</td>
      <td style="padding:12px 0;border-bottom:1px solid ${LINE};vertical-align:top;color:${INK};font-size:15px;font-weight:600;line-height:1.6;">${value}${extra}</td>
    </tr>`;
  const btn = (href: string, text: string, bg: string, fg: string, border: string) => `
    <a href="${href}" class="btn" style="display:inline-block;min-width:128px;margin:5px 4px;padding:13px 16px;border-radius:12px;background:${bg};color:${fg};border:1.5px solid ${border};font-size:15px;font-weight:700;text-decoration:none;text-align:center;">${text}</a>`;
  const greet = invite.name ? `مرحبًا ${esc(invite.name)}،` : "مرحبًا،";
  return `<!DOCTYPE html>
<html lang="ar" dir="rtl"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="color-scheme" content="light"><meta name="supported-color-schemes" content="light">
<title>دعوة اجتماع</title>
<style>
  @media (max-width:600px){ .card{border-radius:0!important} .pad{padding:22px 18px!important} .btn{display:block!important;margin:8px 0!important} .title{font-size:21px!important} }
</style></head>
<body style="margin:0;padding:0;background:#EEF0F3;font-family:Tahoma,'Segoe UI',Arial,sans-serif;">
<div style="display:none;max-height:0;overflow:hidden;">دعوة لحضور اجتماع ${esc(m.title)} يوم ${esc(dayFmt.format(start))} الساعة ${esc(timeFmt.format(start))}</div>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#EEF0F3;"><tr><td align="center" style="padding:24px 10px;">
<table role="presentation" class="card" width="100%" cellpadding="0" cellspacing="0" style="max-width:580px;background:#ffffff;border-radius:20px;overflow:hidden;box-shadow:0 6px 24px rgba(20,24,33,.08);">
  <tr><td style="background:${NAVY};padding:26px 30px;" class="pad">
    <table role="presentation" width="100%" cellpadding="0" cellspacing="0"><tr>
      <td style="vertical-align:middle;"><img src="${LOGO}" alt="Zypro" height="34" style="display:block;height:34px;border:0;"></td>
      <td style="vertical-align:middle;text-align:left;"><span style="display:inline-block;padding:6px 14px;border-radius:999px;background:${GREEN};color:#0E1A16;font-size:13px;font-weight:700;">دعوة اجتماع</span></td>
    </tr></table>
  </td></tr>
  <tr><td style="height:5px;background:${GREEN};line-height:5px;font-size:0;">&nbsp;</td></tr>
  <tr><td class="pad" style="padding:30px 32px 8px;direction:rtl;text-align:right;">
    <p style="margin:0 0 6px;color:${MUTED};font-size:15px;">${greet}</p>
    <p style="margin:0 0 18px;color:${INK};font-size:15px;line-height:1.7;">يسعدنا دعوتكم لحضور اجتماع مع فريق Zypro:</p>
    <h1 class="title" style="margin:0 0 18px;color:${INK};font-size:24px;line-height:1.4;font-weight:800;">${esc(m.title)}</h1>
    <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="border-top:1px solid ${LINE};">
      ${row("التاريخ", esc(dayFmt.format(start)))}
      ${row("الوقت", `${esc(timeFmt.format(start))} – ${esc(timeFmt.format(end))}`, durationText(Math.round((end.getTime() - start.getTime()) / 60000)) ? `<span style="color:${MUTED};font-weight:400;font-size:13px;"> · ${durationText(Math.round((end.getTime() - start.getTime()) / 60000))}</span>` : "")}
      ${row(p.label, esc(p.value), p.link ? `<br><a href="${esc(p.link)}" style="color:#0E9C72;font-size:13px;font-weight:700;text-decoration:none;">${p.linkLabel} ←</a>` : "")}
      ${m.ref ? row("المرجع", `<span style="direction:ltr;unicode-bidi:embed;">${esc(m.ref)}</span>`) : ""}
    </table>
  </td></tr>
  <tr><td class="pad" style="padding:22px 32px 6px;text-align:center;direction:rtl;">
    <p style="margin:0 0 12px;color:${INK};font-size:15px;font-weight:700;">نرجو تأكيد حضوركم</p>
    ${btn(rsvp("accepted"), "تأكيد الحضور", GREEN, "#0E1A16", GREEN)}
    ${btn(rsvp("reschedule"), "طلب موعد آخر", "#ffffff", INK, "#C9CDD4")}
    ${btn(rsvp("declined"), "الاعتذار عن الحضور", "#ffffff", "#B42318", "#F1C6C2")}
  </td></tr>
  <tr><td class="pad" style="padding:14px 32px 26px;text-align:center;">
    <a href="${esc(googleCalendarLink(m, org))}" style="color:${MUTED};font-size:13px;text-decoration:underline;">إضافة إلى تقويم Google</a>
    <span style="color:#C9CDD4;"> · </span>
    <span style="color:${MUTED};font-size:13px;">أو افتح الملف المرفق لإضافته لأي تقويم</span>
  </td></tr>
  <tr><td style="background:#F7F8FA;border-top:1px solid ${LINE};padding:18px 30px;text-align:center;direction:rtl;" class="pad">
    <p style="margin:0 0 4px;color:${INK};font-size:13px;font-weight:700;">${esc(org)}</p>
    <p style="margin:0;color:${MUTED};font-size:12px;line-height:1.8;">
      ${cfg?.phone ? `هاتف <span style="direction:ltr;unicode-bidi:embed;">${esc(cfg.phone)}</span> · ` : ""}<a href="https://${esc(String(cfg?.website || "www.zypro.sa").replace(/^https?:\/\//, ""))}" style="color:${MUTED};text-decoration:none;">${esc(String(cfg?.website || "www.zypro.sa").replace(/^https?:\/\//, ""))}</a>
    </p>
  </td></tr>
</table>
<p style="margin:14px 0 0;color:#9AA0AA;font-size:11px;font-family:Tahoma,Arial,sans-serif;">وصلتكم هذه الدعوة لأنكم جهة الاتصال المسجلة لدى Zypro.</p>
</td></tr></table>
</body></html>`;
}

function inviteText(m: Meeting, invite: { token: string }): string {
  const s = new Date(m.start_at), p = placeOf(m);
  return [
    `دعوة لحضور اجتماع مع Zypro: ${m.title}`,
    `التاريخ: ${dayFmt.format(s)}`,
    `الوقت: ${timeFmt.format(s)}`,
    `${p.label}: ${p.value}${p.link ? ` (${p.link})` : ""}`,
    "",
    `تأكيد الحضور: ${APP}/rsvp.html?t=${invite.token}&a=accepted`,
    `طلب موعد آخر: ${APP}/rsvp.html?t=${invite.token}&a=reschedule`,
    `الاعتذار: ${APP}/rsvp.html?t=${invite.token}&a=declined`,
  ].join("\n");
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method" }, 405);
  const url = Deno.env.get("SUPABASE_URL")!;
  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false, autoRefreshToken: false } });

  // deno-lint-ignore no-explicit-any
  let body: any;
  try { body = await req.json(); } catch { return json({ error: "bad_json" }, 400); }
  const action = String(body?.action ?? "");
  const meetingCols = "id, ref, title, start_at, end_at, type, location, status, client_id, created_by, client:clients(name)";

  // ── صفحة الرد (عامة، برمز الدعوة فقط) ──
  if (action === "view" || action === "respond") {
    const token = String(body?.token ?? "");
    if (!UUID.test(token)) return json({ error: "invalid" }, 400);
    const { data: inv } = await admin.from("meeting_invites").select("id, meeting_id, name, response, note").eq("token", token).maybeSingle();
    if (!inv) return json({ error: "invalid" }, 404);
    const { data: m } = await admin.from("meetings").select(meetingCols).eq("id", inv.meeting_id).is("deleted_at", null).maybeSingle();
    if (!m) return json({ error: "gone" }, 404);
    const p = placeOf(m);
    const info = {
      title: m.title, ref: m.ref, status: m.status, name: inv.name,
      day: dayFmt.format(new Date(m.start_at)), time: timeFmt.format(new Date(m.start_at)),
      place: p.value, link: p.link ?? null, past: new Date(m.end_at).getTime() < Date.now(),
      response: inv.response, note: inv.note,
    };
    if (action === "view") return json({ ok: true, meeting: info });

    const answer = String(body?.answer ?? "");
    if (!["accepted", "reschedule", "declined"].includes(answer)) return json({ error: "bad_answer" }, 400);
    if (info.past || m.status !== "scheduled") return json({ error: "closed", meeting: info }, 409);
    const note = String(body?.note ?? "").trim().slice(0, 500) || null;
    await admin.from("meeting_invites").update({ response: answer, note, responded_at: new Date().toISOString() }).eq("id", inv.id);

    // إشعار منشئ الاجتماع والمشاركين من الفريق
    const { data: att } = await admin.from("meeting_attendees").select("user_id").eq("meeting_id", m.id).is("deleted_at", null);
    const users = [...new Set([m.created_by, ...(att ?? []).map((a) => a.user_id)].filter(Boolean))];
    const who = inv.name || "العميل";
    const title = answer === "accepted" ? `أكّد ${who} حضور الاجتماع` : answer === "reschedule" ? `طلب ${who} موعدًا آخر للاجتماع` : `اعتذر ${who} عن حضور الاجتماع`;
    const nbody = `${m.title} · ${info.day} ${info.time}${note ? `\n«${note}»` : ""}`;
    for (const u of users) {
      await admin.rpc("notify_user", { p_user: u, p_type: "meeting_rsvp", p_title: title, p_body: nbody, p_url: "/meetings", p_related_type: "meeting", p_related_id: m.id });
    }
    return json({ ok: true, meeting: { ...info, response: answer, note } });
  }

  if (action !== "send") return json({ error: "bad_action" }, 400);

  // ── إرسال الدعوة (مستخدم التطبيق) ──
  const authHeader = req.headers.get("Authorization") ?? "";
  const { data: auth, error: authErr } = await admin.auth.getUser(authHeader.replace(/^Bearer\s+/i, ""));
  if (authErr || !auth.user) return json({ error: "unauthorized" }, 401);
  const userDb = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: authHeader } },
  });
  const { data: seen } = await userDb.from("meetings").select("id").eq("id", String(body?.meeting_id ?? "")).maybeSingle();
  if (!seen) return json({ error: "meeting_not_found" }, 404);
  const { data: m } = await admin.from("meetings").select(meetingCols).eq("id", seen.id).single();
  const { data: cfg } = await admin.from("org_settings").select("email_invites, company_name_ar, phone, website").eq("id", 1).maybeSingle();
  if (cfg?.email_invites === false) return json({ ok: true, skipped: "disabled" });
  if (m.status !== "scheduled" || new Date(m.start_at).getTime() < Date.now()) return json({ ok: true, skipped: "not_upcoming" });

  const smtpUser = (Deno.env.get("SMTP_USER") ?? "").trim(), smtpPass = (Deno.env.get("SMTP_PASS") ?? "").replace(/\s+/g, "");
  if (!smtpUser || !smtpPass) return json({ error: "smtp_not_configured" }, 503);

  // المستلمون: جهة الاتصال الرئيسية للعميل (أو أول جهة لها بريد) + جهات العميل المدعوة للاجتماع
  if (!m.client_id) return json({ ok: true, skipped: "no_client" });
  const { data: contacts } = await admin.from("contacts").select("id, name, email, is_primary")
    .eq("client_id", m.client_id).is("deleted_at", null).not("email", "is", null);
  const { data: att } = await admin.from("meeting_attendees").select("contact_id").eq("meeting_id", m.id).is("deleted_at", null);
  const invited = new Set((att ?? []).map((a) => a.contact_id).filter(Boolean));
  const valid = (contacts ?? []).filter((c) => /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(String(c.email).trim()));
  const main = valid.find((c) => c.is_primary) ?? valid[0];
  const targets = valid.filter((c) => c === main || invited.has(c.id));
  if (!targets.length) return json({ ok: true, skipped: "no_email" });

  const port = Number(Deno.env.get("SMTP_PORT") ?? "465");
  const transport = nodemailer.createTransport({
    host: Deno.env.get("SMTP_HOST") ?? "smtp.gmail.com", port, secure: port === 465,
    auth: { user: smtpUser, pass: smtpPass }, connectionTimeout: 15000, greetingTimeout: 15000,
  });
  const org = cfg?.company_name_ar || "Zypro";
  const sent: string[] = [], failed: string[] = [];
  for (const c of targets) {
    const email = String(c.email).trim().toLowerCase();
    const { data: inv, error } = await admin.from("meeting_invites")
      .upsert({ meeting_id: m.id, contact_id: c.id, name: c.name, email, created_by: auth.user.id }, { onConflict: "meeting_id,email" })
      .select("id, token, name").single();
    if (error || !inv) { failed.push(email); continue; }
    try {
      await transport.sendMail({
        from: { name: Deno.env.get("MAIL_FROM_NAME") ?? "Zypro", address: smtpUser },
        replyTo: smtpUser,
        to: email,
        subject: `دعوة اجتماع: ${m.title} · ${dayFmt.format(new Date(m.start_at))}`,
        text: inviteText(m, inv),
        html: inviteHtml(m, inv, cfg),
        attachments: [{ filename: "meeting.ics", content: calendarFile(m, org), contentType: "text/calendar; charset=utf-8; method=PUBLISH" }],
      });
      await admin.from("meeting_invites").update({ sent_at: new Date().toISOString() }).eq("id", inv.id);
      sent.push(email);
    } catch (e) {
      console.error("smtp", String((e as Error)?.message ?? e).slice(0, 200));
      failed.push(email);
    }
  }
  return json({ ok: true, sent, failed });
});

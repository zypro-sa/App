// إرسال ملخص محضر الاجتماع للعميل بالإيميل — تُنشر باسم: send-minutes
// مع إيقاف «Verify JWT» (توكنات التطبيق ES256)؛ الدالة تتحقق من المستخدم بنفسها.
//
// الأسرار:
//   SMTP_USER  (مطلوب) حساب Google Workspace المرسِل، مثل meetings@zypro.sa
//   SMTP_PASS  (مطلوب) «كلمة مرور التطبيق» لذلك الحساب (16 حرفًا)
//   SMTP_HOST  (اختياري، الافتراضي smtp.gmail.com) · SMTP_PORT (اختياري، الافتراضي 465)
//   MAIL_FROM_NAME (اختياري، الافتراضي Zypro)
//   ANTHROPIC_API_KEY (مطلوب لصياغة الملخص) · MINUTES_MODEL (اختياري)
//
// ملاحظة: Supabase تمنع المنفذين 25 و587، لذلك نستخدم 465 (SSL).
//
// الطلبات (POST):
//   { action: "status" }                                  → { configured: bool, from }
//   { action: "draft", meeting_id, lang: "ar"|"en" }      → { subject, body }
//   { action: "send", meeting_id, lang, to: string[], cc?: string[], subject, body, copy_me?: bool }
//                                                          → { ok: true, sent_to }
//
// الاجتماع يُقرأ بصلاحيات المستخدم نفسه (RLS)، فلا يرسل أحد محضر اجتماع لا يراه.

import { createClient } from "jsr:@supabase/supabase-js@2";
import nodemailer from "npm:nodemailer@6.9.16";

const MODEL = Deno.env.get("MINUTES_MODEL") ?? Deno.env.get("TRANSLATE_MODEL") ?? Deno.env.get("MARKETING_MODEL") ?? "claude-sonnet-5-5";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (b: unknown, s = 200) =>
  new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });

const EMAIL_RE = /^[^\s@<>(),;:"]+@[^\s@<>(),;:"]+\.[^\s@<>(),;:"]{2,}$/;
const cleanEmails = (v: unknown): string[] =>
  [...new Set((Array.isArray(v) ? v : []).map((e) => String(e ?? "").trim().toLowerCase()).filter((e) => EMAIL_RE.test(e)))];

const esc = (s: string) =>
  s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

function fmtDate(iso: string, lang: string): string {
  const d = new Date(iso);
  try {
    return new Intl.DateTimeFormat(lang === "en" ? "en-GB" : "ar-SA-u-ca-gregory-nu-latn", {
      weekday: "long", day: "numeric", month: "long", year: "numeric", timeZone: "Asia/Riyadh",
    }).format(d);
  } catch {
    return d.toISOString().slice(0, 10);
  }
}

// deno-lint-ignore no-explicit-any
async function draft(key: string, m: any, lang: string): Promise<{ subject: string; body: string }> {
  const en = lang === "en";
  const agenda = ((m.agenda_items ?? []) as { order: number; title: string }[])
    .sort((a, b) => (a.order ?? 0) - (b.order ?? 0)).map((a) => `- ${a.title}`).join("\n");
  const system = `You write the follow-up email that Zypro (a Saudi business-services company: government transactions, licenses, HR and compliance) sends to a client after a meeting, summarising the meeting minutes.
Write the email in ${en ? "professional English" : "clear, formal Modern Standard Arabic as used in Saudi business correspondence"}, whatever language the minutes are written in.
Rules:
- Use only facts found in the minutes, agenda and meeting details. Never invent decisions, dates, amounts, names or commitments.
- Leave out anything clearly internal to Zypro that a client should not read (internal pricing or margins, opinions about the client, staff remarks, internal reminders).
- Structure: a short greeting${m.client_name ? ` to ${m.client_name}` : ""} and thanks for the meeting; one line naming the meeting and its date; then short sections with headings (${en ? '"Summary of discussion", "Decisions", "Next steps"' : "«ملخص ما تمت مناقشته»، «القرارات»، «الخطوات القادمة»"}) using "- " bullets, skipping any section that has no content; for next steps say who does what and by when when the minutes say so; then one closing line inviting them to reply with any additions or corrections.
- Do not write a signature or sign-off name; it is added automatically.
- Plain text only: no markdown symbols other than "- " bullets, no ** or #.
- Keep it concise: usually under 200 words.
- Transliterate Arabic personal and place names when writing English. "Zypro" always stays "Zypro".
Reply with JSON only: {"subject": "...", "body": "..."}. The subject is short and starts with the meeting reference when there is one, e.g. ${en ? '"Meeting summary MTG-26-12-04 – <topic>"' : '"ملخص اجتماع MTG-26-12-04 – <الموضوع>"'}. Mention the reference once in the body too, next to the meeting name and date.`;
  const user = `Meeting reference: ${m.ref ?? "-"}
Meeting title: ${m.title}
Client: ${m.client_name ?? "-"}
Date: ${fmtDate(m.start_at, lang)}
Location / type: ${m.location ?? "-"} / ${m.type ?? "-"}
Agenda:
${agenda || "-"}

Minutes:
${String(m.minutes ?? "").slice(0, 12000)}`;
  const r = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: { "content-type": "application/json", "x-api-key": key, "anthropic-version": "2023-06-01" },
    body: JSON.stringify({ model: MODEL, max_tokens: 2000, system, messages: [{ role: "user", content: user }] }),
  });
  if (!r.ok) throw new Error(`ai ${r.status}: ${(await r.text()).slice(0, 200)}`);
  const data = await r.json();
  const text = (data.content ?? []).map((c: { text?: string }) => c.text ?? "").join("");
  const mt = text.match(/\{[\s\S]*\}/);
  const out = mt ? JSON.parse(mt[0]) : null;
  if (!out?.subject || !out?.body) throw new Error("ai_bad_output");
  return { subject: String(out.subject).trim(), body: String(out.body).trim() };
}

function html(body: string, lang: string, sender: { name: string; title?: string | null }, fromAddr: string): string {
  const en = lang === "en";
  const dir = en ? "ltr" : "rtl";
  const align = en ? "left" : "right";
  const lines = body.split(/\r?\n/);
  let out = "";
  let list = false;
  for (const raw of lines) {
    const l = raw.trim();
    const bullet = /^[-•*]\s+/.test(l);
    if (bullet && !list) { out += `<ul style="margin:4px 0 12px;padding-${en ? "left" : "right"}:20px">`; list = true; }
    if (!bullet && list) { out += "</ul>"; list = false; }
    if (!l) continue;
    if (bullet) out += `<li style="margin:3px 0">${esc(l.replace(/^[-•*]\s+/, ""))}</li>`;
    else if ((l.length < 60 && /[:：]$/.test(l)) || /^(ملخص ما تمت مناقشته|القرارات|الخطوات القادمة|Summary of discussion|Decisions|Next steps)\s*:?$/i.test(l)) {
      out += `<p style="margin:14px 0 4px;font-weight:700;color:#0E8F68">${esc(l.replace(/[:：]$/, ""))}</p>`;
    } else out += `<p style="margin:0 0 10px">${esc(l)}</p>`;
  }
  if (list) out += "</ul>";
  const sig = `${esc(sender.name)}${sender.title ? `<br><span style="color:#667">${esc(sender.title)}</span>` : ""}<br><b style="color:#0E8F68">Zypro</b> · <a href="mailto:${esc(fromAddr)}" style="color:#0E8F68">${esc(fromAddr)}</a> · <a href="https://zypro.sa" style="color:#0E8F68">zypro.sa</a>`;
  return `<!DOCTYPE html><html lang="${en ? "en" : "ar"}" dir="${dir}"><body style="margin:0;background:#f4f6f5">
<div style="max-width:640px;margin:0 auto;padding:24px 16px">
<div style="background:#fff;border-radius:12px;padding:24px;direction:${dir};text-align:${align};font-family:Tahoma,Arial,sans-serif;font-size:15px;line-height:1.7;color:#1d2522;border-top:4px solid #18C894">
${out}
<div style="margin-top:22px;padding-top:14px;border-top:1px solid #e3e8e6;font-size:13px;line-height:1.6">${sig}</div>
</div></div></body></html>`;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method" }, 405);

  const url = Deno.env.get("SUPABASE_URL")!;
  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const authHeader = req.headers.get("Authorization") ?? "";
  const token = authHeader.replace(/^Bearer\s+/i, "");
  const { data: auth, error: authErr } = await admin.auth.getUser(token);
  if (authErr || !auth.user) return json({ error: "unauthorized" }, 401);
  const { data: me } = await admin.from("profiles").select("is_active, name, job_title, email").eq("id", auth.user.id).single();
  if (!me?.is_active) return json({ error: "forbidden" }, 403);

  // deno-lint-ignore no-explicit-any
  let body: any;
  try { body = await req.json(); } catch { return json({ error: "bad_json" }, 400); }
  const action = String(body?.action ?? "");
  const lang = body?.lang === "en" ? "en" : "ar";

  const smtpUser = Deno.env.get("SMTP_USER") ?? "";
  const smtpPass = (Deno.env.get("SMTP_PASS") ?? "").replace(/\s+/g, "");
  const configured = !!smtpUser && !!smtpPass;
  if (action === "status") return json({ configured, from: smtpUser || null });

  // قراءة الاجتماع بصلاحيات المستخدم
  const userDb = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: authHeader } },
  });
  const meetingId = String(body?.meeting_id ?? "");
  const { data: m, error: mErr } = await userDb.from("meetings")
    .select("id, ref, title, start_at, type, location, minutes, client:clients(name), agenda_items(order, title)")
    .eq("id", meetingId).maybeSingle();
  if (mErr || !m) return json({ error: "meeting_not_found" }, 404);
  // deno-lint-ignore no-explicit-any
  const meeting: any = { ...m, client_name: (m as any).client?.name ?? null };
  if (!String(meeting.minutes ?? "").trim()) return json({ error: "empty_minutes" }, 400);

  if (action === "draft") {
    const key = Deno.env.get("ANTHROPIC_API_KEY");
    if (!key) return json({ error: "ai_not_configured" }, 503);
    try {
      return json(await draft(key, meeting, lang));
    } catch (e) {
      console.error("draft", String(e));
      return json({ error: "draft_failed" }, 502);
    }
  }

  if (action === "send") {
    if (!configured) return json({ error: "smtp_not_configured" }, 503);
    const to = cleanEmails(body?.to).slice(0, 10);
    const cc = cleanEmails(body?.cc).filter((e) => !to.includes(e)).slice(0, 10);
    if (body?.copy_me && me.email && !to.includes(me.email) && !cc.includes(me.email)) cc.push(String(me.email).toLowerCase());
    const subject = String(body?.subject ?? "").trim().slice(0, 200);
    const text = String(body?.body ?? "").trim().slice(0, 20000);
    if (!to.length) return json({ error: "no_recipients" }, 400);
    if (!subject || !text) return json({ error: "empty_message" }, 400);

    const fromName = Deno.env.get("MAIL_FROM_NAME") ?? "Zypro";
    const port = Number(Deno.env.get("SMTP_PORT") ?? "465");
    const transport = nodemailer.createTransport({
      host: Deno.env.get("SMTP_HOST") ?? "smtp.gmail.com",
      port,
      secure: port === 465,
      auth: { user: smtpUser, pass: smtpPass },
      connectionTimeout: 15000,
      greetingTimeout: 15000,
    });
    const signature = `\n\n--\n${me.name ?? ""}${me.job_title ? `\n${me.job_title}` : ""}\nZypro · ${smtpUser} · zypro.sa`;
    try {
      await transport.sendMail({
        from: { name: fromName, address: smtpUser },
        replyTo: smtpUser,
        to, cc: cc.length ? cc : undefined,
        subject,
        text: text + signature,
        html: html(text, lang, { name: String(me.name ?? ""), title: me.job_title }, smtpUser),
      });
    } catch (e) {
      const msg = String((e as Error)?.message ?? e);
      console.error("smtp", msg);
      const code = /Invalid login|Username and Password not accepted|535/i.test(msg) ? "smtp_auth" : "smtp_failed";
      return json({ error: code, detail: msg.slice(0, 200) }, 502);
    }

    await admin.from("meetings").update({
      minutes_sent_at: new Date().toISOString(),
      minutes_sent_to: [...to, ...cc],
      minutes_sent_by: auth.user.id,
    }).eq("id", meeting.id);
    return json({ ok: true, sent_to: [...to, ...cc] });
  }

  return json({ error: "bad_action" }, 400);
});

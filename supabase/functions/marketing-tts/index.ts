// التعليق الصوتي لفيديو التسويق (Microsoft Azure Speech).
// يُنشر على Supabase باسم: marketing-tts — مع تفعيل «Verify JWT» (للمالك فقط من داخل التطبيق).
//
// الأسرار: AZURE_SPEECH_KEY · AZURE_SPEECH_REGION (مثل uaenorth)
// الطلب: { lang: ar|en, voice: male|female, texts: string[] }   (جملة لكل مشهد، حتى ٨)
// الرد:  { audio: string[] }  — mp3 بترميز base64 لكل جملة (أو "" إن تعذّرت جملة)

import { createClient } from "jsr:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const VOICES: Record<string, Record<string, string>> = {
  ar: { male: "ar-SA-HamedNeural", female: "ar-SA-ZariyahNeural" },
  en: { male: "en-US-AndrewNeural", female: "en-US-AvaNeural" },
};
const xml = (s: string) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;").replace(/'/g, "&apos;");

function b64(buf: ArrayBuffer): string {
  const bytes = new Uint8Array(buf);
  let bin = "";
  for (let i = 0; i < bytes.length; i += 0x8000) bin += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(bin);
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });
  const key = Deno.env.get("AZURE_SPEECH_KEY"), region = (Deno.env.get("AZURE_SPEECH_REGION") ?? "").trim();
  if (!key || !region) return json({ error: "not_configured" }, 503);

  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } },
    auth: { persistSession: false },
  });
  const { data: owner, error: oerr } = await db.rpc("is_owner");
  if (oerr || owner !== true) return json({ error: "forbidden" }, 403);

  // deno-lint-ignore no-explicit-any
  let body: any;
  try { body = await req.json(); } catch { return json({ error: "bad_json" }, 400); }
  const lang = body.lang === "en" ? "en" : "ar";
  const voice = VOICES[lang][body.voice === "female" ? "female" : "male"];
  const locale = lang === "en" ? "en-US" : "ar-SA";
  const texts: string[] = (Array.isArray(body.texts) ? body.texts : []).slice(0, 8).map((t: unknown) => String(t ?? "").trim().slice(0, 600));
  if (!texts.some(Boolean)) return json({ error: "no_text" }, 400);

  const one = async (t: string): Promise<string> => {
    if (!t) return "";
    const ssml = `<speak version="1.0" xmlns="http://www.w3.org/2001/10/synthesis" xml:lang="${locale}"><voice name="${voice}"><prosody rate="${lang === "en" ? "0%" : "-4%"}">${xml(t)}</prosody></voice></speak>`;
    const r = await fetch(`https://${region}.tts.speech.microsoft.com/cognitiveservices/v1`, {
      method: "POST",
      headers: {
        "Ocp-Apim-Subscription-Key": key,
        "Content-Type": "application/ssml+xml",
        "X-Microsoft-OutputFormat": "audio-24khz-96kbitrate-mono-mp3",
        "User-Agent": "zypro-marketing",
      },
      body: ssml,
    });
    if (!r.ok) {
      console.error("azure tts", r.status, (await r.text()).slice(0, 300));
      if (r.status === 401 || r.status === 403) throw new Error("bad_key");
      return "";
    }
    return b64(await r.arrayBuffer());
  };
  try {
    const audio = await Promise.all(texts.map(one));
    return json({ audio, voice });
  } catch (e) {
    return json({ error: (e as Error).message === "bad_key" ? "bad_key" : "tts" }, 502);
  }
});

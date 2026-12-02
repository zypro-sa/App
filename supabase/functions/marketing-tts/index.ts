// التعليق الصوتي لفيديو التسويق.
// يُنشر على Supabase باسم: marketing-tts — مع إيقاف «Verify JWT» في البوابة (التحقق من صلاحية التسويق داخل الدالة).
//
// المزوّد (أيّهما أُضيفت مفاتيحه أولًا، والأولوية لـ Azure):
//   Microsoft Azure Speech: AZURE_SPEECH_KEY · AZURE_SPEECH_REGION (مثل uaenorth)
//   ElevenLabs:             ELEVENLABS_API_KEY · (اختياري) ELEVENLABS_VOICE_MALE · ELEVENLABS_VOICE_FEMALE
// الطلب: { lang: ar|en, voice: male|female, texts: string[] }   (جملة لكل مشهد، حتى ٨)
// الرد:  { audio: string[], voice, provider }  — mp3 بترميز base64 لكل جملة (أو "" إن تعذّرت جملة)

import { createClient } from "jsr:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const AZURE_VOICES: Record<string, Record<string, string>> = {
  ar: { male: "ar-SA-HamedNeural", female: "ar-SA-ZariyahNeural" },
  en: { male: "en-US-AndrewNeural", female: "en-US-AvaNeural" },
};
// أصوات ElevenLabs الجاهزة (تتحدث العربية والإنجليزية عبر النموذج متعدد اللغات)
const ELEVEN_VOICES: Record<string, string> = {
  male: Deno.env.get("ELEVENLABS_VOICE_MALE") ?? "nPczCjzI2devNBz1zQrb",
  female: Deno.env.get("ELEVENLABS_VOICE_FEMALE") ?? "EXAVITQu4vr4xnSDxMaL",
};
const xml = (s: string) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;").replace(/'/g, "&apos;");

function b64(buf: ArrayBuffer): string {
  const bytes = new Uint8Array(buf);
  let bin = "";
  for (let i = 0; i < bytes.length; i += 0x8000) bin += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(bin);
}
class BadKey extends Error {}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });

  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } },
    auth: { persistSession: false },
  });
  const { data: owner, error: oerr } = await db.rpc("has_perm", { p: "marketing.add" });
  if (oerr || owner !== true) return json({ error: "forbidden" }, 403);

  const azKey = Deno.env.get("AZURE_SPEECH_KEY"), region = (Deno.env.get("AZURE_SPEECH_REGION") ?? "").trim();
  const elKey = Deno.env.get("ELEVENLABS_API_KEY");
  const provider = azKey && region ? "azure" : elKey ? "elevenlabs" : "";
  if (!provider) return json({ error: "not_configured" }, 503);

  // deno-lint-ignore no-explicit-any
  let body: any;
  try { body = await req.json(); } catch { return json({ error: "bad_json" }, 400); }
  const lang = body.lang === "en" ? "en" : "ar";
  const gender = body.voice === "female" ? "female" : "male";
  const texts: string[] = (Array.isArray(body.texts) ? body.texts : []).slice(0, 8).map((t: unknown) => String(t ?? "").trim().slice(0, 600));
  if (!texts.some(Boolean)) return json({ error: "no_text" }, 400);

  const fail = async (r: Response, who: string) => {
    console.error(who, r.status, (await r.text()).slice(0, 300));
    if (r.status === 401 || r.status === 403) throw new BadKey();
    return "";
  };

  const azure = async (t: string): Promise<string> => {
    const locale = lang === "en" ? "en-US" : "ar-SA";
    const ssml = `<speak version="1.0" xmlns="http://www.w3.org/2001/10/synthesis" xml:lang="${locale}"><voice name="${AZURE_VOICES[lang][gender]}"><prosody rate="${lang === "en" ? "0%" : "-2%"}">${xml(t)}</prosody></voice></speak>`;
    const r = await fetch(`https://${region}.tts.speech.microsoft.com/cognitiveservices/v1`, {
      method: "POST",
      headers: {
        "Ocp-Apim-Subscription-Key": azKey!,
        "Content-Type": "application/ssml+xml",
        "X-Microsoft-OutputFormat": "audio-24khz-96kbitrate-mono-mp3",
        "User-Agent": "zypro-marketing",
      },
      body: ssml,
    });
    return r.ok ? b64(await r.arrayBuffer()) : await fail(r, "azure tts");
  };

  const eleven = async (t: string): Promise<string> => {
    const r = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${ELEVEN_VOICES[gender]}?output_format=mp3_44100_128`, {
      method: "POST",
      headers: { "xi-api-key": elKey!, "Content-Type": "application/json", Accept: "audio/mpeg" },
      body: JSON.stringify({
        text: t,
        model_id: "eleven_multilingual_v2",
        voice_settings: { stability: 0.5, similarity_boost: 0.75, style: 0.2, use_speaker_boost: true },
      }),
    });
    return r.ok ? b64(await r.arrayBuffer()) : await fail(r, "elevenlabs tts");
  };

  const one = (t: string) => !t ? Promise.resolve("") : provider === "azure" ? azure(t) : eleven(t);
  try {
    const audio = await Promise.all(texts.map(one));
    return json({ audio, provider, voice: provider === "azure" ? AZURE_VOICES[lang][gender] : ELEVEN_VOICES[gender] });
  } catch (e) {
    return json({ error: e instanceof BadKey ? "bad_key" : "tts" }, 502);
  }
});

// التعليق الصوتي لفيديو التسويق.
// يُنشر على Supabase باسم: marketing-tts — مع إيقاف «Verify JWT» في البوابة (التحقق من صلاحية التسويق داخل الدالة).
//
// المزوّد (أيّهما أُضيفت مفاتيحه أولًا، والأولوية لـ Azure):
//   Microsoft Azure Speech: AZURE_SPEECH_KEY · AZURE_SPEECH_REGION (مثل uaenorth)
//   ElevenLabs:             ELEVENLABS_API_KEY · (اختياري) ELEVENLABS_VOICE_MALE · ELEVENLABS_VOICE_FEMALE
//   اللهجة السعودية: عبر ElevenLabs دائمًا بصوت «فهد» (اللهجة السعودية البيضاء) أو ELEVENLABS_VOICE_SAUDI
// الطلب: { lang: ar|en, voice: male|female, dialect?: msa|saudi, voice_id?: string, texts: string[] }
//   voice_id: صوت محدد من حساب ElevenLabs (يُختار في التطبيق) · { action: "list_voices" } يعيد أصوات الحساب   (جملة لكل مشهد، حتى ٨)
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
// صوت سعودي من مكتبة ElevenLabs (يحتاج اشتراكًا مدفوعًا): Fahad · Saudi Professional & Warm
const ELEVEN_SAUDI = Deno.env.get("ELEVENLABS_VOICE_SAUDI") ?? "YCN2uLvOoKxKJtRmeub3";
const ELEVEN_MODEL = Deno.env.get("ELEVENLABS_MODEL") ?? "eleven_multilingual_v2";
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

  // deno-lint-ignore no-explicit-any
  let body: any;
  try { body = await req.json(); } catch { return json({ error: "bad_json" }, 400); }

  // أصوات حساب ElevenLabs (ما أضفته في My Voices أولًا) ليختار منها التطبيق
  if (body.action === "list_voices") {
    if (!elKey) return json({ error: "saudi_not_configured" }, 503);
    const r = await fetch("https://api.elevenlabs.io/v2/voices?page_size=100&include_total_count=false", { headers: { "xi-api-key": elKey } });
    if (!r.ok) { console.error("elevenlabs voices", r.status, (await r.text()).slice(0, 200)); return json({ error: r.status === 401 ? "bad_key" : "voices" }, 502); }
    const d = await r.json();
    // deno-lint-ignore no-explicit-any
    const voices = (d.voices ?? []).map((v: any) => ({
      id: String(v.voice_id ?? ""),
      name: String(v.name ?? "").slice(0, 80),
      category: String(v.category ?? ""),
      accent: String(v.labels?.accent ?? v.labels?.language ?? ""),
      gender: String(v.labels?.gender ?? ""),
    })).filter((v: { id: string }) => /^[A-Za-z0-9]{10,40}$/.test(v.id))
      // أصواتك المضافة قبل الأصوات الجاهزة
      .sort((a: { category: string }, b: { category: string }) => (a.category === "premade" ? 1 : 0) - (b.category === "premade" ? 1 : 0));
    return json({ voices, default_saudi: ELEVEN_SAUDI });
  }

  const lang = body.lang === "en" ? "en" : "ar";
  const saudi = lang === "ar" && body.dialect === "saudi";
  // اللهجة السعودية لا يقرؤها صوت Azure بشكل طبيعي، فتمر دائمًا عبر ElevenLabs
  if (saudi && !elKey) return json({ error: "saudi_not_configured" }, 503);
  const provider = saudi ? "elevenlabs" : azKey && region ? "azure" : elKey ? "elevenlabs" : "";
  if (!provider) return json({ error: "not_configured" }, 503);
  const gender = body.voice === "female" ? "female" : "male";
  const pickedVoice = /^[A-Za-z0-9]{10,40}$/.test(String(body.voice_id ?? "")) ? String(body.voice_id) : "";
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

  const sleep = (ms: number) => new Promise((res) => setTimeout(res, ms));
  // سرعة الصوت السعودي اختيارية (0.9–1.2) عبر ELEVENLABS_SAUDI_SPEED؛ بدونها سرعة الصوت الأصلية
  const rawSpeed = parseFloat(Deno.env.get("ELEVENLABS_SAUDI_SPEED") ?? "");
  const saudiSpeed = Number.isFinite(rawSpeed) ? Math.min(1.2, Math.max(0.9, rawSpeed)) : 0;
  const eleven = async (t: string, attempt = 0, i = 0): Promise<string> => {
    const voiceId = pickedVoice || (saudi ? ELEVEN_SAUDI : ELEVEN_VOICES[gender]);
    const r = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${voiceId}?output_format=mp3_44100_128`, {
      method: "POST",
      headers: { "xi-api-key": elKey!, "Content-Type": "application/json", Accept: "audio/mpeg" },
      body: JSON.stringify({
        text: t,
        model_id: ELEVEN_MODEL,
        // كل مشهد يُولَّد منفصلًا: نمرّر ما قبله وما بعده ليحافظ على نفس النبرة والإيقاع، وبذرة ثابتة
        previous_text: texts.slice(0, i).filter(Boolean).join(" ").slice(-400) || undefined,
        next_text: texts.slice(i + 1).filter(Boolean).join(" ").slice(0, 400) || undefined,
        seed: 1234,
        // صوت سعودي أو صوت من حسابك: نستخدم إعداداته الأصلية كما في ElevenLabs حتى تبقى خامته مطابقة للعينة؛
        // ونغيّر السرعة فقط إن ضُبطت ELEVENLABS_SAUDI_SPEED
        ...(saudi || pickedVoice
          ? (saudiSpeed ? { voice_settings: { speed: saudiSpeed } } : {})
          : { voice_settings: { stability: 0.6, similarity_boost: 0.75, style: 0.1, use_speaker_boost: true } }),
      }),
    });
    // 409: صوت المكتبة يُضاف للحساب أول مرة · 429: طلبات كثيرة معًا → ننتظر ونعيد
    if ((r.status === 409 || r.status === 429) && attempt < 4) {
      await r.body?.cancel();
      await sleep([700, 1500, 3000, 5000][attempt]);
      return eleven(t, attempt + 1, i);
    }
    return r.ok ? b64(await r.arrayBuffer()) : await fail(r, "elevenlabs tts");
  };

  const one = (t: string, i = 0) => !t ? Promise.resolve("") : provider === "azure" ? azure(t) : eleven(t, 0, i);
  try {
    let audio: string[];
    if (provider === "elevenlabs") {
      // بالتتابع: الطلب الأول يضيف الصوت للحساب، والطلبات المتزامنة ترفضها ElevenLabs (409/429)
      audio = [];
      for (let i = 0; i < texts.length; i++) audio.push(await one(texts[i], i));
    } else {
      audio = await Promise.all(texts.map((t) => one(t)));
    }
    return json({ audio, provider, voice: provider === "azure" ? AZURE_VOICES[lang][gender] : pickedVoice || (saudi ? ELEVEN_SAUDI : ELEVEN_VOICES[gender]) });
  } catch (e) {
    return json({ error: e instanceof BadKey ? "bad_key" : "tts" }, 502);
  }
});

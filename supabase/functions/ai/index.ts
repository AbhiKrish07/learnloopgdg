// AI proxy: keeps the Gemini key on the server, requires a signed-in user, limits requests per user per day,
// and only forwards the fields we expect. The client never chooses the model.
import { createClient } from "jsr:@supabase/supabase-js@2";

const CAP = Number(Deno.env.get("DAILY_CAP") ?? "300");
const MODELS: Record<string, string> = {
  main: Deno.env.get("GEMINI_MODEL") ?? "gemini-2.5-flash",
  light: Deno.env.get("GEMINI_LIGHT_MODEL") ?? "gemini-flash-lite-latest",
};
const MAX_BODY = 1_500_000; // characters, enough for a page image and a dozen passages
const MAX_PDF_BODY = 20_000_000; // base64 characters, about 14 MB of PDF
const EMBED_MODEL = Deno.env.get("GEMINI_EMBED_MODEL") ?? "gemini-embedding-001";
const TTS_MODEL = Deno.env.get("GEMINI_TTS_MODEL") ?? "gemini-2.5-flash-preview-tts";
const VOICES = ["Kore", "Puck"]; // fixed on the server: the client only names the two hosts
const GEMINI = "https://generativelanguage.googleapis.com/v1beta";
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const reply = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply(405, { error: "POST only" });

  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data: { user } } = await admin.auth.getUser(token);
  if (!user) return reply(401, { error: "Sign in to use AI features." });

  const key = Deno.env.get("GEMINI_API_KEY");
  if (!key) return reply(500, { error: "The server has no Gemini key yet." });

  const raw = await req.text();
  if (raw.length > MAX_PDF_BODY) return reply(413, { error: "That request is too large." });
  let b: any;
  try { b = JSON.parse(raw); } catch { return reply(400, { error: "Invalid request." }); }
  const spend = async () => {
    const { data: n, error } = await admin.rpc("take_ai_call", { p_user: user.id, p_cap: CAP });
    if (error) return reply(500, { error: "Usage check failed." });
    if (n === -1) return reply(429, { error: `Daily AI limit of ${CAP} requests reached. It resets tomorrow.` });
    return null;
  };
  const pass = async (r: Response) => new Response(await r.text(), { status: r.status, headers: { ...cors, "Content-Type": "application/json" } });

  if (b.action === "embed") {
    const input = Array.isArray(b.input) ? b.input.slice(0, 100).map((t: unknown) => String(t).slice(0, 4000)) : [];
    if (!input.length) return reply(400, { error: "Nothing to embed." });
    const blocked = await spend();
    if (blocked) return blocked;
    return pass(await fetch(`${GEMINI}/openai/embeddings`, {
      method: "POST",
      headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
      body: JSON.stringify({ model: EMBED_MODEL, input }),
    }));
  }

  if (b.action === "ocr") {
    if (typeof b.pdf !== "string" || b.pdf.length < 100) return reply(400, { error: "No PDF." });
    const blocked = await spend();
    if (blocked) return blocked;
    return pass(await fetch(`${GEMINI}/models/${MODELS.main}:generateContent`, {
      method: "POST",
      headers: { "x-goog-api-key": key, "Content-Type": "application/json" },
      body: JSON.stringify({
        contents: [{ parts: [
          { inline_data: { mime_type: "application/pdf", data: b.pdf } },
          { text: String(b.prompt ?? "").slice(0, 2000) },
        ] }],
        generationConfig: { responseMimeType: "application/json", temperature: 0 },
      }),
    }));
  }

  if (b.action === "tts") {
    const hosts = Array.isArray(b.hosts) ? b.hosts.slice(0, 2).map(String) : [];
    if (hosts.length !== 2 || !hosts.every((h) => /^[A-Za-z]{1,12}$/.test(h))) return reply(400, { error: "Invalid hosts." });
    const text = String(b.text ?? "").slice(0, 6000);
    if (text.length < 5) return reply(400, { error: "Nothing to read." });
    const blocked = await spend();
    if (blocked) return blocked;
    return pass(await fetch(`${GEMINI}/models/${TTS_MODEL}:generateContent`, {
      method: "POST",
      headers: { "x-goog-api-key": key, "Content-Type": "application/json" },
      body: JSON.stringify({
        contents: [{ parts: [{ text }] }],
        generationConfig: {
          responseModalities: ["AUDIO"],
          speechConfig: { multiSpeakerVoiceConfig: { speakerVoiceConfigs: hosts.map((h, i) => ({ speaker: h, voiceConfig: { prebuiltVoiceConfig: { voiceName: VOICES[i] } } })) } },
        },
      }),
    }));
  }

  if (raw.length > MAX_BODY) return reply(413, { error: "That request is too large." });
  if (!Array.isArray(b.messages) || b.messages.length < 1 || b.messages.length > 8) return reply(400, { error: "Invalid messages." });

  const blocked = await spend();
  if (blocked) return blocked;

  const payload: Record<string, unknown> = {
    model: MODELS[b.tier === "light" ? "light" : "main"],
    temperature: typeof b.temperature === "number" ? Math.min(Math.max(b.temperature, 0), 1) : 0.2,
    messages: b.messages,
  };
  if (b.response_format?.type === "json_object") payload.response_format = { type: "json_object" };

  const r = await fetch(`${GEMINI}/openai/chat/completions`, {
    method: "POST",
    headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
    body: JSON.stringify(payload),
  });
  return new Response(await r.text(), { status: r.status, headers: { ...cors, "Content-Type": "application/json" } });
});

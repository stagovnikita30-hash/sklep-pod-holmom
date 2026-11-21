// Словоплёт — посредник ИИ для сборки джема (Cloudflare Worker, бесплатный план).
// Ключи лежат ТОЛЬКО в секретах Worker'а (Settings → Variables and Secrets), в коде и в игре их нет.
// Игра знает только адрес Worker'а и обращается к «зеркальным» путям:
//   POST /gemini/v1beta/models/<модель>:generateContent            → Google Gemini (только модели *flash-lite*)
//   POST /groq/openai/v1/chat/completions                           → Groq (разбор заклинаний)
//   POST /groq/openai/v1/audio/transcriptions                       → Groq Whisper (голосовой ввод)
//   POST /cf/client/v4/accounts/<любое>/ai/v1/chat/completions      → Cloudflare Workers AI (Llama)
//   POST /cf/client/v4/accounts/<любое>/ai/run/@cf/openai/whisper-large-v3-turbo → Cloudflare Whisper
//   GET  /health                                                    → {"ok": true, "enabled": ...}
// Переменные (Settings → Variables and Secrets):
//   ENABLED      = on            (выключатель: любое другое значение — всем 503, игра молча уходит в офлайн)
//   PER_MINUTE   = 20            (запросов в минуту на одного игрока)
//   GEMINI_KEY   — секрет: ключ Gemini проекта «только для джема», без биллинга
//   GROQ_KEYS    — секрет: один или несколько ключей Groq через запятую
//   CF_ACCOUNT_ID, CF_TOKEN — только если нет привязки Workers AI (binding «AI»); с привязкой токен не нужен
// Необязательно: привязка Rate limiting с именем LIMITER (общий лимит на все копии Worker'а).

const MAX_BODY = 3 * 1024 * 1024;
const GROQ_MODELS = ["openai/gpt-oss-120b", "whisper-large-v3-turbo"];
const CF_MODELS = ["@cf/meta/llama-3.3-70b-instruct-fp8-fast", "@cf/openai/whisper-large-v3-turbo"];
const GEMINI_MODEL = /^gemini-[a-z0-9.\-]*flash-lite[a-z0-9.\-]*$/;

// запасной лимит в памяти (если нет привязки LIMITER): своя копия на каждый узел Cloudflare
const hits = new Map();

function json(status, obj) {
  return new Response(JSON.stringify(obj), { status, headers: { "content-type": "application/json" } });
}

async function allowed(env, key) {
  const limit = parseInt(env.PER_MINUTE || "20", 10);
  if (env.LIMITER && typeof env.LIMITER.limit === "function") {
    const { success } = await env.LIMITER.limit({ key });
    return success;
  }
  const now = Date.now();
  const arr = (hits.get(key) || []).filter((t) => now - t < 60000);
  if (arr.length >= limit) {
    hits.set(key, arr);
    return false;
  }
  arr.push(now);
  hits.set(key, arr);
  if (hits.size > 5000) hits.clear();
  return true;
}

function pickKey(list) {
  const keys = String(list || "").split(",").map((k) => k.trim()).filter(Boolean);
  return keys.length ? keys[Math.floor(Math.random() * keys.length)] : "";
}

async function forward(url, request, body, authHeaders) {
  const headers = new Headers();
  const ct = request.headers.get("content-type");
  if (ct) headers.set("content-type", ct);
  for (const [k, v] of Object.entries(authHeaders)) headers.set(k, v);
  const r = await fetch(url, { method: "POST", headers, body });
  return new Response(r.body, { status: r.status, headers: { "content-type": r.headers.get("content-type") || "application/json" } });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method === "GET" && url.pathname === "/health") {
      return json(200, { ok: true, enabled: env.ENABLED === "on" });
    }
    if (env.ENABLED !== "on") return json(503, { error: { message: "proxy_off: выключено" } });
    if (request.method !== "POST") return json(405, { error: "только POST" });
    if (request.headers.get("x-slovoplet-app") !== "1") return json(403, { error: "не игра" });

    const player = (request.headers.get("x-slovoplet-player") || "").slice(0, 64);
    const ip = request.headers.get("cf-connecting-ip") || "?";
    if (!(await allowed(env, player ? "p:" + player : "ip:" + ip))) {
      return json(429, { error: { message: "player_limit: слишком часто, подожди минуту" } });
    }
    const len = parseInt(request.headers.get("content-length") || "0", 10);
    if (len > MAX_BODY) return json(413, { error: "слишком большой запрос" });
    const body = await request.arrayBuffer();
    if (body.byteLength > MAX_BODY) return json(413, { error: "слишком большой запрос" });
    const p = url.pathname;

    // Gemini
    let m = p.match(/^\/gemini\/v1beta\/models\/([^/:]+):generateContent$/);
    if (m) {
      if (!GEMINI_MODEL.test(m[1])) return json(403, { error: "модель не разрешена" });
      if (!env.GEMINI_KEY) return json(503, { error: "нет ключа" });
      return forward("https://generativelanguage.googleapis.com/v1beta/models/" + m[1] + ":generateContent",
        request, body, { "x-goog-api-key": env.GEMINI_KEY });
    }

    // Groq
    m = p.match(/^\/groq\/openai\/v1\/(chat\/completions|audio\/transcriptions)$/);
    if (m) {
      const key = pickKey(env.GROQ_KEYS);
      if (!key) return json(503, { error: "нет ключа" });
      if (m[1] === "chat/completions") {
        let model = "";
        try { model = JSON.parse(new TextDecoder().decode(body)).model || ""; } catch (e) { return json(400, { error: "битый JSON" }); }
        if (!GROQ_MODELS.includes(model)) return json(403, { error: "модель не разрешена" });
      }
      return forward("https://api.groq.com/openai/v1/" + m[1], request, body, { authorization: "Bearer " + key });
    }

    // Cloudflare Workers AI
    m = p.match(/^\/cf\/client\/v4\/accounts\/[^/]+\/ai\/(v1\/chat\/completions|run\/(@cf\/[a-z0-9.\-\/]+))$/);
    if (m) {
      let input;
      try { input = JSON.parse(new TextDecoder().decode(body)); } catch (e) { return json(400, { error: "битый JSON" }); }
      const chat = m[1] === "v1/chat/completions";
      const model = chat ? String(input.model || "") : m[2];
      if (!CF_MODELS.includes(model)) return json(403, { error: "модель не разрешена" });
      if (env.AI && typeof env.AI.run === "function") {
        // привязка Workers AI: токен не нужен; ответ — в том виде, какой ждёт игра
        try {
          if (chat) {
            const out = await env.AI.run(model, {
              messages: input.messages, temperature: input.temperature, max_tokens: input.max_tokens || 1200,
              response_format: input.response_format,
            });
            const text = typeof out.response === "string" ? out.response : JSON.stringify(out.response);
            return json(200, { choices: [{ message: { role: "assistant", content: text } }] });
          }
          const out = await env.AI.run(model, { audio: input.audio, language: input.language || "ru" });
          return json(200, { result: { text: out.text || "" } });
        } catch (e) {
          return json(502, { error: "Workers AI: " + String(e).slice(0, 200) });
        }
      }
      if (!env.CF_ACCOUNT_ID || !env.CF_TOKEN) return json(503, { error: "нет Workers AI" });
      return forward("https://api.cloudflare.com/client/v4/accounts/" + env.CF_ACCOUNT_ID + "/ai/" + m[1],
        request, body, { authorization: "Bearer " + env.CF_TOKEN });
    }
    return json(404, { error: "нет такого пути" });
  },
};

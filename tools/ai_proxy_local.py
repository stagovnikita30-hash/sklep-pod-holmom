"""Локальный двойник посредника (worker/ai-proxy.js) для проверки игры без развёртывания Worker'а.
Те же пути, та же замена ключей: ключи берутся из config/ai_secret.cfg и НЕ уходят в игру.
Запуск:  python tools/ai_proxy_local.py [--port=8787] [--off] [--per-minute=20]
Игра:    Godot --path . -- --proxy=http://127.0.0.1:8787
Пишет в консоль каждый запрос: путь, id игрока, ответ — по этому видно, что игра ходит через посредника.
"""
import configparser, json, os, re, sys, time, urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
ARGS = {a.split("=")[0]: (a.split("=", 1)[1] if "=" in a else True) for a in sys.argv[1:]}
PORT = int(ARGS.get("--port", 8787))
ENABLED = "--off" not in ARGS
PER_MINUTE = int(ARGS.get("--per-minute", 20))
GEMINI_MODEL = re.compile(r"^gemini-[a-z0-9.\-]*flash-lite[a-z0-9.\-]*$")
GROQ_MODELS = {"openai/gpt-oss-120b", "whisper-large-v3-turbo"}
CF_MODELS = {"@cf/meta/llama-3.3-70b-instruct-fp8-fast", "@cf/openai/whisper-large-v3-turbo"}

cfg = configparser.ConfigParser()
cfg.read(os.path.join(ROOT, "config", "ai_secret.cfg"), encoding="utf-8")


def secret(sec, key):
    try:
        return cfg.get(sec, key).strip().strip('"')
    except Exception:
        return ""


GEMINI_KEY = secret("gemini", "api_key")
GROQ_KEYS = [k.strip().strip('"') for k in secret("server", "api_key").strip("[]").split(",") if k.strip()]
CF_BASE = secret("server2", "base_url")
CF_ACCOUNT = CF_BASE.split("/accounts/")[1].split("/")[0] if "/accounts/" in CF_BASE else ""
CF_TOKEN = secret("server2", "api_key").strip("[]").split(",")[0].strip().strip('"')
hits = {}
log = []


class H(BaseHTTPRequestHandler):
    def _send(self, code, body, ctype="application/json"):
        data = body if isinstance(body, bytes) else json.dumps(body, ensure_ascii=False).encode()
        self.send_response(code)
        self.send_header("content-type", ctype)
        self.send_header("content-length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, *a):
        pass

    def do_GET(self):
        if self.path == "/health":
            return self._send(200, {"ok": True, "enabled": ENABLED})
        self._send(404, {"error": "нет пути"})

    def do_POST(self):
        player = self.headers.get("x-slovoplet-player", "")[:64]
        leaked = [h for h in ("authorization", "x-goog-api-key") if self.headers.get(h)]
        body = self.rfile.read(int(self.headers.get("content-length", "0")))
        code, out = self._route(body, player)
        print("%s %-60s игрок=%s ключи_от_игры=%s → %d" % (time.strftime("%H:%M:%S"), self.path[:60], player[:8] or "-", leaked or "нет", code), flush=True)
        self._send(code, out[0], out[1]) if isinstance(out, tuple) else self._send(code, out)

    def _route(self, body, player):
        if not ENABLED:
            return 503, {"error": {"message": "proxy_off: выключено"}}
        if self.headers.get("x-slovoplet-app") != "1":
            return 403, {"error": "не игра"}
        key = "p:" + player if player else "ip:" + self.client_address[0]
        now = time.time()
        arr = [t for t in hits.get(key, []) if now - t < 60]
        if len(arr) >= PER_MINUTE:
            hits[key] = arr
            return 429, {"error": {"message": "player_limit: слишком часто"}}
        hits[key] = arr + [now]
        p = self.path
        m = re.match(r"^/gemini/v1beta/models/([^/:]+):generateContent$", p)
        if m:
            if not GEMINI_MODEL.match(m.group(1)):
                return 403, {"error": "модель не разрешена"}
            return self._fwd("https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent" % m.group(1), body, {"x-goog-api-key": GEMINI_KEY})
        m = re.match(r"^/groq/openai/v1/(chat/completions|audio/transcriptions)$", p)
        if m:
            if m.group(1) == "chat/completions" and json.loads(body or b"{}").get("model") not in GROQ_MODELS:
                return 403, {"error": "модель не разрешена"}
            return self._fwd("https://api.groq.com/openai/v1/" + m.group(1), body, {"authorization": "Bearer " + GROQ_KEYS[0]})
        m = re.match(r"^/cf/client/v4/accounts/[^/]+/ai/(v1/chat/completions|run/(@cf/[a-z0-9.\-/]+))$", p)
        if m:
            model = json.loads(body).get("model", "") if m.group(1).startswith("v1/") else m.group(2)
            if model not in CF_MODELS:
                return 403, {"error": "модель не разрешена"}
            return self._fwd("https://api.cloudflare.com/client/v4/accounts/%s/ai/%s" % (CF_ACCOUNT, m.group(1)), body, {"authorization": "Bearer " + CF_TOKEN})
        return 404, {"error": "нет такого пути"}

    def _fwd(self, url, body, auth):
        h = {"content-type": self.headers.get("content-type", "application/json"), "user-agent": "slovoplet-proxy"}
        h.update(auth)
        req = urllib.request.Request(url, data=body, headers=h, method="POST")
        try:
            with urllib.request.urlopen(req, timeout=30) as r:
                return r.status, (r.read(), r.headers.get("content-type", "application/json"))
        except urllib.error.HTTPError as e:
            return e.code, (e.read(), "application/json")
        except Exception as e:
            return 502, {"error": str(e)[:200]}


if __name__ == "__main__":
    print("посредник на http://127.0.0.1:%d, включён: %s" % (PORT, ENABLED), flush=True)
    ThreadingHTTPServer(("127.0.0.1", PORT), H).serve_forever()

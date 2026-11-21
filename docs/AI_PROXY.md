# ИИ в сборке джема: посредник Cloudflare Worker

> **6 декабря 2026 отозвать ключи джема** (Gemini, Groq) и выключить Worker — шаг 8 ниже.

В сборке `.exe` **нет ни одного ключа**: `config/ai_secret.cfg` исключён из экспорта (`export_presets.cfg`),
а `tools/build.bat` после сборки проверяет `.exe` (`tools/check_build_secrets.py`) и не отдаёт её, если найдёт ключ.
Игра знает только адрес Worker'а (`config/ai_config.cfg → [proxy] url`). Ключи джема лежат в секретах Worker'а.
Worker недоступен или выключен — игра молча работает офлайн (словарь и свой ИИ), как без интернета.

Твои рабочие ключи (в `config/ai_secret.cfg`) остаются только на твоём компьютере: в сборку они не попадают,
а пока файл есть, игра на твоём ПК ходит в облака напрямую. Проверить сборку как у жюри: `-- --proxy`.

## Что сделать руками (около 20 минут)

Ключи никому не пересылай и в чат не вставляй — они вводятся только в панели Cloudflare (шаг 5).

1. **Ключ Gemini только для джема, без биллинга.**
   Открой https://aistudio.google.com/apikey → **Create API key** → **Create API key in new project**
   (имя проекта, например, `slovoplet-jam`). Проверь, что у проекта нет платёжного аккаунта:
   https://console.cloud.google.com/billing/projects → у `slovoplet-jam` в столбце «Billing account» — пусто
   (или «Billing is disabled»). Скопируй ключ во временный блокнот.
2. **Ключ Groq только для джема.** https://console.groq.com/keys → **Create API Key** → имя `slovoplet-jam` → скопируй.
3. **Создать Worker.** https://dash.cloudflare.com → слева **Compute (Workers)** → **Workers & Pages** →
   **Create** → **Create Worker** (шаблон «Hello World») → имя `slovoplet-ai` → **Deploy**.
   Затем **Edit code** → удали всё в редакторе → вставь весь файл `worker/ai-proxy.js` → **Deploy**.
4. **Привязки (Bindings).** В Worker'е: **Settings** → **Bindings** → **Add** →
   - **Workers AI** → имя переменной `AI` → **Add binding** (с ней токен Cloudflare не нужен);
   - если в списке есть **Rate limiting** — добавь: имя `LIMITER`, лимит `20`, период `60` секунд
     (общий лимит на игрока; без неё работает запасной лимит внутри Worker'а).
5. **Переменные и секреты.** **Settings** → **Variables and Secrets** → **Add**:
   | Тип | Имя | Значение |
   |---|---|---|
   | Text | `ENABLED` | `on` |
   | Text | `PER_MINUTE` | `20` |
   | Secret | `GEMINI_KEY` | ключ из шага 1 |
   | Secret | `GROQ_KEYS` | ключ из шага 2 (можно несколько через запятую) |
   → **Deploy**. Удали ключи из блокнота.
6. **Проверка.** Открой в браузере `https://slovoplet-ai.<твой-поддомен>.workers.dev/health` — должно быть
   `{"ok":true,"enabled":true}`. Адрес Worker'а — на его странице, вверху («Domains & Routes» / workers.dev).
7. **Пришли мне только адрес Worker'а** (не ключи). Я впишу его в `config/ai_config.cfg → [proxy] url`,
   проверю игру через него (`-- --proxy`) и соберу `.exe`. Или впиши сам: `url="https://slovoplet-ai.….workers.dev"`.

## Выключатель и замена ключей

- **Выключить ИИ у всех копий игры:** Worker → **Settings → Variables and Secrets** → `ENABLED` → `off` → **Deploy**
  (действует через несколько секунд, пересборка игры не нужна). Включить — снова `on`.
- **Заменить ключ:** создай новый (шаги 1–2), в Worker'е отредактируй `GEMINI_KEY` / `GROQ_KEYS` → **Deploy**,
  старый ключ удали в AI Studio / Groq. Игру пересобирать не нужно.
- **Лимит на игрока:** `PER_MINUTE` (по умолчанию 20 запросов в минуту на копию игры; одно заклинание — 1–2 запроса).
  Превысил — игра на минуту уходит в офлайн-словарь.

## 8. После джема — 6 декабря

1. AI Studio → https://aistudio.google.com/apikey → ключ проекта `slovoplet-jam` → **Delete**.
2. Groq → https://console.groq.com/keys → `slovoplet-jam` → **Delete**.
3. Cloudflare → Worker `slovoplet-ai` → `ENABLED` = `off` (или **Settings → Delete** весь Worker).
4. Если сборку с ключами (от 14 ноября и раньше) кому-то отправляли — заменить и **рабочие** ключи из
   `config/ai_secret.cfg`: удалить старые в AI Studio, Groq и Cloudflare (API Tokens), создать новые, вписать в файл.

## Что проверено

- Игра через локального двойника Worker'а (`tools/ai_proxy_local.py`, те же пути): заклинания отвечает облако,
  от игры к посреднику не уходит ни одного ключа, только метка игры и анонимный id игрока.
- Выключатель: посредник отвечает 503 — игра за 0,8 с переходит на офлайн-словарь, без ошибок.
- Чужая модель и запрос без метки игры — отказ 403.
- Сам `worker/ai-proxy.js` в Cloudflare ещё не запускался — проверим по шагу 6–7, когда пришлёшь адрес.

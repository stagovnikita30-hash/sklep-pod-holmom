# Словоплёт — заметки для Claude Code

Godot 4.7.2, GDScript. Игра для Dungeon GameJam SU 2026 (сдача 5 декабря 2026, 13:00, Алматы).
Пользователь — новичок, общение на русском.

**Отчёты капитану** — коротко, простым языком, без технических слов (без имён файлов, функций, констант, если без них можно).
В конце отчёта всегда: что капитану проверить самому и какой вопрос к нему (если есть).

**В начале сессии прочитай docs/HANDOFF.md** — что сделано, что не закончено, открытые вопросы.

## Слои и правила зависимостей

- `src/rules/` — чистая логика: не трогает узлы сцены, автозагрузки и сеть. Возвращает списки событий
  (словари с полем `type`). Все числа баланса — в `balance.gd`.
- `src/ai/` — запросы, проверка JSON, офлайн-разбор. Зависит только от правил (списки стихий, эффектов).
  ИИ никогда не меняет состояние: `SpellSchema.validate` обрезает всё, что пришло от модели.
- `src/view/` — 3D-стол. Не меняет состояние, только проигрывает события (`TableView.play_events`).
- `src/ui/` — интерфейс, всё создаётся кодом.
- `src/game/` — `Encounter` (чистый порядок хода) и `main.gd` (связывает слои).
- Контент — только в `data/*.json`; новое секретное слово = запись в данных, не код.

## Проверка

- `tools\check.bat` — импорт и тесты (`tests/test_runner.gd`). Каждый тест заканчивается `return true`.
- Godot лежит в `C:\GD\_godot\` (консольная версия `Godot_v4.7.2-stable_win64_console.exe`).
- Новые правила — сразу тест в `tests/test_runner.gd` и строка в `TESTS`.

## Проверка без рук

- Скриншот хода: `Godot..._console.exe --path . -- --offline --roll=17 "--spell=..." --shot=C:/path.png --shot-at=3`.
- Долгий бой без поражения: `-- --boss --at=U13 --hp=400` (босс сразу, ученик рядом, запас здоровья).
- Падение движка: смотреть `%APPDATA%\Slovoplet\logs\trace.log` (и `trace_prev.log`) — «чёрный ящик» `src/game/trace.gd`
  пишет каждое событие, реплику, заклинание и озвучку со сбросом на диск. Обычный лог Godot теряет хвост при падении.
  Не гонять много прогонов подряд: Godot хранит 20 последних логов, старые вытесняются.
- Стресс озвучки и микрофона: `tests/voice_stress.tscn`, `tests/mic_stress.tscn` (микрофону нужен звук, не `--headless`).
- Серия кадров: `tools\screenshots.bat`. FPS: `-- --fps`. Комната: `-- --room=rehearsal`.
- Собранный .exe на этом ПК блокирует Smart App Control — проверять через `--main-pack build\Slovoplet_Team.exe`.
- HTTP: встроенный тайм-аут HTTPRequest не использовать (cancel_request() вешает главный поток); срок держит `AiProvider.Waiter`.

## Подводные камни GDScript 4

- `var x := dict.get(...)` — ошибка вывода типа из Variant; писать `var x: String = ...` или `str(...)`.
- `max/min` возвращают Variant — использовать `maxi/mini/clampi/ceili`.
- Ключ API не коммитить: `config/ai_secret.cfg` в `.gitignore`.

## Голоса и катсцены

- Записи реплик — только Gemini TTS, заранее: `python tools/gen_voices.py` (`--dry` — план). Сам запускается раз в день
  задачей Windows «Slovoplet voices» (`tools/voices_daily.bat`, лог `build/voices_daily.log`); удалить:
  `schtasks /Delete /TN "Slovoplet voices" /F`. У персонажа `voice.gemini_model` (у каждой модели своя квота),
  `voice.record` — какие реплики писать; остальные в игре — текст облачком + неречевой звук `voice.cries` (`audio/sfx/cry_*`).
  Готовые файлы пропускаются (`audio/voice/manifest.json`), живые записи (`live:`) не перезаписываются никогда.
  Скрипт ничего не удаляет. Живые записи: `docs/LIVE_VOICE_SCRIPT.md` + `tools/process_takes.py` (питон с numpy/scipy).
  Во время игры облачного синтеза нет. Piper и Silero не используются (лицензии/качество).
- Модели Gemini 3.x TTS читают вслух длинную «режиссуру»: манера идёт короткой меткой `tag` в квадратных скобках.
- Катсцены — `data/cutscenes.json`, показ — `src/ui/cutscene.gd`; босс комнаты получает сцену полем `cutscene`,
  комната — полем `cutscene_before`. Голос кадра — `audio/voice/cs_<сцена>_<номер>.wav`.

## Ключи и сборка

- В `.exe` ключей нет: `config/ai_secret.cfg` исключён из экспорта, `tools/build.bat` проверяет сборку
  `tools/check_build_secrets.py` и падает, если нашёл ключ. Облака в сборке — через Cloudflare Worker
  (`worker/ai-proxy.js`, адрес в `config/ai_config.cfg → [proxy] url`, инструкция `docs/AI_PROXY.md`).
- Проверить игру как у жюри: `-- --proxy` (или `-- --proxy=http://127.0.0.1:8787` с `python tools/ai_proxy_local.py`).
- **6 декабря 2026 — отозвать ключи джема и выключить Worker** (`docs/AI_PROXY.md`, шаг 8).


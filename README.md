# Словоплёт

Пошаговая настольная RPG для **Dungeon GameJam SU 2026** (тема «Магия ИИ в фэнтези мире»).
Игрок не выбирает заклинание из списка, а пишет его своими словами. ИИ-Мастер (Слушающий)
переводит слова в игровые эффекты, движок считает цену и сложность, бросок d20 решает исход.

> Статус: игра проходится целиком — меню, обучение, пять комнат, босс, финал с хроникой от ИИ.
> Что сделано до джема — в [docs/PREFAB_LOG.md](docs/PREFAB_LOG.md); что делать 3 декабря — в [docs/JAM_DAY.md](docs/JAM_DAY.md).

## Как играть

- Напиши заклинание в строке внизу и нажми **Enter**: «подожги гоблина», «урони люстру на огра»,
  «молния в лужу под гоблинами», «заморозь лужу под огром», «щит на меня».
- Клетки поля: столбцы **A–I**, строки **1–7** — их можно называть: «туман на D3». Щелчок по клетке вставит её имя.
- Наведи курсор на фишку — увидишь здоровье, слабости и что она сделает в свой ход. Под строкой ввода лежат примеры заклинаний.
- Повторять одно слово дорого: оно **тлеет** три хода (+2 к сложности). Новое слово снижает сложность.
- Мир реагирует: вода проводит молнию, масло горит, лёд колется, толчок в стену ранит.
- **F1** — настройки ИИ, **F2** — как играть, **F11** — полный экран, **Esc** — пауза, **R** — заново после поражения.

Игра проходится **без интернета**: если облако недоступно, работает офлайн-словарь.

## ИИ: три уровня

| Уровень | Что | Когда |
|---|---|---|
| A. Облако | Gemini API (модели в `config/ai_config.cfg`) | есть ключ, сеть и квота |
| B. Серверы | OpenAI-совместимые адреса по очереди: Groq, затем Cloudflare Workers AI (разделы `[server]`, `[server2]`, `[server3]`; подключаются параллельно, если Gemini медлит дольше ~3 с) | включены в конфиге |
| C. Офлайн | словарь корней `data/lexicon.json` + шаблоны `data/narration.json` | всегда |

Общий срок ответа 9 секунд, ошибка сети, квота или битый JSON — запрос уходит на следующий уровень.
После двух сбоев подряд облако отдыхает 60 секунд. ИИ никогда не меняет состояние игры сам:
он возвращает JSON-намерение, движок его проверяет, обрезает и исполняет.

### Ключ Gemini

1. Создай ключ в Google AI Studio.
2. Либо впиши его в окне **F1** (сохраняется в `%APPDATA%\Slovoplet\ai_settings.cfg`),
   либо скопируй `config/ai_secret.example.cfg` в `config/ai_secret.cfg` и впиши туда.
   Файл `ai_secret.cfg` в `.gitignore`, но упаковывается в билд при экспорте.
3. Либо задай переменную окружения `GEMINI_API_KEY`.

## Разработка

- Движок: **Godot 4.7.2** (GDScript, Forward+). Всё дерево сцены создаётся кодом,
  единственный `.tscn` — пустой корень, поэтому всё правится как текст.
- Проверка перед коммитом: `tools\check.bat` — импорт проекта и тесты правил без окна.
- Сборка: `tools\build.bat` — один `.exe` в `build\` (нужны шаблоны экспорта Godot 4.7.2).
- Статус этапов до джема: [docs/MILESTONES.md](docs/MILESTONES.md). Шаблоны сдачи: [docs/submission](docs/submission/README.md).
- Скриншоты: `tools\screenshots.bat` (сцены в `tools/screenshots.txt`, кадры в `build\screenshots\`).
- Стэнди: `tools/standee_gen.tscn -- --id=<враг>` (Gemini или `--from=картинка.png`, фон вырезается сам).
- Служебные параметры игры после `--`: `--room=<id>`, `--offline`, `--roll=N`, `--spell="..."`, `--shot=путь.png`, `--fps`.
- Баланс: `tests/balance_sim.tscn -- --games=400 --skill=plain` (или `smart`) — бот проходит забег и печатает долю побед по комнатам.
- Звук: `python tools/gen_audio.py` заново синтезирует все WAV.
- Проверка ИИ (этап M1): `tests/ai_eval.tscn` прогоняет 50 заклинаний из `tests/ai_spells.txt`
  через настоящую цепочку и пишет отчёт в `build/ai_eval.md`:
  `Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/ai_eval.tscn`
  (параметры после `--`: `--offline`, `--model=...`, `--endpoint=...` — имитация пропавшей сети).

```
config/    ai_config.cfg (в git), ai_secret.cfg (ключ, вне git)
data/      enemies, props, lexicon, narration, secret_words, rooms/, prompts/
scenes/    main.tscn (пустой корень)
src/
  autoload/  config, content, ai_service, audio
  rules/     balance, util, dice, entity_state, board_state, effects,
             spell_resolver, word_burn, enemy_ai        ← чистая логика, тесты
  ai/        ai_provider, provider_gemini, provider_openai, spell_prompt,
             spell_schema, json_extract, offline_interpreter
  view/      table_view, board_view, mini_view, dice_view
  ui/        ui_kit, hud, spell_card, settings_panel
  game/      main, encounter
tests/     test_runner.tscn, test_runner.gd
tools/     check.bat, build.bat
docs/      RULES.md, PREFAB_LOG.md, THIRD_PARTY.md
```

Правила игры и все формулы — в [docs/RULES.md](docs/RULES.md).
Сторонние материалы и лицензии — в [docs/THIRD_PARTY.md](docs/THIRD_PARTY.md).

## Контент без кода

| Что добавить | Где |
|---|---|
| врага | одна запись в `data/enemies.json` |
| предмет | одна запись в `data/props.json` |
| комнату | файл в `data/rooms/` и строка в `data/rooms/index.json` |
| синоним для офлайн-режима | строка в `data/lexicon.json` |
| лор и секретные слова | `data/prompts/world.txt`, `data/secret_words.json` |
| арт стэнди | PNG в `art/standees/` (путь в поле `art` врага) |
| звук | файл в `audio/sfx/<событие>.ogg` — нет файла, игра молчит |
| шрифт (OFL, с кириллицей и казахскими буквами) | `art/fonts/main.ttf` |

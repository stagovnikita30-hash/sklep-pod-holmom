# «Склеп под холмом» (переделка) — заметки для Claude Code

3D экшен-приключение в жанре Зельды: бой мечом и щитом, магия на клавишах, мир, подземелья, диалоги.
Godot 4.7.2, GDScript. Dungeon GameJam SU 2026: сдача 5.12 (время — 13:00 или 14:00, уточняется у капитана).
Пользователь (капитан) — новичок, общение на русском.

**Отчёты капитану** — коротко, простым языком, без технических слов (без имён файлов, функций, констант, если без них можно).
В конце каждого отчёта: что капитану проверить самому и один вопрос к нему.

**В начале сессии прочитай** (в этом порядке): `SESSION_LOG.md` (новая запись сверху), `ROADMAP.md`, `GAME_BIBLE.md`;
темы по надобности — `STORY_AND_QUESTS.md`, `CHARACTER_PIPELINE.md`, `WORLD_GEN_PLAN.md`, `FOLIAGE_AND_AMBIENCE.md`,
`COMBAT_AND_AI.md`, `DUNGEONS_AND_PUZZLES.md`, `SHADERS_AND_POLISH.md`, `docs/refs/REFS_NOTES.md`, `docs/VOICE_PIPELINE.md`.
`docs/HANDOFF.md`, `docs/PLAN.md` — история джем-версии до переделки. Промты этапов капитана — `C:\Users\LENOVO\Desktop\промты\`.
Заметки прошлого аккаунта Claude — `C:\Users\LENOVO\.claude\projects\C--UE\memory\` (главная — `adventure-rework-bible.md`).

## Где что лежит

- Эта папка `C:\GD\adventure_rework` — git worktree, ветка `rework`. Вся работа — здесь.
- **Не трогать:** `C:\GD\adventure` (ветка `adventure`, джем-версия), `C:\GD\slovoplet` (ветка `main`, другая игра;
  в ней же общая папка `.git`), `C:\Work_Refs` (референсы Mini Ninjas и Ghost of a Tale — только смотреть: идеи, числа,
  пропорции; ни один файл и ничего сделанного из них в проект не попадает, GAME_BIBLE §1).
- Свои модели капитана: `C:\Users\LENOVO\Desktop\3 д модельки\` (.glb без скелета), входящие — `C:\Users\LENOVO\Desktop\model_inbox\`.
  В игру — через `art/custom/<id>.glb` (список id — `art/custom/README.md`).
- Старый код пошаговой игры: `git show turnbased-final:src/view/spell_fx.gd`.

## Git и GitHub

- Коммитить локально после каждого законченного куска. В конце сообщения: `Co-Authored-By: Claude <noreply@anthropic.com>`.
- Открытый репозиторий github.com/stagovnikita30-hash/sklep-pod-holmom, удалённый адрес называется `github` (не `origin`).
  Отправка — `git push github rework:main`, **только по команде капитана**. Ветки `main` и `adventure` не отправлять никогда.
  Новый релиз — только по команде капитана.
- Вход в GitHub хранится в git на этом компьютере; токен никогда не печатать.
- Ключ озвучки `GEMINI_API_KEY` — только из переменной окружения, значение не выводить.
- Если Dialogic после импорта опустошил `dtl_directory` в `project.godot` — вернуть: `git checkout -- project.godot`.
- Python на Windows пишет CRLF и портит пути с обратной косой: файлы писать с `newline='\n'`, сложные скрипты — отдельным файлом,
  не через heredoc.
- Не ломать готовые системы: сюжет, озвучка, персонажи, мир, растительность, бой, подземелье «Инкубатор».

## Жанр, а не копия

Берём только жанр. Имена, герой, мир, карты, музыка, символы, интерфейс — свои. Ничего из игр Nintendo
(ни названий, ни персонажей, ни узнаваемых предметов и символов, ни «сердечек-контейнеров»).

## Слои и правила

- `src/core/` — автозагрузки (сейчас Content, Audio, Prefs в `src/autoload/`).
- `src/player/`, `src/combat/`, `src/enemies/`, `src/magic/`, `src/world/` — по плану в docs/PLAN.md.
- Чистая логика (окна парирования, урон, равновесие, жетоны атак, мана, ключи, задания) — отдельно от узлов,
  в `*_rules.gd`, и сразу под тесты.
- Все числа баланса и тайминги — в данных (`data/*.json`) или Resources, не в коде.
- Интерфейс создаётся кодом (`UiKit`). Уровни — скриптами-сборщиками или кодом; у узлов, сохраняемых в `.tscn`, выставлять `owner`.
- Новое секретное слово джема — запись в `data/secret_words.json` (поле `enemy`/`item` + `name` переименовывает), не код.

## Как описывать фичу перед кодом

1. Ощущение игрока одной фразой. 2. Числа (тайминги, урон, дистанции) — в данные. 3. Таблица состояний и переходов.
4. Клавиши. 5. Какие файлы трогаем. 6. Что НЕ делаем. 7. Проверки: тест правил + сценарий с нажатиями + снимок.
Одна механика доводится до конца, потом следующая. При поломке — откат к коммиту, а не латание.

## Проверка

- `tools\check.bat` — импорт и тесты (`tests/test_runner.gd`). Каждый тест заканчивается `return true`. Новый тест — строка в `TESTS`.
  Гонять с ограничением времени: при ошибке разбора GDScript Godot не выходит.
- `python -I -X utf8 tools/check_refs_clean.py` — в проекте нет копий референсов и ни один файл игры не ссылается на их папку
  (вызывается и из `tools\build.bat`). Шейдеры: `godot --headless --path . --script res://tools/compile_shaders.gd` — нет `SHADER ERROR`.
- Картинка (ACES, свечение, цвет, тени, дымка, туман, вода, пресеты качества) — `data/render.json` + `RenderStyle` из
  `Level.apply_prefs`; вид места — `Level.look_place()`; качество на прогон сценария — шаг `{"quality": "low"}`.
- Один сценарий без кражи фокуса: `powershell -ExecutionPolicy Bypass -File tools\shot_quiet.ps1 -GameArgs "--scenario=res://tests/scenarios/X.json --out=C:/папка"`
  (в `--out` — прямые косые). Провалы — в `trace.jsonl` папки; лог игры — `%APPDATA%\Adventure\logs\trace.log`.
  Если прогон прерван — удалить оставшийся `override.cfg`. Известно падают `story` и `companion` (до переделки).
- Тестовые сцены: `scenes/test/dungeon_lab.tscn`, `overworld_lab.tscn`, `combat_lab.tscn`, `character_lab.tscn`.
- Сборка: `tools\build.bat`. .exe локально блокирует Smart App Control — сборку проверять подписанным Godot:
  `C:\GD\_godot\Godot_v4.7.2-stable_win64_console.exe --main-pack build\Adventure_Team.pck`.
- Godot: `C:\GD\_godot\Godot_v4.7.2-stable_win64_console.exe`.
- Снимок: `Godot... --path . -- --arena --shot=C:/путь.png --shot-at=3`. Меню: без `--arena`. Кадры: `-- --fps`.
- **Сценарии нажатий** — главная проверка механик: `tools\scenarios.bat` гоняет все `tests/scenarios/*.json` в окне
  (снимки и `trace.jsonl` с состоянием героя и FPS — в `build\scenarios\<имя>\`). Один: `-- --scenario=res://tests/scenarios/move.json --out=C:/папка`.
  Шаги: hold/release/press (действия), look (мышь), wheel, teleport+yaw, shot, expect (state, clip, locked, invulnerable,
  ключ — равенство, <ключ>_min/_max — границы, <ключ>_not — неравенство; x/y/z, pelvis_h/head_h/low_h — высоты тела), end.
  Враги: `{"enemy": {"name", "freeze", "teleport", "face_player", "do": "attack"}}`, проверка — `expect_enemy`;
  `{"player": {"hp": 1, "mana": 10, "keys": 1}}`, `{"expect_gone": "Бочка-2"}`. Обзорная камера `{"camera": {"from", "to"}}` / `"hero"`,
  `{"freeze_all": true}`, `{"expect_flag": {"clear_M": true}}`, `{"expect_game": {"level", "item_key", "spell_wind", "hp_bonus"}}`,
  удар босса — `{"enemy": {"name", "attack": "slam", "do": "attack"}}`. Длинные сценарии собирают `tools/gen_*_scenario.py`. `tools\scenarios.bat` ещё гоняет меню (`-- --ui-smoke`). Новая механика — новый сценарий.
- Нажатия героя — свой переход «не нажато → нажато» (`Player._pressed_now`), не голый `is_action_just_pressed`:
  иначе нажатие теряется или считается дважды в зависимости от порядка узлов.
- Модели старого конвейера (`art/models/*.glb`) смотрят на +Z: в игре их разворачивают на 180° (`model_yaw_deg`).
- Клипы UAL в Godot без суффикса `_Loop`: Idle, Walk, Jog_Fwd, Sprint, Jump; запекаются на наш скелет `AnimBaker`.
- `--headless` снимков не делает (рендера нет) — снимки только в окне.
- `--check-only --script` не видит автозагрузки: ошибки «Identifier not found: Content/Audio/Prefs» там ложные.
- «Чёрный ящик»: `%APPDATA%\Adventure\logs\trace.log` (`src/game/trace.gd`). Не гонять много прогонов подряд: Godot хранит 20 логов.
- С этапа 2 каждый день заканчивается сборкой, которую можно пройти до конца.

## Уровни и разговоры (этап 4)

- Уровни: `world` (мир, `src/world/world.gd` + `data/world.json`), `crypt` (склеп, `data/crypt.json`), `arena` (тренировка, сбрасывает Game).
  «Новая игра» → мир. Флаги, ключи, магия, задания живут в `Game` и переходят между уровнями.
- Разговоры: `dialogue/*.dtl` (формат Dialogic) → `Dtl.parse` / `DtlRunner` (чистая логика, тест `test_dtl`) → окно `DialogueBox`.
  Новый житель — запись в `npcs` в `data/world.json` и свой `.dtl`; сигнал `[signal arg="…"]` — в `World.on_dialogue_signal`.
  В сценариях текст появляется сразу (без печати): каждое `press: interact` — следующая реплика, `spell_N` — вариант N.
- Модели мира — KayKit Hexagon (масштаб ~6,5 у домов) и Halloween (1:1); габариты: `tools/measure_models.gd`. Снимки — сводным листом
  `tools/contact_sheet.gd`. Перед запуском окна — проверить, не открыта ли у капитана игра.

## Бот-игрок и снимки без кражи фокуса

- **Бот** (`src/game/autoplay.gd`): проходит игру только нажатиями — ходьба, бой с человеческой реакцией, прицел камерой,
  головоломки, разговоры. Без окна и быстрее реального времени:
  `godot --headless --fixed-fps 60 --path . -- --autoplay=res://tests/autoplay/full.json --seed=1 [--skill=0.6] --out=build/autoplay/full_1`.
  `full.json` — вся игра (генератор `tools/gen_autoplay_full.py`), `trial_*.json` — испытания боссов, `perf.json` — замер кадров в окне.
  Пачка: `tools/run_full_bots.ps1`; сводка: `python -I tools/autoplay_summary.py full full_s60 --seeds=3`.
  `--skill` 1 — знаток, 0,6 — обычный игрок (медленнее реакция, иногда не узнаёт замах).
- **Снимки, когда капитан за компьютером:** `powershell -File tools/shot_quiet.ps1 -GameArgs "--scenario=… --out=…"` — окно за краем
  экрана и без фокуса (временный `override.cfg`, удаляется сразу). Скрипт печатает, какое окно было активным до, во время и после.
- **Боссы:** удары и связки — `data/combat.json` (`attacks.<id>.use/chain/phase/max_repeat`, `bands`), правило — `AttackPick`.
  Замах не короче 0,6 с, блик за 0,42 с до удара, красная вспышка — нельзя парировать. «Испытания» — `data/trials.json`.

## Подводные камни

- GDScript: `var x := dict.get(...)` — ошибка вывода типа; писать `var x: String = ...` или `str(...)`.
  `max/min` возвращают Variant — `maxi/mini/clampi/ceili`. Имя функции не должно совпадать с переменной.
- Разовый эффект ставить через `Fx._place`: частицы, поставленные на место после `add_child`, первый кадр вылетают из центра карты.
- Интерфейс, добавленный в дерево: `set_anchors_and_offsets_preset`, не `set_anchors_preset` (иначе нулевой размер).
- `AnimatableBody3D`, который двигает Tween: `sync_to_physics = false` в `_init`, положение — до `add_child`.
- Контакт вплотную ловить лучом, не `get_slide_collision` (сообщает только в первый кадр).
- Маленьким лампам — `light_bake_mode = BAKE_DISABLED` (мимо SDFGI).
- Удары и взрывы проверять через `Sight` (стена гасит); предметы мира — потомки `Interactable`, флаги и ключи — автозагрузка `Game`.
- Сглаживание камеры не через `lerp(a, b, 0.1)` каждый кадр (зависит от FPS) — через `1 - exp(-rate * dt)`.
- Python-правки файлов — скриптом через Write и `python -I файл.py`; PowerShell 5.1 портит кавычки в `python -c`.
- Smart App Control включён: свежие DLL и exe может блокировать. Не выключать (решение капитана). Любую DLL сначала проверить.
- Скачанные скрипты не запускать без разрешения капитана.
- Собранный .exe проверять через `--main-pack build\....exe`.

## Лицензии (правила джема)

- Ассеты в сборке — только CC0, SIL OFL и своё. Каждый файл — в `docs/THIRD_PARTY.md`, всё сделанное до джема — в `docs/PREFAB_LOG.md`.
- Код MIT в сборке (Dialogic 2.0 alpha 20 стоит с 25.11.2026 и попадает в .exe; Terrain3D) — пока вопрос к организаторам; запасной
  вариант свой. Внутри Dialogic есть чужие ассеты (`addons/dialogic/Example Assets`: шрифт Roboto, звуки печати, портреты) — в игре их
  не использовать; шрифты, звуки и портреты из сборки исключены (`export_presets.cfg`), диалогам — своё оформление и шрифт.
- MCP для разработки (25.11.2026, область user): `godot` (`C:\GD\_tools\godot-mcp`, запуск игры и чтение вывода) и `blender-mcp`
  (mcp-for-blender 2.3.1, порт 9877; официальный Blender MCP живёт на 9876). Точка отката — метка git `before-tools`.
- Инструменты разработки (навыки `.claude/skills`, MCP, Blender) в сборку не попадают.
- Нельзя: Mixamo, Meshy free (CC BY), Quaternius Bestiary (не CC0), GDQuest-арт (NC), бесплатные Tripo/Suno/ElevenLabs.

## Навыки

В `.claude/skills/` — 22 навыка (Godot 4.7, ощущение удара, камера, ввод, левел-дизайн, диалоги, сохранения, ИИ врагов,
машины состояний, компоненты, «допрос перед кодом»). Источники и лицензии — `.claude/skills/README.md`.

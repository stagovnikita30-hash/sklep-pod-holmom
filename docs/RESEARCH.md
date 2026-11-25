# Исследование 23.11.2026: как делают игры с ИИ и что берём

Три исследователя прошли GitHub, статьи, разборы и форумы. Сам проверил в браузере: пакет навыков, сервер управления Godot,
анимации KayKit. Reddit и YouTube инструментам не открылись — их выводы не учтены. Данные GitHub (звёзды, даты) — на 23.11.2026.
Вердикт: **БЕРЁМ** / **ЧАСТИ** / **НЕТ**.

## 1. Как работают сильные вайб-кодеры

- **Caleb Leak, «dog game»** (Godot 4.6 + Claude Code, 02.2026) — https://calebleak.com/posts/dog-game — **БЕРЁМ идеи**.
  Godot выбран потому, что Claude правит текстовые `.tscn`. Свои инструменты: снимки экрана, сценарий нажатий по времени
  со снимком после шага (Claude как тестировщик), линтер `.tscn`, линтер шейдеров, помощник для действий ввода в `project.godot`,
  список минимальных требований и проверка «можно ли выиграть» в CLAUDE.md. Очищал память Claude, когда та «залипала» на стиле.
- **vivecuervo7, «Claude Code as a Godot Editor»** (03.2026) — https://vivecuervo7.github.io/dev-blog/p/claude-code-godot — **БЕРЁМ идеи**.
  Шаги теста — маленькие GDScript-файлы по списку JSON, журнал JSONL и снимок на шаг; сетка-оверлей, чтобы говорить координатами;
  очередь команд через файлы (`.cmd-queue` → `.cmd-result`) — управлять запущенной игрой без MCP.
- **abagames, dev.to** (03.2026) — https://dev.to/abagames/godot-is-well-suited-for-game-development-with-ai-coding-agents-2lcm — **БЕРЁМ**.
  Баг столкновений, не решавшийся словами, решился с первого раза, когда включили отрисовку коллизий и дали снимок.
  Тесты без окна проходили, а баги оставались.
- **Godogen** (7,4k★, MIT) — https://github.com/htdt/godogen — **ЧАСТИ**. Уроки из обсуждения на HN: узлы пропадают при сохранении
  без `owner`; `@onready` и сигналы не работают в сценах, собранных скриптом; отдельный «судья» Gemini Flash смотрел только снимки.
  Навык `asset-gen` — **НЕТ** (нужен ключ OpenAI).
- **HN «Claude Tips for 3D Work»** — https://news.ycombinator.com/item?id=47365299 — **как предупреждения**. Пространственное мышление
  у ИИ слабое, Claude бывает уверен, что снимок верный, когда нет. Петля снимков дорогая. Claude перегружает сцены декором.
- **Vibe Jam 2026** — https://vibejam.com/2026/ — список победителей не подтверждён. По Wccftech (07.2026): игра про капибару,
  Claude Code, ~2 недели, 2–3 параллельные сессии по зонам кода, свежая сессия на фичу, 3D-карту делали руками.
- **Claude Code Game Studios** (40,6k★, MIT) — https://github.com/Donchitos/Claude-Code-Game-Studios — **ЧАСТИ**.
  Их же замер: сборка с 30 документами заняла последнее место, с одним — выше. Берём идею правил по папкам и «вертикального среза»
  (3–5 минут отполированной игры). Всю «студию» из 49 агентов и 75 навыков — **НЕТ**.
- **howdoiuseai, 3D без развала** (08.2026) — https://www.howdoiuseai.com/blog/2026-08-14-how-to-vibe-code-a-3d-game-that-doesn-t-fall-apart —
  **БЕРЁМ**: полное описание системы заранее, одна механика до конца, частые коммиты.
- 2025: datadeer (RTS на Godot — бросил, потому что перестал понимать свой код → записывать решения), mrphilgames (откат и новый
  запрос вместо латания), liminalwarmth (команда «оценить работу» + субагент-ревьюер) — **ЧАСТИ**.

## 2. Навыки (skills) для Claude Code

- **awesome-gamedev-agent-skills** (10,3k★, Apache-2.0, сверены с Godot 4.7.2) — https://github.com/gamedev-skills/awesome-gamedev-agent-skills —
  **БЕРЁМ 19 навыков**: Godot-пакет (gdscript, 3d-essentials, animation, physics, nodes-scenes, resources, shaders, signals-groups,
  ui-control, audio, export, headless-testing) и game-feel, camera-systems, input-systems, level-design, dialogue-systems, save-systems, game-ai.
  Роутер — **НЕТ** (у нас один движок).
- **godotprompter** (983★, MIT) — https://github.com/jame581/godotprompter — **БЕРЁМ 3**: godot-grill (допрос перед кодом,
  не больше 4 вопросов за раунд, с рекомендуемым ответом), state-machine, component-system (хитбоксы/здоровье).
- **gd-agentic-skills** (LGPL-3.0) — https://github.com/thedivergentai/gd-agentic-skills — только почитать godot-combat-system.
- **НЕТ**: Godot-Claude-Skills (устарел, нужен свой форк Godot), godot-agent-kit (только WSL; но идея «слепого тестера» — берём),
  claude-code-game-development, claude-game-playtest-skills, agent-skill-godot, godot_claude_skill (нет лицензии).
- Захват цели (lock-on) не описан ни в одном навыке — спецификацию пишем сами.

## 3. Серверы управления Godot (MCP)

- **hi-godot/godot-ai** (3,6k★, MIT, релиз 4.4.2 от 16.11.2026) — https://github.com/hi-godot/godot-ai — **БЕРЁМ (после OK капитана)**.
  Godot 4.7+, Windows. Запуск игры, снимки (редактор, камера, игра), клавиши/мышь/геймпад, последовательность ввода по кадрам,
  пауза и шаг кадра, ошибки. Нужен `uv`; порты 8000 и 9500 (8000 занят Unreal MCP — не запускать вместе).
- **tomyud1/godot-mcp** (454★, MIT) — https://github.com/tomyud1/godot-mcp — запасной.
- **beckett-godot-mcp** — Lite бесплатно, ввод и запись/повтор — $15 — **ЧАСТИ**.
- **НЕТ**: Coding-Solo/godot-mcp (заброшен с 04.2026, нет снимков и ввода), godot-mcp-pro ($15), GDAI MCP (нет лицензии).
- MCP — вспомогательный. Основная проверка — свои инструменты (они повторяемы).

## 4. Проверка 3D-игры, которую пишет ИИ

- Тесты: свой `tests/test_runner.gd` (GUT 9.7 и gdUnit4 6.2 живы и поддерживают 4.7, но второй фреймворк не нужен).
- `--headless` снимков не делает. Снимки — в окне. Movie Maker: `--write-movie out.png --fixed-fps 30 --quit-after N` — кадры подряд.
- Запись/повтор ввода в Godot встроенной нет — свой сценарий нажатий по кадрам (seed + ввод по физическим кадрам).
- Линт: gdtoolkit (`gdlint`) — по желанию; линтер `.tscn` — свой или скрипт из навыка (с разрешения капитана).
- «Судья» Gemini, видящий только снимки и эталон, + свежий субагент «слепой тестер» (только снимки и ввод).

## 5. Godot-техника для жанра

**Шаблоны и демо (учимся, код берём частями):**
- Cat's Modular Souls-like Template (435★, Unlicense + CC0) — https://github.com/catprisbrey/Cats-Godot4-Modular-Souls-like-Template —
  **ЧАСТИ**: корневое движение, парирование, перекат, лестницы, рычаги, враги с поиском пути. Проверить на 4.7.
- Snaiel Godot4ThirdPersonCombatPrototype (245★, MIT, 4.3) — https://github.com/Snaiel/Godot4ThirdPersonCombatPrototype —
  **ЧАСТИ**: захват цели с орбитой и ограничением угла, блок/парирование, шкала равновесия с добиванием, полупрозрачность героя,
  закрывающего камеру. Модели и анимации там из Mixamo — **не берём**.
- Prashanna135 Souls-Like-Controller (проверен на 4.7, лицензия спорная) — только читать.
- GDQuest 3D third-person controller (код MIT, арт CC-BY-NC-SA) — https://github.com/gdquest-demos/godot-4-3d-third-person-controller — код камеры и движения.
- Godot TPS demo — https://github.com/godotengine/tps-demo — прицел из-за плеча (лук), свет.
- Kenney Starter Kit 3D Platformer (MIT + CC0) — https://github.com/KenneyNL/Starter-Kit-3D-Platformer — **БЕРЁМ** как чистый скелет.
- teitasan climbing_physics_prototype (MIT) — https://github.com/teitasan/climbing_physics_prototype — логика уступов.

**Аддоны:**
- Dialogue Manager 4.2 (4k★, MIT, под 4.7, GDScript) — https://github.com/nathanhoad/godot_dialogue_manager — **БЕРЁМ на этапе 4**
  (если организаторы разрешат MIT-код; иначе свои `dialogue.gd`/`dialogue_queue.gd`/`speaker_portrait.gd`). Dialogic 2 — **НЕТ** (всё ещё альфа).
- Beehave (MIT, GDScript, 4.7) — только если ИИ врагов разрастётся. LimboAI — C++ (DLL) — **ЧАСТИ**.
- Terrain3D 1.1 (MIT, C++ DLL, 4.5–4.8) — https://github.com/TokisanGames/Terrain3D — пробный запуск; если DLL блокируется — рельеф из Blender.
- Phantom Camera 0.12 — переписан 6 дней назад, **позже**. Камеру пишем сами (SpringArm3D, режимы «обзор» и «захват»).
- Sky3D — **НЕТ** (звёздным картам нужна ссылка на автора) — своё небо.
- ProtonScatter, Spatial Gardener — **НЕТ** (медленно / ломается на 4.6) — своя расстановка травы через MultiMesh.
- Вода — свой шейдер (Waterways требует .NET). Квесты/инвентарь — свои (аддоны избыточны).
- Jolt — встроен и по умолчанию с 4.6 — **БЕРЁМ**. NobodyWho (локальная LLM) — **НЕТ**.
- Новое в 4.7: `Tween.tween_await()`, отдельный редактор MeshLibrary для GridMap, привязка Path3D к коллайдерам.

## 6. Боёвка: цифры (стартовые, тюним в игре)

Источники: Sakurai (стоп-кадр), Eiserloh GDC 2016 (тряска «травма²»), «Juice it or lose it», вики Dark Souls (перекат),
Sekiro (отражение), Smash (буфер), разбор врагов Dark Souls 3 (замах ≥ 340 мс), DOOM 2016 (жетоны атак), разборы захвата цели
в 3D-приключениях, Witchfire и Insomniac GDC 2013 (помощь прицеливанию).
- Стоп-кадр 50–80 мс лёгкий, 100–170 мс сильный. Тряска: травма 0..1, спад за 0,5–1 с, сдвиг = травма², поворот ≤ 2–3°.
- Перекат: неуязвимость 300–450 мс со 2-го кадра. Парирование: окно 150–250 мс, при частом нажатии — 7 кадров.
- Буфер ввода 150 мс, побеждает последнее нажатие. Отмена в следующий удар — последние 30–40 % восстановления.
- Враг: замах ≥ 340 мс (босс ≥ 600 мс), восстановление 0,6–1,2 с. Жетоны: 1 ближний + 2 дальних, остальные кружат на 5–8 м.
- Равновесие: 3 лёгких или 1 сильный удар, сброс через 2 с. Отброс 2–4 м/с, потеря управления 0,2 с.
- Захват цели: 15 м, конус 60°; срыв дальше 20 м или 1 с без видимости. Лук: замедление прицела у цели (3° → 1°, до 40 %).

## 7. Мир и подземелья

- Правило треугольников и «гравитация» ориентиров (CEDEC 2017, перевод: https://gist.github.com/idbrii/e39fe96279aa1670319bfa521d907399).
- «Мультипликативный геймплей» и «химия» стихий (GDC 2017).
- Witcher 3: что-то интересное каждые 40 с пути → у нас точка интереса каждые 150–250 м.
- GMTK Boss Keys: малые ключи, ключ босса, предмет подземелья, ключей ≥ замков, короткий путь назад — https://www.boristhebrave.com/2021/02/27/lock-and-key-dungeons
- A Short Hike: одна видимая цель, таблички, мелкие находки у троп.
- Черновик уровней: GridMap для подземелий, CSG + скрипты-сборщики для мира. Cyclops и func_godot (TrenchBroom) — для ручной правки, нам не нужны.
- Дальность: трава 30–50 м, мелочь 60–80 м, дома дальше 150 м — упрощённые; туман как край мира.

## 8. Арт, анимация, эффекты, звук

**Видеокарта:** RTX 4060 Laptop, 8 ГБ, драйвер 621.24 (CUDA больше не ограничение — ограничение память).

**Генерация 3D:**
- Hunyuan3D-2 mini/mv (локально, 5–6 ГБ) — наш конвейер, годится для форм. Hunyuan 2.1 (29 ГБ), TRELLIS.2 (24 ГБ), Pixal3D, HY-Motion — **НЕТ** (память).
- Meshy free — CC BY (нужна ссылка) — **НЕТ** под правила джема. Tripo free — некоммерческая — **НЕТ**. Rodin — условия не ясны.
- Stable Fast 3D (6–7 ГБ, лицензия Stability Community) — запасной.
- Вывод: ни один генератор не даёт готовую игровую модель — ИИ даёт форму, дальше чистка и покраска в Blender.

**Blender:** MCP for Blender (35k★, MIT; отключать телеметрию `DISABLE_TELEMETRY=true`), официальный Blender MCP (уже в сессии),
Ucupaint 3.0 и Paint System 2.1 (рисованные текстуры), встроенные Decimate/QuadriFlow/Rigify.

**Анимации (CC0):**
- Quaternius UAL1 — уже в проекте (43 клипа: перекат, удар мечом, толкание, взаимодействие, попадание, смерть, магия, прыжок, плавание).
- Quaternius UAL2 (130+ клипов, комбо 3–4 удара; бесплатно 60–70 %) — https://quaternius.com/packs/universalanimationlibrary2.html
- KayKit Character Animations 1.1 (161 клип: одно-/двуручный бой, блок, уклонения, лук, магия; CC0) — https://kaylousberg.itch.io/kaykit-character-animations
- Захват, бросок, оглушение после парирования — готовых нет, анимируем сами.
- Mixamo — **НЕТ** (не CC0). Cascadeur free — некоммерческий. Rokoko Vision — 30 с в месяц бесплатно.
- Перенос в Godot: BoneMap → SkeletonProfileHumanoid при импорте; запасной — наш `AnimLib`.

**Паки (CC0, выбирать глазами в сцене-образце):**
- Quaternius: Stylized Nature MegaKit, Medieval Village MegaKit, Fantasy Props MegaKit, Modular Character Outfits – Fantasy — https://quaternius.com
- KayKit: Adventurers, Dungeon Remastered, Forest Nature — https://kaylousberg.itch.io/
- Kenney Fantasy Town Kit (плоские цвета). Classic64 (текстуры камня и земли).
- Quaternius Bestiary — лицензия QAL, не CC0 — **НЕТ** под правила джема.
- Честно: готовые паки по детализации не дотянут до фанатских ремейков на Unreal; свет, трава и туман — дотянут.

**Шейдеры и эффекты:** eldskald cel shader (MIT), godot-n64-shader-demo и Ultimate Retro Shader Collection (MIT — для ретро-вида, нам
скорее нет), Binbun Hit FX (CC0), трава Binbun (CC0), REEBOO slash (MIT, проверить), разбор GDQuest «juicy attack».
Удар-дуга: сетка-дуга + бегущий градиент + шумовое растворение + короткий стоп-кадр и искры.

**Звук:** Kenney и Freesound CC0 (уже используются), jsfxr для интерфейса, ACE-Step 1.5 (MIT, < 4 ГБ) для музыки локально.
ElevenLabs free, Suno free, Udio — **НЕТ**.

**Референсы:** BeeRef (бесплатно, GPL) вместо PureRef; на каждого персонажа — лист «спереди/сбоку/сзади»; арт-библия:
палитра, бюджеты полигонов, размеры текстур, 3 эталонных снимка на класс объектов.

## 9. Ловушки

- Слишком много навыков сразу — раздувание контекста. Документы до играбельной игры — пустая трата.
- Сцены, собранные скриптом: `owner`; `@onready` и сигналы при сборке не работают.
- Ручные правки `.tscn`: дубли id, битые uid. Перевыгрузка `.glb` из Blender ломает унаследованные сцены.
- Не верить словам Claude про снимок — проверять координатами, отладочной отрисовкой.
- Камера с `lerp(…, 0.1)` на кадр ведёт себя по-разному при разном FPS.
- Лицензии: Meshy free (CC BY), Bestiary (QAL), GDQuest-арт (NC), Vefects (противоречит сама себе), «CC-BY» на Sketchfab
  с перезалитыми моделями из чужих игр.
- Smart App Control проверяет и `.pyd`/DLL Python-инструментов.

## 10. Обновление 25.11: готовый бой с GitHub

- **KayKit Adventurers 1.0 и Skeletons 1.0** (CC0, официальный GitHub KayKit-Game-Assets, ссылки из Godot Asset Library №2129 и №2566) —
  **ВЗЯЛИ**: в каждой модели 76–95 клипов (взмахи, выпад, рубка, круговой удар, блок, отпрыжки в 4 стороны, стрейф, ранение, смерть, бросок, заклинания).
- **catprisbrey Cats-Godot4-Modular-Souls-like-Template** (Unlicense, 435★) — **НЕ ВЗЯЛИ**: 121 клип, но в исходном .blend 212 следов
  Mixamo-скелета и клип «mixamo_com» в библиотеке. Код можно читать, ассеты — нет.
- Замеры пиков взмаха в клипах KayKit: горизонтальный 0,27 с, диагональный 0,40, рубящий 0,60, выпад 0,40, вращение 0,7–1,3.

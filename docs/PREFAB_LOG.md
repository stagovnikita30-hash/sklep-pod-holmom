# Реестр заготовок (п. 8.1 Положения)

Положение разрешает заготовки участников, если они составляют не больше 50% продукта
и каждая перечислена. До джема готовится только каркас; всё, что игрок видит и запоминает
(комнаты, сюжет, арт, звук, меню, «Кодекс слов»), создаётся за 48 часов джема.

Правила джема разрешают ИИ-инструменты без ограничений (п. 2.3 Правил). Основа написана
с помощью Claude Code (Anthropic) по ТЗ команды; это указано в каждой строке.

| Файл / папка | Назначение | Дата | Инструменты |
|---|---|---|---|
| `src/rules/*` | движок правил: доска, эффекты, реакции, бросок, цена/сложность, тлеющие слова, ход врагов | 2026-11-11 | Godot 4.7.2, Claude Code |
| `src/ai/*`, `src/autoload/ai_service.gd` | ИИ-модуль: Gemini, OpenAI-совместимый сервер, проверка JSON, офлайн-разбор | 2026-11-11 | Godot 4.7.2, Claude Code |
| `src/autoload/config.gd`, `content.gd`, `audio.gd` | загрузка настроек, данных, звуковой менеджер | 2026-11-11 | Claude Code |
| `src/view/*` | каркас стола: тайлы, фишки-пешки из примитивов, кубик, свечи (серые примитивы) | 2026-11-11 | Claude Code |
| `src/ui/*` | каркас интерфейса: панели, ввод, карточка, настройки ИИ | 2026-11-11 | Claude Code |
| `src/game/*` | цикл хода | 2026-11-11 | Claude Code |
| `tests/*`, `tools/*` | тесты правил, скрипты проверки и сборки | 2026-11-11 | Claude Code |
| `data/rooms/sandbox.json` | тестовая комната-песочница (в финальную игру не идёт) | 2026-11-11 | вручную |
| `data/enemies.json`, `data/props.json` | 3 тестовых врага и 4 предмета для проверки механик | 2026-11-11 | вручную |
| `data/lexicon.json`, `data/narration.json`, `data/prompts/*` | словарь корней, шаблоны рассказа, системный промпт | 2026-11-11 | Claude Code |
| `tests/ai_eval.*`, `tests/ai_spells.txt` | прогон 50 пробных заклинаний через ИИ (этап M1) | 2026-11-12 | Claude Code |
| `tools/standee_gen.*` | конвейер стэнди: картинка Gemini → вырезка фона → PNG | 2026-11-12 | Claude Code |
| `tools/screenshots.*` | повторяемые скриншоты для описания | 2026-11-12 | Claude Code |
| `data/rooms/rehearsal.json`, враг `cultist` | репетиция M3: комната только из данных (в забег не идёт) | 2026-11-12 | вручную |
| `art/standees/_test_apprentice.png` | пробная фигурка, нарисованная кодом (проверка конвейера) | 2026-11-12 | Godot, Claude Code |
| `docs/submission/*` | шаблоны пакета сдачи (без содержания) | 2026-11-12 | Claude Code |

## Полная версия до джема (12 ноября 2026)

По решению капитана до джема сделана не только основа, а вся игра целиком. Это больше, чем планировало ТЗ,
и это **риск по правилу 50%** (п. 8.1 Положения): см. [JAM_DAY.md](JAM_DAY.md), раздел «Важно про правило 50%».

| Файл / папка | Назначение | Дата | Инструменты |
|---|---|---|---|
| `src/view/mini_view.gd` | объёмные фигурки из частей с суставами и процедурная анимация (ученик, гоблин, огр, скелет, культист, клякса, Эхо), предметы | 2026-11-12 | Godot, Claude Code |
| `src/view/dice_view.gd` | кубик d20 с числами на гранях, ложится выпавшей гранью к игроку | 2026-11-12 | Claude Code |
| `src/view/table_view.gd`, `board_view.gd` | поле 9×7, сгусток и искры заклинаний, пламя, тряска камеры, подсветка клетки | 2026-11-12 | Claude Code |
| `src/ui/screens.gd`, `src/ui/hud.gd` | главное меню, «Как играть», «Кодекс слов», пауза, переходы, финал; подсказки при наведении, примеры заклинаний, совет Мастера | 2026-11-12 | Claude Code |
| `src/game/main.gd`, `encounter.gd` | забег из комнат, перенос здоровья и слов, статистика, финал с хроникой от ИИ | 2026-11-12 | Claude Code |
| `src/rules/*` (дополнения) | иммунитеты, посмертные эффекты, пожиратель слов, туман, поле по размеру комнаты | 2026-11-12 | Claude Code |
| `data/rooms/r1…r5`, `data/enemies.json`, `data/props.json` | пять комнат забега с обучением и боссом, враги «Чернильная клякса» и «Эхо Наставника», предмет «Жаровня» | 2026-11-12 | Claude Code |
| `data/narration.json`, `data/prompts/*` | сюжет, финал, шаблоны хроники, промпт эпилога | 2026-11-12 | Claude Code |
| `audio/sfx/*`, `audio/music/*`, `tools/gen_audio.py` | 33 звука и 2 музыкальные петли, синтезированы кодом | 2026-11-12 | Python, Claude Code |
| `art/fonts/main.ttf` | шрифт Alegreya (сторонний, SIL OFL) | 2026-11-12 | — |
| `tests/balance_sim.*` | бот для проверки баланса комнат | 2026-11-12 | Claude Code |
| `docs/JAM_DAY.md` | шпаргалка на день джема | 2026-11-12 | Claude Code |

## Создано на джеме (заполняется 3–5 декабря 2026)

| Файл / папка | Что | Кто | Инструменты |
|---|---|---|---|
| | | | |

| `src/view/table_view.gd` (дополнение) | объёмная дымка, искры над свечами, пылинки в воздухе, цветокоррекция | 2026-11-12 | Claude Code |
| `src/ui/hud.gd` (дополнение) | крупное имя заклинания от ИИ с пометкой за находчивость | 2026-11-12 | Claude Code |
| `audio/sfx/surface_*`, `status`, `splash_*`, `audio/music/ambient`, `tools/gen_audio.py` (extras) | звуки поверхностей и статусов, перезвон «вау», фон подвала; синтез кодом | 2026-11-12 | Python, Claude Code |
| `src/ai/ai_provider.gd` (дополнение) | параллельный повторный запрос при зависании (`post_json_hedged`), короче реплики в промпте | 2026-11-12 | Claude Code |
| `src/autoload/ai_service.gd`, `src/ai/provider_openai.gd` (дополнение) | гонка Gemini и запасного сервера, несколько ключей | 2026-11-12 | Claude Code |
| `src/autoload/ai_service.gd`, `config.gd` (дополнение) | цепочка нескольких запасных серверов с очерёдностью и «мягким» отказом | 2026-11-12 | Claude Code |
| `src/rules/effects_ext.gd`, `effects.gd`, `enemy_ai.gd`, `board_state.gd`, `entity_state.gd`, `encounter.gd` (дополнение) | помощники ученика (призыв, нежить из павших, тучи, тотем), стены, предметы из воздуха, телекинез, яд и кровотечение, реакции земля/ветер/природа/лава, лианы, грязь, ядовитый газ | 2026-11-13 | Claude Code |
| `data/summons.json`, `data/props.json` (дополнение) | 11 помощников; шкаф, ящик, статуя, три вида стен | 2026-11-13 | Claude Code |
| `src/ai/spell_schema.gd`, `spell_prompt.gd`, `offline_interpreter.gd`, `data/lexicon.json`, `data/prompts/*` (дополнение) | новые типы эффектов, правило «перенос/лечение/щит без урона», легендарные заклинания на 20, много синонимов, комбинации стихий | 2026-11-13 | Claude Code |
| `src/view/mini_extra.gd`, `mini_view.gd`, `table_view.gd`, `board_view.gd` (дополнение) | модели помощников и предметов, полёт брошенных вещей, молнии туч, кровь, ошмётки, новые поверхности, тема освещения комнаты, камера под размер поля | 2026-11-13 | Claude Code |
| `data/rooms/r_*.json`, `data/enemies.json` (дополнение) | поле 11×8; комнаты «Гномья шахта», «Библиотека-лабиринт», «Грибной грот», «Огненная кузня», «Склеп без света»; враги гном, бык-мужик, лавовый слизень, грибной шаман, тёмный рыцарь; реплики врагов | 2026-11-13 | Claude Code |
| `src/autoload/voice.gd`, `stt.gd`, `tools/gen_voices.py`, `audio/voice/*` | озвучка: запись реплик голосом Windows (Irina) с переодеванием по высоте, голос колдуна на лету (Gemini TTS или Windows), голосовой ввод (Groq/Cloudflare Whisper, Gemini) | 2026-11-13 | Claude Code |
| `src/rules/speech.gd`, `tools/gen_cries.py`, `tools/winrt_say.ps1`, `audio/sfx/cry_*`, `audio/sfx/fizzle.wav`, `audio/voice/*` (перезапись) | этап A: правила речи (мёртвые и немые молчат, реакции только на случившееся, формула колдуна без кодов клеток), голоса Pavel/Irina по характерам без писка, невербальные звуки существ, пояснение дикой магии | 2026-11-13 | Claude Code |
| `tools/gen_audio.py` (extras2), `audio/sfx/*` (новые) | звуки призыва, стен, бросков, крови, легенды, новых поверхностей | 2026-11-13 | Claude Code |
| `tests/probe.*`, `tests/voice_probe.*`, `data/rooms/probe_room.json`, `gallery.json` | пробник офлайн-разбора, проверка озвучки/распознавания, галерея моделей | 2026-11-13 | Claude Code |
| `src/view/table_view.gd`, `mini_extra.gd`, `mini_view.gd` (дополнение от 13.11, вечер) | разовая туча-кучевое облако с молнией/дождём/градом/пеплом, предметы из воздуха картинкой-эмодзи вместо шарика, телепорт с кольцом и колонной света без «выстрела», модель и реплики Альтушки | 2026-11-13 | Claude Code |
| `art/concepts/*`, `art/models/*.glb` | картинки персонажей от капитана и 3D-модели из них (Hunyuan3D-2 на ПК капитана, без текстурного модуля из-за Smart App Control: цвет — проекция картинки), скелет и веса (Blender 4.5, `rig_character_glb.py`) | 2026-11-13 | картинки — капитан (ИИ-генерация), модели и скелет — Claude Code по пайплайну капитана |
| `src/view/mini_view.gd` (скелетная анимация), `src/game/*`, `src/rules/*` (боссы, ходьба, стены карты) | процедурная анимация костей (шаг, замах, плетение), умения боссов, ходьба по карте, камера за учеником | 2026-11-13 | Claude Code |
| `art/anim/UAL1_Standard.glb` (готовый набор, CC0) | клипы движений Quaternius: стойка, шаг, удары, выстрел, колдовство, попадание, смерть, прыжок — переносятся на скелеты моделей во время игры | 2026-11-13 | Quaternius (готовое); перенос — Claude Code |
| `src/view/anim_lib.gd`, `src/view/mini_view.gd` (дополнение) | перенос клипов на наши скелеты (повороты в мировых осях, сведение поз покоя, зеркальный клип для левой руки), стопы на пол, предмет в руке ровно, спокойная стойка без «рвущихся» юбок | 2026-11-13 | Claude Code |
| `art/views/*.jpg`, `art/refs/*` | листы с четырёх сторон от Gemini по картинкам капитана | 2026-11-13 | Gemini по заданию; отбор — Claude Code |
| `art/models/{student,altushka,golem,cultist,skeleton_archer,ice_mage}.glb` | новые модели из листов: форма Hunyuan3D-2, раскраска со всех сторон, скелет с костью предмета в руке | 2026-11-13 | Claude Code по пайплайну капитана |
| `tools/gen_maps.py`, `data/rooms/*.json` (перерисовка) | 11 уровней длиннее (до 24×24) и с развилками: кольцевые обходы, боковые пещеры | 2026-11-13 | Claude Code |
| `art/models/{dark_knight,witch,skeleton_mage,goblin,ogre,archbishop_mind,archbishop_hand}.glb`, `art/views/*` | ещё семь моделей из листов Gemini; риггер: предмет по срезам в двух осях, подол за тазом; посох на земле, лук из примитивов у лучника | 2026-11-13 | Claude Code по пайплайну капитана, листы — Gemini |
| `art/models/{skeleton,knight,gnome,bull,mushroom,imp,echo,beast,wyrm}.glb`, перекраска всех моделей | ещё 9 персонажей из листов ChatGPT; заливка текстуры без белых полос; риггер — T-поза по углу руки | 2026-11-14 | Claude Code по пайплайну капитана, листы — ChatGPT |
| `art/models/goblin.glb`, `art/views/goblin.jpg` | новый лист гоблина (меч ровно в руке, без щита) и модель по нему | 2026-11-14 | Claude Code по пайплайну капитана, лист — ChatGPT |
| `src/view/spell_fx.gd`, трясина (`bog`) в правилах и на поле | снаряды стихий (каменная пушка, пламенное копьё, ледяной шип, кольца воды и ветра, молния) и трясина 3×3 — по образцу картинок капитана, свой код | 2026-11-14 | Claude Code, Godot |
| `tools/gen_levels.py`, `tools/gen_dread.py`, туман и останки в `board_view.gd`, слой жути в `tools/gen_music.py` | длинные уровни, тьма пещеры, пламя факелов, останки, страшные звуки и музыка по глубине — свой код, звуки синтезированы | 2026-11-14 | Claude Code, Godot, Python |
| `src/view/spell_fx.gd` (круги, залпы, вид от ИИ), `visual` в `spell_schema.gd`, залпы в `spell_resolver.gd` и `offline_interpreter.gd` | магические круги, выстрел в каждую цель, залпы, снаряды из деталей по описанию ИИ — свой код | 2026-11-14 | Claude Code, Godot |

## Переработка в экшен-приключение (до джема, с 23.11.2026)

С 23.11.2026 игра переписывается в 3D экшен-приключение (ветка `adventure`, папка `C:\GD\adventure`).
Старая пошаговая версия сохранена меткой `turnbased-final`. Всё ниже сделано до джема и честно считается заготовкой.

| Файл / папка | Назначение | Дата | Инструменты |
|---|---|---|---|
| вся папка | удалён код пошаговой игры (ИИ-разбор, поле, ход, кубик, старые экраны), оставлены меню, настройки, сохранения, звук, катсцены, окно говорящего, «чёрный ящик» | 2026-11-23 | Claude Code |
| `src/game/main.gd`, `src/world/arena_stub.gd` | новая точка входа: меню, пауза, настройки; серая арена-заготовка | 2026-11-23 | Claude Code |
| `src/autoload/content.gd`, `data/*.json` | загрузка данных новой игры, место под секретные слова (переименование врага или предмета) | 2026-11-23 | Claude Code |
| `tests/test_runner.gd` | новые тесты: данные, секретные слова, очередь реплик, звук, «чёрный ящик» | 2026-11-23 | Claude Code |
| `.claude/skills/*` | инструкции для Claude Code (в игру не входят): навыки из awesome-gamedev-agent-skills (Apache-2.0) и godotprompter (MIT) | 2026-11-23 | готовое, отбор — Claude Code |
| `CLAUDE.md`, `docs/PLAN.md`, `docs/RESEARCH.md`, `docs/HANDOFF.md` | правила, план этапов, исследование, передача дел | 2026-11-23 | Claude Code |
| `src/player/*` (герой, камера, захват цели, правила движения, буфер нажатий), `src/core/input_setup.gd`, `data/player.json` | герой этапа 1: ходьба, бег, спринт, перекат с неуязвимостью, автопрыжок с края, камера от третьего лица, захват и смена цели | 2026-11-23 | Claude Code |
| `src/view/anim_baker.gd`, `src/view/actor_view.gd` | запекание клипов Quaternius UAL1 (CC0) на скелет наших моделей, показ модели | 2026-11-23 | Claude Code |
| `src/world/test_arena.gd`, `terrain_gen.gd`, `training_dummy.gd`, `art/shaders/{terrain,grass,water}.gdshader` | тестовая арена и образец вида: рельеф, трава с ветром, вода, деревья-заглушки, ориентир, уступы, манекены | 2026-11-23 | Claude Code |
| `src/game/scenario_runner.gd`, `tests/scenarios/*.json`, `tools/scenarios.bat`, `src/ui/play_hud.gd` | сценарии нажатий со снимками и журналом, метка захвата цели | 2026-11-23 | Claude Code |
| `data/combat.json`, `src/combat/*` (правила боя, очередь атак), `src/core/fx.gd` (стоп-кадр, тряска, искры) | бой этапа 2: удары, связки, щит, парирование, контратака, захват и бросок, отклик | 2026-11-23 | Claude Code |
| `src/player/player.gd` (дополнение), `src/view/gear.gd` | бой героя, меч и щит из примитивов | 2026-11-23 | Claude Code |
| `src/enemies/enemy.gd`, `arrow.gd`, `src/world/test_arena.gd` (лагерь), `src/ui/play_hud.gd` (здоровье) | враги-рубаки и лучник, стрелы, лагерь, возрождение, интерфейс здоровья | 2026-11-23 | Claude Code |
| `tests/scenarios/{combat,ranged_death,brawl}.json`, `tools/clip_probe.gd` | сценарии боя, замер махов в клипах | 2026-11-23 | Claude Code |
| `assets/kaykit/*` | готовые модели и анимации KayKit (CC0, Kay Lousberg, GitHub) — герой, враги, манекены | 2026-11-25 | готовое (CC0), отбор — Claude Code |
| `assets/kaykit/dungeon/*` | готовый набор подземелья KayKit Dungeon Remastered 1.0 (CC0, GitHub) — стены, двери, сундуки, бочки, факелы, ключ | 2026-11-25 | готовое (CC0), отбор — Claude Code |
| `data/spells.json`, `src/magic/*` | магия этапа 3: огонь, ветер, оберег, лечение, мана | 2026-11-25 | Claude Code |
| `src/world/interact/*`, `src/world/puzzle_yard.gd`, `src/core/game_state.gd`, `src/combat/sight.gd` | предметы мира (сундук, дверь, решётка, рычаг, ящик, плита, факел, бочка, табличка), двор головоломок, флаги и ключи, прямая видимость ударов | 2026-11-25 | Claude Code |
| `src/ui/play_hud.gd`, `src/core/fx.gd`, `src/player/player.gd`, `enemy.gd`, `terrain_gen.gd` (дополнения), `tests/scenarios/{magic,show_magic,show_yard}.json` | мана, слоты заклинаний, подсказка действия, окно таблички; эффекты магии, искры-чёрточки; сценарии | 2026-11-25 | Claude Code |
| `addons/dialogic/*` | готовый аддон диалогов Dialogic 2.0 alpha 20 (MIT, GitHub) — поставлен и включён, в игре пока не используется | 2026-11-25 | готовое (MIT), по решению капитана |
| `src/view/bone_scale.gd`, `actor_view.gd` (переработан), `src/core/fx.gd` (дуга меча, удар с замедлением), `enemy.gd` (блик перед ударом), `data/combat.json`, `tests/*` (сценарий show_combat) | ощущение удара и парирование по отзыву капитана | 2026-11-25 | Claude Code |
| `src/world/crypt.gd`, `dungeon_rules.gd`, `data/crypt.json`, `src/enemies/boss.gd`, `ring_wave.gd`, `src/world/level.gd`, `src/world/interact/{spike_trap,rest_point,level_exit}.gd` | этап 4: склеп из данных, решатель, босс, ловушки, переходы между уровнями | 2026-11-25 | Claude Code |
| `src/player/camera_rig.gd` (камера у стены), `src/game/scenario_runner.gd` (обзорная камера, флаги), `tools/{contact_sheet.gd,measure_models.gd,gen_*_scenario.py}`, `tests/scenarios/{crypt,boss,show_crypt,world,talk,show_world}.json` | снимки и сценарии склепа, мира, разговоров | 2026-11-26 | Claude Code |
| `src/world/{world,world_terrain,npc}.gd`, `src/world/interact/herb.gd`, `data/{world,quests}.json` | мир: рельеф, река, мост, вход в склеп, деревня, кладбище, лагерь, жители, лунные травы, колокол | 2026-11-26 | Claude Code |
| `src/rules/{dtl,dtl_runner}.gd`, `src/world/dialogue_vars.gd`, `src/ui/dialogue_box.gd`, `dialogue/*.dtl` | разговоры: свой разбор формата Dialogic и своё окно; тексты временные | 2026-11-26 | Claude Code |
| `assets/kaykit/hex/*`, `assets/kaykit/halloween/*` | готовые модели KayKit Medieval Hexagon и Halloween Bits (CC0) — дома, деревья, кладбище | 2026-11-26 | готовое (CC0), отбор — Claude Code |
| `src/game/autoplay.gd`, `tests/autoplay/*.json`, `tools/{gen_autoplay_full.py,autoplay_summary.py,run_full_bots.ps1,shot_quiet.ps1}` | бот-игрок: проходит игру нажатиями, замеры боссов на разных раскладах и уровнях мастерства | 2026-11-26 | Claude Code |
| `src/combat/attack_pick.gd`, `src/rules/trial_rules.gd`, `data/trials.json`, `src/enemies/{enemy,boss}.gd` (дополнения) | боссы: выбор ударов, связки, характер боя, «Испытания» с оценкой и «Кошмаром» | 2026-11-26 | Claude Code |
| `art/shaders/{terrain_pbr,kaykit_stone}.gdshader`, `src/world/{world,crypt}.gd` (вид) | земля из PBR-текстур по маскам, камень на моделях KayKit, потолок и тени в склепе, небо HDR, трава вокруг героя | 2026-11-26 | Claude Code |
| `assets/polyhaven/*` | готовые текстуры и небо Poly Haven (CC0) | 2026-11-26 | готовое (CC0), отбор — Claude Code |
| `art/icon/*`, `tools/make_icon.gd` | значок игры: рендер модели героя KayKit (CC0) на медальоне, .ico для ярлыка и файла игры | 2026-11-26 | Claude Code |
| `data/tips.json`, `src/ui/play_hud.gd` (подсказки, кошелёк, зелья, полосы сценки), `src/player/{camera_rig,lock_rules,player}.gd` (бегство, голем, зелье) | подсказки в нужный момент, камера при бегстве, сценка перед боссом — свой код | 2026-11-27 | Claude Code |
| `src/combat/element_rules.gd`, `src/world/hazard.gd`, `src/enemies/{enemy,arrow,boss}.gd` (дополнения), `data/combat.json` (10 новых типов) | враги Словоплёта на моделях KayKit (CC0) с перекраской: слабости, лужи, заряды магов — свой код и данные | 2026-11-27 | Claude Code |
| `tools/gen_caves.py` → `data/caves.json`, `tools/gen_autoplay_caves.py`, `src/world/crypt.gd` (этажи из данных) | второй этаж «Пещеры под склепом»: карта, головоломки, враги; текстуры Poly Haven (CC0, уже в проекте), музыка fungal — своя (синтез `tools/gen_music.py`) | 2026-11-27 | Claude Code |
| `src/allies/golem.gd`, `src/world/interact/{pickup,chest,breakable}.gd`, `dialogue/{merchant,guard}.dtl`, `data/quests.json` | голем-союзник, монеты, зелья, лавка, награда стражника — свой код и тексты | 2026-11-27 | Claude Code |
| `audio/voice/*`, `data/voices.json`, `tools/gen_voices_adv.py`, `src/core/voice_lines.gd` | озвучка жителей, боссов и выкриков врагов голосами Gemini TTS (записано заранее) и готовые выкрики Словоплёта | 2026-11-27 | Gemini TTS, Claude Code |
| `tools/gen_town.py` → `data/world.json`, `dialogue/{smith_gnome,miller,captain,citizen,trader,woodcutter}.dtl`, `src/world/npc.gd` (маршруты) | город вокруг деревни: площадь, улица к церкви, замок, лесопилка, поля, мельница; мир 300×300 м; ходячие жители — готовые модели KayKit (CC0), свой код и тексты | 2026-11-27 | Claude Code |
| `audio/music/{village.wav,explore.mp3,boss_battle.mp3}` | музыка RandomMind (CC0) вместо своих синтезированных тем: деревня, поля и лес, боссы | 2026-11-27 | готовое (CC0), выбор и подключение — Claude Code |
| `art/characters/custom/*`, `data/characters/profiles.json` (`c_*`), `tools/{rig_custom_chars,gen_custom_profiles,swap_to_custom,fix_custom_tex_import}.py`, `tools/blender/{rig_custom_char,prep_hand_item}.py`, `art/shaders/char_glow.gdshader` | 33 модели капитана на скелете KayKit: автоскелет и веса, оружие, враги/жители/спутники/герой на новых телах, кайма боссов | 2026-12-05 | модели — капитан, скелет и код — Claude Code |
| `art/foliage/*`, `art/shaders/foliage_card.gdshader`, `tools/blender/prep_foliage_sprites.py` | трава из спрайтов капитана (5 видов) — карточки с ветром и приминанием | 2026-12-05 | спрайты — капитан, код — Claude Code |
| `art/custom/*` (50 моделей мира), `src/worldgen/model_fit.gd`, `src/worldgen/{building_kit,nature_kit,bridge_kit,oat_bin,overworld_lab}.gd`, `src/world/world.gd` (замена в деревне), `data/living_world.json` → `models`, `tools/{prep_world_models.py,world_models.json}`, `tools/blender/prep_prop.py` | дома, ориентиры, мосты, деревья, кусты, камни, вывески и предметы капитана в Дальних землях и деревне; столкновения — коробки и призмы, сени с дверью, дым из труб | 2026-12-05 | модели — капитан, код — Claude Code |

# Сторонние материалы и лицензии (п. 2.3–2.5 Правил, п. 8.3 Положения)

Разрешены только: CC0, SIL OFL (шрифты), собственные материалы команды. Генерация ИИ помечается.

| Материал | Автор / источник | Лицензия | Где используется |
|---|---|---|---|
| Godot Engine 4.7.2 | Godot Engine contributors, godotengine.org | MIT | движок |
| Шрифт Alegreya (`art/fonts/main.ttf`) | The Alegreya Project Authors, github.com/huertatipografica/Alegreya, взят из github.com/google/fonts | SIL Open Font License 1.1 (`art/fonts/OFL.txt`) | весь текст игры |
| Звуки и музыка (`audio/`) | синтезированы кодом команды (`tools/gen_audio.py`), сторонних записей нет | своя | вся игра |
| Объёмные фигурки и предметы | собраны кодом команды из примитивов (`src/view/mini_view.gd`), сторонних моделей нет | своя | вся игра |
| `art/standees/_test_apprentice.png` | нарисована кодом команды (`tools/standee_gen --test-figure`) | своя | репетиционный враг «Культист» |

## Переработка в экшен-приключение (с 23.11.2026)

- В новой игре нет ИИ-сервисов и облаков. Раздел «ИИ-сервисы внутри игры» ниже относится к старой пошаговой версии
  (`C:\GD\slovoplet`, метка `turnbased-final`); список пересобирается под новую игру по мере этапов.
- Из этой версии удалены: портреты, листы «со всех сторон», концепты, обложка меню, записанные голоса старых персонажей,
  свой ИИ (Ollama, Qwen).
- Остаются: шрифт Alegreya (OFL), анимации UAL1 (CC0), звуки (CC0 и синтез), модели старых персонажей — временные заглушки, кровь (CC0).
- 05.12.2026: музыка меню «Ashbringer» (CC-BY 4.0) заменена на CC0 — риск снят. Синтезированные звуки цепей, дверей и
  смерти, боевая тема и тема арены заменены готовыми CC0-записями (таблица ниже, «05.12.2026»).
- **Озвучка (27.11.2026):** `audio/voice/v_*.wav` (жители, боссы) и новые выкрики врагов записаны заранее голосами
  Gemini TTS (gemini-2.5-flash/pro-preview-tts, gemini-3.8-flash(-lite)-tts; ключ команды, бесплатный уровень) инструментом
  `tools/gen_voices_adv.py`; во время игры облака нет. Выкрики гоблина, гнома, огра, быка, культиста, тёмного рыцаря,
  ледяной чародейки, грибного шамана, ведьмы — готовые записи Словоплёта (тоже Gemini TTS), только подходящие по сюжету.
  **Риск:** голоса сгенерированы ИИ — вопрос организаторам (`docs/ORGANIZERS_QUESTION.md`); капитан разрешил 27.11.

## KayKit (Kay Lousberg) — с 25.11.2026

| Материал | Автор / источник | Лицензия | Где используется |
|---|---|---|---|
| `assets/kaykit/adventurers` (рыцарь, варвар, маг, плут, оружие, щиты) | Kay Lousberg, github.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0 (коммит 672074b) | **CC0 1.0**, текст в `LICENSE_CC0.txt` рядом | герой, манекены, анимации |
| `assets/kaykit/skeletons` (воин, маг, плут, миньон, оружие) | Kay Lousberg, github.com/KayKit-Game-Assets/KayKit-Character-Pack-Skeletons-1.0 (коммит 15b62b9) | **CC0 1.0**, текст в `LICENSE_CC0.txt` рядом | враги, анимации |
| `assets/kaykit/dungeon` (стены, пол, двери, решётки, сундуки, бочки, ящики, факелы, ключ, флаги, бутылки) | Kay Lousberg, github.com/KayKit-Game-Assets/KayKit-Dungeon-Remastered-1.0 (коммит b0ca9bd) | **CC0 1.0**, текст в `LICENSE_CC0.txt` рядом | двор головоломок, подземелье, предметы |
| `assets/kaykit/hex` (дома, лавка, кузница, таверна, мельница, колодец, забор, бочки, ящики, мешок, ведро, палатка, флаг, деревья, камни; с 27.11 ещё церковь, замок, башни, казармы, стрельбище, лесопилка, водяная мельница, рынки, поля, сцена, стены, мишени, тачка, брёвна; текстура `hexagons_medieval.png`) | Kay Lousberg, github.com/KayKit-Game-Assets/KayKit-Medieval-Hexagon-Pack-1.0 (коммит 84fa4e9; скачан в `C:\GD\_dl\gh\kk_hex`, взяты только .gltf/.bin/.png, без скриптов аддона) | **CC0 1.0**, текст в `LICENSE_CC0.txt` рядом | деревня, лес, лагерь |
| `assets/kaykit/halloween` (арка, ограда, могилы, надгробия, фонари, мёртвые деревья, череп, кости, рёбра, алтарь со свечами, скамья; текстура `halloweenbits_texture.png`) | Kay Lousberg, github.com/KayKit-Game-Assets/KayKit-Halloween-Bits-1.0 (коммит 6dc69bf; скачан в `C:\GD\_dl\gh\kk_hal`, взяты только .gltf/.bin/.png) | **CC0 1.0**, текст в `LICENSE_CC0.txt` рядом | кладбище у склепа, лагерь |
| `assets/polyhaven/*` (текстуры 1k: leafy_grass, forest_ground_04, mossy_rock, cobblestone_floor_04, castle_wall_slates, monastery_stone_floor, dark_rock — цвет, нормали, AO/шероховатость; небо `kloofendal_48d_partly_cloudy_puresky_2k.hdr`) | Poly Haven (polyhaven.com, авторы указаны на страницах ассетов; файлы по адресам из api.polyhaven.com/files), скачаны 26.11.2026 в `C:\GD\_dl\polyhaven` | **CC0 1.0** (polyhaven.com/license: все ассеты сайта — CC0) | земля мира, камень склепа, небо |
| `assets/polyhaven/` — текстуры 1k этапа 6б: rock_face_03, dark_rock_02, brown_mud_rocks_01 (пещеры подземелья и пещеры под склепом), rock_surface (тёсаный камень), rough_wood (дерево крепей, мостков), rust_coarse_01 (железо клеток) — цвет, нормали (GL), AO/шероховатость/металл | Poly Haven (polyhaven.com, авторы — на страницах ассетов; файлы по адресам из api.polyhaven.com/files), скачаны 05.12.2026 | **CC0 1.0** (polyhaven.com/license) | камень и пол подземелий (`art/shaders/cave_pbr.gdshader`), материалы реквизита |
| `assets/polyhaven/models/` — модели 1k (glTF) этапа 6б: wine_barrel_01, wooden_crate_01, wooden_bucket_01, wooden_bookshelf_worn, wooden_lantern_01, rock_moss_set_01, wooden_stool_01, WoodenTable_01 | Poly Haven (polyhaven.com/models, авторы — на страницах ассетов; api.polyhaven.com/files), скачаны 05.12.2026 | **CC0 1.0** | реквизит подземелий (`data/dungeon_props.json`, `src/caves/dungeon_props.gd`) |

Шаблон Cat's Godot4 Souls-Like Template (Unlicense) скачивали для просмотра и **не используем**: происхождение анимаций не доказано
(следы Mixamo в исходнике), в репозиторий игры он не попал.

## Код сторонних авторов в сборке

| Материал | Автор / источник | Лицензия | Где используется |
|---|---|---|---|
| `addons/dialogic` (Dialogic 2.0 alpha 20, коммит e301e1b) | Emilio Coppola и участники, github.com/dialogic-godot/dialogic | **MIT**, текст в `addons/dialogic/LICENSE` | стоит и включён, диалогов в игре на нём пока нет |

**Риск:** вопрос о коде MIT организаторам ещё не задан. Внутри аддона лежат чужие ассеты (`Example Assets`: шрифт Roboto — Apache 2.0,
звуки печати Tim Krief — CC BY-SA 4.0, портреты-примеры) — под правила «CC0, OFL и своё» не подходят; в игре не используются и из сборки исключены (`exclude_filter`); остался значок `next-indicator.png` из самого аддона.

## ИИ-сервисы внутри игры

| Сервис | Для чего | Условия |
|---|---|---|
| Google Gemini API | основной разбор заклинаний и рассказ Мастера | ключ команды; запросы бесплатного уровня Google может использовать для улучшения продуктов |
| Groq (модель gpt-oss-120b) | запасной разбор, если Gemini не ответил | ключи команды, бесплатный уровень (лимит токенов в сутки) |
| Cloudflare Workers AI (Llama 3.3 70B) | второй запасной разбор | токены команды, бесплатный уровень |
| Gemini TTS (gemini-3.1-flash-tts-preview, gemini-3.8-flash-tts) | все записанные реплики в `audio/voice/*`: Ученик, боссы, Эхо, катсцены, враги и помощники (`tools/gen_voices.py`, задача Windows «Slovoplet voices» раз в день). Во время игры голос в облаке не синтезируется | ключ команды, бесплатный уровень. Озвучка сгенерирована ИИ (вопрос организаторам — `docs/ORGANIZERS_QUESTION.md`) |
| Groq Whisper (whisper-large-v3-turbo), Cloudflare Whisper | голосовой ввод: распознавание речи игрока | те же ключи; запись микрофона уходит на распознавание только по нажатию кнопки «Голос» |
| Голоса Windows (OneCore через WinRT: Microsoft Pavel и Irina ru-RU; System.Speech: Irina) | реакции врагов на лету (текст от ИИ, которого нет в записях); старые записи до 20.11 — в `audio/voice_old/` (в сборку не входят) на ПК с русскими голосами | системный компонент Windows |
| Piper (dmitri, denis) | не используется: пробные записи перенесены в `audio/voice_old/piper/` (в сборку не попадают) | — |
| Silero TTS `v5_6_ru` | больше не используется: прежние записи перенесены в `audio/voice_old/silero/` (в сборку не попадают) | CC BY-NC-SA 4.0 — не подходит под правила джема |

Текст заклинания игрока уходит на эти серверы. Личных данных игра не собирает и не сохраняет; без сети работает офлайн-словарь.

## 3D-модели персонажей

| Что | Откуда | Условия |
|---|---|---|
| Картинки персонажей (`art/concepts`) | нарисованы ИИ по заданию капитана | свои |
| Модели `art/models/*.glb` — **удалены 05.12.2026 (этап 9)**, кроме образца `tests/fixtures/student.glb` (в сборку не входит) | Tencent Hunyuan3D-2 (форма) по этим картинкам, локально; скелет и веса — Blender 4.5 | лицензия Hunyuan3D-2 (Tencent Community License) допускает такое использование вне ЕС, Великобритании и Южной Кореи |
| Тела персонажей `art/characters/custom/c_*/` (33 шт., этап 9) | модели капитана из его папки «3 д модельки»: наброски — Claude Code, картинки — Google Gemini и ChatGPT по заданию капитана, 3D — Tencent Hunyuan3D (капитан, ~1,5 дня до 05.12.2026, 90+ моделей); скелет KayKit, веса, упрощение, текстуры — Blender 5.3 (`tools/blender/rig_custom_char.py`) | тот же путь, что у прежних `art/models` (уже были в сборке джема): картинки ИИ — права у пользователя (Google и OpenAI их не заявляют), Hunyuan3D — лицензия Tencent допускает использование вне ЕС, Великобритании и Южной Кореи; в запретном списке джема (Mixamo, бесплатные Meshy/Tripo…) его нет |
| Оружие в руках `art/characters/custom/items/*` | модели капитана (меч, тёмный меч, щит, стрела, факел) | как строкой выше |
| Спрайты травы `art/foliage/foliage_*.png` | картинки капитана из его папки «спрайты травы/png», сделаны ИИ по его заданию (обрезка, края, 512 px — `tools/blender/prep_foliage_sprites.py`) | как картинки строкой выше |
| Модели мира `art/custom/{house_*,lm_*,bridge_*,tree_*,bush,rock,flowers,prop_*}.glb` (50 шт., этап 9; список и места — `art/custom/README.md`) | модели капитана из его папки «3 д модельки» (наброски — Claude Code, картинки — Google Gemini и ChatGPT по заданию капитана, 3D — Tencent Hunyuan3D (капитан, ~1,5 дня до 05.12.2026, 90+ моделей)): размер, упрощение, текстуры — Blender 5.3 (`tools/prep_world_models.py`, `tools/blender/prep_prop.py`) | как у тел персонажей |
| Листы «со всех сторон» (`art/views/*.jpg`) | Google Gemini (генерация картинок) по картинкам капитана из `art/refs/`: четыре вида в одном ряду — спереди, сбоку, сзади, сбоку | сгенерировано ИИ по заданию капитана; Google не заявляет прав на созданные картинки |
| Листы `art/views/{skeleton,knight,gnome,bull,mushroom,imp,echo,beast,wyrm,ink_blot,lava_slug,cloud,totem,crate,oil_barrel,wardrobe,bookshelf,brazier,font,chandelier,wall_stone,wall_ice,wall_thorns}.jpg` | ChatGPT (генерация картинок OpenAI) по текстовым описаниям | сгенерировано ИИ по заданию капитана; по условиям OpenAI права на результат у пользователя |
| Модели этапа E: ученик, Альтушка, голем, культист, скелет-лучник, ледяной маг, тёмный рыцарь, ведьма, скелет-маг, гоблин, огр, оба архиепископа | Hunyuan3D-2 (форма по виду спереди) + раскраска проекцией всех четырёх видов листа (`views_to_glb.py`), скелет и веса — Blender 4.5 (`rig_character_glb.py`) | как выше |

## Анимации

| Что | Откуда | Условия |
|---|---|---|
| `art/anim/UAL1_Standard.glb` — 43 клипа движений (стойка, шаг, удар мечом, выстрел, колдовство, попадание, смерть, прыжок) | Quaternius, Universal Animation Library (Standard), quaternius.com | CC0 1.0 (общественное достояние), текст лицензии — `art/anim/UAL_License.txt`; модели из набора в игре не используются, только движения, перенесённые на наши скелеты (`src/view/anim_lib.gd`) |

## Сгенерировано ИИ (заполняется на джеме)

| Файл | Инструмент | Промпт / заметка |
|---|---|---|
| | | |
| Свой ИИ: Ollama v0.40.16 (переносной, Vulkan; внутри — llama.cpp) | ollama/ollama, github.com/ollama/ollama | MIT |
| Свой ИИ: модель Qwen3.5-4B, квантование Q4_K_M (GGUF) | Qwen (Alibaba), GGUF — unsloth/Qwen3.5-4B-GGUF на Hugging Face | Apache 2.0 |
| Звук пещеры: «Loopable dungeon ambience» (`audio/music/amb_cave_wind.ogg`) | JaggedStone, opengameart.org/content/loopable-dungeon-ambience | CC0 |
| Звук пещеры: «Dark Cavern Ambient» 1 и 2 (`audio/sfx/idle_cavern.ogg`, `audio/music/amb_cave_dark.ogg`) | Paul Wortmann, opengameart.org/content/dark-cavern-ambient | CC0 |
| Звук пещеры: «Dungeon Ambience» (`audio/sfx/idle_dungeon.ogg`) | yd, opengameart.org/content/dungeon-ambience | CC0 |
| Музыка деревни «Medieval: The Old Tower Inn» (`audio/music/village.wav`, файл `Loop_The_Old_Tower_Inn.wav`) | RandomMind, opengameart.org/content/medieval-the-old-tower-inn | **CC0** (проверено на странице 27.11.2026) |
| Музыка полей и леса «Medieval: Exploration» (`audio/music/explore.mp3`, файл `Exploration_0.mp3`) | RandomMind, opengameart.org/content/medieval-exploration | **CC0** (проверено 27.11.2026) |
| Музыка боя с боссом «Medieval: Battle» (`audio/music/boss_battle.mp3`, файл `battle_8.mp3`) | RandomMind, opengameart.org/content/medieval-battle | **CC0** (проверено 27.11.2026) |
| Музыка главного меню «Fantasy: Lament for a Warrior's Soul» (`audio/music/menu.ogg`, из `Lament_for_a_Warriors_Soul_REUPLOAD.mp3`) | RandomMind, opengameart.org/content/fantasy-lament-for-a-warriors-soul | **CC0** (проверено 05.12.2026) |
| Боевая тема «Battle Theme A» (`audio/music/battle.ogg`, из `battleThemeA.mp3`, тише на 6,5 дБ) | cynicmusic, opengameart.org/content/battle-theme-a | **CC0** (проверено 05.12.2026) |
| Тема арены «Medieval: The Bard's Tale» (`audio/music/calm.ogg`, из `The_Bards_Tale.mp3`) | RandomMind, opengameart.org/content/medieval-the-bards-tale | **CC0** (проверено 05.12.2026) |
| Цепи: звон (`audio/sfx/chain_clink*.wav` ← `chain_01–03.ogg`), обрыв (`chain_break_v2` ← `metal_03.ogg`); смерть лёгких врагов (`death_light` ← `creature_die_01.ogg`), рык громил и босса (`death_brute_v3`, `death_boss*` ← `creature_roar_01–03.ogg`, босс — на 20 % ниже); дверь заперта (`door_rattle` ← `lock_01.ogg`) — пакет «80 CC0 RPG SFX» | rubberduck, opengameart.org/content/80-cc0-rpg-sfx | **CC0** (05.12.2026) |
| Обрыв цепи (`audio/sfx/chain_break.wav` ← `metal_falling_02.ogg`) — «100 CC0 metal and wood SFX» | rubberduck, opengameart.org/content/100-cc0-metal-and-wood-sfx | **CC0** (05.12.2026) |
| Скрип цепи (`audio/sfx/chain_creak*.wav` ← `winch - Marker #2/#3.wav`, первые 1,3 с) — «Chain winch sounds» | bart, opengameart.org/content/chain-winch-sounds | **CC0** (05.12.2026) |
| Скрип двери (`audio/sfx/door_open.wav` ← `creaky_door_hinge.wav`, первые 2,2 с) — «Creaky Door Hinge Spooky» | w.forster, opengameart.org/content/creaky-door-hinge-spooky | **CC0** (05.12.2026) |
| Дверь: открыть (`door_open_v2` ← `doorOpen_2.ogg`), закрыть (`door_close*` ← `doorClose_1/3.ogg`) — «50 RPG sound effects» | Kenney, opengameart.org/content/50-rpg-sound-effects | **CC0** (05.12.2026) |
| Смерть героя, магов и по умолчанию (`audio/sfx/death_hero*`, `death_mage*`, `death.wav` ← `6, 3, 10, 9, 7, 1, 2.mp3`) — «Hurt / Death sound effect for character» | Badre-Eddine, opengameart.org/content/hurt-death-sound-effect-for-character | **CC0** (05.12.2026) |
| Смерть «Жертвы» (`audio/sfx/death_victim*.wav` ← два куска `death pain grunts.wav`) — «grunts of male death and pain» | thebardofblasphemy, opengameart.org/content/grunts-male-death-and-pain | **CC0** (05.12.2026) |
| Смерть лёгких врагов, громил, выводка (`death_light_v2/v3` ← `hurt_02/05.ogg`, `death_brute/_v2` ← `monster_01/02.ogg`, `death_brood*` ← `bug_01–03.ogg`) — «80 CC0 creature SFX» | rubberduck, opengameart.org/content/80-cc0-creature-sfx | **CC0** (05.12.2026) |
| Обложка главного меню (`art/menu/keyart.jpg`) | ChatGPT (изображение по коллажу листов персонажей игры) | создано для проекта |

## Неречевые звуки голоса (`audio/sfx/cry_*`)

Свои (синтезированы кодом команды, `tools/gen_audio.py`): `cry_groan`, `cry_groan_f`, `cry_bones`, `cry_slime`, `cry_stone`, `cry_beast`, `cry_poof`.

Звуки смерти, дверей и цепей (с 04.12.2026) — свои, синтез кодом `tools/gen_death_sfx.py` (только stdlib): `death_hero`, `death_light`, `death_brute` (по 3 варианта), `door_open`, `door_close` (по 2), `door_rattle`, `chain_clink` (3), `chain_creak` (2). Сторонних записей нет.

CC0 (общественное достояние). Исходники лежат в `audio_src/cc0/` (в сборку не входят), нарезка и громкость —
`tools/make_cries.py`, изменения: вырезаны куски, сдвинута высота тона, выровнена громкость, добавлены затухания.
Лицензия каждого звука Volvion подтверждена файлом `_readme_and_license.txt` из скачанного архива («license: Creative Commons 0»);
звука Joao_Janz — страницей звука (поле License: «Creative Commons 0»).

| Исходник | Автор | Страница | Лицензия | Что из него сделано |
|---|---|---|---|---|
| 609780 «Crazy Man Laughs 1» | Volvion | https://freesound.org/s/609780/ | CC0 1.0 | `cry_laugh_v3` |
| 609781 «Crazy Laugh» | Volvion | https://freesound.org/s/609781/ | CC0 1.0 | `cry_laugh_hi_v2` |
| 609782 «Crazy Laugh 2» | Volvion | https://freesound.org/s/609782/ | CC0 1.0 | `cry_laugh`, `cry_laugh_v2` |
| 609784 «Man Hurt Noises» | Volvion | https://freesound.org/s/609784/ | CC0 1.0 | `cry_scream` |
| 609785 «Man Carrying or Attacking» | Volvion | https://freesound.org/s/609785/ | CC0 1.0 | `cry_growl_v3`, `cry_grunt`, `cry_grunt_v2` |
| 609786 «Huge Monster Growl» | Volvion | https://freesound.org/s/609786/ | CC0 1.0 | `cry_growl`, `cry_growl_v2` |
| 609787 «Crazy Man Noises 2» | Volvion | https://freesound.org/s/609787/ | CC0 1.0 | `cry_laugh_hi_v3` |
| 609788 «Old Man Noises» | Volvion | https://freesound.org/s/609788/ | CC0 1.0 | `cry_scream_v3`, `cry_gasp_v3`, `cry_death` |
| 609789 «Man Jumping Noises» | Volvion | https://freesound.org/s/609789/ | CC0 1.0 | `cry_grunt_v3` |
| 609790 «Sinister Laughs» | Volvion | https://freesound.org/s/609790/ | CC0 1.0 | `cry_laugh_hi` |
| 609793 «Small Smurf Noises» | Volvion | https://freesound.org/s/609793/ | CC0 1.0 | `cry_squeal`, `_v2`, `_v3` |
| 609794 «Wise Man Noises» | Volvion | https://freesound.org/s/609794/ | CC0 1.0 | `cry_gasp`, `cry_gasp_v2`, `cry_death_v2` |
| 609795 «Strong Man Noises» | Volvion | https://freesound.org/s/609795/ | CC0 1.0 | `cry_grunt_v5`, `cry_death_v3` |
| 609797 «Strong Man Hurt Noises» | Volvion | https://freesound.org/s/609797/ | CC0 1.0 | `cry_grunt_v4`, `cry_scream_v2` |
| 482364 «Screeching Creature 1_4» | Joao_Janz | https://freesound.org/people/Joao_Janz/sounds/482364/ | CC0 1.0 | `cry_growl_v4` |

Скачаны, но не используются (лежат в `audio_src/cc0/`): остальные звуки набора Volvion's RPG Voices (в них слышны слова
«Hello», «What?» и т. п.) и Kenney «Voiceover Pack: Fighter» (CC0, `License.txt` в архиве) — там только слова диктора
на английском («Fight», «Round 1»), неречевых звуков нет.

Девичьи голоса (ледяная чародейка, ведьма, Альтушка) — OpenGameArt, лицензия проверена на странице каждого звука 21.11.2026.
Исходники — `audio_src/cc0/female_20261121/`. Где на странице несколько лицензий, мы берём CC0.

| Исходник | Автор | Страница | Лицензия на странице | Что из него сделано |
|---|---|---|---|---|
| `female_scream_1.ogg` «Female Scream 1» | AuraVoice (аккаунт Nocturnal_Vanguard) | https://opengameart.org/node/147410 | CC0 | `cry_scream_g` |
| `wscream_2.wav` «Girly Scream» | Ferk (исполнила Mariel Carmona Varo) | https://opengameart.org/content/girly-scream | CC-BY 3.0, GPL 3.0, GPL 2.0, **CC0**, CC-BY-SA 3.0 — берём CC0 | `cry_scream_g_v2` |
| `Dying-Voices-FEMALE-RPG.zip` «Dying Voices - Female - RPG», файлы «HIgh dying noise», «nerf this death noises», «High ugh ouch!» | Galacti-Chron (голос — Sky Rae) | https://opengameart.org/node/99640 | CC-BY 3.0, **CC0** («licensed under cc0 (Public Domain)… without crediting») — берём CC0 | `cry_hurt_g` (+`_v2`, `_v3`), `cry_gasp_g` (+`_v2`, `_v3`), `cry_death_g` (+`_v2`) |
| `silly_me.ogg` «Silly me» | AuraVoice (Nocturnal_Vanguard) | https://opengameart.org/node/147415 | CC0 | не используется: в нём слова «Silly me» |

Из «Dying Voices» взяты только куски без слов (проверено распознаванием речи); остальные 51 файл — английские фразы,
не используются. Временные женские звуки, поднятые по тону из мужских (`cry_*_f`), удалены 21.11.2026.

## Звуки попаданий (`audio/sfx/hit_*`, `explosion*`, `miss*`) — с 22.11.2026

Наборы Kenney скачаны 22.11.2026 с kenney.nl, лицензия CC0 1.0 подтверждена файлом `License.txt` в каждом архиве
(«License: (Creative Commons Zero, CC0)»). Архивы и распаковка — `audio_src/cc0/kenney_dl_1122/` (в сборку не входят).
Нарезка: `tools/import_kenney_hits.py` — моно 44,1 кГц, тишина по краям обрезана, громкость выровнена, затухание в конце.

| Набор | Страница | Лицензия | Файлы набора → звуки игры |
|---|---|---|---|
| Impact Sounds (1.0) | https://kenney.nl/assets/impact-sounds | CC0 | `impactPunch_medium_000–002` → `hit_physical`; `impactMining_000–002` → `hit_stone`; `impactSoft_heavy_000–002` → `hit_wall`; `impactGlass_light_000–002` → `hit_ice` |
| Sci-fi Sounds | https://kenney.nl/assets/sci-fi-sounds | CC0 | `thrusterFire_000–002` → `hit_fire`; `explosionCrunch_000–002` → `explosion` |
| RPG Audio | https://kenney.nl/assets/rpg-audio | CC0 | `knifeSlice`, `knifeSlice2`, `drawKnife3` → `miss` |

Свои (синтез кодом, `tools/gen_hits.py`): `hit_lightning`, `hit_water` — подходящих записей в наборах нет.

## Кровь (`art/fx/blood_0–3.png`) — с 23.11.2026

«Blood Splatter», автор ExileGL, https://opengameart.org/content/blood-splatter — лицензия CC0 (указана на странице).
Скачано 23.11.2026, исходник `audio_src/cc0/opengameart_blood_exilegl/blood_0.png` (в сборку не входит).
Нарезка на 4 пятна с неровным краем и каплями — `tools/make_blood.gd`.

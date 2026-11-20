# Сторонние материалы и лицензии (п. 2.3–2.5 Правил, п. 8.3 Положения)

Разрешены только: CC0, SIL OFL (шрифты), собственные материалы команды. Генерация ИИ помечается.

| Материал | Автор / источник | Лицензия | Где используется |
|---|---|---|---|
| Godot Engine 4.7.2 | Godot Engine contributors, godotengine.org | MIT | движок |
| Шрифт Alegreya (`art/fonts/main.ttf`) | The Alegreya Project Authors, github.com/huertatipografica/Alegreya, взят из github.com/google/fonts | SIL Open Font License 1.1 (`art/fonts/OFL.txt`) | весь текст игры |
| Звуки и музыка (`audio/`) | синтезированы кодом команды (`tools/gen_audio.py`), сторонних записей нет | своя | вся игра |
| Объёмные фигурки и предметы | собраны кодом команды из примитивов (`src/view/mini_view.gd`), сторонних моделей нет | своя | вся игра |
| `art/standees/_test_apprentice.png` | нарисована кодом команды (`tools/standee_gen --test-figure`) | своя | репетиционный враг «Культист» |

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
| Модели `art/models/*.glb` | Tencent Hunyuan3D-2 (форма) по этим картинкам, локально; скелет и веса — Blender 4.5 | лицензия Hunyuan3D-2 (Tencent Community License) допускает такое использование вне ЕС, Великобритании и Южной Кореи |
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
| Музыка главного меню «Ashbringer» (`audio/music/menu.wav`, перекодировано в 16 бит 32 кГц) | William Hector, opengameart.org/content/ashbringer-epic-main-menu-theme | CC-BY 4.0 (автор указан внизу главного меню) |
| Обложка главного меню (`art/menu/keyart.jpg`) | ChatGPT (изображение по коллажу листов персонажей игры) | создано для проекта |

## Неречевые звуки голоса (`audio/sfx/cry_*`)

| Файл | Откуда | Лицензия |
|---|---|---|
| `cry_groan`, `cry_groan_f`, `cry_bones`, `cry_slime`, `cry_stone`, `cry_beast`, `cry_poof` | синтезированы кодом команды (`tools/gen_audio.py`) | своя |
| `cry_laugh`, `cry_squeal`, `cry_growl`, `cry_grunt`, `cry_scream`, `cry_gasp`, `cry_death` и женские `_f` | пока нет — играет общий стон; план: живая запись команды (`docs/LIVE_VOICE_SCRIPT.md`) или CC0-звуки, каждый файл с проверкой лицензии | — |

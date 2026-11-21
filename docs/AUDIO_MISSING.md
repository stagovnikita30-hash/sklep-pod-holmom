# Каких звуков не хватает и что заменить

Систему я подготовил (этапы 2–3). Файлы нужны твои. Формат: **WAV 48 кГц, 16 бит, моно** (SFX и голоса), музыка — стерео WAV/OGG. Громкость нормализуй примерно до −3 дБFS, тишину по краям обрежь.
Куда класть: `audio/sfx/<имя>.wav` (OGG тоже подойдёт). **Варианты** — рядом: `<имя>_v2.wav`, `<имя>_v3.wav` … до `_v9`; игра сама берёт случайный, не повторяя подряд. Ничего в коде менять не надо.

Сейчас все 71 звук синтезированы (моно, 22 кГц) и звучат «дёшево». Ниже: сначала самое заметное.

## 1. Варианты частых звуков (самое важное)
| Файл | Что это | Сколько вариантов | Заметки |
|---|---|---|---|
| `hit` | удар по существу | 4 | короткий, 0.1–0.25 с |
| `attack` | взмах оружия/укус | 4 | |
| `step` | шаг по камню | 4–5 | 0.08–0.15 с, тихий |
| `crash` | разрушение, грохот | 3 | |
| `whoosh` | свист, бросок | 3 | |
| `splat` | шлепок слизи/крови | 3 | |
| `magic_fire` `magic_frost` `magic_lightning` `magic_water` `magic_earth` `magic_wind` `magic_light` `magic_shadow` `magic_mind` `magic_nature` `magic_force` | заклинание школы | по 3 на каждую | 0.4–0.9 с |
| `cry_groan` `cry_groan_f` `cry_bones` `cry_slime` `cry_stone` `cry_beast` `cry_poof` | невербальные звуки существ | по 3 | идут на шину «Существа» |
| `ui_click` | щелчок интерфейса | 2 | очень короткий |
| `break_glass` `break_wood` `break_stone` `break_metal` | разрушение предметов | по 2 | |
| `land` `push` `prop` `status` `reaction` `death` | мелкие события | по 2 | |

## 2. Заменить на нормальные записи (качество)
Все из таблицы выше как «вариант 1», плюс: `legend`, `win`, `lose`, `summon`, `conjure`, `heal`, `teleport`, `ward`, `wall_rise`, `levitate`, `dice_roll`, `dice_crit`, `dice_fumble`, `ui_cast`, `fizzle`, `refusal`.

## 3. Новые звуки
| Название | Описание | Сколько | Куда |
|---|---|---|---|
| `step_<поверхность>`: `stone`, `dirt`, `grass`, `wood`, `metal`, `water`, `snow` | шаги по типу пола (этап 4) | по 4 | `audio/sfx/` |
| `amb_wind_loop` | ветер в штольне, бесшовная петля 20–40 с | 1 | `audio/music/` (OGG) |
| `amb_drip_loop` | капли, эхо, петля | 1 | `audio/music/` |
| `amb_fire_loop` | треск факелов | 1 | `audio/music/` |
| `amb_crypt_loop` | шёпот, холодный гул | 1 | `audio/music/` |
| `amb_forge_loop` | гул кузни, редкие удары молота | 1 | `audio/music/` |
| `amb_fungal_loop` | влажный, живой гул, хлюпанье | 1 | `audio/music/` |
| `amb_void_loop` | тихий потусторонний гул | 1 | `audio/music/` |
| `amb_one_<…>` | разовые звуки в пространстве: камень упал, скрип, далёкий стон | 6–8 | `audio/sfx/` |
| `music_battle_<биом>` | боевая тема биома с плавным переходом | по 1 (11 комнат) | `audio/music/` |
| `stinger_boss` | короткий акцент выхода босса, 2–3 с | 1 | `audio/sfx/` |
| `ui_hover`, `ui_back`, `ui_open` | интерфейс | по 1–2 | `audio/sfx/` |
| `voice_<id>_<kind>_<n>` | озвучка реплик (если делаешь сам) | по числу реплик | `audio/voice/` |

## 4. Озвучка диалогов (окно говорящего)
Исходники: WAV 48 кГц моно. В билд лучше OGG Vorbis (качество 5–6). Путь пиши в `data/dialogue/lines.json` → `voice`. Озвучка идёт в шину «Диалоги» и на время реплики приглушает музыку и эффекты.

## 4. Звуки попаданий (22.11) — записи Kenney (CC0), синтез только у `hit_lightning` и `hit_water` (см. docs/THIRD_PARTY.md)
Файлы по 3 варианта (`<имя>.wav`, `_v2`, `_v3`), положить в `audio/sfx/` с теми же именами — код менять не надо:
`hit_fire`, `hit_ice`, `hit_stone`, `hit_lightning`, `hit_water`, `hit_physical`, `explosion`, `miss`, `hit_wall`.
Источники только CC0:
- Kenney «Impact Sounds» — https://kenney.nl/assets/impact-sounds (камень, дерево, металл, глухие удары → `hit_stone`, `hit_physical`, `hit_wall`)
- Kenney «RPG Audio» — https://kenney.nl/assets/rpg-audio (взмахи, удары → `miss`, `hit_physical`)
- Kenney «Sci-fi Sounds» — https://kenney.nl/assets/sci-fi-sounds (взрывы `explosionCrunch_*`, разряды → `explosion`, `hit_lightning`)
- Freesound, фильтр «только CC0»: https://freesound.org/search/?q=fire+impact&f=license:%22Creative+Commons+0%22
  (заменить `fire+impact` на `ice+shatter`, `water+splash`, `electric+zap`, `explosion`)

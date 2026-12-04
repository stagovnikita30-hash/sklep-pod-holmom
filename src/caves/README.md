# src/caves — пещеры, подземелья и головоломки (этап 6)

Подземелье «Инкубатор»: уровень `DungeonLevel` (`dungeon_level.gd`) строит всё кодом из `data/dungeon.json`.
Описание — `DUNGEONS_AND_PUZZLES.md` (номера разделов упомянуты в каждом файле).

- Форма: `cave_sdf.gd` (поле), `cave_mesher.gd` (сетка), `stone_kit.gd` (тёсаный камень), `cave_look.gd` (материалы, свет, туман).
- Живое окружение: `cave_fire.gd`, `cave_drip.gd`, `light_shaft.gd`, `stone_door.gd`.
- Головоломки: правила `puzzle_rules.gd`; узлы `fire_order.gd`, `hollow_wall.gd`, `glyph_plaque.gd`, `clue_stone.gd`,
  `decode_door.gd`, `decode_handle.gd`, знаки `glyph_art.gd`.
- Финал: правила `victim_rules.gd`; `victim_boss.gd`, `incubator_pod.gd`, `bind_chain.gd`, `ending_card.gd`.
- Этап 6б: реквизит `dungeon_props.gd` (каталог `data/dungeon_props.json`); боковая галерея — `drip_plates.gd`
  («Капельная плита», правила `src/rules/drip_plate_rules.gd`) и `dark_door.gd` («Тёмная дверь», правила
  `src/rules/dark_door_rules.gd`). Фото-камень — `art/shaders/cave_pbr.gdshader` через `cave_look.gd`; бюджет теней и
  мерцание — `src/world/light_budget.gd`, `src/world/torch_flicker.gd`.

Склеп и пещеры акта I — `src/world/crypt.gd`, `data/crypt.json`, `data/caves.json`: на этапе 6б получили тот же камень,
свет и реквизит (`src/rules/dress_rules.gd`), планы комнат и сюжетные точки прежние.

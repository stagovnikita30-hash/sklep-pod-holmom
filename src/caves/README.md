# src/caves — пещеры, подземелья и головоломки (этап 6)

Подземелье «Инкубатор»: уровень `DungeonLevel` (`dungeon_level.gd`) строит всё кодом из `data/dungeon.json`.
Описание — `DUNGEONS_AND_PUZZLES.md` (номера разделов упомянуты в каждом файле).

- Форма: `cave_sdf.gd` (поле), `cave_mesher.gd` (сетка), `stone_kit.gd` (тёсаный камень), `cave_look.gd` (материалы, свет, туман).
- Живое окружение: `cave_fire.gd`, `cave_drip.gd`, `light_shaft.gd`, `stone_door.gd`.
- Головоломки: правила `puzzle_rules.gd`; узлы `fire_order.gd`, `hollow_wall.gd`, `glyph_plaque.gd`, `clue_stone.gd`,
  `decode_door.gd`, `decode_handle.gd`, знаки `glyph_art.gd`.
- Финал: правила `victim_rules.gd`; `victim_boss.gd`, `incubator_pod.gd`, `bind_chain.gd`, `ending_card.gd`.

Старые склеп и пещеры акта I — `src/world/crypt.gd`, `data/crypt.json`, `data/caves.json` (не трогаются).

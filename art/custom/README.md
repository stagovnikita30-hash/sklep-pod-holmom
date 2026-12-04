# art/custom — свои модели вместо процедурных

Положи сюда файл `<id>.glb`, и игра поставит его вместо модели, которую строит кодом. Можно положить и в
`user://custom/<id>.glb` (`%APPDATA%\Adventure\custom\`): такой файл грузится на ходу, без импорта в редакторе.
Нет файла — работает процедурная модель, ничего не ломается. Список и масштабы — в `data/living_world.json` → `models`.

| id | что подменяет | где в коде |
|---|---|---|
| `horse` | тело лошади (голова и ноги тогда не качаются отдельно) | `src/worldgen/horse.gd` |
| `cart` | тележка испытательной сцены | `src/worldgen/lab_cart.gd` |
| `door_house` | одна створка двери дома или церкви | `src/worldgen/hinged_door.gd` |
| `door_cave_gate` | одна створка ворот пещеры (у двойных ворот — левая) | `src/worldgen/hinged_door.gd` |
| `door_cave_gate_r` | правая створка ворот пещеры; нет файла — правая тоже из `door_cave_gate` | `src/worldgen/hinged_door.gd` |
| `chain_link` | одно звено цепи (первая сетка файла) | `src/worldgen/swinging_chain.gd` |
| `cave_vestibule` | облик сеней пещеры; коллизия, ворота и цепи остаются свои | `src/worldgen/cave_vestibule.gd` |
| `throw_dagger` | метательный кинжал героя (острие — к `-Z`) | `src/combat/dagger.gd` |
| `crossbow_bolt` | болт арбалетчика (острие — к `-Z`) | `src/enemies/arrow.gd` |
| `powder_keg` | пороховая бочка (коллизия и фитиль остаются свои) | `src/world/interact/powder_keg.gd` |
| `crate` | ящик; при ударе разлетается файл целиком, сжимаясь | `src/world/interact/shatter_prop.gd` |
| `jug` | кувшин; так же, как ящик | `src/world/interact/shatter_prop.gd` |
| `ricochet_stone` | камень отскока у алтаря (коллизия своя, плита) | `src/world/combat_lab.gd` |
| `blood_altar` | алтарь арены босса | `src/world/combat_lab.gd` |
| `cave_sconce` | держатель настенного факела в подземелье (пламя, свет и звук остаются свои) | `src/caves/cave_fire.gd` |
| `cave_brazier` | жаровня на треноге (то же) | `src/caves/cave_fire.gd` |
| `cave_candles` | свечи на выступе (то же) | `src/caves/cave_fire.gd` |
| `stone_door` | плита каменной двери-подъёмника (столкновение и ход — свои) | `src/caves/stone_door.gd` |
| `decode_door` | круглая дверь «Дешифровки» (кольца знаков и рукояти — свои) | `src/caves/stone_door.gd` |
| `dg_<id>` | предмет реквизита подземелий, склепа и пещер: `dg_barrel`, `dg_crate`, `dg_bucket`, `dg_shelf`, `dg_lantern`, `dg_rock`, `dg_rock_b`, `dg_stool`, `dg_table`, `dg_skull`, `dg_bone`, `dg_ribcage`, `dg_bone_pile`, `dg_cobweb`, `dg_cage_hang`, `dg_cage_floor`, `dg_beam`, `dg_walkway` (тело и логика — свои; такой предмет ставится отдельно, не партией) | `src/caves/dungeon_props.gd` |

Сейчас лежат (модели капитана из `Desktop\3 д модельки\`, 04.12.2026; подготовлены `tools/blender/prep_custom_model.py`):

| файл | из модели | как подготовлен |
|---|---|---|
| `door_house.glb` | «Деревянная дверь» | `leaf … 1.36 2.38 0.12` |
| `door_cave_gate.glb` / `door_cave_gate_r.glb` | «Деревянные ворота» (двойные) | `leaf … 1.75 3.7 0.16 half=left` / `half=right` |
| `horse.glb` | «Лошадь» | `horse … 2.3 90` (морда к +Z, высота до ушей 2,3 м) |

Убрать модель — удалить файл (и его `.import`): вернётся процедурная.

Правила для файла:
- метры; низ модели — `y = 0`;
- «вперёд» — `+Z` (лошадь и тележку повернём сами);
- у створки начало координат — в середине по ширине (`x = 0`), низ `y = 0`, ширина вдоль `X`, толщина вдоль `Z`;
  размер — по проёму: у дома створка около 1,2 × 2,2 м, у ворот пещеры — около 1,75 × 3,7 м, сама не растягивается.

Множитель размера: `"scale": {"horse": 1.1}`. После того как положил файл во время игры, нажми F1 (новый мир).

Только свои или купленные с правом на игру модели. Ничего из `C:\Work_Refs` сюда не кладём: это проверяет
`tools/check_refs_clean.py`.

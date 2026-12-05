class_name FoliageSettings
extends Resource
## Все настройки травы, растительности, ветра, приминания и «жизни» верхнего мира (FOLIAGE_AND_AMBIENCE.md §6).
## Значения лежат в data/foliage.tres — открыть двойным щелчком в Godot и крутить в инспекторе.
## Во время игры тот же ресурс виден в «Удалённом» дереве у узла «Растительность»: ветер, цвета и приминание
## меняются сразу; густота, высота, маски и дальности — пересборкой кусков травы (через полсекунды после правки).
## Мир-зависимые исключения (поляна у входа в пещеру и т. п.) — в data/overworld.json → foliage.overrides.

@export_group("Трава: густота и высота")
## Общий множитель густоты всех слоёв (1 — как задумано, 0,5 — вдвое реже).
@export_range(0.0, 3.0, 0.05) var density := 1.0:
	set(v): density = v; emit_changed()
## Пучков луговой травы на м² там, где трава гуще всего (пучок — 7–11 изогнутых травинок).
@export_range(0.0, 20.0, 0.1) var meadow_per_m2 := 5.5:
	set(v): meadow_per_m2 = v; emit_changed()
## Дополнительных высоких пучков на м² на диких полянах и у воды.
@export_range(0.0, 12.0, 0.1) var tall_per_m2 := 3.2:
	set(v): tall_per_m2 = v; emit_changed()
## Камыш и осока у воды, пучков на м².
@export_range(0.0, 12.0, 0.1) var reed_per_m2 := 3.0:
	set(v): reed_per_m2 = v; emit_changed()
## Цветов на м² (кучками) на лугах.
@export_range(0.0, 4.0, 0.05) var flower_per_m2 := 0.7:
	set(v): flower_per_m2 = v; emit_changed()
## Папоротников на м² под пологом леса.
@export_range(0.0, 4.0, 0.05) var fern_per_m2 := 0.55:
	set(v): fern_per_m2 = v; emit_changed()
## Высота обычного лугового пучка, м (до колена героя ростом 1,74 м — около 0,5).
@export_range(0.1, 1.5, 0.01) var base_height := 0.5:
	set(v): base_height = v; emit_changed()
## Высота травы на диких полянах и у воды, м (до пояса героя — около 1,0).
@export_range(0.2, 2.0, 0.01) var max_height := 1.1:
	set(v): max_height = v; emit_changed()
## Высота камыша, м.
@export_range(0.4, 3.0, 0.01) var reed_height := 1.55:
	set(v): reed_height = v; emit_changed()
## Разброс высоты пучков (доля).
@export_range(0.0, 0.8, 0.01) var height_jitter := 0.28:
	set(v): height_jitter = v; emit_changed()
## Частота куртин (1/м): пятна густой травы и прогалины между ними.
@export_range(0.01, 0.5, 0.005) var clump_freq := 0.11:
	set(v): clump_freq = v; emit_changed()
## Сила куртин: 0 — ровный ковёр, 1 — чёткие пятна и прогалины.
@export_range(0.0, 1.0, 0.01) var clump_contrast := 0.7:
	set(v): clump_contrast = v; emit_changed()
## Частота диких полян (1/м) и какая доля луга ими занята.
@export_range(0.001, 0.05, 0.001) var meadow_freq := 0.011:
	set(v): meadow_freq = v; emit_changed()
@export_range(0.0, 1.0, 0.01) var meadow_cover := 0.5:
	set(v): meadow_cover = v; emit_changed()
## Полоса у воды (м), где растут камыш и высокая прибрежная трава.
@export_range(0.0, 20.0, 0.1) var shore_band := 7.0:
	set(v): shore_band = v; emit_changed()
## Внутри поселений трава ниже (покос): множитель высоты.
@export_range(0.0, 1.0, 0.01) var settle_mow := 0.4:
	set(v): settle_mow = v; emit_changed()

@export_group("Трава: спрайты капитана")
## Пучки-карточки со спрайтами art/foliage/foliage_<вид>.png (этап 9, FOLIAGE_AND_AMBIENCE.md §17). Выкл — травинки кодом.
@export var sprites := true:
	set(v): sprites = v; emit_changed()
## Порог отсечения прозрачности спрайта (0,5 — граница листа; меньше — толще листья вдали).
@export_range(0.05, 0.95, 0.01) var sprite_alpha_cut := 0.5:
	set(v): sprite_alpha_cut = v; emit_changed()
## Ширина карточки к пропорции спрайта, по видам (1 — как в картинке).
@export var sprite_width := {"grass": 1.0, "tall": 0.9, "reed": 0.8, "flower": 0.9, "fern": 1.0}:
	set(v): sprite_width = v; emit_changed()
## Множитель густоты слоёв при спрайтах (в одном спрайте — много травинок, пучков нужно меньше).
@export var sprite_density := {"grass": 0.8, "tall": 0.6, "reed": 0.6, "flower": 0.8, "fern": 0.55}:
	set(v): sprite_density = v; emit_changed()
## Доля цвета палитры луга в зелени спрайта (0 — цвет спрайта как есть, 1 — только палитра с рисунком спрайта).
@export_range(0.0, 1.0, 0.05) var sprite_palette := 0.6:
	set(v): sprite_palette = v; emit_changed()

@export_group("Трава: цвет")
## Цвет у самой земли (тёмный), основной и кончиков; сухие и сочные пятна по шуму.
@export var color_root := Color(0.10, 0.17, 0.06):
	set(v): color_root = v; emit_changed()
@export var color_base := Color(0.24, 0.40, 0.11):
	set(v): color_base = v; emit_changed()
@export var color_tip := Color(0.56, 0.74, 0.24):
	set(v): color_tip = v; emit_changed()
@export var color_tip_dry := Color(0.80, 0.72, 0.36):
	set(v): color_tip_dry = v; emit_changed()
@export var color_tip_lush := Color(0.40, 0.70, 0.22):
	set(v): color_tip_lush = v; emit_changed()
## Частота пятен сухой травы (1/м) и их сила.
@export_range(0.001, 0.1, 0.001) var dry_freq := 0.018:
	set(v): dry_freq = v; emit_changed()
@export_range(0.0, 1.0, 0.01) var dry_amount := 0.4:
	set(v): dry_amount = v; emit_changed()
## Просвет: сколько солнца проходит сквозь травинку (подсветка сзади) и его оттенок.
@export_range(0.0, 2.0, 0.01) var translucency := 0.7:
	set(v): translucency = v; emit_changed()
@export var translucency_tint := Color(0.62, 0.72, 0.20):
	set(v): translucency_tint = v; emit_changed()
## Насколько земля под травой окрашивается в цвет травы (дальняя зона «окрашенная земля»).
@export_range(0.0, 1.0, 0.01) var ground_tint := 0.6:
	set(v): ground_tint = v; emit_changed()

@export_group("Ветер")
## Направление ветра (по земле: x — восток, y — юг).
@export var wind_dir := Vector2(0.9, 0.45):
	set(v): wind_dir = v; emit_changed()
## Сила ветра: 0 — штиль, 0,5 — свежий ветер, 1,2 — буря.
@export_range(0.0, 2.0, 0.01) var wind_strength := 0.5:
	set(v): wind_strength = v; emit_changed()
## Скорость колебаний (1 — обычная).
@export_range(0.1, 3.0, 0.01) var wind_speed := 1.0:
	set(v): wind_speed = v; emit_changed()
## Порывы — бегущие по лугу волны: сила, размер волны (1/м) и скорость бега (м/с).
@export_range(0.0, 2.0, 0.01) var gust_strength := 0.75:
	set(v): gust_strength = v; emit_changed()
@export_range(0.002, 0.2, 0.001) var gust_scale := 0.03:
	set(v): gust_scale = v; emit_changed()
@export_range(0.0, 30.0, 0.1) var gust_speed := 7.0:
	set(v): gust_speed = v; emit_changed()
## Мелкая дрожь кончиков (доля от изгиба).
@export_range(0.0, 1.0, 0.01) var flutter := 0.22:
	set(v): flutter = v; emit_changed()
## Ветер для деревьев и кустов (множитель).
@export_range(0.0, 3.0, 0.01) var tree_wind := 1.0:
	set(v): tree_wind = v; emit_changed()

@export_group("Приминание")
@export var trample_enabled := true:
	set(v): trample_enabled = v; emit_changed()
## Карта следов: размер (м) и число точек по стороне. Карта «заворачивается», герой всегда внутри.
@export_range(32.0, 512.0, 1.0) var trample_map_m := 128.0:
	set(v): trample_map_m = v; emit_changed()
@export_range(64, 1024, 1) var trample_map_px := 320:
	set(v): trample_map_px = v; emit_changed()
## За сколько секунд примятая трава поднимается обратно.
@export_range(0.2, 30.0, 0.1) var recover_sec := 4.5:
	set(v): recover_sec = v; emit_changed()
## Наибольший наклон примятой травы, градусы.
@export_range(0.0, 89.0, 1.0) var max_bend_deg := 74.0:
	set(v): max_bend_deg = v; emit_changed()
## Радиусы (м): герой шагом, бегом, в рывке; всплеск при приземлении и с какой скорости падения он есть (м/с).
@export_range(0.1, 3.0, 0.01) var hero_radius := 0.6:
	set(v): hero_radius = v; emit_changed()
@export_range(0.1, 3.0, 0.01) var hero_run_radius := 0.8:
	set(v): hero_run_radius = v; emit_changed()
@export_range(0.1, 4.0, 0.01) var dash_radius := 1.25:
	set(v): dash_radius = v; emit_changed()
@export_range(0.1, 6.0, 0.01) var land_radius := 1.8:
	set(v): land_radius = v; emit_changed()
@export_range(0.0, 20.0, 0.1) var land_min_fall := 2.5:
	set(v): land_min_fall = v; emit_changed()
## Лошадь: радиус шагом / рысью / галопом (м) и сила на галопе.
@export var horse_radius := Vector3(1.1, 1.45, 2.1):
	set(v): horse_radius = v; emit_changed()
@export_range(0.0, 3.0, 0.01) var horse_gallop_strength := 1.5:
	set(v): horse_gallop_strength = v; emit_changed()
## Выше этой высоты над землёй (м) толкатель траву не трогает (прыжок над травой, мост над лугом).
@export_range(0.1, 5.0, 0.01) var pusher_max_height := 1.4:
	set(v): pusher_max_height = v; emit_changed()

@export_group("Стриминг и дальность")
## Сторона куска травы, м. Куски строятся вокруг героя в фоновых потоках.
@export_range(8.0, 64.0, 1.0) var chunk := 20.0:
	set(v): chunk = v; emit_changed()
## Ближняя зона (полные пучки), средняя (упрощённые и реже); дальше — только окрашенная земля.
@export_range(4.0, 120.0, 0.5) var near_dist := 26.0:
	set(v): near_dist = v; emit_changed()
@export_range(8.0, 250.0, 0.5) var mid_dist := 62.0:
	set(v): mid_dist = v; emit_changed()
## Ширина полосы, где пучки по одному уходят в землю (без резкой границы).
@export_range(1.0, 40.0, 0.5) var fade_band := 12.0:
	set(v): fade_band = v; emit_changed()
## Какая доля пучков остаётся в средней зоне.
@export_range(0.05, 1.0, 0.01) var mid_keep := 0.42:
	set(v): mid_keep = v; emit_changed()
## Трава у объектива камеры сжимается, чтобы не закрывать кадр (м: где совсем низкая, где обычная).
@export_range(0.0, 5.0, 0.05) var cam_fade_near := 0.7:
	set(v): cam_fade_near = v; emit_changed()
@export_range(0.0, 8.0, 0.05) var cam_fade_far := 2.4:
	set(v): cam_fade_far = v; emit_changed()
## Сколько миллисекунд за кадр можно тратить на выдачу готовых кусков; строить в потоках.
@export_range(0.5, 16.0, 0.1) var build_budget_ms := 2.5:
	set(v): build_budget_ms = v; emit_changed()
@export var threads := true:
	set(v): threads = v; emit_changed()

@export_group("Маски и исключения")
## Отступ травы от края дороги (м) и ширина полосы, где у дороги трава короче.
@export_range(0.0, 4.0, 0.05) var road_pad := 0.5:
	set(v): road_pad = v; emit_changed()
@export_range(0.0, 20.0, 0.1) var road_short := 4.5:
	set(v): road_short = v; emit_changed()
## Отступ от стен и цоколя домов (м); пятачок у двери (радиус, м).
@export_range(0.0, 6.0, 0.05) var house_pad := 0.9:
	set(v): house_pad = v; emit_changed()
@export_range(0.0, 8.0, 0.05) var door_apron := 2.8:
	set(v): door_apron = v; emit_changed()
## Мосты: отступ от настила (м) вбок и на заход настила на берег.
@export_range(0.0, 6.0, 0.05) var bridge_pad := 1.2:
	set(v): bridge_pad = v; emit_changed()
## Вход в пещеру: чистый круг (м) и длина «поляны-подхода» перед ним (на этапе 6 вход откроется — стык готов).
@export_range(0.0, 12.0, 0.1) var cave_r := 5.5:
	set(v): cave_r = v; emit_changed()
@export_range(0.0, 30.0, 0.1) var cave_apron := 9.0:
	set(v): cave_apron = v; emit_changed()
## Отступ от основания ориентиров (башня, замок, мельница, руина, дуб), добавляется к их радиусу.
@export_range(0.0, 8.0, 0.05) var landmark_pad := 0.8:
	set(v): landmark_pad = v; emit_changed()
## Ширина полосы (м) у любого исключения, где трава постепенно низкая и редкая — без «стрижки под линейку».
@export_range(0.0, 8.0, 0.05) var edge_taper := 2.2:
	set(v): edge_taper = v; emit_changed()
## Круче этого (подъём на метр) травы нет; на склонах она реже.
@export_range(0.1, 2.0, 0.01) var max_slope := 0.85:
	set(v): max_slope = v; emit_changed()

@export_group("Кусты, деревья")
## Кусты: шаг сетки поиска (м), доля мест на опушках, дальность показа (м).
@export_range(2.0, 40.0, 0.5) var bush_spacing := 8.0:
	set(v): bush_spacing = v; emit_changed()
@export_range(0.0, 1.0, 0.01) var bush_cover := 0.55:
	set(v): bush_cover = v; emit_changed()
@export_range(30.0, 800.0, 5.0) var bush_range := 240.0:
	set(v): bush_range = v; emit_changed()
## Разброс оттенка крон от дерева к дереву (тёплый сдвиг) и затенение глубины кроны.
@export_range(0.0, 0.4, 0.005) var tree_hue_var := 0.1:
	set(v): tree_hue_var = v; emit_changed()
@export_range(0.0, 1.0, 0.01) var crown_occlusion := 0.55:
	set(v): crown_occlusion = v; emit_changed()

@export_group("Жизнь")
## Пыльца и искорки света над лугами (число частиц вокруг героя).
@export_range(0, 400, 1) var pollen := 90:
	set(v): pollen = v; emit_changed()
## Опадающие листья у деревьев (число частиц вокруг героя).
@export_range(0, 300, 1) var leaves := 40:
	set(v): leaves = v; emit_changed()
## Дым из труб: включён ли и с какой дальности виден (м).
@export var smoke := true:
	set(v): smoke = v; emit_changed()
@export_range(30.0, 800.0, 5.0) var smoke_range := 320.0:
	set(v): smoke_range = v; emit_changed()
## Облачко семян и травинок при приземлении и галопе в высокой траве.
@export var seed_puffs := true:
	set(v): seed_puffs = v; emit_changed()

@export_group("Дальние пятна")
## Карточки-пятна высокой травы за mid_dist (2 треугольника, к камере): луга с горы читаются фактурой.
@export var far_cards := true:
	set(v): far_cards = v; emit_changed()
## До какой дальности, м (дальше — только окрашенная земля).
@export_range(60.0, 400.0, 5.0) var far_dist := 150.0:
	set(v): far_dist = v; emit_changed()
## Шаг решётки, м (меньше — гуще и дороже раскладка).
@export_range(1.5, 10.0, 0.1) var far_step := 3.0:
	set(v): far_step = v; emit_changed()
## Ширина карточки, м, и с какой «высокости» поляны она ставится (0..1).
@export_range(0.5, 8.0, 0.1) var far_card_width := 3.0:
	set(v): far_card_width = v; emit_changed()
@export_range(0.0, 1.0, 0.01) var far_min_tall := 0.3:
	set(v): far_min_tall = v; emit_changed()
## Пересобрать кольцо, когда герой отошёл на столько метров.
@export_range(5.0, 80.0, 1.0) var far_rebuild := 24.0:
	set(v): far_rebuild = v; emit_changed()

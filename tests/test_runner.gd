extends Node
## Тесты правил без окна: tools/check.bat запускает эту сцену с --headless.
## Каждый тест возвращает true в конце; если тест упал с ошибкой скрипта — он считается проваленным.
## Новый тест — функция test_* и строка в TESTS.

var passed := 0
var failed := 0
var _current := ""

const TESTS := [
	"test_scripts_compile", "test_content_loads", "test_secret_words_hook", "test_dialogue_queue", "test_audio_rules",
	"test_audio_data", "test_trace_crash",
]


func _ready() -> void:
	print("Приключение: тесты правил")
	for t in TESTS:
		_current = t
		var before := failed
		var r = call(t)
		if r != true:
			failed += 1
			printerr("FAIL %s: тест не дошёл до конца (ошибка скрипта)" % t)
		elif failed == before:
			print("  ok  ", t)
	print("Итого: %d проверок прошло, %d упало" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)


func ok(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		printerr("FAIL %s: %s" % [_current, msg])


func eq(a, b, msg: String) -> void:
	ok(a == b, "%s (ожидалось %s, получено %s)" % [msg, str(b), str(a)])


## Каждый скрипт в src/ компилируется (с автозагрузками — в отличие от --check-only).
func test_scripts_compile() -> bool:
	var files: Array = []
	_collect_gd("res://src", files)
	ok(files.size() >= 15, "найдены скрипты в src/ (%d)" % files.size())
	for path in files:
		var s := load(path) as GDScript
		ok(s != null and s.can_instantiate(), "скрипт компилируется: " + str(path))
	return true


func _collect_gd(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		_collect_gd(dir + "/" + d, out)


## Все файлы data/ читаются без ошибок.
func test_content_loads() -> bool:
	Content.reload()
	ok(Content.errors.is_empty(), "ошибки контента: " + "; ".join(PackedStringArray(Content.errors)))
	ok(not Content.audio_cfg.is_empty(), "профили звуков загружены")
	ok((Content.secret_words.get("words", []) as Array).size() >= 5, "в секретных словах не меньше 5 мест")
	return true


## Секретное слово переименовывает врага или предмет, пустые записи ничего не меняют.
func test_secret_words_hook() -> bool:
	var keep_words = Content.secret_words.duplicate(true)
	var keep_enemies = Content.enemies.duplicate(true)
	var enemy_id := ""
	for id in Content.enemies.keys():
		if typeof(Content.enemies[id]) == TYPE_DICTIONARY:
			enemy_id = id
			break
	ok(enemy_id != "", "есть хотя бы один враг в данных")
	eq(Content.secret_list().size(), 0, "пустые слова не считаются")
	Content.secret_words = {"words": [{"word": "маяк", "enemy": enemy_id, "name": "Маячник"}]}
	Content._apply_secret_words()
	eq(Content.secret_list().size(), 1, "заполненное слово видно")
	eq(str(Content.enemies[enemy_id].get("name", "")), "Маячник", "слово переименовало врага")
	Content.secret_words = keep_words
	Content.enemies = keep_enemies
	return true


func test_dialogue_queue() -> bool:
	var q := DialogueQueue.new()
	var a := {"speaker": "npc", "text": "Раз", "duration": 1.0, "priority": "normal"}
	var b := {"speaker": "npc", "text": "Два", "duration": 1.0, "priority": "normal"}
	var fon := {"speaker": "npc", "text": "Ай", "priority": "ambient"}
	ok(q.push(a), "первая принята")
	ok(q.push(b), "вторая ждёт")
	ok(not q.push(fon), "фон не встаёт в очередь")
	var ev := q.tick(0.1)
	ok(ev.size() == 1 and ev[0]["type"] == "start", "старт первой")
	ev = q.tick(1.0)
	ok(ev.size() == 1 and ev[0]["type"] == "start" and ev[0]["line"]["text"] == "Два", "вторая без паузы")
	ev = q.tick(1.1)
	ok(ev.size() == 1 and ev[0]["type"] == "idle" and q.is_idle(), "после последней — idle")
	q.push(a)
	q.tick(0.1)
	var story := {"speaker": "npc", "text": "Сюжет", "duration": 2.0, "priority": "story"}
	ok(q.push(story), "сюжетная принята")
	ok(q.current["text"] == "Сюжет", "сюжетная прервала обычную")
	q.clear()
	ok(q.is_idle(), "clear")
	return true


func test_audio_rules() -> bool:
	var cfg := Content.audio_cfg
	ok(int(AudioRules.profile(cfg, "nonexistent_sound")["priority"]) == 1, "неизвестный звук — defaults")
	for n in [2, 3, 5]:
		for last in range(n):
			var seen := {}
			for k in 100:
				var v := AudioRules.pick_variant(n, last, k / 100.0)
				ok(v != last and v >= 0 and v < n, "вариант %d из %d после %d" % [v, n, last])
				seen[v] = true
			ok(seen.size() == n - 1, "достижимы все варианты кроме прошлого (%d, %d)" % [n, last])
	var pr := {"pitch": [0.9, 1.1], "vol": [-3.0, 0.0]}
	var lo := AudioRules.jitter(pr, 0.0, 0.0)
	var hi := AudioRules.jitter(pr, 1.0, 1.0)
	ok(is_equal_approx(lo["pitch"], 0.9) and is_equal_approx(hi["pitch"], 1.1), "разброс высоты в границах")
	return true


func test_audio_data() -> bool:
	var cfg := Content.audio_cfg
	ok(int(cfg.get("pool", 0)) >= 8, "в пуле не меньше 8 каналов")
	for ev in cfg.get("events", {}).keys():
		var found := false
		for ext in Audio.EXTS:
			found = found or ResourceLoader.exists("res://audio/sfx/%s.%s" % [ev, ext])
		ok(found, "для события %s есть файл в audio/sfx" % ev)
	return true


## «Чёрный ящик»: след без отметки выхода сохраняется как след падения, с отметкой — нет; копий не больше пяти.
func test_trace_crash() -> bool:
	var dir := "user://test_trace"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dir + "/" + f))
	var path := dir + "/trace.log"
	var f1 := FileAccess.open(path, FileAccess.WRITE)
	f1.store_line("ev start")
	f1.store_line(Trace.EXIT_MARK)
	f1.close()
	eq(Trace.keep_crash(path, dir), "", "нормальный выход — копии нет")
	for i in 7:
		var f2 := FileAccess.open(path, FileAccess.WRITE)
		f2.store_line("ev start %d" % i)
		f2.close()
		ok(Trace.keep_crash(path, dir) != "", "без отметки выхода — копия следа падения")
	var n := 0
	for f in DirAccess.get_files_at(dir):
		if f.begins_with("trace_crash_"):
			n += 1
	eq(n, Trace.MAX_CRASH, "хранится не больше %d следов падения" % Trace.MAX_CRASH)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dir + "/" + f))
	return true

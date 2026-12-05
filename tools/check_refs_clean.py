"""Проверка чистоты ассетов (GAME_BIBLE.md §1): ни один файл проекта не совпадает байт в байт с файлом из папки референсов.

Как работает:
1. Индекс референсов: размер -> пути (только метаданные, файлы не читаются). Кэш в build/refs_index.json,
   пересобирается, если папка референсов изменилась (по времени изменения корня и числу файлов) или с ключом --rebuild.
2. Для каждого файла проекта (кроме .godot, build, .git) ищутся файлы референсов того же размера; при совпадении
   сравниваются хэши SHA-1. Совпал хэш — это копия, проверка падает (код 1).
3. Плюс совпадение по имени файла (без учёта регистра) для медиа-файлов — предупреждение, не ошибка.
4. Ни один файл игры (скрипты, шейдеры, данные, сцены, ресурсы, настройки проекта) не ссылается на папку референсов
   (строка «Work_Refs» или «Work Refs»): игра не читает ничего оттуда ни в редакторе, ни в сборке. Документы (.md),
   инструменты (tools/) и навыки (.claude/) упоминать её могут. Эта часть работает и без папки референсов.

Ограничение: пересохранённую или перекодированную копию (другой формат, другое сжатие) байтовая сверка не ловит.
Поэтому правило §1 соблюдается руками, а эта проверка — страховка от прямого копирования.

Запуск: python -I tools/check_refs_clean.py [--refs C:/Work_Refs] [--rebuild]
Нет папки референсов (другой компьютер) — предупреждение и код 0.
"""
import hashlib
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REFS = "C:/Work_Refs"
SKIP_DIRS = {".godot", "build", ".git", "__pycache__"}
MEDIA = {".png", ".jpg", ".jpeg", ".tga", ".dds", ".wav", ".ogg", ".mp3", ".obj", ".gltf", ".glb", ".fbx",
         ".ttf", ".otf", ".shader", ".fx", ".bin", ".mp4"}
MIN_SIZE = 256   # совсем мелкие файлы совпадают по размеру случайно и ничего не значат


def sha1(path):
    h = hashlib.sha1()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def build_index(refs):
    by_size, by_name, count = {}, {}, 0
    for d, dirs, files in os.walk(refs):
        for fn in files:
            p = os.path.join(d, fn)
            try:
                sz = os.path.getsize(p)
            except OSError:
                continue
            count += 1
            if sz >= MIN_SIZE:
                by_size.setdefault(str(sz), []).append(p)
            if os.path.splitext(fn)[1].lower() in MEDIA:
                by_name.setdefault(fn.lower(), []).append(p)
    return {"refs": refs, "stamp": os.path.getmtime(refs), "count": count, "by_size": by_size, "by_name": by_name}


GAME_EXT = {".gd", ".gdshader", ".gdshaderinc", ".json", ".tscn", ".tres", ".cfg", ".godot", ".import", ".dtl", ".csv"}
LINK_SKIP_DIRS = SKIP_DIRS | {"tools", "docs", ".claude", "addons"}


def find_links():
    """Файлы игры, где упомянута папка референсов (прямая ссылка на чужие файлы)."""
    bad = []
    for d, dirs, files in os.walk(ROOT):
        dirs[:] = [x for x in dirs if x not in LINK_SKIP_DIRS]
        for fn in files:
            if os.path.splitext(fn)[1].lower() not in GAME_EXT:
                continue
            p = os.path.join(d, fn)
            try:
                text = open(p, encoding="utf-8", errors="ignore").read()
            except OSError:
                continue
            low = text.lower()
            if "work_refs" in low or "work refs" in low:
                bad.append(os.path.relpath(p, ROOT).replace("\\", "/"))
    return bad


def main():
    try:
        sys.stdout.reconfigure(encoding="utf-8")
    except AttributeError:
        pass
    args = sys.argv[1:]
    refs = args[args.index("--refs") + 1] if "--refs" in args else REFS
    links = find_links()
    for rel in links:
        print(f"[refs] ОШИБКА: файл игры ссылается на папку референсов: {rel}")
    if links:
        print(f"[refs] ссылок на референсы: {len(links)}. Игра не должна ничего брать оттуда (GAME_BIBLE.md §1).")
        return 1
    print("[refs] ссылок на папку референсов в файлах игры нет")
    if not os.path.isdir(refs):
        print(f"[refs] папки референсов нет ({refs}) — сверка копий пропущена")
        return 0
    cache = os.path.join(ROOT, "build", "refs_index.json")
    idx = None
    if "--rebuild" not in args and os.path.exists(cache):
        try:
            idx = json.load(open(cache, encoding="utf-8"))
            if idx.get("refs") != refs or idx.get("stamp") != os.path.getmtime(refs):
                idx = None
        except (OSError, ValueError):
            idx = None
    if idx is None:
        print("[refs] строю индекс референсов (один раз)...")
        idx = build_index(refs)
        os.makedirs(os.path.dirname(cache), exist_ok=True)
        json.dump(idx, open(cache, "w", encoding="utf-8"))
    print(f"[refs] в индексе {idx['count']} файлов референсов")

    hash_cache = {}
    copies, same_names, checked = [], [], 0
    for d, dirs, files in os.walk(ROOT):
        dirs[:] = [x for x in dirs if x not in SKIP_DIRS]
        for fn in files:
            p = os.path.join(d, fn)
            rel = os.path.relpath(p, ROOT).replace("\\", "/")
            sz = os.path.getsize(p)
            checked += 1
            cands = idx["by_size"].get(str(sz), []) if sz >= MIN_SIZE else []
            if cands:
                mine = sha1(p)
                for c in cands:
                    if c not in hash_cache:
                        try:
                            hash_cache[c] = sha1(c)
                        except OSError:
                            hash_cache[c] = ""
                    if hash_cache[c] == mine:
                        copies.append((rel, c))
            if os.path.splitext(fn)[1].lower() in MEDIA and fn.lower() in idx["by_name"]:
                same_names.append((rel, idx["by_name"][fn.lower()][0]))
    print(f"[refs] проверено файлов проекта: {checked}")
    for rel, c in same_names:
        print(f"[refs] предупреждение: имя совпадает с референсом: {rel}  ~  {c}")
    for rel, c in copies:
        print(f"[refs] ОШИБКА: файл проекта — копия референса: {rel}  ==  {c}")
    if copies:
        print(f"[refs] найдено копий: {len(copies)}. Убери их из проекта (GAME_BIBLE.md §1).")
        return 1
    print("[refs] копий референсов в проекте нет")
    return 0


if __name__ == "__main__":
    sys.exit(main())

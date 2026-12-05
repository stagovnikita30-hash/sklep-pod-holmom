# Склеп под холмом

3D экшен-приключение на **Godot 4.7.2** для **Dungeon GameJam SU 2026**.
Бой мечом и щитом с парированием и контратакой, захват и бросок врагов, метательные кинжалы с рикошетом,
магия на клавишах, деревня и открытый мир вокруг холма, склеп и пещеры с головоломками и боссами.
Мир, герои и сюжет — свои.

Что внутри:

- деревня с жителями, разговорами и заданиями, конь и овёс, Дальние земли вокруг холма;
- подземелье «Инкубатор» с головоломками («Дешифровка» и другие) и босс «Жертва» с выбором на 10 % здоровья;
- живая вода (реки, озеро, пруд, подземные лужи), мягкие тени, закатный туман и лучи солнца;
- три режима качества картинки: «Производительность», «Среднее», «Высокое / Шейдерпак» (Настройки → «Качество картинки»).

## Скачать и играть (Windows)

1. Откройте страницу [Releases](https://github.com/stagovnikita30-hash/sklep-pod-holmom/releases/latest)
   и скачайте архив `Sklep_pod_holmom_windows.zip`.
2. Распакуйте архив в любую папку и запустите `Sklep_pod_holmom.exe`.

Программа не подписана, поэтому Windows может показать предупреждение «Windows защитила ваш компьютер».
Нажмите «Подробнее» → «Выполнить в любом случае». Если включено «Интеллектуальное управление приложениями»
(Smart App Control) и запуск запрещён, скачайте со страницы релиза второй архив `Sklep_pod_holmom_pck.zip`:
файл `Sklep_pod_holmom.pck` из него открывает официальная подписанная программа Godot 4.7.2
(скачать с [godotengine.org](https://godotengine.org/download/archive/4.7.2-stable/)):

```
Godot_v4.7.2-stable_win64.exe --main-pack Sklep_pod_holmom.pck
```

Нужна видеокарта с поддержкой Vulkan (рендер Forward+).

## Управление

| Клавиша | Действие |
|---|---|
| WASD / стрелки | идти |
| Мышь | камера |
| Shift | бег |
| Пробел | перекат |
| C | прыжок (с края на бегу герой прыгает сам) |
| R | рывок-уклон |
| Tab, колесо или средняя кнопка мыши | захват цели |
| ЛКМ | удар мечом (до трёх подряд), зажать — сильный удар |
| ПКМ | щит; в момент удара врага — парирование, затем ЛКМ — контратака |
| F | захват ошеломлённого врага, ещё раз F — бросок |
| V | метательный кинжал: держать — прицел с рикошетом, отпустить — бросок |
| 1–5 | заклинания: огонь, ветер, оберег, лечение, голем |
| Q | зелье |
| E | говорить, открыть, поднять, нажать рычаг |
| Esc | пауза |

Поддерживается геймпад. Полная подсказка — в главном меню, пункт «Как играть».

## Запуск из исходников

1. Установите [Godot 4.7.2](https://godotengine.org/download/archive/4.7.2-stable/) (обычная версия, не .NET).
2. Склонируйте репозиторий и откройте папку в Godot (`project.godot`), нажмите F5.

Полезные параметры запуска (после `--`):

- `--level=combat_lab` — сразу на боевую арену (все типы врагов, босс, кинжалы);
- `--level=crypt`, `--level=world` — сразу в склеп или в мир;
- `--level=overworld --spawn=village` — Дальние земли; `--level=dungeon_lab` — подземелье «Инкубатор»;
- `--fps` — счётчик кадров.

Проверки и сборка:

- `tools\check.bat` — импорт и все автотесты;
- `tools\scenarios.bat` — сценарии с автопилотом;
- `tools\build.bat` — сборка `.exe` и `.pck` в `build\` (нужны шаблоны экспорта Godot 4.7.2).

## Документы

- [GAME_BIBLE.md](GAME_BIBLE.md) — правила проекта и мира;
- [ROADMAP.md](ROADMAP.md) — этапы и что сделано;
- [COMBAT_AND_AI.md](COMBAT_AND_AI.md) — бой, враги, ИИ;
- [STORY_AND_QUESTS.md](STORY_AND_QUESTS.md) — сюжет и задания;
- [WORLD_GEN_PLAN.md](WORLD_GEN_PLAN.md) — генерация мира;
- [SHADERS_AND_POLISH.md](SHADERS_AND_POLISH.md) — вода, свет, туман, пресеты качества;
- [docs/THIRD_PARTY.md](docs/THIRD_PARTY.md) — все сторонние материалы и лицензии.

## Сторонние материалы

Полный список — в [docs/THIRD_PARTY.md](docs/THIRD_PARTY.md). Коротко:

- движок [Godot Engine](https://godotengine.org) — MIT;
- персонажи и часть построек — свои модели команды (эскизы → изображения Gemini и ChatGPT → объём Hunyuan3D),
  скелет и анимации [KayKit](https://kaylousberg.com) (Kay Lousberg) — CC0;
- модели окружения [KayKit](https://kaylousberg.com) — CC0;
- текстуры и небо [Poly Haven](https://polyhaven.com) — CC0;
- анимации Universal Animation Library ([Quaternius](https://quaternius.com)) — CC0;
- шрифт Alegreya (The Alegreya Project Authors) — SIL Open Font License 1.1;
- аддон [Dialogic](https://github.com/dialogic-godot/dialogic) — MIT;
- музыка — RandomMind («The Old Tower Inn», «Exploration», «Battle», «The Bard's Tale», «Lament for a Warrior's Soul»)
  и cynicmusic («Battle Theme A»), [opengameart.org](https://opengameart.org), CC0;
- звуки цепей, дверей и смерти — rubberduck, Kenney, bart, w.forster, Badre-Eddine, thebardofblasphemy
  ([opengameart.org](https://opengameart.org)), CC0;
- озвучка персонажей записана заранее голосами Gemini TTS (сгенерирована ИИ); во время игры сеть не нужна.

Часть звуков и эффектов — CC0, часть моделей персонажей сделана с помощью ИИ; откуда что взято — в
[docs/THIRD_PARTY.md](docs/THIRD_PARTY.md).

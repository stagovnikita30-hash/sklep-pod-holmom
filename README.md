# Склеп под холмом

3D экшен-приключение на **Godot 4.7.2** для **Dungeon GameJam SU 2026**.
Бой мечом и щитом с парированием и контратакой, захват и бросок врагов, метательные кинжалы с рикошетом,
магия на клавишах, деревня и открытый мир вокруг холма, склеп и пещеры с головоломками и боссами.
Мир, герои и сюжет — свои.

## Скачать и играть (Windows)

1. Откройте страницу [Releases](https://github.com/stagovnikita30-hash/sklep-pod-holmom/releases/latest)
   и скачайте архив `Sklep_pod_holmom_windows.zip`.
2. Распакуйте архив в любую папку и запустите `Sklep_pod_holmom.exe`.

Программа не подписана, поэтому Windows может показать предупреждение «Windows защитила ваш компьютер».
Нажмите «Подробнее» → «Выполнить в любом случае». Если включено «Интеллектуальное управление приложениями»
(Smart App Control) и запуск запрещён, используйте второй способ из архива: файл `Sklep_pod_holmom.pck` открывает
официальная подписанная программа Godot 4.7.2 (скачать с [godotengine.org](https://godotengine.org/download/archive/4.7.2-stable/)):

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
- [docs/THIRD_PARTY.md](docs/THIRD_PARTY.md) — все сторонние материалы и лицензии.

## Сторонние материалы

Полный список — в [docs/THIRD_PARTY.md](docs/THIRD_PARTY.md). Коротко:

- движок [Godot Engine](https://godotengine.org) — MIT;
- модели [KayKit](https://kaylousberg.com) (Kay Lousberg) — CC0;
- текстуры и небо [Poly Haven](https://polyhaven.com) — CC0;
- анимации Universal Animation Library ([Quaternius](https://quaternius.com)) — CC0;
- шрифт Alegreya (The Alegreya Project Authors) — SIL Open Font License 1.1;
- аддон [Dialogic](https://github.com/dialogic-godot/dialogic) — MIT;
- музыка главного меню «Ashbringer» — William Hector,
  [opengameart.org](https://opengameart.org/content/ashbringer-epic-main-menu-theme), CC-BY 4.0;
- озвучка персонажей записана заранее голосами Gemini TTS (сгенерирована ИИ); во время игры сеть не нужна.

Часть звуков и эффектов — CC0, часть моделей персонажей сделана с помощью ИИ; откуда что взято — в
[docs/THIRD_PARTY.md](docs/THIRD_PARTY.md).

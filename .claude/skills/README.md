# Навыки Claude Code для этого проекта

Скопированы 23.11.2026 после чтения (это инструкции для Claude, в игру не попадают). Обновлять вручную, перечитав изменения.

| Навыки | Источник | Версия | Лицензия |
|---|---|---|---|
| godot-gdscript, godot-3d-essentials, godot-animation, godot-physics, godot-nodes-scenes, godot-resources, godot-shaders, godot-signals-groups, godot-ui-control, godot-audio, godot-export, godot-gdscript-headless-testing, game-feel, camera-systems, input-systems, level-design, dialogue-systems, save-systems, game-ai | https://github.com/gamedev-skills/awesome-gamedev-agent-skills | c6ca6c4 | Apache-2.0 (`_licenses/`) |
| godot-grill, state-machine, component-system | https://github.com/jame581/godotprompter | 426e8ab | MIT (`_licenses/`) |

Не брали: роутер (проект только на Godot), навыки других движков, «студию из 49 агентов».

В наборе есть `godot-nodes-scenes/scripts/check_godot_project.py` — проверка битых путей, uid и узлов
в `.tscn`/`.tres` (по описанию только читает). Это скачанный код: запускать только с разрешения капитана.
Пока не подключён к `tools/check.bat`.

Ссылки внутри godot-grill на другие навыки godotprompter (godot-brainstorming и т. п.) не установлены — это нормально.

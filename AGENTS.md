# AGENTS.md — caustic для opencode-агента

C-фреймворк для уникальных bld.tlигр: raylib + cimgui, ECS (`koh_ecs`), сцены
(`koh_stages`), физика box2c (`koh_b2`) и box3d (v0.1.0).
Кросс-компиляция: linux, win (MinGW), wasm (Emscripten), android (NDK).
Комментарии, коммиты и объяснения — на русском.

## Структура

- `src/` — исходники фреймворка (C); `koh_src/` — libkoh (C++)
- `tl_src/` — система сборки (Teal); `tl_dst/` — скомпилированный Lua
  (запускается именно он)
- `tl_src/modules.tl` — реестр ~40 сторонних зависимостей с пинами
  `git_commit`
- `modules_linux|wasm|windows|android/` — клоны зависимостей по платформам
- `legacy/` — законсервированные исходники (не собираются)
- `notes/` — архив идей и рабочих заметок (не документация)
- `koh` — bash-обёртка: проверяет `CAUSTIC_PATH`, настраивает luarocks-пути,
  запускает `lua5.4 tl_dst/caustic.lua "$@"`
- `selftest.lua` — список тест-проектов; каталоги `~/caustic-test-*`
  лежат плоско рядом с `~/caustic` (`CAUSTIC_PATH/../<dir>`)
- `bld.lua` — конфиг сборки проекта/фреймворка (artifact, src, kind,
  dependencies, codegen, dist …)

## Окружение

- `CAUSTIC_PATH` — путь к корню caustic, обязателен (koh без него падает)
- lua5.4 + luarocks + cyan (Teal), gcc + mold, cmake
- wasm: emcc из EMSDK; win: `x86_64-w64-mingw32-*`; android: NDK

## Пайплайн Teal → Lua (критично)

Исходник системы сборки — `tl_src/*.tl`, запускается — `tl_dst/*.lua`.
**После любой правки `tl_src/*.tl` обязательно `cyan build`** (из корня
caustic; tlconfig.lua: `tl_src` → `tl_dst`), иначе работает старый Lua
и «правка не действует».
В проектах-потребителях (в т.ч. `~/caustic-test-*`) то же с `bld.tl` →
`cyan build` в каталоге проекта → `bld.lua`. В корне caustic `bld.lua`
правится напрямую.

## Архитектура (src/)

`koh_ecs.h` — ECS; `koh_stages.h` — сцены (init/enter/leave/update/draw/
gui); `koh_b2.h` — физика box2c (box3d подключён без обёртки, тест —
`caustic-test-b3`); `koh_input.h` — ввод; `koh_camera.h` — камера;
`koh_tmr.h` — таймеры; `koh_resource.h` — кэш/асинхронная загрузка
ресурсов; `koh_routine.h` — рутины (цвета, значения → строки);
`koh_lua.h` — скриптинг.

## Команды koh

Запуск: `~/caustic/koh <команда>`; `--help` у команды показывает опции.

| Команда | Назначение |
|---|---|
| `make [-t T] [--dry-run]` | сборка libcaustic/проекта или список пересборки без изменений |
| `run [-t T]` | сборка + запуск артефакта; args после `--` |
| `init -t <T> [-n <модуль>]` | клон зависимостей по пинам; `-t` обязателен |
| `build [-t T] [-n <модуль>]` | сборка сторонних модулей; `-t` по умолчанию linux |
| `doctor [-t T]` | проверка окружения для init/build/make (по умолчанию linux) |
| `deps [-f]` | список зависимостей (`-f` — подробно) |
| `project -n <имя>` | создать проект из шаблона (интерактивно спрашивает artifact) |
| `stage [-n <имя>] [-p <префикс>]` | создать сцену; без опций спрашивает имя и префикс |
| `unit -n <имя>` | создать и прогнать munit-тест, зарегистрировать в selftest.lua |
| `selftest [--timeout N] [-f] [-n <имя>] [--list]` | тесты selftest.lua; `-f` — tests/*.sh |
| `test` | нативный тест; команда помечена в коде как недоделанная |
| `clean` | удалить объектники, кэш и бинарники |
| `dist` | скопировать artifact и assets в `dist/` |
| `ast [-t T]` | компиляция с GCC `-fdump-tree-ssa` |
| `compile_commands [-t T]` / `compile_flags [-t T]` | файлы для clangd |
| `ctags [-t T]` | записать `tags.jsonl` |
| `cppcheck [-e <шаблон>]` | статанализ проекта |
| `update -n <модуль>` | обновить модуль с резервной копией |
| `remove -n <модуль> -t <T>` | удалить модуль из дерева выбранной платформы |
| `snapshot` | записать `snapshot.lua` с конфигурацией модулей |
| `publish [-n <каталог>] [-b] [-y] [-r]` | публикация wasm на сайт; `-y` без подтверждения |
| `itch [-n <имя>] [-b] [-r]` | zip-дистрибутив для itch.io |
| `tg [-t T]` | сборка → zip/APK → Telegram-канал сборок |
| `profile [-c tbp\|hotspots\|memory] [-f]` | профилирование AMDuProf; args после `--` |
| `projects_make` | собрать проекты из `projects.lua` |
| `projects_status [-g]` | lazygit для projects.lua; `-g` — `git status` |
| `selftest_status` | lazygit для проектов из `selftest.lua` |
| `selftest_lg` | lazygit для изменённых тестов + `git push origin master` |
| `selftest_push` | `git push` для проектов из `selftest.lua` |

`doctor` проверяет команды, env и обязательные файлы toolchain, но не
требует уже скачанных `modules_<target>`.

`make --dry-run` — режим read-only: codegen не выполняется, проект и
libcaustic проверяются без компиляции, сохранения кэша, линковки и упаковки.
Сочетание `--dry-run -c` запрещено.

`koh tg`: креды `~/.config/koh/tg.env` (TG_API_ID/HASH/CHANNEL/PHONE),
первый вход `koh tg --login`, состав пакета: `koh tg -t <T> --check`.

Общие флаги сборки (make/run/tg): `-r` release, `-c` полная пересборка, `-a` без
ASan, `-H` headless raylib, `-p` время этапов, `-l` LTO, `--no-codegen`.
`run` пробрасывает код возврата артефакта и по умолчанию делает `reset`
терминала — **агенту всегда добавлять `--no-reset`** (и `-d` для gdb).

### Конфигурация bld.lua / bld.tl

Поля: `artifact` — имя артефакта; `main` — файл с main(); `src` — каталог
исходников; `kind` — 'app'/'shared'/'static'; `dependencies` /
`not_dependencies` — модули из modules.tl; `debug_define` /
`release_define` — макросы; `exclude_files` — исключения; `codegen` — шаги
кодогенерации; `dist` — состав пакета `koh tg`.

## Ловушки

- **Поиск bld.lua молча поднимается вверх до 20 уровней от cwd.** Запускай
  koh из каталога проекта; проверяй в выводе, какой cfg найден.
- **Интерактивные io.read()**: `project`, `stage`, `ctags`, `publish` ждут
  ввода — не годятся для неинтерактивного агента. `publish` обходится
  через `-y`.
- `koh init` требует `-t`. Ошибки части шагов глотаются pcall'ами
  (init/после_init, build per-dep, запуск теста в unit) — **ненулевой exit
  code не всегда означает провал**: смотри вывод и артефакты.
- **НЕ запускать `make` в `~/caustic/` напрямую** — это собирает утилиту
  koh. Только `./koh make`.
- `verify_dep_artifacts` (проверка `lib<name>.a` после build) есть только
  для linux.
- Новая зависимость: запись в `tl_src/modules.tl` по образцу box2c/box3d
  (**пин `git_commit` обязателен**) → `cyan build` →
  `koh init -t linux -n <имя>` → `koh build -t linux -n <имя>`.
- Тесты: расширять существующий `caustic-test-<имя>` или создавать
  `koh unit -n <новое>`. Правки тестов — в `~/caustic-test-*/`, сборка
  оттуда: `~/caustic/koh make`.

## Стиль C

C99/C11, таб-отступы, префикс `koh_`, заголовки `#pragma once`.
ImGui: persistent state — `ImGuiStorage`, не static переменные; паттерн
`koh_gui_combo` не использовать.
Из глобальных конвенций (`~/.config/opencode/AGENTS.md`): комментарии на русском;
строки ≤85 (жёсткий лимит 100); сигнатуры ≤120; константы — `enum`
вместо `#define`; метки igCheckbox/igSlider* — имя переменной; ссылки
`file:line` — относительные от cwd сессии. Новые файлы — через временный
файл + `mv`.

## Где почитать подробнее

- `notes/CLAUDE.md` — архив прежней документации (содержимое влито
  в этот файл)
- `selftest.lua` — актуальный список тест-проектов
- `.opencode/skills/` — скиллы, загружаются в сессии автоматически:
  `caustic-test-new`, `koh-selftest`, `caustic-sandbox`, `git-changelog`
- опции команд: `tl_src/caustic.tl`, `parser_setup`

## Чек-лист типовой задачи

| Задача | Действия |
|---|---|
| Правка системы сборки (`tl_src/*.tl`) | правка → **`cyan build`** → проверка `./koh <команда>` |
| Правка фреймворка (`src/`) | `./koh make` → `./koh selftest` |
| Запуск тест-проекта | `cd ~/caustic-test-<имя> && ~/caustic/koh run --no-reset` |
| Новый тест | `~/caustic/koh unit -n <имя>` из caustic |
| Новая зависимость | modules.tl (+пин) → `cyan build` → `koh init -t linux -n <имя>` → `koh build -t linux -n <имя>` |
| Навигация по коду | `./koh compile_commands` (clangd), `./koh ctags` |
| Публикация wasm | `koh publish -y` (интерактив обходится `-y`) |

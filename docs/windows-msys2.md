# Нативный koh в MSYS2 MINGW64

Документ описывает первые два этапа Windows-порта: запуск CLI, проверку
окружения и сборку минимального нативного теста. Целевая платформа остаётся
`win`, а host определяется отдельно. Linux-установщики и кросс-сборка из
Linux не изменяются.

## Требования

- Windows 10/11;
- MSYS2 с терминалом **MINGW64** (не MSYS, UCRT64, CLANG64 или Cygwin);
- MinGW-w64 GCC из `C:\msys64\mingw64`;
- git-репозиторий caustic на NTFS.

WSL не требуется ни для `koh`, ни для собираемых приложений. Его можно
использовать только для редактирования и git-операций. Сборку и `./cyan-msys2.sh`
выполняйте в MINGW64, не смешивая generated-файлы с отдельной WSL-сборкой.

## Установка

В терминале MINGW64, из корня caustic:

```bash
./install-deps-msys2.sh
export CAUSTIC_PATH="$(pwd -W)"
export PATH="$HOME/.luarocks/bin:$PATH"
./cyan-msys2.sh
```

Скрипт ставит pacman-пакеты GCC, Lua 5.4, LuaRocks, CMake, make, autotools,
libuv, curl, `fd`, `luajit` и `premake5`, затем локально устанавливает
LuaRocks-модули (`cyan`, `luv`, `lfs`, `argparse`, `dkjson` и остальные).
Полное обновление MSYS2 через `pacman -Syu` скрипт намеренно не выполняет.

LuaRocks создаёт в MINGW64 исполняемые обёртки `cyan.bat` и `tl.bat`.
`./cyan-msys2.sh` вызывает `cyan.bat build` и затем преобразует CRLF в LF
только у Teal-generated Lua, чтобы общий NTFS-клон оставался чистым в WSL.
Модуль `luv` собирается с системной libuv (`WITH_SHARED_LIBUV=ON`):
bundled-сборка libuv ошибочно подключает `src/unix/cygwin.c` и падает из-за
отсутствующего `sys/socket.h`.

Если Windows-переменная `HOME` указывает в корень диска (например `/c/`),
обёртка `koh` и установщик используют `USERPROFILE`, чтобы не создавать
`.luarocks` в `C:\`.

## Проверка первого этапа

```bash
./koh --help
./koh deps
./koh doctor -t win
```

`doctor` на Windows-host проверяет нативные `gcc`, `g++`, `ar` и `windres`.
Имена кросс-компиляторов `x86_64-w64-mingw32-*`, Linux-пути
`/usr/x86_64-w64-mingw32`, `toolchain-mingw64.cmake` и Wine для этого режима
не требуются.

Для Linux-host поведение прежнее: `koh doctor -t win` проверяет кросс-тулчейн
и CMake toolchain.

## Проверка второго этапа

Из корня caustic:

```bash
./koh init -t win
./koh build -t win
```

Пример минимального консольного теста, расположенного рядом с caustic:

```bash
cd ../caustic-test-strbuf
../caustic/koh make -t win
../caustic/koh run -t win --no-reset
```

Ожидаемый результат: `7 of 7 (100%) tests successful`. CMake использует
генератор `MSYS Makefiles`: `MinGW Makefiles` задаёт `SHELL=cmd.exe`, который
MSYS `make` вызывает с несовместимыми Unix-флагами.

Особенности порта:

- `host.run()`/`host.run_status()` запускают процессы через `luv.spawn` без
  предположения, что `os.execute()` вызывает bash;
- munit получает воспроизводимый из `modules.tl` патч: MinGW `tmpfile()`
  пытается создать файл в корне диска, поэтому используется
  `GetTempFileNameA` в текущем каталоге;
- `TMP` и `TEMP` в обёртке `koh` преобразуются в Windows-путь для
  нативных процессов;
- symlink `uthash/include -> src` на Windows заменяется путём `uthash/src`;
- SSH-URL `munit` и `rlImGui` заменены на HTTPS, пины коммитов не менялись.

## Пути и LuaRocks

`CAUSTIC_PATH` можно задавать в Unix-форме (`/c/dev/caustic`) или в
Windows-форме (`C:/dev/caustic`). Обёртка преобразует его для нативного Lua.
Bash-скрипт выбирает `lua5.4` на Linux и `lua` из пакета MINGW64 на Windows.

Локальные модули ставятся в `$HOME/.luarocks`. Пути к ним получаются только
через `luarocks path`; вручную добавлять `.dll` в `PATH` не нужно.

## Границы этапа

`cimplot`, `box3d` и `tcc` пока не имеют `build_win` и в Windows-сборку
проекта не входят. Повторная сборка/кэш, `clean`, `compile_commands`,
`compile_flags`, `unit`, полный `selftest` и запуск из пути с пробелами
относятся к следующему этапу и здесь не гарантируются.

Известное ограничение текущего кода: часть команд сборки всё ещё использует
shell-строки и Unix-утилиты. Их перевод на нативный Windows-режим выполняется
по мере адаптации конкретных зависимостей, без общего рефакторинга Linux-веток.

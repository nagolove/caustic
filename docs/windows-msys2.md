# Нативный koh в MSYS2 MINGW64

Документ описывает первый этап Windows-порта: запуск CLI и проверку
окружения. Целевая платформа остаётся `win`, а host определяется отдельно.
Linux-установщики и кросс-сборка из Linux не изменяются.

## Требования

- Windows 10/11;
- MSYS2 с терминалом **MINGW64** (не MSYS, UCRT64, CLANG64 или Cygwin);
- MinGW-w64 GCC из `C:\msys64\mingw64`;
- git-репозиторий caustic на NTFS.

WSL не требуется ни для `koh`, ни для собираемых приложений. Его можно
использовать только для редактирования и git-операций. Сборку и `cyan.bat build`
выполняйте в MINGW64, не смешивая generated-файлы с отдельной WSL-сборкой.

## Установка

В терминале MINGW64, из корня caustic:

```bash
./install-deps-msys2.sh
export CAUSTIC_PATH="$(pwd -W)"
export PATH="$HOME/.luarocks/bin:$PATH"
cyan.bat build
```

Скрипт ставит pacman-пакеты GCC, Lua 5.4, LuaRocks, CMake, make, autotools,
libuv и curl, затем локально устанавливает LuaRocks-модули (`cyan`, `luv`,
`lfs`, `argparse`, `dkjson` и остальные). Полное обновление MSYS2 через
`pacman -Syu` скрипт намеренно не выполняет.

LuaRocks создаёт в MINGW64 исполняемые обёртки `cyan.bat` и `tl.bat`, поэтому
из Bash вызывается `cyan.bat build`. Модуль `luv` собирается с системной
libuv (`WITH_SHARED_LIBUV=ON`): bundled-сборка libuv ошибочно подключает
`src/unix/cygwin.c` и падает из-за отсутствующего `sys/socket.h`.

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

## Пути и LuaRocks

`CAUSTIC_PATH` можно задавать в Unix-форме (`/c/dev/caustic`) или в
Windows-форме (`C:/dev/caustic`). Обёртка преобразует его для нативного Lua.
Bash-скрипт выбирает `lua5.4` на Linux и `lua` из пакета MINGW64 на Windows.

Локальные модули ставятся в `$HOME/.luarocks`. Пути к ним получаются только
через `luarocks path`; вручную добавлять `.dll` в `PATH` не нужно.

## Границы этапа

Пока не гарантируются `init -t win`, `build -t win`, `make -t win`, запуск
тестовых приложений и полный `selftest`. Они входят в следующие PR.
`fd`, `luajit` и `premake5` помечены в Windows `doctor` как предупреждения:
они нужны отдельным зависимостям/командам, но не запуску CLI.

Известное ограничение текущего кода: многие команды сборки всё ещё используют
shell-строки и Unix-утилиты. Их перевод на нативный Windows-режим выполняется
по мере адаптации конкретных зависимостей, без общего рефакторинга Linux-веток.

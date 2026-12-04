#!/usr/bin/env bash
# Установка системных зависимостей caustic (koh) на Ubuntu/Debian/РЕД ОС 8.
#
# Пакеты разбиты по важности:
#   Tier 1 — критичные, без них caustic не запустится
#   Tier 2 — нативные Lua-модули + заголовки raylib (полная функциональность)
#   Tier 3 — утилиты, вызываемые из tl_src/caustic.tl
#   Tier 4 — опциональные: кросс-компиляция WASM/Win, ускорение линковки
#   LuaRocks — общий блок после пакетного менеджера
#
# Дистрибутив:
#   --distro auto (по умолчанию) — по $ID из /etc/os-release
#   --distro ubuntu|debian       — apt-ветка (setup_ubuntu)
#   --distro redos                — РЕД ОС 8, dnf (setup_redos)
# Проверено на РЕД ОС 8.0.3 (образ registry.red-soft.ru/ubi8/ubi:8.0.3-261201).
# Для openSUSE/SUSE и Arch — caustic-setup.sh (setup_suse / setup_arch).
#
# Внешние утилиты (lazygit, AMDuProf, lmstudio) НЕ
# устанавливаются автоматически — их нет в репозиториях. См. README.md и
# финальный блок echo в конце скрипта.
# Codegen bld.lua использует bin2c.lua (чистый Lua) из корня caustic —
# внешняя утилита bin2c не требуется.
# premake5 — отдельный опциональный блок в конце скрипта (ubuntu — готовый
# бинарник из GitHub releases; redos — сборка из исходников: релизный
# бинарник требует glibc 2.38, в РЕД ОС 8 — glibc 2.36).

set -euo pipefail

# Печатать выполняемую команду оболочки
#set -x

# Разбор аргументов:
#   --yes/-y      — неинтерактивный режим (для CI): не задавать вопросов
#   --with-cross  — дополнительно ставить Tier 4 (кросс-компиляция WASM/Win)
#   --distro D    — ветка дистрибутива: auto|ubuntu|debian|redos
ASSUME_YES=0
WITH_CROSS=0
DISTRO="auto"
while [ $# -gt 0 ]; do
    case "$1" in
        -y|--yes)     ASSUME_YES=1 ;;
        --with-cross) WITH_CROSS=1 ;;
        --distro)     DISTRO="${2:?Ошибка: --distro требует значение}"; shift ;;
        --distro=*)   DISTRO="${1#*=}" ;;
        -h|--help)
            echo "Usage: install-deps.sh [--yes] [--with-cross]"
            echo "                      [--distro auto|ubuntu|debian|redos]"
            exit 0
            ;;
        *) echo "Неизвестный аргумент: $1"; exit 1 ;;
    esac
    shift
done
# apt без интерактивных промптов (выбор раскладки, конфиги и т.п.)
export DEBIAN_FRONTEND=noninteractive

# Определение дистрибутива
if [ "$DISTRO" = "auto" ]; then
    echo "Определение дистрибутива..."

    if [ -f /etc/os-release ]; then
        . /etc/os-release
    else
        echo "Не удалось определить дистрибутив. Файл /etc/os-release не найден."
        echo "Укажите ветку явно: --distro ubuntu|redos"
        exit 1
    fi

    case "$ID" in
        ubuntu|debian) DISTRO="ubuntu" ;;
        redos)         DISTRO="redos" ;;
        *)
            echo "Скрипт предназначен для Ubuntu/Debian/РЕД ОС. Текущий: $ID"
            echo "Для openSUSE/SUSE используйте caustic-setup.sh (setup_suse)."
            echo "Для Arch используйте caustic-setup.sh (setup_arch)."
            exit 1
            ;;
    esac
else
    # Явно указанная ветка; debian — синоним ubuntu (общая apt-ветка)
    case "$DISTRO" in
        debian) DISTRO="ubuntu" ;;
    esac
fi

case "$DISTRO" in
    ubuntu|redos) ;;
    *)
        echo "Неизвестное значение --distro: $DISTRO"
        echo "Допустимо: auto|ubuntu|debian|redos"
        exit 1
        ;;
esac

# В docker-контейнерах скрипт часто запускается от root без установленного
# sudo — тогда команды пакетного менеджера идут напрямую. Для обычного
# пользователя Ubuntu/Debian поведение не меняется: SUDO="sudo".
if [ "$(id -u)" = 0 ] && ! command -v sudo &>/dev/null; then
    SUDO=""
else
    SUDO="sudo"
fi

LUA_VER="5.4"

# {{{ setup_ubuntu — apt-ветка (Ubuntu/Debian), поведение как раньше

setup_ubuntu() {

echo "Обновление индекса пакетов apt..."
$SUDO apt update

# {{{ Tier 1 — критичные

echo
echo "=== Tier 1: критичные пакеты (без них caustic не запустится) ==="

# python3  -> python3    (нужен ряду сборок зависимостей при koh build)
# autoconf -> autoreconf (modules.tl:327  ./configure для physfs и др.)
# automake, libtool, libtool-bin — сопутствующие autoconf

$SUDO apt install -y \
    build-essential \
    gcc \
    g++ \
    binutils \
    make \
    git \
    cmake \
    pkg-config \
    lua5.4 \
    liblua5.4-dev \
    luarocks \
    xxd \
    ca-certificates \
    curl \
    unzip \
    python3 \
    autoconf \
    automake \
    libtool \
    libtool-bin \
    ;

# }}}

# {{{ Tier 2 — нативные LuaRocks + raylib

echo
echo "=== Tier 2: нативные Lua-модули и заголовки raylib ==="

# Заголовки для сборки нативных Lua-модулей через luarocks:
#   libcurl4-openssl-dev -> lua-curl     (caustic.tl:591  download_and_unpack_zip)
#   libuv1-dev           -> luv          (caustic.tl:61   uv.spawn, run_parallel_uv)
#   libzip-dev           -> lua-zip      (caustic.tl:604  zip.open в download_and_unpack_zip)
#
# Заголовки для сборки raylib из modules_linux/raylib/ (PLATFORM_DESKTOP):
#   libx11-dev libxcursor-dev libxinerama-dev libxi-dev libxrandr-dev
#   libxext-dev libxxf86vm-dev libgl-dev libasound2-dev

# luajit       -> luajit    (cimgui/generator/generator.sh:79,
#                            cimplot/generator/generator.sh:75 —
#                            генерация C-биндингов ImGui при koh build)

$SUDO apt install -y \
    libcurl4-openssl-dev \
    libuv1-dev \
    libzip-dev \
    zlib1g-dev \
    libx11-dev \
    libxcursor-dev \
    libxinerama-dev \
    libxi-dev \
    libxrandr-dev \
    libxext-dev \
    libxxf86vm-dev \
    libgl-dev \
    libasound2-dev \
    luajit \
    ;

# }}}

# {{{ Tier 3 — утилиты, вызываемые из caustic.tl

echo
echo "=== Tier 3: утилиты, используемые системой сборки ==="

# fd-find       -> fd       (modules.tl:86, utils.tl:437, gen_tl_dst.sh)
# ripgrep       -> rg       (gen_tl_dst.sh:46)
# universal-ctags -> ctags  (caustic.tl:4414  actions.ctags)
# cppcheck      -> cppcheck (caustic.tl:4236  actions.cppcheck)
# ninja-build   -> ninja    (caustic.tl:4177  actions.ninja)
# rsync         -> rsync    (caustic.tl:2040  backup() в actions.update)
# gdb           -> gdb      (caustic.tl:3624  actions.run -d)

$SUDO apt install -y \
    fd-find \
    ripgrep \
    universal-ctags \
    cppcheck \
    ninja-build \
    rsync \
    gdb \
    ;

# На Debian/Ubuntu пакет fd-find ставит бинарник как `fdfind`,
# а в коде caustic вызывается `fd`. Создаём symlink в /usr/local/bin.
if ! command -v fd &>/dev/null; then
    if command -v fdfind &>/dev/null; then
        echo "Создание symlink: /usr/local/bin/fd -> $(command -v fdfind)"
        $SUDO ln -sf "$(command -v fdfind)" /usr/local/bin/fd
    else
        echo "Внимание: fdfind не найден после установки fd-find."
    fi
fi

}

# }}}

# {{{ setup_redos — dnf-ветка (РЕД ОС 8)

setup_redos() {

# {{{ Tier 1 — критичные

echo
echo "=== Tier 1: критичные пакеты (без них caustic не запустится) ==="

# Соответствие apt → dnf (проверено на РЕД ОС 8.0.3, dnf 4.17):
#   build-essential → gcc gcc-c++ binutils make (gcc 13.3.1)
#   pkg-config      → pkgconf-pkg-config (даёт /usr/bin/pkg-config;
#                     сам pkgconf подтянется зависимостью)
#   lua5.4          → lua (мультиверсионность 5.4.4/5.4.7/5.4.8;
#                     бинарник называется `lua`, см. symlink ниже)
#   liblua5.4-dev   → lua-devel
#   xxd             → xxd (отдельный пакет vim 9.1, vim-common не нужен)
#   libtool-bin     → отдельного пакета нет, libtool достаточен
# luarocks в РЕД ОС 8 — версии 3.7.0 (в Ubuntu 24.04 — 3.8.0).
#
# libasan — отдельный RPM (в Ubuntu входит в состав gcc): рантайм ASan,
#   без него не линкуются debug-сборки (./koh make по умолчанию с ASan,
#   падение: ld: cannot find /usr/lib64/libasan.so.8.0.0).

# python3  -> python3    (нужен ряду сборок зависимостей при koh build)
# autoconf -> autoreconf (modules.tl:327  ./configure для physfs и др.)

$SUDO dnf install -y \
    gcc gcc-c++ binutils make \
    git cmake pkgconf-pkg-config \
    lua lua-devel luarocks xxd \
    ca-certificates curl unzip python3 \
    autoconf automake libtool \
    libasan \
    ;

# Обёртка koh (koh:44) запускает интерпретатор как `lua5.4`; пакет lua
# в РЕД ОС ставит бинарник /usr/bin/lua. Создаём symlink (проверив,
# что это действительно Lua 5.4 — в репо есть и старые версии).
if ! command -v lua5.4 &>/dev/null; then
    if command -v lua &>/dev/null && lua -v 2>&1 | grep -q "Lua 5\.4"; then
        echo "Создание symlink: /usr/local/bin/lua5.4 -> $(command -v lua)"
        $SUDO ln -sf "$(command -v lua)" /usr/local/bin/lua5.4
    else
        echo "Внимание: Lua 5.4 не найден — symlink lua5.4 не создан."
    fi
fi

# }}}

# {{{ Tier 2 — нативные LuaRocks + raylib

echo
echo "=== Tier 2: нативные Lua-модули и заголовки raylib ==="

# Соответствие заголовков (Ubuntu → РЕД ОС):
#   libcurl4-openssl-dev → libcurl-devel   (lua-curl, caustic.tl:591)
#   libuv1-dev           → libuv-devel     (luv, caustic.tl:61)
#   libzip-dev           → libzip-devel    (lua-zip, caustic.tl:604)
#   zlib1g-dev           → zlib-devel
#   libx11-dev libxcursor-dev libxinerama-dev libxi-dev libxrandr-dev
#     libxext-dev libxxf86vm-dev → libX11-devel libXcursor-devel
#     libXinerama-devel libXi-devel libXrandr-devel libXext-devel
#     libXxf86vm-devel           (сборка raylib, PLATFORM_DESKTOP)
#   libgl-dev            → mesa-libGL-devel
#   libasound2-dev       → alsa-lib-devel
#   luajit               → luajit (генерация биндингов ImGui при koh build)
#
# readline-devel — интерпретатор lua из modules_linux/lua линкуется
#   с -lreadline (в SUSE-ветке caustic-setup.sh:51 он тоже нужен).

$SUDO dnf install -y \
    libcurl-devel libuv-devel libzip-devel zlib-devel \
    libX11-devel libXcursor-devel libXinerama-devel libXi-devel \
    libXrandr-devel libXext-devel libXxf86vm-devel \
    mesa-libGL-devel alsa-lib-devel luajit \
    readline-devel \
    ;

# }}}

# {{{ Tier 3 — утилиты, вызываемые из caustic.tl

echo
echo "=== Tier 3: утилиты, используемые системой сборки ==="

# Соответствие утилит (Ubuntu → РЕД ОС):
#   fd-find          → fd-find (бинарник уже /usr/bin/fd — symlink
#                      НЕ нужен, в отличие от Debian/Ubuntu)
#   ripgrep          → ripgrep      (rg, gen_tl_dst.sh:46)
#   universal-ctags  → ctags (в РЕД ОС это Universal Ctags 5.9,
#                      https://ctags.io; caustic.tl:4414 actions.ctags)
#   cppcheck         → cppcheck     (caustic.tl:4236)
#   ninja-build      → ninja-build  (caustic.tl:4177)
#   rsync            → rsync        (caustic.tl:2040)
#   gdb              → gdb          (caustic.tl:3624)

$SUDO dnf install -y \
    fd-find \
    ripgrep \
    ctags \
    cppcheck \
    ninja-build \
    rsync \
    gdb \
    ;

# }}}

}

# }}}

# {{{ Tier 4 — опциональные (кросс-компиляция, ускорение)

tier4_ubuntu() {
    # mold — быстрый линковщик (упомянут в caustic.tl:2703 в комментарии,
    # CLAUDE.md: "linux — gcc + mold"). Опционально, работает и без него.
    #
    # emscripten — для `koh make -t wasm` и `koh publish`:
    #   caustic.tl:157  compiler_c.wasm = 'emcc'
    #   caustic.tl:144  cmake.wasm = 'emcmake cmake'
    #   caustic.tl:146  make.wasm = 'emmake make'
    #   caustic.tl:2618 wasm_flags
    #
    # mingw-w64 — для `koh make -t win`:
    #   caustic.tl:158        compiler_c.win = 'x86_64-w64-mingw32-gcc'
    #   toolchain-mingw64.cmake
    #   global.tl:139-153     cmake/make таблицы для target='win'

    $SUDO apt install -y \
        mold \
        emscripten \
        gcc-mingw-w64-x86-64 \
        g++-mingw-w64-x86-64 \
        binutils-mingw-w64-x86-64 \
        mingw-w64-x86-64-dev \
        ;
}

tier4_redos() {
    # В репозиториях РЕД ОС 8 нет emscripten (wasm), mingw-набор под
    # toolchain caustic (toolchain-mingw64.cmake) не проверялся —
    # кросс-таргеты на РЕД ОС не поддерживаются. Из Tier 4 доступен
    # только mold 2.1.0 (быстрый линковщик, опционален).
    echo "Внимание: emscripten/mingw (wasm/win) на РЕД ОС недоступны —"
    echo "ставится только mold (линковщик)."

    $SUDO dnf install -y \
        mold \
        ;
}

# }}}

# {{{ LuaRocks — нативные и pure-Lua модули (общий блок)

# Хелпер установки рока: идемпотентный + чистит отравленный кэш luarocks.
# luarocks 3.8.0 при timeout скачивания оставляет в кэше только
# .status/.timestamp/.unixtime без самого .rockspec — последующие запуски
# считают кэш валидным и падают на `cp: cannot stat ...rockspec`.
luarocks_install() {
    local rock="$1"; shift
    if luarocks --lua-version="$LUA_VER" show --local "$rock" >/dev/null 2>&1; then
        echo "luarocks: $rock уже установлен — пропуск"
        return 0
    fi
    local cache_dir="$HOME/.cache/luarocks/https___luarocks.org"
    if [ -d "$cache_dir" ]; then
        local f base
        for f in "$cache_dir/${rock}"-*.rockspec.status \
                 "$cache_dir/${rock}"-*.rockspec.timestamp \
                 "$cache_dir/${rock}"-*.rockspec.unixtime; do
            [ -f "$f" ] || continue
            base="${f%.status}"; base="${base%.timestamp}"; base="${base%.unixtime}"
            if [ ! -f "$base" ]; then
                rm -f "$f"
                echo "luarocks: чистка отравленного кэша $(basename "$f")"
            fi
        done
    fi
    luarocks install "$rock" --local --lua-version="$LUA_VER" "$@"
}

install_luarocks_modules() {

echo
echo "=== LuaRocks: установка Lua-модулей (локально, lua-version=$LUA_VER) ==="

# После очистки caustic.tl (удалены require 'koh'/'xxhash'/'zlib'/'assist'/
# 'linenoise', AI-блок, posix.signal) нужны только:
#   caustic.tl: lua-curl(591 ленивый), lfs(52), luv(61), dkjson(46),
#     tabular(50), ansicolors(55), inspect(56), argparse(57), serpent(65)
#   cache.tl:   sha2(3) — blake3 для кэша сборки.
#               НЕ ставится через luarocks: рок `sha2` 0.2.0 (Daurnimator) —
#               C-биндинг к libcrypto (только sha256/sha512, без blake3) и
#               не компилируется на Lua 5.4 (luaL_putchar/luaL_openlib убраны).
#               Вместо него отвендорена pure-Lua версия Egor Skriptunoff
#               (pure_lua_SHA) с blake3 — она в tl_dst/sha2.lua и уже
#               резолвится через package.path (tl_dst/caustic.lua:24).
#   utils.tl:   linenoise(875) — опционален (pcall + fallback io.read),
#               НЕ устанавливается этим скриптом
# git — локальный модуль caustic (tl_src/git.tl), не через luarocks.

# lua-curl на Ubuntu требует явных путей к libcurl (setup.sh:166-168);
# на RPM-дистро заголовки в дефолтных /usr/include/curl — пути не нужны.
case "$DISTRO" in
    ubuntu)
        luarocks_install lua-curl \
            CURL_INCDIR=/usr/include/x86_64-linux-gnu \
            CURL_LIBDIR=/usr/lib/x86_64-linux-gnu
        ;;
    redos)
        luarocks_install lua-curl
        ;;
esac

luarocks_install serpent
luarocks_install tl
luarocks_install cyan
luarocks_install inspect
luarocks_install tabular
luarocks_install ansicolors
luarocks_install luafilesystem
luarocks_install luv
luarocks_install dkjson
luarocks_install argparse

}

# }}}

# {{{ premake5 — генератор сборки для libtess2 (modules.tl:841)

premake5_ubuntu() {
    _PREMAKE_VERSION="5.0.0-beta8"
    _PREMAKE_TARBALL="premake-${_PREMAKE_VERSION}-linux.tar.gz"
    _PREMAKE_URL="https://github.com/premake/premake-core/releases/download/v${_PREMAKE_VERSION}/${_PREMAKE_TARBALL}"
    _PREMAKE_TMP="$(mktemp -d)"

    echo "Загрузка: $_PREMAKE_URL"
    if curl -fsSL -o "$_PREMAKE_TMP/$_PREMAKE_TARBALL" "$_PREMAKE_URL"; then
        tar -xzf "$_PREMAKE_TMP/$_PREMAKE_TARBALL" -C "$_PREMAKE_TMP"
        $SUDO install -m755 "$_PREMAKE_TMP/premake5" /usr/local/bin/premake5
        echo "Установлен: $(premake5 --version 2>&1 | head -1)"
    else
        echo "Ошибка: не удалось скачать premake5."
        echo "Ручная установка: https://premake.github.io/download/"
    fi

    rm -rf "$_PREMAKE_TMP"
}

premake5_redos() {
    # Готовый бинарник premake5 из GitHub releases собран под glibc 2.38
    # и на РЕД ОС 8 (glibc 2.36) падает: `version 'GLIBC_2.38' not found`.
    # Поэтому собираем из исходников: bootstrap требует только gcc/make и
    # заголовки libuuid (в репо есть готовый premake-4.3 — слишком стар).
    $SUDO dnf install -y libuuid-devel

    local _VER="5.0.0-beta8"
    local _TMP
    _TMP="$(mktemp -d)"

    echo "Сборка premake5 ${_VER} из исходников (bootstrap)..."
    if git clone -q --depth 1 --branch "v${_VER}" \
        https://github.com/premake/premake-core.git "$_TMP/premake-core"
    then
        if make -C "$_TMP/premake-core" -f Bootstrap.mak linux 2>&1 | tail -2; then
            $SUDO install -m755 \
                "$_TMP/premake-core/bin/release/premake5" \
                /usr/local/bin/premake5
            echo "Установлен: $(premake5 --version 2>&1 | head -1)"
        else
            echo "Ошибка: bootstrap-сборка premake5 не удалась."
            echo "Ручная сборка: https://github.com/premake/premake-core"
        fi
    else
        echo "Ошибка: не удалось склонировать premake-core."
        echo "Ручная сборка: https://github.com/premake/premake-core"
    fi

    rm -rf "$_TMP"
}

# }}}

# {{{ Запуск: пакеты по дистрибутиву

case "$DISTRO" in
    ubuntu) setup_ubuntu ;;
    redos)  setup_redos ;;
esac

# }}}

# {{{ Tier 4 — вопрос и вызов ветки

echo
echo "=== Tier 4: опциональные пакеты (кросс-компиляция WASM/Win, mold) ==="
if [ "$ASSUME_YES" = 1 ]; then
    # в неинтерактивном режиме: ставим только при --with-cross, иначе пропуск
    _install_tier4=$([ "$WITH_CROSS" = 1 ] && echo y || echo n)
    echo "Неинтерактивно: Tier 4 = $_install_tier4"
else
    echo "Установить? [y/N] (по умолчанию — пропустить):"
    read -r _install_tier4
fi

if [ "${_install_tier4,,}" = "y" ] || [ "${_install_tier4,,}" = "yes" ]; then
    case "$DISTRO" in
        ubuntu) tier4_ubuntu ;;
        redos)  tier4_redos ;;
    esac
else
    echo "Tier 4 пропущен."
fi

# }}}

# {{{ LuaRocks

install_luarocks_modules

# }}}

# {{{ ~/.bashrc: CAUSTIC_PATH и PATH

echo
echo "=== Обновление ~/.bashrc ==="

BASHRC="$HOME/.bashrc"
if [ ! -f "$BASHRC" ]; then
    echo "Внимание: ~/.bashrc не найден, переменные CAUSTIC_PATH/PATH не добавлены."
else
    if ! grep -q 'CAUSTIC_PATH=' "$BASHRC"; then
        echo 'export CAUSTIC_PATH="$HOME/caustic"' >> "$BASHRC"
        echo "Добавлено: export CAUSTIC_PATH"
    fi
    if ! grep -q 'export PATH=.*\$CAUSTIC_PATH' "$BASHRC"; then
        echo 'export PATH="$CAUSTIC_PATH:$PATH"' >> "$BASHRC"
        echo "Добавлено: export PATH (с \$CAUSTIC_PATH)"
    fi
    # luarocks --local кладёт бинарники сюда (нужно для `cyan`/`tl`)
    if ! grep -q '\$HOME/.luarocks/bin' "$BASHRC"; then
        echo 'export PATH="$HOME/.luarocks/bin:$PATH"' >> "$BASHRC"
        echo "Добавлено: \$HOME/.luarocks/bin в PATH"
    fi
fi

# }}}

# {{{ Проверка доступности критичных инструментов

echo
echo "=== Проверка: tl, cyan, gcc ==="

# Ищем в PATH, а также в ~/.luarocks/bin (куда luarocks --local кладёт
# бинарники; может ещё не быть в PATH текущей сессии до `source ~/.bashrc`).
_check_bin() {
    local bin="$1"
    local path
    path=$(command -v "$bin" 2>/dev/null) || \
        path=$([ -x "$HOME/.luarocks/bin/$bin" ] && echo "$HOME/.luarocks/bin/$bin")
    if [ -n "$path" ]; then
        printf '  OK   %-6s -> %s\n' "$bin" "$path"
        return 0
    else
        printf '  FAIL %-6s (не найден в PATH и ~/.luarocks/bin)\n' "$bin"
        return 1
    fi
}

_check_missing=0
_check_bin tl    || _check_missing=1
_check_bin cyan  || _check_missing=1
_check_bin gcc   || _check_missing=1

if [ "$_check_missing" -ne 0 ]; then
    echo
    echo "Ошибка: один или несколько инструментов недоступны."
    echo "Выполните 'source ~/.bashrc' и перезапустите скрипт, если только что"
    echo "была установлена lua/luarocks. Иначе проверьте логи установки выше."
    exit 1
fi

# }}}

# {{{ premake5 — вопрос и вызов ветки

echo
echo "=== premake5: генератор сборки для libtess2 ==="
if [ "$ASSUME_YES" = 1 ]; then
    # premake5 нужен для libtess2 при koh build — в CI ставим без вопроса
    _install_premake5=y
    echo "Неинтерактивно: premake5 = y"
else
    echo "Установить premake5? [y/N] (по умолчанию — пропустить):"
    read -r _install_premake5
fi

if [ "${_install_premake5,,}" = "y" ] || [ "${_install_premake5,,}" = "yes" ]; then
    if command -v premake5 &>/dev/null; then
        echo "premake5 уже установлен: $(command -v premake5) — пропуск"
    elif [ "$(uname -m)" != "x86_64" ]; then
        echo "Внимание: premake5 на GitHub опубликован только для x86_64."
        echo "Текущая архитектура: $(uname -m). Ручная установка:"
        echo "  https://premake.github.io/download/"
    else
        case "$DISTRO" in
            ubuntu) premake5_ubuntu ;;
            redos)  premake5_redos ;;
        esac
    fi
else
    echo "premake5 пропущен. Нужен для libtess2 при koh build (modules.tl:841)."
    echo "Ручная установка: https://premake.github.io/download/"
fi

# }}}

echo
echo "Установка завершена."
echo
echo "Дальнейшие шаги:"
echo "  1. source ~/.bashrc"
echo "  2. cd \$CAUSTIC_PATH"
echo "  3. cyan build               # компиляция tl_src/*.tl -> tl_dst/*.lua"
echo "  4. koh init -t linux        # скачать зависимости (raylib, cimgui, ...)"
echo "  5. koh build -t linux       # собрать зависимости"
echo "  6. koh make                 # сборка libcaustic"
echo
echo "Codegen bld.lua использует bin2c.lua (чистый Lua) из корня caustic —"
echo "внешняя утилита bin2c больше не нужна."
echo
echo "Внешние утилиты (не в репозиториях дистрибутива, ставятся вручную):"
echo "  - lazygit:   https://github.com/jesseduffield/lazygit/releases"
echo "  - AMDuProf:  https://www.amd.com/en/developer/amduprof"
echo "  - lmstudio:  https://lmstudio.ai/"

#!/usr/bin/env bash
# Установка зависимостей koh для нативного MSYS2 MINGW64.
# Не заменяет Linux install-deps.sh и не устанавливает кросс-тулчейн.

set -euo pipefail

if [ "${MSYSTEM:-}" != "MINGW64" ]; then
    echo "Ошибка: запускайте скрипт из терминала MSYS2 MINGW64." >&2
    exit 1
fi

if [[ "${HOME:-}" =~ ^/[a-zA-Z]/?$ ]] && [ -n "${USERPROFILE:-}" ]; then
    HOME=$(cygpath -u "$USERPROFILE")
    export HOME
fi

LUA_VER="5.4"

packages=(
    git
    make
    autoconf
    automake
    libtool
    curl
    unzip
    mingw-w64-x86_64-gcc
    mingw-w64-x86_64-binutils
    mingw-w64-x86_64-cmake
    mingw-w64-x86_64-pkgconf
    mingw-w64-x86_64-python
    mingw-w64-x86_64-lua
    mingw-w64-x86_64-lua-luarocks
    mingw-w64-x86_64-libuv
    mingw-w64-x86_64-curl
    mingw-w64-x86_64-fd
    mingw-w64-x86_64-luajit
    mingw-w64-x86_64-premake
)

echo "=== pacman: инструменты MINGW64 ==="
pacman -S --needed --noconfirm "${packages[@]}"

export PATH="$HOME/.luarocks/bin:$PATH"

rock_install() {
    local rock="$1"
    shift
    if luarocks --lua-version="$LUA_VER" show --local "$rock" \
        >/dev/null 2>&1; then
        echo "luarocks: $rock уже установлен — пропуск"
    else
        luarocks --lua-version="$LUA_VER" install "$rock" --local "$@"
    fi
}

echo
echo "=== LuaRocks: локальные модули для Lua $LUA_VER ==="
rock_install serpent
rock_install tl
rock_install cyan
rock_install inspect
rock_install tabular
rock_install ansicolors
rock_install luafilesystem
rock_install luv WITH_SHARED_LIBUV=ON
rock_install dkjson
rock_install argparse
rock_install lua-curl \
    CURL_INCDIR="$(cygpath -m /mingw64/include)" \
    CURL_LIBDIR="$(cygpath -m /mingw64/lib)"

echo
echo "Готово. Проверка из корня caustic:"
echo "  export CAUSTIC_PATH=\$(pwd -W)"
echo "  export PATH=\"\$HOME/.luarocks/bin:\$PATH\""
echo "  ./cyan-msys2.sh"
echo "  ./koh doctor -t win"

-- Платформенный слой host: отделён от целевой платформы Target.
-- Здесь только операции, необходимые нативному запуску koh в MINGW64.

local lfs = require "lfs"

local enum Kind
    "linux"
    "windows"
end

local record Host
    kind: Kind
    is_windows: boolean
    exe_suffix: string
    shared_suffix: string
    home: string
    lua_command: string
    normalize: function(path: string): string
    is_root: function(path: string): boolean
    command_exists: function(name: string): boolean
end

local is_windows = package.config:sub(1, 1) == "\\"

local function normalize(path: string): string
    return (string.gsub(path, "\\", "/"))
end

local function is_root(path: string): boolean
    local p = normalize(path)
    return p == "/" or p == "//" or string.match(p, "^%a:/$") ~= nil
end

local function is_file(path: string): boolean
    local attr = lfs.attributes(path)
    return attr ~= nil and attr.mode == "file"
end

-- Не используем `command -v`: на нативном Windows Lua os.execute() вызывает
-- cmd.exe, а не bash. Проверка PATH через lfs одинаково работает на обоих host.
local function command_exists(name: string): boolean
    if string.find(name, "[/\\]") then
        return is_file(name)
    end

    local path = os.getenv("PATH") or ""
    local separator = is_windows and ";" or ":"
    local extensions = is_windows
        and { "", ".exe", ".cmd", ".bat" } or { "" }

    for dir in string.gmatch(
        path .. separator, "([^" .. separator .. "]*)" .. separator
    ) do
        if dir ~= "" then
            local prefix = normalize(dir) .. "/"
            for _, ext in ipairs(extensions) do
                if is_file(prefix .. name .. ext) then
                    return true
                end
            end
        end
    end
    return false
end

local home = os.getenv("HOME") or ""
if is_windows then
    local profile = os.getenv("USERPROFILE")
    -- В некоторых Windows-профилях HOME указывает в корень диска. Не создаём
    -- ~/.luarocks в C:/, если доступен настоящий каталог пользователя.
    if profile and profile ~= "" and
        (home == "" or string.match(normalize(home), "^%a:/$")) then
        home = profile
    end
    -- Bash передаёт HOME в Unix-форме; native Windows Lua ожидает C:/...
    local drive, tail = string.match(normalize(home), "^/(%a)/(.*)$")
    if drive then
        home = drive .. ":/" .. tail
    end
end

local lua_command = "lua5.4"
if is_windows and not command_exists(lua_command) then
    lua_command = "lua"
end

local M: Host = {
    kind = is_windows and "windows" or "linux",
    is_windows = is_windows,
    exe_suffix = is_windows and ".exe" or "",
    shared_suffix = is_windows and ".dll" or ".so",
    home = normalize(home),
    lua_command = lua_command,
    normalize = normalize,
    is_root = is_root,
    command_exists = command_exists,
}

return M

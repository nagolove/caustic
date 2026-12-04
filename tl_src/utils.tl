local lfs = require 'lfs'

require "global"
local chdir      = lfs.chdir
local tabular    = require "tabular".show
local format = string.format
local dir_stack: {string} = {}
local ansicolors = require 'ansicolors'
local insert     = table.insert
local inspect = require 'inspect'

-- Ключи таблицы по возрастанию: pairs() в Lua 5.4 даёт случайный порядок
-- при каждом запуске, а флаги компилятора должны быть стабильны (кэш)
local function sorted_keys<K>(t: {K:any}): {K}
    local keys: {K} = {}
    for k in pairs(t) do
        table.insert(keys, k)
    end
    table.sort(keys as {string})
    return keys
end

local function printc(...: string)
    print(ansicolors(table.concat({...})))
end

-- фатальная ошибка: сообщение в stderr и выход с кодом 1
local function die(msg: string)
    io.stderr:write(ansicolors("%{red}" .. msg .. "%{reset}") .. "\n")
    os.exit(1)
end

-- Удалить последнюю наклонную черту если она есть и путь не указывает в
-- корень файловой системы
local function remove_last_backslash(path: string): string
    if #path > 1 and string.sub(path, -1, -1) == "/" then
        return string.sub(path, 1, -1)
    end
    return path
end

--[[
local function remove_first_backslash(path: string): string
    if #path >= 1 and string.sub(path, 1, 1) == "/" then
        return string.sub(path, 2, -1)
    end
    return path
end
--]]

--[[
local function test_remove_first_backslash(s: string)
    print(s)
    print(remove_first_backslash(s))
    print("--------------")
end
test_remove_first_backslash("/")
test_remove_first_backslash("/fefe/efef/")
--]]

--[[
local function remove_double_slashes(s: string): string
    local rs = string.gsub(s, "//", "/")
    return rs
end
--]]

--[[
local function test_remove_double_slashes(s: string)
    print(s)
    print(remove_double_slashes(s))
    print("--------------")
end
test_remove_double_slashes("//home/nagolove/")
test_remove_double_slashes("////")
test_remove_double_slashes("/some/path/hi/")
test_remove_double_slashes("/some//path/hi/")
test_remove_double_slashes("/some///path/hi/")
test_remove_double_slashes("/x/y/z/")
--]]

local function shallow_copy<X>(a: X): X
    if type(a) == 'table' then
        local ret = {}
        for k, v in pairs(a as {any:any}) do
            ret[k] = v
        end
        return ret as X
    else
        return a
    end
end

local function deepcopy<X>(orig: X): X
    if type(orig) == 'table' then
        local copy: {X: X} = {}
        for orig_key, orig_value in pairs(orig as {X: X}) do
            if orig_key then
                copy[deepcopy(orig_key)] = deepcopy(orig_value)
            end
        end
        local mt = deepcopy(getmetatable(orig) as X)
        setmetatable(copy as X, mt as metatable<X>)
        return copy as X
    else -- number, string, boolean, etc
        return orig
    end
end

local function cat_file(fname: string)
    local ok, errmsg: boolean, string = pcall(function()
        local file = io.open(fname, "r")
        for line in file:lines() do
            print(line)
        end
    end)
    if not ok then
        print("cat_file: failed with", errmsg)
    end
end

-- В таблице исключаемых имен могут быть шаблоны string.match()
-- XXX: Делает поиск бесконечно глубоко, добавить поддержку глубины
local function filter_sources(path: string, exclude?: {string}): {string}

    local files: {string} = {}
    for file in lfs.dir(path) do
        local attrs = lfs.attributes(file)
        if attrs and attrs.mode == 'file' then
            table.insert(files, file)
        end
    end

    -- Наполнение идёт всегда; exclude применяется опционально. Раньше цикл
    -- был внутри `if exclude`, и при exclude == nil функция возвращала пустой
    -- список вместо всех файлов.
    local files_processed = {}
    for _, file in ipairs(files) do
        local found = false
        if exclude then
            for _, pat in ipairs(exclude) do
                -- сперва точное сравнение имени: в литералах с '-'/'.'
                -- (ecs-test-32.c) спецсимволы Lua-паттерна ломали исключение
                -- ('-' — ленивый квантификатор). Затем fallback на шаблон,
                -- чтобы сохранить задокументированную поддержку string.match.
                if file == pat or string.match(file, pat) then
                    found = true
                    break
                end
            end
        end
        if not found then
            table.insert(files_processed, file)
            if verbose then
                print(format("filter_sources: apply '%s'", file))
            end
        else
            if verbose then
                print(format("filter_sources: decline '%s'", file))
            end
        end
    end

    files = files_processed
    return files
end

--[[
local function filter_sources_cpp(
    path: string, cb: function(string), exclude: {string}
)
    filter_sources(".*%.cpp$", path, cb, exclude)
end
--]]

--[[
local function cp(from: string, to: string)
    print(format("copy '%s' to '%s'", from, to))
    local ok, errmsg: boolean, string = pcall(function()
        local _in = io.open(from, 'r')
        local _out = io.open(to, 'w')
        local content = _in:read("*a")
        _out:write(content)
    end)
    if not ok then
        print("cp() failed with", errmsg)
    end
    --io.popen("cp " .. from .. " " .. to)
end
--]]

-- Возвращает новую табличку, составленную из элементов таблицы a и таблицы b
local function merge_tables<X>(a: {X}, b: {X}): {X}
    local tmp = {}
    for _, v in ipairs(a) do
        table.insert(tmp, v)
    end
    for _, v in ipairs(b) do
        table.insert(tmp, v)
    end
    return tmp
end

--[[
local function caustic_path_substitute(s: {string}|string): {string}|string
    --print("caustic_path_substitute:", inspect(s))

    if type(s) == 'string' then
        local rs =  string.gsub(s as string, "$CAUSTIC_PATH", path_caustic)
        return remove_double_slashes(rs)
    elseif type(s) == 'table' then
        local tmp: {string} = {}
        for _, str in ipairs(s as {string}) do
            local rs = string.gsub(str, "$CAUSTIC_PATH", path_caustic)
            rs = remove_double_slashes(rs)
            table.insert(tmp, rs)
        end
        --print("caustic_path_substitute:")
        --print(inspect(tmp))
        return tmp
    else
        print(string.format("caustic_path_substitute: bad type %s for 's'", s))
    end
end
--]]

local function template_dirs(dirs: {string}, pattern: string): {string}
    local tmp: {string} = {}
    for _, v in ipairs(dirs) do
        table.insert(tmp, string.format(v, pattern))
    end
    return tmp
end

local function push_current_dir(): string
    local dir = lfs.currentdir()
    table.insert(dir_stack, dir)
    return dir
end

local function pop_dir(num?: integer)
    num = num or 0
    for _ = 0, num do
        lfs.chdir(table.remove(dir_stack, #dir_stack))
    end
end

-- TODO: Написать может быть
--➜  git rev-parse --is-inside-work-tree
--➜  git rev-parse --is-inside-git-dir 2>&1
--➜  git rev-parse --is-inside-git-dir 2>&1
--➜  git rev-parse --is-inside-git-dir 2>&1
--➜  git rev-parse --is-inside-work-tree 2>&1
--➜  git rev-parse --git-dir 2>&1  
-- source: https://stackoverflow.com/questions/2180270/check-if-current-directory-is-a-git-repository
--[[
local function git_is_repo(dirpath: string): boolean
end
--]]

local function git_is_repo_clean(
    dirpath: string, skip_unknown?: boolean
): boolean
    push_current_dir()
    lfs.chdir(dirpath)
    local pipe = io.popen("git status --porcelain", "r")
    local i = 0
    for line in pipe:lines() do
        if skip_unknown then
            if string.match(line, "^%?%?.*") then
                print("git_is_repo_clean:", line)
            else
                i = i + 1
            end
        else
            i = i + 1
        end

        if i > 0 then
            pop_dir()
            return false
        end

    end
    pop_dir()
    return true
end

--[[
local function test_git_is_repo_clean(dirpath: string)
    print(dirpath)
    print(tostring(git_is_repo_clean(dirpath)))
end

test_git_is_repo_clean(".")
test_git_is_repo_clean("3rd_party/genann/")
test_git_is_repo_clean("3rd_party/Chipmunk2D/")
--]]

local type RIpairs = function(): integer, any

-- Обратный ipairs() итератор
local function ripairs(t: {any}): RIpairs
    local i = #t + 1
    return function(): any, any
        while i - 1 > 0 do
            i = i - 1
            return i, t[i]
        end
    end
end

local function filter<G>(collection: {G}, cb: function(G): boolean): {G}
    local tmp = {}
    for _, v in ipairs(collection) do
        if cb(v) then
            table.insert(tmp, v)
        end
    end
    return tmp
end

local function assert_file(fname: string)
    local f = io.open(fname, "r")
    if not f then
        print(debug.traceback())
        os.exit(1)
    end
end

local argparse = require 'argparse'

local function do_parser_setup(
    parser: argparse.Parser, setup: {string:ParserSetup}
)
    local prnt = function(...:any) 
        local _ = table.unpack({...})
        --x = nil
    end

    prnt("do_parser_setup:")
    -- алфавитный порядок команд в --help
    local names: {string} = {}
    for cmd_name in pairs(setup) do
        insert(names, cmd_name)
    end
    table.sort(names)

    for _, cmd_name in ipairs(names) do
        local setup_tbl = setup[cmd_name]

        prnt("cmd_name", cmd_name)
        prnt("setup_tbl", inspect(setup_tbl))

        local p = parser:command(cmd_name)
        if setup_tbl.summary then
            prnt("add summary", setup_tbl.summary)
            p:summary(setup_tbl.summary)
        end
        -- argparse показывает summary только в списке команд, а в
        -- `koh <cmd> --help` — лишь description: summary идёт первой строкой
        local cmd_desc = setup_tbl.summary
        if setup_tbl.description then
            cmd_desc = cmd_desc and (cmd_desc .. "\n\n" .. setup_tbl.description)
                or setup_tbl.description
        end
        if cmd_desc then
            p:description(cmd_desc)
        end
        if setup_tbl.options then
            for _, option in ipairs(setup_tbl.options) do
                local name = option[1]
                assert(type(name) == "string")
                assert(type(option[2]) == "string", "нет описания у " .. name)
                prnt("add option", name)
                local opt = p:option(name, option[2])
                if #option > 2 then
                    opt:choices(table.move(option, 3, #option, 1, {}))
                elseif name == "-t" or name:match("^%-t ") then
                    opt:choices(targets_all as {string})
                end
            end
        end
        if setup_tbl.flags then
            for _, flag_tbl in ipairs(setup_tbl.flags) do
                assert(type(flag_tbl[1]) == "string")
                assert(type(flag_tbl[2]) == "string")
                prnt("add flag", flag_tbl[1], flag_tbl[2])
                p:flag(flag_tbl[1], flag_tbl[2])
            end
        end
        if setup_tbl.arguments then
            for _, argument_tbl in ipairs(setup_tbl.arguments) do
                assert(type(argument_tbl[1]) == "string")
                assert(type(argument_tbl[2]) == "string" or
                       type(argument_tbl[2]) == "number")
                prnt(
                    "add argument",
                    argument_tbl[1], argument_tbl[2]
                )
                local desc = argument_tbl[3] as string
                p:argument(
                    argument_tbl[1] as string, desc
                ):args(argument_tbl[2])
            end
        end
    end
end

local function cmd_do_execute(_cmd: string|{string}): boolean
    assert(type(_cmd) == 'string')
    local ok =  os.execute(_cmd as string)
    return not not ok

    --[[
-- NOTE: Не использовать io.popen() так могут быть проблемы с кодом возврата
    if verbose then
        os.execute("echo `pwd`")
    end
    if type(_cmd) == 'string' then
        if verbose then
            print('cmd_do:', _cmd)
        end
        if not os.execute(_cmd as string) then
            if verbose then
                print(format('cmd was failed "%s"', _cmd))
            end
            if errexit then
                os.exit(1)
            end
        end
    elseif (type(_cmd) == 'table') then
        for _, v in ipairs(_cmd as {string}) do
            if verbose then
                print('cmd_do', v)
            end
            if not os.execute(v) then
                if verbose then
                    print(format('cmd was failed "%s"', _cmd))
                end
                if errexit then
                    os.exit(1)
                end
            end
        end
    else
        print('Wrong type in cmd_do', type(_cmd))
        if errexit then
            os.exit(1)
        end
    end
    --]]
end

--------------------------------------------------------------
local cmd_do: function(cmd: string|{string}): boolean = cmd_do_execute

-- Мягкий запуск команды: возвращает true/false по коду возврата и
-- никогда не прерывает процесс. Для случаев, где неудача допустима
-- (удаление возможно отсутствующих файлов, опросные команды).
-- Принимает строку или список строк (выполняет все, успех — если все ок).
local function cmd_try(cmd: string|{string}): boolean
    if type(cmd) == 'string' then
        return os.execute(cmd as string) and true or false
    elseif type(cmd) == 'table' then
        local all_ok = true
        for _, v in ipairs(cmd as {string}) do
            if not os.execute(v) then
                all_ok = false
            end
        end
        return all_ok
    end
    return false
end

-- Проверяет, что fname — валидный статический архив (.a) под linux.
-- Используется код возврата `ar t` (binutils), без разбора текстового вывода.
local function test_artifact_a_linux(fname: string): boolean
    return os.execute("ar t " .. fname .. " >/dev/null 2>&1") and true or false
end

-- TODO: Проверка наличия fd
local function find_and_remove_cmake_cache()
    cmd_do('fd -HI "CMakeCache\\.txt" -x rm {}')
    cmd_do('fd -HI -t d "CMakeFiles" -x rm -rf {}')
    cmd_do('fd -HI "cmake_install\\.cmake" -x rm {}')
    cmd_do('fd -HI "CTestTestfile\\.cmake" -x rm {}')
end

--[[
local function get_deps_name_map(deps?: {Dependency}): {string: Dependency}
    assert(deps)
    local map = {}
    -- XXX: Что будет если deps == nil
    for _, dep in ipairs(deps) do
        if map[dep.name] then
            print("get_deps_name_map: name dublicated", dep.name)
            os.exit(1)
        end
        map[dep.name] = dep
    end
    return map
end
--]]

-- Сделать функцию для поиска строки в файле?
local function match_in_file(fname: string, pattern: string): boolean
    local f = io.open(fname)
    assert(f)
    local i = 0
    for l in f:lines() do
        i = i + 1
        if string.match(l, pattern) then
            return true
        end
    end
    --print("match_in_file:", i)
    return false
end

local pattern_begin = "{CAUSTIC_PASTE_BEGIN}"
local pattern_end   = "{CAUSTIC_PASTE_END}"

local function paste_from_one_to_other(
    src_fname: string, dst_fname: string,
    guard_coro?: thread 
)
    print(format(
        "paste_from_one_to_other: src_fname '%s', dst_fname '%s'",
        src_fname, dst_fname
    ))
    local file_src = io.open(src_fname, "r")
    local file_dst = io.open(dst_fname, "a+")

    assert(file_src)
    assert(file_dst)

    local in_block = false
    if guard_coro and type(guard_coro) == 'thread' then
        local _, msg = coroutine.resume(guard_coro) as (boolean, string)
        file_dst:write(msg)
    end

    for line in file_src:lines() do
        if string.match(line, pattern_begin) then
            in_block = true
        end

        if in_block then
            --printc("%{yellow}" .. line .. "%{reset}")
            file_dst:write(line .. "\n")
        end

        if in_block and string.match(line, pattern_end) then
            in_block = false
        end
    end

    if guard_coro and type(guard_coro) == 'thread' then
        local _, msg = coroutine.resume(guard_coro) as (boolean, string)
        file_dst:write(msg)
    end

    file_dst:close()
end

-- Тело функции для создания корутины которая за два прерывания возвращает
-- защитников включаемого файла
local function header_guard()
    local rnd_num = math.random(10000, 20000)

    coroutine.yield(table.concat({
        format("#ifndef GUARD_%s", rnd_num),
        format("#define GUARD_%s\n", rnd_num),
    }, "\n"))

    coroutine.yield("#endif\n")
end

-- read-only proxy with recursive wrapping and cycle/identity preservation
local function readonly<T>(root: T): T
  if type(root) ~= "table" then return root end

  -- weak-key cache: original table -> proxy
  local cache = setmetatable({}, { __mode = "k" })

  local function wrap(t: any): any
    if type(t) ~= "table" then return t end
    local hit = cache[t]
    if hit then return hit end

    local proxy: any -- forward-declare for closure

    local mt = {
      __index = function(_, k: any): any
        local v = (t as {any:any})[k]
        return (type(v) == "table") and wrap(v) or v
      end,
      __newindex = function()
        error("modules are read-only; use API to modify", 2)
      end,
      __pairs = function(): any, any, any
        local function iter(_, k: {any: any}): any, any
          local nk, nv = next(t as {any:any}, k)
          if nk == nil then return nil end
          if type(nv) == "table" then nv = wrap(nv) end
          return nk, nv
        end
        return iter, nil, nil
      end,
      __ipairs = function(): any, any, any
        local function iter(_, i: integer): any, any
          i = i + 1
          local v = (t as {any: integer})[i]
          if v == nil then return nil end
          if type(v) == "table" then v = wrap(v) as integer end
          return i, v
        end
        return iter, nil, 0
      end,
      __len = function(): integer return #(t as {any}) end,
      __metatable = "readonly", -- прячет метатаблицу
    }

    proxy = setmetatable({}, mt)
    cache[t] = proxy
    return proxy
  end

  return wrap(root) as T
end

local function test_readonly()
    local x = {
        p = {
            i = {
            }
        }
    }

    x.p.i[1] = 10
    local v1 = x.p.i[1]

    -- чтение и запись
    local ok, _ = pcall(function()
        local x_ro = readonly(x)
        local v2 = x_ro.p.i[1]
        assert(v1 == v2)
        x_ro.p.i[2] = "hehehe"
    end) as boolean, string

    assert(ok == false)

    if not ok then
        --print("test_readonly: errmsg", inspect(errmsg))
    end

    -- только чтение
    ok, _ = pcall(function()
        local x_ro = readonly(x)
        local v2 = x_ro.p.i[1]
        assert(v1 == v2)
        --x_ro.p.i[2] = "hehehe"
    end) as boolean, string

    assert(ok == true)


    -- 1) попытка rawset
    ok = pcall(function()
        local ro = readonly{ a = 1 }
        rawset(ro, "b", 2)   -- должно падать/НЕ менять источник
    end)
    assert(ok == true)
    --print("rawset test:", ok)  -- с прокси это будет TRUE => уязвимость

    ok = pcall(function()
        -- 2) table.insert
        local src = {1,2,3}
        local ro = readonly(src)
        table.insert(ro, 99)       -- изменит прокси-таблицу молча
        assert(#src == 3)          -- источник не меняется (рассинхрон)
    end)
    assert(ok == false)
end

test_readonly()

local function rec_remove_dir(dirname: string)
    --print('rec_remove_dir', dirname)
    local ok, errmsg: boolean, any

    --[[
    -- XXX Не работает проверка на незакрепленные изменения в гите.
    -- Проверять только если каталог является гит хранилищем
    ut.push_current_dir()
    ok, errmsg = chdir(dirname)
    if ok then
        if not ut.git_is_repo_clean(dirname) then
            local curdir = lfs.currentdir()
            local msg = format(
                "rec_remove_dir: git index is dirty '%s'", curdir
            )
            printc("%{red}" .. msg .. "%{reset}")
            ut.pop_dir()
            return
        end
        ut.pop_dir()
    else
        local msg = format(
            "rec_remove_dir: could not change directory to '%s'", dirname
        )
        printc("%{red}" .. msg .. "%{reset}")
        ut.pop_dir()
        return
    end
    --]]

    -- Попытка удалить пустой каталог
    ok, errmsg = lfs.rmdir(dirname)
    --print('rmdir', ok, errcode)
    if ok then
        print('rec_remove_dir', errmsg)
        return
    end

    ok = pcall(function()
        for k in lfs.dir(dirname) do
            if k ~= '.' and k ~= '..' then
                local path = dirname .. '/' .. k

                --local attrs = lfs.attributes(path)
                --if attrs and attrs.mode == 'file' then

                -- XXX:
                ok, errmsg = pcall(function()
                    os.remove(path)
                end) as (boolean, string)
                if not ok then
                    print(format(
                        "rec_remove_dir: could not remove file '%s' with %s",
                        path, errmsg
                    ))
                end
            end
        end
    end)

    if not ok then
        print("rec_remove_dir:", errmsg)
    end

    ok, errmsg = pcall(function()
        for k in lfs.dir(dirname) do
            if k ~= '.' and k ~= '..' then
                local path = dirname .. '/' .. k
                local attrs = lfs.attributes(path)
                if attrs then
                    print(path)
                    print(tabular(attrs))
                end
                if attrs and attrs.mode == 'directory' then
                    rec_remove_dir(path)
                end
            end
        end
    end) as boolean, string

    if not ok then
        print("rec_remove_dir:", errmsg)
    end

    ok, errmsg = lfs.rmdir(dirname)
end

local function _remove(path: string, dirnames: {string})
    push_current_dir()
    chdir(path)

    if not string.match(lfs.currentdir(), path) then
        print("Bad current directory")
        pop_dir()
        return
    end

    local ok, errmsg: boolean, string = pcall(function()
        for _, dirname in ipairs(dirnames) do
            print("_remove", dirname)
            rec_remove_dir(dirname)
        end
    end)

    if not ok then
        print("fail if rec_remove_dir", errmsg)
    end

    pop_dir()
end

-- Рекурсивно создать каталог по уровням (аналог mkdir -p). Уже
-- существующие уровни пропускаются
local function mkdir_p(path: string): boolean
    if path == "" then
        return true
    end
    local cur = "."
    if string.sub(path, 1, 1) == "/" then
        cur = ""
    end
    for part in string.gmatch(path, "[^/]+") do
        cur = cur .. "/" .. part
        if not lfs.attributes(cur) then
            local ok, errmsg = lfs.mkdir(cur)
            if not ok then
                print("mkdir_p:", cur, errmsg)
                return false
            end
        end
    end
    return true
end

-- Предупредить, если Teal-исходник новее соответствующего Lua или результат
-- ещё не сгенерирован. Проверка нефатальная и не запускает cyan сама.
local function warn_stale_tl(caustic_root: string): boolean
    local src_dir = caustic_root .. "/tl_src"
    local dst_dir = caustic_root .. "/tl_dst"
    if not lfs.attributes(src_dir) or not lfs.attributes(dst_dir) then
        return false
    end

    local stale: {string} = {}
    local ok = pcall(function()
        for fname in lfs.dir(src_dir) do
            if fname:match("%.tl$") and not fname:match("%.d%.tl$") then
                local src = src_dir .. "/" .. fname
                local dst = dst_dir .. "/" .. fname:gsub("%.tl$", ".lua")
                local src_mtime = lfs.attributes(src, "modification") as number
                local dst_mtime = lfs.attributes(dst, "modification") as number
                if src_mtime and (not dst_mtime or src_mtime > dst_mtime) then
                    insert(stale, fname)
                end
            end
        end
    end)
    if not ok or #stale == 0 then
        return false
    end

    table.sort(stale)
    local shown: {string} = {}
    for i = 1, math.min(#stale, 3) do
        insert(shown, stale[i])
    end
    local msg = table.concat(shown, ", ")
    if #stale > #shown then
        msg = msg .. format(" и ещё %d", #stale - #shown)
    end
    printc("%{yellow}koh: tl_src новее tl_dst: " .. msg .. "%{reset}")
    printc(format(
        "%%{yellow}koh: выполни: cd '%s' && cyan build%%{reset}",
        caustic_root
    ))
    return true
end

-- Каталог для бэкапов: env KOH_BAK_DIR, если не задан — ~/.cache/koh-bak.
-- Каталог (со всеми уровнями) создаётся при первом обращении, чтобы
-- бэкапы не появлялись в дереве проекта и не мусорили в git status
local function bak_dir(): string
    local dir = os.getenv("KOH_BAK_DIR")
    if not dir or dir == "" then
        dir = (os.getenv("HOME") or ".") .. "/.cache/koh-bak"
    end
    mkdir_p(dir)
    return dir
end

-- Уникальный путь внутри каталога бэкапов:
-- <KOH_BAK_DIR>/<базовое-имя-cwd-проекта>-<fname>-<таймстамп>.bak.
-- Имя файла очищаю от каталогов (слэши → подчёркивания), базовое имя
-- cwd различает бэкапы разных проектов с одинаковыми файлами,
-- таймстамп исключает коллизии при повторах в одну секунду
-- (тогда добавляется числовой суффикс)
local function bak_path(fname: string): string
    local cwd = lfs.currentdir() as string
    local base = string.match(cwd, "([^/]+)$") or cwd
    local clean = (string.gsub(fname, "/", "_"))
    local ts = os.date("%Y%m%d_%H%M%S")
    local path = format(
        "%s/%s-%s-%s.bak", bak_dir(), base, clean, ts
    )
    local num = 1
    while lfs.attributes(path) do
        num = num + 1
        path = format(
            "%s/%s-%s-%s-%d.bak", bak_dir(), base, clean, ts, num
        )
    end
    return path
end

-- Путь для бэкапа каталога (модуля) внутри каталога бэкапов:
-- <KOH_BAK_DIR>/<имя-каталога>-<таймстамп>
local function bak_dir_path(dirname: string): string
    local ts = os.date("%Y%m%d_%H%M%S")
    local path = format("%s/%s-%s", bak_dir(), dirname, ts)
    local num = 1
    while lfs.attributes(path) do
        num = num + 1
        path = format("%s/%s-%s-%d", bak_dir(), dirname, ts, num)
    end
    return path
end

-- Записать data в fname, а прежнее содержимое fname сохранить в бэкап
-- внутри KOH_BAK_DIR (см. bak_path). Сигнатура прежняя — вызывающие
-- не меняются
local function write_file_bak(fname: string, data: string): boolean
    local b = io.open(fname, "r")

    if b then
        local t: string = b:read("all")
        b:close()
        local path = bak_path(fname)
        local bf = io.open(path, "w")
        if bf then
            bf:write(t)
            bf:close()
        else
            print("write_file_bak: could not write", path)
            return false
        end
    end

    local f = io.open(fname, "w")
    if f then
        f:write(data)
        f:close()
    end

    return true
end

local function task_get_source(task: Task): string
    for i = 1, #task.args do
        if task.args[i] == "-c" then
            return task.args[i + 1]
        end
    end
    return nil
end

local function task_get_D(task: Task): {string}
    local defines = {}
    for _, a in ipairs(task.args) do
        local inc = string.match(a, "-D(.*)")
        if inc then
            insert(defines, a)
        end
    end
    return defines
end

local function task_get_includes(task: Task): {string}
    local includes = {}
    for _, a in ipairs(task.args) do
        local inc = string.match(a, "-I(.*)")
        if inc then
            insert(includes, a)
        end
    end
    return includes
end

local function task_get_output(task: Task): string
    for i = 1, #task.args do
        if task.args[i] == "-o" then
            return task.args[i + 1]
        end
    end
    return nil
end

-- Возвращает копию таблицы задания, но без -lбиблиотека и без групп 
-- -Wl,--start-group
local function task_remove_libs(task: Task): Task
    local copy = deepcopy(task)
    local args = copy.args
    local i = 1
    local in_group = false

    while i <= #args do
        local a = args[i]

        -- начало/конец группы линкера
        if a == "-Wl,--start-group" or string.match(a, "^%-Wl,--start%-group") then
            in_group = true
            table.remove(args, i)            -- удалить маркер
        elseif a == "-Wl,--end-group" or string.match(a, "^%-Wl,--end%-group") then
            in_group = false
            table.remove(args, i)            -- удалить маркер
        elseif in_group then
            -- внутри группы удаляем всё: -l..., архивы, объекты и т.д.
            table.remove(args, i)
        elseif string.match(a, "^%-l%S+") then
            -- обычные -lflags вне группы
            table.remove(args, i)
        elseif string.match(a, "^%-L%S+") then
            -- обычные -Ldirs вне группы
            table.remove(args, i)
        -- опционально: выпиливать и явные архивы/шары вне группы
        -- elseif string.match(a, "%.a$") or string.match(a, "%.so[%d%.-]*$") then
        --     table.remove(args, i)
        else
            i = i + 1
        end
    end

    return copy
end


-- Чтение строки ввода с приглашением.
-- Если собран libkoh — берём linenoise (история, редактирование строки),
-- иначе мягко откатываемся на чистый io.read без внешних зависимостей.
pcall(require, 'koh')                       -- регистрирует linenoise в preload
local ok_ln, linenoise = pcall(require, 'linenoise')

local readline: function(string): string
local ln_map = linenoise as {string: function(string): string}
if ok_ln and ln_map and ln_map.readline then
    readline = ln_map.readline
else
    readline = function(prompt: string): string
        io.write(prompt or "")
        io.flush()
        return io.read("l")
    end
end

return {
    readline                    = readline,
    _remove                     = _remove,
    readonly                    = readonly,
    header_guard                = header_guard,
    match_in_file               = match_in_file,
    --get_deps_name_map           = get_deps_name_map,
    find_and_remove_cmake_cache = find_and_remove_cmake_cache,
    cmd_do                      = cmd_do,
    cmd_try                     = cmd_try,
    test_artifact_a_linux       = test_artifact_a_linux,
    printc                      = printc,
    sorted_keys                 = sorted_keys,
    die                         = die,
    ripairs                     = ripairs,
    filter                      = filter,
    git_is_repo_clean           = git_is_repo_clean,
    cat_file                    = cat_file,
    --caustic_path_substitute     = caustic_path_substitute,
    filter_sources              = filter_sources,
    merge_tables                = merge_tables,
    pop_dir                     = pop_dir,
    push_current_dir            = push_current_dir,
    shallow_copy                = shallow_copy,
    template_dirs               = template_dirs,
    deepcopy                    = deepcopy,
    assert_file                 = assert_file,
    do_parser_setup             = do_parser_setup,
    remove_last_backslash       = remove_last_backslash,
    paste_from_one_to_other     = paste_from_one_to_other,
    write_file_bak              = write_file_bak,
    bak_dir                     = bak_dir,
    bak_path                    = bak_path,
    bak_dir_path                = bak_dir_path,
    warn_stale_tl               = warn_stale_tl,
    task_get_source             = task_get_source,
    task_get_D                  = task_get_D,
    task_get_includes           = task_get_includes,
    task_remove_libs            = task_remove_libs,
    task_get_output             = task_get_output,
}

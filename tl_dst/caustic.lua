


local getenv = os.getenv
local host = require("host")
local home = host.home
assert(home ~= "")

local glob = require("global")
local ut = require("utils")
local remove_last_backslash = ut.remove_last_backslash

local lua_ver = "5.4"
local e = glob.env_instance()
assert(e.path_caustic)





package.path = package.path .. ";" .. e.path_caustic .. "/?.lua;"
package.path = package.path .. ";" .. e.path_caustic .. "/tl_dst/?.lua;"
package.path = home .. "/.luarocks/share/lua/" .. lua_ver .. "/?.lua;" ..
home .. "/.luarocks/share/lua/" .. lua_ver .. "/?/init.lua;" ..

e.path_caustic .. "/" .. e.path_rel_third_party .. "/json.lua/?.lua;" .. package.path

package.cpath =

e.path_caustic .. "/lib?.so;" ..
home .. "/.luarocks/lib/lua/" .. lua_ver .. "/?.so;" ..
home .. "/.luarocks/lib/lua/" .. lua_ver .. "/?/init.so;" ..
package.cpath



assert(e.path_caustic)
assert(e.path_rel_third_party)
assert(e.path_rel_wasm_third_party)
assert(e.path_rel_win_third_party)



local json = require("dkjson")
local gsub = string.gsub
local insert = table.insert
local concat = table.concat
local tabular = require("tabular").show
local upper = string.upper
local lfs = require('lfs')
local mkdir = lfs.mkdir
local chdir = lfs.chdir
local ansicolors = require('ansicolors')
local inspect = require('inspect')
local argparse = require('argparse')
local printc = ut.printc
local cmd_do = ut.cmd_do
local cmd_try = ut.cmd_try
local die = ut.die
local Cache = require("cache")
local uv = require("luv")
local readline = ut.readline
local format = string.format
local match = string.match
local serpent = require('serpent')
local git = require('git')



if string.match(lfs.currentdir(), "tl_dst") then
   chdir("..")
end



local profiling = false
local time_ms = function()
   return 0
end
local time_print = function(
   _, _)

end




local site_repo = "nagolove.github.io"
local cache_name = "cache.lua"
local cache



local libcaustic_name = {
   ["linux"] = "caustic_linux",
   ["wasm"] = "caustic_wasm",
   ["win"] = "caustic_win",
   ["android"] = "caustic_android",
}























local function load_test_nodes(fname)
   return loadfile(fname)()
end

local M = require('modules')
local mods = M.modules_instance(e)

if verbose then
   tabular(e.path_caustic)
   tabular(e.path_rel_third_party)
   tabular(e.path_abs_third_party)
   tabular(e.path_rel_wasm_third_party)
   tabular(e.path_rel_win_third_party)


end









































































































local function filter_sources_c(
   path, cb, exclude)

   local files = ut.filter_sources(path, exclude)
   local matched = {}
   for _, file in ipairs(files) do
      if string.match(file, ".*%.c$") then
         insert(matched, file)
      end
   end

   for _, file in ipairs(matched) do
      cb(file)
   end
end


local function search_and_load_cfgs_up(fname)
   local _t0 = time_ms()
   if verbose then
      print("search_and_load_cfgs_up:", fname, lfs.currentdir())
   end


   local push_num = 0
   local push_num_max = 20
   while true do
      local file = io.open(fname, "r")
      if not file then
         push_num = push_num + 1
         ut.push_current_dir()
         chdir("..")
      else
         break
      end
      if push_num > push_num_max or host.is_root(lfs.currentdir()) then
         push_num = 0
         break
      end
   end

   if verbose then
      print(
      "search_and_load_cfgs_up: cfg found at",
      lfs.currentdir(), push_num)

   end

   local cfgs

   local code, err = loadfile(fname)
   if not code then
      print(format(
      "search_and_load_cfgs_up: could not load config in " ..
      "'%s' with '%s', fname '%s', aborting",
      lfs.currentdir(), err, fname))

      os.exit(1)
   end

   local ok, errmsg = pcall(function()
      cfgs = code()
   end)

   if not ok then
      print(format(
      "search_and_load_cfgs_up: could not execute config in " ..
      "'%s' with '%s', fname '%s', aborting",
      lfs.currentdir(),
      errmsg,
      fname))

      os.exit(1)
   end



   local has_stuff = 0
   local stuff = {}

   if host.normalize(lfs.currentdir()) ~= host.normalize(e.path_caustic) then
      for _, cfg in ipairs(cfgs) do
         if cfg.artifact then
            assert(type(cfg.artifact) == 'string')
            has_stuff = has_stuff + 1
            table.insert(stuff, "artifact")
         end
         if cfg.main then
            assert(type(cfg.main) == 'string')
            has_stuff = has_stuff + 1
            table.insert(stuff, "main")
         end
         if cfg.src then
            assert(type(cfg.src) == 'string')
            has_stuff = has_stuff + 1
            table.insert(stuff, "src")
         end
      end
      if has_stuff < 2 then
         print("search_and_load_cfgs_up: has_stuff < 2", has_stuff)
         print("stuff", inspect(stuff))
         print(debug.traceback())
         print("exit(1)")
         os.exit(1)
      end
   end

   if not ok then
      print("could not load config", errmsg)
      os.exit()
   end

   time_print("search_and_load_cfgs_up", _t0)
   return cfgs, push_num
end

























local _dependecy_init




local function gather_includedirs(
   deps, path_prefix)

   assert(deps)
   path_prefix = remove_last_backslash(path_prefix)
   local tmp_includedirs = {}
   for _, dep in ipairs(deps) do
      if dep.includes and not dep.disabled then
         for _, include_path in ipairs(dep.includes) do
            insert(tmp_includedirs, remove_last_backslash(include_path))
         end
      end
   end


   for i, str in ipairs(tmp_includedirs) do
      tmp_includedirs[i] = path_prefix .. "/" .. str
   end
   return tmp_includedirs
end

local function prefix_add(prefix, t)
   local prefixed_t = {}
   for _, s in ipairs(t) do
      table.insert(prefixed_t, prefix .. s)
   end
   return prefixed_t
end


local function gather_links(
   deps, headless, release)

   local links_tbl = {}
   for _, dep in ipairs(deps) do
      if not dep.disabled then
         local dep_links = dep.links
         if release and dep.links_release then
            dep_links = dep.links_release
         end
         if dep_links then
            local list

            if type(dep_links) == 'table' then
               list = dep_links
            elseif type(dep_links) == 'function' then
               list = (dep_links)(dep)
            else
               printc(
               "%{red}gather_links: bad type in links type " ..
               inspect(dep) .. "%{reset}")

            end

            if list then
               for _, link in ipairs(list) do
                  if headless and link == "raylib" then
                     table.insert(links_tbl, "raylib_headless")
                  else
                     table.insert(links_tbl, link)
                  end
               end
            end
         end
      end
   end
   return links_tbl
end



local function get_ready_deps(
   cfg, target)

   local ready_deps = {}

   if cfg and cfg.dependencies then
      for _, depname in ipairs(cfg.dependencies) do
         table.insert(ready_deps, mods.get_deps_name_map()[depname])
      end
   else
      ready_deps = ut.deepcopy(mods.modules())
   end

   if cfg and cfg.not_dependencies then
      local name2dep = {}
      for _, dep in ipairs(ready_deps) do
         name2dep[dep.name] = dep
      end

      for _, depname in ipairs(cfg.not_dependencies) do
         for k, v in ipairs(ready_deps) do
            if v.name == depname then
               table.remove(ready_deps, k)
            end
         end
      end
   end



   if target then
      local filtered = {}
      for _, dep in ipairs(ready_deps) do
         local any_build = dep.build ~= nil or
         dep.build_win ~= nil or
         dep.build_w ~= nil or
         dep.build_android ~= nil
         if not any_build then
            table.insert(filtered, dep)
         else
            local has_build = false
            if target == 'linux' then
               has_build = dep.build ~= nil
            elseif target == 'win' then
               has_build = dep.build_win ~= nil
            elseif target == 'wasm' then
               has_build = dep.build_w ~= nil
            elseif target == 'android' then
               has_build = dep.build_android ~= nil
            end
            if has_build then
               table.insert(filtered, dep)
            end
         end
      end
      ready_deps = filtered
   end

   return ready_deps
end

local function get_ready_l(
   cfg, target, headless, release)

   local merge_tables = ut.merge_tables
   local base
   if target == 'win' then
      base = {
         "stdc++", "m",
         "gdi32", "winmm", "opengl32",
         "ws2_32", "ole32", "setupapi",
      }
   elseif target == 'android' then


      base = { "m", "log", "android", "EGL", "GLESv3" }
   else
      base = { "stdc++", "m" }
   end
   local deps = get_ready_deps(cfg, target)
   return merge_tables(base, gather_links(deps, headless, release))
end


local function get_ready_links_linux_only(cfg, target)
   if target == 'win' or target == 'wasm' or target == 'android' then
      return {}
   end


   local links_linux_only = {
      "lfs",
   }

   if cfg and cfg.not_dependencies then
      local map_links_linux_only = {}
      for _, libname in ipairs(cfg.not_dependencies) do
         map_links_linux_only[libname] = true
      end

      for _, depname in ipairs(cfg.not_dependencies) do

         map_links_linux_only[depname] = nil
      end

      links_linux_only = {}
      for _, libname in ipairs(ut.sorted_keys(map_links_linux_only)) do
         links_linux_only[#links_linux_only + 1] = libname
      end
   end

   for k, libname in ipairs(links_linux_only) do
      links_linux_only[k] = libname .. ":static"
   end

   return links_linux_only
end



local function gather_libdirs_abs(
   cfg, deps, release)

   assert(cfg)
   assert(deps)

   local no_deps = {}

   if cfg.not_dependencies then
      for _, depname in ipairs(cfg.not_dependencies) do
         no_deps[depname] = true
      end
   end

   local libdirs_tbl = {}
   for _, dep in ipairs(deps) do
      if not no_deps[dep.name] and dep.libdirs and not dep.disabled then
         assert(dep.target)
         local path = e.path_abs_third_party[dep.target] .. "/"
         assert(path)

         local libdirs = dep.libdirs
         if release and dep.libdirs_release then
            libdirs = dep.libdirs_release
         end
         for _, libdir in ipairs(libdirs) do
            table.insert(libdirs_tbl, path .. libdir)
         end
      end
   end
   return libdirs_tbl
end

local function get_dir(dep)
   assert(type(dep.url) == 'string')
   assert(dep)
   assert(dep.url_action)
   assert(dep.url)
   assert(dep.dir)
   local url = dep.url
   if not string.match(url, "%.zip$") then

      local dirname = gsub(url:match(".*/(.*)$"), "%.git", "")
      return dirname
   else
      return dep.dir
   end
end

local function get_map_dir2dep(modules)
   local res = {}

   for dep in modules.iter() do
      assert(type(dep.url) == 'string')
      local url = dep.url
      if not string.match(url, "%.zip$") then
         local dirname = gsub(url:match(".*/(.*)$"), "%.git", "")
         res[dirname] = dep
      else
         res[dep.dir] = dep
      end
   end
   return res
end


local function download_and_unpack_zip(dep)
   print('download_and_unpack_zip', inspect(dep))
   print('current directory', lfs.currentdir())
   local url = dep.url

   local path = dep.dir

   local attributes = lfs.attributes(dep.dir)
   if not attributes then
      print('download_and_unpack_zip: directory is not exists')
      local ok, err = mkdir(dep.dir)
      if not ok then
         print('download_and_unpack_zip: mkdir error', err)
         print('dep', inspect(dep))
         os.exit(1)
      end
   else
      print('download_and_unpack_zip: directory exists')
   end

   local fname = path .. '/' .. dep.fname
   print('fname', fname)
   local cfile = io.open(fname, 'w')
   print('file', cfile)
   local curl = require('cURL')
   local c = curl.easy_init()
   c:setopt_url(url)
   c:perform({
      writefunction = function(str)
         cfile:write(str)
      end,
   })
   cfile:close()

   ut.push_current_dir()
   chdir(dep.dir)

   local zip = require('zip')
   local zfile, zerr = zip.open(dep.fname)
   if not zfile then
      print('zfile error', zerr)
   end
   for file in zfile:files() do
      if file.uncompressed_size == 0 then
         mkdir(file.filename)
      else
         local filereader = zfile:open(file.filename)
         local data = filereader:read("*a")
         local store = io.open(file.filename, "w")
         if store then
            store:write(data)
         end
      end
   end

   ut.pop_dir()
   os.remove(fname)
end

local function _dependency_init(dep)
   assert(dep)
   if dep.disabled then
      printc(
      "%{yellow}_dependency_init: module '" ..
      dep.name ..
      "'is disabled%{reset}")

      return
   end

   if dep.target == 'wasm' and dep.copy_for_wasm == false then
      return
   end

   if dep.url_action == "git" then
      git.clone(dep)
   elseif dep.url_action == "zip" then
      download_and_unpack_zip(dep)
   else
      print('_dependecy_init', inspect(dep))
      print("_dependecy_init: unknown dep.url_action", dep.url_action)
      os.exit(1)
   end

   if not dep.after_init then
      return
   end

   ut.push_current_dir()
   local ok, errmsg = pcall(function()
      print('after_init:', dep.name)
      chdir(dep.dir)
      dep.after_init(e, dep)
   end)
   if not ok then
      local msg = 'after_init() failed with ' .. errmsg
      printc("%{red}" .. msg .. "%{reset}")

   end
   ut.pop_dir()
end








































local build_flags = {
   { "--no-codegen", "пропустить шаг codegen из bld.lua" },
   { "-c --clean", "полная пересборка со сбросом кэша" },
   { "-r --release", "release-сборка (-O3, NDEBUG), ASan остаётся" },
   { "-a --no-asan", "без address sanitizer" },
   { "-l --link", "оптимизация на этапе линковки (LTO)" },
   { "-H --headless", "линковать headless raylib (без окна)" },
   { "-p --profiling", "печатать время этапов сборки" },
}


local function build_flags_with(extra, skip)
   local skipped = {}
   for _, name in ipairs(skip or {}) do
      skipped[name] = true
   end
   local res = {}
   for _, flag in ipairs(build_flags) do
      if not skipped[flag[1]] then
         insert(res, flag)
      end
   end
   for _, flag in ipairs(extra) do
      insert(res, flag)
   end
   return res
end


local function build_flags_only(names)
   local res = {}
   for _, name in ipairs(names) do
      for _, flag in ipairs(build_flags) do
         if flag[1] == name then
            insert(res, flag)
         end
      end
   end
   assert(#res == #names, "build_flags_only: неизвестный флаг")
   return res
end


local opt_target = { "-t --target", "целевая платформа (по умолчанию linux)" }
local opt_target_req = { "-t --target", "целевая платформа (обязательно)" }
local opt_dep = { "-n --name", "имя зависимости (по умолчанию все)" }

local parser_setup = {


   clean = {
      summary = [[удалить объектные файлы и бинарники]],
   },

   cppcheck = {
      summary = [[запустить cppcheck в каталоге проекта]],

      options = {
         { "-e --exclude", "Lua-шаблон исключаемых из анализа файлов" },
      },
   },

   dist = {
      summary = [[собрать бинарный дистрибутив]],
   },

   ctags = {
      summary = [[построить ctags-файл проекта]],
      options = { opt_target },
   },

   project = {
      options = { { "-n --name", "имя каталога проекта" } },
      summary = [[создать проект в подкаталоге с заданным именем]],
   },

   stage = {
      options = {
         { "-n --name", "имя сцены (C-идентификатор)" },
         { "-p --prefix", "префикс файлов: h -> h_stage_X.c (без -p спросит)" },
      },
      summary = [[создать сцену в проекте]],
   },

   unit = {
      options = { { "-n --name", "имя теста, каталог caustic-test-<name>" } },
      summary = [[создать тестовый каталог caustic-test-<name> (munit)]],
   },

   update = {
      summary = "обновить зависимость с резервной копией",
      options = { opt_dep },
   },

   build = {
      summary = "собрать зависимости",
      options = { opt_dep, opt_target },
   },

   compile_flags = {
      summary = "записать compile_flags.txt и вывести его в stdout",
      options = { opt_target },
   },

   compile_commands = {
      summary = "сгенерировать compile_commands.json",
      options = { opt_target },
   },

   deps = {
      summary = "список зависимостей",
      flags = {
         { "-f --full", "подробная информация по узлам" },
      },
   },

   doctor = {
      summary = "проверить окружение для init/build/make",
      options = { opt_target },
   },

   init = {
      summary = "скачать модули из сети",
      options = { opt_dep, opt_target_req },
   },

   run = {
      summary = "собрать и запустить текущий проект",
      description = "Аргументы программе — после --, напр.: koh run -d -- --dev." ..
      " Флаги сочетаются: -r release+ASan, -a debug без ASan," ..
      " -ra release без ASan, -rad то же под gdb (с -ggdb3)." ..
      " С -t android: установить APK, запустить через adb, logcat",
      options = { opt_target },
      flags = build_flags_with({
         { "-d --debug", "запустить под gdb" },
         { "--no-reset", "не очищать терминал (reset) перед запуском" },
      }),
      arguments = {
         { "args", "*" },
      },
   },

   ast = {
      summary = "компилировать проект с GCC -fdump-tree-ssa",
      options = { opt_target },
   },









   make = {
      summary = "собрать libcaustic или текущий проект",
      options = { opt_target },
      flags = build_flags_with({
         { "--dry-run", "показать файлы для пересборки без изменений" },
      }),
   },

   publish = {
      summary = "собрать каталог проекта в ~/nagolove.github.io и запушить на web",
      options = {
         { "-n --name", "каталог на сайте (по умолчанию — имя каталога проекта)" },
      },
      flags = {
         { "-b --build", "пересобрать wasm-артефакты перед публикацией" },
         { "-y --yes", "не спрашивать подтверждения перед push" },
         build_flags_only({ "-r --release" })[1],
      },
   },

   itch = {
      summary = "собрать дистрибутив <имякаталога>.zip для загрузки на itch.io",
      options = {
         { "-n --name", "имя zip-архива (по умолчанию — имя каталога проекта)" },
      },
      flags = {
         { "-b --build", "пересобрать wasm-артефакты перед упаковкой" },
         build_flags_only({ "-r --release" })[1],
      },
   },

   tg = {
      summary = "собрать zip-пакет под платформу и отправить в общий TG-канал",
      description = [[
Сборка (koh make) -> zip -> отправка в Telegram-канал сборок. Один канал
и одна авторизация на все проекты.

  koh tg -t win -r          release под windows, упаковать, отправить
  koh tg -t linux --no-send только zip в каталоге проекта
  koh tg -t win --check     показать состав пакета без сборки и отправки
  koh tg -t win -c          полная пересборка (как make -c), затем отправка
  koh tg -t linux -s        перед отправкой запустить artifact из пакета
  koh tg -t android -r      release APK, отправить в канал
  koh tg -t android -s      перед отправкой поставить APK на устройство (adb)
  koh tg --login            разовый вход (телефон + код), проверка канала
  koh tg --login --from F   взять готовую telethon-session F вместо входа

Пакет: <каталог>-<target>-<debug|release>-<sha>.zip, внутри папка с тем
же именем. Состав: artifact (win: .exe, wasm: .data/.html/.js/.wasm)
+ dist.include + dist.extra[target] - исключения.
android: zip не делается, отправляется сам APK
<каталог>-android-<debug|release>-<sha>.apk; активы уже внутри него
(dist.include/extra), настройки — таблица android в bld.tl.

Настройка состава в bld.tl проекта (необязательно):
  dist = {
      -- пути/шаблоны sh от корня проекта; по умолчанию { "assets" }
      include = { "assets", "levels", "config.lua" },
      -- шаблоны zip -x ('*' совпадает и через '/')
      exclude = { "assets/raw/*", "*.wav" },
      -- доп. файлы по платформе (dll, readme)
      extra = { win = { "SDL2.dll" } },
  },
Встроенные исключения всегда: *.kra *~ *.bak *.BAK/* *.orig *.xcf *.psd
*.dcnv. Что реально грузит игра: strace -f -e openat ./<artifact>.
После правки bld.tl: cyan gen bld.tl.

Лимиты: > 200 MB — предупреждение, > 2000 MB — отказ (лимит TG).

Отправка: ~/caustic/koh_tg.py (python3 + telethon). Настройки — env
TG_API_ID, TG_API_HASH, TG_CHANNEL, TG_PHONE, TG_PROXY или файл
~/.config/koh/tg.env (KEY=value; шаблон: python3 ~/caustic/koh_tg.py
--template). Перед первой отправкой: koh tg --login. Код приходит не боту
Verification Codes, а в служебный чат «Telegram» (777000) аккаунта TG_PHONE;
--login печатает способ доставки, пустой Enter — переотправка (SMS и т.п.).
Session: ~/.config/koh/koh_tg.session; без неё отправка сразу падает.]],
      options = {
         opt_target,
         { "--from", "путь к готовой telethon-session для --login" },
      },
      flags = build_flags_with({
         { "-B --no-build", "не пересобирать, упаковать текущий artifact" },
         { "--no-send", "только zip, без отправки" },
         { "--check", "показать состав пакета, zip удалить" },
         { "-s --smoke", "запустить artifact из пакета (win: wine, android: adb)" },
         { "--login", "авторизоваться в Telegram и проверить канал" },
      }),
   },

   remove = {
      summary = "удалить модуль по имени и платформе из дерева исходников",
      options = {
         { "-n --name", "имя зависимости (обязательно)" },
         opt_target_req,
      },
   },

   test = {
      summary = "нативный тест (команда недоделана)",
   },
   selftest = {
      summary = "собрать и запустить тесты из selftest.lua",
      options = {
         { "--timeout", "секунд на запуск одного теста (по умолчанию 120)" },
         { "-n --name", "прогнать только один тест (имя каталога, см. --list)" },
      },
      flags = {
         { "-f --full", "также внутренние тесты koh (tests/*.sh)" },
         { "--list", "показать зарегистрированные тесты и выйти" },
      },
   },
   selftest_status = {
      summary = "lazygit для проектов из selftest.lua",
   },
   projects_status = {
      summary = "lazygit для каждого проекта из projects.lua",
      description = "С -g вместо lazygit выполняется git status.",
      flags = {
         { "-g --git", "git status вместо lazygit" },
      },
   },
   projects_make = {
      summary = "собрать проекты из projects.lua",
   },
   selftest_push = {
      summary = "git push для проектов из selftest.lua",
   },
   selftest_lg = {
      summary = "lazygit и push origin master для изменённых тестов",
   },
   snapshot = {
      summary = "записать snapshot.lua с конфигурацией модулей",
   },
   profile = {
      summary = "профилирование через AMDuProf, вывод отчёта через tabular",
      description = "Доп. ключи бинарнику через --, напр.: koh profile -- --dev",
      options = {
         { "-c --config", "конфигурация AMDuProf (по умолчанию tbp)",
"tbp", "hotspots", "memory", },
      },
      flags = {
         { "-f --full", "показать все секции отчёта" },
      },
      arguments = {
         { "args", "*" },
      },
   },
}


local actions = {}









































local function unit_register_selftest(dir)
   local fname = e.path_caustic .. "/selftest.lua"
   local sf = io.open(fname, "r")
   if not sf then
      printc("%{yellow}selftest.lua не найден, пропускаю регистрацию%{reset}")
      return
   end
   local content = sf:read("*a")
   sf:close()

   if content:find('dir = "' .. dir .. '"', 1, true) then
      printc("%{yellow}уже зарегистрирован в selftest.lua%{reset}")
      return
   end


   local body, tail = content:match("^(.*)(}%s*)$")
   if not body then
      printc("%{red}не разобрал selftest.lua, пропускаю регистрацию%{reset}")
      return
   end
   local entry = '    { url = "", dir = "' .. dir .. '" },\n'
   local out = io.open(fname, "w")
   out:write(body .. entry .. tail)
   out:close()
   printc("%{green}зарегистрирован в selftest.lua%{reset}")
end

function actions.unit(_args)
   if not _args.name then
      die("имя не задано (-n <name>)")
   end


   local short = (gsub(_args.name, "^caustic%-test%-", ""))
   local dir = "caustic-test-" .. short
   local artifact = dir
   local main_name = short .. "-test.c"


   local base = e.path_caustic .. "/.."
   local test_dir = base .. "/" .. dir

   if lfs.attributes(test_dir) then
      die("каталог уже существует: " .. dir)
   end

   local main_c =

   [[// vim: set colorcolumn=85
// vim: fdm=marker

// {{{ include
#include "munit.h"
#include <assert.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
// Для инициализации фреймворка раскомментируй нужное:
// #include "koh_common.h"
// }}}

static bool verbose = false;

static MunitResult test_smoke(const MunitParameter params[], void* data) {
    munit_assert_true(true);
    return MUNIT_OK;
}

// Пример теста с setup/tear_down: setup() возвращает data, который
// прилетает в тест вторым аргументом; tear_down() вызывается после.
// В простых тестах не нужен — инициализируй прямо в тесте или один раз
// в main(). Чтобы задействовать — заполни .setup/.tear_down в записи теста.
// static void *setup(const MunitParameter params[], void *user_data) {
//     return NULL;
// }
// static void tear_down(void *fixture) {
// }

static MunitTest t_suite[] = {
    {
        .name =  "/smoke",
        .test = test_smoke,
        .setup = NULL,
        .tear_down = NULL,
        .options = MUNIT_TEST_OPTION_NONE,
        .parameters = NULL,
    },
    {
        .name =  NULL,
        .test = NULL,
        .setup = NULL,
        .tear_down = NULL,
        .options = MUNIT_TEST_OPTION_NONE,
        .parameters = NULL,
    },
};

// Вложенный сьют (опционально): объяви вторую группу тестов и подключи
// её через .suites у suite_root вместо NULL.
// static MunitTest t_suite_extra[] = {
//     { NULL, NULL, NULL, NULL, MUNIT_TEST_OPTION_NONE, NULL },
// };
// static MunitSuite suite_nested[] = {
//     { "extra", t_suite_extra, NULL, 1, MUNIT_SUITE_OPTION_NONE },
//     { NULL, NULL, NULL, 0, MUNIT_SUITE_OPTION_NONE },
// };

static const MunitSuite suite_root = {
    .prefix = "$PREFIX",
    .tests =  t_suite,
    .suites = NULL,
    .iterations = 1,
    .options = MUNIT_SUITE_OPTION_NONE,
    .verbose = &verbose,
};

int main(int argc, char **argv) {
    // Инициализация фреймворка перед тестами — раскомментируй при нужде:
    // koh_hashers_init();
    return munit_suite_main(&suite_root, (void*) "µnit", argc, argv);
}
]]


   local bld_tl = [[
return {
    {
        not_dependencies = {
            "lfs",
            "rlwr",
            "resvg",
        },
        artifact = "$ARTIFACT",
        kind = 'app',
        main = "$MAIN",
        src = "src",
    },
}
]]

   local tlconfig_lua = [[
return {
}
]]

   local gdbinit = "set confirm off\nr\n"

   local agents_md =

   [[# Тест-проект caustic

Тест фреймворка caustic (munit). Исходники — src/, конфиг сборки —
bld.tl (после правки: `cyan build` в этом каталоге → bld.lua).
Сборка и запуск: `~/caustic/koh make` и `~/caustic/koh run --no-reset`
(не голый make). Фреймворк: ~/caustic/src, зависимости: modules_linux.
Регистрация теста — в ~/caustic/selftest.lua (сделает `koh unit`).
Подробности: ~/caustic/AGENTS.md (если каталог на месте).
]]


   mkdir(test_dir)
   ut.push_current_dir()
   chdir(test_dir)
   mkdir("src")

   local f = io.open("src/" .. main_name, "w")
   f:write((gsub(main_c, "$PREFIX", short)))
   f:close()

   f = io.open("bld.tl", "w")
   local bld = gsub(bld_tl, "$ARTIFACT", artifact)
   bld = gsub(bld, "$MAIN", main_name)
   f:write(bld)
   f:close()

   f = io.open("tlconfig.lua", "w")
   f:write(tlconfig_lua)
   f:close()

   f = io.open(".gdbinit", "w")
   f:write(gdbinit)
   f:close()

   f = io.open("AGENTS.md", "w")
   f:write(agents_md)
   f:close()

   printc("%{green}создан каталог " .. test_dir .. "%{reset}")


   local ok_cyan = cmd_try("cyan build")
   if not ok_cyan then
      ut.pop_dir()
      die("cyan build завершился ошибкой")
   end

   cmd_try("koh compile_flags")

   local ok_make = cmd_try("koh make")
   if not ok_make then
      ut.pop_dir()
      die("koh make завершился ошибкой")
   end

   printc("%{green}запуск теста ./" .. artifact .. "%{reset}")
   cmd_try("./" .. artifact)

   ut.pop_dir()

   unit_register_selftest(dir)
end

function actions.dist(_args)
   local cfgs, _ = search_and_load_cfgs_up("bld.lua")
   assert(cfgs[1])

   local artifact = cfgs[1].artifact

   local dist = 'dist'
   mkdir(dist)
   cmd_do(format("cp %s %s", artifact, dist))
   cmd_do(format("cp -r assets %s", dist))
end


function actions.projects_make(_args)
   local _t0 = time_ms()
   local list = loadfile(e.path_caustic .. "/projects.lua")();

   errexit_uv = false
   for k, v in ipairs(list) do
      print(k, v)

      ut.push_current_dir()
      chdir(v)

      printc("%{blue}" .. lfs.currentdir() .. "%{reset}")
      local _t1 = time_ms()
      local ok, errmsg = pcall(function()
         actions.make(_args)
      end)
      if not ok then
         print('Some problem in make on ' .. v .. ": " .. errmsg)
      end
      time_print(format(
      "projects_make: проект[%d] %s", k, v),
      _t1)

      ut.pop_dir()
   end
   errexit_uv = true
   time_print("actions.projects_make", _t0)
end

function actions.project(_args)
   if verbose then
      print("actions.project:", inspect(_args))
   end

   local project_name = _args.name
   if not project_name then
      die("There is no project name")
   end

   local ok, err = mkdir(project_name)
   if not ok then
      print(format(
      "Could not create '%s', error '%s'",
      project_name, err))

      return
   end

   ut.push_current_dir()
   chdir(project_name)

   mkdir("src")
   mkdir("assets")
   mkdir("obj_linux")

   local tlconfig_lua =

   [[
-- vim: set colorcolumn=85
-- vim: fdm=marker

return {
    --skip_compat53 = true,
    --gen_target = "5.1",
    --global_env_def = "love",
    --source_dir = "src",
    --build_dir = "app",
    include_dir = {
        "assets",
    },
    gen_compat = "off",
    --include = include,
    --exclude = { },
}
]]


   local bld_tl =

   [[
-- vim: set colorcolumn=85
-- vim: fdm=marker

return {

    -- еденица трансляции
    {
        -- список отклченных для данной сборки зависимостей
        -- {{{
        not_dependencies = {

            -- LuaFileSystem, имеет проблемы со сборкой на Lua 5.4, требует
            -- патча исходного кода
            "lfs",

            -- не линкуется статически, приложение требует libresvg.so, но не
            -- использует
            "resvg",

        },
        -- }}}

        -- результат компиляции и линковки
        artifact = "$artifact$",
        -- файл с функцикй main()
        main = "main.c",
        -- каталог с исходными текстами
        src = "src",
        -- исключать следующие имена, можно использовать Lua шаблоны
        exclude_files = {
            --"t80_stage_empty.c",
        },
        kind = 'app',
        -- список дефайнов для отладочной сборки
        debug_define = {
            ["BOX2C_SENSOR_SLEEP"] = "1",
        },
        -- список дефайнов для релизной сборки
        release_define = {
            --["T80_NO_ERROR_HANDLING"] = "1",
            --["KOH_NO_ERROR_HANDLING"] = "1",
        },
    },
    -- конец еденицы трансляции

}
]]


   local artifact = "e"

   printc(
   "%{green}" ..
   "enter artifact name or press 'enter' for default value" ..
   "%{reset}")

   local inp = io.read()

   printc("artifact name: %{blue}" .. inp .. "%{reset}")
   if (#inp < 1) then
      print("Too short input. Using default name")
   else
      artifact = inp
   end

   bld_tl = gsub(bld_tl, "%$artifact%$", artifact)

   local f = io.open("tlconfig.lua", "w")
   f:write(tlconfig_lua)
   f:close()

   ut.write_file_bak("bld.tl", bld_tl)

   cmd_do("cyan build")

   local main_c =

   [[// vim: set colorcolumn=85
// vim: fdm=marker

#include "koh_lua.h"
#include "koh_stages.h"
#if defined(PLATFORM_WEB)
#include <emscripten/emscripten.h>
#else
#include <signal.h>
#include <unistd.h>
#include <execinfo.h>
#include <dirent.h>
#endif

#define CIMGUI_DEFINE_ENUMS_AND_STRUCTS

// include {{{

#include "cimgui.h"
#include "cimgui_impl.h"
#include "koh.h"
#include "koh_camera.h"
#include "raylib.h"
#include <assert.h>
#include "koh_common.h"
#include <memory.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// }}}

Color color_background_clear = GRAY;

static double last_time = 0.;

static const int screen_width_desk = 1920 * 2;
static const int screen_height_desk = 1080 * 2;

#ifdef PLATFORM_WEB
static const int screen_width_web = 1920;
static const int screen_height_web = 1080;
#endif

static StagesStore *ss = NULL;
static Camera2D cam = {
    .zoom = 1.,
};
static CameraProcessor cam_proc;

static void gui_render() {
    rlImGuiBegin();

    stages_gui_window(ss);
    stage_active_gui_render(ss);

    bool open = false;
    igShowDemoWindow(&open);

    rlImGuiEnd();
}

static void update(void) {
    camp_update(&cam_proc);

    koh_fpsmeter_frame_begin();

    inotifier_update();

    BeginDrawing();
    ClearBackground(color_background_clear);

    koh_fpsmeter_draw();

    gui_render();

    EndDrawing();

    koh_fpsmeter_frame_end();
}

#if !defined(PLATFORM_WEB)

void sig_handler(int sig) {
    printf("sig_handler: %d signal catched\n", sig);
    koh_backtrace_print();
    KOH_EXIT(EXIT_FAILURE);
}
#endif

int main(int argc, char **argv) {
#if !defined(PLATFORM_WEB)
    signal(SIGSEGV, sig_handler);
#endif

    SetTraceLogCallback(koh_log_custom);

    koh_hashers_init();
    logger_init();

    const char *wnd_name = "$artifact$";

    SetTraceLogLevel(LOG_WARNING);

#ifdef PLATFORM_WEB
    SetConfigFlags(FLAG_MSAA_4X_HINT);
    InitWindow(screen_width_web, screen_height_web, wnd_name);
#else
    SetConfigFlags(FLAG_MSAA_4X_HINT | FLAG_WINDOW_UNDECORATED);
    InitWindow(screen_width_desk, screen_height_desk, wnd_name);
#endif
    SetTraceLogLevel(LOG_ALL);

    SetExitKey(KEY_NULL);

    sc_init();
    inotifier_init();

    koh_fpsmeter_init(GetScreenWidth());
    sc_init_script();
    koh_common_init();

    camp_init(&cam_proc, (CameraProcessorOpts) {
        .cam = &cam,
        .mouse_btn_move = MOUSE_BUTTON_RIGHT,
        .mod_key_down_scale = KEY_LEFT_SHIFT,
    });

    ss = stage_new(&(struct StageStoreSetup) {
        .stage_store_name = "main",
        .l = sc_get_state(),
    }, argc, argv);

    InitAudioDevice();

    koh_music_init();
    koh_render_init();

    struct igSetupOptions opts = {
        .dark = false,
        .font_size_pixels = 35,
        .font_path = "assets/DejaVuSansMono.ttf",
        .ranges = (ImWchar[]){
            0x0020, 0x00FF, // Basic Latin + Latin Supplement
            0x0400, 0x044F, // Cyrillic
            0x23CF, 0x23F5,
            0,
        },
    };
    rlImGuiSetup(&opts);

    last_time = GetTime();

#if defined(PLATFORM_WEB)
    emscripten_set_main_loop(update, 60, 1);
#else
    SetTargetFPS(120 * 3);
    while (!WindowShouldClose()) {
        update();
    }

#endif

    stage_free(ss);
    camp_shutdown(&cam_proc);
    koh_music_shutdown();
    koh_fpsmeter_shutdown();
    koh_render_shutdown();
    koh_common_shutdown();
    sc_shutdown();
    inotifier_shutdown();
    rlImGuiShutdown();
    CloseWindow();
    logger_shutdown();

    return EXIT_SUCCESS;
}
]]


   main_c = gsub(main_c, "%$artifact%$", artifact)
   f = io.open("src/main.c", "w")
   f:write(main_c)
   f:close()

   local gdbinit =

   [[set print thread-events off
set confirm off

define r
    !reset
    run
end

r
]]


   f = io.open(".gdbinit", "w")
   f:write(gdbinit)
   f:close()

   cmd_do(format("cp -r %s/assets .", e.path_caustic))
   ut.cmd_try(format("cp %s/gdb_remote.py .", e.path_caustic))
   cmd_do("koh compile_flags")
   cmd_do("koh make -c")

   ut.pop_dir()
end

function actions.stage(_args)
   if verbose then
      print("actions.stage")
   end

   local cfgs, _ = search_and_load_cfgs_up("bld.lua")
   if not cfgs then
      error("No project bld.lua in current directory")
   end

   local src_dir = cfgs[1].src or "src"

   ut.push_current_dir()
   if not chdir(src_dir) then
      ut.pop_dir()
      die("Каталог '" .. src_dir .. "' не найден")
   end


   local stage = _args.name
   if not stage then
      stage = readline(
      ansicolors("%{green}имя стейджа%{reset}"))

   end

   printc("stage name: %{blue}" .. stage .. "%{reset}")

   if #stage <= 3 then
      ut.pop_dir()
      die("Имя должно быть длиннее 3 символов")
   end

   if not stage:match("^[a-z_][a-z0-9_]*$") then
      ut.pop_dir()
      die(
      "Имя должно быть допустимым " ..
      "C-идентификатором: [a-z0-9_], " ..
      "начинается с буквы или _")

   end


   local prefix = _args.prefix
   if not prefix then
      local msg =
      "%{green}префикс " ..
      "(например 'h' -> h_stage_X.c, " ..
      "пусто -> stage_X.c)%{reset}"
      prefix = readline(ansicolors(msg))
   end

   local Stage = stage:sub(1, 1):upper() .. stage:sub(2, #stage)

   local stage_c =

   [[// vim: set colorcolumn=85
// vim: fdm=marker

#include "$prefix$stage_$stage$.h"

#include <stdlib.h>

typedef struct Stage_$Stage$ {
    Stage               parent;
    Camera2D            cam;
} Stage_$Stage$;

static void stage_$stage$_init(Stage_$Stage$ *st) {
    trace("stage_$stage$_init:\n");
    st->cam.zoom = 1.f;
}

static void stage_$stage$_update(Stage_$Stage$ *st) {
    trace("stage_$stage$_update:\n");
}

static void stage_$stage$_gui(Stage_$Stage$ *st) {
    trace("stage_$stage$_gui:\n");

    ImGuiWindowFlags wnd_flags = ImGuiWindowFlags_AlwaysAutoResize;
    igBegin("$stage$", NULL, wnd_flags);
    igEnd();
}

static void stage_$stage$_draw(Stage_$Stage$ *st) {
    BeginMode2D(st->cam);
    EndMode2D();
}

static void stage_$stage$_shutdown(Stage_$Stage$ *st) {
    trace("stage_$stage$_shutdown:\n");
}

static void stage_$stage$_enter(Stage_$Stage$ *st) {
    trace("stage_$stage$_enter:\n");
}

static void stage_$stage$_leave(Stage_$Stage$ *st) {
    trace("stage_$stage$_leave:\n");
}

Stage *stage_$stage$_new() {
    Stage_$Stage$ *st = calloc(1, sizeof(*st));
    if (!st) {
        printf("stage_$stage$_new: bad allocation\n");
        koh_fatal();
        return NULL;
    } else {
        st->parent.init = (Stage_callback)stage_$stage$_init;
        st->parent.enter = (Stage_callback)stage_$stage$_enter;
        st->parent.leave = (Stage_callback)stage_$stage$_leave;
        st->parent.update = (Stage_callback)stage_$stage$_update;
        st->parent.draw = (Stage_callback)stage_$stage$_draw;
        st->parent.gui = (Stage_callback)stage_$stage$_gui;
        st->parent.shutdown = (Stage_callback)stage_$stage$_shutdown;
        return (Stage*)st;
    }
}
]]


   stage_c = gsub(stage_c, "%$stage%$", stage)
   stage_c = gsub(stage_c, "%$Stage%$", Stage)

   if #prefix ~= 0 then
      prefix = prefix .. "_"
   end

   stage_c = gsub(stage_c, "%$prefix%$", prefix)

   local stage_h =
   [[// vim: set colorcolumn=85
// vim: fdm=marker

#pragma once

#include "koh.h"

Stage *stage_$stage$_new();
]]

   stage_h = gsub(stage_h, "%$stage%$", stage)

   local fname_c = prefix .. "stage_" .. stage .. ".c"
   local fname_h = prefix .. "stage_" .. stage .. ".h"

   printc(
   "Будут созданы: %{blue}" .. fname_c ..
   "%{reset}, %{blue}" .. fname_h .. "%{reset}")

   local ans = readline("Продолжить? (y/n) ")
   if ans ~= "y" and ans ~= "Y" then
      printc("%{yellow}Отменено%{reset}")
      ut.pop_dir()
      return
   end

   ut.write_file_bak(fname_c, stage_c)
   ut.write_file_bak(fname_h, stage_h)

   printc("%{green}Created:%{reset} " .. src_dir .. "/" .. fname_c)
   printc("%{green}Created:%{reset} " .. src_dir .. "/" .. fname_h)

   ut.pop_dir()
end



local function android_deps_filter(deps)
   local filtered = {}
   for _, dep in ipairs(deps) do
      local any_build = dep.build ~= nil or
      dep.build_w ~= nil or
      dep.build_win ~= nil
      if dep.build_android or not any_build then
         table.insert(filtered, dep)
      end
   end
   return filtered
end


local function pre_init(_args)
   local deps = {}

   if _args.name then
      local dependencies_name_map = mods.get_deps_name_map()
      print('partial init for dependency', _args.name)
      if dependencies_name_map[_args.name] then
         table.insert(deps, dependencies_name_map[_args.name])
      else
         print("bad dependency name", _args.name)
         return
      end
   else


      deps = mods.modules()
   end

   if _args.target == 'android' then
      deps = android_deps_filter(deps)
   end
   return deps
end




function actions.init(_args)
   if not _args.target then
      die("--target[-t] is not selected(linux, wasm, win, android)")
   end

   if not e.path_rel_third_party_t[_args.target] then
      die("could not find target " .. _args.target)
   end

   local deps = pre_init(_args)

   for _, dep in ipairs(deps) do
      dep.target = _args.target
   end

   local path = e.path_rel_third_party_t[_args.target]
   print("actions.init: path", path)

   ut.push_current_dir()

   chdir(e.path_caustic)

   if not chdir(path) then
      if not mkdir(path) then
         print('could not do mkdir', path)
         os.exit()
      end
      if not chdir(path) then
         print("could not chdir() to", path)
         os.exit()
      end
   end

   if not ut.git_is_repo_clean(".") then
      local curdir = lfs.currentdir()
      local msg = format("_init: git index is dirty in '%s'", curdir)
      printc("%{red}" .. msg .. "%{reset}")
   end

   for _, dep in ipairs(deps) do
      assert(type(dep.url) == 'string')
      assert(dep.name)

      print('processing', dep.name)

      _dependency_init(dep)
   end

   ut.pop_dir()
end










local function sub_test(_args, cfg)
   local src_dir = cfg.src or "src"
   ut.push_current_dir()
   if not chdir(src_dir) then
      print(format("sub_test: could not chdir to %q", src_dir))
      os.exit(1)
   end

   local cwd = lfs.currentdir() .. "/"

   print("gather sources")
   filter_sources_c(".", function(file)

      local fname = cwd .. file
      print('filtered', fname)

      for line in io.open(fname):lines() do
         if string.match(line, "TEST_CALL.*_test") or
            string.match(line, "TEST_CALL.*test_.*") then

            local func_name = string.match(line, "void%s*(.*)%(")
            print(func_name)
         end
      end

   end)
   print("end of gathering sources")

   ut.pop_dir()
end

function actions.selftest_lg(_args)

   local selftest_fname = e.path_caustic .. "/selftest.lua"
   local ok, errmsg = pcall(function()
      local nodes = load_test_nodes(selftest_fname)

      ut.push_current_dir()
      for _, node in ipairs(nodes) do
         chdir(node.dir)
         printc("%{blue}" .. lfs.currentdir() .. "%{reset}")
         if not ut.git_is_repo_clean(".") then
            cmd_do("lazygit")
            cmd_do("git push origin master")
         end
      end
      ut.pop_dir()
   end)
   if not ok then
      print(format("Could not load %s with %s", selftest_fname, errmsg))
      os.exit(1)
   end
end

function actions.selftest_push(_args)

   local selftest_fname = e.path_caustic .. "/selftest.lua"
   local ok, errmsg = pcall(function()
      local nodes = load_test_nodes(selftest_fname)

      ut.push_current_dir()
      for _, node in ipairs(nodes) do
         chdir(node.dir)
         printc("%{blue}" .. lfs.currentdir() .. "%{reset}")
         cmd_do("git push")
      end
      ut.pop_dir()
   end)
   if not ok then
      print(format("Could not load %s with %s", selftest_fname, errmsg))
      os.exit(1)
   end
end

local function git_status_dirs(dirs, _args)
   ut.push_current_dir()
   for _, dir in ipairs(dirs) do
      chdir(dir)

      printc("%{blue}" .. lfs.currentdir() .. "%{reset}")
      if _args.g then
         cmd_do("git status")
      else
         cmd_do("lazygit")
      end
   end
   ut.pop_dir()
end

local function git_status2(dirlist_fname, _args)
   local ok, errmsg = pcall(function()
      local test_dirs = loadfile(dirlist_fname)()
      git_status_dirs(test_dirs, _args)
   end)
   if not ok then
      print(format("Could not load %s with %s", dirlist_fname, errmsg))
      os.exit(1)
   end
end

function actions.projects_status(_args)
   git_status2(e.path_caustic .. "/projects.lua", _args)
end

function actions.selftest_status(_args)
   local selftest_fname = e.path_caustic .. "/selftest.lua"
   local ok, errmsg = pcall(function()
      local nodes = load_test_nodes(selftest_fname)
      local dirs = {}
      for _, node in ipairs(nodes) do
         dirs[#dirs + 1] = node.dir
      end
      git_status_dirs(dirs, _args)
   end)
   if not ok then
      print(format("Could not load %s with %s", selftest_fname, errmsg))
      os.exit(1)
   end
end



local SELFTEST_SCRIPT_TIMEOUT <const> = 600


local function selftest_scripts(results)
   local dir = e.path_caustic .. "/tests"
   if not lfs.attributes(dir) then
      printc("%{yellow}selftest: нет каталога " .. dir .. "%{reset}")
      return
   end
   local scripts = {}
   for fname in lfs.dir(dir) do
      if fname:match("%.sh$") then
         insert(scripts, fname)
      end
   end
   table.sort(scripts)
   if #scripts == 0 then
      printc("%{yellow}selftest: в " .. dir .. " нет *.sh%{reset}")
   end
   for _, fname in ipairs(scripts) do
      printc("%{green}" .. dir .. "/" .. fname .. "%{reset}")
      local cmd = format(
      "timeout %d %s/%s", SELFTEST_SCRIPT_TIMEOUT, dir, fname)

      local pass = cmd_try(cmd)
      local name = "koh:" .. fname:gsub("%.sh$", "")
      insert(results, {
         name = name, ok = pass, stage = pass and "ok" or "script",
      })
   end
end



local function selftest_list(nodes, base)
   if #nodes == 0 then
      printc("%{yellow}тесты не зарегистрированы%{reset}")
      return
   end
   for _, node in ipairs(nodes) do
      local cloned
      if lfs.attributes(base .. "/" .. node.dir) then
         cloned = "cloned"
      else
         cloned = "missing"
      end
      print(format("%s  [%s]  %s", node.dir, cloned, node.url))
   end
   print(format("всего тестов: %d", #nodes))
end



local function selftest_filter(nodes, name)
   local filtered = {}
   local names = {}
   for _, node in ipairs(nodes) do
      if node.dir == name then
         insert(filtered, node)
      end
      insert(names, node.dir)
   end
   if #filtered == 0 then
      die("selftest: тест '" .. name .. "' не найден. Доступные:\n  " ..
      table.concat(names, "\n  "))
   end
   return filtered
end

function actions.selftest(_args)
   local selftest_fname = e.path_caustic .. "/selftest.lua"
   local timeout_s = (tonumber(_args.timeout) or 120)



   local base = e.path_caustic .. "/.."

   local ok, errmsg = pcall(function()
      local nodes = load_test_nodes(selftest_fname)
      local results = {}


      if _args.list then
         selftest_list(nodes, base)
         return
      end


      if _args.name then
         nodes = selftest_filter(nodes, _args.name)
      end


      if _args.full then
         selftest_scripts(results)
      end

      ut.push_current_dir()
      for _, node in ipairs(nodes) do
         local dir = base .. "/" .. node.dir
         local pass, stage = true, "ok"


         if not lfs.attributes(dir) and node.url and node.url ~= "" then
            printc("%{yellow}clone " .. node.url .. " -> " .. dir .. "%{reset}")
            if not cmd_try(format("git clone %s %s", node.url, dir)) then
               pass, stage = false, "clone"
            end
         end




         if pass then
            chdir(dir)
            printc("%{green}" .. lfs.currentdir() .. "%{reset}")
            if not cmd_try("koh make") then
               pass, stage = false, "build"
            else
               local cfgs = search_and_load_cfgs_up("bld.lua")
               local artifact = cfgs[1] and cfgs[1].artifact
               if not artifact then
                  pass, stage = false, "no-artifact"
               elseif not cmd_try(
                  format("timeout %d ./%s", timeout_s, artifact)) then

                  pass, stage = false, "run"
               end
            end
         end

         table.insert(results, { name = node.dir, ok = pass, stage = stage })
      end
      ut.pop_dir()


      local failed = 0
      printc("%{blue}=== selftest summary ===%{reset}")
      for _, r in ipairs(results) do
         if r.ok then
            printc("%{green}PASS%{reset} " .. r.name)
         else
            printc("%{red}FAIL%{reset} " .. r.name .. " (" .. r.stage .. ")")
            failed = failed + 1
         end
      end
      printc(format("selftest: %d/%d passed", #results - failed, #results))
      if failed > 0 then
         os.exit(1)
      end
   end)
   if not ok then
      print(format("Could not load %s with %s", selftest_fname, errmsg))
      os.exit(1)
   end
end


function actions.test(_args)
   local cfgs, _ = search_and_load_cfgs_up("bld.lua")
   for _, cfg in ipairs(cfgs) do
      sub_test(_args, cfg)
   end
end


local function has_files_in_dir(files)
   print("check_files_in_dir: files", inspect(files))

   local cwd = lfs.currentdir()
   for _, file in ipairs(files) do
      if not lfs.attributes(cwd .. "/" .. file) then
         return false
      end
   end

   return true
end



local function inject_link(lines, link)
   local before, section, after = {}, {}, {}
   local phase = 1
   for _, line in ipairs(lines) do
      if phase == 1 then
         table.insert(before, line)
         if string.match(line, "begin_links_section") then
            phase = 2
         end
      elseif phase == 2 then
         if string.match(line, "end_links_section") then
            phase = 3
            table.insert(after, line)
         else
            table.insert(section, line)
         end
      else
         table.insert(after, line)
      end
   end

   if phase ~= 3 then
      printc("%{red}inject_link: секция ссылок не найдена%{reset}")
      return lines
   end

   local exists = false
   for _, l in ipairs(section) do
      if l == link then
         exists = true
         break
      end
   end
   if not exists then
      table.insert(section, link)
   end

   local out = {}
   for _, l in ipairs(before) do table.insert(out, l) end
   for _, l in ipairs(section) do table.insert(out, l) end
   for _, l in ipairs(after) do table.insert(out, l) end
   return out
end

local function sub_publish(_args, cfg)
   assert(cfg)
   local artifact = cfg.artifact
   assert(artifact)

   local files = {
      artifact .. ".data",
      artifact .. ".html",
      artifact .. ".js",
      artifact .. ".wasm",
   }

   if not has_files_in_dir(files) then
      die(
      "sub_publish: в каталоге проекта нет всех wasm-файлов " ..
      "(.data/.html/.js/.wasm). " ..
      "Соберите: koh make -t wasm  (или publish -b)")

   end

   local src_dir = lfs.currentdir()

   local dist_dir = _args.name or string.match(src_dir, "%S+/(.*)")
   assert(dist_dir)

   local site_repo_abs = getenv("HOME") .. "/" .. site_repo
   local ok, errmsg = chdir(site_repo_abs)
   if not ok then
      die(
      "sub_publish: не удалось chdir('" .. site_repo_abs ..
      "'): " .. tostring(errmsg))

   end

   ut.push_current_dir()
   mkdir(dist_dir)
   chdir(dist_dir)


   for _, file in ipairs(files) do
      cmd_do(format("cp %s/%s .", src_dir, file))
   end


   cmd_do(format("mv ./%s.html ./index.html", artifact))


   for _, file in ipairs(files) do
      local name = (file == artifact .. ".html") and "index.html" or file
      cmd_do(format("git add %s/%s", lfs.currentdir(), name))
   end

   ut.pop_dir()


   local f = io.open("index.html", "r")
   assert(f)
   local lines = {}
   for line in f:lines() do
      table.insert(lines, line)
   end
   f:close()

   local link = format(
   '<a href="/%s"><strong>%s</strong></a>', dist_dir, dist_dir)

   lines = inject_link(lines, link)

   f = io.open("index.html", "w")
   assert(f)
   for _, line in ipairs(lines) do
      f:write(line .. "\n")
   end
   f:close()

   cmd_do("git add index.html")


   printc(
   "%{green}publish: каталог '" .. dist_dir ..
   "' готов к публикации%{reset}")

   cmd_do("git --no-pager diff --cached --stat")

   if not _args.yes then
      local ans = readline("Закоммитить и запушить? (y/n) ")
      if ans ~= "y" and ans ~= "Y" then
         printc(
         "%{yellow}publish: отменено " ..
         "(изменения остались в индексе)%{reset}")

         return
      end
   end

   cmd_do(format('git commit -m "%s: обновление сайта"', dist_dir))
   cmd_do("git push origin master")
end

function actions.publish(_args)
   local cfgs = search_and_load_cfgs_up("bld.lua")
   if not cfgs then
      die(
      "actions.publish: нет bld.lua в текущем каталоге")

   end

   if _args.build then

      _args.target = "wasm"
      actions.make(_args)
   else
      printc(
      "%{yellow}publish: пересборка не выполнялась " ..
      "(флаг -b/--build для сборки wasm); " ..
      "публикуются текущие артефакты%{reset}")

   end

   for _, cfg in ipairs(cfgs) do
      sub_publish(_args, cfg)
   end
end



local function sub_itch(_args, cfg)
   assert(cfg)
   local artifact = cfg.artifact
   assert(artifact)

   local files = {
      artifact .. ".data",
      artifact .. ".html",
      artifact .. ".js",
      artifact .. ".wasm",
   }

   if not has_files_in_dir(files) then
      die(
      "sub_itch: в каталоге проекта нет всех wasm-файлов " ..
      "(.data/.html/.js/.wasm). " ..
      "Соберите: koh make -t wasm  (или itch -b)")

   end

   local src_dir = lfs.currentdir()

   local dist_name = _args.name or string.match(src_dir, "%S+/(.*)")
   assert(dist_name)


   local stage = "/tmp/koh_itch_" .. dist_name
   cmd_do("rm -rf " .. stage)
   mkdir(stage)


   for _, file in ipairs(files) do
      cmd_do(format("cp %s/%s %s/", src_dir, file, stage))
   end


   cmd_do(format("mv %s/%s.html %s/index.html", stage, artifact, stage))


   local zip_path = src_dir .. "/" .. dist_name .. ".zip"
   os.remove(zip_path)
   ut.push_current_dir()
   chdir(stage)
   cmd_do(format("zip -r -9 %s .", zip_path))
   ut.pop_dir()

   cmd_do("rm -rf " .. stage)

   printc(
   "%{green}itch: дистрибутив готов: " .. zip_path .. "%{reset}")

   printc(
   "%{blue}Загрузите zip на itch.io как HTML и отметьте " ..
   '"This file will be played in the browser". ' ..
   "При сборке с pthreads включите " ..
   '"SharedArrayBuffer support" в Embed Options.%{reset}')

end

function actions.itch(_args)
   local cfgs = search_and_load_cfgs_up("bld.lua")
   if not cfgs then
      die(
      "actions.itch: нет bld.lua в текущем каталоге")

   end

   if _args.build then

      _args.target = "wasm"
      actions.make(_args)
   else
      printc(
      "%{yellow}itch: пересборка не выполнялась " ..
      "(флаг -b/--build для сборки wasm); " ..
      "пакуются текущие артефакты%{reset}")

   end

   for _, cfg in ipairs(cfgs) do
      sub_itch(_args, cfg)
   end
end





local dist_exclude_default = {
   "*.kra", "*~", "*.bak", "*.BAK/*", "*.orig", "*.xcf", "*.psd", "*.dcnv",
}

local MB = 1024 * 1024

local TG_SIZE_MAX = 2000 * MB

local TG_SIZE_WARN = 200 * MB

local DIST_TOP_NUM = 10

local DIST_SMOKE_SEC = 5


local TIMEOUT_EXPIRED = 124


local function shq(s)
   return "'" .. (s:gsub("'", "'\\''")) .. "'"
end


local function popen_read(cmd)
   local p = io.popen(cmd, "r")
   if not p then return "" end
   local s = p:read("*a")
   p:close()
   return ((s or ""):gsub("%s+$", ""))
end


local function dist_git_sha()
   local sha = popen_read("git rev-parse --short HEAD 2>/dev/null")
   if sha == "" then return "nogit" end
   if popen_read("git status --porcelain -uno 2>/dev/null") ~= "" then
      sha = sha .. "-dirty"
   end
   return sha
end


local function dist_artifact_files(artifact, target)
   if target == "win" then
      return { artifact .. ".exe" }
   elseif target == "wasm" then
      return {
         artifact .. ".data", artifact .. ".html",
         artifact .. ".js", artifact .. ".wasm",
      }
   elseif target == "android" then
      return { artifact .. ".apk" }
   end
   return { artifact }
end



local function dist_smoke(stage, artifact, target)
   local run
   if target == "linux" then
      run = "./" .. artifact
   elseif target == "win" then
      if not cmd_try("command -v wine >/dev/null") then
         printc("%{yellow}tg: smoke пропущен — нет wine%{reset}")
         return true
      end
      run = "env WINEDEBUG=-all wine " .. artifact .. ".exe"
   else
      printc("%{yellow}tg: smoke для " .. target .. " не поддержан%{reset}")
      return true
   end

   local cmd = format(
   "cd %s && timeout %d %s", shq(stage), DIST_SMOKE_SEC, run)

   printc("%{blue}tg: smoke: " .. cmd .. "%{reset}")
   local _, _, code = os.execute(cmd)
   if code == 0 or code == TIMEOUT_EXPIRED then
      printc("%{green}tg: smoke ок%{reset}")
      return true
   end
   printc(format("%%{red}tg: smoke провален, код %s%%{reset}", tostring(code)))
   return false
end


local function dist_report(zip_path, full)
   local zq = shq(zip_path)
   if full then
      cmd_try("unzip -l " .. zq)
   end
   print(format("крупнейшие файлы (до %d):", DIST_TOP_NUM))
   cmd_try(format(
   "unzip -l %s | awk '$1 ~ /^[0-9]+$/ && NF >= 4' | sort -k1 -nr | head -%d",
   zq, DIST_TOP_NUM))

   local attr = lfs.attributes(zip_path)
   local size = attr and attr.size or 0
   print(format("размер пакета: %.1f MB", size / MB))
end



local function android_smoke(cfg, apk)
   if popen_read("adb get-state 2>/dev/null") ~= "device" then
      printc("%{yellow}tg: smoke пропущен — нет устройства adb%{reset}")
      return true
   end
   local pkg = cfg.android and cfg.android.package
   if not pkg then
      printc("%{red}tg: smoke — в bld.tl нет android.package%{reset}")
      return false
   end

   printc("%{blue}tg: smoke: adb install " .. apk .. "%{reset}")
   if not cmd_try("adb install -r " .. shq(apk)) then
      printc("%{red}tg: smoke — adb install не удался%{reset}")
      return false
   end
   cmd_try("adb logcat -c")
   cmd_try("adb shell am start -S -n " .. pkg .. "/android.app.NativeActivity")


   local pid = ""
   for _ = 1, 20 do
      pid = popen_read("adb shell pidof -s " .. pkg)
      if pid ~= "" then break end
      cmd_try("sleep 0.25")
   end
   if pid ~= "" then
      cmd_try("sleep " .. tostring(DIST_SMOKE_SEC))
      pid = popen_read("adb shell pidof -s " .. pkg)
   end
   cmd_try("adb shell am force-stop " .. pkg)

   if pid == "" then
      cmd_try("adb logcat -d | tail -100")
      printc("%{red}tg: smoke провален — процесс не жив%{reset}")
      return false
   end
   printc("%{green}tg: smoke ок%{reset}")
   return true
end





local function sub_dist_pack(_args, cfg, target)
   assert(cfg.artifact)
   local files = dist_artifact_files(cfg.artifact, target)
   if not has_files_in_dir(files) then
      printc(format(
      "%%{red}tg: нет артефакта %s, соберите: koh make -t %s%%{reset}",
      table.concat(files, " "), target))

      return nil, nil
   end

   local src_dir = lfs.currentdir()
   local name = string.match(src_dir, "[^/]+$")
   local mode = _args.release and "release" or "debug"
   local pkg = format("%s-%s-%s-%s", name, target, mode, dist_git_sha())


   if target == "android" then
      local apk_path = src_dir .. "/" .. pkg .. ".apk"
      cmd_do(format("cp %s %s", shq(files[1]), shq(apk_path)))
      if _args.smoke and not android_smoke(cfg, apk_path) then
         os.remove(apk_path)
         return nil, nil
      end
      printc("%{green}tg: пакет готов: " .. apk_path .. "%{reset}")
      return apk_path, pkg
   end
   local stage_root = "/tmp/koh_tg_" .. name
   local stage = stage_root .. "/" .. pkg

   cmd_do("rm -rf " .. shq(stage_root))
   cmd_do("mkdir -p " .. shq(stage))

   for _, f in ipairs(files) do
      cmd_do(format("cp %s %s/", shq(f), shq(stage)))
   end


   local d = cfg.dist or {}
   local copy = {}
   if target ~= "wasm" then
      for _, inc in ipairs(d.include or { "assets" }) do
         insert(copy, inc)
      end
   end
   for _, x in ipairs(d.extra and d.extra[target] or {}) do
      insert(copy, x)
   end
   for _, c in ipairs(copy) do
      if not cmd_try(format("cp -r --parents %s %s/", c, shq(stage))) then
         printc("%{red}tg: не скопирован '" .. c .. "'%{reset}")
         cmd_do("rm -rf " .. shq(stage_root))
         return nil, nil
      end
   end


   local excl = {}
   for _, x in ipairs(dist_exclude_default) do
      insert(excl, "-x " .. shq(pkg .. "/" .. x))
   end
   for _, x in ipairs(d.exclude or {}) do
      insert(excl, "-x " .. shq(pkg .. "/" .. x))
   end

   local zip_path = src_dir .. "/" .. pkg .. ".zip"
   os.remove(zip_path)
   local zip_cmd = format(
   "cd %s && zip -r -9 -q %s %s %s",
   shq(stage_root), shq(zip_path), shq(pkg), table.concat(excl, " "))

   if not cmd_try(zip_cmd) then
      printc("%{red}tg: zip завершился с ошибкой%{reset}")
      cmd_do("rm -rf " .. shq(stage_root))
      return nil, nil
   end


   if _args.smoke then
      local smoke_dir = stage_root .. "/smoke"
      cmd_do(format("unzip -q %s -d %s", shq(zip_path), shq(smoke_dir)))
      local ok = dist_smoke(smoke_dir .. "/" .. pkg, cfg.artifact, target)
      if not ok then
         cmd_do("rm -rf " .. shq(stage_root))
         os.remove(zip_path)
         return nil, nil
      end
   end

   cmd_do("rm -rf " .. shq(stage_root))
   printc("%{green}tg: пакет готов: " .. zip_path .. "%{reset}")
   return zip_path, pkg
end



local function android_sdk_path()
   return os.getenv("ANDROID_HOME") or "/opt/android-sdk"
end


local function latest_subdir(dir)
   local cmd = "ls -1 " .. shq(dir) .. " 2>/dev/null | sort -V | tail -1"
   local name = popen_read(cmd)
   if name == "" then
      return nil
   end
   return name
end


local function android_debug_keystore()
   local ks = os.getenv("HOME") .. "/.android/debug.keystore"
   if not lfs.attributes(ks) then
      cmd_do("mkdir -p " .. shq(os.getenv("HOME") .. "/.android"))
      cmd_do("keytool -genkeypair -keystore " .. shq(ks) ..
      " -storepass android -keypass android" ..
      " -alias androiddebugkey -keyalg RSA -keysize 2048" ..
      " -validity 10000 -dname 'CN=Android Debug,O=Android,C=US'")
   end
   return ks
end

local function android_manifest(cfg, a, extract)
   local tmpl_path = e.path_caustic .. "/android/AndroidManifest.xml.in"
   local f = io.open(tmpl_path, "r")
   if not f then
      printc("%{red}android: нет шаблона " .. tmpl_path .. "%{reset}")
      return nil
   end
   local tmpl = f:read("*a")
   f:close()

   local perms = {}
   for _, p in ipairs(a.permissions or {}) do
      insert(perms, format(
      '    <uses-permission android:name="android.permission.%s"/>', p))

   end

   local icon = ""
   if a.icon then
      icon = '\n        android:icon="@mipmap/ic_launcher"'
   end

   local vars = {
      PACKAGE = a.package,
      LABEL = a.label or cfg.artifact,
      ORIENTATION = a.orientation or "sensor",
      PERMISSIONS = concat(perms, "\n"),
      ICON = icon,
      EXTRACT_NATIVE_LIBS = tostring(extract),
   }
   local xml = tmpl:gsub("%${([%w_]+)}", function(k)
      return vars[k] or ""
   end)
   return xml
end




local function android_package(_args, cfg)
   local a = cfg.android
   if not a or not a.package then
      printc("%{red}android: в bld.tl нет android.package — " ..
      "задайте таблицу android, см. caustic-android.md%{reset}")
      return false
   end

   local root = lfs.currentdir()
   local so = "lib" .. cfg.artifact .. ".so"
   if not lfs.attributes(so) then
      printc("%{red}android: нет " .. so .. "%{reset}")
      return false
   end

   local sdk = android_sdk_path()
   local bt_ver = latest_subdir(sdk .. "/build-tools")
   if not bt_ver then
      printc("%{red}android: нет build-tools в " .. sdk .. "%{reset}")
      return false
   end
   local bt = sdk .. "/build-tools/" .. bt_ver



   local BT_PAGE_ALIGN_MIN = 35
   local bt_major = math.tointeger(tonumber(bt_ver:match("^(%d+)"))) or 0
   local page_align = bt_major >= BT_PAGE_ALIGN_MIN
   if not page_align then
      printc("%{yellow}android: build-tools " .. bt_ver .. " без zipalign -P, " ..
      ".so распаковываются при установке. Для прямой загрузки из APK: " ..
      "sdkmanager 'build-tools;35.0.0'%{reset}")
   end

   local target_sdk = a.target_sdk
   if not target_sdk then
      local plat = latest_subdir(sdk .. "/platforms") or ""
      target_sdk = math.tointeger(tonumber(plat:match("%d+")))
   end
   local jar = format("%s/platforms/android-%d/android.jar", sdk, target_sdk)
   if not lfs.attributes(jar) then
      printc("%{red}android: нет " .. jar .. "%{reset}")
      return false
   end

   local stage = root .. "/obj_android/apk"
   cmd_do("rm -rf " .. shq(stage))
   cmd_do("mkdir -p " .. shq(stage))

   local xml = android_manifest(cfg, a, not page_align)
   if not xml then
      return false
   end
   local manifest = stage .. "/AndroidManifest.xml"
   local mf = io.open(manifest, "w")
   mf:write(xml)
   mf:close()


   local res_zip = ""
   if a.icon then
      cmd_do("mkdir -p " .. shq(stage .. "/res/mipmap"))
      cmd_do(format("cp %s %s/res/mipmap/ic_launcher.png", shq(a.icon), shq(stage)))
      cmd_do(format("%s/aapt2 compile --dir %s/res -o %s/res.zip",
      bt, shq(stage), shq(stage)))
      res_zip = shq(stage .. "/res.zip")
   end

   local base = stage .. "/base.apk"
   local link = {
      bt .. "/aapt2 link",
      "-o " .. shq(base),
      "-I " .. shq(jar),
      "--manifest " .. shq(manifest),
      "--min-sdk-version " .. tostring(a.min_sdk or android_api),
      "--target-sdk-version " .. tostring(target_sdk),
      "--version-code " .. tostring(a.version_code or 1),
      "--version-name " .. shq(a.version_name or "0.1"),
      res_zip,
   }
   if not _args.release then

      insert(link, "--debug-mode")
   end
   cmd_do(concat(link, " "))





   for _, abi in ipairs(a.abis or { android_abi }) do
      local dir = stage .. "/lib/" .. abi
      cmd_do("mkdir -p " .. shq(dir))
      cmd_do(format("%s/llvm-strip --strip-debug -o %s/libmain.so %s",
      android_bin, shq(dir), shq(so)))
   end

   local zip_level = page_align and "-0" or "-9"
   cmd_do(format("cd %s && zip %s -r -q base.apk lib", shq(stage), zip_level))



   local d = cfg.dist or {}
   local assets = stage .. "/assets"
   cmd_do("mkdir -p " .. shq(assets))
   for _, inc in ipairs(d.include or { "assets" }) do
      if not cmd_try(format("cp -r --parents %s %s/", inc, shq(assets))) then
         printc("%{red}android: не скопирован '" .. inc .. "'%{reset}")
         return false
      end
   end
   local excl = {}
   for _, x in ipairs(dist_exclude_default) do
      insert(excl, "-x " .. shq("assets/" .. x))
   end
   for _, x in ipairs(d.exclude or {}) do
      insert(excl, "-x " .. shq("assets/" .. x))
   end
   cmd_do(format("cd %s && zip -r -q base.apk assets %s",
   shq(stage), concat(excl, " ")))

   local aligned = stage .. "/aligned.apk"
   local align_flags = page_align and "-P 16 -f" or "-f"
   cmd_do(format("%s/zipalign %s 4 %s %s",
   bt, align_flags, shq(base), shq(aligned)))

   local apk = root .. "/" .. cfg.artifact .. ".apk"
   local ks = android_debug_keystore()
   cmd_do(format(
   "%s/apksigner sign --ks %s --ks-pass pass:android " ..
   "--key-pass pass:android --out %s %s",
   bt, shq(ks), shq(apk), shq(aligned)))

   os.remove(apk .. ".idsig")

   local attr = lfs.attributes(apk)
   local size = attr and attr.size or 0
   printc(format("%%{green}android: %s (%.1f MB)%%{reset}", apk, size / MB))
   return true
end



local function android_run(cfg, args)
   local a = cfg.android
   local apk = cfg.artifact .. ".apk"
   cmd_do("adb install -r " .. shq(apk))
   cmd_do("adb logcat -c")

   local start = "adb shell am start -S -n " ..
   a.package .. "/android.app.NativeActivity"
   if args and #args > 0 then

      start = start .. " --es args " .. shq(shq(concat(args, " ")))
   end
   cmd_do(start)


   local pid = ""
   for _ = 1, 20 do
      pid = popen_read("adb shell pidof -s " .. a.package)
      if pid ~= "" then break end
      cmd_try("sleep 0.25")
   end
   if pid == "" then
      printc("%{red}android: процесс не запустился, полный logcat%{reset}")
      cmd_do("adb logcat -d | tail -100")
      os.exit(1)
   end
   cmd_do("adb logcat --pid=" .. pid)
end



function actions.tg(_args)
   local cfgs = search_and_load_cfgs_up("bld.lua")
   if not cfgs or not cfgs[1] then
      printc("%{red}tg: нет bld.lua в текущем каталоге%{reset}")
      os.exit(1)
   end


   if _args.login then
      local cmd = format("python3 %s/koh_tg.py --login", e.path_caustic)
      if _args.from then
         cmd = cmd .. " --from " .. shq(_args.from)
      end
      if not cmd_try(cmd) then os.exit(1) end
      return
   end

   local target = _args.target or "linux"
   _args.target = target

   if not _args.no_build and not _args.check then
      actions.make(_args)
   end

   local name = string.match(lfs.currentdir(), "[^/]+$")

   local tag = "#" .. (name:gsub("[^%w_]", "_"))
   local mode = _args.release and "release" or "debug"
   local last = popen_read("git log -1 --oneline 2>/dev/null")

   for _, cfg in ipairs(cfgs) do
      if cfg.artifact then
         local zip_path = sub_dist_pack(_args, cfg, target)
         if not zip_path then os.exit(1) end

         local attr = lfs.attributes(zip_path)
         local size = attr and attr.size or 0
         dist_report(zip_path, _args.check ~= nil)

         if _args.check then
            os.remove(zip_path)
         elseif size > TG_SIZE_MAX then
            printc(format(
            "%%{red}tg: пакет %.0f MB больше лимита TG %.0f MB, " ..
            "сузьте dist.include/exclude%%{reset}",
            size / MB, TG_SIZE_MAX / MB))

            os.exit(1)
         else
            if size > TG_SIZE_WARN then
               printc(format(
               "%%{yellow}tg: крупный пакет %.0f MB%%{reset}", size / MB))

            end
            if not _args.no_send then
               local caption = format(
               "%s %s %s %s\n%s", tag, cfg.artifact, target, mode, last)

               local send = format(
               "python3 %s/koh_tg.py -c %s %s",
               e.path_caustic, shq(caption), shq(zip_path))

               if not cmd_try(send) then
                  printc("%{red}tg: отправка не удалась%{reset}")
                  os.exit(1)
               end
            end
         end
      end
   end
end



local function backup(dep)
   if not dep.target then
      printc("%{red}could not do backup without target%{reset}")
      return
   end

   ut.push_current_dir()

   local path = e.path_rel_third_party_t[dep.target]
   chdir(path)

   print('backup')
   print('currentdir', lfs.currentdir())


   local backup_name = ut.bak_dir_path(dep.name)



















   local cmd = "rsync -a --info=progress2 " .. dep.name .. " " ..
   shq(backup_name)

   cmd_do(cmd)
   print("cmd", cmd)

   ut.pop_dir()
end

function actions.remove(_args)
   if verbose then
      print("actions.remove")
   end

   if not _args.target then
      die("You should explicitly specify target option")
   end

   local path = e.path_rel_third_party_t[_args.target]
   if not path then
      die("unknown target")
   end

   local dirnames = {}
   local dependencies_name_map = mods.get_deps_name_map()
   if _args.name and dependencies_name_map[_args.name] then
      table.insert(dirnames, get_dir(dependencies_name_map[_args.name]))
   else
      die("modules removing supported only by one name")





   end


   ut.push_current_dir()
   chdir(e.path_caustic)


   local deps_name_map = mods.get_deps_name_map()
   local dep = deps_name_map[_args.name]

   if _args.name and dep then
      dep.target = _args.target
      backup(dep)
   end

   print('dirnames', inspect(dirnames))

   chdir(path)
   ut._remove(path, dirnames)

   ut.pop_dir()
end


local function get_ready_includes(cfg, target)
   local ready_deps = get_ready_deps(cfg, target)


   local path = e.path_rel_third_party_t[target]

   local _includedirs = prefix_add(
   e.path_caustic .. "/",
   gather_includedirs(ready_deps, path))

   if _includedirs then
      table.insert(_includedirs, e.path_caustic .. "/src")
   end

   return _includedirs
end




local get_ready_deps_defines

function actions.compile_flags(_args)
   if verbose then
      print(
      "actions.compile_flags: currentdir", lfs.currentdir(),
      "_args", inspect(_args))

   end


   cmd_do(
   format("cp compile_flags.txt %s", shq(ut.bak_path("compile_flags.txt"))))

   local f = io.open("compile_flags.txt", "w")
   assert(f)

   local function put(s)
      f:write(s .. "\n")
      print(s)
   end

   local cfgs, _ = search_and_load_cfgs_up("bld.lua")

   local target = _args.target
   if not target then
      print("actions.compile_flags: target set to default value 'linux'")
      target = 'linux'
   end
   print('cfgs', inspect(cfgs))

   if target == 'wasm' then
      put("-DPLATFORM_WEB")
      put("-D__wasm__")
      put("-DECS_ID_32")
      local EMSDK = getenv('EMSDK')
      if not EMSDK then
         print('actions.compile_flags: could not get env EMSDK')
         return
      end
      put("-I" .. EMSDK .. '/upstream/emscripten/cache/sysroot/include')
   elseif target == 'linux' then
      put("-DGRAPHICS_API_OPENGL_43")
      put("-DPLATFORM_DESKTOP")
      put("-DPLATFORM=PLATFORM_DESKTOP")
   elseif target == 'android' then
      put("--target=" .. android_triple .. android_api)
      put("-DPLATFORM_ANDROID")
      put("-D__ANDROID__")
      put("-DGRAPHICS_API_OPENGL_ES3")
   end

   if cfgs then
      for _, cfg in ipairs(cfgs) do
         for _, include in ipairs(get_ready_includes(cfg, target)) do
            put("-I" .. include)
         end
         put("-Isrc")
         put("-I.")

         for _, define in ipairs(get_ready_deps_defines(cfg, target)) do
            put(define)
         end

         if cfgs[1].debug_define then
            for define, value in pairs(cfgs[1].debug_define) do
               assert(type(define) == 'string');
               assert(type(value) == 'string');
               put(format("-D%s=%s", upper(define), value))
            end
         end















      end
   else
      printc("%{red}could not generate compile_flags.txt%{reset}")
   end
end


local function make_l(list)
   local ret = {}
   local static_pattern = "%:static$"
   for _, v in ipairs(list) do

      if string.match(v, "-Wl") then
         insert(ret, v)
      else
         if string.match(v, static_pattern) then

            table.insert(ret, "-l" .. gsub(v, static_pattern, ""))
         else
            table.insert(ret, "-l" .. v)
         end
      end
   end
   return ret
end


local function split_libs_by_linkage(libs, target)
   local static_libs = {}
   local dynamic_libs = {}


   local system_libs = {
      ["m"] = true,
      ["stdc++"] = true,
      ["c"] = true,
      ["pthread"] = true,
      ["dl"] = true,
      ["rt"] = true,
      ["X11"] = true,
   }

   if target == 'win' then
      system_libs["gdi32"] = true
      system_libs["winmm"] = true
      system_libs["opengl32"] = true
      system_libs["ws2_32"] = true
      system_libs["ole32"] = true
      system_libs["setupapi"] = true
      system_libs["dl"] = nil
      system_libs["rt"] = nil
      system_libs["X11"] = nil
      system_libs["pthread"] = nil
      system_libs["stdc++"] = nil
   elseif target == 'android' then
      system_libs["log"] = true
      system_libs["android"] = true
      system_libs["EGL"] = true
      system_libs["GLESv3"] = true
      system_libs["OpenSLES"] = true
      system_libs["rt"] = nil
      system_libs["X11"] = nil
      system_libs["pthread"] = nil
   end

   for _, lib in ipairs(libs) do
      local libname = lib:match("%-l(.+)") or lib
      if system_libs[libname] then
         table.insert(dynamic_libs, lib)
      else
         table.insert(static_libs, lib)
      end
   end

   return static_libs, dynamic_libs
end




local verify_system_libs = {
   ["m"] = true, ["stdc++"] = true, ["c"] = true, ["pthread"] = true,
   ["dl"] = true, ["rt"] = true, ["X11"] = true,
   ["log"] = true, ["android"] = true, ["EGL"] = true, ["GLESv3"] = true,
   ["OpenSLES"] = true,
}



local function verify_links_in_libdirs(
   dep, links, libdirs, kind)




   local libdirs_list = {}
   for _, libdir in ipairs(libdirs) do
      table.insert(libdirs_list, libdir)
   end
   local base = e.path_abs_third_party[dep.target] .. "/"
   for _, link in ipairs(links) do
      if link:sub(1, 1) ~= "-" and not verify_system_libs[link] then
         local found = false
         for _, libdir in ipairs(libdirs_list) do
            local path = base .. libdir .. "/lib" .. link .. ".a"
            if ut.test_artifact_a_linux(path) then
               found = true
               break
            end
         end
         if not found then
            local msg = format(
            "verify_dep_artifacts_linux: модуль '%s' не собрал " ..
            "'lib%s.a' [%s] (libdirs: {%s})",
            dep.name, link, kind, table.concat(libdirs_list, ", "))

            printc("%{red}" .. msg .. "%{reset}")
            os.exit(1)
         end
      end
   end
end





local function verify_dep_artifacts_linux(dep)
   if dep.target ~= 'linux' then
      return
   end
   if not dep.build or not dep.links or not dep.libdirs then
      return
   end
   local links
   if type(dep.links) == 'function' then
      links = (dep.links)(dep)
   else
      links = dep.links
   end
   verify_links_in_libdirs(dep, links, dep.libdirs, "debug")

   if dep.links_release then
      local libdirs = dep.libdirs_release or dep.libdirs
      verify_links_in_libdirs(dep, dep.links_release, libdirs, "release")
   end
end

local function _build(dep)
   local _t0 = time_ms()
   print("_build:", dep.name)
   if dep.disabled then
      print(format("%s is disabled", dep.name))
      return
   end

   if not dep.build and not dep.build_w and
      not dep.build_win and not dep.build_android then
      print(format("%s is header-only, skip", dep.name))
      return
   end

   ut.push_current_dir()

   if not dep.dir then
      print("dep.dir == nil")
      print(inspect(dep))
      os.exit(1)
   end

   local ok_chd, errmsg_chd = chdir(dep.dir)
   if not ok_chd then
      print("current directory", lfs.currentdir())
      local msg = format(
      "_build: could not do chdir('%s') dependency with %s",
      dep.dir, errmsg_chd)

      printc("%{red}" .. msg .. "%{reset}")
      ut.pop_dir()
      return
   else
      print("_build: current directory is", lfs.currentdir())
   end

   local map = {
      ["function"] = function()

         local m = {
            ['wasm'] = 'build_w',
            ['linux'] = 'build',
            ['win'] = 'build_win',
            ['android'] = 'build_android',
         }

         local target_build_func_name = m[dep.target]
         print('target_build_func_name', target_build_func_name)
         assert(target_build_func_name)

         if dep[target_build_func_name] then
            dep[target_build_func_name](e, dep)
         else
            printc("%{red}_build: dep.name '" ..
            dep.name ..
            "', " .. target_build_func_name ..
            " not found")
         end

      end,
      ["string"] = function()
         local capture = match(dep.build, "@(%a+)")
         print(format("_build: capture '%s'", capture))
         if capture then
            local glo = _G
            local ptr = glo[capture]
            if not ptr then
               error(format(
               "_build: could not find capture '%s' if _G",
               capture))

            else
               if type(ptr) == 'function' then
                  ptr(dep)
               else
                  error("_build: bad type for ptr")
               end
            end
         else
            error("_build: bad build string format")
         end
      end,
   }








   local ok, errmsg = pcall(function()
      local tp = type(dep.build)
      print("_build: dep.build type is", tp)

      local build_func = map[tp]
      if not build_func then
         error("_build: bad type for 'tp'")
      end
      build_func()
   end)
   if not ok then
      print('build error:', errmsg)
   end

   if dep and dep.after_build then
      ok, errmsg = pcall(function()
         dep.after_build(e, dep)
      end)
      if not ok then
         print(inspect(dep), 'failed with', errmsg)
      end
   end

   verify_dep_artifacts_linux(dep)

   ut.pop_dir()
   time_print("_build: " .. dep.name, _t0)
end

local function sub_build(_args, path_rel, target)
   local _t0 = time_ms()
   mods = M.modules_instance(e, target)
   ut.push_current_dir()
   local deps = {}


   chdir(e.path_caustic)

   chdir(path_rel)


   if _args.name then
      print(format("build '%s'", _args.name))
      local dependencies_name_map = mods.get_deps_name_map()
      if dependencies_name_map[_args.name] then
         local dir = get_dir(dependencies_name_map[_args.name])
         local deps_map = get_map_dir2dep(mods)
         local dep
         local ok, errmsg = pcall(function()
            dep = deps_map[dir]
         end)

         if ok then
            table.insert(deps, dep)
         else
            local msg = format(
            "could not get '%s' dependency with %s",
            _args.name, errmsg)

            printc("%{red}" .. msg .. "%{reset}")
         end

      else
         print("bad dependency name", _args.name)
         ut.pop_dir()
         return
      end
   else


      for m in mods.iter() do
         table.insert(deps, m)
      end
   end

   if target == 'android' then
      deps = android_deps_filter(deps)
   end





   local ok, errmsg = pcall(function()
      for i, dep in ipairs(deps) do
         local _t1 = time_ms()
         _build(dep)
         time_print(format(
         "sub_build: dep[%d] %s", i, dep.name),
         _t1)
      end
   end)

   if not ok then
      printc("%{red}sub_build: error with " .. errmsg .. "%{reset}")
      print(debug.traceback())
   end

   ut.pop_dir()
   time_print("sub_build", _t0)
end

local function require_win_toolchain(target)
   if target == "win" and not host.is_windows and
      not lfs.attributes(e.cmake_toolchain_win) then
      die("для -t win нужен " .. e.cmake_toolchain_win)
   end
end

function actions.build(_args)
   local _t0 = time_ms()
   local target = _args.target
   if not target then
      target = 'linux'
   end
   require_win_toolchain(target)
   sub_build(_args, e.path_rel_third_party_t[target], target)
   time_print("actions.build", _t0)
end






local function doctor_report(
   st, ok, required,
   label, detail)

   local mark
   if ok then
      mark = "%{green}OK%{reset}  "
   elseif required then
      mark = "%{red}FAIL%{reset}"
      st.failures = st.failures + 1
   else
      mark = "%{yellow}WARN%{reset}"
      st.warnings = st.warnings + 1
   end
   local suffix = detail and detail ~= "" and " — " .. detail or ""
   printc(format("%s %-36s%s", mark, label, suffix))
end

local function doctor_command(
   st, name, required)

   local ok = host.command_exists(name)
   doctor_report(st, ok, required, name)
   return ok
end

local function doctor_path(
   st, label, path,
   want_dir, required)

   local attr = path and path ~= "" and lfs.attributes(path) or nil
   local ok = attr ~= nil
   if ok and want_dir then
      ok = attr.mode == "directory"
   elseif ok then
      ok = attr.mode == "file"
   end
   doctor_report(st, ok, required, label, path)
   return ok
end

local function doctor_commands(st, names)
   for _, name in ipairs(names) do
      doctor_command(st, name, true)
   end
end

local function doctor_android(st)
   doctor_path(st, "Android NDK", android_ndk, true, true)
   doctor_path(st, "Android clang", compiler_c.android, false, true)
   doctor_path(st, "Android clang++", compiler_cpp.android, false, true)
   doctor_path(st, "Android llvm-ar", ar.android, false, true)
   doctor_path(st, "Android llvm-ranlib", android_bin .. "/llvm-ranlib",
   false, true)

   doctor_path(st, "Android llvm-strip", android_bin .. "/llvm-strip",
   false, true)

   doctor_path(
   st, "Android CMake toolchain",
   android_ndk .. "/build/cmake/android.toolchain.cmake", false, true)


   local sdk = android_sdk_path()
   doctor_path(st, "Android SDK", sdk, true, true)
   local bt_ver = latest_subdir(sdk .. "/build-tools")
   doctor_report(st, bt_ver ~= nil, true, "Android build-tools", bt_ver)
   if bt_ver then
      local bt = sdk .. "/build-tools/" .. bt_ver
      doctor_path(st, "Android aapt2", bt .. "/aapt2", false, true)
      doctor_path(st, "Android zipalign", bt .. "/zipalign", false, true)
      doctor_path(st, "Android apksigner", bt .. "/apksigner", false, true)
   end

   local platform = latest_subdir(sdk .. "/platforms")
   doctor_report(st, platform ~= nil, true, "Android platform", platform)
   if platform then
      doctor_path(
      st, "Android android.jar",
      sdk .. "/platforms/" .. platform .. "/android.jar", false, true)

   end
   doctor_path(
   st, "Android manifest template",
   e.path_caustic .. "/android/AndroidManifest.xml.in", false, true)

   doctor_command(st, "keytool", true)
   doctor_command(st, "zip", true)
   doctor_command(st, "adb", false)
end

function actions.doctor(_args)
   local target = _args.target or "linux"
   local st = { failures = 0, warnings = 0 }

   printc("%{blue}== Общие инструменты ==%{reset}")
   doctor_path(st, "CAUSTIC_PATH", e.path_caustic, true, true)
   if host.is_windows then
      doctor_commands(st, {
         host.lua_command, "luarocks", "cyan", "git", "make", "cmake",
         "pkg-config", "gcc", "g++", "ar", "python3", "python",
         "autoreconf", "automake", "libtoolize", "fd", "luajit",
         "premake5",
      })
   else
      doctor_commands(st, {
         "lua5.4", "luarocks", "cyan", "git", "make", "cmake",
         "pkg-config", "gcc", "g++", "ar", "python3", "python",
         "autoreconf", "automake", "libtoolize", "fd", "luajit",
         "premake5",
      })
   end


   doctor_command(st, "curl", false)
   doctor_command(st, "unzip", false)
   doctor_command(st, "mold", false)

   printc(format("%%{blue}== Таргет: %s ==%%{reset}", target))
   if target == "win" then
      if host.is_windows then
         doctor_commands(st, { "gcc", "g++", "ar", "windres" })
      else
         doctor_commands(st, {
            "x86_64-w64-mingw32-gcc", "x86_64-w64-mingw32-g++",
            "x86_64-w64-mingw32-ar", "x86_64-w64-mingw32-windres",
         })
         doctor_path(
         st, "MinGW CMake toolchain", e.cmake_toolchain_win, false, true)

         doctor_command(st, "wine", false)
      end
   elseif target == "wasm" then
      doctor_commands(st, {
         "emcc", "em++", "emar", "emranlib", "emcmake", "emmake",
      })
      doctor_path(st, "EMSDK", os.getenv("EMSDK") or "", true, true)
   elseif target == "android" then
      doctor_android(st)
   end

   if st.failures > 0 then
      printc(format(
      "%%{red}doctor: ошибок %d, предупреждений %d%%{reset}",
      st.failures, st.warnings))

      os.exit(1)
   end
   printc(format(
   "%%{green}doctor: окружение для %s готово, предупреждений %d%%{reset}",
   target, st.warnings))

end

function actions.deps(_args)
   if _args.full then
      print(tabular(mods.modules()))
   else
      local shorts = {}
      for dep in mods.iter() do
         table.insert(shorts, dep.name)
      end
      print(tabular(shorts))
   end
end


local function run_parallel_uv(queue)
   local _t0 = time_ms()
   if profiling then
      print(format(
      "[TIME] run_parallel_uv: начало, задач: %d",
      #queue))

   end

   local errcode = 0

   local buf_err, buf_out = {}, {}






   local file_times = {}

   for _, t in ipairs(queue) do
      local _stdout = uv.new_pipe(false)
      local _stderr = uv.new_pipe(false)

      local src = profiling and
      (ut.task_get_source(t) or "?") or ""
      local t_start = time_ms()

      local _, _ = uv.spawn(
      t.cmd,
      {
         args = t.args,
         stdio = { nil, _stdout, _stderr },
      },
      function(code, _)
         errcode = errcode + code
         _stdout:read_stop()
         _stderr:read_stop()
         if profiling then
            insert(file_times, {
               name = src,
               elapsed = time_ms() - t_start,
            })
         end
      end)


      _stdout:read_start(function(err, data)
         assert(not err, err)
         if data then
            insert(buf_out, data)
         end
      end)
      _stderr:read_start(function(err, data)
         assert(not err, err)
         if data then
            insert(buf_err, data)
         end
      end)

   end

   uv.run('default')



   if profiling then
      table.sort(
      file_times,
      function(a, b)
         return a.elapsed > b.elapsed
      end)

      for _, ft in ipairs(file_times) do
         print(format(
         "[TIME]   файл %s: %.1f ms",
         ft.name, ft.elapsed))

      end
   end

   for _, line in ipairs(buf_out) do
      io.write(line)
   end
   for _, line in ipairs(buf_err) do
      io.write(line)
   end

   time_print("run_parallel_uv", _t0)

   if errexit_uv and errcode ~= 0 then
      os.exit(1)
   end
end

local function remove_cache_file(_args)
   if _args.clean and not _args.dry_run then
      ut.push_current_dir()
      chdir('src')
      if os.remove(cache_name) and verbose then
         print('cache removed')
      end
      ut.pop_dir()
   end
end

local function koh_link(objfiles, _args)
   local _t0 = time_ms()
   local target = _args.target
   assert(target)
   local lib_fname = "lib" .. libcaustic_name[target] .. ".a"



   local missing = {}
   for _, objfile in ipairs(objfiles) do
      if not lfs.attributes(objfile) then
         insert(missing, objfile)
      end
   end
   if #missing > 0 then
      die("koh_link: отсутствуют объектники: " .. concat(missing, ", "))
   end

   if lfs.attributes(lib_fname) then
      cmd_do("rm " .. lib_fname)
   end
   local cmd = ar[target] ..
   " -rcs  \"" ..
   lib_fname ..
   "\" " ..
   concat(objfiles, " ")

   if not cmd_do(cmd) then die("ar: не удалось собрать " .. lib_fname) end
   cmd_do("mv " .. lib_fname .. " ../" .. lib_fname)
   time_print("koh_link", _t0)
end



local function get_wasm_flags(_args)
   local release = _args.release

   local f = '' ..
   " -sERROR_ON_UNDEFINED_SYMBOLS=0 " ..

   "-s USE_PTHREADS=1 " ..
   "-pthread " ..
   "-matomics " ..
   "-mbulk-memory " ..

   "-s PTHREAD_POOL_SIZE=4 " ..

   " -DPLATFORM_WEB " ..
   "-s USE_GLFW=3 " ..



   "-s MIN_WEBGL_VERSION=2 " ..
   "-s MAX_WEBGL_VERSION=2 " ..
   "--preload-file ../assets " ..

   "--exclude-file '*.kra' " ..
   "--exclude-file '*.kra.*' " ..
   "--exclude-file '*~' " ..
   "-flto " ..
   "-s ALLOW_MEMORY_GROWTH=1 " ..

   "-sSTACK_SIZE=8388608 "

   if release then

      f = f ..
      "-O3 " ..
      "-DNDEBUG " ..

      "-s ASSERTIONS=0 "
   else

      f = f ..
      "-g " ..
      "-gsource-map " ..
      "-s ASSERTIONS " ..
      "-Os "
   end

   return f
end

local function make_L(ctx)
   local libsdirs = {}
   for _, libdir in ipairs(ctx.libsdirs) do
      insert(libsdirs, "-L" .. libdir)
   end
   return libsdirs
end



local function cfg_kind_valid(cfg)
   return cfg.kind == "app" or
   cfg.kind == "shared" or
   cfg.kind == "static"
end

local function project_link(ctx, cfg, _args, ninja)
   local _t0 = time_ms()

   local flags = ""








   if cfg.flags and type(cfg.flags) == 'table' then
      flags = flags .. concat(cfg.flags, " ")
   end

   local artifact = "../" .. cfg.artifact
   local cc = compiler_c[_args.target]
   assert(cc)

   if _args.target == 'wasm' then
      artifact = artifact .. ".html"
   elseif _args.target == 'win' then
      artifact = artifact .. ".exe"
   elseif _args.target == 'android' then

      artifact = "../lib" .. cfg.artifact .. ".so"
   end

   local is_shared = ""

   if not cfg_kind_valid(cfg) then
      printc("%{red} please add 'kind' field in bld.lua")
      os.exit(1)
   end

   if cfg.kind == "shared" then
      is_shared = " -shared "
      flags = flags .. " -fPIC "
   elseif cfg.kind == 'app' then
   elseif cfg.kind == 'static' then

   end


   local cmd = cc .. is_shared .. " -o \"" .. artifact .. "\" "






   if _args.target == 'win' then
      cmd = cmd .. " -static "
      if cfg.kind == 'app' then
         cmd = cmd .. " -mwindows "
      end
   end

   if _args.target == 'android' then

      cmd = compiler_cpp['android'] .. " -shared -o \"" .. artifact .. "\" " ..

      "-u ANativeActivity_onCreate " ..

      "-Wl,--wrap=fopen " ..

      "-Wl,-z,max-page-size=16384 " ..
      "-Wl,--no-undefined " ..
      "-static-libstdc++ "
   end


   if _args.target == 'wasm' then
      local shell_path = e.path_caustic .. "/shell.html"





      cmd = cc .. is_shared .. " -o \"" .. artifact .. "\" " ..
      get_wasm_flags(_args) ..



      "--shell-file " ..
      shell_path ..
      " "


   end



   local libsdirs = make_L(ctx)
   local libs = make_l(ctx.libs)


   local static_libs, dynamic_libs = split_libs_by_linkage(libs, _args.target)




   if not _args.no_asan and _args.target == 'linux' then
      cmd = cmd .. " -fsanitize=address "
   end

   cmd = cmd ..
   concat(ctx.objfiles, " ") ..
   " " ..
   concat(libsdirs, " ") ..
   " " ..
   flags ..
   " "


   if #static_libs > 0 then
      cmd = cmd .. "-Wl,-Bstatic " .. concat(static_libs, " ") .. " -Wl,-Bdynamic "
   end


   if #dynamic_libs > 0 then
      cmd = cmd .. concat(dynamic_libs, " ") .. " "
   end


   if _args.target == 'win' then
      cmd = cmd .. " -Wl,-Bstatic -lstdc++ -lpthread -Wl,-Bdynamic "
   end










   if ninja then
      local f = ninja

      f:write("rule link\n")
      f:write("  command = $COMMAND\n\n")


      local link_output = artifact
      local link_inputs = concat(ctx.objfiles, " ")
      local link_command = cmd

      f:write(string.format("build %s: link %s\n", link_output, link_inputs))
      f:write(string.format("  COMMAND = %s\n\n", link_command))
   else
      if verbose then
         print('project_link:', cmd)
      end
      if not cmd_do(cmd) then die("project_link: линковка не удалась") end
   end
   time_print("project_link", _t0)
end

local function _update(dep)
   ut.push_current_dir()
   chdir(e.path_caustic)
   if dep.update then
      backup(dep)
      chdir(e.path_rel_third_party .. "/" .. dep.dir)
      dep.update(e, dep)
   end
   ut.pop_dir()
end


function actions.update(_args)
   if _args.name then
      local dependencies_name_map = mods.get_deps_name_map()
      print('update for', _args.name)
      if dependencies_name_map[_args.name] then
         local dep = dependencies_name_map[_args.name]
         _update(dep);
      else
         print("bad dependency name", _args.name)
         return
      end
   else
      print("use only with --name option")
   end


















end


local function codegen_fresh(cg)
   if not cg.inputs or not cg.outputs then
      return false
   end
   local newest_in = 0
   for _, path in ipairs(cg.inputs) do
      local mtime = lfs.attributes(path, "modification")
      if not mtime then
         die("codegen: нет входного файла " .. path)
      end
      newest_in = math.max(newest_in, mtime)
   end
   for _, path in ipairs(cg.outputs) do
      local mtime = lfs.attributes(path, "modification")

      if not mtime or mtime <= newest_in then
         return false
      end
   end
   return true
end




local function codegen_dry_label(cg)
   local names = cg.outputs or {}
   if #names > 0 then
      return concat(names, ", ")
   end
   if cg.file_out then
      return cg.file_out
   end
   if cg.external then
      return "<external>"
   end
   return "<codegen>"
end

local function codegen(cg)
   local _t0 = time_ms()
   if codegen_fresh(cg) then
      if verbose then
         print("codegen: актуально, пропуск", inspect(cg.outputs))
      end
      return
   end







   if cg.external then
      ut.push_current_dir()
      local ok, errmsg = pcall(function()
         cg.external()
      end)
      if not ok then
         print("Error in calling 'external' codegen function", errmsg)
      end
      ut.pop_dir()
      return
   end

   if not cg.file_in or not cg.file_out then
      return
   end

   local lines = {}
   assert(cg.file_in)
   local file = io.open(cg.file_in, "r")
   if not file then
      print('codegen: could not open', cg.file_in)
      return
   end
   for line in file:lines() do
      table.insert(lines, line)
   end
   file:close()

   local on_write = nil
   if cg.on_write then
      on_write = cg.on_write
   else
      print("dummy on_write")
      on_write = function(_)
         return {}
      end
   end






   local marks = {}

   for i, line in ipairs(lines) do
      local capture = string.match(line, "{CODE_.*}")
      if capture then
         table.insert(marks, {
            linenum = i,
            capture = capture,
         })

         local last_mark = marks[#marks]
         if verbose then
            print('capture', last_mark.capture)
            print('paste_linenum', last_mark.linenum)
         end
      else
         if cg.on_read then
            cg.on_read(line)
         end
      end
   end

   local write_lines = {}

   local index = 1
   for mark_index, mark in ipairs(marks) do
      for j = index, mark.linenum - 1 do
         table.insert(write_lines, lines[j])
      end
      local gen_lines = cg.on_write(mark.capture)
      if not gen_lines then
         gen_lines = {}
      end
      for _, new_line in ipairs(gen_lines) do
         table.insert(write_lines, new_line)
      end
      local next_mark = marks[mark_index + 1]
      local next_index = #lines
      if next_mark then
         next_index = next_mark.linenum
      end
      index = next_index
      for j = mark.linenum + 1, next_index do
         table.insert(write_lines, lines[j])
      end
   end

   if cg.on_finish then
      cg.on_finish()
   end

   local outfile = io.open(cg.file_out, "w")
   if outfile then
      outfile:write(concat(write_lines, "\n"))
      outfile:close()
   else
      print(format("Could not open '%s' for writing", cg.file_out))
   end
   time_print("codegen", _t0)
end

get_ready_deps_defines = function(
   cfg, target)

   local ready_deps = get_ready_deps(cfg, target)
   local map_all_deps = {}


   for _, dep in ipairs(ut.deepcopy(mods.modules())) do
      map_all_deps[dep.name] = dep
   end

   for _, dep in ipairs(ready_deps) do
      map_all_deps[dep.name] = nil
   end

   local flags = {}
   for _, name in ipairs(ut.sorted_keys(map_all_deps)) do
      table.insert(flags, format("-DKOH_NO_%s", name:upper()))
   end

   for _, dep in ipairs(ready_deps) do
      table.insert(flags, format("-DKOH_%s", dep.name:upper()))
      if dep.custom_defines then

         local defines = dep.custom_defines(e, dep)
         if defines then
            for define in ipairs(defines) do
               table.insert(flags, format("-D%s", define))
            end
         end
      end
   end

   return flags
end

local function defines_apply(flags, defines)
   if not defines then
      return
   end



   for _, define in ipairs(ut.sorted_keys(defines)) do
      local value = defines[define]
      assert(type(define) == 'string');
      local value_str = value
      if type(value) == 'number' then
         value_str = tostring(value)
      end
      assert(type(value_str) == 'string');
      local s = format("-D%s=%s", upper(define), value_str);
      table.insert(flags, s)
   end
end

local function print_sorted_string(objfiles)
   local objfiles_sorted = {}
   for k, v in ipairs(objfiles) do
      objfiles_sorted[k] = v
   end
   table.sort(objfiles_sorted, function(a, b)
      return a < b
   end)
   print(tabular(objfiles_sorted))
end



local sub_make




local function koh_recompile(_args, cfg, _target)
   local _t0 = time_ms()
   ut.push_current_dir()
   chdir(e.path_caustic)
   if verbose then
      print("sub_make: currentdir", lfs.currentdir())
   end


   local local_cfgs = search_and_load_cfgs_up('bld.lua')

   for _, local_cfg in ipairs(local_cfgs) do
      local args = {
         headless = _args.headless,
         clean = _args.clean,
         no_asan = _args.no_asan,
         release = _args.release,
         dry_run = _args.dry_run,
      }



      local_cfg.release_define = cfg.release_define
      local_cfg.debug_define = cfg.debug_define


      remove_cache_file(_args)
      if not _args.dry_run then
         mkdir("obj_linux")
         mkdir("obj_wasm")
         mkdir("obj_win")
         mkdir("obj_android")
      end

      if verbose then
         printc("%{blue}sub_make:%{reset}", lfs.currentdir())
      end
      local _t1 = time_ms()
      sub_make(args, local_cfg, _target, run_parallel_uv)
      time_print("koh_recompile: sub_make итерация", _t1)
   end

   ut.pop_dir()
   time_print("koh_recompile", _t0)
end








function sub_make(
   _args, cfg, target, driver,
   push_num,
   driver_ctx)

   local _t0 = time_ms()
   assert(driver)
   _args.target = target


   mods = M.modules_instance(e, target)



   if _args.dry_run and cfg.artifact and not cfg_kind_valid(cfg) then
      die("make: задайте kind (app/shared/static) в bld.lua")
   end

   if verbose then
      print(format(
      "sub_make: _args %s, cfg %s, push_num %d",
      inspect(_args),
      inspect(cfg),
      push_num or 0))

   end

   local curdir = ut.push_current_dir()
   if verbose then
      print("sub_make: current directory", curdir)
      print('sub_make: cfg', inspect(cfg))
   end

   local src_dir = cfg.src or ""


   if src_dir ~= '' then
      local ok, errmsg = chdir(src_dir)
      if not ok then
         print(format(
         "sub_make: could not chdir to %q with %q", src_dir, errmsg))

         print(debug.traceback())
         os.exit(1)
      end
   end

   if _args.dry_run then
      printc("%{blue}dry-run: " .. lfs.currentdir() .. "%{reset}")
   end

   if not _args.no_codegen and cfg.codegen then
      local _t_cg = time_ms()
      local codegen_pending = false
      for _, v in ipairs(cfg.codegen) do
         if _args.dry_run then
            if not codegen_fresh(v) then
               codegen_pending = true
               print("codegen: would run " .. codegen_dry_label(v))
            end
         else
            codegen(v)
         end
      end
      if codegen_pending then
         printc("%{yellow}dry-run: codegen не выполнялся, " ..
         "список ниже основан на текущих файлах%{reset}")
      end
      time_print("sub_make: codegen цикл", _t_cg)
   end


   cache = Cache.new(cache_name)



   local exclude = {}


   if (cfg)['exclude'] then
      printc(
      "%{green}sub_make: bld.lua processing %{reset" ..
      "%{red}'exclude' field is deprecated, " ..
      "use 'exclude_files' instead")

      os.exit(1)
   end


   if cfg.exclude_files then
      for _, v in ipairs(cfg.exclude_files) do
         table.insert(exclude, v)
      end
   end


   if target == 'win' then
      local win_exclude = {
         "koh_ssimulacra.c",
         "koh_net.c",
         "koh_net.h",
         "koh_das.c",
         "koh_das_mt.c",
         "koh_dotool.c",
         "koh_inotifier.c",
      }
      for _, v in ipairs(win_exclude) do
         table.insert(exclude, v)
      end
   end



   if target == 'android' then
      local android_exclude = {
         "koh_dotool.c",
         "koh_inotifier.c",

         "koh_ssimulacra.c",
      }
      for _, v in ipairs(android_exclude) do
         table.insert(exclude, v)
      end
   end

   local objfiles = {}
   local defines = {}

   if target == 'linux' then
      insert(defines, "-DGRAPHICS_API_OPENGL_43")
      insert(defines, "-DPLATFORM=PLATFORM_DESKTOP")
      insert(defines, "-DPLATFORM_DESKTOP")
   elseif target == 'wasm' then

      insert(defines, "-DPLATFORM_WEB")

      insert(defines, "-DGRAPHICS_API_OPENGL_ES3")

      insert(defines, "-DECS_ID_32")
   elseif target == 'win' then
      insert(defines, "-DGRAPHICS_API_OPENGL_33")
      insert(defines, "-DPLATFORM_DESKTOP")
      insert(defines, "-D_WIN32")
      insert(defines, "-DWIN32")
      insert(defines, "-DPCRE2_STATIC")
      insert(defines, "-DUTF8PROC_STATIC")
   elseif target == 'android' then
      insert(defines, "-DPLATFORM_ANDROID")
      insert(defines, "-D__ANDROID__")
      insert(defines, "-DGRAPHICS_API_OPENGL_ES3")

      insert(defines, "-I" .. android_ndk .. "/sources/android/native_app_glue")
      insert(defines, "-DPCRE2_STATIC")
      insert(defines, "-DUTF8PROC_STATIC")
   end

   local _defines = concat(defines, " ")
   local _includes = concat({}, " ")

   local includes = {}

   local dirs = get_ready_includes(cfg, target)
   for _, v in ipairs(dirs) do
      _includes = _includes .. " -I" .. v
      table.insert(includes, "-I" .. v)
   end

   local flags = {}













   local lto_flag = "-flto=4"
   if target == 'wasm' or target == 'android' then
      lto_flag = "-flto"
   end

   if _args.link then
      if verbose then
         print("using lto: " .. lto_flag)
      end
      table.insert(flags, lto_flag)
   end

   local debugs = {}

   if target == 'wasm' then


      insert(flags, "-pthread")
   end

   defines_apply(flags, cfg.common_define)

   if _args.headless then
      table.insert(flags, "-DKOH_HEADLESS")
   end

   if not _args.release then


      if target == 'wasm' then

         table.insert(flags, "-g")
      else
         table.insert(flags, "-ggdb3")
      end
      debugs = { "-DDEBUG", "-g3", "-fno-omit-frame-pointer" }
      defines_apply(flags, cfg.debug_define)
   else



      table.insert(flags, "-O3")

      table.insert(flags, "-DNDEBUG")

      table.insert(flags, lto_flag)

      if _args.debug and target ~= 'wasm' then
         table.insert(flags, "-ggdb3")
      end

      defines_apply(flags, cfg.release_define)
   end

   _defines = _defines .. " " .. concat(debugs, " ")
   for _, define in ipairs(debugs) do
      table.insert(defines, define)
   end

   if not _args.no_asan and _args.target == 'linux' then
      table.insert(flags, "-fsanitize=address")
   end

   if cfg.flags and type(cfg.flags) == 'table' then
      for _, flag in ipairs(cfg.flags) do
         assert(type(flag) == 'string')
         table.insert(flags, flag)
      end
   end

   local common_flags = {
      "-Wall",
      "-Wcast-qual",
      "-Wstrict-aliasing",
   }
   if target == 'win' then

   elseif target == 'linux' then
      table.insert(common_flags, "-fPIC")
      table.insert(common_flags, "-latomic")
   elseif target == 'wasm' then


      table.insert(common_flags, "-fPIC")
   elseif target == 'android' then

      table.insert(common_flags, "-fPIC")
   end
   flags = ut.merge_tables(flags, common_flags)
   flags = ut.merge_tables(flags, get_ready_deps_defines(cfg, target))

   if verbose then
      print('flags')
      print(tabular(flags))
   end

   local _flags = concat(flags, " ")

   local path = e.path_rel_third_party_t[target]
   assert(path)


   local release = false
   if _args.release then release = true end
   local libsdirs = gather_libdirs_abs(cfg, mods.modules(), release)

   if target == 'linux' then

   end

   local libs = ut.merge_tables(
   get_ready_l(cfg, target, _args.headless ~= nil, release),
   get_ready_links_linux_only(cfg, target))


   if cfg.artifact then
      table.insert(libsdirs, e.path_caustic)

      local libcaustic = libcaustic_name[target]
      assert(libcaustic)
      table.insert(libs, 1, libcaustic)
   end


   local cwd = lfs.currentdir() .. "/"
   local output_dir



   local pre = "../"
   if src_dir == "" then
      pre = "./"
   end


   if target == 'linux' then
      output_dir = pre .. "obj_linux"
   elseif target == 'wasm' then
      output_dir = pre .. "obj_wasm"
   elseif target == 'win' then
      output_dir = pre .. "obj_win"
   elseif target == 'android' then
      output_dir = pre .. "obj_android"
   end

   local files_processed = ut.filter_sources(".", exclude)








   local to_record = {}
   local dry_total = 0
   local dry_recompile = 0

   local function gather_tasks(ext)
      local matched = {}
      for _, file in ipairs(files_processed) do
         if string.match(file, ".*%." .. ext .. "$") then
            insert(matched, file)
         end
      end

      local cc = compiler_c[target]
      assert(cc)

      local tasks = {}

      to_record = {}

      for _, file in ipairs(matched) do
         local _output = output_dir ..
         "/" ..
         gsub(file, "(.*%.)" ..
         ext ..
         "$", "%1o")
         local _dfile = gsub(_output, "%.o$", ".d")
         local _input = cwd .. file

         local args = {}

         for _, define in ipairs(defines) do
            table.insert(args, define)
         end

         for _, include in ipairs(includes) do
            table.insert(args, include)
         end



         local compile_libs = target ~= 'wasm' and target ~= 'android'
         if compile_libs then
            for _, libdir in ipairs(libsdirs) do
               table.insert(args, "-L" .. libdir)
            end
         end

         for _, flag in ipairs(flags) do
            table.insert(args, flag)
         end

         local function add_args(field, prefix)
            local fields = (cfg)[field]
            if fields then
               for _, f in ipairs(fields) do
                  insert(args, prefix .. f)
               end
            end
         end

         add_args('includes', '-I')



         insert(args, "-MMD")
         insert(args, "-MF")
         insert(args, _dfile)

         insert(args, "-o")
         insert(args, _output)
         insert(args, "-c")
         insert(args, _input)

         if compile_libs then
            for _, lib in ipairs(make_l(libs)) do
               table.insert(args, lib)
            end
         end

         local task = {
            cmd = cc,
            args = args,
         }





         table.insert(objfiles, _output)







         local needed = _args.all_sources or
         cache:should_recompile(file, task, _output)
         if _args.dry_run then
            dry_total = dry_total + 1
            if needed then
               dry_recompile = dry_recompile + 1
            end
            print(format(
            "%s: %s", needed and "recompile" or "up-to-date", file))

         end
         if needed then
            table.insert(tasks, task)
            table.insert(to_record, {
               fname = file, dfile = _dfile, task = task,
            })
         end
      end

      return tasks
   end



   local function record_deps()
      if _args.all_sources or _args.dry_run then return end
      for _, rec in ipairs(to_record) do
         cache:record(rec.fname, rec.task, rec.dfile)
      end
   end

   local function drive_and_record(tasks)
      if not _args.dry_run then
         driver(tasks, driver_ctx)
         record_deps()
      end
   end

   local tasks = {}

   local _t_gc = time_ms()
   tasks = gather_tasks("c")
   time_print("sub_make: gather_tasks(c)", _t_gc)
   local _t_dc = time_ms()
   drive_and_record(tasks)
   time_print("sub_make: driver(c)", _t_dc)

   local _t_gcpp = time_ms()
   tasks = gather_tasks("cpp")
   time_print("sub_make: gather_tasks(cpp)", _t_gcpp)
   local _t_dcpp = time_ms()
   drive_and_record(tasks)
   time_print("sub_make: driver(cpp)", _t_dcpp)

   if _args.dry_run then
      print(format(
      "dry-run: %d из %d требуют пересборки", dry_recompile, dry_total))

      cache = nil
      if cfg.artifact and cfg.kind ~= "shared" then
         koh_recompile(_args, cfg, target)
      end
      ut.pop_dir(push_num)
      time_print("sub_make", _t0)
      return
   end

   cache:save()
   cache = nil

   if verbose then
      print('objfiles')
      print_sorted_string(objfiles)
   end



   if cfg.artifact then


      if cfg.kind ~= "shared" then
         koh_recompile(_args, cfg, target)
      end

      if verbose then
         print("before project link", lfs.currentdir())
      end




      local ctx = {
         objfiles = objfiles,
         libsdirs = libsdirs,
         libs = libs,
      }

      if cfg.libsdirs then
         for _, lib in ipairs(cfg.libsdirs) do
            insert(ctx.libsdirs, lib)
         end
      end

      if cfg.libs then
         for _, lib in ipairs(cfg.libs) do
            insert(ctx.libs, lib)
         end
      end

      project_link(ctx, cfg, _args, driver_ctx)
   else


      koh_link(objfiles, _args)
   end

   ut.pop_dir(push_num)
   time_print("sub_make", _t0)
end

function actions.compile_commands(_args)
   if verbose then
      print(
      "actions.compile_commands: currentdir", lfs.currentdir(),
      "_args", inspect(_args))

   end

   local attrib_cc = lfs.attributes("compile_commands.json")
   if attrib_cc and attrib_cc.mode == 'file' then

      cmd_do(
      format(
      "cp compile_commands.json %s",
      shq(ut.bak_path("compile_commands.json"))))


   end

   local cfgs, _ = search_and_load_cfgs_up("bld.lua")

   if not cfgs or not cfgs[1] then
      die("could not generate compile_commands.json")
   end

   local target = _args.target
   if not target then
      print("actions.compile_commands: target set to default value 'linux'")
      target = 'linux'
   end
   print('cfgs', inspect(cfgs))








   local tasks = {}

   sub_make(_args, cfgs[1], target, function(q)
      for _, task in ipairs(q) do
         local task_no_libs = ut.task_remove_libs(task)
         local jt = {
            directory = lfs.currentdir(),
            file = ut.task_get_source(task),
            arguments = task_no_libs.args,
         }
         table.insert(jt.arguments, 1, task_no_libs.cmd)
         table.insert(tasks, jt)
      end
   end)




   local js = json.encode(tasks)
   local f = io.open("compile_commands.json", "w")
   if f then
      f:write(js)
   end

end

local function put_gdbinit()
   local gdbinit_exists = io.open(".gdbinit", "r")
   if gdbinit_exists then
      return
   end

   local dot_gdbinit = [[
set confirm off
r
]]
   local f = io.open(".gdbinit", "w")
   f:write(dot_gdbinit)
   f:close()
end

function actions.run(_args)
   local _t0 = time_ms()
   local cfgs, _ = search_and_load_cfgs_up("bld.lua")

   if not _args.no_reset then
      cmd_do("reset")
   end

   local _t_make = time_ms()
   actions.make(_args)
   time_print("actions.run: actions.make", _t_make)

   if not cfgs[1] then
      die("actions.run: no translation unit in bld.lua")
   end

   if not cfgs[1].artifact then
      die("actions.run: no artifact in bld.lua")
   end

   if _args.target == 'android' then
      android_run(cfgs[1], _args.args)
      return
   end

   local extra = ""
   if _args.args and #_args.args > 0 then
      extra = " " .. concat(_args.args, " ")
   end

   if host.is_windows and _args.target == "win" then
      local program = "./" .. cfgs[1].artifact .. host.exe_suffix
      local run_args = _args.args or {}
      if _args.debug then
         put_gdbinit()
         local gdb_args = { "--args", program, "--no-fork" }
         for _, a in ipairs(run_args) do
            insert(gdb_args, a)
         end
         program = "gdb"
         run_args = gdb_args
      end
      local code = host.run_status(program, run_args)
      if code ~= 0 then
         os.exit(code > 0 and code or 1)
      end
      return
   end

   local cmd
   if not _args.debug then
      cmd = "./" .. cfgs[1].artifact .. extra
   else
      put_gdbinit()
      cmd = "gdb --args ./" .. cfgs[1].artifact .. " --no-fork" .. extra
   end
   if verbose then
      print('cmd', cmd)
   end
   time_print("actions.run (до запуска)", _t0)


   local ok, how, code = os.execute(cmd)
   if not ok then

      os.exit(how == "signal" and 128 + code or code)
   end
end



local function hex_hash32(s)
   local hash = 0x811c9dc5
   for i = 1, #s do
      hash = (hash ~ string.byte(s, i)) & 0xffffffff
      hash = (hash * 0x01000193) & 0xffffffff
   end
   return format("%08x", hash)
end





local function parse_csv_line(line)
   local fields = {}
   local i = 1
   local len = #line
   while i <= len do
      if line:sub(i, i) == '"' then

         local j = line:find('"', i + 1, true)
         while j and j < len and line:sub(j + 1, j + 1) == '"' do
            j = line:find('"', j + 2, true)
         end
         if not j then
            j = len
         end

         local quoted = line:sub(i + 1, j - 1):gsub('""', '"')
         i = j + 1

         local suffix_start = i
         local comma_pos = line:find(',', i, true)
         if comma_pos then
            local suffix = line:sub(suffix_start, comma_pos - 1)
            insert(fields, (suffix ~= "" and suffix ~= " ") and
            (quoted .. suffix) or
            quoted)
            i = comma_pos + 1
         else
            local suffix = line:sub(suffix_start):match("^%s*(.-)%s*$")
            insert(fields, (suffix ~= "") and
            (quoted .. " " .. suffix) or
            quoted)
            i = len + 1
         end
      else

         local next_comma = line:find(',', i, true)
         if next_comma then
            insert(fields, line:sub(i, next_comma - 1))
            i = next_comma + 1
         else
            insert(fields, line:sub(i))
            i = len + 1
         end
      end
   end
   return fields
end










local function section_name_from_line(line)
   local quoted = line:match('^"([^"]+)"%s*$')
   if quoted then
      return quoted
   end

   local upper_name = line:match("^([%u%s]+)$")
   if upper_name then
      return upper_name
   end
   return nil
end


local function profile_skip_section(sec)
   if sec.name == "AMD uProf (Version:5.2.606.0)" or
      sec.name == "PERFORMANCE ANALYSIS REPORT" then

      return true
   end
   return false
end


local function parse_amd_csv(text)
   local sections = {}
   local lines = {}
   for line in text:gmatch("[^\n\r]+") do
      insert(lines, line)
   end

   local i = 1
   local current_sec

   while i <= #lines do
      local line = lines[i]


      if line:match("^%s*$") then
         if current_sec and not profile_skip_section(current_sec) then
            insert(sections, current_sec)
         end
         current_sec = nil
         i = i + 1
         goto continue
      end

      local sec_name = section_name_from_line(line)


      if not current_sec then
         current_sec = {
            name = sec_name or "",
            meta = {},
            header = {},
            rows = {},
         }
         i = i + 1
         goto continue
      end


      if sec_name then

         if not profile_skip_section(current_sec) then
            insert(sections, current_sec)
         end
         current_sec = {
            name = sec_name,
            meta = {},
            header = {},
            rows = {},
         }
         i = i + 1
         goto continue
      end


      local fields = parse_csv_line(line)


      local first_key = fields[1] and fields[1]:match("^(.*):%s*$")
      if first_key and #fields >= 2 then

         current_sec.meta[first_key] = fields[2] or ""
      elseif #current_sec.header == 0 then

         current_sec.header = fields
      else

         insert(current_sec.rows, fields)
      end

      i = i + 1
      ::continue::
   end


   if current_sec and not profile_skip_section(current_sec) then
      insert(sections, current_sec)
   end

   return sections
end


local function shorten_path(path)
   local is_quoted = false
   if path:sub(1, 1) == '"' and path:sub(-1) == '"' then
      is_quoted = true
      path = path:sub(2, -2)
   end

   local basename = path:match(".*/(.*)") or path

   local so_name = basename:match("^(lib.+%.so)%.%d")
   if so_name then
      return is_quoted and ('"' .. so_name .. '"') or so_name
   end

   local kernel = basename:match("^%[kernel%.")
   if kernel then
      return is_quoted and ('"[kernel]"') or "[kernel]"
   end
   return is_quoted and ('"' .. basename .. '"') or basename
end

local function profile_is_meta_section(name)
   return name == "EXECUTION" or
   name == "PROFILE DETAILS" or
   name == "MONITORED EVENTS" or
   name == "APPLICATION PERFORMANCE SNAPSHOT"
end

local function profile_print_section(
   sec, full)


   if not full and profile_is_meta_section(sec.name) then
      return
   end

   printc(
   "%{green}─── " ..
   sec.name ..
   " ───%{reset}")



   for key, value in pairs(sec.meta) do
      print(format("  %-30s %s", key .. ":", value))
   end


   if #sec.header > 0 and #sec.rows > 0 then
      local module_col
      for col_idx, h in ipairs(sec.header) do
         local h_stripped = h:
         gsub('^"', ''):gsub('"$', ''):
         match("^%s*(.-)%s*$")
         if h_stripped == "Module" or
            h_stripped == "MODULE" then

            module_col = col_idx
         end
      end


      local tbl = {}
      for _, row in ipairs(sec.rows) do
         local row_map = {}
         for col_idx, h in ipairs(sec.header) do
            local val = row[col_idx] or ""
            local h_stripped = h:
            gsub('^"', ''):gsub('"$', ''):
            match("^%s*(.-)%s*$")

            if col_idx == module_col then
               val = shorten_path(val)
            end
            row_map[h_stripped] = val:
            match("^%s*(.-)%s*$")
         end
         insert(tbl, row_map)
      end
      print(tabular(tbl))
   end

   print()
end


local profile_configs = {
   ["tbp"] = "Time-based Sampling — где программа проводит время",
   ["hotspots"] = "Hotspots — где программа проводит время + callstack",
   ["memory"] = "Cache Analysis — ложное разделение cache-line (IBS OP)",
}

function actions.profile(_args)
   local amd_profiler = getenv("AMD_PROFILER")
   if not amd_profiler then
      printc(
      "%{red}AMD_PROFILER не задана. " ..
      "Добавьте в ~/.zshrc:%{reset}")

      printc(
      "  export AMD_PROFILER=~/AMDuProf_Linux_x64_5.2.606/bin/")

      os.exit(1)
   end

   local config = _args.config or "tbp"
   if not profile_configs[config] then
      printc(
      "%{red}Неизвестный режим профилирования '" ..
      (config) .. "'. Доступные:%{reset}")

      for k, v in pairs(profile_configs) do
         print(format("  %-12s %s", k, v))
      end
      return
   end

   printc(
   "%{cyan}Режим: " .. (config) ..
   " — " .. profile_configs[config] .. "%{reset}")


   local cwd = lfs.currentdir()
   local cfgs, _ = search_and_load_cfgs_up("bld.lua")

   local artifacts = {}
   for _, cfg in ipairs(cfgs) do
      if cfg.artifact then
         insert(artifacts, cfg.artifact)
      end
   end

   if #artifacts == 0 then
      die("Нет artifact в bld.lua")
   end

   local unique = hex_hash32(cwd)
   local full = _args.full ~= nil

   for _, artifact in ipairs(artifacts) do
      local prof_dir = "/tmp/" ..
      artifact .. "_" .. unique ..
      "_" .. (config) .. "_prof"

      printc(
      "%{yellow}Профайлер не пересобирает, " ..
      "запускает текущий бинарник%{reset}")


      local extra = ""
      if _args.args and #_args.args > 0 then
         extra = " " .. concat(_args.args, " ")
      end

      local collect_cmd = format(
      "%s/AMDuProfCLI collect --config %s -o %s ./%s%s",
      amd_profiler, config, prof_dir, artifact, extra)

      cmd_do(collect_cmd)


      local session_dir
      for dir in lfs.dir(prof_dir) do
         if dir ~= "." and dir ~= ".." then
            local attr = lfs.attributes(
            prof_dir .. "/" .. dir)

            if attr and attr.mode == "directory" then
               session_dir = prof_dir .. "/" .. dir
               break
            end
         end
      end

      if not session_dir then
         die(
         "Не найден каталог сессии профайлера")

      end


      local csv_path = prof_dir .. "/report.csv"
      local report_cmd = format(
      "%s/AMDuProfCLI report -i %s --report-output %s",
      amd_profiler, session_dir, csv_path)

      cmd_do(report_cmd)


      local f = io.open(csv_path, "r")
      if not f then
         die("Не удалось открыть CSV отчёт")
      end
      local text = f:read("*a")
      f:close()

      local sections = parse_amd_csv(text)


      printc(
      "%{cyan}─── koh profile: " ..
      artifact ..
      " ───%{reset}")



      local duration = ""
      local threads = ""
      for _, sec in ipairs(sections) do
         if sec.meta["Profile Duration"] then
            duration = sec.meta["Profile Duration"]
         end
         if sec.meta["Number Of Threads"] then
            threads = sec.meta["Number Of Threads"]
         end
      end
      if duration ~= "" or threads ~= "" then
         local parts = {}
         if duration ~= "" then
            insert(parts, "Длительность: " .. duration)
         end
         if threads ~= "" then
            insert(parts, "Потоки: " .. threads)
         end
         print("  " .. concat(parts, " | "))
      end

      print()


      for _, sec in ipairs(sections) do
         profile_print_section(sec, full)
      end
   end
end

local function cfg_not_empty(cfg)
   local i = 0
   for _, _ in pairs(cfg) do
      i = i + 1
   end
   return i ~= 0
end


function actions.make(_args)
   local _t0 = time_ms()
   if _args.dry_run and _args.clean then
      die("make: сочетание --dry-run и -c не поддерживается")
   end
   if verbose then
      print('make:')

      print(inspect(_args))
   end
   local cfgs, push_num = search_and_load_cfgs_up("bld.lua")
   local target = _args.target or "linux"
   require_win_toolchain(target)
   local root = lfs.currentdir()


   if not _args.dry_run then
      mkdir("obj_linux")
      mkdir("obj_wasm")
      mkdir("obj_win")
      mkdir("obj_android")
   end
   for i, cfg in ipairs(cfgs) do
      if cfg_not_empty(cfg) then
         local _t1 = time_ms()
         remove_cache_file(_args)
         sub_make(_args, cfg, target, run_parallel_uv, push_num)
         time_print(format(
         "actions.make: cfg[%d]", i),
         _t1)
      end
   end


   if target == 'android' and not _args.dry_run then
      ut.push_current_dir()
      chdir(root)
      for _, cfg in ipairs(cfgs) do
         if cfg.artifact and cfg.kind == 'app' then
            if not android_package(_args, cfg) then
               os.exit(1)
            end
         end
      end
      ut.pop_dir()
   end
   time_print("actions.make", _t0)
end











































































local function run_ast(queue)
   local _t0 = time_ms()
   for _, t in ipairs(queue) do





      local ast_flags = "-fdump-tree-ssa"

      local cmd = t.cmd ..
      " " .. ast_flags ..
      " " .. table.concat(t.args, " ")

      cmd_do(cmd)
   end
   time_print("run_ast", _t0)
end

function actions.ast(_args)
   local cfgs, push_num = search_and_load_cfgs_up("bld.lua")
   local target = _args.target or "linux"
   for _, cfg in ipairs(cfgs) do
      if cfg_not_empty(cfg) then
         remove_cache_file(_args)
         sub_make(_args, cfg, target, run_ast, push_num)
      end
   end
end


































function actions.clean(_)


   local cfgs = search_and_load_cfgs_up("bld.lua")
   if not cfgs then
      printc("%{yellow}config file bld.lua is not found%{reset}")
      return
   end

   local cfg = cfgs[1]
   assert(cfg)
   if cfg.artifact then
      ut.cmd_try({
         "rm " .. cfg.artifact,
         "rm " .. cfg.artifact .. ".wasm",
         "rm " .. cfg.artifact .. ".data",
         "rm " .. cfg.artifact .. ".html",
         "rm " .. cfg.artifact .. ".js",
      })
   end

   os.remove("src/" .. cache_name)
   ut.cmd_try({
      "rm ./obj_linux/*.o",
      "rm ./obj_win/*.o",
      "rm ./obj_wasm/*.o",
      "rm ./obj_android/*.o",
   })
end

function actions.cppcheck(_args)
   mkdir("cppcheck-cache")



   _args.all_sources = true

   local cmd = "cppcheck " ..
   " -j6 " ..
   " --template=gcc " ..
   " --platform=unix64 " ..
   " --enable=warning,style,performance,portability,information " ..
   " --library=posix,emscripten,lua,opengl,pcre,sdl,windows " ..
   " --suppress=constParameterPointer " ..
   " --suppress=constParameterCallback " ..

   " --suppress=checkersReport " ..
   " --std=c11 --language=c --quiet " ..

   " --check-level=exhaustive " ..
   " --cppcheck-build-dir=cppcheck-cache " ..

   " --max-ctu-depth=4 "



   local cfgs, _ = search_and_load_cfgs_up("bld.lua")
   local target = 'linux'
   local files = {}
   local includes = {}
   local defines = {}
   sub_make(_args, cfgs[1], target, function(q)
      for _, task in ipairs(q) do




         insert(files, ut.task_get_source(task))




         for _, inc in ipairs(ut.task_get_includes(task)) do
            includes[inc] = true
         end
         for _, def in ipairs(ut.task_get_D(task)) do
            defines[def] = true
         end

      end
   end)


   local t = {}
   for i, _ in pairs(includes) do
      insert(t, i)
   end
   cmd = cmd .. concat(t, " ") .. " "

   local d = {}
   for i, _ in pairs(defines) do
      insert(d, i)
   end
   cmd = cmd .. concat(d, " ") .. " "


   local excluded = {}
   if cfgs[1].cppcheck_excluded then
      for _, pat in ipairs(cfgs[1].cppcheck_excluded) do
         insert(excluded, pat)
      end
   end
   if _args.exclude then
      insert(excluded, _args.exclude)
   end


   if #excluded > 0 then
      local filtered = {}
      for _, f in ipairs(files) do
         local skip = false
         for _, pat in ipairs(excluded) do
            if string.match(f, pat) then
               skip = true
               print(format(
               "cppcheck: исключён %s (шаблон '%s')", f, pat))

               break
            end
         end
         if not skip then
            insert(filtered, f)
         end
      end
      files = filtered
   end


   cmd = cmd .. concat(files, " ")

   cmd_do(cmd)
end


function actions.snapshot(_)
   local f = io.open("snapshot.lua", "w")
   if not f then return end

   local dump = serpent.block(mods.modules())
   print(dump)

   f:write(dump)
end

local function ctags_write(tags_fname, target, _args)
   assert(target)


   if verbose then
      print("ctags_write: _args", inspect(_args))
   end

   local attrib = lfs.attributes(tags_fname)
   if attrib and attrib.mode == 'file' then
      local msg = format(
      "file %q exists, load(Y,L) it or update(N,U)?", tags_fname)

      local inp = string.lower(readline(msg))
      if inp == "y" or inp == "l" then
         print("using current tag file")

      elseif inp == "n" or inp == "u" then
         print("scanning tags")
      else
         print(format("command %q is unknown", inp))
         return
      end
   end

   local tasks = {}

   local function on_tasks(queue)
      for _, v in ipairs(queue) do
         table.insert(tasks, v)
      end
   end

   local cfgs, push_num = search_and_load_cfgs_up("bld.lua")
   for _, cfg in ipairs(cfgs) do
      sub_make(_args, cfg, target, on_tasks, push_num)


   end

   local sources = {}
   for _, task in ipairs(tasks) do
      local src = ut.task_get_source(task)
      if src then
         table.insert(sources, src)
      else
         print("src is nil")
         print(debug.traceback())
      end
   end
















   local cmd = "ctags -R " ..
   "--output-format=json " ..
   "--fields=+neK " ..

   "--c-kinds=+defgpstuvmi " ..
   "--extras=+q 2>&1 " ..
   concat(sources, " ")

   local pipe = io.popen(cmd, "r")
   assert(pipe)

   local tags_f = io.open(tags_fname .. '.tmp', "w")

   local content = {}
   for line in pipe:lines() do
      local j = json.decode(line)

      table.insert(content, j)
      tags_f:write(line .. "\n")
   end

   tags_f:close()
   os.rename(tags_fname .. ".tmp", tags_fname)
   assert(content)




   printc("%{blue}ctags%{reset}")
end

function actions.ctags(_args)
   local target = _args.target or "linux"
   ctags_write('tags.jsonl', target, _args)
end

local function main()
   local parser = argparse()

   ut.do_parser_setup(parser, parser_setup)
   parser:command_target("command")

   parser:flag("-v --verbose", "подробный вывод для отладки")



   for _, name in ipairs({ "verbose", "completion" }) do
      if parser_setup[name] then
         die("команда '" .. name .. "' совпадает с глобальным флагом")
      end
   end

   parser:add_complete()

   if #arg == 0 then
      io.stderr:write(parser:get_help(), "\n")
      os.exit(1)
   end


   local _args = parser:parse()

   ut.warn_stale_tl(e.path_caustic)

   do
      if _args.verbose then
         verbose = true
      end
      if _args.profiling then
         profiling = true
         time_ms = function()
            return uv.hrtime() / 1e6
         end
         time_print = function(label, start)
            print(format(
            "[TIME] %s: %.1f ms", label, time_ms() - start))

         end
      end

      if verbose then
         printc("%{blue}" .. "VERBOSE_MODE" .. "%{reset}")
         print("CAUSTIC_PATH", e.path_caustic)
      end

      local cmd = (_args).command

      local action = (actions)[cmd]
      if not action then
         die("команда '" .. tostring(cmd) .. "' не реализована")
      end
      action(_args)
   end

end

if arg then
   main()
end

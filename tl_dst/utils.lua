local lfs = require('lfs')

require("global")
local chdir = lfs.chdir
local tabular = require("tabular").show
local format = string.format
local dir_stack = {}
local ansicolors = require('ansicolors')
local insert = table.insert
local inspect = require('inspect')



local function sorted_keys(t)
   local keys = {}
   for k in pairs(t) do
      table.insert(keys, k)
   end
   table.sort(keys)
   return keys
end

local function printc(...)
   print(ansicolors(table.concat({ ... })))
end


local function die(msg)
   io.stderr:write(ansicolors("%{red}" .. msg .. "%{reset}") .. "\n")
   os.exit(1)
end



local function remove_last_backslash(path)
   if #path > 1 and string.sub(path, -1, -1) == "/" then
      return string.sub(path, 1, -1)
   end
   return path
end









































local function shallow_copy(a)
   if type(a) == 'table' then
      local ret = {}
      for k, v in pairs(a) do
         ret[k] = v
      end
      return ret
   else
      return a
   end
end

local function deepcopy(orig)
   if type(orig) == 'table' then
      local copy = {}
      for orig_key, orig_value in pairs(orig) do
         if orig_key then
            copy[deepcopy(orig_key)] = deepcopy(orig_value)
         end
      end
      local mt = deepcopy(getmetatable(orig))
      setmetatable(copy, mt)
      return copy
   else
      return orig
   end
end

local function cat_file(fname)
   local ok, errmsg = pcall(function()
      local file = io.open(fname, "r")
      for line in file:lines() do
         print(line)
      end
   end)
   if not ok then
      print("cat_file: failed with", errmsg)
   end
end



local function filter_sources(path, exclude)

   local files = {}
   for file in lfs.dir(path) do
      local attrs = lfs.attributes(file)
      if attrs and attrs.mode == 'file' then
         table.insert(files, file)
      end
   end




   local files_processed = {}
   for _, file in ipairs(files) do
      local found = false
      if exclude then
         for _, pat in ipairs(exclude) do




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


























local function merge_tables(a, b)
   local tmp = {}
   for _, v in ipairs(a) do
      table.insert(tmp, v)
   end
   for _, v in ipairs(b) do
      table.insert(tmp, v)
   end
   return tmp
end
























local function template_dirs(dirs, pattern)
   local tmp = {}
   for _, v in ipairs(dirs) do
      table.insert(tmp, string.format(v, pattern))
   end
   return tmp
end

local function push_current_dir()
   local dir = lfs.currentdir()
   table.insert(dir_stack, dir)
   return dir
end

local function pop_dir(num)
   num = num or 0
   for _ = 0, num do
      lfs.chdir(table.remove(dir_stack, #dir_stack))
   end
end














local function git_is_repo_clean(
   dirpath, skip_unknown)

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















local function ripairs(t)
   local i = #t + 1
   return function()
      while i - 1 > 0 do
         i = i - 1
         return i, t[i]
      end
   end
end

local function filter(collection, cb)
   local tmp = {}
   for _, v in ipairs(collection) do
      if cb(v) then
         table.insert(tmp, v)
      end
   end
   return tmp
end

local function assert_file(fname)
   local f = io.open(fname, "r")
   if not f then
      print(debug.traceback())
      os.exit(1)
   end
end

local argparse = require('argparse')

local function do_parser_setup(
   parser, setup)

   local prnt = function(...)
      local _ = table.unpack({ ... })

   end

   prnt("do_parser_setup:")

   local names = {}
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


      local cmd_desc = setup_tbl.summary
      if setup_tbl.description then
         cmd_desc = cmd_desc and (cmd_desc .. "\n\n" .. setup_tbl.description) or
         setup_tbl.description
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
               opt:choices(targets_all)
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
            argument_tbl[1], argument_tbl[2])

            local desc = argument_tbl[3]
            p:argument(
            argument_tbl[1], desc):
            args(argument_tbl[2])
         end
      end
   end
end

local function cmd_do_execute(_cmd)
   assert(type(_cmd) == 'string')
   local ok = os.execute(_cmd)
   return not not ok







































end


local cmd_do = cmd_do_execute





local function cmd_try(cmd)
   if type(cmd) == 'string' then
      return os.execute(cmd) and true or false
   elseif type(cmd) == 'table' then
      local all_ok = true
      for _, v in ipairs(cmd) do
         if not os.execute(v) then
            all_ok = false
         end
      end
      return all_ok
   end
   return false
end



local function test_artifact_a_linux(fname)
   return os.execute("ar t " .. fname .. " >/dev/null 2>&1") and true or false
end


local function find_and_remove_cmake_cache()
   cmd_do('fd -HI "CMakeCache\\.txt" -x rm {}')
   cmd_do('fd -HI -t d "CMakeFiles" -x rm -rf {}')
   cmd_do('fd -HI "cmake_install\\.cmake" -x rm {}')
   cmd_do('fd -HI "CTestTestfile\\.cmake" -x rm {}')
end


















local function match_in_file(fname, pattern)
   local f = io.open(fname)
   assert(f)
   local i = 0
   for l in f:lines() do
      i = i + 1
      if string.match(l, pattern) then
         return true
      end
   end

   return false
end

local pattern_begin = "{CAUSTIC_PASTE_BEGIN}"
local pattern_end = "{CAUSTIC_PASTE_END}"

local function paste_from_one_to_other(
   src_fname, dst_fname,
   guard_coro)

   print(format(
   "paste_from_one_to_other: src_fname '%s', dst_fname '%s'",
   src_fname, dst_fname))

   local file_src = io.open(src_fname, "r")
   local file_dst = io.open(dst_fname, "a+")

   assert(file_src)
   assert(file_dst)

   local in_block = false
   if guard_coro and type(guard_coro) == 'thread' then
      local _, msg = coroutine.resume(guard_coro)
      file_dst:write(msg)
   end

   for line in file_src:lines() do
      if string.match(line, pattern_begin) then
         in_block = true
      end

      if in_block then

         file_dst:write(line .. "\n")
      end

      if in_block and string.match(line, pattern_end) then
         in_block = false
      end
   end

   if guard_coro and type(guard_coro) == 'thread' then
      local _, msg = coroutine.resume(guard_coro)
      file_dst:write(msg)
   end

   file_dst:close()
end



local function header_guard()
   local rnd_num = math.random(10000, 20000)

   coroutine.yield(table.concat({
      format("#ifndef GUARD_%s", rnd_num),
      format("#define GUARD_%s\n", rnd_num),
   }, "\n"))

   coroutine.yield("#endif\n")
end


local function readonly(root)
   if type(root) ~= "table" then return root end


   local cache = setmetatable({}, { __mode = "k" })

   local function wrap(t)
      if type(t) ~= "table" then return t end
      local hit = cache[t]
      if hit then return hit end

      local proxy

      local mt = {
         __index = function(_, k)
            local v = (t)[k]
            return (type(v) == "table") and wrap(v) or v
         end,
         __newindex = function()
            error("modules are read-only; use API to modify", 2)
         end,
         __pairs = function()
            local function iter(_, k)
               local nk, nv = next(t, k)
               if nk == nil then return nil end
               if type(nv) == "table" then nv = wrap(nv) end
               return nk, nv
            end
            return iter, nil, nil
         end,
         __ipairs = function()
            local function iter(_, i)
               i = i + 1
               local v = (t)[i]
               if v == nil then return nil end
               if type(v) == "table" then v = wrap(v) end
               return i, v
            end
            return iter, nil, 0
         end,
         __len = function() return #(t) end,
         __metatable = "readonly",
      }

      proxy = setmetatable({}, mt)
      cache[t] = proxy
      return proxy
   end

   return wrap(root)
end

local function test_readonly()
   local x = {
      p = {
         i = {},

      },
   }

   x.p.i[1] = 10
   local v1 = x.p.i[1]


   local ok, _ = pcall(function()
      local x_ro = readonly(x)
      local v2 = x_ro.p.i[1]
      assert(v1 == v2)
      x_ro.p.i[2] = "hehehe"
   end), string

   assert(ok == false)

   if not ok then

   end


   ok, _ = pcall(function()
      local x_ro = readonly(x)
      local v2 = x_ro.p.i[1]
      assert(v1 == v2)

   end), string

   assert(ok == true)



   ok = pcall(function()
      local ro = readonly({ a = 1 })
      rawset(ro, "b", 2)
   end)
   assert(ok == true)


   ok = pcall(function()

      local src = { 1, 2, 3 }
      local ro = readonly(src)
      table.insert(ro, 99)
      assert(#src == 3)
   end)
   assert(ok == false)
end

test_readonly()

local function rec_remove_dir(dirname)

   local ok, errmsg




























   ok, errmsg = lfs.rmdir(dirname)

   if ok then
      print('rec_remove_dir', errmsg)
      return
   end

   ok = pcall(function()
      for k in lfs.dir(dirname) do
         if k ~= '.' and k ~= '..' then
            local path = dirname .. '/' .. k





            ok, errmsg = pcall(function()
               os.remove(path)
            end)
            if not ok then
               print(format(
               "rec_remove_dir: could not remove file '%s' with %s",
               path, errmsg))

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
   end), string

   if not ok then
      print("rec_remove_dir:", errmsg)
   end

   ok, errmsg = lfs.rmdir(dirname)
end

local function _remove(path, dirnames)
   push_current_dir()
   chdir(path)

   if not string.match(lfs.currentdir(), path) then
      print("Bad current directory")
      pop_dir()
      return
   end

   local ok, errmsg = pcall(function()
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



local function mkdir_p(path)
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



local function warn_stale_tl(caustic_root)
   local src_dir = caustic_root .. "/tl_src"
   local dst_dir = caustic_root .. "/tl_dst"
   if not lfs.attributes(src_dir) or not lfs.attributes(dst_dir) then
      return false
   end

   local stale = {}
   local ok = pcall(function()
      for fname in lfs.dir(src_dir) do
         if fname:match("%.tl$") and not fname:match("%.d%.tl$") then
            local src = src_dir .. "/" .. fname
            local dst = dst_dir .. "/" .. fname:gsub("%.tl$", ".lua")
            local src_mtime = lfs.attributes(src, "modification")
            local dst_mtime = lfs.attributes(dst, "modification")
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
   local shown = {}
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
   caustic_root))

   return true
end




local function bak_dir()
   local dir = os.getenv("KOH_BAK_DIR")
   if not dir or dir == "" then
      dir = (os.getenv("HOME") or ".") .. "/.cache/koh-bak"
   end
   mkdir_p(dir)
   return dir
end







local function bak_path(fname)
   local cwd = lfs.currentdir()
   local base = string.match(cwd, "([^/]+)$") or cwd
   local clean = (string.gsub(fname, "/", "_"))
   local ts = os.date("%Y%m%d_%H%M%S")
   local path = format(
   "%s/%s-%s-%s.bak", bak_dir(), base, clean, ts)

   local num = 1
   while lfs.attributes(path) do
      num = num + 1
      path = format(
      "%s/%s-%s-%s-%d.bak", bak_dir(), base, clean, ts, num)

   end
   return path
end



local function bak_dir_path(dirname)
   local ts = os.date("%Y%m%d_%H%M%S")
   local path = format("%s/%s-%s", bak_dir(), dirname, ts)
   local num = 1
   while lfs.attributes(path) do
      num = num + 1
      path = format("%s/%s-%s-%d", bak_dir(), dirname, ts, num)
   end
   return path
end




local function write_file_bak(fname, data)
   local b = io.open(fname, "r")

   if b then
      local t = b:read("all")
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

local function task_get_source(task)
   for i = 1, #task.args do
      if task.args[i] == "-c" then
         return task.args[i + 1]
      end
   end
   return nil
end

local function task_get_D(task)
   local defines = {}
   for _, a in ipairs(task.args) do
      local inc = string.match(a, "-D(.*)")
      if inc then
         insert(defines, a)
      end
   end
   return defines
end

local function task_get_includes(task)
   local includes = {}
   for _, a in ipairs(task.args) do
      local inc = string.match(a, "-I(.*)")
      if inc then
         insert(includes, a)
      end
   end
   return includes
end

local function task_get_output(task)
   for i = 1, #task.args do
      if task.args[i] == "-o" then
         return task.args[i + 1]
      end
   end
   return nil
end



local function task_remove_libs(task)
   local copy = deepcopy(task)
   local args = copy.args
   local i = 1
   local in_group = false

   while i <= #args do
      local a = args[i]


      if a == "-Wl,--start-group" or string.match(a, "^%-Wl,--start%-group") then
         in_group = true
         table.remove(args, i)
      elseif a == "-Wl,--end-group" or string.match(a, "^%-Wl,--end%-group") then
         in_group = false
         table.remove(args, i)
      elseif in_group then

         table.remove(args, i)
      elseif string.match(a, "^%-l%S+") then

         table.remove(args, i)
      elseif string.match(a, "^%-L%S+") then

         table.remove(args, i)



      else
         i = i + 1
      end
   end

   return copy
end





pcall(require, 'koh')
local ok_ln, linenoise = pcall(require, 'linenoise')

local readline
local ln_map = linenoise
if ok_ln and ln_map and ln_map.readline then
   readline = ln_map.readline
else
   readline = function(prompt)
      io.write(prompt or "")
      io.flush()
      return io.read("l")
   end
end

return {
   readline = readline,
   _remove = _remove,
   readonly = readonly,
   header_guard = header_guard,
   match_in_file = match_in_file,

   find_and_remove_cmake_cache = find_and_remove_cmake_cache,
   cmd_do = cmd_do,
   cmd_try = cmd_try,
   test_artifact_a_linux = test_artifact_a_linux,
   printc = printc,
   sorted_keys = sorted_keys,
   die = die,
   ripairs = ripairs,
   filter = filter,
   git_is_repo_clean = git_is_repo_clean,
   cat_file = cat_file,

   filter_sources = filter_sources,
   merge_tables = merge_tables,
   pop_dir = pop_dir,
   push_current_dir = push_current_dir,
   shallow_copy = shallow_copy,
   template_dirs = template_dirs,
   deepcopy = deepcopy,
   assert_file = assert_file,
   do_parser_setup = do_parser_setup,
   remove_last_backslash = remove_last_backslash,
   paste_from_one_to_other = paste_from_one_to_other,
   write_file_bak = write_file_bak,
   bak_dir = bak_dir,
   bak_path = bak_path,
   bak_dir_path = bak_dir_path,
   warn_stale_tl = warn_stale_tl,
   task_get_source = task_get_source,
   task_get_D = task_get_D,
   task_get_includes = task_get_includes,
   task_remove_libs = task_remove_libs,
   task_get_output = task_get_output,
}




local lfs = require("lfs")
local uv = require("luv")






















local is_windows = package.config:sub(1, 1) == "\\"

local function normalize(path)
   return (string.gsub(path, "\\", "/"))
end

local function is_root(path)
   local p = normalize(path)
   return p == "/" or p == "//" or string.match(p, "^%a:/$") ~= nil
end

local function is_file(path)
   local attr = lfs.attributes(path)
   return attr ~= nil and attr.mode == "file"
end



local function command_exists(name)
   if string.find(name, "[/\\]") then
      return is_file(name)
   end

   local path = os.getenv("PATH") or ""
   local separator = is_windows and ";" or ":"
   local extensions = is_windows and
   { "", ".exe", ".cmd", ".bat" } or { "" }

   for dir in string.gmatch(
      path .. separator, "([^" .. separator .. "]*)" .. separator) do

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


   if profile and profile ~= "" and
      (home == "" or string.match(normalize(home), "^%a:/$")) then
      home = profile
   end

   local drive, tail = string.match(normalize(home), "^/(%a)/(.*)$")
   if drive then
      home = drive .. ":/" .. tail
   end
end

local lua_command = "lua5.4"
if is_windows and not command_exists(lua_command) then
   lua_command = "lua"
end


local function run_status(cmd, args)
   local exit_code = -1
   local process, pid = uv.spawn(cmd, {
      args = args,
      stdio = { 0, 1, 2 },
      hide = true,
   }, function(code, _)
      exit_code = code
   end)
   if not process then
      io.stderr:write("host.run: не удалось запустить " .. cmd ..
      ", pid/error: " .. tostring(pid) .. "\n")
      return -1
   end
   uv.run("default")
   return exit_code
end

local function run(cmd, args)
   return run_status(cmd, args) == 0
end

local function copy_file(src, dst)
   local ok, err = uv.fs_copyfile(src, dst, nil)
   if not ok then
      io.stderr:write("host.copy_file: " .. src .. " -> " .. dst ..
      ": " .. tostring(err) .. "\n")
   end
   return not not ok
end

local function copy_dir(src, dst)
   local attr = lfs.attributes(src)
   if not attr then
      return false
   end
   if attr.mode == "file" then
      return copy_file(src, dst)
   end
   if attr.mode ~= "directory" then
      return false
   end
   lfs.mkdir(dst)
   for entry in lfs.dir(src) do
      if entry ~= "." and entry ~= ".." then
         if not copy_dir(src .. "/" .. entry, dst .. "/" .. entry) then
            return false
         end
      end
   end
   return true
end

local M = {
   kind = is_windows and "windows" or "linux",
   is_windows = is_windows,
   exe_suffix = is_windows and ".exe" or "",
   shared_suffix = is_windows and ".dll" or ".so",
   home = normalize(home),
   lua_command = lua_command,
   normalize = normalize,
   is_root = is_root,
   command_exists = command_exists,
   run = run,
   run_status = run_status,
   copy_file = copy_file,
   copy_dir = copy_dir,
}

return M


require("global")
local host = require("host")

local ut = require('utils')

local cmd_do = ut.cmd_do
local find_and_remove_cmake_cache = ut.find_and_remove_cmake_cache
local inspect = require('inspect')
local lfs = require('lfs')
local chdir = lfs.chdir
local printc = ut.printc
local insert = table.insert
local format = string.format





local _modules

local function get_deps_name_map()
   local map = {}
   for _, dep in ipairs(_modules) do
      if map[dep.name] then
         print("get_deps_name_map: name dublicated", dep.name)
         os.exit(1)
      end
      map[dep.name] = dep
   end
   return map
end






local box2c_pin = {
   linux = "ac7c751eaeddbabdc1c4d41ae4f3a25d78627790",
   wasm = "ac7c751eaeddbabdc1c4d41ae4f3a25d78627790",
   win = "ac7c751eaeddbabdc1c4d41ae4f3a25d78627790",
   android = "ac7c751eaeddbabdc1c4d41ae4f3a25d78627790",
}







local function box2c_checkout_pin(dep)
   local sha = box2c_pin[dep.target]
   if not sha then
      printc("%{red}box2c_checkout_pin: нет пина box2c для таргета " ..
      tostring(dep.target) .. "%{reset}")
      return
   end
   if ut.cmd_try("git fetch --depth 1 origin " .. sha) then
      cmd_do("git checkout --force FETCH_HEAD")
   else
      cmd_do("git fetch origin")
      cmd_do("git checkout --force " .. sha)
   end
end









local raylib_disabled_formats = {
   "SUPPORT_FILEFORMAT_JPG",
   "SUPPORT_FILEFORMAT_GIF",
   "SUPPORT_FILEFORMAT_QOI",
   "SUPPORT_FILEFORMAT_MP3",
   "SUPPORT_FILEFORMAT_XM",
   "SUPPORT_FILEFORMAT_MOD",
   "SUPPORT_FILEFORMAT_QOA",
}


local function raylib_disable_defines()
   local t = {}
   for _, name in ipairs(raylib_disabled_formats) do
      insert(t, "-D" .. name .. "=0")
   end
   return table.concat(t, " ")
end


local function update_box2c(e, dep)
   ut.push_current_dir()
   local ok
   local path = e.path_abs_third_party[dep.target]
   ok = chdir(e.path_abs_third_party[dep.target])
   if not ok then
      printc("%{red}update_box2c: could not chdir to " .. path .. "%{reset}")
      return
   end
   ok = chdir(dep.dir)
   if not ok then
      printc(
      "%{red}update_box2c: could not chdir to " .. dep.dir .. "%{reset}")

      return
   end

   print("update_box2c", lfs.currentdir())

   if not ut.git_is_repo_clean(".", true) then
      printc("%{red}repository is dirty, nothing to do%{reset}")
      ut.pop_dir()
      return
   end
   printc("%{green}repository in clean state%{reset}")

   box2c_checkout_pin(dep)

   ut.pop_dir()
end

local function build_physfs(_, dep)
   find_and_remove_cmake_cache()
   cmd_do("make clean")




   local archives = {
      "ZIP=ON",
      "7Z=OFF", "GRP=OFF", "WAD=OFF", "CSM=OFF", "HOG=OFF", "MVL=OFF",
      "QPAK=OFF", "ROFS=OFF", "SLB=OFF", "ISO9660=OFF", "VDF=OFF",
      "LECARCHIVES=OFF", "POD=OFF",
   }
   local opts = {}
   for _, o in ipairs(archives) do
      insert(opts, "-DPHYSFS_ARCHIVE_" .. o)
   end
   cmd_do(cmake[dep.target] ..
   " -DPHYSFS_BUILD_STATIC=ON" ..
   " -DPHYSFS_BUILD_SHARED=OFF" ..
   " -DPHYSFS_BUILD_TEST=OFF " ..
   table.concat(opts, " ") ..
   " .")
   cmd_do(make[dep.target])
end

local function file_exists(fname)
   local f = io.open(fname, "r")
   if f then
      f:close()
      return true
   end
   return false
end

local function build_cimplot(e, dep)
   print("build_cimplot:")



















   cmd_do("git submodule update --init --force --recursive")




   local sources = { "implot/implot.cpp", "../cimgui/cimgui.cpp" }
   for _, src in ipairs(sources) do
      if not file_exists(src) then
         printc("%{red}build_cimplot: нет исходника '" .. src ..
         "' — file(GLOB) собрал бы неполную библиотеку%{reset}")
         os.exit(1)
      end
   end









   find_and_remove_cmake_cache()
   local path = e.path_abs_third_party[dep.target]
   local cxx_flags = format(
   "-DCMAKE_CXX_FLAGS='-I%s/raylib/src -g3 -DPLATFORM_DESKTOP -fPIC'",
   path)

   cmd_do(format(
   "cmake . -DIMGUI_STATIC=1 -DCMAKE_POLICY_VERSION_MINIMUM=3.5 %s",
   cxx_flags))

   cmd_do("make")

   if not file_exists("cimplot.a") then
      printc("%{red}build_cimplot: make не создал cimplot.a%{reset}")
      os.exit(1)
   end

   cmd_do("mv cimplot.a libcimplot.a")
end

local function build_implot(e, dep)
   print("build_implot:")
   local files_f = io.popen("fd '.*\\.cpp$'", "r")
   local files = {}
   for line in files_f:lines() do

      table.insert(files, line)
   end


   local deps_name_map = get_deps_name_map()

   local includes = deps_name_map["imgui"].includes
   assert(includes)
   local cxx_flags = ""
   for _, include in ipairs(includes) do
      local s = "-I" .. e.path_abs_third_party[dep.target] .. "/" .. include
      cxx_flags = cxx_flags .. s .. " "
   end


   cmd_do(
   compiler_cpp[dep.target] ..
   " -c " ..
   cxx_flags ..
   table.concat(files, " "))

end






local BOX2C_BUILD_DEBUG = "build_debug"
local BOX2C_BUILD_RELEASE = "build_release"

local function build_box2c_common(_, dep)


   box2c_checkout_pin(dep)


   find_and_remove_cmake_cache()
   os.remove("src/libbox2dd.a")

   local t = {}
   if dep.target == 'wasm' then
      insert(t, '-DCMAKE_C_FLAGS="-pthread -matomics -mbulk-memory" ')
      insert(t, '-DCMAKE_CXX_FLAGS="-pthread -matomics -mbulk-memory" ')
      insert(t, '-DCMAKE_EXE_LINKER_FLAGS="-pthread -s USE_PTHREADS=1" ')
   end
   local common = table.concat(t, " ") ..
   '-DBOX2D_BENCHMARKS=OFF ' ..
   '-DBOX2D_UNIT_TESTS=OFF ' ..
   '-DBOX2D_BUILD_DOCS=OFF ' ..
   '-DBOX2D_SAMPLES=OFF '

   local variants = {
      { BOX2C_BUILD_DEBUG, '-DCMAKE_BUILD_TYPE=Debug ' },
      { BOX2C_BUILD_RELEASE, '-DCMAKE_BUILD_TYPE=RelWithDebInfo ' ..
'-DBOX2D_VALIDATE=OFF ', },
   }
   for _, v in ipairs(variants) do
      local bdir, flags = v[1], v[2]
      cmd_do(cmake[dep.target] .. common .. flags .. '-S . -B ' .. bdir)
      cmd_do(make[dep.target] .. '-C ' .. bdir)
   end
end






local BOX3D_BUILD_DEBUG = "build_debug"
local BOX3D_BUILD_RELEASE = "build_release"

local function build_box3d_common(_, dep)


   find_and_remove_cmake_cache()
   os.remove("src/libbox3dd.a")





   local common = '-DBOX3D_SAMPLES=OFF ' ..
   '-DBOX3D_UNIT_TESTS=OFF ' ..
   '-DBOX3D_BENCHMARKS=OFF ' ..
   '-DBOX3D_DOCS=OFF '

   local variants = {
      { BOX3D_BUILD_DEBUG, '-DCMAKE_BUILD_TYPE=Debug ' },
      { BOX3D_BUILD_RELEASE, '-DCMAKE_BUILD_TYPE=RelWithDebInfo ' ..
'-DBOX3D_VALIDATE=OFF ', },
   }
   for _, v in ipairs(variants) do
      local bdir, flags = v[1], v[2]
      cmd_do(cmake[dep.target] .. common .. flags .. '-S . -B ' .. bdir)
      cmd_do(make[dep.target] .. '-C ' .. bdir)
   end
end


local function build_pcre2_w(_, dep)
   ut.push_current_dir()
   print("build_pcre2_w: dep.dir", dep.dir)
   chdir(dep.dir)
   print("build_pcre2_w:", lfs.currentdir())

   find_and_remove_cmake_cache()
   cmd_do("emcmake cmake .")
   cmd_do("emmake make")
   ut.pop_dir()
end






























local function cimgui_android_display_size_patch()
   local fname = "cimgui.cpp"
   local f = io.open(fname, "r")
   if not f then
      printc("%{red}cimgui_android_display_size_patch: нет " .. fname .. "%{reset}")
      os.exit(1)
   end
   local src = f:read("*a")
   f:close()

   local old = "#ifndef PLATFORM_DRM\n    if (IsWindowFullscreen())"
   local new = "#if !defined(PLATFORM_DRM) && !defined(PLATFORM_ANDROID)\n" ..
   "    if (IsWindowFullscreen())"
   local i, j = src:find(old, 1, true)
   if not i then
      if src:find(new, 1, true) then
         print("cimgui_android_display_size_patch: уже применён")
         return
      end
      printc("%{red}cimgui_android_display_size_patch: место не найдено " ..
      "(обновился rlImGui?)%{reset}")
      os.exit(1)
   end
   src = src:sub(1, i - 1) .. new .. src:sub(j + 1)
   f = io.open(fname, "w")
   f:write(src)
   f:close()
   print("cimgui_android_display_size_patch: применён")
end

local function build_cimgui_common(e, dep)
   local native_win = host.is_windows and dep.target == "win"
   print('build_cimgui:', inspect(dep))

   if host.is_windows then
      assert(host.run("git", {
         "submodule", "update", "--init", "--recursive", "--depth=1",
      }))
      assert(host.copy_file("../rlImGui/imgui_impl_raylib.h",
      "imgui_impl_raylib.h"))
   else
      cmd_do("git submodule update --init --recursive --depth=1")
      cmd_do("cp ../rlImGui/imgui_impl_raylib.h .")
   end







   local sources = { "cimgui.cpp", "imgui/imgui.cpp", "imgui/imgui_draw.cpp" }
   for _, src in ipairs(sources) do
      if not file_exists(src) then
         printc("%{red}build_cimgui_common: нет исходника '" .. src ..
         "' — file(GLOB) собрал бы неполную библиотеку%{reset}")
         os.exit(1)
      end
   end












   if dep.target == 'android' then
      cimgui_android_display_size_patch()
   end
   find_and_remove_cmake_cache()
   local path = e.path_abs_third_party[dep.target]
   local flags
   if dep.target == 'linux' then
      flags = "-g3 -DPLATFORM_DESKTOP -fPIC"
   elseif dep.target == 'wasm' then
      flags = "-g3 -DPLATFORM_WEB=1"
   elseif dep.target == 'win' then
      flags = "-g3 -DPLATFORM_DESKTOP"
   elseif dep.target == 'android' then
      flags = "-g3 -DPLATFORM_ANDROID -fPIC"
   else
      printc("%{red}build_cimgui_common:bad target " .. dep.target .. "%{reset}")
      os.exit(1)
   end
   local cxx_flags = native_win and
   format("-DCMAKE_CXX_FLAGS=-I%s/raylib/src -I%s/freetype/include %s",
   path, path, flags) or
   format("-DCMAKE_CXX_FLAGS='-I%s/raylib/src -I%s/freetype/include %s'",
   path, path, flags)
   local cmake_cmd = {
      cmake[dep.target],
      "-DIMGUI_STATIC=1",
      "-DNO_FONT_AWESOME=1",
      cxx_flags,
   }
   if dep.target == 'wasm' then
      insert(cmake_cmd, "-DPLATFORM_WEB=1")
   end
   if native_win then
      assert(host.run("cmake", {
         "-G", "MSYS Makefiles", "-DIMGUI_STATIC=1",
         "-DNO_FONT_AWESOME=1", cxx_flags, ".",
      }))
      assert(host.run("make", { "clean" }))
      assert(host.run("make", { "-j" }))
   else
      insert(cmake_cmd, ".")
      cmd_do(table.concat(cmake_cmd, " "))
      local c = make[dep.target]
      cmd_do(format("%s clean", c))
      cmd_do(format("%s -j", c))
   end






   if not file_exists("cimgui.a") then
      printc("%{red}build_cimgui_common: make не создал cimgui.a%{reset}")
      os.exit(1)
   end
   local pipe = io.popen(native_win and "ar t cimgui.a" or
   "ar t cimgui.a 2>/dev/null")
   local has_imgui = false
   for line in pipe:lines() do
      if line:match("imgui%.cpp%.o") then has_imgui = true; break end
   end
   pipe:close()
   if not has_imgui then
      printc(
      "%{red}build_cimgui_common: cimgui.a не содержит imgui.cpp.o " ..
      "— file(GLOB) собрал неполную библиотеку%{reset}")

      os.exit(1)
   end
end


local function build_pcre2(_, dep)
   ut.push_current_dir()
   print("pcre2_custom_build: dep.dir", dep.dir)
   chdir(dep.dir)
   print("pcre2_custom_build:", lfs.currentdir())

   find_and_remove_cmake_cache()
   cmd_do(cmake[dep.target] .. " .")
   cmd_do(make[dep.target])
   ut.pop_dir()
end

local function rlimgui_after_init(_, _)
   print("rlimgui_after_init:", lfs.currentdir())
end

local function cimgui_after_build(_, _)
   print("cimgui_after_build:", lfs.currentdir())

   if lfs.attributes("cimgui.a") then
      if host.is_windows then
         os.remove("libcimgui.a")
         assert(os.rename("cimgui.a", "libcimgui.a"))
      else
         cmd_do("mv cimgui.a libcimgui.a")
      end
   end
end


local function build_freetype_common(_, dep)
   print('build_freetype_common', dep.target)
   print('currentdir', lfs.currentdir())
   ut.push_current_dir()

   find_and_remove_cmake_cache()










   local cm = cmake[dep.target]
   print("build_freetype_common: cmake", cm)
   local c1 = "cmake -E make_directory build"
   local c2 = "cmake -E chdir build " .. cm ..
   "-DFT_DISABLE_HARFBUZZ=ON " ..
   "-DFT_DISABLE_BROTLI=ON " ..
   "-DFT_DISABLE_BZIP2=ON " ..
   "-DFT_DISABLE_ZLIB=ON " ..
   "-DFT_DISABLE_PNG=ON " ..
   " .."

   print("build_freetype_common: c1", c1)
   print("build_freetype_common: c2", c2)


   cmd_do(c1)
   cmd_do(c2)
   chdir("build")


   cmd_do(make[dep.target] .. " clean")
   cmd_do(make[dep.target])

   ut.pop_dir()
end


local function build_with_make_common(_, dep)
   if dep.target == 'wasm' then
      cmd_do("make clean")
      cmd_do("emmake make")
   elseif dep.target == 'linux' then
      cmd_do("make clean")
      cmd_do("make -j")
   elseif dep.target == 'win' or dep.target == 'android' then
      cmd_do("make clean")
      cmd_do(make[dep.target])
   end
end




local function build_genann(_, dep)
   cmd_do("make clean")
   cmd_do(make[dep.target] .. "CFLAGS='-O2 -g -fPIC' genann.o")
   cmd_do(ar[dep.target] .. " rcs libgenann.a genann.o")
end




local function build_wfc(_, dep)
   if dep.target == 'wasm' then
      cmd_do("make clean")
      cmd_do("emmake make wfctool")
   elseif dep.target == 'linux' then
      cmd_do("make clean")
      cmd_do("make -j wfctool")
   elseif dep.target == 'win' then
      cmd_do("make clean")
      cmd_do(make[dep.target] .. " wfctool")
   end
end

local function build_with_cmake_common(_, dep)
   print('build_with_cmake: current dir', lfs.currentdir())
   print('build_with_cmake: dep', inspect(dep))


   local linker_option = ' -DCMAKE_EXE_LINKER_FLAGS="-s INITIAL_MEMORY=67108864" '


   if dep.target ~= 'wasm' then
      linker_option = ''
   end

   local c1 = cmake[dep.target] .. linker_option ..
   " -DCMAKE_POLICY_VERSION_MINIMUM=3.5 ."
   local c2 = make[dep.target]
   print("build_with_cmake_common: c1", c1)
   print("build_with_cmake_common: c2", c2)
   cmd_do(c1)
   cmd_do(c2)
end

local function build_llama(_, _)
   ut.push_current_dir()

   ut.find_and_remove_cmake_cache()
   local cmd1 = "cmake -B build " ..
   "-DLLAMA_BUILD_TESTS=OFF " ..
   "-DLLAMA_BUILD_EXAMPLES=OFF " ..
   "-DLLAMA_BUILD_TOOLS=OFF " ..
   "-DBUILD_SHARED_LIBS=OFF"

   local cmd2 = "cmake --build build -j"
   cmd_do(cmd1)
   cmd_do(cmd2)

   ut.pop_dir()
end

local function build_tcc(_, dep)
   cmd_do("./configure")
   cmd_do(make[dep.target])
end




local function munit_native_windows_patch()
   local fname = "munit.c"
   local f = assert(io.open(fname, "r"))
   local src = f:read("*a")
   f:close()
   if src:find('GetTempFileNameA(".", "munit"', 1, true) then
      return
   end

   local function replace_once(old, new)
      local i, j = src:find(old, 1, true)
      assert(i, "munit_native_windows_patch: место не найдено: " .. old)
      src = src:sub(1, i - 1) .. new .. src:sub(j + 1)
   end

   replace_once(
   "  FILE* stderr_buf;\n",
   "  FILE* stderr_buf;\n" ..
   "#if defined(_WIN32) && defined(__MINGW32__)\n" ..
   "  char stderr_name[MAX_PATH] = {0};\n" ..
   "#endif\n")

   replace_once(
   "#if !defined(_WIN32) || defined(__MINGW32__)\n" ..
   "  stderr_buf = tmpfile();\n" ..
   "#else\n" ..
   "  tmpfile_s(&stderr_buf);\n" ..
   "#endif",
   "#if defined(_WIN32) && defined(__MINGW32__)\n" ..
   "  if (GetTempFileNameA(\".\", \"munit\", 0, stderr_name) != 0) {\n" ..
   "    stderr_buf = fopen(stderr_name, \"w+b\");\n" ..
   "  }\n" ..
   "#elif !defined(_WIN32)\n" ..
   "  stderr_buf = tmpfile();\n" ..
   "#else\n" ..
   "  tmpfile_s(&stderr_buf);\n" ..
   "#endif")

   replace_once(
   "      fflush(stderr);\n    }\n\n    fclose(stderr_buf);\n  }\n}",
   "      fflush(stderr);\n    }\n\n    fclose(stderr_buf);\n  }\n" ..
   "#if defined(_WIN32) && defined(__MINGW32__)\n" ..
   "  if (stderr_name[0] != '\\0') {\n" ..
   "    remove(stderr_name);\n" ..
   "  }\n" ..
   "#endif\n}")


   f = assert(io.open(fname, "w"))
   f:write(src)
   f:close()
end

local function build_munit_common(_, dep)
   if host.is_windows and dep.target == "win" then
      munit_native_windows_patch()
   end
   local flags = " -std=c11 "
   if dep.target ~= 'win' then
      flags = flags .. " -fPIC "
   end
   if dep.target == "wasm" then
      flags = flags .. " -pthread "
   end
   if dep.target == "android" then

      flags = flags .. " -DMUNIT_NO_NL_LANGINFO "
   end
   local cmd = compiler_c[dep.target] .. " -c munit.c " .. flags



   cmd_do(cmd)
   cmd_do(ar[dep.target] .. " rcs libmunit.a munit.o")
end

local function build_raylib_common(_, dep)
   find_and_remove_cmake_cache()

   if dep.target == 'linux' then
      print("build_raylib_common: lfs.cwd", lfs.currentdir())

      local defs = raylib_disable_defines()


      local ch = {}
      insert(ch, "-DPLATFORM=Memory ")
      insert(ch, "-DGRAPHICS=GRAPHICS_API_OPENGL_SOFTWARE ")
      insert(ch, "-DBUILD_EXAMPLES=OFF ")
      insert(ch, "-DCMAKE_BUILD_TYPE=Release")
      insert(ch, " -DCMAKE_C_FLAGS='" .. defs .. "'")
      local ah = "cmake " .. table.concat(ch, " ") .. " ."
      print("build_raylib_common: headless arguments'", ah, "'")
      cmd_do(ah)
      cmd_do("make clean")
      cmd_do("make -j")
      cmd_do("mv ./raylib/libraylib.a ./raylib/libraylib_headless.a")

      find_and_remove_cmake_cache()


      local c = {}
      insert(c, "-DPLATFORM=Desktop ")
      insert(c, "-DBUILD_EXAMPLES=OFF ")
      insert(c, "-DCMAKE_BUILD_TYPE=Release")
      insert(c, " -DCMAKE_C_FLAGS='" .. defs .. "'")
      local a = "cmake " .. table.concat(c, " ") .. " ."
      print("build_raylib_common: desktop arguments'", a, "'")
      cmd_do(a)
      cmd_do("make clean")
      cmd_do("make -j")


      chdir('src')
   elseif dep.target == 'wasm' then
      local EMSDK = os.getenv('EMSDK')
      if not EMSDK then
         print("build_raylib_common: could not get EMSDK env variable")
         return
      end

      chdir("src")
      cmd_do("make clean")




      local ccf = 'CUSTOM_CFLAGS="-pthread -matomics -mbulk-memory ' ..
      raylib_disable_defines() .. '"'
      local cmd = format(
      "make %s PLATFORM=PLATFORM_WEB EMSDK_PATH=%s", ccf, EMSDK)

      print('cmd', cmd)
      cmd_do(cmd)
      cmd_do("mv libraylib.web.a libraylib.a")


   elseif dep.target == 'win' then
      local c = {}
      insert(c, "-DPLATFORM=Desktop ")
      insert(c, "-DBUILD_EXAMPLES=OFF ")
      insert(c, "-DCMAKE_BUILD_TYPE=Release")
      insert(c, " -DCMAKE_C_FLAGS='" .. raylib_disable_defines() .. "'")
      local a = cmake[dep.target] ..
      table.concat(c, " ") .. " ."
      cmd_do(a)
      cmd_do("make clean")
      cmd_do(make[dep.target])
   elseif dep.target == 'android' then


      chdir("src")
      local args = {
         "make",
         "PLATFORM=PLATFORM_ANDROID",
         "ANDROID_NDK=" .. android_ndk,
         "ANDROID_ARCH=arm64",
         "ANDROID_API_VERSION=" .. tostring(android_api),
         "GRAPHICS=GRAPHICS_API_OPENGL_ES3",
         'CUSTOM_CFLAGS="' .. raylib_disable_defines() .. '"',
      }
      local cmd = table.concat(args, " ")
      cmd_do(cmd .. " clean")
      cmd_do(cmd .. " -j")
   end
























end

local function cimgui_after_init(e, dep)
   local native_win = host.is_windows and dep.target == "win"

   print("cimgui_after_init:", lfs.currentdir())




















   ut.push_current_dir()
   chdir(dep.dir)

   print("cimgui_after_init:", lfs.currentdir())

   local use_freetype = false



   if host.is_windows then
      assert(host.run("git", { "submodule", "update", "--init", "--recursive" }))
   else
      cmd_do('git submodule update --init --recursive')
   end
   ut.push_current_dir()
   chdir('generator')


   local lua_path = 'LUA_PATH="./?.lua;"$LUA_PATH'

   if host.is_windows then


      local targets = use_freetype and
      "internal noimstrv freetype" or "internal noimstrv"
      assert(host.run("bash", { "-c",
'export LUA_PATH="./?.lua;"$LUA_PATH; ' ..
'exec ./generator.sh -t "' .. targets .. '"',
      }))
   elseif use_freetype then
      cmd_do(lua_path .. ' ./generator.sh -t "internal noimstrv freetype"')
   else
      cmd_do(lua_path .. ' ./generator.sh -t "internal noimstrv"')
   end
   ut.pop_dir()
   print("cimgui_after_init: code was generated");

   find_and_remove_cmake_cache()

   assert(cmake[dep.target])

   local path = e.path_abs_third_party[dep.target]
   assert(path)





   print("AAAAAAAAAAAAAAAAAA")


   local cxx_flags = native_win and
   "-DCMAKE_CXX_FLAGS=" or "-DCMAKE_CXX_FLAGS='"



   printc("%{green}_modules:%{reset}", inspect(_modules))
   local deps_name_map = get_deps_name_map()
   print('deps_name_map', inspect(deps_name_map))
   local includes = deps_name_map["raylib"].includes
   for _, include in ipairs(includes) do
      local s = "-I" .. e.path_abs_third_party[dep.target] .. "/" .. include
      cxx_flags = cxx_flags .. s .. " "
   end



















   local flags
   if dep.target == 'linux' then
      flags = "-g3 -DPLATFORM_DESKTOP -fPIC"
   elseif dep.target == 'wasm' then
      flags = "-g3 -DPLATFORM_WEB=1"
   elseif dep.target == 'win' then
      flags = "-g3 -DPLATFORM_DESKTOP"
   elseif dep.target == 'android' then
      flags = "-g3 -DPLATFORM_ANDROID -fPIC"
   else
      printc(
      "%{red}build_cimgui_common:bad target " ..
      dep.target ..
      "%{reset}")

   end

   cxx_flags = cxx_flags ..
   " " ..
   flags ..
   " " ..
   format('-I%s/freetype/include -I%s/raylib/src', path, path)

   if not native_win then
      cxx_flags = cxx_flags .. "'"
   end

   printc('%{blue}cxx_flags%{reset}', cxx_flags)

   local cmake_cmd = {

      cmake[dep.target],
      "-DIMGUI_STATIC=1",
      "-DNO_FONT_AWESOME=1",
      cxx_flags,
   }

   if dep.target == 'wasm' then
      insert(cmake_cmd, "-DPLATFORM_WEB=1")
   end

   if use_freetype then
      insert(cmake_cmd, "-DIMGUI_FREETYPE=1")
      insert(cmake_cmd, "-DIMGUI_ENABLE_FREETYPE=1")
   end

   table.insert(cmake_cmd, " . ")

   printc(
   "%{blue} " .. format("cmake_cmd %s", inspect(cmake_cmd)) .. " %{reset}")

   if native_win then
      local args = {
         "-G", "MSYS Makefiles",
         "-DIMGUI_STATIC=1", "-DNO_FONT_AWESOME=1", cxx_flags,
      }
      if use_freetype then
         insert(args, "-DIMGUI_FREETYPE=1")
         insert(args, "-DIMGUI_ENABLE_FREETYPE=1")
      end
      insert(args, ".")
      assert(host.run("cmake", args))
   else
      cmd_do(table.concat(cmake_cmd, " "))
   end

   local rlimgui_pattern =
   "void%s*rlImGuiSetup(struct%s*igSetupOptions%s*%*opts);"
   local dst_fname = e.path_abs_third_party[dep.target] .. "/cimgui/cimgui.h";


   if not ut.match_in_file(dst_fname, rlimgui_pattern) then

      ut.paste_from_one_to_other(
      e.path_abs_third_party[dep.target] .. "/rlImGui/rlImGui.h",
      dst_fname,
      coroutine.create(ut.header_guard))


      ut.paste_from_one_to_other(
      e.path_abs_third_party[dep.target] .. "/rlImGui/rlImGui.cpp",
      e.path_abs_third_party[dep.target] .. "/cimgui/cimgui.cpp")

   else
      printc(
      "%{yellow}try to duplicate rlImGui stuff" ..
      " in cimgui module%{reset}")

   end





   local tp = e.path_abs_third_party[dep.target]
   if host.is_windows then
      assert(host.copy_file(
      tp .. "/rlImGui/imgui_impl_raylib.h",
      tp .. "/cimgui/imgui_impl_raylib.h"))

      assert(host.copy_dir(tp .. "/rlImGui/extras", tp .. "/cimgui/extras"))
   else
      cmd_do("cp " .. tp .. "/rlImGui/imgui_impl_raylib.h " .. tp .. "/cimgui/")
      cmd_do("ls ..")
      cmd_do("cp -r ../rlImGui/extras/ extras")
   end

   ut.pop_dir()
end

local function build_chipmunk(_, dep)
   print("chipmunk_custom_build:", lfs.currentdir())
   ut.push_current_dir()
   chdir(dep.dir)



   local opts = {
      "BUILD_DEMOS=OFF",
      "INSTALL_DEMOS=OFF",
      "BUILD_SHARED=OFF",
      "BUILD_STATIC=ON",
      "INSTALL_STATIC=OFF",
   }
   for k, opt in ipairs(opts) do
      opts[k] = "-D " .. opt
   end

   cmd_do(cmake[dep.target] .. " " .. table.concat(opts, " "))
   cmd_do(make[dep.target])
   ut.pop_dir()
end

local function build_lua_common(_, dep)
   if dep.target == 'wasm' then
      cmd_do('emmake make ' ..
      'CC=emcc ' ..
      'AR="emar rcs" ' ..
      'RANLIB=emranlib ' ..
      'CFLAGS="-Wall -O2 -fno-stack-protector -fno-common ' ..
      '-std=c99 ' ..
      '-DLUA_USE_LINUX" ' ..
      'MYLIBS="" ' ..
      'MYLDFLAGS=""')

   elseif dep.target == 'linux' then
      cmd_do("make clean")
      cmd_do("make -j CFLAGS+=' -fPIC'")
   elseif dep.target == 'win' then
      if host.is_windows then
         assert(host.run("make", { "clean" }))
         assert(host.run("make", {
            "CC=gcc", "AR=ar rc", "RANLIB=ranlib",
            "MYCFLAGS=-std=c99 -DLUA_USE_WINDOWS", "a",
         }))
      else
         cmd_do("make clean")
         cmd_do('make CC=x86_64-w64-mingw32-gcc ' ..
         'AR="x86_64-w64-mingw32-ar rc" ' ..
         'RANLIB=x86_64-w64-mingw32-ranlib ' ..
         'MYCFLAGS="-std=c99 -DLUA_USE_WINDOWS"')
      end
   elseif dep.target == 'android' then


      cmd_do("make clean")
      cmd_do(make[dep.target] ..
      'AR="' .. ar[dep.target] .. ' rcs" ' ..
      'CFLAGS="-Wall -O2 -fPIC -std=c99 -DLUA_USE_LINUX" ' ..
      'MYLIBS="" MYLDFLAGS="" a')
   else
      printc(
      "%{red}build_lua_common: bad target" .. dep.target .. "%{reset}")

   end
end




local function build_sol(_, _)

   cmd_do("python single/single.py")
end

local function utf8proc_after_build(_, _)
   cmd_do("rm libutf8proc.so")
end

local function copy_headers_to_wfc(_, _)
   print('copy_headers_to_wfc:', lfs.currentdir())
   cmd_do("cp ../stb/stb_image.h .")
   cmd_do("cp ../stb/stb_image_write.h .")
end

local libtess2_premake5 =
[[
local action = _ACTION or ""

workspace "libtess2"
    location "Build"
    configurations { "Debug", "Release" }
    platforms { "x64", "x86" }

    filter "configurations:Debug"
        defines { "DEBUG" }
        symbols "On"
        warnings "Extra"

    filter "configurations:Release"
        defines { "NDEBUG" }
        optimize "On"
        warnings "Extra"

project "tess2"
    kind "StaticLib"
    language "C"
    targetdir "Build"
    includedirs { "Include", "Source" }
    files { "Source/**.c" }

project "example"
    kind "ConsoleApp"
    language "C"
    targetdir "Build"
    includedirs { "Include", "Contrib" }
    files { "Example/example.c", "Contrib/**.c" }
    links { "tess2" }

    filter "system:linux"
        linkoptions { "`pkg-config --libs glfw3`" }
        links { "GL", "GLU", "m", "GLEW" }
        defines { "NANOVG_GLEW" }

    filter "system:windows"
        links { "glfw3", "gdi32", "winmm", "user32", "GLEW", "glu32", "opengl32" }
        defines { "NANOVG_GLEW" }

    filter "system:macosx"
        links { "glfw3" }
        linkoptions {
            "-framework OpenGL",
            "-framework Cocoa",
            "-framework IOKit",
            "-framework CoreVideo"
        }

]]

local function libtess2_after_init(_, _)
   printc('%{green}libtess2_after_init:%{green}')
   printc(lfs.currentdir())

   local f = io.open("premake5.lua", "w")
   if not f then
      printc('libtess2_after_init: could not create premake5.lua')
      return
   end

   f:write(libtess2_premake5)
   f:close()

end

local function build_md4c_common(_, _)


   ut.push_current_dir()
   chdir("src")
   cmd_do("gcc -c md4c.c")
   cmd_do("ar -rcs md4c.a md4c.o")
   ut.pop_dir()
end

local function build_libtess2_common(_, dep)
   cmd_do("premake5 gmake")
   ut.push_current_dir()
   chdir("Build")
   if dep.target == 'win' or dep.target == 'android' then


      cmd_do(make[dep.target] .. " tess2")
   else
      cmd_do("make")
   end
   ut.pop_dir()
end

_modules = {
























   {
      disabled = false,
      copy_for_wasm = true,
      description = "filesystem abstraction layer",
      custom_defines = nil,
      dir = "physfs",
      includes = {
         "physfs/src",
      },
      libdirs = {
         "physfs",
      },
      links = {

         "physfs",
      },
      links_internal = {},
      name = "physfs",
      url_action = "git",
      build = build_physfs,
      build_w = build_physfs,
      build_win = build_physfs,
      build_android = build_physfs,
      git_commit = "d70c3fcf06814f8608c8327d3e8136063ee0133d",
      url = "https://github.com/icculus/physfs.git",
   },



   {
      disabled = true,
      copy_for_wasm = false,
      description = "llm interface",
      custom_defines = nil,
      dir = "llama_cpp",
      includes = {
         "llama_cpp/include",
         "llama_cpp/ggml/include",
      },
      libdirs = {
         "llama_cpp/build/src",
         "llama_cpp/build/ggml/src",
         "llama_cpp/build/common",
      },
      links = {

         "ggml",
         "llama",
      },
      links_internal = {},
      name = "llama_cpp",
      url_action = "git",
      build = build_llama,
      git_commit = "e21d2d4ae26d6c5daf1602a1061aa4f8e722ca57",
      url = "https://github.com/ggerganov/llama.cpp",

   },




   {
      disabled = false,
      copy_for_wasm = true,
      description = "hash function for tables",
      custom_defines = nil,
      dir = "xxhash",
      includes = {
         "xxhash",
      },
      libdirs = { "xxhash" },

      links_internal = {},
      name = "xxhash",
      url_action = "git",
      build = build_with_make_common,
      build_w = build_with_make_common,
      build_win = build_with_make_common,
      build_android = build_with_make_common,
      git_commit = "1ec193eacfeae3e0da497373d41ccd850ebec9e5",
      url = "https://github.com/Cyan4973/xxHash.git",

   },




   {
      disabled = false,
      copy_for_wasm = true,
      description = "ttf fonts manipulation",
      custom_defines = nil,
      dir = "freetype",
      includes = {
         "freetype/include",
      },
      libdirs = { "freetype/build" },
      links = { "freetype" },
      links_internal = {},
      name = "freetype",
      url_action = "git",
      build = build_freetype_common,
      build_w = build_freetype_common,
      build_win = build_freetype_common,
      build_android = build_freetype_common,
      git_commit = "a059b237bb01eb3e4f9f8b1618dda8c117498bab",
      url = "https://github.com/freetype/freetype.git",

   },



   {
      disabled = true,
      description = "color worms moving on texture",
      custom_defines = nil,

      dir = "wormseffect",
      includes = {
         "wormseffect",
      },
      libdirs = { "wormseffect" },
      links = { "worms_effect" },
      links_internal = {},
      name = "wormseffect",
      url_action = "git",
      build = build_with_make_common,
      build_w = build_with_make_common,
      git_commit = "47e5efd8f85076c1145593934968d35db64ffeb5",
      url = "git@github.com:nagolove/raylib_colorwormseffect.git",
   },






















   {
      disabled = false,
      copy_for_wasm = true,
      build = build_with_cmake_common,
      build_w = build_with_cmake_common,
      build_win = build_with_cmake_common,
      description = "svg parsing library",
      dir = "nanosvg",
      includes = {
         "nanosvg/src",
      },
      libdirs = { "nanosvg" },
      links = { "nanosvg", "nanosvgrast" },
      links_internal = {},
      name = "nanosvg",
      url_action = "git",
      git_commit = "93ce879dc4c04a3ef1758428ec80083c38610b1f",
      url = "https://github.com/memononen/nanosvg.git",
   },



























   {
      disabled = false,
      copy_for_wasm = true,
      build = build_munit_common,
      build_w = build_munit_common,
      build_win = build_munit_common,
      build_android = build_munit_common,
      description = "munit testing framework",
      dir = "munit",
      includes = { "munit" },
      libdirs = { "munit" },
      links = { "munit" },
      links_internal = {},
      name = "munit",
      url_action = "git",
      git_commit = "ab289bb74722cddd3fdccde764552a8572687d31",
      url = "https://github.com/nagolove/munit.git",
   },



   {
      disabled = false,
      url_action = "git",
      name = "uthash",
      git_commit = "eeba1961f203869116a865e57c968e9c86e1b8c4",
      url = "https://github.com/troydhanson/uthash.git",
      build = nil,
      description = "C routines(hash containers etc)",
      dir = "uthash",

      includes = { host.is_windows and "uthash/src" or "uthash/include" },
      libdirs = {},
      links = {},
      links_internal = {},
      copy_for_wasm = true,
   },




























































   {
      disabled = false,
      build = build_pcre2,
      build_w = build_pcre2_w,
      build_win = build_pcre2,
      build_android = build_pcre2,
      description = "регулярные выражения",
      dir = "pcre2",
      includes = { "pcre2/src", "pcre2", "pcre2/interface" },
      libdirs = { "pcre2" },
      links = { "pcre2-8" },
      links_internal = { "libpcre2-8.a" },
      name = "pcre2",
      copy_for_wasm = true,
      url_action = "git",
      git_commit = "594abb8687c06216aa313e7a44dc1469dad4d32b",
      url = "https://github.com/PhilipHazel/pcre2.git",
   },




   {
      disabled = false,
      copy_for_wasm = true,
      name = "imgui",
      includes = {
         "imgui",
      },
      dir = "imgui",
      url_action = "git",
      git_commit = "9638c2839a12602321be73926aa93fcc0bc37480",
      url = "https://github.com/ocornut/imgui.git",
   },



   {
      disabled = true,
      copy_for_wasm = false,
      description = "graphs plotting for imgui",
      custom_defines = nil,
      dir = "implot",
      includes = {
         "implot",
         "implot",
      },
      libdirs = {
         "implot",
      },
      links = {
         "implot",
      },
      links_internal = {},
      name = "implot",
      url_action = "git",
      build = build_implot,
      git_commit = "3da8bd34299965d3b0ab124df743fe3e076fa222",
      url = "https://github.com/epezent/implot.git",
   },
































   {

      after_init = rlimgui_after_init,
      description = "raylib обвязка над imgui",
      dir = "rlImGui",
      disabled = false,

      name = "rlimgui",
      url = "https://github.com/nagolove/rlImGui.git",

      url_action = "git",
      copy_for_wasm = true,

      git_commit = "ad5d52cb7c598a72190b6fe3996d257d9dc794c7",
   },



   {
      copy_for_wasm = true,
      description = "библиотека для всякого",
      includes = { "raylib/src" },
      libdirs = {
         "raylib/src",
         "raylib/raylib",
      },

      links = function(dep)
         if dep.target == 'linux' then
            return {

               "-Wl,--start-group",
               "raylib",

               "-Wl,--end-group",
               "X11",
               "dl",
            }
         elseif dep.target == 'wasm' then

            return { "raylib" }
         elseif dep.target == 'win' then
            return {
               "-Wl,--start-group",
               "raylib",
               "-Wl,--end-group",
               "gdi32", "winmm", "opengl32",
            }
         elseif dep.target == 'android' then

            return { "raylib", "OpenSLES" }
         else
            printc(
            "%{red}bad target in links" .. dep.target .. "%{reset}")

         end
      end,

      links_internal = {
         "raylib",

      },
      name = 'raylib',
      dir = "raylib",
      build_w = build_raylib_common,
      build = build_raylib_common,
      build_win = build_raylib_common,
      build_android = build_raylib_common,
      url_action = "git",



      git_commit = "c58072d595690f11b844e0333032949b317af111",
      url = "https://github.com/raysan5/raylib.git",
   },



   {

      after_init = cimgui_after_init,

      after_build = cimgui_after_build,

      build = build_cimgui_common,
      build_w = build_cimgui_common,
      build_win = build_cimgui_common,
      build_android = build_cimgui_common,

      description = "C биндинг для imgui",
      dir = "cimgui",
      includes = { "cimgui", "cimgui/generator/output" },
      libdirs = { "cimgui" },
      links = { "cimgui" },
      links_internal = { "cimgui" },
      name = 'cimgui',
      url = 'https://github.com/cimgui/cimgui.git',
      url_action = "git",
      copy_for_wasm = true,



      git_commit = "d61baefa0ce2a9db938ffdeb29e64f90f44cc037",
   },





   {
      disabled = false,
      copy_for_wasm = false,
      description = "graphs plotting for imgui, C wrappers",
      custom_defines = nil,
      dir = "cimplot",
      includes = {
         "cimplot",
      },
      libdirs = {
         "cimplot",
      },
      links = {
         "cimplot",
      },
      links_internal = {},
      name = "cimplot",
      url_action = "git",
      build = build_cimplot,
      git_commit = "9981145d7bc916eb9877df6e451543c9134fc061",
      url = "https://github.com/cimgui/cimplot.git",
   },























   {
      disabled = false,
      build = build_genann,
      build_w = build_genann,
      build_win = build_genann,
      git_commit = "8dcd1db031c53176cffcbe4a7530ce040bb59b1d",
      copy_for_wasm = true,
      description = "простая библиотека для многослойного персетрона",
      dir = "genann",
      includes = { "genann" },
      libdirs = { "genann" },
      links = { "genann" },
      links_internal = { "genann" },
      name = 'genann',
      url_action = "git",
      url = "https://github.com/codeplea/genann.git",
   },




   {
      build = build_box2c_common,
      build_w = build_box2c_common,
      build_win = build_box2c_common,
      build_android = build_box2c_common,
      copy_for_wasm = true,
      description = "box2c - плоский игровой физический движок",
      dir = "box2c",

      includes = {
         "box2c/include",
         "box2c/src",
      },
      update = update_box2c,


      libdirs = { "box2c/build_debug/src" },
      libdirs_release = { "box2c/build_release/src" },
      links = { "box2dd" },
      links_release = { "box2d" },
      links_internal = { "box2dd" },
      name = 'box2c',
      git_commit = "d9b573238d334c86b8a36b2a5584a6a741f1363a",
      url = "https://github.com/erincatto/box2d.git",
      url_action = 'git',
   },



   {
      build = build_box3d_common,
      copy_for_wasm = true,
      description = "box3d - объёмный игровой физический движок",
      dir = "box3d",
      includes = {
         "box3d/include",
      },


      libdirs = { "box3d/build_debug/src" },
      libdirs_release = { "box3d/build_release/src" },
      links = { "box3dd", "m" },
      links_release = { "box3d", "m" },
      links_internal = { "box3dd" },
      name = 'box3d',


      git_commit = "8441b4a06d6d09dcfb0b0f704df4d847d1437b92",
      url = "https://github.com/erincatto/box3d.git",
      url_action = 'git',
   },



   {
      disabled = true,
      copy_for_wasm = true,
      build = build_chipmunk,
      build_win = build_chipmunk,
      dir = "Chipmunk2D",
      description = "плоский игровой физический движок",
      includes = { "Chipmunk2D/include" },
      libdirs = { "Chipmunk2D/src" },
      links = { "chipmunk" },
      links_internal = { "chipmunk" },
      name = 'chipmunk',
      url_action = 'git',
      git_commit = "79d9eca29ea0d7094ad81fd2381fed4fde8c6a5a",
      url = "https://github.com/nagolove/Chipmunk2D.git",
   },



   {
      build = build_lua_common,
      build_w = build_lua_common,
      build_win = build_lua_common,
      build_android = build_lua_common,
      copy_for_wasm = true,
      description = "lua интерпритатор",
      dir = "lua",
      includes = { "lua" },
      libdirs = { "lua" },
      links = { "lua" },
      links_internal = { "lua" },
      name = 'lua',
      url = "https://github.com/lua/lua.git",

      git_commit = "9fa63a62682c1353eeabd4575152941fa6f3e70f",
      url_action = "git",
   },



   {
      copy_for_wasm = true,
      disabled = true,
      name = "sol2",
      description = "C++ Lua bindins",
      build = build_sol,
      build_w = build_sol,
      dir = "sol2",
      git_commit = "c1f95a773c6f8f4fde8ca3efe872e7286afe4444",
      url = "https://github.com/ThePhD/sol2.git",
      url_action = "git",
   },

























   {
      build = build_with_make_common,
      build_w = build_with_make_common,
      build_win = build_with_make_common,
      build_android = build_with_make_common,
      after_build = utf8proc_after_build,
      copy_for_wasm = true,
      description = "библиотека для работы с utf8 Юникодом",
      dir = "utf8proc",
      includes = { "utf8proc" },
      libdirs = { "utf8proc" },
      links = { "utf8proc" },
      links_internal = { "utf8proc" },
      name = 'utf8proc',
      git_commit = "1fe43f5a6d9c628f717c5ec8aeaeae4a9adfd167",
      url = "https://github.com/JuliaLang/utf8proc.git",
      url_action = "git",
   },



   {
      copy_for_wasm = true,
      description = "набор библиотека заголовочных файлов для разных нужд",
      dir = "stb",
      includes = { "stb" },
      name = 'stb',
      git_commit = "ae721c50eaf761660b4f90cc590453cdb0c2acd0",
      url = "https://github.com/nothings/stb.git",
      url_action = "git",
   },



   {
      dir = "wfc",
      build = build_wfc,
      build_w = build_wfc,
      build_win = build_wfc,
      after_init = copy_headers_to_wfc,
      copy_for_wasm = true,

      description = "библиотека для генерации текстур алгоритмом WaveFunctionCollapse",
      name = 'wfc',
      url_action = "git",
      git_commit = "f7c3fb76d55405932a6d443a311348019b632886",
      url = "https://github.com/nagolove/wfc-avx.git",
   },



   {
      dir = "libtess2",
      after_init = libtess2_after_init,
      build = build_libtess2_common,
      build_w = build_libtess2_common,
      build_win = build_libtess2_common,
      build_android = build_libtess2_common,
      copy_for_wasm = true,
      includes = { "libtess2/Include" },
      libdirs = { "libtess2/Build" },
      links = { "tess2" },
      links_internal = { "tess2" },
      description = "разбиение контуров на треугольники",
      name = 'libtess2',
      url_action = "git",
      git_commit = "9a450cc9e5b4b79c36b89648f8b92fe65b6dd407",
      url = "https://github.com/memononen/libtess2",
   },



   {
      disabled = true,
      dir = "md4c",
      build = build_md4c_common,
      build_w = build_md4c_common,
      copy_for_wasm = true,
      includes = { "md4c/src" },
      libdirs = { "md4c/src" },
      links = { "md4c" },
      links_internal = { "md4c" },
      description = "sax парсер markdown",
      name = 'md4c',
      url_action = "git",
      git_commit = "481fbfbdf72daab2912380d62bb5f2187d438408",
      url = "https://github.com/mity/md4c.git",
   },



   {
      disabled = false,
      copy_for_wasm = false,
      description = "tiny c compiler, runtime compilation",
      dir = "tinycc",
      includes = { "tinycc" },
      libdirs = { "tinycc" },
      links = { "tcc" },
      links_internal = { "tcc" },
      name = "tcc",
      url_action = "git",
      build = build_tcc,
      git_commit = "601a0882148f11575367c5f2e54261cad9b00141",
      url = "https://github.com/TinyCC/tinycc.git",
   },


}

local function modules_instance(e, target)
   assert(e)
   local self = {}
   local modules = {}

   if not target then
      target = 'linux'
   end

   local path_base = e.path_abs_third_party[target]
   assert(path_base)


   for _, m in ipairs(_modules) do
      local m_copy = ut.deepcopy(m)
      m_copy.target = target
      if m_copy.dir then
         m_copy.path_abs = path_base .. "/" .. m_copy.dir




      else
         m_copy.path_abs = nil
      end
      table.insert(modules, m_copy)
   end


   self.iter = function()
      return coroutine.wrap(function()
         for _, module in ipairs(modules) do

            coroutine.yield(ut.readonly(module))
         end
      end)
   end

   self.get_deps_name_map = function()
      local map = {}

      for _, dep in ipairs(modules) do
         if map[dep.name] then
            print("get_deps_name_map: name dublicated", dep.name)
            os.exit(1)
         end
         map[dep.name] = dep
      end
      return map
   end

   self.modules = function()
      local m = {}
      for _, mod in ipairs(modules) do
         table.insert(m, mod)
      end
      return m
   end

   return self
end

return {
   modules_instance = modules_instance,
}

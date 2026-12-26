-- vim: fdm=marker
require "global"
local host = require "host"

local ut = require 'utils'
--local git = require 'git'
local cmd_do = ut.cmd_do
local find_and_remove_cmake_cache = ut.find_and_remove_cmake_cache
local inspect = require 'inspect'
local lfs = require 'lfs'
local chdir = lfs.chdir
local printc = ut.printc
local insert = table.insert
local format = string.format

--local modules = require "modules"

--global modules: {Dependency}

local _modules: {Dependency}

local function get_deps_name_map(): {string: Dependency}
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

-- Пины box2c по таргетам. Все таргеты на одном коммите main (ac7c751e):
-- API с b2Pos/b2WorldTransform, DrawLineFcn, b2TaskCallback(ctx) и
-- встроенным планировщиком потоков. Таблица по таргетам оставлена, чтобы
-- при поломке одного таргета откатить только его. Голый main НЕ тянем —
-- API box2d меняется без обратной совместимости.
local box2c_pin: {string: string} = {
    linux = "ac7c751eaeddbabdc1c4d41ae4f3a25d78627790",
    wasm  = "ac7c751eaeddbabdc1c4d41ae4f3a25d78627790",
    win   = "ac7c751eaeddbabdc1c4d41ae4f3a25d78627790",
    android = "ac7c751eaeddbabdc1c4d41ae4f3a25d78627790",
}

-- Чекаут запиненного коммита box2c для текущего таргета (shallow).
-- Вызывается cwd = каталог box2c. origin уже указывает на erincatto/box2d
-- (см. git.clone_with_checkout). Нужен и в сборке (build_box2c_common), т.к.
-- хук dep.update дёргается только из `koh update`, а не из koh init/build —
-- иначе win остаётся на базовом клоне d9b57323 (DrawSegmentFcn) и ломает
-- #ifdef _WIN32-ремап в koh_b2.c.
local function box2c_checkout_pin(dep: Dependency)
    local sha = box2c_pin[dep.target]
    if not sha then
        printc("%{red}box2c_checkout_pin: нет пина box2c для таргета "
            .. tostring(dep.target) .. "%{reset}")
        return
    end
    if ut.cmd_try("git fetch --depth 1 origin " .. sha) then
        cmd_do("git checkout --force FETCH_HEAD")
    else
        cmd_do("git fetch origin")
        cmd_do("git checkout --force " .. sha)
    end
end

-- Отключённые форматы raylib (см. modules_<t>/raylib/src/config.h). Все
-- SUPPORT_FILEFORMAT_* в config.h под #ifndef-гардами, поэтому -D...=0
-- переопределяет дефолт без EXTERNAL_CONFIG_FLAGS/CUSTOMIZE_BUILD — на всех
-- таргетах один механизм: cmake (-DCMAKE_C_FLAGS) и make (CUSTOM_CFLAGS).
-- JPG и так 0 по умолчанию в пинах 6.0/6.1-dev — фиксируем явно, чтобы
-- смена дефолта апстримом ничего не включила. 3D-форматы мешей
-- (OBJ/MTL/IQM/GLTF/VOX/M3D) и BMP оставлены включёнными: OBJ/GLTF/IQM
-- грузит koh-raylib-examples, BMP нужен потенциальному Windows-клипборду.
local raylib_disabled_formats: {string} = {
    "SUPPORT_FILEFORMAT_JPG",
    "SUPPORT_FILEFORMAT_GIF",
    "SUPPORT_FILEFORMAT_QOI",
    "SUPPORT_FILEFORMAT_MP3",
    "SUPPORT_FILEFORMAT_XM",
    "SUPPORT_FILEFORMAT_MOD",
    "SUPPORT_FILEFORMAT_QOA",
}

-- Строка -D...=0 для CFLAGS raylib
local function raylib_disable_defines(): string
    local t = {}
    for _, name in ipairs(raylib_disabled_formats) do
        insert(t, "-D" .. name .. "=0")
    end
    return table.concat(t, " ")
end

-- XXX: Какую лучше использовать сигнатуру функции?
local function update_box2c(e: Env, dep: Dependency)
    ut.push_current_dir()
    local ok: boolean
    local path = e.path_abs_third_party[dep.target]
    ok = chdir(e.path_abs_third_party[dep.target])
    if not ok then
        printc("%{red}update_box2c: could not chdir to " .. path .. "%{reset}")
        return
    end
    ok = chdir(dep.dir)
    if not ok then
        printc(
            "%{red}update_box2c: could not chdir to " .. dep.dir .. "%{reset}"
        )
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

local function build_physfs(_: Env, dep: Dependency)
    find_and_remove_cmake_cache()
    cmd_do("make clean")
    -- тестовые программы (test_physfs, physfshttpd) не нужны, а
    -- physfshttpd не собирается под NDK (нет setprotoent)
    -- из 14 архивных бэкендов оставлен только ZIP: vfs монтирует каталоги
    -- и .zip (см. caustic-test-vfs), остальные форматы нигде не используются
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
    cmd_do(cmake[dep.target]
        .. " -DPHYSFS_BUILD_STATIC=ON"
        .. " -DPHYSFS_BUILD_SHARED=OFF"
        .. " -DPHYSFS_BUILD_TEST=OFF "
        .. table.concat(opts, " ")
        .. " .")
    cmd_do(make[dep.target])
end

local function file_exists(fname: string): boolean
    local f = io.open(fname, "r")
    if f then
        f:close()
        return true
    end
    return false
end

local function build_cimplot(e: Env, dep: Dependency)
    print("build_cimplot:")

    -- TODO: сейчас собирается только под linux. На wasm cimplot пока не
    -- используется (в конфиге модуля copy_for_wasm = false, build_w /
    -- build_win отсутствуют). Когда понадобится — расширить ветвлением по
    -- dep.target, симметрично build_cimgui_common (modules.tl:219-252):
    --   * wasm:  cmake[dep.target] -> "emcmake cmake ", флаг -DPLATFORM_WEB=1
    --            (вместо -DPLATFORM_DESKTOP), без -fPIC; в конфиг добавить
    --            copy_for_wasm = true и build_w = build_cimplot; для
    --            CMake-цели static достаточно -DIMGUI_STATIC=1 (AR="emar -rc"
    --            как в cimgui make-варианте НЕ нужно — cmake уже прописал
    --            emar в cache через emcmake).
    --   * win:   cmake[dep.target] уже несёт -DCMAKE_TOOLCHAIN_FILE=
    --            .../toolchain-mingw64.cmake; флаг -DPLATFORM_DESKTOP, без
    --            -fPIC (MinGW PE-COFF не использует/не принимает); make
    --            вызывать через make[dep.target] (переопределяет CC/CXX/AR
    --            на x86_64-w64-mingw32-*); в конфиг добавить build_win =
    --            build_cimplot.
    --   Общий вид: -DCMAKE_CXX_FLAGS='-I<path>/raylib/src <platform_flags>'
    --   + cmake[dep.target] + make[dep.target].
    cmd_do("git submodule update --init --force --recursive")

    -- file(GLOB) в CMakeLists.txt молча отбрасывает отсутствующие исходники
    -- и собирает неполную библиотеку. Проверяем входы ДО cmake: implot из
    -- сабмодуля и сгенерированные на init исходники cimgui.
    local sources = { "implot/implot.cpp", "../cimgui/cimgui.cpp" }
    for _, src in ipairs(sources) do
        if not file_exists(src) then
            printc("%{red}build_cimplot: нет исходника '" .. src
                .. "' — file(GLOB) собрал бы неполную библиотеку%{reset}")
            os.exit(1)
        end
    end

    -- CMakeLists.txt cimplot компилирует ../cimgui/cimgui.cpp, который
    -- включает raylib.h и rlgl.h (cimgui.cpp:6382-6383), а cimgui.h
    -- дополнительно склеен с rlImGui через paste_from_one_to_other
    -- (build_cimgui_common), что добавляет #include "raylib.h" в
    -- cimgui.h:5461. CMakeLists cimplot не добавляет include на raylib,
    -- поэтому пробрасываем его через -DCMAKE_CXX_FLAGS — симметрично с
    -- build_cimgui_common (modules.tl:547-597). Без этого:
    --   fatal error: raylib.h: No such file or directory
    find_and_remove_cmake_cache()
    local path = e.path_abs_third_party[dep.target]
    local cxx_flags = format(
        "-DCMAKE_CXX_FLAGS='-I%s/raylib/src -g3 -DPLATFORM_DESKTOP -fPIC'",
        path
    )
    cmd_do(format(
        "cmake . -DIMGUI_STATIC=1 -DCMAKE_POLICY_VERSION_MINIMUM=3.5 %s",
        cxx_flags
    ))
    cmd_do("make")

    if not file_exists("cimplot.a") then
        printc("%{red}build_cimplot: make не создал cimplot.a%{reset}")
        os.exit(1)
    end

    cmd_do("mv cimplot.a libcimplot.a")
end

local function build_implot(e: Env, dep: Dependency)
    print("build_implot:")
    local files_f = io.popen("fd '.*\\.cpp$'", "r")
    local files = {}
    for line in files_f:lines() do
        --print(line)
        table.insert(files, line)
    end

    --printc("%{green}_modules:%{reset}", inspect(_modules))
    local deps_name_map = get_deps_name_map() --["raylib"].includes
    --print('deps_name_map', inspect(deps_name_map))
    local includes = deps_name_map["imgui"].includes
    assert(includes)
    local cxx_flags = ""
    for _, include in ipairs(includes) do
        local s = "-I" .. e.path_abs_third_party[dep.target] .. "/" .. include
        cxx_flags = cxx_flags .. s .. " "
    end
    --print('cxx_flags', cxx_flags)

    cmd_do(
        compiler_cpp[dep.target] 
        .. " -c " 
        .. cxx_flags
        .. table.concat(files, " ")
    )
end

-- Каталоги сборок box2c вне исходников (относительно каталога модуля).
-- debug   → build_debug/src/libbox2dd.a: без оптимизации, BOX2D_VALIDATE=ON
--           (тяжёлые O(мир) проверки на каждом создании тела и шаге);
-- release → build_release/src/libbox2d.a: -O2 -g -DNDEBUG, без валидации.
-- Собираются оба сразу; `koh make -r` линкует релизный (links_release).
local BOX2C_BUILD_DEBUG   = "build_debug"
local BOX2C_BUILD_RELEASE = "build_release"

local function build_box2c_common(_: Env, dep: Dependency)
    -- cwd = каталог box2c (см. _build → chdir(dep.dir)). Фиксируем нужный
    -- коммит по таргету ДО cmake/make (см. box2c_pin).
    box2c_checkout_pin(dep)
    -- Старая сборка шла в исходниках: убрать её кэш и библиотеку, чтобы
    -- cmake вне исходников не путался и старый .a не подхватился.
    find_and_remove_cmake_cache()
    os.remove("src/libbox2dd.a")

    local t = {}
    if dep.target == 'wasm' then
        insert(t, '-DCMAKE_C_FLAGS="-pthread -matomics -mbulk-memory" ' )
        insert(t, '-DCMAKE_CXX_FLAGS="-pthread -matomics -mbulk-memory" ')
        insert(t, '-DCMAKE_EXE_LINKER_FLAGS="-pthread -s USE_PTHREADS=1" ')
    end
    local common = table.concat(t, " ") ..
        '-DBOX2D_BENCHMARKS=OFF ' ..
        '-DBOX2D_UNIT_TESTS=OFF ' ..
        '-DBOX2D_BUILD_DOCS=OFF ' ..
        '-DBOX2D_SAMPLES=OFF '

    local variants: {{string}} = {
        { BOX2C_BUILD_DEBUG,   '-DCMAKE_BUILD_TYPE=Debug ' },
        { BOX2C_BUILD_RELEASE, '-DCMAKE_BUILD_TYPE=RelWithDebInfo ' ..
                               '-DBOX2D_VALIDATE=OFF ' },
    }
    for _, v in ipairs(variants) do
        local bdir, flags = v[1], v[2]
        cmd_do(cmake[dep.target] .. common .. flags .. '-S . -B ' .. bdir)
        cmd_do(make[dep.target] .. '-C ' .. bdir)
    end
end

-- Каталоги сборок box3d вне исходников, симметрично box2c.
-- debug   → build_debug/src/libbox3dd.a: без оптимизации, BOX3D_VALIDATE=ON
--           (включён по умолчанию в CMakeLists, только для debug);
-- release → build_release/src/libbox3d.a: RelWithDebInfo, без валидации.
-- Собираются оба сразу; `koh make -r` линкует релизный (links_release).
local BOX3D_BUILD_DEBUG   = "build_debug"
local BOX3D_BUILD_RELEASE = "build_release"

local function build_box3d_common(_: Env, dep: Dependency)
    -- Старая сборка могла пойти в исходниках: убрать её кэш и библиотеку,
    -- чтобы cmake вне исходников не путался и старый .a не подхватился.
    find_and_remove_cmake_cache()
    os.remove("src/libbox3dd.a")

    -- wasm: SIMD (-msimd128 -msse2) и pthread-флаги CMake box3d добавляет
    -- сам при EMSCRIPTEN + PROJECT_IS_TOP_LEVEL — вручную не дублируем.
    -- Ядро без внешних зависимостей, enkits не нужен (встроенный
    -- планировщик: src/scheduler.c, src/parallel_for.c).
    local common = '-DBOX3D_SAMPLES=OFF ' ..
        '-DBOX3D_UNIT_TESTS=OFF ' ..
        '-DBOX3D_BENCHMARKS=OFF ' ..
        '-DBOX3D_DOCS=OFF '

    local variants: {{string}} = {
        { BOX3D_BUILD_DEBUG,   '-DCMAKE_BUILD_TYPE=Debug ' },
        { BOX3D_BUILD_RELEASE, '-DCMAKE_BUILD_TYPE=RelWithDebInfo ' ..
                               '-DBOX3D_VALIDATE=OFF ' },
    }
    for _, v in ipairs(variants) do
        local bdir, flags = v[1], v[2]
        cmd_do(cmake[dep.target] .. common .. flags .. '-S . -B ' .. bdir)
        cmd_do(make[dep.target] .. '-C ' .. bdir)
    end
end


local function build_pcre2_w(_: Env, dep: Dependency)
    ut.push_current_dir()
    print("build_pcre2_w: dep.dir", dep.dir)
    chdir(dep.dir)
    print("build_pcre2_w:", lfs.currentdir())

    find_and_remove_cmake_cache()
    cmd_do("emcmake cmake .")
    cmd_do("emmake make")
    ut.pop_dir()
end

--[[
local function build_cimgui_common(_: Env, dep: Dependency)
    print('build_cimgui:', inspect(dep))

    cmd_do("cp ../rlImGui/imgui_impl_raylib.h .")

    print("current dir", lfs.currentdir())
    local c = make[dep.target]
    cmd_do(format("%s clean", c))
    if dep.target == 'linux' then
        cmd_do(format("%s -j CFLAGS=\"-g3 -DPLATFORM_DESKTOP\"", c))
    elseif dep.target == 'wasm' then
        local cmd = format("%s -j CFLAGS=\"-g3 -DPLATFORM_WEB=1\"", c)
        printc("%{green}build_cimgui_common: " .. cmd .. "%{reset}")
        cmd_do(cmd)
    else 
        printc(
            "%{red}build_cimgui_common:bad target" .. dep.target .. 
            "%{reset}"
        )
    end
end
--]]

-- rlImGui (вклеен в cimgui.cpp) при IsWindowFullscreen() берёт размер
-- ImGui из GetMonitorWidth/Height. На Android окно всегда fullscreen, а
-- эти функции — заглушки: 0 и WARNING каждый кадр, io.DisplaySize = 0x0,
-- GUI не рисуется. Исключаем Android из ветки — он берёт GetScreenWidth.
-- Идемпотентно: уже исправленный файл не меняется.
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
    local new = "#if !defined(PLATFORM_DRM) && !defined(PLATFORM_ANDROID)\n"
        .. "    if (IsWindowFullscreen())"
    local i, j = src:find(old, 1, true)
    if not i then
        if src:find(new, 1, true) then
            print("cimgui_android_display_size_patch: уже применён")
            return
        end
        printc("%{red}cimgui_android_display_size_patch: место не найдено "
            .. "(обновился rlImGui?)%{reset}")
        os.exit(1)
    end
    src = src:sub(1, i - 1) .. new .. src:sub(j + 1)
    f = io.open(fname, "w")
    f:write(src)
    f:close()
    print("cimgui_android_display_size_patch: применён")
end

local function build_cimgui_common(e: Env, dep: Dependency)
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

    -- file(GLOB) в CMakeLists.txt молча отбрасывает отсутствующие исходники
    -- и собирает неполную библиотеку (только cimgui.cpp без imgui/*.cpp).
    -- Проверяем входы ДО cmake: сабмодуль imgui должен быть инициализирован.
    -- Без этого libcimgui.a содержит только cimgui.cpp.o и линковка падает
    -- на undefined reference to `ImGui::MemAlloc' и др. — GLOB закэшировал
    -- список источников когда imgui/ был пуст (до submodule update).
    local sources = { "cimgui.cpp", "imgui/imgui.cpp", "imgui/imgui_draw.cpp" }
    for _, src in ipairs(sources) do
        if not file_exists(src) then
            printc("%{red}build_cimgui_common: нет исходника '" .. src
                .. "' — file(GLOB) собрал бы неполную библиотеку%{reset}")
            os.exit(1)
        end
    end

    -- CMakeLists.txt cimgui использует file(GLOB) для списка исходников.
    -- Если CMakeCache.txt создан когда imgui/ был пуст (до submodule init),
    -- GLOB закэшировал только cimgui.cpp и последующий make соберёт
    -- неполную библиотеку. Чистим кэш и перезапускаем cmake, чтобы GLOB
    -- переоценил по полному imgui/. Симметрично build_cimplot (modules.tl:109)
    -- и cimgui_after_init (modules.tl:568).
    --
    -- NOTE: CFLAGS/CXXFLAGS в make-вызове НЕ влияют на cmake-сгенерённый
    -- Makefile — он использует CXX_FLAGS (с подчёркиванием) из flags.make,
    -- заданный через -DCMAKE_CXX_FLAGS. Поэтому флаги пробрасываем через
    -- cmake, а make зовём без CFLAGS/CXXFLAGS.
    if dep.target == 'android' then
        cimgui_android_display_size_patch()
    end
    find_and_remove_cmake_cache()
    local path = e.path_abs_third_party[dep.target]
    local flags: string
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
    local cxx_flags = native_win
        and format("-DCMAKE_CXX_FLAGS=-I%s/raylib/src -I%s/freetype/include %s",
            path, path, flags)
        or format("-DCMAKE_CXX_FLAGS='-I%s/raylib/src -I%s/freetype/include %s'",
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

    -- Проверка: cimgui.a должна содержать imgui.cpp.o (GLOB нашёл
    -- сабмодуль). Без этого линковка падает на undefined reference to
    -- ImGui::MemAlloc и др. — симптомы отравленного GLOBа.
    -- NOTE: cimgui_after_build переименовывает cimgui.a → libcimgui.a
    -- ПОСЛЕ build, поэтому здесь проверяем cimgui.a.
    if not file_exists("cimgui.a") then
        printc("%{red}build_cimgui_common: make не создал cimgui.a%{reset}")
        os.exit(1)
    end
    local pipe = io.popen(native_win and "ar t cimgui.a"
        or "ar t cimgui.a 2>/dev/null")
    local has_imgui = false
    for line in pipe:lines() do
        if line:match("imgui%.cpp%.o") then has_imgui = true break end
    end
    pipe:close()
    if not has_imgui then
        printc(
            "%{red}build_cimgui_common: cimgui.a не содержит imgui.cpp.o "
            .. "— file(GLOB) собрал неполную библиотеку%{reset}"
        )
        os.exit(1)
    end
end


local function build_pcre2(_: Env, dep: Dependency)
    ut.push_current_dir()
    print("pcre2_custom_build: dep.dir", dep.dir)
    chdir(dep.dir)
    print("pcre2_custom_build:", lfs.currentdir())

    find_and_remove_cmake_cache()
    cmd_do(cmake[dep.target] .. " .")
    cmd_do(make[dep.target])
    ut.pop_dir()
end

local function rlimgui_after_init(_: Env, _: Dependency)
    print("rlimgui_after_init:", lfs.currentdir())
end

local function cimgui_after_build(_: Env, _: Dependency)
    print("cimgui_after_build:", lfs.currentdir())
    -- для wasm libcimgui.a уже собран целью 'static'; cimgui.a нет
    if lfs.attributes("cimgui.a") then
        if host.is_windows then
            os.remove("libcimgui.a")
            assert(os.rename("cimgui.a", "libcimgui.a"))
        else
            cmd_do("mv cimgui.a libcimgui.a")
        end
    end
end


local function build_freetype_common(_: Env, dep: Dependency)
    print('build_freetype_common', dep.target)
    print('currentdir', lfs.currentdir())
    ut.push_current_dir()

    find_and_remove_cmake_cache()

    --[[
    local function toolchain(): string
        if dep.target == 'win' then
            return e.cmake_toolchain_win_opt
        end
        return " "
    end
    --]]

    local cm = cmake[dep.target]
    print("build_freetype_common: cmake", cm)
    local c1 = "cmake -E make_directory build"
    local c2 = "cmake -E chdir build " .. cm
        .. "-DFT_DISABLE_HARFBUZZ=ON "
        .. "-DFT_DISABLE_BROTLI=ON "
        .. "-DFT_DISABLE_BZIP2=ON "
        .. "-DFT_DISABLE_ZLIB=ON "
        .. "-DFT_DISABLE_PNG=ON "
        .. " .."

    print("build_freetype_common: c1", c1)
    print("build_freetype_common: c2", c2)

    -- cmake
    cmd_do(c1)
    cmd_do(c2)
    chdir("build")

    -- make 
    cmd_do(make[dep.target] .. " clean")
    cmd_do(make[dep.target])

    ut.pop_dir()
end


local function build_with_make_common(_: Env, dep: Dependency)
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

-- genann: Makefile собирает только examples/test, статической библиотеки не
-- даёт. Компилируем genann.o (без -march=native — ломает wasm; +fPIC для
-- линковки в PIE) и пакуем в libgenann.a своими руками.
local function build_genann(_: Env, dep: Dependency)
    cmd_do("make clean")
    cmd_do(make[dep.target] .. "CFLAGS='-O2 -g -fPIC' genann.o")
    cmd_do(ar[dep.target] .. " rcs libgenann.a genann.o")
end

-- wfc: с коммита 765e814 Makefile завёл .DEFAULT_GOAL := help, поэтому
-- голый `make` печатает справку и ничего не собирает. Цель wfctool задаём
-- явно — восстанавливаем прежнее поведение (сборка бинаря wfc).
local function build_wfc(_: Env, dep: Dependency)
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

local function build_with_cmake_common(_: Env, dep: Dependency)
    print('build_with_cmake: current dir', lfs.currentdir())
    print('build_with_cmake: dep', inspect(dep))

    -- 67108864 == 64MB
    local linker_option = ' -DCMAKE_EXE_LINKER_FLAGS="-s INITIAL_MEMORY=67108864" '
    --local linker_option = ''

    if dep.target ~= 'wasm' then
        linker_option = ''
    end

    local c1 = cmake[dep.target] .. linker_option
        .. " -DCMAKE_POLICY_VERSION_MINIMUM=3.5 ."
    local c2 = make[dep.target]
    print("build_with_cmake_common: c1", c1)
    print("build_with_cmake_common: c2", c2)
    cmd_do(c1)
    cmd_do(c2)
end

local function build_llama(_: Env, _: Dependency)
    ut.push_current_dir()

    ut.find_and_remove_cmake_cache()
    local cmd1 = "cmake -B build "
        .. "-DLLAMA_BUILD_TESTS=OFF "
        .. "-DLLAMA_BUILD_EXAMPLES=OFF "
        .. "-DLLAMA_BUILD_TOOLS=OFF "
        .. "-DBUILD_SHARED_LIBS=OFF"

    local cmd2 = "cmake --build build -j"
    cmd_do(cmd1)
    cmd_do(cmd2)

    ut.pop_dir()
end

local function build_tcc(_: Env, dep: Dependency)
    cmd_do("./configure")
    cmd_do(make[dep.target])
end

-- MinGW tmpfile() использует корень диска и на обычном пользователе получает
-- EACCES. Заменяем его на GetTempFileNameA в текущем каталоге. Патч
-- воспроизводится из основного репозитория и не коммитится в modules_windows.
local function munit_native_windows_patch()
    local fname = "munit.c"
    local f = assert(io.open(fname, "r"))
    local src = f:read("*a")
    f:close()
    if src:find('GetTempFileNameA(".", "munit"', 1, true) then
        return
    end

    local function replace_once(old: string, new: string)
        local i, j = src:find(old, 1, true)
        assert(i, "munit_native_windows_patch: место не найдено: " .. old)
        src = src:sub(1, i - 1) .. new .. src:sub(j + 1)
    end

    replace_once(
        "  FILE* stderr_buf;\n",
        "  FILE* stderr_buf;\n"
        .. "#if defined(_WIN32) && defined(__MINGW32__)\n"
        .. "  char stderr_name[MAX_PATH] = {0};\n"
        .. "#endif\n"
    )
    replace_once(
        "#if !defined(_WIN32) || defined(__MINGW32__)\n"
        .. "  stderr_buf = tmpfile();\n"
        .. "#else\n"
        .. "  tmpfile_s(&stderr_buf);\n"
        .. "#endif",
        "#if defined(_WIN32) && defined(__MINGW32__)\n"
        .. "  if (GetTempFileNameA(\".\", \"munit\", 0, stderr_name) != 0) {\n"
        .. "    stderr_buf = fopen(stderr_name, \"w+b\");\n"
        .. "  }\n"
        .. "#elif !defined(_WIN32)\n"
        .. "  stderr_buf = tmpfile();\n"
        .. "#else\n"
        .. "  tmpfile_s(&stderr_buf);\n"
        .. "#endif"
    )
    replace_once(
        "      fflush(stderr);\n    }\n\n    fclose(stderr_buf);\n  }\n}",
        "      fflush(stderr);\n    }\n\n    fclose(stderr_buf);\n  }\n"
        .. "#if defined(_WIN32) && defined(__MINGW32__)\n"
        .. "  if (stderr_name[0] != '\\0') {\n"
        .. "    remove(stderr_name);\n"
        .. "  }\n"
        .. "#endif\n}"
    )

    f = assert(io.open(fname, "w"))
    f:write(src)
    f:close()
end

local function build_munit_common(_: Env, dep: Dependency)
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
        -- nl_langinfo в bionic только с API 26
        flags = flags .. " -DMUNIT_NO_NL_LANGINFO "
    end
    local cmd = compiler_c[dep.target] .. " -c munit.c " .. flags

    --print(format("build_munit_common: %q", cmd))
    --print('currentdir', lfs.currentdir())
    cmd_do(cmd)
    cmd_do(ar[dep.target] .. " rcs libmunit.a munit.o")
end

local function build_raylib_common(_: Env, dep: Dependency)
    find_and_remove_cmake_cache()

    if dep.target == 'linux' then
        print("build_raylib_common: lfs.cwd", lfs.currentdir())

        local defs = raylib_disable_defines()

        -- Headless build (Memory + Software renderer)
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

        -- Desktop build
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

        -- Для swig
        chdir('src')
    elseif dep.target == 'wasm' then
        local EMSDK = os.getenv('EMSDK')
        if not EMSDK then
            print("build_raylib_common: could not get EMSDK env variable")
            return
        end

        chdir("src")
        cmd_do("make clean")
        -- ВАЖНО: CUSTOM_CFLAGS, а не CFLAGS — иначе перетираются внутренние
        -- флаги Makefile raylib (-DPLATFORM_WEB, выбор платформенного слоя
        -- rcore_web.c), и платформенные функции (GetTime, InitPlatform…)
        -- остаются неопределёнными
        local ccf = 'CUSTOM_CFLAGS="-pthread -matomics -mbulk-memory '
            .. raylib_disable_defines() .. '"'
        local cmd = format(
            "make %s PLATFORM=PLATFORM_WEB EMSDK_PATH=%s", ccf, EMSDK
        )
        print('cmd', cmd)
        cmd_do(cmd)
        cmd_do("mv libraylib.web.a libraylib.a")
        --]]

    elseif dep.target == 'win' then
        local c = {}
        insert(c, "-DPLATFORM=Desktop ")
        insert(c, "-DBUILD_EXAMPLES=OFF ")
        insert(c, "-DCMAKE_BUILD_TYPE=Release")
        insert(c, " -DCMAKE_C_FLAGS='" .. raylib_disable_defines() .. "'")
        local a = cmake[dep.target]
            .. table.concat(c, " ") .. " ."
        cmd_do(a)
        cmd_do("make clean")
        cmd_do(make[dep.target])
    elseif dep.target == 'android' then
        -- Нативный Makefile raylib: rcore_android.c, EGL/GLES3 и
        -- android_native_app_glue.o внутри libraylib.a (src/)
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

--[[
    local f = io.open("raylib.i", "w")
    f:write(raylib_i)
    f = nil

    f = io.open("raylib_wrap.h", "w")
    f:write(raylib_wrap_h)
    f = nil

    print('currentdir', lfs.currentdir())
    local swig_cmd = 
        "swig -lua -I. -D__STDC__=1 -D__STDC_VERSION__=199901L raylib.i"
        --" -module raylib raylib.i"
    print('swig_cmd', swig_cmd)
    cmd_do(swig_cmd)

    local c = compiler_c[dep.target] 
        .. " -fPIC -g3 -c raylib_wrap.c " 
        .. " -I../../lua -L../../lua -llua"
    print(c)
    cmd_do(c)
    cmd_do(ar[dep.target] .. " rcs libraylib_wrap.a raylib_wrap.o")
    --]]
end

local function cimgui_after_init(e: Env, dep: Dependency)
    local native_win = host.is_windows and dep.target == "win"
--local function cimgui_after_init(e: Env, dep: Dependency, mods: Modules)
    print("cimgui_after_init:", lfs.currentdir())

    --[[
    -- XXX: Зачем этот код?
    local imgui_files = {
        "../imgui/imconfig.h",
        "../imgui/imgui.cpp",
        "../imgui/imgui_demo.cpp",
        "../imgui/imgui_draw.cpp",
        "../imgui/imgui.h",
        "../imgui/imgui_internal.h",
        "../imgui/imgui_tables.cpp",
        "../imgui/imgui_widgets.cpp",
        "../imgui/imstb_rectpack.h",
        "../imgui/imstb_textedit.h",
        "../imgui/imstb_truetype.h",
    }
    local imgui_files_str = table.concat(imgui_files, " ")
    cmd_do("cp " .. imgui_files_str .. " ../cimgui/imgui")
    --]]

    ut.push_current_dir()
    chdir(dep.dir)

    print("cimgui_after_init:", lfs.currentdir())

    local use_freetype = false

    -- без --depth=1: cimgui пинит imgui на старый коммit (44aa9a4b), shallow
    -- тянет только верхушку docking и не находит запиненный sha
    if host.is_windows then
        assert(host.run("git", { "submodule", "update", "--init", "--recursive" }))
    else
        cmd_do('git submodule update --init --recursive')
    end
    ut.push_current_dir()
    chdir('generator')

    -- XXX: Зачем?
    local lua_path = 'LUA_PATH="./?.lua;"$LUA_PATH'

    if host.is_windows then
        -- generator.sh остаётся bash-скриптом и вызывается явно через bash,
        -- без предположения, что os.execute() использует Unix-shell.
        local targets = use_freetype
            and "internal noimstrv freetype" or "internal noimstrv"
        assert(host.run("bash", { "-c",
            'export LUA_PATH="./?.lua;"$LUA_PATH; ' ..
            'exec ./generator.sh -t "' .. targets .. '"'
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
    -- TODO: После обработки каждого модуля обновлять данные для включаемых 
    -- файлов

    --print("get_additional_includes")
    --print(tabular(get_additional_includes(dep.target)))
    print("AAAAAAAAAAAAAAAAAA")

    -- TODO: перенести CXXFLAGS в CMAKE_CXX_FLAGS
    local cxx_flags = native_win
        and "-DCMAKE_CXX_FLAGS=" or "-DCMAKE_CXX_FLAGS='"

    --local mods = modules.modules_instance()

    printc("%{green}_modules:%{reset}", inspect(_modules))
    local deps_name_map = get_deps_name_map() --["raylib"].includes
    print('deps_name_map', inspect(deps_name_map))
    local includes = deps_name_map["raylib"].includes
    for _, include in ipairs(includes) do
        local s = "-I" .. e.path_abs_third_party[dep.target] .. "/" .. include
        cxx_flags = cxx_flags .. s .. " "
    end

--[[
    if dep.target == 'linux' then
        local flags = "-g3 -DPLATFORM_DESKTOP -fPIC"
        -- ВАЖНО: пробрасываем и CFLAGS, и CXXFLAGS
        cmd_do(string.format('%s -j CFLAGS="%s" CXXFLAGS="%s"', c, flags, flags))
    elseif dep.target == 'wasm' then
        -- для wasm -fPIC не нужен/не применяется
        local flags = "-g3 -DPLATFORM_WEB=1"
        cmd_do(string.format('%s -j CFLAGS="%s" CXXFLAGS="%s"', c, flags, flags))
    else
        printc("%{red}build_cimgui_common:bad target " .. dep.target .. "%{reset}")
    end

-- XXX: две страные строчки, привет
'-DCMAKE_C_FLAGS="-g3 -DPLATFORM_DESKTOP -fPIC" ',
'-DCMAKE_CXX_FLAGS="-g3 -DPLATFORM_DESKTOP -fPIC"',
--]]

    local flags: string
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
            "%{red}build_cimgui_common:bad target "
            .. dep.target
            .. "%{reset}"
        )
    end

    cxx_flags = cxx_flags 
        .. " "
        .. flags 
        .. " " 
        .. format('-I%s/freetype/include -I%s/raylib/src', path, path)

    if not native_win then
        cxx_flags = cxx_flags .. "'"
    end

    printc('%{blue}cxx_flags%{reset}', cxx_flags)

    local cmake_cmd = {
        --format('CXXFLAGS=\'-I%s/freetype/include -I%s/raylib/src\'', path, path),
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
        "%{blue} " .. format("cmake_cmd %s", inspect(cmake_cmd)) .. " %{reset}"
    )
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

    -- Проверяю, записан ли в файл код rlImGui ?
    if not ut.match_in_file(dst_fname, rlimgui_pattern) then

        ut.paste_from_one_to_other(
            e.path_abs_third_party[dep.target] .. "/rlImGui/rlImGui.h",
            dst_fname,
            coroutine.create(ut.header_guard)
        )

        ut.paste_from_one_to_other(
            e.path_abs_third_party[dep.target] .. "/rlImGui/rlImGui.cpp",
            e.path_abs_third_party[dep.target] .. "/cimgui/cimgui.cpp"
        )
    else
        printc(
            "%{yellow}try to duplicate rlImGui stuff" ..
           " in cimgui module%{reset}"
        )
    end

    -- imgui_impl_raylib.h впаивается в cimgui.cpp на init (склейка rlImGui выше);
    -- кладём сам заголовок здесь же, иначе cimplot (собирается раньше cimgui)
    -- не найдёт его при компиляции ../cimgui/cimgui.cpp. Абсолютные пути, как у
    -- paste_from_one_to_other выше; не полагаемся на cwd.
    local tp = e.path_abs_third_party[dep.target]
    if host.is_windows then
        assert(host.copy_file(
            tp .. "/rlImGui/imgui_impl_raylib.h",
            tp .. "/cimgui/imgui_impl_raylib.h"
        ))
        assert(host.copy_dir(tp .. "/rlImGui/extras", tp .. "/cimgui/extras"))
    else
        cmd_do("cp " .. tp .. "/rlImGui/imgui_impl_raylib.h " .. tp .. "/cimgui/")
        cmd_do("ls ..")
        cmd_do("cp -r ../rlImGui/extras/ extras")
    end

    ut.pop_dir()
end

local function build_chipmunk(_: Env, dep: Dependency)
    print("chipmunk_custom_build:", lfs.currentdir())
    ut.push_current_dir()
    chdir(dep.dir)

    --local s = "-DBUILD_DEMOS=OFF -DINSTALL_DEMOS=OFF -DBUILD_SHARED=OFF -DBUILD_STATIC=ON -DINSTALL_STATIC=OFF " 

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

local function build_lua_common(_: Env, dep: Dependency)
    if dep.target == 'wasm' then
        cmd_do('emmake make ' ..
            'CC=emcc ' ..
            'AR="emar rcs" ' ..
            'RANLIB=emranlib ' ..
            'CFLAGS="-Wall -O2 -fno-stack-protector -fno-common ' ..
            '-std=c99 ' ..
            '-DLUA_USE_LINUX" ' ..
            'MYLIBS="" ' ..
            'MYLDFLAGS=""'
        )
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
            cmd_do('make CC=x86_64-w64-mingw32-gcc '
                .. 'AR="x86_64-w64-mingw32-ar rc" '
                .. 'RANLIB=x86_64-w64-mingw32-ranlib '
                .. 'MYCFLAGS="-std=c99 -DLUA_USE_WINDOWS"')
        end
    elseif dep.target == 'android' then
        -- CFLAGS целиком: в makefile Lua стоит -march=native и
        -- readline; цель 'a' — только liblua.a, без исполняемых lua/luac
        cmd_do("make clean")
        cmd_do(make[dep.target]
            .. 'AR="' .. ar[dep.target] .. ' rcs" '
            .. 'CFLAGS="-Wall -O2 -fPIC -std=c99 -DLUA_USE_LINUX" '
            .. 'MYLIBS="" MYLDFLAGS="" a')
    else
        printc(
            "%{red}build_lua_common: bad target" .. dep.target .. "%{reset}"
        )
    end
end

-- TODO: После каждого шага сборки в массиве dependencies обновлять 
-- переменные путей libdirs, includes и т.д что-бы другие модули могли 
-- воспользоваться включаемыми файлами и библиотеками для связывания
local function build_sol(_: Env, _: Dependency)
    -- Сделать один включаемый файл
    cmd_do("python single/single.py")          
end

local function utf8proc_after_build(_: Env, _: Dependency)
    cmd_do("rm libutf8proc.so")
end

local function copy_headers_to_wfc(_: Env, _: Dependency)
    print('copy_headers_to_wfc:', lfs.currentdir())
    cmd_do("cp ../stb/stb_image.h .")
    cmd_do("cp ../stb/stb_image_write.h .")
end

local libtess2_premake5 = -- {{{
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

]] -- }}}

local function libtess2_after_init(_: Env, _: Dependency)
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

local function build_md4c_common(_: Env, _: Dependency)
    --cmd_do("cmake .")
    --cmd_do("make")
    ut.push_current_dir()
    chdir("src")
    cmd_do("gcc -c md4c.c")
    cmd_do("ar -rcs md4c.a md4c.o")
    ut.pop_dir()
end

local function build_libtess2_common(_: Env, dep: Dependency)
    cmd_do("premake5 gmake")
    ut.push_current_dir()
    chdir("Build")
    if dep.target == 'win' or dep.target == 'android' then
        -- Кросс-сборка: только цель tess2 — example требует glfw/GLEW,
        -- которых нет ни под MinGW, ни под NDK
        cmd_do(make[dep.target] .. " tess2")
    else
        cmd_do("make")
    end
    ut.pop_dir()
end

_modules = {

    --[[
    -- {{{ remotery
    {
        disabled = true,
        description = "online profiler",
        custom_defines = nil,
        dir = "remotery",
        includes = { 
            "remotery/lib",
        },
        libdirs = { "remotery/lib", },
        links = { "remotery" },
        links_internal = {},
        name = "remotery",
        url_action = "git",
        build = build_remotery,
        url = "https://github.com/Celtoys/Remotery.git",
        --update = update_default,
    },
    -- }}}
    --]]

    -- {{{ physfs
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
            --"stdc++",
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
    -- }}}

    -- {{{ llama_cpp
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
            --"stdc++",
            "ggml",
            "llama",
        },
        links_internal = {},
        name = "llama_cpp",
        url_action = "git",
        build = build_llama,
        git_commit = "e21d2d4ae26d6c5daf1602a1061aa4f8e722ca57",
        url = "https://github.com/ggerganov/llama.cpp",
        --update = update_default,
    },
    -- }}}


    -- {{{ xxhash
    {
        disabled = false,
        copy_for_wasm = true,
        description = "hash function for tables",
        custom_defines = nil,
        dir = "xxhash",
        includes = { 
            "xxhash",
        },
        libdirs = { "xxhash", },
        --links = { "xxhash" },
        links_internal = {},
        name = "xxhash",
        url_action = "git",
        build = build_with_make_common,
        build_w = build_with_make_common,
        build_win = build_with_make_common,
        build_android = build_with_make_common,
        git_commit = "1ec193eacfeae3e0da497373d41ccd850ebec9e5",
        url = "https://github.com/Cyan4973/xxHash.git",
        --update = update_default,
    },
    -- }}}


    -- {{{ freetype
    {
        disabled = false,
        copy_for_wasm = true,
        description = "ttf fonts manipulation",
        custom_defines = nil,
        dir = "freetype",
        includes = { 
            "freetype/include",
        },
        libdirs = { "freetype/build", },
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
        --update = update_default,
    },
    -- }}}

    -- {{{ wormseffect
    {
        disabled = true,
        description = "color worms moving on texture",
        custom_defines = nil,
        --lualibrary_install = nil,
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
    -- }}}

    --[[
    -- {{{ luafun
    {
        disabled = true,
        description = "lua functional style library",
        custom_defines = defines_luafun,
        --lualibrary_install = lualibrary_install_luafun,
        dir = "luafun",
        includes = { },
        libdirs = { },
        links = { },
        links_internal = {},
        name = "luafun",
        url_action = "git",
        url = "https://github.com/luafun/luafun.git",
    },
    -- }}}
    --]]

    -- {{{ nanosvg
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
        links = { "nanosvg", "nanosvgrast", },
        links_internal = {},
        name = "nanosvg",
        url_action = "git",
        git_commit = "93ce879dc4c04a3ef1758428ec80083c38610b1f",
        url = "https://github.com/memononen/nanosvg.git",
    },
    -- }}}

    --[[
    -- {{{ resvg
    {
        disabled = true,
        build = build_resvg,
        description = "svg rendering library",
        dir = "resvg",
        includes = { 
            --"resvg" 
            "resvg/crates/c-api"
        },
        libdirs = { 
            --"resvg" 
            "resvg/target/release"
        },
        links = { "resvg", },
        links_internal = {},
        name = "resvg",
        url_action = "git",
        url = "https://github.com/RazrFalcon/resvg.git",
    },
    -- }}}
    --]]

    -- {{{ munit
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
        links = { "munit", },
        links_internal = {},
        name = "munit",
        url_action = "git",
        git_commit = "ab289bb74722cddd3fdccde764552a8572687d31",
        url = "https://github.com/nagolove/munit.git",
    },
    -- }}}

    -- {{{ uthash
    {
        disabled = false,
        url_action = "git",
        name = "uthash",
        git_commit = "eeba1961f203869116a865e57c968e9c86e1b8c4",
        url = "https://github.com/troydhanson/uthash.git",
        build = nil,
        description = "C routines(hash containers etc)",
        dir = "uthash",
        -- В Git для Windows symlink include -> src может стать текстовым файлом.
        includes = { host.is_windows and "uthash/src" or "uthash/include" },
        libdirs = { },
        links = {},
        links_internal = {},
        copy_for_wasm = true,
    },
    -- }}}

    --[[
    -- {{{ mum-hash
    {
        disabled = true,
        copy_for_wasm = true,
        build = nil,
        description = "mum hash functions",
        dir = "mum-hash",
        includes = { "mum-hash" },
        libdirs = { "mum-hash" },
        links = {},
        links_internal = {},
        name = "mum_hash",
        url_action = "git",
        url = "https://github.com/vnmakarov/mum-hash",
    },
    -- }}}
    --]]

    --[[
    -- {{{ enkits
    {
        disabled = false,
        copy_for_wasm = true,
        build = build_with_cmake_common,
        build_w = build_with_cmake_common,
        build_win = build_with_cmake_common,
        build_android = build_with_cmake_common,
        description = "task sheduler, used by box2d",
        dir = "enkits",
        includes = { "enkits/src" },
        libdirs = { "enkits" },
        links = { "enkiTS" },
        links_internal = { "libenkiTS.a" },
        name = "enkits",
        url_action = "git",
        git_commit = "6474b35323af3714207f706bea5f791fd86eedeb",
        url = "https://github.com/dougbinks/enkiTS.git",
    },
    -- }}}
    --]]

    --[[
    -- {{{ enet
    {
        -- XXX: Не работает с WASM, нужны веб-сокеты
        disabled = true,
        description = "сетевая библиотека с гарантией доставки поверх UDP",
        dir = "enet",
        includes = { "enet/include" },
        name = "enet",
        url_action = "git",
        url = "https://github.com/zpl-c/enet.git",
    },
    -- }}}
    --]]

    -- {{{ pcre2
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
    -- }}}

    -- {{{ imgui
    -- XXX: Используется в cimgui?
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
    -- }}}

    -- {{{ implot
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
        url = "https://github.com/epezent/implot.git"
    },
    -- }}}

	--[[
    -- {{{ json.lua
    {
        description = "загрузчик json данных в lua",
		build_method = "none",
        dir = "json.lua",
        name = "json.lua",
        url = "https://github.com/rxi/json.lua.git",
    },
    -- }}}
	--]]

    --[[
    -- {{{ lfs
    {
        disabled = true,
        build = build_lfs,
        description = "C lua модуль для поиска файлов",
        dir = "luafilesystem",
        includes = { "luafilesystem/src" },
        libdirs = { "luafilesystem" },
        links_internal = { "lfs:static" },
        name = "lfs",
        url = "https://github.com/lunarmodules/luafilesystem.git",
        url_action = "git",
    },
    -- }}}
    --]]

    -- {{{ rlImGui
    {
        -- компилировать не нужно
        after_init = rlimgui_after_init,
        description = "raylib обвязка над imgui",
        dir = "rlImGui",
        disabled = false,
        --git_branch = "caustic",
        name = "rlimgui",
        url = "https://github.com/nagolove/rlImGui.git",
        --url = "https://github.com/raylib-extras/rlImGui.git",
        url_action = "git",
        copy_for_wasm = true,
        -- запинено: ветка dear_imgui_v1.92.1, HEAD на момент пина
        git_commit = "ad5d52cb7c598a72190b6fe3996d257d9dc794c7",
    },
    -- }}}

    -- {{{ raylib
    {
        copy_for_wasm = true,
        description = "библиотека для всякого",
        includes = { "raylib/src" },
        libdirs = { 
            "raylib/src",
            "raylib/raylib",
        },

        links = function(dep: Dependency): {string}
            if dep.target == 'linux' then
                return {
                    -- Что-бы найти символы надо добавить группу поиска
                    "-Wl,--start-group",
                    "raylib",
                    --"raylib_wrap",
                    "-Wl,--end-group",
                    "X11",
                    "dl",
                }
            elseif dep.target == 'wasm' then
                --return { "raylib", "raylib_wrap", }
                return { "raylib" }
            elseif dep.target == 'win' then
                return {
                    "-Wl,--start-group",
                    "raylib",
                    "-Wl,--end-group",
                    "gdi32", "winmm", "opengl32",
                }
            elseif dep.target == 'android' then
                -- системные (EGL, GLESv3, log, android) — в get_ready_l
                return { "raylib", "OpenSLES" }
            else
                printc(
                    "%{red}bad target in links" .. dep.target ..  "%{reset}"
                )
            end
        end,

        links_internal = { 
            "raylib" ,
            --"raylib_wrap",
        },
        name = 'raylib',
        dir = "raylib",
        build_w = build_raylib_common,
        build = build_raylib_common,
        build_win = build_raylib_common,
        build_android = build_raylib_common,
        url_action = "git",
        -- master c58072d: upstream починил гвард rlsw.h (#if вместо #ifdef
        -- RLSW_DOUBLE_BUFFERING) — headless-сборка (PLATFORM=Memory) больше
        -- не требует ручного патча third-party чекаута. Проверено сборкой.
        git_commit = "c58072d595690f11b844e0333032949b317af111",
        url = "https://github.com/raysan5/raylib.git",
    },
    -- }}}

    -- {{{ cimgui
    {
        -- скопировать файлы из rlimgui
        after_init = cimgui_after_init,
        -- переименовывает библиотеку
        after_build = cimgui_after_build,
        -- нужно компилировать
        build = build_cimgui_common,
        build_w = build_cimgui_common,
        build_win = build_cimgui_common,
        build_android = build_cimgui_common,
        --depends = {'freetype', 'rlimgui'},
        description = "C биндинг для imgui",
        dir = "cimgui",
        includes = { "cimgui", "cimgui/generator/output", },
        libdirs = { "cimgui" },
        links = { "cimgui" },
        links_internal = { "cimgui" },
        name = 'cimgui',
        url = 'https://github.com/cimgui/cimgui.git',
        url_action = "git",
        copy_for_wasm = true,

        --git_branch = "docking_inter",
        --git_commit = "205107640d70aeffc9cd37a1e7a8d240708a55e5", -- старая ветка, все работало
        git_commit = "d61baefa0ce2a9db938ffdeb29e64f90f44cc037"
    },
    -- }}}

    -- cimplot ПОСЛЕ cimgui: build_cimplot компилирует ../cimgui/cimgui.cpp,
    -- сгенерированный в cimgui_after_init. Порядок отражает зависимость.
    -- {{{ cimplot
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
        url = "https://github.com/cimgui/cimplot.git"
    },
    -- }}}

    --[[
    -- {{{ sunvox
    {
        disabled = true,
        after_init = sunvox_after_init,
        copy_for_wasm = true,
        description = "модульный звуковой синтезатор",
        dir = "sunvox",
        -- TODO: Извлекать имя архива из поля url
        fname = "sunvox_lib-2.1.1c.zip", 
        includes = { "sunvox/sunvox_lib/headers" },
        -- XXX: Зачем путь к .so файлу?
        libdirs = { "sunvox/sunvox_lib/linux/lib_x86_64" }, 
        name = 'sunvox',
        url_action = "zip",
        url = "https://warmplace.ru/soft/sunvox/sunvox_lib-2.1.1c.zip",
    },
    -- }}}
    --]]

    -- {{{ genann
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
        links  = { "genann" },
        links_internal = { "genann" },
        name = 'genann',
        url_action = "git",
        url = "https://github.com/codeplea/genann.git",
    },
    -- }}}
    --]]

    -- {{{ box2d
    {
        build = build_box2c_common,
        build_w = build_box2c_common,
        build_win = build_box2c_common,
        build_android = build_box2c_common,
        copy_for_wasm = true,
        description = "box2c - плоский игровой физический движок",
        dir = "box2c",
        --git_branch = "main", -- XXX: Когда переходить на main?
        includes = { 
            "box2c/include",
            "box2c/src",
        },
        update = update_box2c,
        -- Два варианта (см. build_box2c_common): debug для обычной сборки,
        -- release (без валидации, -O2) для `koh make -r`.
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
    -- }}}

    -- {{{ box3d
    {
        build = build_box3d_common,
        copy_for_wasm = true,
        description = "box3d - объёмный игровой физический движок",
        dir = "box3d",
        includes = {
            "box3d/include",
        },
        -- Два варианта (см. build_box3d_common): debug для обычной сборки,
        -- release (без валидации) для `koh make -r`. libm нужна на linux.
        libdirs = { "box3d/build_debug/src" },
        libdirs_release = { "box3d/build_release/src" },
        links = { "box3dd", "m" },
        links_release = { "box3d", "m" },
        links_internal = { "box3dd" },
        name = 'box3d',
        -- тег v0.1.0, первый стабильный релиз. Голый main не тянем — API
        -- box3d молодой и меняется без обратной совместимости.
        git_commit = "8441b4a06d6d09dcfb0b0f704df4d847d1437b92",
        url = "https://github.com/erincatto/box3d.git",
        url_action = 'git',
    },
    -- }}}

    -- {{{ Chipmunk2D
    {
        disabled = true,
        copy_for_wasm = true,
        build = build_chipmunk,
        build_win = build_chipmunk,
        dir = "Chipmunk2D",
        description = "плоский игровой физический движок",
        includes = { "Chipmunk2D/include", },
        libdirs = { "Chipmunk2D/src" },
        links = { "chipmunk" },
        links_internal = { "chipmunk" },
        name = 'chipmunk',
        url_action = 'git',
        git_commit = "79d9eca29ea0d7094ad81fd2381fed4fde8c6a5a",
        url = "https://github.com/nagolove/Chipmunk2D.git",
    },
    -- }}}

    -- {{{ lua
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
        links  = { "lua" },
        links_internal = { "lua" },
        name = 'lua',
        url = "https://github.com/lua/lua.git",
        -- было git_tag = "v5.4.0", но рабочая копия на master; пиним фактический коммит
        git_commit = "9fa63a62682c1353eeabd4575152941fa6f3e70f",
        url_action = "git",
    },
    -- }}}

    -- {{{ sol2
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
    -- }}}

    --[[
    -- {{{ rlwr
    {
        name = 'rlwr',
        disabled = true,
        build = build_rlwr_common,
        -- TODO: Сперва собрать sol c правильной версией lua
        build_w = build_rlwr_common,
        after_build = nil,
        copy_for_wasm = true,
        description = "Обертка для raylib-lua-sol",
        dir = "rlwr",
        includes = { "rlwr" },
        libdirs = { "rlwr" },
        links = { "rlwr" },
        links_internal = { "rlwr" },
        url = "git@github.com:nagolove/rlwr.git",
        url_action = "git",
    },
    -- }}}
    --]]

    -- {{{ utf8proc 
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
    -- }}}

    -- {{{ stb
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
    -- }}}

    -- {{{ wfc
    {
        dir = "wfc",
        build = build_wfc,
        build_w = build_wfc,
        build_win = build_wfc,
        after_init = copy_headers_to_wfc,
        copy_for_wasm = true,
        --depends = {'stb'},
        description = "библиотека для генерации текстур алгоритмом WaveFunctionCollapse",
        name = 'wfc',
        url_action = "git",
        git_commit = "f7c3fb76d55405932a6d443a311348019b632886",
        url = "https://github.com/nagolove/wfc-avx.git",
    },
    -- }}}

    -- {{{ libtess2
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
    -- }}}

    -- {{{ md4c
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
    -- }}}

    -- {{{ tcc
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
    -- }}}

}

local function modules_instance(e: Env, target?: Target): Modules
    assert(e)
    local self: Modules = {}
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

            -- XXX: Зачем установка значений git_ ?
            --m_copy.git_branch = git.current_branch(m_copy.path_abs)
            --m_copy.git_commit = git.current_revision(m_copy.path_abs)
        else
            m_copy.path_abs = nil
        end
        table.insert(modules, m_copy)
    end


    self.iter = function(): function(): Dependency
        return coroutine.wrap(function()
            for _, module in ipairs(modules) do
                --coroutine.yield(ut.deepcopy(module))
                coroutine.yield(ut.readonly(module))
            end
        end) as function(): Dependency
    end

    self.get_deps_name_map = function(): {string: Dependency}
        local map = {}
        -- XXX: Что будет если deps == nil
        for _, dep in ipairs(modules) do
            if map[dep.name] then
                print("get_deps_name_map: name dublicated", dep.name)
                os.exit(1)
            end
            map[dep.name] = dep
        end
        return map
    end

    self.modules = function(): {Dependency}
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

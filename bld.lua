local lfs = require 'lfs'

return {
    {
        not_dependencies = {
            "lfs",
        },
        artifact = nil,
        --kind = 'app',
        src = 'src',
        exclude_files = {
            "stage_template.h",
            "stage_template.c",
        },
        codegen = { {
            -- пути относительно src/: перегенерация только при изменении
            inputs = { "../tl_dst/tabular.lua" },
            outputs = { "koh_lua_tabular.c", "koh_lua_tabular.h" },
            external = function()
                local host = require "host"
                -- codegen использует bin2c.lua (чистый Lua) из корня caustic
                -- вместо внешней утилиты bin2c; cwd здесь = src/, путь к
                -- скрипту берём из CAUSTIC_PATH
                local caustic = os.getenv("CAUSTIC_PATH")
                assert(caustic, "CAUSTIC_PATH не задан")
                if host.is_windows then
                    assert(host.run(host.lua_command, {
                        caustic .. "/bin2c.lua", "-t",
                        "-d", "koh_lua_tabular.h",
                        "-o", "koh_lua_tabular.c",
                        "../tl_dst/tabular.lua",
                    }))
                    for _, fname in ipairs({
                        "koh_lua_tabular.c", "koh_lua_tabular.h",
                    }) do
                        local f = assert(io.open(fname, "r"))
                        local text = f:read("*a")
                        f:close()
                        -- Два пробела после const повторяют вывод
                        -- sed-версии, чтобы codegen не давал diff на Linux.
                        text = text:gsub(
                            "const unsigned char ___tl_dst_tabular_lua",
                            "const  char ___tl_dst_tabular_lua"
                        )
                        f = assert(io.open(fname, "w"))
                        f:write(text)
                        f:close()
                    end
                else
                    os.execute(
                        "lua5.4 " .. caustic .. "/bin2c.lua " ..
                        "-t -d koh_lua_tabular.h " ..
                        "-o koh_lua_tabular.c ../tl_dst/tabular.lua"
                    )

                    -- что-бы избежать предупреждения компилятора меняю типы
                    -- сгенерированного файла
                    os.execute(
                        [[ sed -i "s/\(const \)\(unsigned\)\( char ___tl_dst_tabular_lua\)/\1\3/g" koh_lua_tabular.c koh_lua_tabular.h ]]
                    )
                end
            end
        }, }
    },
}


# План: фикс порядкового бага cimplot ← imgui_impl_raylib.h

## Context

При `koh build -t linux` на свежем дереве (после `koh init`) сборка падает:

```
cimgui/cimgui.cpp:6380:10: fatal error: imgui_impl_raylib.h: No such file or directory
build_cimplot: make не создал cimplot.a   → os.exit(1) → весь build прерывается
```

Следствие: cimgui / cimplot / raylib / box2c остаются несобранными (MISS),
проект не линкуется.

### Первопричина (она же — разгадка прежнего cimplot-«транзиента»)

1. Порядок в `_modules` (tl_src/modules.tl): **cimplot (1281) → rlImGui (1334)
   → raylib (1389) → cimgui (1412)**. cimplot собирается ПЕРВЫМ, cimgui —
   последним.
2. cimplot через свой `CMakeLists.txt` компилирует `../cimgui/cimgui.cpp`.
3. В `cimgui.cpp` на этапе **init** впаивается `#include "imgui_impl_raylib.h"`
   (rlImGui-склейка в `cimgui_after_init` → `ut.paste_from_one_to_other`,
   modules.tl:722).
4. Сам файл `imgui_impl_raylib.h` копируется в `cimgui/` только на этапе
   **build cimgui** (`cp ../rlImGui/imgui_impl_raylib.h .`, modules.tl:217/241,
   внутри `build_cimgui_common`).
5. Поскольку cimplot собирается до cimgui, заголовка ещё нет → fatal error.

Раньше баг маскировался: старый `build_cimplot` падал молча (no .a, mv тихо
проваливался, build продолжался), затем cimgui клал заголовок, и на **втором**
`koh build` cimplot его находил. Хардненинг (проверка `cimplot.a` + `os.exit`)
превратил молчаливый недосбор в честный отказ и обнажил порядковую зависимость.

## Фикс (минимальный, одно место)

Заголовок-компаньон должен лежать в `cimgui/` уже на init — там же, где в
`cimgui.cpp` впаивается его `#include`. Добавить копирование в
`cimgui_after_init` (tl_src/modules.tl, рядом с блоком `paste_from_one_to_other`
~722). rlImGui по порядку init идёт раньше cimgui, файл доступен.

```lua
-- imgui_impl_raylib.h впаивается в cimgui.cpp на init; кладём и сам заголовок,
-- иначе cimplot (собирается раньше cimgui) не найдёт его при компиляции
-- ../cimgui/cimgui.cpp
local tp = e.path_abs_third_party[dep.target]
cmd_do("cp " .. tp .. "/rlImGui/imgui_impl_raylib.h " .. tp .. "/cimgui/")
```

Использовать абсолютные пути (как соседний `paste_from_one_to_other`), не
полагаться на cwd. Копирование `cp` в `build_cimgui_common` (217/241) можно
оставить как есть (идемпотентно) либо убрать как избыточное.

После правки `tl_src/modules.tl` — обязателен `cyan build` (регенерация
`tl_dst/modules.lua`).

## Координация

Правка попадает в зону, которую только что переписал hooligan (коммит
`00f50ac`: `build_cimgui_common` / `build_cimplot`). Согласовать, чтобы не
дублировать фикс и не словить конфликт.

## Проверка (только в песочнице, не в боевом ~/caustic)

Песочница `/tmp/caustic-sb2` с собственным `CAUSTIC_PATH`.

1. Снести cimgui+cimplot, переинициализировать, убедиться, что после init
   `cimgui/imgui_impl_raylib.h` существует:
   `koh init -t linux -n cimgui` (и/или полный init).
2. `koh build -t linux` целиком — проходит без fatal error; cimgui.a содержит
   `imgui.cpp.o` (`ar t`), libcimplot.a / libraylib.a / libbox2dd.a на месте.
3. `koh project -n TEST` (ввод артефакта в stdin) → `cd TEST` →
   `koh make` — собирается исполняемый артефакт, линковка проходит.

## Связанные находки (отдельно, не блокеры)

- **raylib в полном init иногда тянется полной историей.** В изолированном
  `koh init -n raylib` — корректный shallow (commits=1, .git=49M). В полном
  `koh init -t linux` raylib один раз вышел полным (commits=9717, .git=411M),
  init занял 29 мин — вероятно транзиентный троттлинг GitHub на shallow
  fetch-by-sha при пакете из ~20 быстрых клонов; сработал фолбэк на полную
  историю. Возможное улучшение: ретрай shallow-fetch (2-3 раза) перед
  фолбэком на полный клон в `clone_with_checkout` (tl_src/git.tl).
- **`_build: bad type for 'tp'`** для header-only модулей (build == nil) —
  предсуществующий шум в `_build` (caustic.tl:~2412), ловится pcall, .a не
  нужен. Не блокер.

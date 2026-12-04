#!/usr/bin/env bash
# Тест цикла `koh project` -> `koh make`: проект из шаблона собирается,
# пустая пересборка молчит и ничего не компилирует (стабильный порядок
# флагов + кэш), правки отслеживаются, ошибки дают rc=1.
#
# Запуск: tests/koh_project.sh
# KOH — команда koh для проверки (по умолчанию $CAUSTIC_PATH/koh).
# KEEP=1 — не удалять временный каталог.

set -u

: "${CAUSTIC_PATH:?CAUSTIC_PATH не задан}"
KOH=${KOH:-$CAUSTIC_PATH/koh}

TMP=$(mktemp -d /tmp/koh-project-test.XXXXXX)
PROJ=kptest
fails=0

cleanup() {
    if [ "${KEEP:-0}" = 1 ]; then
        echo "каталог оставлен: $TMP"
    else
        rm -rf "$TMP"
    fi
}
trap cleanup EXIT

ok()   { echo "  ok    $1"; }
fail() { echo "  FAIL  $1"; fails=$((fails + 1)); }

# число задач компиляции проекта: первая строка run_parallel_uv в -p.
# Вывод забирается целиком: grep -m1 в конвейере закрыл бы канал,
# koh умер бы от SIGPIPE до сохранения кэша.
tasks() {
    local out
    out=$("$KOH" make -p 2>&1)
    grep -m1 -oE 'задач: [0-9]+' <<< "$out" | grep -oE '[0-9]+'
}

expect_tasks() {
    local want=$1 what=$2 got
    got=$(tasks)
    if [ "$got" = "$want" ]; then ok "$what: задач $got"
    else fail "$what: задач '$got', ожидалось $want"; fi
}

cd "$TMP" || exit 1

echo "== koh project"
# имя артефакта спрашивается интерактивно: Enter — по умолчанию
if printf '\n' | "$KOH" project -n "$PROJ" > project.log 2>&1; then
    ok "проект создан"
else
    fail "koh project rc!=0, см. $TMP/project.log"
    KEEP=1
    exit 1
fi
cd "$PROJ" || exit 1

# несколько define: при случайном порядке pairs() хеш команды
# менялся бы между запусками и пустой make пересобирал бы всё
python3 - <<'EOF'
p = "bld.tl"
s = open(p).read()
a = '["BOX2C_SENSOR_SLEEP"] = "1",'
assert a in s, "шаблон bld.tl изменился"
s = s.replace(a, a + '\n            ["KPT_A"] = "1",'
                     '\n            ["KPT_B"] = "2",'
                     '\n            ["KPT_C"] = "3",', 1)
open(p, "w").write(s)
EOF
cyan gen bld.tl > /dev/null 2>&1 || fail "cyan gen bld.tl"

ARTIFACT=$(grep -oE 'artifact *= *"[^"]+"' bld.lua | head -1 | cut -d'"' -f2)
MAIN=src/$(grep -oE 'main *= *"[^"]+"' bld.lua | head -1 | cut -d'"' -f2)

echo "== dry-run до первой сборки"
# `koh project` уже создал obj_* и cache.lua через compile_flags: сравниваем
# снимок до/после, а не требуем отсутствия этих путей.
before=$(find obj_linux obj_wasm obj_win obj_android src/cache.lua \
    -printf '%p %T@ %s\n' | sort)
artifact_hash=$(sha256sum "$ARTIFACT" | cut -d' ' -f1)
out=$("$KOH" make --dry-run 2>&1); rc=$?
[ $rc = 0 ] && ok "dry-run rc=0" || fail "dry-run rc=$rc"
echo "$out" | grep -q "^recompile: $(basename "$MAIN")$" \
    && ok "холодный кэш: $(basename "$MAIN") к пересборке" \
    || fail "холодный dry-run не нашёл $MAIN"
after=$(find obj_linux obj_wasm obj_win obj_android src/cache.lua \
    -printf '%p %T@ %s\n' | sort)
[ "$before" = "$after" ] && ok "dry-run не изменил obj_* и cache.lua" \
    || fail "dry-run изменил obj_* или cache.lua"
[ "$artifact_hash" = "$(sha256sum "$ARTIFACT" | cut -d' ' -f1)" ] \
    && ok "dry-run не изменил артефакт" || fail "dry-run изменил артефакт"

echo "== первая сборка"
if "$KOH" make > make1.log 2>&1; then ok "koh make rc=0"
else fail "koh make rc!=0, см. make1.log"; fi
[ -x "$ARTIFACT" ] && ok "артефакт $ARTIFACT есть" || fail "нет артефакта $ARTIFACT"

echo "== пустая пересборка"
out=$("$KOH" make 2>&1); rc=$?
[ $rc = 0 ] && ok "rc=0" || fail "rc=$rc"
[ -z "$out" ] && ok "вывод пуст" || fail "вывод не пуст: $(echo "$out" | head -2)"
for i in 1 2 3; do expect_tasks 0 "пустой make #$i"; done

echo "== отслеживание правок"
touch "$MAIN";              expect_tasks 0 "touch без изменений"
echo '// правка' >> "$MAIN"; expect_tasks 1 "правка $MAIN"
expect_tasks 0 "после правки"

echo "== dry-run на тёплом кэше"
cache_hash=$(sha256sum src/cache.lua | cut -d' ' -f1)
artifact_hash=$(sha256sum "$ARTIFACT" | cut -d' ' -f1)
out=$("$KOH" make --dry-run 2>&1); rc=$?
[ $rc = 0 ] && ok "тёплый dry-run rc=0" || fail "тёплый dry-run rc=$rc"
echo "$out" | grep -q '^recompile: ' \
    && fail "тёплый dry-run нашёл пересборку" \
    || ok "тёплый dry-run: всё up-to-date"
echo "$out" | grep -q '^up-to-date: ' \
    && ok "есть строки up-to-date" || fail "нет строк up-to-date"
[ "$(grep -c 'dry-run: /' <<< "$out")" = 2 ] \
    && ok "проверены проект и libcaustic" \
    || fail "dry-run проверил не оба дерева"
[ "$cache_hash" = "$(sha256sum src/cache.lua | cut -d' ' -f1)" ] \
    && ok "cache.lua не изменён" || fail "cache.lua изменён"
[ "$artifact_hash" = "$(sha256sum "$ARTIFACT" | cut -d' ' -f1)" ] \
    && ok "артефакт не изменён" || fail "артефакт изменён"
echo "== dry-run -c запрещён"
out=$("$KOH" make --dry-run -c 2>&1); rc=$?
[ $rc = 1 ] && ok "dry-run -c запрещён" || fail "dry-run -c rc=$rc"
echo "$out" | grep -q 'сочетание --dry-run и -c' \
    && ok "диагностика dry-run -c понятная" \
    || fail "нет диагностики dry-run -c"

echo "== dry-run отклоняет плохой kind"
cp bld.lua bld.lua.kind_ok
python3 - <<'EOF'
p = "bld.lua"
s = open(p).read()
assert "kind = 'app'," in s, "шаблон bld.lua изменился"
open(p, "w").write(s.replace("kind = 'app',", "kind = 'bad',", 1))
EOF
out=$("$KOH" make --dry-run 2>&1); rc=$?
[ $rc = 1 ] && ok "плохой kind: rc=1" || fail "плохой kind rc=$rc"
echo "$out" | grep -q 'задайте kind' \
    && ok "плохой kind: понятная диагностика" \
    || fail "плохой kind: нет диагностики"
mv bld.lua.kind_ok bld.lua

echo "== dry-run отслеживает заголовки"
HEADER=src/kpt_dry.h
printf '#pragma once\n' > "$HEADER"
python3 - "$MAIN" <<'EOF'
import sys
p = sys.argv[1]
s = open(p).read()
open(p, "w").write('#include "kpt_dry.h"\n' + s)
EOF
"$KOH" make > make-header.log 2>&1 \
    && ok "сборка с project-local заголовком" \
    || fail "сборка с project-local заголовком не прошла"
echo '// изменение содержимого для dry-run' >> "$HEADER"
out=$("$KOH" make --dry-run 2>&1); rc=$?
[ $rc = 0 ] && ok "dry-run заголовка rc=0" || fail "dry-run заголовка rc=$rc"
[ "$(grep -c '^recompile: ' <<< "$out")" = 1 ] \
    && ok "изменён заголовок: один исходник к пересборке" \
    || fail "изменён заголовок: неверный список пересборки"
echo "$out" | grep -q "^recompile: $(basename "$MAIN")$" \
    && ok "зависимый $(basename "$MAIN") найден" \
    || fail "зависимый $(basename "$MAIN") не найден"

echo "== dry-run в чистом каталоге"
DRY="$TMP/kpdry"
mkdir -p "$DRY/src"
printf 'input\n' > "$DRY/src/input.txt"
cat > "$DRY/bld.lua" <<'EOF'
return {
    {
        artifact = "dry",
        main = "main.c",
        src = "src",
        kind = "app",
        codegen = {
            {
                inputs = { "input.txt" },
                outputs = { "generated.h" },
                external = function()
                    local f = io.open("generated.h", "w")
                    f:write("dry-run не должен вызывать codegen\n")
                    f:close()
                end,
            },
            {
                file_in = "input.txt",
                file_out = "legacy.h",
            },
        },
    },
}
EOF
printf 'int main(void) { return 0; }\n' > "$DRY/src/main.c"
caustic_snapshot() {
    find "$CAUSTIC_PATH" -maxdepth 1 \
        \( -name 'obj_*' -o -name 'libcaustic_*.a' \) \
        -printf '%p %T@ %s\n' | sort
    find "$CAUSTIC_PATH/src" -maxdepth 1 \
        \( -name 'cache.lua' -o -name 'koh_lua_tabular.*' \) \
        -printf '%p %T@ %s\n' | sort
}
before=$(caustic_snapshot)
out=$(cd "$DRY" && "$KOH" make --dry-run 2>&1); rc=$?
[ $rc = 0 ] && ok "чистый dry-run rc=0" || fail "чистый dry-run rc=$rc"
echo "$out" | grep -q '^recompile: main.c$' \
    && ok "чистый dry-run нашёл main.c" \
    || fail "чистый dry-run не нашёл main.c"
echo "$out" | grep -q '^codegen: would run generated.h$' \
    && ok "codegen с outputs сообщён" \
    || fail "нет сообщения codegen с outputs"
echo "$out" | grep -q '^codegen: would run legacy.h$' \
    && ok "старый codegen получил имя file_out" \
    || fail "старый codegen без outputs не назван"
[ ! -e "$DRY/src/generated.h" ] && ok "codegen не выполнен (generated.h)" \
    || fail "dry-run выполнил codegen (generated.h)"
[ ! -e "$DRY/src/legacy.h" ] && ok "старый codegen не выполнен" \
    || fail "dry-run выполнил старый codegen"
for path in obj_linux obj_wasm obj_win obj_android src/cache.lua dry; do
    [ ! -e "$DRY/$path" ] && ok "чистый dry-run не создал $path" \
        || fail "чистый dry-run создал $path"
done
[ "$(grep -c 'dry-run: /' <<< "$out")" = 2 ] \
    && ok "чистый dry-run проверил проект и libcaustic" \
    || fail "чистый dry-run проверил не оба дерева"
after=$(caustic_snapshot)
[ "$before" = "$after" ] && ok "libcaustic не изменён dry-run'ом" \
    || fail "dry-run изменил libcaustic"

echo "== ошибка компиляции"
cp "$MAIN" main.c.bak
echo 'int broken(' >> "$MAIN"
out=$("$KOH" make 2>&1); rc=$?
[ $rc = 1 ] && ok "rc=1" || fail "rc=$rc, ожидался 1"
echo "$out" | grep -q 'error' && ok "текст ошибки виден" \
    || fail "нет текста ошибки компилятора"
cp main.c.bak "$MAIN"
"$KOH" make > /dev/null 2>&1 && ok "после отката rc=0" || fail "после отката rc!=0"

echo
if [ $fails = 0 ]; then
    echo "koh_project: все проверки пройдены"
else
    echo "koh_project: провалено $fails"
    KEEP=1
fi
exit $((fails > 0))

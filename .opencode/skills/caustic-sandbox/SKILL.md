---
name: caustic-sandbox
description: >
  Поднимает изолированную песочницу caustic в /tmp под явным CAUSTIC_PATH,
  собирает целевую libcaustic_<target>.a и гоняет в ней selftest.
  Назначение: проверка целостности системы сборки, обновления модулей
  и развёртывания (bootstrap новой машины).
  Использовать: /caustic-sandbox [-t linux|wasm|win] [clean|fast]
user-invocable: true
allowed-tools: [Read, Bash, Glob, Grep, AskUserQuestion]
---

# Песочница caustic (caustic-sandbox)

Скилл создаёт копию caustic в `/tmp`, привязывает её через явный
`export CAUSTIC_PATH=<sandbox>`, собирает `libcaustic_<target>.a` и
прогоняет selftest. Боевой каталог `~/caustic` не модифицируется.

Зачем: проверка целостности системы сборки, проверка обновления
модулей, проверка развёртывания с нуля (как на новой машине / CI).

## Ключевые факты о сборке (не нарушать)

- Вся привязка идёт через `CAUSTIC_PATH`. Скрипт `koh` читает
  `$CAUSTIC_PATH/tl_dst/caustic.lua`. Песочница = другой `CAUSTIC_PATH`.
- `tl_dst/*.lua` **в git** — свежий clone уже исполняем, `cyan build`
  не нужен. После правок `tl_src/*.tl` (вариант rsync) — `cyan build`
  обязателен.
- `modules_linux/` (~3.1G), `modules_wasm/` (~456M),
  `modules_windows/` (~596M) — **gitignored**, в clone не попадают.
- Артефакт: `libcaustic_<target>.a` (linux/wasm/win) — gitignored.
- НИКАКИХ симлинков на боевые `modules_*` — небезопасно (koh build
  может перезаписать боевые .a). Только копия (rsync) или реальный init.

## Параметры запуска

- target: `-t linux` (по умолчанию). `wasm`/`win` — **спросить
  пользователя** через AskUserQuestion, если не задан явно.
- режим модулей: `fast` (по умолчанию) или `clean`.
- источник кода: **спрашивать каждый раз** (clone vs rsync).

## Шаг 0 — Проверка места и каталог песочницы

1. Каталог: `SB=/tmp/caustic-sb-$(date +%H%M%S)`.
2. Свободно в /tmp: `df -BG --output=avail /tmp | tail -1`.
3. Размер боевого `~/caustic/modules_<target>`:
   `du -sBG ~/caustic/modules_<target>`.
4. В режиме `fast` нужно ≥ (размер modules + ~1G). В `clean` — ~2G.
   Если мало — сообщить и предложить очистить старые `/tmp/caustic-sb*`.

## Шаг 1 — Источник кода (спросить ВСЕГДА)

Через AskUserQuestion: **git clone** или **rsync**.

- **git clone** (чисто, ближе к bootstrap):
  ```bash
  git clone ~/caustic "$SB"
  ```
  Только закоммиченное состояние. `tl_dst` уже в git — готов к запуску.

- **rsync** (с незакоммиченными правками `tl_src/*` и т.п.):
  ```bash
  rsync -a --delete \
    --exclude 'modules_*' --exclude 'obj_*' --exclude '.git' \
    ~/caustic/ "$SB"/
  ```
  Затем — регенерация системы сборки (правки tl_src могли не попасть
  в tl_dst):
  ```bash
  cd "$SB" && CAUSTIC_PATH="$SB" cyan build 2>&1 | tail -20
  ```

## Шаг 2 — Модули (fast по умолчанию)

- **fast** (быстро, без сети и сборки модулей) — rsync-копия уже
  собранных боевых модулей в песочницу:
  ```bash
  rsync -a ~/caustic/modules_<target>/ "$SB"/modules_<target>/
  ```
  Боевые модули остаются read-only источником, песочница пишет в копию.

- **clean** (честно, режим новой машины / проверка `koh init`):
  ```bash
  cd "$SB"
  export CAUSTIC_PATH="$SB"
  ./koh init  -t <target>      # выкачать modules_<target>
  ./koh build -t <target>      # собрать .a модулей
  ```
  Долго (минуты-десятки минут). Используй для проверки развёртывания
  и обновления модулей.

## Шаг 3 — Сборка libcaustic

```bash
cd "$SB"
export CAUSTIC_PATH="$SB"
./koh make -t <target> 2>&1 | tail -30
```

Проверка результата:
```bash
ls -la "$SB"/libcaustic_<target>.a
```
Файл должен существовать и быть ненулевым. Иначе — FAIL сборки,
показать хвост лога `koh make`.

## Шаг 4 — selftest в песочнице (только linux)

selftest собирает тест-проекты против песочничной libcaustic. Тесты
клонируются по HTTPS в `CAUSTIC_PATH/..` = `/tmp/` (изолированно).
selftest вызывает `koh make` и артефакт по PATH — поэтому песочничный
`koh` должен быть в PATH, а `CAUSTIC_PATH` указывать на песочницу:

```bash
cd "$SB"
export CAUSTIC_PATH="$SB"
export PATH="$SB:$PATH"
./koh selftest --timeout 120 2>&1 | tail -40
```

Код возврата ≠ 0 → есть провалы (см. сводку selftest).
Для wasm/win selftest пропускается (запуск артефактов — отдельная
история: node/браузер для wasm, wine для win); ограничиться фактом
успешной сборки `libcaustic_<target>.a`.

## Шаг 5 — Итоговая сводка

Вывести таблицу:

| Этап | Режим/детали | Результат |
|------|--------------|:---------:|
| Источник | clone / rsync | OK |
| Модули | fast(rsync) / clean(init+build) | OK |
| libcaustic_<target>.a | размер | OK/FAIL |
| selftest | N/M passed | OK/FAIL |

Указать путь песочницы `$SB` и команду очистки:
```bash
rm -rf "$SB"
```
Песочницу НЕ удалять автоматически — оставить для разбора. Старые
песочницы `/tmp/caustic-sb*` чистит пользователь или следующий запуск
при нехватке места.

## Частые грабли

- Забыт `export CAUSTIC_PATH="$SB"` → koh соберёт боевой caustic. Всегда
  ставить CAUSTIC_PATH на песочницу в каждом шаге/подоболочке.
- rsync без `cyan build` → koh исполнит старый tl_dst, правки tl_src
  не применятся.
- fast-режим при изменённых `src/*.c`: модули копируются, но сам
  фреймворк пересобирается из песочничных исходников — это и есть
  цель проверки.
- selftest без `PATH=$SB:$PATH` → возьмёт боевой `koh`/libcaustic.

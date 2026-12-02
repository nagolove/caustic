# План: shallow-клонирование запиненных модулей по sha

## Context

Мы только что запинили `git_commit` всем модулям в `tl_src/modules.tl`. Из-за
логики в `tl_src/git.tl` это привело к побочному эффекту: ветка с `git_commit`
в `clone_with_checkout()` делает **полный** `git clone` (вся история), а затем
`git checkout <sha>`. То есть после пиннинга `koh init` стал качать полную
историю **каждого** модуля — медленнее и тяжелее, чем раньше.

Цель: для запиненных коммитов тянуть ровно один коммит на глубину 1
(`git fetch --depth 1 origin <sha>`), сохранив воспроизводимость. Эвристика
`--depth=20` отвергнута: шаллоу-клон не содержит произвольный старый sha, и
`checkout` сломается, как только апстрим уйдёт вперёд больше чем на N коммитов
от пина.

## Подход

Переписать ветку `git_commit` в `clone_with_checkout()`
(`tl_src/git.tl:61-64`) на shallow-fetch по sha с фолбэком на полный клон.

Текущее (упрощённо):
```
git clone <url> <dir>        -- полная история
cd <dir>
git checkout <sha>
```

Новое для случая `dep.git_commit`:
```
mkdir <dir> && cd <dir>      -- или git init <dir>
git init
git remote add origin <url>
git fetch --depth 1 origin <sha>
git checkout FETCH_HEAD
```

Детали реализации:
- ssh-проверку для `git@github.com` (`tl_src/git.tl:19-32`) оставить как есть —
  она должна отрабатывать до fetch.
- Использовать `ut.cmd_try` (`tl_src/utils.tl:898`, возвращает errcode) для
  shallow-fetch, чтобы поймать отказ сервера от fetch-by-sha. При ошибке —
  **фолбэк**: `git fetch origin <sha>` без `--depth` или полный
  `git clone <url> .` + `git checkout <sha>` в том же каталоге. Все пины
  сейчас на GitHub (поддерживает `allowAnySHA1InWant`), фолбэк — страховка для
  нестандартных хостов.
- Ветку `git_branch` (`tl_src/git.tl:51-60`) **не трогаем**: ни один активный
  модуль её сейчас не использует (rlimgui переведён на `git_commit`). Опционально
  позже можно перевести и её на `git clone --depth 1 --branch`.

## Критичные файлы

- `tl_src/git.tl` — функция `clone_with_checkout`, только ветка `git_commit`
  (строки ~61-64). Единственное правимое место.
- После правки **обязательно** `cyan build` (регенерация `tl_dst/git.lua`),
  по правилу проекта для `tl_src/*.tl`.

## Каверзы (учесть, не блокеры)

- `update_box2c` (`tl_src/modules.tl:34`) делает `git pull erin main` — требует
  истории. Это действие `update`, не `init`; на шаллоу-клоне git сам дотянет
  нужное. На init не влияет.
- `cimgui`/`cimplot` after_init тянут сабмодули (`git submodule update --init
  --recursive --depth=1`) — работают и при шаллоу-суперпроекте.

## Проверка

ВАЖНО: НЕ запускать `koh init` в боевом `~/caustic` — он затрёт рабочий
`modules_linux/`. Всё тестирование — в отдельной песочнице с собственным
`CAUSTIC_PATH`.

1. Перед правкой — подтвердить, что GitHub отдаёт коммит по sha на глубину 1
   (ручной end-to-end тест в /tmp на реальном пине, напр. raylib
   `c5fc7716229cef1727e7baf325a695a0ac00cf27`):
   ```
   mkdir /tmp/rl && cd /tmp/rl && git init -q
   git remote add origin https://github.com/raysan5/raylib.git
   git fetch --depth 1 origin c5fc7716229cef1727e7baf325a695a0ac00cf27
   git checkout -q FETCH_HEAD && git rev-list --count HEAD   # ожидаем 1
   ```
2. Песочница: склонировать/скопировать caustic в temp-каталог, выставить туда
   `CAUSTIC_PATH`, сделать `cyan build`, затем прогнать `koh init -t linux`
   (можно на одном-двух модулях) ТАМ. Проверить поверхностную историю
   (`git -C modules_linux/raylib rev-list --count HEAD` мало) и что
   `koh build -t linux` проходит. Боевое дерево не трогать.
3. Фолбэк: временно подсунуть несуществующий sha и убедиться, что код уходит
   в полный клон, а не падает.

# Сборка caustic на РЕД ОС 8 — офлайн-тест и рецепт

Рабочая заметка по плану `caustic-lift-on-redos` (2026-12-04).
Проверено на РЕД ОС 8.0.3 в docker:
`registry.red-soft.ru/ubi8/ubi:8.0.3-261201` (публичный реестр
Ред Софт, анонимный pull работает).

## Вердикт

caustic (linux-таргет) собирается на РЕД ОС 8 полностью:
Tier 1–3 + luarocks + `cyan build` + `koh init/build -t linux` +
`./koh make` (debug/release) + `koh selftest` — 11/11 PASS.
Ветка `--distro redos` в `install-deps.sh` реализована, ubuntu-ветка
не изменена (проверена CI-подобным прогоном в `ubuntu:24.04`).

## Отчёт «есть/нет» по маппингу apt → dnf

Проверялось `dnf -q repoquery --qf '%{name}' <пакет>`, dnf 4.17.

| apt (Ubuntu 24.04) | dnf (РЕД ОС 8) | статус |
|---|---|---|
| build-essential, gcc, g++, binutils, make | gcc gcc-c++ binutils make (gcc 13.3.1) | есть |
| git, cmake | git, cmake (3.30.6) | есть |
| pkg-config | **pkgconf-pkg-config** (даёт /usr/bin/pkg-config) | есть, имя другое |
| lua5.4, liblua5.4-dev | lua, lua-devel (5.4.4/5.4.7/5.4.8, мультиверсия) | есть |
| luarocks | luarocks 3.7.0 (в Ubuntu 24.04 — 3.8.0) | есть |
| xxd | xxd (отдельный пакет vim 9.1; vim-common НЕ нужен) | есть |
| curl, unzip, ca-certificates, python3 | те же | есть |
| autoconf, automake, libtool | те же; libtool-bin отдельного пакета нет (не нужен) | есть |
| libcurl4-openssl-dev | libcurl-devel | есть |
| libuv1-dev | libuv-devel | есть |
| libzip-dev | libzip-devel | есть |
| zlib1g-dev | zlib-devel | есть |
| libX11…libXxf86vm-dev | libX11-devel … libXxf86vm-devel | есть |
| libgl-dev | mesa-libGL-devel | есть |
| libasound2-dev | alsa-lib-devel | есть |
| luajit | luajit | есть |
| fd-find | fd-find 8.2.1, бинарник уже `/usr/bin/fd` — symlink НЕ нужен | есть |
| ripgrep | ripgrep | есть |
| universal-ctags | **нет пакета с этим именем**; пакет `ctags` = Universal Ctags 5.9 (ctags.io) | есть, имя другое |
| cppcheck | cppcheck | есть |
| ninja-build | ninja-build | есть |
| rsync | rsync | есть |
| gdb | gdb | есть |
| mold | mold 2.1.0 | есть (Tier 4) |
| emscripten (Tier 4) | нет в репо | нет — wasm не поддерживается |
| — | **libasan** (отдельный RPM; в Ubuntu входит в gcc) | нужен: без него debug-сборки с ASan не линкуются |
| — | **readline-devel** | нужен: modules_linux/lua линкуется с -lreadline |
| — | **libuuid-devel** | нужен только для сборки premake5 из исходников |

## Находки сверх маппинга

1. **`koh:44` вызывает `lua5.4`**, а пакет lua в РЕД ОС ставит
   `/usr/bin/lua`. Решение — symlink `/usr/local/bin/lua5.4` с
   проверкой версии (в `setup_redos`, паттерн как у fd-symlink).
2. **premake5: релизный бинарник с GitHub (5.0.0-beta8) требует
   glibc 2.38, в РЕД ОС 8 — glibc 2.36** — падает
   (`version 'GLIBC_2.38' not found`). В репо только premake 4.3
   (стар). Решение — bootstrap-сборка из исходников
   (`make -f Bootstrap.mak linux`), нужен libuuid-devel.
3. **libasan** — в Ubuntu рантайм ASan входит в gcc, в РЕД ОС это
   отдельный RPM. Без него: `ld: cannot find /usr/lib64/libasan.so.8.0.0`
   на линковке тест-проектов (debug, ASan).
4. lua-curl собирается через luarocks без CURL_INCDIR/CURL_LIBDIR
   (на RPM-дистро заголовки в дефолтных путях) — как и предполагалось.
5. luarocks 3.7.0: баг «отравленного кэша» (см. install-deps.sh)
   не воспроизведён, но хелпер установки общий на обе ветки.

## Docker-снапшоты

Каждый `docker commit` — полная копия RW-слоя контейнера (слои между
снапшотами НЕ шарятся, ~2–4 ГБ на снапшот — на диске `/`, беречь место):

- `caustic-redos8:01-pkgs` — Tier 1–3 (dnf), база для контрольных
  прогонов и будущих CI-экспериментов;
- `caustic-redos8:04-full` — зелёный конвейер целиком (пакеты + роки +
  модули + libcaustic debug/release + selftest 11/11).
- Промежуточные `02-rocks`/`03-modules` удалены ради места.

## Контрольный прогон (install-deps.sh --distro redos)

Свежий контейнер из `01-pkgs` → клон caustic →
`./install-deps.sh --distro redos --yes` → полный конвейер.
Скрипт сам ставит всё, включая найденные пакеты и premake5 из исходников.

Результат (2026-12-04): **зелёный целиком** — install-deps exit 0,
cyan build, koh init/build (15 артефактов, verify без ошибок),
`./koh make` debug/release, `koh selftest` **11/11 PASS**.
Скрипт сам: поставил libasan/readline-devel, создал symlink
lua5.4, собрал premake5 из исходников, проверил tl/cyan/gcc.

Первая попытка упёрлась в переполнение диска хоста (снапшоты съели
15 ГБ): dnf честно упал на libuuid-devel с "Disk Requirements" —
поведение корректное, место освобождено, прогон повторён.

## Uninstall (--uninstall)

`install-deps.sh --uninstall [--remove-packages]`:

- **$HOME (безопасно):** `luarocks remove --tree=~/.luarocks
  --force-fast` ровно 11 наших рока; из `~/.bashrc` — только 3 наших
  строки (grep -vF, чужие не совпадают);
- **/usr/local/bin:** по манифесту `~/.cache/koh/install-deps.manifest`
  (install дописывает токены на каждое своё действие: symlink
  lua5.4/fd, premake5). Чужой premake5/lua5.4 не отличить — не
  трогаем; для до-манифестных установок symlink-эвристика (наш
  lua5.4 всегда symlink на системный lua);
- **пакеты — только с `--remove-packages`:** python3, curl,
  ca-certificates исключены из списка (системные: dnf/apt написаны
  на python3; старый список целиком заставлял dnf отказывать
  «removing protected packages: dnf, systemd», а apt молча сносил
  curl). dnf-список фильтруется rpm -q + `--skip-broken`; хвост
  вытянутых зависимостей (~150 пакетов) остаётся — печатается
  подсказка autoremove;
- идемпотентен, повторный запуск — exit 0.

Протестировано в docker (2026-12-04): РЕД ОС 8.0.3 и ubuntu:24.04 —
install → uninstall (ассерты: роки/bashrc/symlink/premake5, пакеты
целы) → повторный uninstall → `--remove-packages` (наш список снесён,
python3/curl/ca-certificates целы) → переустановка → полный конвейер
(cyan build → init → build → make, зелёный) → сценарий «чужое не
трогаем»: пользовательский рок (middleclass), свой бинарник lua5.4,
свой premake5, свои строки bashrc — всё сохранено после uninstall,
наш след удалён полностью.

## CI-джоба (следующая фаза)

Сработавший рецепт — джоба `build-redos8` в `.github/workflows/ci.yml`
параллельно `build-linux`:

```yaml
  build-redos8:
    runs-on: ubuntu-latest
    container:
      image: registry.red-soft.ru/ubi8/ubi:8.0.3-261201
    steps:
      - name: Checkout
        uses: actions/checkout@v4
      - name: Install dependencies
        run: ./install-deps.sh --distro redos --yes
      - name: Setup environment
        run: |
          echo "CAUSTIC_PATH=$GITHUB_WORKSPACE" >> "$GITHUB_ENV"
          echo "$GITHUB_WORKSPACE" >> "$GITHUB_PATH"
          echo "$HOME/.luarocks/bin" >> "$GITHUB_PATH"
          git config --global url."https://github.com/".insteadOf "git@github.com:"
      - name: Codegen (cyan build)
        run: cyan build
      - name: Fetch module dependencies
        run: koh init -t linux
      - name: Build module dependencies
        run: koh build -t linux
      - name: Build libcaustic (debug)
        run: ./koh make
      - name: Build libcaustic (release)
        run: ./koh make -r
      - name: Selftest
        run: koh selftest
```

Риски: доступность registry.red-soft.ru из US/EU-раннеров GH —
проверять отдельно; fallback — залить образ в GHCR. В container-джобе
скрипт идёт от root без sudo (учтено в скрипте: SUDO пустой при
root без sudo).

# legacy/ — законсервированные исходники

C-код, выведенный из сборки. НЕ собираются: корневой `bld.lua` берёт
только `src/`. Не подключать к новому коду.

Актуальные подсистемы — в `src/` (ECS — `koh_ecs.c`, стадии —
`koh_stages.c`). Ниже — карта замен и «эксперименты без потомков».

Ловушки (выдавались за живое раньше):

- `koh_components.h` — старый CLAUDE.md упоминал его в разделе
  «Архитектура» как часть ECS. Это НЕ так: актуальный ECS — `koh_ecs.h`.
- `koh_destral_ecs.h` — старый ECS; тестируется только сломанным
  `caustic-test-ecs` (в selftest.lua не входит).

Как временно вернуть: перенести файл в `src/` → `koh make -c`.

| Группа | Файлы | Судьба |
|---|---|---|
| Старый ECS | koh_destral_ecs.c/.h, koh_destral_ecs_internal.h, koh_components.c/.h, koh_stage_ecs.c/.h | заменён src/koh_ecs.c (koh_ecs.h) |
| Стадии v2 | koh_stages2.c/.h, stage_template.c/.h, koh_stage_timers.c/.h, koh_stage_tst_menu.c/.h, koh_stage_terrain2.h | заменены src/koh_stages.c |
| Сеть | koh_net.c/.h | не интегрирована (см. enet в modules.tl) |
| Консоль | koh_console.c/.h | эксперимент |
| Частицы | koh_particles.c/.h | эксперимент, потомков нет |
| Аниматор | koh_animator.c/.h | эксперимент |
| Прочее | koh_object.c/.h, koh_pool.h, koh_set.c/.h, koh_strset.c/.h, koh_tabe.c/.h, koh_team.c/.h, koh_timer.c/.h, koh_wfc.c/.h, koh_ann_set.c/.h, koh_genann_view.c/.h, koh_graphdrawer.h, koh_dev_draw.c/.h, koh_stage_iface.c/.h, koh_iface.c/.h | эксперименты, потомков нет |

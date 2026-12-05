#!/usr/bin/env bash
# Teal -> Lua в MINGW64 с сохранением LF в generated-файлах.

set -euo pipefail

cyan.bat build "$@"

# Native Windows Lua пишет текстовые файлы с CRLF. Трогаем только исходники
# Teal, а не вендоренные tl_dst/*.lua, у которых своя история окончаний строк.
python - <<'PY'
from pathlib import Path

for name in (
    "host", "global", "tabular", "utils", "cache", "git", "modules", "caustic",
):
    path = Path("tl_dst") / (name + ".lua")
    if path.exists():
        path.write_bytes(path.read_bytes().replace(b"\r\n", b"\n"))
PY

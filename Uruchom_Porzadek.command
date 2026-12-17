#!/bin/bash
cd "$(dirname "$0")"
if ! command -v python3 >/dev/null 2>&1; then
  echo "Nie znaleziono python3. Zainstaluj Pythona 3.10+ z https://www.python.org/downloads/"
  open "https://www.python.org/downloads/"
  read -r -p "Naciśnij Enter, aby zamknąć…"
  exit 1
fi
exec python3 uruchom.py "$@"

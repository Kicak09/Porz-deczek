#!/bin/bash
# Tworzy na Biurku skrót (alias) do uruchamiania Porządku. Nic nie instaluje w systemie.
APPDIR="$(cd "$(dirname "$0")/.." && pwd)"
chmod +x "$APPDIR/Uruchom_Porzadek.command"
ln -sf "$APPDIR/Uruchom_Porzadek.command" "$HOME/Desktop/Porządek.command"
echo "Gotowe: na Biurku jest „Porządek.command”. Przy pierwszym uruchomieniu: prawy klik → Otwórz."
read -r -p "Naciśnij Enter, aby zamknąć…"

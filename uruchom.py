#!/usr/bin/env python3
"""Uruchomienie: python uruchom.py  (otworzy przeglądarkę z interfejsem)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from porzadek.app import main  # noqa: E402

main()

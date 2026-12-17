@echo off
chcp 65001 >nul
setlocal
cd /d "%~dp0"
set PYTHONUTF8=1
where py >nul 2>nul && (py -3 uruchom.py %* & goto :koniec)
where python >nul 2>nul && (python uruchom.py %* & goto :koniec)
echo.
echo Nie znaleziono Pythona 3.10+.
echo Zainstaluj go ze strony https://www.python.org/downloads/ (zaznacz "Add python.exe to PATH")
echo albo uzyj gotowego pliku Porzadek.exe z zakladki Releases na GitHubie.
start "" https://www.python.org/downloads/
:koniec
pause

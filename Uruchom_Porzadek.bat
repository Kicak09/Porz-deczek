@echo off
chcp 65001 >nul
setlocal
cd /d "%~dp0"
set PYTHONUTF8=1
rem Najprostsza droga: gotowy Porzadek.exe (nie wymaga Pythona)
if exist "%~dp0Porzadek.exe" ( start "" "%~dp0Porzadek.exe" & goto :eof )
rem Sprawdzamy PRAWDZIWEGO Pythona 3.10+ (atrapa ze Sklepu Microsoft nie przejdzie testu)
py -3 -c "import sys; sys.exit(0 if sys.version_info>=(3,10) else 1)" >nul 2>nul && ( py -3 uruchom.py %* & goto :koniec )
python -c "import sys; sys.exit(0 if sys.version_info>=(3,10) else 1)" >nul 2>nul && ( python uruchom.py %* & goto :koniec )
echo.
echo Nie znaleziono Pythona 3.10+.
echo Najprosciej: pobierz gotowy Porzadek.exe (Releases na GitHubie) - nie wymaga Pythona.
echo Albo zainstaluj Pythona z https://www.python.org/downloads/ (zaznacz "Add python.exe to PATH").
:koniec
pause

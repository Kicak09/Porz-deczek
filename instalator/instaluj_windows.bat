@echo off
chcp 65001 >nul
rem Tworzy skrot "Porzadek" na Pulpicie i w menu Start (nic nie instaluje w systemie).
setlocal
set "APPDIR=%~dp0.."
for %%I in ("%APPDIR%") do set "APPDIR=%%~fI"
set "TARGET=%APPDIR%\Uruchom_Porzadek.bat"
if exist "%APPDIR%\Porzadek.exe" set "TARGET=%APPDIR%\Porzadek.exe"
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$s=New-Object -ComObject WScript.Shell;" ^
  "foreach($d in @([Environment]::GetFolderPath('Desktop'), (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'))){" ^
  "$l=$s.CreateShortcut((Join-Path $d 'Porzadek.lnk'));$l.TargetPath='%TARGET%';$l.WorkingDirectory='%APPDIR%';$l.Description='Porzadek - bezpieczne porzadkowanie plikow';$l.Save()}"
if errorlevel 1 (echo Nie udalo sie utworzyc skrotow.) else (echo Gotowe: skrot "Porzadek" jest na Pulpicie i w menu Start.)
pause

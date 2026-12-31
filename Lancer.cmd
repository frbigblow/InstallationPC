@echo off
rem Double-clic : ouvre InstallationPC. Prend InstallationPC.ps1 a cote de ce fichier, sinon le telecharge.
rem Un clic droit sur le .ps1 ne suffit pas sur un PC neuf : Windows y bloque les scripts.
setlocal
set "ADRESSE=https://raw.githubusercontent.com/frbigblow/InstallationPC/main/InstallationPC.ps1"
set "FICHIER=%~dp0InstallationPC.ps1"
if exist "%FICHIER%" goto ouvrir
set "FICHIER=%TEMP%\InstallationPC.ps1"
echo Telechargement d'InstallationPC...
curl.exe -sfLo "%FICHIER%" "%ADRESSE%"
if not errorlevel 1 goto ouvrir
echo Certificat du serveur non reconnu ou serveur injoignable : nouvel essai sans verifier le certificat.
curl.exe -sSfkLo "%FICHIER%" "%ADRESSE%"
if not errorlevel 1 goto ouvrir
echo.
echo Telechargement impossible. Verifiez le cable reseau, puis relancez ce fichier.
pause
exit /b 1
:ouvrir
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File "%FICHIER%"
if errorlevel 1 pause

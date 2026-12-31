@echo off
rem Windows 10 : copie le menu Demarrer de l'utilisateur connecte dans un fichier modele pour InstallationPC.
rem A lancer d'un double-clic, SANS "Executer en tant qu'administrateur", dans la session ou le menu est pret.
setlocal
title Exporter le menu Demarrer de Windows 10
set "build=0"
for /f "tokens=3" %%b in ('reg query "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" /v CurrentBuild') do set "build=%%b"
if %build% GEQ 22000 goto mauvais

rem A cote de ce fichier, sinon dans le dossier de l'utilisateur
set "dest=%~dp0"
copy /y nul "%dest%essai.tmp" >nul 2>&1
if exist "%dest%essai.tmp" (del "%dest%essai.tmp") else (set "dest=%USERPROFILE%\startmenu\windows10\")
if not exist "%dest%" mkdir "%dest%"
set "modele=%dest%LayoutModification.xml"
powershell -NoProfile -ExecutionPolicy Bypass -Command "Export-StartLayout -UseDesktopApplicationID -Path $env:modele -ErrorAction Stop"
if errorlevel 1 goto echec

echo.
echo Modele cree : %modele%
echo A mettre dans InstallationPCData\startmenu\windows10, sur la cle USB ou sur le PC a preparer.
pause
exit /b 0

:mauvais
echo.
echo MAUVAIS WINDOWS : ce script est pour Windows 10, et ce PC est sous Windows 11.
echo Rien n'a ete exporte. Utiliser windows11\Exporter-menu-w11.cmd
pause
exit /b 2

:echec
echo.
echo ECHEC : le menu Demarrer n'a pas ete exporte.
pause
exit /b 1

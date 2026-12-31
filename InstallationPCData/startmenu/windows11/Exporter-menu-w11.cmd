@echo off
rem Windows 11 : copie le menu Demarrer de l'utilisateur connecte dans un fichier modele pour InstallationPC.
rem A lancer d'un double-clic, SANS "Executer en tant qu'administrateur", dans la session ou le menu est pret.
setlocal
title Exporter le menu Demarrer de Windows 11
set "build=0"
for /f "tokens=3" %%b in ('reg query "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" /v CurrentBuild') do set "build=%%b"
if %build% LSS 22000 goto mauvais

rem A cote de ce fichier, sinon dans le dossier de l'utilisateur
set "dest=%~dp0"
copy /y nul "%dest%essai.tmp" >nul 2>&1
if exist "%dest%essai.tmp" (del "%dest%essai.tmp") else (set "dest=%USERPROFILE%\startmenu\windows11\")
if not exist "%dest%" mkdir "%dest%"
set "modele=%dest%start2.bin"
copy /y "%LOCALAPPDATA%\Packages\Microsoft.Windows.StartMenuExperienceHost_cw5n1h2txyewy\LocalState\start2.bin" "%modele%"
if errorlevel 1 goto echec

echo.
echo Modele cree : %modele%
echo A mettre dans InstallationPCData\startmenu\windows11, sur la cle USB ou sur le PC a preparer.
pause
exit /b 0

:mauvais
echo.
echo MAUVAIS WINDOWS : ce script est pour Windows 11, et ce PC est sous Windows 10.
echo Rien n'a ete exporte. Utiliser windows10\Exporter-menu-w10.cmd
pause
exit /b 2

:echec
echo.
echo ECHEC : le menu Demarrer n'a pas ete exporte.
pause
exit /b 1

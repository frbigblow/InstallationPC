# Titre       : Menu Demarrer Windows 11
# Windows     : 11
# Si erreur   : continuer
# Delai       : 5
#
# Donne aux nouveaux utilisateurs le menu Demarrer prepare sur un PC modele : epingles et dossiers.
# Chacun peut ensuite le modifier. Les utilisateurs qui ont deja un profil sur ce PC gardent le leur.
# Modele : InstallationPCData\startmenu\windows11\start2.bin, fait par Exporter-menu-w11.cmd dans le meme dossier.
# Astuce non officielle : la methode de Microsoft (ConfigureStartPins) ne gere pas les dossiers. Une mise a jour de Windows peut l'annuler.
# Un logiciel epingle doit etre installe avant (phase 3). Peut etre relancee sans risque.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

Invoke-Etape {
    if ([Environment]::OSVersion.Version.Build -lt 22000) { Exit-Ignoree 'Etape pour Windows 11 seulement.' }
    $donnees = $Contexte.Donnees
    if (-not $donnees) { $donnees = Split-Path -Parent (Split-Path -Parent $PSScriptRoot) }
    $modele = Join-Path $donnees 'startmenu\windows11\start2.bin'
    if (-not (Test-Path -LiteralPath $modele)) { Exit-Avertissement "Pas de modele, le menu de Windows est garde. Fichier attendu : $modele" }
    $fichier = Get-Item -LiteralPath $modele
    if ($fichier.Length -eq 0) { throw "$modele est vide." }
    Write-Info "Modele du $($fichier.LastWriteTime.ToString('dd/MM/yyyy HH:mm')), $($fichier.Length) octets."

    $default = [string](Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList').Default
    $dossier = Join-Path $default 'AppData\Local\Packages\Microsoft.Windows.StartMenuExperienceHost_cw5n1h2txyewy\LocalState'
    $cible = Join-Path $dossier 'start2.bin'
    [void][System.IO.Directory]::CreateDirectory($dossier)
    Copy-Item -LiteralPath $modele -Destination $cible -Force
    if ((Get-FileHash -LiteralPath $cible).Hash -ne (Get-FileHash -LiteralPath $modele).Hash) { throw "La copie dans $cible est incomplete." }
    Write-Detail "Modele copie dans $cible"
    Write-Succes 'Menu Demarrer pret pour les prochains nouveaux utilisateurs.'
}

# Titre       : Menu Demarrer Windows 10
# Windows     : 10
# Si erreur   : continuer
# Delai       : 5
#
# Donne aux nouveaux utilisateurs le menu Demarrer prepare sur un PC modele : epingles, groupes et dossiers.
# Chacun peut ensuite le modifier. Les utilisateurs qui ont deja un profil sur ce PC gardent le leur.
# Modele : InstallationPCData\startmenu\windows10\LayoutModification.xml, fait par Exporter-menu-w10.cmd dans le meme dossier.
# Un logiciel epingle doit etre installe avant (phase 3). Peut etre relancee sans risque.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

Invoke-Etape {
    if ([Environment]::OSVersion.Version.Build -ge 22000) { Exit-Ignoree 'Etape pour Windows 10 seulement.' }
    $donnees = $Contexte.Donnees
    if (-not $donnees) { $donnees = Split-Path -Parent (Split-Path -Parent $PSScriptRoot) }
    $modele = Join-Path $donnees 'startmenu\windows10\LayoutModification.xml'
    if (-not (Test-Path -LiteralPath $modele)) { Exit-Avertissement "Pas de modele, le menu de Windows est garde. Fichier attendu : $modele" }

    $xml = New-Object System.Xml.XmlDocument
    $xml.Load($modele)
    if ($xml.DocumentElement.LocalName -ne 'LayoutModificationTemplate') { throw "$modele n'est pas un export du menu Demarrer." }
    $epingles = $xml.SelectNodes("//*[local-name()='Tile' or local-name()='DesktopApplicationTile' or local-name()='SecondaryTile']").Count
    $dossiers = $xml.SelectNodes("//*[local-name()='Folder']").Count
    Write-Info "Modele du $((Get-Item -LiteralPath $modele).LastWriteTime.ToString('dd/MM/yyyy HH:mm')) : $epingles epingle(s), $dossiers dossier(s)."

    $default = [string](Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList').Default
    $cible = Join-Path $default 'AppData\Local\Microsoft\Windows\Shell\LayoutModification.xml'
    Import-StartLayout -LayoutPath $modele -MountPath "$env:SystemDrive\"   # Windows verifie le fichier et le copie dans le profil Default
    if (-not (Test-Path -LiteralPath $cible)) { throw "Windows n'a pas cree $cible" }
    Write-Detail "Modele copie dans $cible"
    Write-Succes 'Menu Demarrer pret pour les prochains nouveaux utilisateurs.'
}

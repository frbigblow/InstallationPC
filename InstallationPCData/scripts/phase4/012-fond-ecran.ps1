# Titre       : Fond d'ecran par defaut
# Si erreur   : continuer
# Delai       : 5
#
# Fond d'ecran des nouveaux utilisateurs, avant qu'ils choisissent leur societe (scripts\utilisateur\010-fond-ecran.ps1).
# Image : reglages.json, rubrique Societes, FondEcran, dans InstallationPCData\fonds-ecran.
# Windows remet son propre theme a la premiere session : l'image passe donc par un fichier .theme, designe par la strategie
# "Charger un theme specifique". Elle ne sert qu'a la premiere session, l'utilisateur peut ensuite changer.
# Peut etre relancee sans risque.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

Invoke-Etape {
    $nom = [string](Get-Reglage 'Societes').FondEcran
    if (-not $nom) { Exit-Ignoree 'Pas de fond d''ecran par defaut dans reglages.json, rubrique Societes.' }
    $dossier = Get-DossierRessource 'fonds-ecran'
    $image = Join-Path $dossier $nom
    if (-not (Test-Path -LiteralPath $image -PathType Leaf)) { throw "Image introuvable : $image" }

    # Mode sombre repris de 010-profil-default : le theme l'ecraserait
    $theme = Join-Path $dossier 'defaut.theme'
    $lignes = @(
        '[Theme]', 'DisplayName=InstallationPC', ''
        '[Control Panel\Desktop]', "Wallpaper=$image", 'TileWallpaper=0', 'WallpaperStyle=10', ''
        '[VisualStyles]', 'Path=%SystemRoot%\resources\themes\Aero\Aero.msstyles', 'ColorStyle=NormalColor', 'Size=NormalSize', 'AutoColorization=0', 'SystemMode=Dark', 'AppMode=Dark', ''
        '[MasterThemeSelector]', 'MTSM=DABJDKT'
    )
    [System.IO.File]::WriteAllLines($theme, $lignes, [System.Text.Encoding]::Unicode)

    $echecs = Invoke-Profils {
        param($Cle)
        Set-Registre "$Cle\Software\Policies\Microsoft\Windows\Personalization" 'ThemeFile' $theme
        Set-Registre "$Cle\Control Panel\Desktop" 'Wallpaper' $image
        Set-Registre "$Cle\Control Panel\Desktop" 'WallpaperStyle' '10'
        Set-Registre "$Cle\Control Panel\Desktop" 'TileWallpaper' '0'
    }
    if ($echecs) { Exit-Erreur 'Le profil Default n''est pas complet.' }
    Write-Succes "Fond d'ecran des nouveaux utilisateurs : $nom"
}

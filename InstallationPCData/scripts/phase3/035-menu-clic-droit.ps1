# Titre       : Menu clic droit classique
# Windows     : 11
# Si erreur   : continuer
# Delai       : 5
#
# Menu clic droit classique de Windows 11. Reglage par utilisateur, que Windows ne copie pas depuis le profil Default :
# Active Setup lance donc ces commandes une fois par utilisateur, a l'ouverture de sa session, avant le Bureau.
# La seconde cle est necessaire depuis la mise a jour KB5132061 de novembre 2026. Astuce non officielle : une mise a jour de Windows peut l'annuler.
# Si les commandes changent, augmenter Version pour qu'elles soient relancees chez tout le monde.
# Peut etre relancee sans risque.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

Invoke-Etape {
    if ([Environment]::OSVersion.Version.Build -lt 22000) { Exit-Ignoree 'Windows 10 a deja le menu classique.' }
    $commandes = foreach ($id in '{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}', '{51668040-5e31-4023-bbe3-149163bd80f1}') {
        "reg add HKCU\Software\Classes\CLSID\$id\InprocServer32 /ve /f"
    }
    $cle = "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Active Setup\Installed Components\InstallationPC-MenuClassique"
    Set-Registre $cle '' 'Menu clic droit classique'
    Set-Registre $cle 'StubPath' "$env:SystemRoot\System32\cmd.exe /d /c `"$($commandes -join ' & ')`""
    Set-Registre $cle 'Version' '1,0'
    Write-Succes 'Menu clic droit classique : actif pour chaque utilisateur a sa prochaine ouverture de session.'
}

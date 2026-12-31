# Titre       : Ecran de verrouillage
# Si erreur   : continuer
# Delai       : 5
#
# Met l'image de l'ecran de verrouillage pour tous les utilisateurs du PC, presents et futurs, et bloque son changement.
# Image : celle choisie dans les Options de preparation, sinon reglages.json, rubrique EcranVerrouillage, Image.
# Les images sont dans InstallationPCData\ecran-verrouillage. "Aucun" (ou Image vide) : retire ce que cette etape avait mis.
# Deux moyens ensemble : la strategie de Windows, prevue pour Entreprise et Education, et PersonalizationCSP pour Pro.
# Peut etre relancee sans risque.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$Dossier = Get-DossierRessource 'ecran-verrouillage'
$CleStrategie = 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\Personalization'
$CleCsp = 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP'

# Retire l'image et le blocage, seulement s'ils viennent de cette etape : une GPO garde les siens
function Remove-Verrouillage {
    $retire = $false
    foreach ($cible in @(
        @{ Cle = $CleStrategie; Image = 'LockScreenImage'; Noms = 'LockScreenImage', 'NoChangingLockScreen' }
        @{ Cle = $CleCsp; Image = 'LockScreenImagePath'; Noms = 'LockScreenImagePath', 'LockScreenImageUrl', 'LockScreenImageStatus' }
    )) {
        $image = [string][Microsoft.Win32.Registry]::GetValue($cible.Cle, $cible.Image, '')
        if (-not $image.StartsWith("$Dossier\", [StringComparison]::OrdinalIgnoreCase)) { continue }
        foreach ($nom in $cible.Noms) { Remove-ItemProperty -LiteralPath "Registry::$($cible.Cle)" -Name $nom -ErrorAction SilentlyContinue }
        $retire = $true
    }
    return $retire
}

Invoke-Etape {
    $nom = [string]$env:IPC_ECRAN_VERROUILLAGE   # choix des Options de preparation, vide = reglages.json
    if (-not $nom) { $nom = [string](Get-Reglage 'EcranVerrouillage').Image }
    if (-not $nom -or $nom -eq '-') {
        if (Remove-Verrouillage) { Write-Succes 'Image et blocage de l''ecran de verrouillage retires.'; return }
        Exit-Ignoree 'Pas d''image d''ecran de verrouillage demandee.'
    }
    if ([System.IO.Path]::GetExtension($nom) -notin '.jpg', '.jpeg', '.png') { throw "Image refusee, il faut un fichier jpg ou png : $nom" }
    $image = Join-Path $Dossier $nom
    if (-not (Test-Path -LiteralPath $image -PathType Leaf)) { throw "Image introuvable : $image" }

    Set-Registre $CleStrategie 'LockScreenImage' $image
    Set-Registre $CleStrategie 'NoChangingLockScreen' 1
    Set-Registre $CleCsp 'LockScreenImagePath' $image
    Set-Registre $CleCsp 'LockScreenImageUrl' $image
    Set-Registre $CleCsp 'LockScreenImageStatus' 1
    Write-Succes "Ecran de verrouillage : $nom, les utilisateurs ne peuvent pas en changer."
}

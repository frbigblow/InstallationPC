# Titre       : Nettoyage du Bureau
# Si erreur   : continuer
# Delai       : 5
#
# Enleve les raccourcis (.lnk et .url) du Bureau public, visible par tous les utilisateurs du PC, et du Bureau du profil Default.
# Un raccourci qui n'a pas d'equivalent dans le menu Demarrer y est deplace, sinon il est supprime. Les fichiers et les dossiers restent.
# Raccourcis a garder : reglages.json, rubrique Bureau, Garder. Les Bureaux des utilisateurs deja presents ne changent pas.
# Peut etre relancee sans risque.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$NomProgramme = 'InstallationPC.lnk'   # $AppName dans InstallationPC.ps1, qui enleve lui-meme ce raccourci a la fin de la preparation

function Get-FichiersRaccourci([string]$Dossier, [switch]$Recurse) {
    if (-not (Test-Path -LiteralPath $Dossier)) { return }
    Get-ChildItem -LiteralPath $Dossier -File -Force -Recurse:$Recurse -ErrorAction Stop | Where-Object { $_.Extension -eq '.lnk' -or $_.Extension -eq '.url' }
}

# Ce qu'ouvre un raccourci. Cible vide : application du Store, ou raccourci illisible.
function Get-Cible($Shell, [System.IO.FileInfo]$Fichier) {
    try {
        $lien = $Shell.CreateShortcut($Fichier.FullName)
        $arguments = if ($Fichier.Extension -eq '.lnk') { "$($lien.Arguments)".Trim() } else { '' }
        return @{ Chemin = "$($lien.TargetPath)"; Arguments = $arguments }
    }
    catch { return @{ Chemin = ''; Arguments = '' } }
}

# Vide un Bureau. $Menu : dossier qui recoit les raccourcis sans equivalent ; $Menus : dossiers ou chercher un equivalent.
function Clear-Bureau($Shell, [string]$Nom, [string]$Bureau, [string]$Menu, [string[]]$Menus, [string[]]$Garder) {
    $raccourcis = @(Get-FichiersRaccourci $Bureau)
    if (-not $raccourcis) { Write-Info "$Nom : aucun raccourci."; return }

    $noms = @{}
    $cibles = @{}
    foreach ($fichier in @($Menus | ForEach-Object { Get-FichiersRaccourci $_ -Recurse })) {
        $noms[$fichier.Name] = $true
        $cible = Get-Cible $Shell $fichier
        if ($cible.Chemin) { $cibles["$($cible.Chemin)|$($cible.Arguments)"] = $true }
    }

    $enleves = 0
    foreach ($fichier in $raccourcis) {
        $aGarder = @($Garder | Where-Object { $_ -and ($fichier.BaseName -like $_ -or $fichier.Name -like $_) })
        if ($fichier.Name -eq $NomProgramme -or $aGarder) { Write-Info "$Nom, garde : $($fichier.Name)"; continue }
        try {
            $cible = Get-Cible $Shell $fichier
            $casse = $cible.Chemin -like "$env:SystemDrive\*" -and -not (Test-Path -LiteralPath $cible.Chemin)   # logiciel desinstalle
            if ($casse -or $noms[$fichier.Name] -or ($cible.Chemin -and $cibles["$($cible.Chemin)|$($cible.Arguments)"])) {
                Remove-Item -LiteralPath $fichier.FullName -Force -ErrorAction Stop
                Write-Info "$Nom, supprime : $($fichier.Name)"
            }
            else {
                [void][System.IO.Directory]::CreateDirectory($Menu)
                # Copie puis suppression : le fichier prend les droits du menu Demarrer, pas ceux du Bureau
                Copy-Item -LiteralPath $fichier.FullName -Destination (Join-Path $Menu $fichier.Name) -Force -ErrorAction Stop
                Remove-Item -LiteralPath $fichier.FullName -Force -ErrorAction Stop
                Write-Info "$Nom, deplace dans le menu Demarrer : $($fichier.Name)"
            }
            $enleves++
        }
        catch { Write-Attention "$Nom, $($fichier.Name) : $($_.Exception.Message)" }
    }
    Write-Succes "$Nom : $enleves raccourcis enleves sur $($raccourcis.Count)."
}

Invoke-Etape {
    $garder = @((Get-Reglage 'Bureau').Garder)
    $default = [string](Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList').Default
    $menuPublic = [Environment]::GetFolderPath('CommonPrograms')
    $menuDefault = Join-Path $default 'AppData\Roaming\Microsoft\Windows\Start Menu\Programs'

    $shell = New-Object -ComObject WScript.Shell
    try {
        Clear-Bureau $shell 'Bureau public' ([Environment]::GetFolderPath('CommonDesktopDirectory')) $menuPublic @($menuPublic) $garder
        Clear-Bureau $shell 'Bureau de Default' (Join-Path $default 'Desktop') $menuDefault @($menuPublic, $menuDefault) $garder
    }
    finally { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($shell) }

    # Edge remet son raccourci avec certaines mises a jour. 1 : enleve celui du Bureau public, jamais celui d'un utilisateur (ce serait 2).
    # https://learn.microsoft.com/deployedge/microsoft-edge-update-policies#removedesktopshortcutdefault
    $edgeGarde = @($garder | Where-Object { $_ -and ('Microsoft Edge' -like $_ -or 'Microsoft Edge.lnk' -like $_) })
    $valeur = if ($edgeGarde) { 0 } else { 1 }
    Set-Reglages @( , @('Raccourci Edge du Bureau public', 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\EdgeUpdate', 'RemoveDesktopShortcutDefault', $valeur) )
}

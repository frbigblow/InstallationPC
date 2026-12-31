# Titre       : Raccourcis Windows
# Si erreur   : continuer
# Delai       : 5
#
# Ajoute au menu Demarrer de tous les utilisateurs du PC, presents et futurs, des raccourcis vers d'anciennes fenetres de Windows :
# Son, Imprimantes, Cartes reseau. Les icones sont celles de Windows.
# Les memes commandes servent sous Windows 10 et 11.
# Peut etre relancee sans risque.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$Systeme = Join-Path $env:SystemRoot 'System32'

# Icone : fichier de Windows et numero de l'icone dedans. L'accent est ecrit par son code, sans risque d'encodage.
$Raccourcis = @(
    @{ Nom = 'Son'; Programme = "$Systeme\control.exe"; Arguments = 'mmsys.cpl'; Icone = "$Systeme\mmsys.cpl,0"; Aide = 'Lecture, enregistrement et sons de Windows' }
    @{ Nom = 'Imprimantes'; Programme = "$env:SystemRoot\explorer.exe"; Arguments = 'shell:PrintersFolder'; Icone = "$Systeme\shell32.dll,16"; Aide = 'Fenetre classique des imprimantes' }
    @{ Nom = "Cartes r$([char]0xE9)seau"; Programme = "$Systeme\control.exe"; Arguments = 'ncpa.cpl'; Icone = "$Systeme\ncpa.cpl,0"; Aide = 'Connexions reseau' }
)

Invoke-Etape {
    $dossier = [Environment]::GetFolderPath('CommonPrograms')
    $shell = New-Object -ComObject WScript.Shell
    foreach ($r in $Raccourcis) {
        $lien = $shell.CreateShortcut((Join-Path $dossier "$($r.Nom).lnk"))
        $lien.TargetPath = $r.Programme
        $lien.Arguments = $r.Arguments
        $lien.IconLocation = $r.Icone
        $lien.Description = $r.Aide
        $lien.WorkingDirectory = $Systeme
        $lien.Save()
        Write-Detail "$($r.Nom) : $($r.Programme) $($r.Arguments)"
    }
    Write-Succes "Menu Demarrer : $($Raccourcis.Nom -join ', ')."
}

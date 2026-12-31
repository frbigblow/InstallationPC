# Titre       : Configurer mon poste
# Si erreur   : continuer
# Delai       : 5
#
# Ouvre "Configurer mon poste", le mode utilisateur du programme, a la premiere session de chaque nouvel utilisateur :
# un raccourci est mis dans le dossier Demarrage du profil Default, puis le programme le supprime chez l'utilisateur.
# Rien ne s'ouvre pour un administrateur. Le raccourci du menu Demarrer est cree par InstallationPC a son premier lancement.
# Lancee aussi chaque jour par la GPO (-Silencieux) : corrige donc les PC deja prepares.
# Peut etre relancee sans risque.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$NomLien = 'Configurer mon poste.lnk'   # meme nom que $NomLienUtilisateur dans InstallationPC.ps1

Invoke-Etape {
    if (-not $Contexte.Racine) { throw 'A lancer depuis InstallationPC.' }
    Remove-BlocageUne   # propose a l'utilisateur par 010-fond-ecran
    $default = [string](Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList').Default
    $dossier = Join-Path $default 'AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup'
    [void][System.IO.Directory]::CreateDirectory($dossier)
    $chemin = Join-Path $dossier $NomLien
    $shell = New-Object -ComObject WScript.Shell
    $lien = $shell.CreateShortcut($chemin)
    $lien.TargetPath = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    $lien.Arguments = '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -STA -File "{0}" -Relaunched -Utilisateur -PremiereSession' -f (Join-Path $Contexte.Racine 'InstallationPC.ps1')
    $lien.WorkingDirectory = $Contexte.Racine
    $lien.WindowStyle = 7   # reduite : pas de console a l'ecran
    $icone = Join-Path (Get-DossierRessource 'icones') 'utilisateur.ico'
    if (Test-Path -LiteralPath $icone) { $lien.IconLocation = "$icone,0" }
    $lien.Save()
    [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($shell)
    if (-not (Test-Path -LiteralPath $chemin)) { throw "Raccourci non cree : $chemin" }
    Write-Succes 'Ouverture a la premiere session des nouveaux utilisateurs : faite.'
}

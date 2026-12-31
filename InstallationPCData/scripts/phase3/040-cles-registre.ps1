# Titre       : Cles de registre
# Si erreur   : continuer
# Delai       : 10
#
# Applique tous les fichiers .reg du dossier InstallationPCData\registre, dans l'ordre alphabetique :
#   registre\            Windows 10 et 11
#   registre\windows10\  Windows 10 seulement
#   registre\windows11\  Windows 11 seulement
# Pour ajouter une cle, poser son fichier dans le dossier : ce script ne change pas.
# HKEY_CURRENT_USER : applique au profil Default, modele des futurs utilisateurs, et aux utilisateurs deja presents.
# Un fichier qui echoue donne un avertissement, les autres continuent. Peut etre relancee sans risque.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$Dossier = Get-DossierRessource 'registre'
$Version = if ([Environment]::OSVersion.Version.Build -ge 22000) { 'windows11' } else { 'windows10' }

# Fichiers a appliquer : ceux du dossier, puis ceux du Windows present
function Get-FichiersReg {
    if (-not (Test-Path -LiteralPath $Dossier)) { return }
    Get-ChildItem -LiteralPath $Dossier -File | Where-Object { $_.Extension -eq '.reg' } | Sort-Object Name
    foreach ($sous in Get-ChildItem -LiteralPath $Dossier -Directory | Sort-Object Name) {
        $fichiers = @(Get-ChildItem -LiteralPath $sous.FullName -File -Recurse | Where-Object { $_.Extension -eq '.reg' } | Sort-Object Name)
        if ($sous.Name -eq $Version) { $fichiers; continue }
        foreach ($fichier in $fichiers) {
            if ($sous.Name -in 'windows10', 'windows11') { Write-Info "$($sous.Name)\$($fichier.Name) : pas pour ce Windows." }
            else { Write-Attention "$($sous.Name)\$($fichier.Name) ignore : seuls les sous-dossiers windows10 et windows11 sont lus." }
        }
    }
}

# Separe un fichier en deux : les cles du PC et celles de l'utilisateur. Garde l'en-tete et le codage, dont dependent les valeurs.
function Read-FichierReg([string]$Chemin) {
    $lecteur = New-Object System.IO.StreamReader($Chemin, [System.Text.Encoding]::Default, $true)
    try { $lignes = $lecteur.ReadToEnd() -split '\r?\n'; $codage = $lecteur.CurrentEncoding } finally { $lecteur.Dispose() }
    $entete = $lignes[0].Trim()
    if ($entete -notin 'Windows Registry Editor Version 5.00', 'REGEDIT4') { throw 'ce n''est pas un fichier de registre (premiere ligne inconnue).' }
    $parties = @{ PC = @(); Utilisateur = @() }
    $partie = ''
    foreach ($ligne in $lignes | Select-Object -Skip 1) {
        if ($ligne -match '^\s*\[-?HKEY_') { $partie = if ($ligne -match '^\s*\[-?HKEY_CURRENT_USER[\\\]]') { 'Utilisateur' } else { 'PC' } }
        if ($partie) { $parties[$partie] += $ligne }
    }
    if (-not $partie) { throw 'aucune cle dans ce fichier.' }
    return @{ Nom = Split-Path -Leaf $Chemin; Entete = $entete; Codage = $codage; PC = $parties.PC; Utilisateur = $parties.Utilisateur; Echecs = 0 }
}

# Importe des lignes par reg.exe, qui gere tous les types de valeurs et les suppressions
function Import-Lignes($Reg, [string[]]$Lignes) {
    $temporaire = Join-Path ([System.IO.Path]::GetTempPath()) "$([guid]::NewGuid()).reg"
    try {
        [System.IO.File]::WriteAllText($temporaire, ((@($Reg.Entete, '') + $Lignes + '') -join "`r`n"), $Reg.Codage)
        Invoke-Reg "import `"$temporaire`""
    }
    finally { Remove-Item -LiteralPath $temporaire -Force -ErrorAction SilentlyContinue }
}

Invoke-Etape {
    $fichiers = @(Get-FichiersReg)
    if (-not $fichiers) { Exit-Ignoree "Aucun fichier .reg a appliquer dans $Dossier." }

    $regs = @(foreach ($fichier in $fichiers) {
        try { Read-FichierReg $fichier.FullName }
        catch { Write-Attention "$($fichier.Name) : $($_.Exception.Message)" }
    })

    foreach ($reg in $regs | Where-Object { $_.PC }) {
        try { Import-Lignes $reg $reg.PC }
        catch { $reg.Echecs++; Write-Attention "$($reg.Nom) : cles du PC refusees par Windows. $($_.Exception.Message)" }
    }

    $utilisateur = @($regs | Where-Object { $_.Utilisateur })
    foreach ($reg in $utilisateur | Where-Object { $_.Utilisateur -match '^\s*\[-?HKEY_CURRENT_USER\\Software\\Classes[\\\]]' }) {
        Write-Attention "$($reg.Nom) : Windows ne copie pas Software\Classes depuis le profil Default, les futurs utilisateurs n'auront pas ces cles."
    }
    $profilsEnEchec = 0
    if ($utilisateur) {
        $profilsEnEchec = Invoke-Profils -Tous {
            param($Cle, $Nom)
            foreach ($reg in $utilisateur) {
                $lignes = $reg.Utilisateur | ForEach-Object { $_ -replace '^(\s*\[-?)HKEY_CURRENT_USER(?=[\\\]])', "`$1$Cle" }
                try { Import-Lignes $reg $lignes; Write-Detail "$($reg.Nom) : profil $Nom" }
                catch { $reg.Echecs++; Write-Attention "$($reg.Nom), profil $Nom : $($_.Exception.Message)" }
            }
        }
    }

    foreach ($reg in $regs | Where-Object { -not $_.Echecs }) {
        if ($reg.Utilisateur -and $profilsEnEchec) { continue }   # deja signale par Invoke-Profils
        $portee = @($(if ($reg.PC) { 'PC' }), $(if ($reg.Utilisateur) { 'utilisateurs' })) | Where-Object { $_ }
        Write-Succes "$($reg.Nom) : applique ($($portee -join ' et '))."
    }
    Write-Info 'Certaines cles ne comptent qu''apres un redemarrage ou une nouvelle ouverture de session.'
}

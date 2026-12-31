# Titre       : Office
# Questions   : oui
# Si erreur   : continuer
# Delai       : 30
# Nom         : Office
# Groupe      : Mon travail
# Image       : office
# Bouton      : Connecter Office
# Aide        : Connectez Word, Excel et les autres à votre compte Microsoft du travail.
#
# Ouvre Word, ou a defaut Excel, pour que l'utilisateur connecte Office a son compte : Office affiche lui-meme la connexion Microsoft.
# Rien ne s'ouvre si Office n'est pas installe ou s'il est deja connecte. Un utilisateur sans licence peut passer.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$Choix = @{ Office = '' }

# Word, sinon Excel, ou $null : @{ Nom; Chemin; Processus }
function Get-ApplicationOffice {
    foreach ($nom in 'Word', 'Excel') {
        $exe = if ($nom -eq 'Word') { 'winword' } else { 'excel' }
        $cle = Get-Item -LiteralPath "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$exe.exe" -ErrorAction SilentlyContinue
        if (-not $cle) { continue }
        $chemin = ([string]$cle.GetValue('')).Trim('"')
        if ($chemin -and (Test-Path -LiteralPath $chemin -PathType Leaf)) { return @{ Nom = $nom; Chemin = $chemin; Processus = $exe } }
    }
    return $null
}

# Adresse du compte Microsoft connecte dans Office, ou texte vide
function Get-CompteOffice {
    $cles = Get-ChildItem -Path 'HKCU:\Software\Microsoft\Office\16.0\Common\Identity\Identities' -ErrorAction SilentlyContinue
    foreach ($cle in $cles) {
        if ($cle.PSChildName -like '*_AD') { continue }   # simple compte de la session du domaine, pas une connexion a Microsoft 365
        if ($cle.GetValue('SignedOut') -eq 1) { continue }
        $adresse = [string]$cle.GetValue('EmailAddress')
        if ($adresse) { return $adresse }
    }
    return ''
}

# Vrai si l'application est ouverte dans la session de l'utilisateur
function Test-Ouverte([string]$Processus) {
    $session = (Get-Process -Id $PID).SessionId
    return [bool](Get-Process -Name $Processus -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $session })
}

# Fenetre sans question : dit pourquoi il n'y a rien a faire
function Show-Message([string]$Texte) {
    Show-FenetreEtape 'Mon Office' $Texte 0xE8A5 @(
        @{ Texte = 'Continuer'; Icone = 0xE73E; Action = { $FenetreEtape.Close() } }
    ) | Out-Null
}

Invoke-Etape -Questions {
    $application = Get-ApplicationOffice
    if (-not $application) {
        Show-Message 'Office n''est pas installe sur ce poste : il n''y a rien a faire. S''il vous le faut, prevenez votre service informatique.'
        Save-Reponse @{ Office = 'absent' }
        return
    }
    $compte = Get-CompteOffice
    if ($compte) {
        Show-Message "Office est deja connecte avec le compte $compte : il n'y a rien a faire."
        Save-Reponse @{ Office = 'connecte' }
        return
    }
    Show-FenetreEtape 'Mon Office' "Pour utiliser Office, connectez-le a votre compte Microsoft 365 du travail. $($application.Nom) va s'ouvrir : connectez-vous, puis fermez-le.`n`nSans licence Office sur PC, par exemple avec une licence Kiosk, choisissez le deuxieme bouton." 0xE8A5 @(
        @{ Texte = 'Me connecter'; Icone = 0xE77B; Action = { $Choix.Office = 'connexion'; $FenetreEtape.Close() } }
        @{ Texte = 'Je n''ai pas de licence'; Icone = 0xE711; Action = { $Choix.Office = 'sans'; $FenetreEtape.Close() } }
    ) | Out-Null
    if ($Choix.Office) { Save-Reponse @{ Office = $Choix.Office } }
} -Valide {
    param($Reponse)
    return [bool]$Reponse.PSObject.Properties['Office']
} -Action {
    param($Reponse)
    if ($Reponse.Office -eq 'sans') { Exit-Ignoree 'Pas de licence Office : etape passee par l''utilisateur.' }
    $application = Get-ApplicationOffice
    if (-not $application) { Exit-Ignoree 'Office n''est pas installe sur ce PC.' }
    $compte = Get-CompteOffice
    if ($compte) { Exit-Ignoree "Office est deja connecte : $compte" }

    Start-Process -FilePath $application.Chemin
    Write-Info "$($application.Nom) est ouvert : connectez-vous, puis fermez-le."
    for ($i = 0; $i -lt 30 -and -not (Test-Ouverte $application.Processus); $i++) { Start-Sleep -Seconds 1 }

    # Suite quand l'application est fermee, ou 30 secondes apres la connexion, ou au bout de 15 minutes
    $limite = (Get-Date).AddMinutes(15)
    while ((Get-Date) -lt $limite -and (Test-Ouverte $application.Processus)) {
        if (-not $compte) {
            $compte = Get-CompteOffice
            if ($compte) { $limite = (Get-Date).AddSeconds(30) }
        }
        Start-Sleep -Seconds 1
    }
    $compte = Get-CompteOffice
    if (-not $compte) { Exit-Avertissement 'Office n''est pas connecte. Relancez cette etape pour recommencer, ou connectez-vous a la prochaine ouverture de Word ou d''Excel.' }
    Write-Succes "Office connecte : $compte"
}

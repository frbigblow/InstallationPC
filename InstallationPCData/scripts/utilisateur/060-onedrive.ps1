# Titre       : OneDrive
# Questions   : oui
# Si erreur   : continuer
# Delai       : 5
# Nom         : OneDrive
# Groupe      : Mes fichiers
# Image       : onedrive
# Bouton      : Configurer OneDrive
# Aide        : Gardez une copie de vos documents en ligne, si vous avez OneDrive.
#
# "Configurer OneDrive" : ouvre la connexion, puis la fenetre de sauvegarde de OneDrive. Consigne : laisser seulement Documents.
# "Je n'ai pas OneDrive" : le ferme et le retire du demarrage automatique de cet utilisateur. Rien n'est desinstalle.
# Le PC ne sait pas dire si la licence Microsoft 365 contient OneDrive : c'est l'utilisateur qui repond.
# Sans droits admin, les dossiers ne peuvent pas etre coches a sa place : l'etape regarde seulement le resultat.
# Peut etre relancee sans risque, pour changer d'avis ou de dossiers.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$Choix = @{ Reponse = ''; Etat = 'depart'; Sauvegarde = $false; Attente = 0; Minuteur = $null }
$CleOneDrive = 'HKCU:\Software\Microsoft\OneDrive'
$CleDemarrage = 'HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'   # interrupteurs du Gestionnaire des taches

# Raison qui empeche d'utiliser OneDrive sur ce PC, sinon texte vide
function Get-RefusOneDrive {
    $strategie = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\OneDrive' -ErrorAction SilentlyContinue
    if ($strategie.DisableFileSyncNGSC -eq 1) { return 'OneDrive est bloque sur ce PC par une strategie de l''entreprise.' }
    if (-not (Get-OneDrive) -and -not (Get-InstallateurOneDrive)) { return 'OneDrive n''est pas installe sur ce PC.' }
    return ''
}

function Get-OneDrive {
    $chemins = @(
        [string](Get-ItemProperty -LiteralPath $CleOneDrive -ErrorAction SilentlyContinue).OneDriveTrigger
        "$env:LOCALAPPDATA\Microsoft\OneDrive\OneDrive.exe"
        "$env:ProgramFiles\Microsoft OneDrive\OneDrive.exe"
        "${env:ProgramFiles(x86)}\Microsoft OneDrive\OneDrive.exe"
    )
    return [string]($chemins | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) } | Select-Object -First 1)
}

# Livre avec Windows. Installe OneDrive dans le profil, sans droits admin.
function Get-InstallateurOneDrive {
    return [string](@('System32', 'SysWOW64') | ForEach-Object { Join-Path $env:SystemRoot "$_\OneDriveSetup.exe" } | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1)
}

# Programmes de cette session seulement
function Get-ProcessusSession([string]$Nom) {
    $session = [System.Diagnostics.Process]::GetCurrentProcess().SessionId
    return @(Get-Process -Name $Nom -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $session })
}

# Compte professionnel connecte : @{ Adresse; Dossier }, sinon $null. Avant la connexion, la cle existe mais sans adresse.
function Get-CompteOneDrive {
    foreach ($cle in @(Get-ChildItem -Path "$CleOneDrive\Accounts" -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -like 'Business*' })) {
        $valeurs = Get-ItemProperty -LiteralPath $cle.PSPath
        if ($valeurs.UserEmail -and $valeurs.UserFolder) { return @{ Adresse = [string]$valeurs.UserEmail; Dossier = [string]$valeurs.UserFolder } }
    }
    return $null
}

# Noms des dossiers que OneDrive sauvegarde : Windows les a alors deplaces dans le dossier OneDrive.
# Lu dans le registre : [Environment]::GetFolderPath garde l'ancien chemin tant que la fenetre est ouverte.
function Get-DossiersSauvegardes($Compte) {
    $racine = $Compte.Dossier.TrimEnd('\') + '\'
    $chemins = Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'
    foreach ($dossier in @(@('Documents', 'Personal'), @('Bureau', 'Desktop'), @('Images', 'My Pictures'), @('Musique', 'My Music'), @('Videos', 'My Video'))) {
        if ("$($chemins.($dossier[1]))\".StartsWith($racine, [StringComparison]::OrdinalIgnoreCase)) { $dossier[0] }
    }
}

# Meme adresse que celle utilisee par les Parametres de Windows 11, avec le compte professionnel. Microsoft ne la documente pas :
# si rien ne s'ouvre, la fenetre de l'etape donne aussi le chemin a la main.
function Open-Sauvegarde($Compte) {
    $Choix.Sauvegarde = $true
    $adresse = "odopen://kfmWizard?launchSource=23&accounttype=business&useremail=$([Uri]::EscapeDataString($Compte.Adresse))"
    Start-Process -FilePath (Get-OneDrive) -ArgumentList "/url:`"$adresse`""
}

function Enable-Demarrage {
    foreach ($nom in 'OneDrive', 'OneDriveSetup') {
        $valeur = [Microsoft.Win32.Registry]::GetValue($CleDemarrage, $nom, $null)
        if ($valeur -is [byte[]] -and $valeur[0] -band 1) { [Microsoft.Win32.Registry]::SetValue($CleDemarrage, $nom, [byte[]](@(2) + @(0) * 11), 'Binary') }
    }
}

# Comme "Desactiver" dans le Gestionnaire des taches. OneDriveSetup : installation faite par Windows a la 1re session.
function Disable-Demarrage {
    $date = [BitConverter]::GetBytes([DateTime]::UtcNow.ToFileTimeUtc())
    foreach ($nom in 'OneDrive', 'OneDriveSetup') { [Microsoft.Win32.Registry]::SetValue($CleDemarrage, $nom, [byte[]](@(3, 0, 0, 0) + $date), 'Binary') }
}

function Start-Connexion {
    $FenetreEtape.TopMost = $false   # sinon elle cacherait la connexion
    Enable-Demarrage
    if (Get-OneDrive) {
        $Choix.Etat = 'connexion'
        Start-Process -FilePath (Get-OneDrive)
    } else {
        $Choix.Etat = 'installation'
        if (-not (Get-ProcessusSession 'OneDriveSetup')) { Start-Process -FilePath (Get-InstallateurOneDrive) -ArgumentList '/silent' }
    }
}

# Relit l'etat chaque seconde
function Update-OneDrive {
    if ($Choix.Etat -eq 'installation' -and (Get-OneDrive) -and -not (Get-ProcessusSession 'OneDriveSetup')) { Start-Connexion }
    $compte = Get-CompteOneDrive
    $Choix.Compte = $compte
    $niveau = 'attente'
    if ($compte) {
        $dossiers = @(Get-DossiersSauvegardes $compte)
        $texte = "Connecte : $($compte.Adresse)`r`n" + $(if ($dossiers) { "Dossiers sauvegardes : $($dossiers -join ', ')" } else { 'Aucun dossier sauvegarde pour l''instant.' })
        $niveau = if ($dossiers -contains 'Documents') { 'ok' } else { 'attention' }
        # Connexion faite a l'instant : laisser OneDrive finir, puis ouvrir la sauvegarde une seule fois
        if ($Choix.Etat -eq 'connexion' -and -not $Choix.Sauvegarde -and -not $dossiers) {
            $Choix.Attente++
            if ($Choix.Attente -ge 5) { Open-Sauvegarde $compte }
        }
    } else {
        $texte = switch ($Choix.Etat) {
            'installation' { 'Installation de OneDrive...' }
            'connexion' { 'En attente de la connexion. Utilisez votre adresse mail professionnelle.' }
            default { 'Pas encore connecte.' }
        }
        if ($Choix.Etat -ne 'depart') { $niveau = 'encours' }
    }
    if ($Choix.Statut.Text -ne $texte) { $Choix.Statut.Text = $texte }
    $Choix.Statut.ForeColor = Get-Couleur $niveau
    $FenetreEtape.Controls['Configurer OneDrive'].Text = if ($compte) { 'Choisir les dossiers' } else { 'Configurer OneDrive' }
    $FenetreEtape.Controls['Je n''ai pas OneDrive'].Text = if ($compte) { 'Terminer' } else { 'Je n''ai pas OneDrive' }
}

Invoke-Etape -Questions {
    $refus = Get-RefusOneDrive
    if ($refus) {
        Show-FenetreEtape 'Mon OneDrive' "$refus`n`nIl n'y a rien a faire pour cette etape." 0xE753 @(
            @{ Texte = 'Continuer'; Icone = 0xE73E; Action = { $FenetreEtape.Close() } }
        ) | Out-Null
        Save-Reponse @{ OneDrive = 'rien' }
        return
    }
    $texte = "OneDrive garde une copie de vos fichiers sur Internet.`n`n" +
        "1. Cliquez sur Configurer OneDrive et connectez-vous.`n" +
        "2. Dans la fenetre de sauvegarde, laissez seulement Documents. Ajoutez le Bureau ou les Images si vous le voulez.`n" +
        "3. Revenez ici et cliquez sur Terminer.`n`n" +
        "Si la fenetre de sauvegarde ne s'ouvre pas : icone OneDrive (nuage) pres de l'heure, roue dentee, Parametres, Synchronisation et sauvegarde, Gerer la sauvegarde."
    Show-FenetreEtape 'Mon OneDrive' $texte 0xE753 @(
        @{ Texte = 'Configurer OneDrive'; Icone = 0xE753; Action = {
            $FenetreEtape.TopMost = $false
            if ($Choix.Compte) { Open-Sauvegarde $Choix.Compte } else { Start-Connexion }
            Update-OneDrive
        } }
        @{ Texte = 'Je n''ai pas OneDrive'; Icone = 0xE73E; Action = {
            $Choix.Reponse = if ($Choix.Compte) { 'oui' } else { 'non' }
            $FenetreEtape.Close()
        } }
    ) -Contenu {
        param($fenetre, $px, $y)
        $statut = New-Object System.Windows.Forms.Label
        $statut.AutoEllipsis = $true
        $statut.UseMnemonic = $false
        $statut.SetBounds((& $px 12), $y, (& $px 372), (& $px 40))
        $fenetre.Controls.Add($statut)
        $Choix.Statut = $statut
        $Choix.Minuteur = New-Object System.Windows.Forms.Timer
        $Choix.Minuteur.Interval = 1000
        $Choix.Minuteur.Add_Tick({ Update-OneDrive })
        $fenetre.Add_Load({ Update-OneDrive; $Choix.Minuteur.Start() })
        $fenetre.Add_FormClosed({ $Choix.Minuteur.Dispose() })
        return $statut.Bottom + (& $px 12)
    } | Out-Null
    # Fermee par la croix pendant la configuration : le reste de la liste peut continuer, l'etape dira ce qui manque
    if (-not $Choix.Reponse -and $Choix.Etat -ne 'depart') { $Choix.Reponse = 'oui' }
    if ($Choix.Reponse) { Save-Reponse @{ OneDrive = $Choix.Reponse } }
} -Valide {
    param($Reponse)
    return [bool]$Reponse.PSObject.Properties['OneDrive']
} -Action {
    param($Reponse)
    if ($Reponse.OneDrive -eq 'rien') { Exit-Ignoree $(if (Get-RefusOneDrive) { Get-RefusOneDrive } else { 'OneDrive n''etait pas disponible. Relancez l''etape pour le configurer.' }) }
    if ($Reponse.OneDrive -eq 'non') {
        Disable-Demarrage
        # 1re session : Windows installe peut-etre encore OneDrive, qui s'ouvrirait juste apres
        for ($i = 0; $i -lt 60 -and (Get-ProcessusSession 'OneDriveSetup'); $i++) { Start-Sleep -Seconds 1 }
        if ((Get-OneDrive) -and (Get-ProcessusSession 'OneDrive')) {
            Start-Process -FilePath (Get-OneDrive) -ArgumentList '/shutdown'
            for ($i = 0; $i -lt 20 -and (Get-ProcessusSession 'OneDrive'); $i++) { Start-Sleep -Seconds 1 }
            if (Get-ProcessusSession 'OneDrive') { Write-Info 'OneDrive est encore ouvert, il ne s''ouvrira plus a la prochaine session.' }
        }
        # Entree commune a tout le PC : seul un administrateur peut la couper
        foreach ($cle in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run') {
            if ((Get-ItemProperty -LiteralPath $cle -ErrorAction SilentlyContinue).OneDrive) { Exit-Avertissement 'OneDrive demarre pour tous les utilisateurs de ce PC : prevenez l''informatique pour l''arreter.' }
        }
        Write-Succes 'OneDrive ne s''ouvrira plus au demarrage.'
        return
    }
    $compte = Get-CompteOneDrive
    if (-not $compte) { Exit-Avertissement 'La connexion a OneDrive n''est pas terminee. Relancez l''etape pour la finir.' }
    Write-Info "Compte OneDrive : $($compte.Adresse)"
    $dossiers = @(Get-DossiersSauvegardes $compte)
    if ($dossiers -notcontains 'Documents') { Exit-Avertissement 'Le dossier Documents n''est pas sauvegarde par OneDrive. Relancez l''etape, puis cliquez sur Choisir les dossiers.' }
    Write-Succes "Dossiers sauvegardes par OneDrive : $($dossiers -join ', ')"
}

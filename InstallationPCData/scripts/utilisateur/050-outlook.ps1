# Titre       : Outlook
# Questions   : oui
# Si erreur   : continuer
# Delai       : 5
# Nom         : Mail
# Groupe      : Mon travail
# Image       : outlook
# Bouton      : Choisir mon Outlook
# Aide        : Choisissez votre Outlook pour lire vos mails et votre agenda.
#
# Demande a l'utilisateur quel Outlook il veut, le met en place et l'ouvre.
#   pwa       : Outlook du web, dans le navigateur par defaut de l'utilisateur. Edge et Chrome peuvent l'installer comme une application, mais
#               demandent un clic a l'utilisateur : une petite fenetre le guide et se ferme seule des que c'est fait. Firefox ouvre la page.
#   store     : nouvel Outlook de Microsoft, installe pour cet utilisateur, sans droits administrateur.
#   classique : Outlook d'Office, propose seulement s'il est installe.
#   aucun     : pas de mail, l'etape est ignoree.
# Le raccourci sur le Bureau se choisit dans 999-raccourcis.
# Le choix est garde dans la valeur 'Outlook', lue par 070-signature et 999-raccourcis. Ouverture et detection : _commun.ps1.
# Peut etre relancee sans risque, pour changer d'Outlook. Rien n'est desinstalle.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$ProduitStore  = '9NRX63209R7B'   # https://learn.microsoft.com/microsoft-365-apps/outlook/get-started/deployment-new-outlook
$AttenteMaxMin = 10
$Choix         = @{ Outlook = '' }

# --- Outlook web (PWA)
# Installer : ou cliquer dans ce navigateur. Un navigateur absent de cette liste ouvre seulement la page.
$Navigateurs = @{
    'msedge.exe' = @{ Nom = 'Edge'; Installer = 'puis Autres outils, Applications, et "Installer ce site en tant qu''application"' }
    'chrome.exe' = @{ Nom = 'Chrome'; Installer = 'puis "Caster, enregistrer et partager", et "Installer la page en tant qu''appli"' }
}

function Open-PageOutlook {
    $programme = Get-NavigateurParDefaut
    if ($programme -and $Navigateurs[(Split-Path -Leaf $programme)]) { Start-Process -FilePath $programme -ArgumentList "--no-first-run --new-window $AdresseOutlook" }
    else { Start-Process -FilePath $AdresseOutlook }
}

function Install-Pwa {
    $programme = Get-NavigateurParDefaut
    Write-Detail "Navigateur par defaut : $programme"
    if (Open-Outlook 'pwa') { Write-Succes 'Outlook web : deja installe, ouvert.'; return }
    Open-PageOutlook
    $navigateur = if ($programme) { $Navigateurs[(Split-Path -Leaf $programme)] }
    if (-not $navigateur) { Write-Succes 'Outlook web ouvert dans le navigateur par defaut.'; return }
    $nom = $navigateur.Nom
    Write-Info "Page d'Outlook ouverte dans $nom, en attente de l'installation par l'utilisateur."
    $texte = @(
        "Outlook s'est ouvert dans $nom. Il reste a l'installer comme une application :", ''
        '1. Connectez-vous avec votre adresse mail.'
        "2. Si $nom propose d'installer Outlook, acceptez."
        "3. Sinon, ouvrez le menu (trois points) en haut a droite de $nom, $($navigateur.Installer).", ''
        'Cette fenetre se fermera toute seule.'
    ) -join "`r`n"
    Show-FenetreEtape 'Installer Outlook' $texte 0xE715 @(
        @{ Texte = 'Rouvrir la page'; Icone = 0xE72C; Action = { Open-PageOutlook } }
        @{ Texte = 'Plus tard'; Action = { $FenetreEtape.Close() } }
    ) -Contenu {
        param($fenetre, $px, $y)
        $minuteur = New-Object System.Windows.Forms.Timer
        $minuteur.Interval = 2000
        $minuteur.Add_Tick({ if (Find-Pwa) { $this.Stop(); $FenetreEtape.Close() } })
        $minuteur.Start()
        return $y
    } | Out-Null
    if (-not (Find-Pwa)) { Exit-Avertissement 'Outlook web n''est pas encore installe comme application. Relancer cette etape pour le faire.' }
    Write-Succes 'Outlook web installe comme application.'
}

# --- Nouvel Outlook (Store)
function Install-OutlookStore {
    $winget = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe'
    if (-not (Test-Path -LiteralPath $winget)) {   # session toute neuve : pas toujours encore active
        Add-AppxPackage -RegisterByFamilyName -MainPackage Microsoft.DesktopAppInstaller_8wekyb3d8bbwe
        if (-not (Test-Path -LiteralPath $winget)) { throw 'winget est absent de cette session.' }
    }
    Write-Avancement 20 'Installation d''Outlook'
    $arguments = "install --id $ProduitStore --exact --source msstore --accept-source-agreements --accept-package-agreements --disable-interactivity --force"
    Write-Detail "winget $arguments"
    $processus = Start-Process -FilePath $winget -ArgumentList $arguments -WindowStyle Hidden -PassThru
    [void]$processus.Handle   # sans cela, PowerShell perd le code de retour
    if (-not $processus.WaitForExit($AttenteMaxMin * 60000)) {
        try { $processus.Kill() } catch { }
        throw "pas termine apres $AttenteMaxMin minutes."
    }
    Write-Detail "Code winget : 0x$($processus.ExitCode.ToString('X8'))"
    if (-not (Get-PaquetOutlook)) { throw "winget a retourne le code 0x$($processus.ExitCode.ToString('X8'))." }
}

function Open-OutlookStore {
    if (Get-PaquetOutlook) { Write-Info 'Outlook du Store : deja installe.' }
    else {
        try { Install-OutlookStore }
        catch {
            Write-Info "Installation impossible : $($_.Exception.Message)"
            Start-Process -FilePath "ms-windows-store://pdp/?ProductId=$ProduitStore"
            Exit-Avertissement 'Outlook n''a pas pu s''installer tout seul : sa page du Microsoft Store est ouverte, cliquer sur Installer.'
        }
        Write-Succes 'Outlook du Store installe.'
    }
    [void](Open-Outlook 'store')
    Write-Succes 'Outlook du Store ouvert.'
}

Invoke-Etape -Questions {
    $options = @(
        @{ Nom = 'pwa'; Texte = 'Outlook web (conseille)'; Detail = 'Leger, marche avec toutes les boites mail de l''entreprise.' }
        @{ Nom = 'store'; Texte = 'Outlook du Microsoft Store'; Detail = 'Le nouvel Outlook. Il demande une licence avec les applications Office.' }
    )
    if (Find-Programme 'OUTLOOK.EXE') { $options += @{ Nom = 'classique'; Texte = 'Outlook classique'; Detail = 'Celui d''Office, deja installe sur ce PC. Il demande la meme licence.' } }
    $Choix.Options = $options
    Show-FenetreEtape 'Mon Outlook' 'Quel Outlook voulez-vous pour vos mails ?' 0xE715 @(
        @{ Texte = 'Choisir'; Icone = 0xE73E; Action = {
            $Choix.Outlook = ($Choix.Boutons | Where-Object { $_.Checked } | Select-Object -First 1).Tag
            $FenetreEtape.Close()
        } }
        @{ Texte = 'Je n''ai pas de mail'; Action = { $Choix.Outlook = 'aucun'; $FenetreEtape.Close() } }
    ) -Contenu {
        param($fenetre, $px, $y)
        $Choix.Boutons = @()
        foreach ($option in $Choix.Options) {
            $bouton = New-Object System.Windows.Forms.RadioButton
            $bouton.Text = $option.Texte
            $bouton.Tag = $option.Nom
            $bouton.Checked = $Choix.Boutons.Count -eq 0
            $bouton.SetBounds((& $px 12), $y, (& $px 372), (& $px 24))
            $detail = New-Object System.Windows.Forms.Label
            $detail.Text = $option.Detail
            $detail.ForeColor = Get-Couleur 'ignoree'
            $detail.Tag = $bouton
            $detail.Add_Click({ $this.Tag.Checked = $true })
            $detail.SetBounds((& $px 30), $bouton.Bottom, (& $px 354), (& $px 36))
            $fenetre.Controls.AddRange(@($bouton, $detail))
            $Choix.Boutons += $bouton
            $y = $detail.Bottom + (& $px 6)
        }
        return $y + (& $px 4)
    } | Out-Null
    if ($Choix.Outlook) { Save-Reponse @{ Outlook = $Choix.Outlook } }
} -Valide {
    param($Reponse)
    if ($Reponse.Outlook -eq 'classique') { return [bool](Find-Programme 'OUTLOOK.EXE') }
    return @('pwa', 'store', 'aucun') -contains $Reponse.Outlook
} -Action {
    param($Reponse)
    if ($Contexte.Donnees) { Set-Valeur 'Outlook' $Reponse.Outlook }   # 070-signature ouvre le meme Outlook
    switch ($Reponse.Outlook) {
        'aucun' { Exit-Ignoree 'L''utilisateur n''a pas de mail.' }
        'pwa'   { Install-Pwa }
        'store' { Open-OutlookStore }
        'classique' {
            if (-not (Open-Outlook 'classique')) { throw "Outlook classique n'est plus installe sur ce PC." }
            Write-Succes 'Outlook classique ouvert.'
        }
    }
}

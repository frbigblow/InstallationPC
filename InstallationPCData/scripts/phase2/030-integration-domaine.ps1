# Titre       : Integration au domaine
# Si erreur   : arreter
# Delai       : 15
# Questions   : oui
#
# Joint le PC au domaine saisi au lancement, avec le compte administrateur du domaine, puis demande un redemarrage.
# Au debut de la phase, cherche le nom du PC dans l'AD :
#   nom libre            : un menu demande l'OU, avec l'emplacement par defaut de l'AD et les OU de reglages.json, rubrique
#                          Domaine, suivies de leurs sous-OU. Pas de question s'il n'y a qu'un emplacement possible.
#   meme PC              : son objet est repris la ou il est, sans question
#   autre PC, ou inconnu : avertissement rouge, l'informaticien confirme ou rien ne demarre
# Le nom est cherche encore une fois juste avant la jonction : si l'AD a change depuis la question, l'etape s'arrete.
# Ecrit ensuite le numero de serie dans l'AD (attribut serialNumber de l'ordinateur) : 040-hostname reconnaitra ce PC s'il est reinstalle.
# Ne supprime et ne deplace jamais rien dans l'AD. PC deja dans ce domaine : ecrit seulement le numero de serie.
# Doit rester la DERNIERE etape de la phase 2 : apres le redemarrage, ouvrir la session du compte du domaine.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$Choix = @{ Action = ''; OU = '' }   # rempli par la fenetre
$Ui = @{}

# Codes de Windows a expliquer. Les autres sont affiches avec leur message.
$ErreursJonction = @{
    5    = 'Acces refuse : ce compte n''a pas le droit de creer ou de reprendre cet ordinateur dans l''AD.'
    1355 = 'Domaine introuvable. Verifier le reseau et le serveur DNS du PC.'
    2224 = 'Un ordinateur de ce nom existe deja dans une autre OU.'
    2732 = 'Windows refuse de reprendre un ordinateur cree par un compte qui n''est pas administrateur du domaine. Supprimer cet ordinateur dans l''AD s''il ne sert plus, ou changer le nom du PC. Regle : https://support.microsoft.com/help/5020276'
    8557 = 'Ce compte a atteint le nombre de PC qu''il peut joindre au domaine.'
}

function Get-DomaineActuel {
    $pc = Get-CimInstance -ClassName Win32_ComputerSystem
    if ($pc.PartOfDomain) { return [string]$pc.Domain }
    return ''
}

# Un nom programme par 040-hostname doit etre applique avant la jonction
function Assert-NomApplique {
    $noms = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters'
    if ($noms.'NV Hostname' -and $noms.'NV Hostname' -ne $noms.Hostname) { throw "Le PC doit d'abord redemarrer pour prendre le nom $($noms.'NV Hostname')." }
}

# Connexion a l'annuaire. Compte refuse : InstallationPC redemande le mot de passe.
function Open-AnnuaireEtape {
    try { return Open-Annuaire }
    catch [System.UnauthorizedAccessException] {
        Write-Attention $_.Exception.Message
        Exit-Refus 'Domaine'
    }
}

# --- Emplacements proposes : @{ Nom; Chemin; Niveau }
# Emplacement des nouveaux ordinateurs : CN=Computers, sauf si l'administrateur du domaine l'a change
function Get-EmplacementDefaut($Annuaire) {
    $demande = New-Object System.DirectoryServices.Protocols.SearchRequest($Annuaire.Racine, '(objectClass=*)', 'Base', [string[]]@('wellKnownObjects'))
    foreach ($valeur in $Annuaire.Connexion.SendRequest($demande).Entries[0].Attributes['wellKnownObjects'].GetValues([string])) {
        if ($valeur -match '^B:32:AA312825768811D1ADED00C04FD8D5CD:(.+)$') { return $Matches[1] }   # identifiant fixe de cet emplacement
    }
    return "CN=Computers,$($Annuaire.Racine)"
}

# L'OU et toutes ses sous-OU, dans l'ordre de l'arborescence. Rien si elle n'existe pas.
function Get-Arborescence($Annuaire, [string]$Depart) {
    $demande = New-Object System.DirectoryServices.Protocols.SearchRequest($Depart, '(objectCategory=organizationalUnit)', 'Subtree', [string[]]@('ou'))
    $page = New-Object System.DirectoryServices.Protocols.PageResultRequestControl(500)   # l'AD limite chaque reponse a 1000
    [void]$demande.Controls.Add($page)
    $enfants = @{}   # OU parente -> ses sous-OU
    $sommet = $null
    do {
        try { $reponse = $Annuaire.Connexion.SendRequest($demande) }
        catch [System.DirectoryServices.Protocols.DirectoryOperationException] {
            if ($_.Exception.Response.ResultCode -eq 'NoSuchObject') { return }
            throw
        }
        foreach ($entree in $reponse.Entries) {
            $ou = @{ Nom = [string]$entree.Attributes['ou'][0]; Chemin = $entree.DistinguishedName; Niveau = 0 }
            if ($ou.Chemin -eq $Depart) { $sommet = $ou; continue }
            $parent = $ou.Chemin -replace '^(\\.|[^,\\])+,'   # une virgule du nom est ecrite \,
            if (-not $enfants.ContainsKey($parent)) { $enfants[$parent] = @() }
            $enfants[$parent] += $ou
        }
        $page.Cookie = ($reponse.Controls | Where-Object { $_ -is [System.DirectoryServices.Protocols.PageResultResponseControl] }).Cookie
    } while ($page.Cookie.Length)
    if ($sommet) { Expand-Branche $sommet $enfants }
}

function Expand-Branche($Ou, [hashtable]$Enfants) {
    $Ou
    foreach ($enfant in @($Enfants[$Ou.Chemin] | Where-Object { $_ } | Sort-Object { $_.Nom })) {
        $enfant.Niveau = $Ou.Niveau + 1
        Expand-Branche $enfant $Enfants
    }
}

# Remplit $Ui.Emplacements, $Ui.Depart (position choisie au depart) et $Ui.Absentes (OU du JSON introuvables)
function Read-Emplacements($Annuaire) {
    $defaut = Get-EmplacementDefaut $Annuaire
    $liste = @(Get-Arborescence $Annuaire $defaut)   # vide si c'est CN=Computers, qui n'est pas une OU
    if (-not $liste) { $liste = @(@{ Nom = $defaut -replace '^CN=' -replace ',.*'; Chemin = $defaut; Niveau = 0 }) }
    $liste[0].Nom += ' (par defaut)'
    $Ui.Depart = 0
    $Ui.Absentes = @()
    $trouvees = 0
    foreach ($ou in @((Get-Reglage 'Domaine').OU | Where-Object { $_ })) {
        $chemin = ([string]$ou).Trim() -replace '(?<!\\),\s+', ','
        if ($chemin -notmatch '(^|,)\s*DC=') { $chemin += ",$($Annuaire.Racine)" }   # "OU=Ordinateurs" suffit
        try { $branche = @(Get-Arborescence $Annuaire $chemin) }
        catch { Write-Detail "$chemin : $($_.Exception.Message)"; $branche = @() }   # chemin mal ecrit
        if (-not $branche) { $Ui.Absentes += $ou; continue }
        $trouvees++
        $nouvelles = @($branche | Where-Object { $liste.Chemin -notcontains $_.Chemin })   # une OU deja listee par une autre
        if ($nouvelles) { $liste += $nouvelles }
        if ($trouvees -eq 1) { $Ui.Depart = [array]::IndexOf(@($liste.Chemin), $branche[0].Chemin) }   # la premiere du JSON passe avant l'emplacement par defaut
    }
    $Ui.Emplacements = $liste
}

# --- Fenetres
function Show-FenetreOU([string]$Texte) {
    Show-FenetreEtape 'Domaine' $Texte 0xE968 @(
        @{ Texte = 'Valider'; Icone = 0xE8FB; Action = {
            $Choix.OU = $Ui.Emplacements[$Ui.Menu.SelectedIndex].Chemin
            $Choix.Action = 'creer'
            $FenetreEtape.Close()
        } }
    ) -Contenu {
        param($fenetre, $px, $y)
        $Ui.Menu = New-Object System.Windows.Forms.ComboBox
        $Ui.Menu.DropDownStyle = 'DropDownList'
        $Ui.Menu.FlatStyle = 'Flat'
        $Ui.Menu.Font = New-Object System.Drawing.Font('Segoe UI', 11)
        $Ui.Menu.BackColor = Get-Couleur 'Bouton'
        $Ui.Menu.ForeColor = Get-Couleur 'Texte'
        $Ui.Menu.MaxDropDownItems = 20
        $Ui.Menu.SetBounds((& $px 12), $y, (& $px 336), 0)   # hauteur donnee par la police
        foreach ($emplacement in $Ui.Emplacements) { [void]$Ui.Menu.Items.Add(('      ' * $emplacement.Niveau) + $emplacement.Nom) }
        $Ui.Chemin = New-Object System.Windows.Forms.Label
        $Ui.Chemin.ForeColor = Get-Couleur 'ignoree'
        $Ui.Chemin.SetBounds((& $px 12), ($Ui.Menu.Bottom + (& $px 6)), (& $px 336), (& $px 48))
        $Ui.Menu.Add_SelectedIndexChanged({ $Ui.Chemin.Text = $Ui.Emplacements[$this.SelectedIndex].Chemin })
        $Ui.Menu.SelectedIndex = $Ui.Depart
        $fenetre.Controls.AddRange(@($Ui.Menu, $Ui.Chemin))
        $bas = $Ui.Chemin.Bottom + (& $px 8)
        if ($Ui.Absentes) {
            $alerte = New-Object System.Windows.Forms.Label
            $alerte.Text = "Introuvable dans l'AD, voir reglages.json :`r`n$($Ui.Absentes -join "`r`n")"
            $alerte.ForeColor = Get-Couleur 'attention'
            $alerte.MaximumSize = New-Object System.Drawing.Size((& $px 336), 0)
            $alerte.AutoSize = $true
            $alerte.Location = New-Object System.Drawing.Point((& $px 12), $bas)
            $fenetre.Controls.Add($alerte)
            $bas = $alerte.Top + $alerte.PreferredHeight + (& $px 12)
        }
        $fenetre.Add_Shown({
            $this.AcceptButton = $this.Controls['Valider']   # touche Entree
            $this.Activate()
            [void]$Ui.Menu.Focus()
        })
        return $bas
    }
}

# Le nom existe deja, pour un autre PC ou sans pouvoir le savoir
function Show-FenetreReprise([string]$Texte) {
    Show-FenetreEtape 'Domaine' $Texte 0xE968 @(
        @{ Texte = 'Annuler'; Action = { $FenetreEtape.Close() } }
        @{ Texte = 'Reprendre quand meme'; Action = { $Choix.Action = 'reprendre'; $FenetreEtape.Close() } }
    ) -Contenu {
        param($fenetre, $px, $y)
        $fenetre.Controls[0].ForeColor = Get-Couleur 'erreur'
        $fenetre.Add_Shown({
            $this.Activate()
            [void]$this.Controls['Annuler'].Focus()   # Entree ne confirme pas
        })
        return $y
    }
}

# --- Travail
# Windows joint le domaine et met le groupe Admins du domaine dans les administrateurs du PC. $OU vide : objet deja present, garde sa place.
function Join-Domaine($Annuaire, [string]$OU) {
    $compte = Get-Identifiant 'Domaine'
    $parametres = @{
        Name          = "$($Annuaire.Domaine)\$($Annuaire.Controleur)"   # meme controleur que la recherche : les autres ne sont pas encore a jour
        UserName      = $compte.UserName
        Password      = $compte.GetNetworkCredential().Password
        FJoinOptions  = [uint32]3   # 1 : joindre un domaine, 2 : creer l'ordinateur
    }
    if ($OU) { $parametres.AccountOU = $OU }
    # Meme methode de Windows qu'Add-Computer, mais elle donne le code d'erreur
    $code = [int](Get-CimInstance -ClassName Win32_ComputerSystem | Invoke-CimMethod -MethodName JoinDomainOrWorkgroup -Arguments $parametres).ReturnValue
    if ($code -eq 0) { return }
    if ($code -eq 1326 -or $code -eq 86) { Write-Attention 'Mot de passe refuse par le domaine.'; Exit-Refus 'Domaine' }
    $raison = $ErreursJonction[$code]
    if (-not $raison) { $raison = (New-Object System.ComponentModel.Win32Exception($code)).Message }
    Exit-Erreur "Jonction au domaine refusee (code $code). $raison Detail : C:\Windows\debug\netsetup.log"
}

# Numero de serie dans l'AD, a la place de l'ancien. Un echec est un avertissement : le PC est deja dans le domaine.
function Set-SerieDomaine($Annuaire, [string]$Nom) {
    $serie = Get-NumeroSerie
    if (-not $serie) { Write-Info 'Pas de numero de serie sur ce PC : rien a ecrire dans l''AD.'; return }
    try {
        $objet = Find-OrdinateurDomaine $Nom $Annuaire
        if (-not $objet) { throw "ordinateur $Nom introuvable." }
        if ($objet.Series.Count -eq 1 -and $objet.Series[0] -ceq $serie) { Write-Info "Numero de serie deja dans l'AD : $serie"; return }
        $demande = New-Object System.DirectoryServices.Protocols.ModifyRequest($objet.Emplacement, 'Replace', 'serialNumber', [object[]]@($serie))
        [void]$Annuaire.Connexion.SendRequest($demande)
        Write-Succes "Numero de serie ecrit dans l'AD : $serie"
    }
    catch { Write-Attention "Numero de serie pas ecrit dans l'AD : $($_.Exception.Message) A la prochaine reinstallation, ce PC ne sera pas reconnu." }
}

Invoke-Etape -Questions {
    $nom = $env:COMPUTERNAME
    if (Get-DomaineActuel) { Save-Reponse @{ Action = 'aucune'; Nom = $nom; Emplacement = '' }; return }   # le travail verifiera le domaine
    Assert-NomApplique
    $annuaire = Open-AnnuaireEtape
    try {
        $existant = Find-OrdinateurDomaine $nom $annuaire
        if (-not $existant) { Read-Emplacements $annuaire }
    }
    finally { $annuaire.Connexion.Dispose() }

    if ($existant) {
        $identite = Get-Identite $existant
        if ($identite -eq 'meme') {
            Write-Info "$nom existe deja dans l'AD, pour ce meme PC. Il sera repris : $($existant.Emplacement)"
            $Choix.Action = 'reprendre'
        }
        else {
            $texte = "Le nom $nom existe deja dans le domaine $($annuaire.Domaine)"
            $texte += if ($identite -eq 'autre') { ', pour un AUTRE PC.' } else { ', sans pouvoir savoir si c''est ce PC.' }
            $texte += "`r`n`r`nEmplacement : $($existant.Emplacement)"
            if ($existant.Description) { $texte += "`r`nDescription : $($existant.Description)" }
            if ($existant.Connexion) { $texte += "`r`nDerniere connexion : vers le $($existant.Connexion.ToString('dd/MM/yyyy'))" }
            if ($existant.Series) { $texte += "`r`nNumero de serie dans l'AD : $($existant.Series -join ', ')" }
            $texte += "`r`nNumero de serie de ce PC : $(Get-NumeroSerie)"
            $texte += "`r`n`r`nContinuer coupera du domaine le PC qui utilise ce nom. C'est sans risque seulement si c'est ce PC, reinstalle. Sinon, annuler et changer le nom de ce PC."
            Write-Info ($texte -replace '(\r\n)+', ' ')
            Show-FenetreReprise $texte
            if (-not $Choix.Action) { return }
            Write-Info "$nom sera repris, a la demande de l'operateur."
        }
        Save-Reponse @{ Action = 'reprendre'; Nom = $nom; Emplacement = $existant.Emplacement }
        return
    }

    foreach ($ou in $Ui.Absentes) { Write-Info "OU de reglages.json introuvable dans l'AD : $ou" }
    if ($Ui.Emplacements.Count -eq 1 -and -not $Ui.Absentes) { $Choix.OU = $Ui.Emplacements[0].Chemin }   # rien a choisir
    else {
        Write-Info 'En attente du choix de l''OU dans la fenetre.'
        Show-FenetreOU "PC : $nom`r`nDomaine : $($annuaire.Domaine)`r`n`r`nOU ou ranger ce PC :"
        if (-not $Choix.Action) { return }
    }
    Write-Info "Le PC sera range dans $($Choix.OU)"
    Save-Reponse @{ Action = 'creer'; Nom = $nom; Emplacement = $Choix.OU }
} -Valide {
    param($Reponse)
    return $Reponse.Nom -eq $env:COMPUTERNAME -and ($Reponse.Action -ne 'aucune' -or (Get-DomaineActuel))
} -Action {
    param($Reponse)
    $nom = $env:COMPUTERNAME
    $annuaire = Open-AnnuaireEtape
    try {
        $actuel = Get-DomaineActuel
        if ($actuel) {
            if ($actuel -ne $annuaire.Domaine) { Exit-Erreur "Le PC est deja dans un autre domaine : $actuel. Le retirer de ce domaine, redemarrer, puis relancer l'etape." }
            Write-Info "Le PC est deja dans le domaine $actuel."
            Set-SerieDomaine $annuaire $nom
            if ($Reponse.Action -eq 'aucune') { return }
            Exit-Redemarrage 'Redemarrage necessaire pour terminer l''entree dans le domaine.'   # etape coupee juste apres la jonction
        }
        Assert-NomApplique

        # L'AD a pu changer depuis la question
        $existant = Find-OrdinateurDomaine $nom $annuaire
        $prevu = if ($Reponse.Action -eq 'reprendre') { $Reponse.Emplacement } else { '' }
        if ([string]$existant.Emplacement -ne $prevu) {
            Clear-Reponse
            Exit-Erreur "L'ordinateur $nom a change dans l'AD depuis la question. Relancer l'etape pour choisir a nouveau."
        }

        Write-Avancement 20 "Entree dans le domaine $($annuaire.Domaine)"
        Join-Domaine $annuaire $(if (-not $existant) { $Reponse.Emplacement })
        if (-not (Get-DomaineActuel)) { Exit-Erreur 'Windows dit avoir joint le domaine, mais le PC n''en fait pas partie. Detail : C:\Windows\debug\netsetup.log' }
        Write-Succes "$nom est dans le domaine $($annuaire.Domaine)."
        Write-Avancement 80 'Numero de serie'
        Set-SerieDomaine $annuaire $nom
    }
    finally { $annuaire.Connexion.Dispose() }
    Exit-Redemarrage 'Redemarrage necessaire. Ouvrir ensuite la session Windows avec le compte administrateur du domaine.'
}

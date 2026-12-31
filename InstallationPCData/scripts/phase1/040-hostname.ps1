# Titre       : Nom du PC
# Si erreur   : arreter
# Delai       : 0
# Questions   : oui
#
# Au debut de la phase, ouvre une fenetre avec un seul champ : prefixe et suffixe deja ecrits, curseur entre les deux.
# Prefixe et suffixe viennent de reglages.json, rubrique NomPC. Tout le champ reste modifiable.
# Des la validation, cherche le nom dans le domaine. S'il existe, compare avec ce PC :
#   meme PC (reinstallation) : renomme sans rien demander
#   autre PC, impossible de savoir, ou domaine injoignable : avertissement, l'informaticien peut renommer quand meme
# Le PC est renomme plus tard, a son tour dans la phase. Le nom change au redemarrage qui suit. D'ici la, "Garder le nom actuel" annule le changement.
# PC deja dans un domaine : avertissement, rien n'est change.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$Choix = @{ Action = ''; Nom = '' }   # rempli par la fenetre
$Ui = @{}

# Raison du refus d'un nom, ou texte vide s'il est valide
function Get-DefautNom([string]$Nom) {
    if ($Nom.Length -gt 15) { return "Trop long : $($Nom.Length) caracteres, 15 au maximum" }
    if ($Nom -notmatch '^[A-Za-z0-9-]+$') { return 'Lettres sans accent, chiffres et tirets seulement' }
    if ($Nom -match '^-|-$') { return 'Pas de tiret au debut ni a la fin' }
    if ($Nom -match '^[0-9]+$') { return 'Il faut au moins une lettre' }
    return ''
}

# Nom que Windows prendra au prochain redemarrage
function Get-NomProgramme {
    return [string](Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters').'NV Hostname'
}

# Rename-Computer refuse de revenir au nom actuel : l'API de Windows permet aussi d'annuler un changement
function Set-NomPC([string]$Nom) {
    $api = Add-Type -Name Nom -Namespace Ipc -PassThru -MemberDefinition @'
[DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] public static extern bool SetComputerNameExW(int type, string nom);
'@
    if (-not $api::SetComputerNameExW(5, $Nom)) {   # 5 : ComputerNamePhysicalDnsHostname
        $code = [System.Runtime.InteropServices.Marshal]::GetLastWin32Error()
        throw "Renommage refuse par Windows : $((New-Object System.ComponentModel.Win32Exception($code)).Message) (code $code)"
    }
    if ((Get-NomProgramme) -ne $Nom) { throw "Windows n'a pas garde le nom $Nom" }
}

# Controle le nom a chaque frappe
function Update-Etat {
    $nom = $Ui.Nom.Text.Trim()
    $vide = -not $nom -or $nom -eq $Ui.Modele
    $defaut = if ($vide) { 'Taper le nom' } else { Get-DefautNom $nom }
    $Ui.Etat.Text = if ($defaut) { $defaut } else { "$($nom.Length) caracteres sur 15" }
    $Ui.Etat.ForeColor = Get-Couleur $(if ($vide) { 'ignoree' } elseif ($defaut) { 'attention' } else { 'ok' })
    $FenetreEtape.Controls['Renommer'].Enabled = -not $defaut
}

# Cherche le nom dans le domaine. Vrai si on peut renommer : nom libre, meme PC, ou accord de l'informaticien.
function Confirm-Nom([string]$Nom) {
    if (-not (Test-Identifiant 'Domaine')) { Write-Info "Nom $Nom non cherche dans le domaine : aucun compte du domaine saisi (phase 2 sautee)."; return $true }
    $Ui.Etat.Text = 'Recherche du nom dans le domaine...'
    $Ui.Etat.ForeColor = Get-Couleur 'encours'
    $FenetreEtape.UseWaitCursor = $true
    $FenetreEtape.Refresh()
    try {
        $existant = Find-OrdinateurDomaine $Nom
        if (-not $existant) { Write-Info "Le nom $Nom est libre dans le domaine."; return $true }
        $identite = Get-Identite $existant
        if ($identite -eq 'meme') { Write-Info "Le nom $Nom existe deja dans le domaine, pour ce meme PC : $($existant.Emplacement)"; return $true }
        $constat = "Le nom $Nom existe deja dans le domaine"
        if ($identite -eq 'autre') { $constat += ', pour un AUTRE PC' }
        $texte = "$constat.`r`n`r`nEmplacement : $($existant.Emplacement)"
        if ($existant.Description) { $texte += "`r`nDescription : $($existant.Description)" }
        if ($existant.Connexion) { $texte += "`r`nDerniere connexion : vers le $($existant.Connexion.ToString('dd/MM/yyyy'))" }
        if ($existant.Series) { $texte += "`r`nNumero de serie dans le domaine : $($existant.Series -join ', ')" }
        if ($identite -eq 'autre') { $texte += "`r`n`r`nRenommer ce PC risque de couper l'autre du domaine." }
        else { $texte += "`r`n`r`nLe domaine ne permet pas de savoir si c'est ce PC. C'est normal s'il est reinstalle, sinon un autre PC utilise ce nom." }
    }
    catch {
        $constat = "Impossible de verifier le nom $Nom dans le domaine"
        $texte = "$constat.`r`n`r`n$($_.Exception.Message)"
    }
    finally { $FenetreEtape.UseWaitCursor = $false }
    Write-Info ($texte -replace '(\r\n)+', ' ')
    $reponse = [System.Windows.Forms.MessageBox]::Show($FenetreEtape, "$texte`r`n`r`nRenommer quand meme ?", 'Nom du PC', 'YesNo', 'Warning', 'Button2')
    if ($reponse -eq 'Yes') { Write-Info "$constat : renommage confirme."; return $true }
    Update-Etat
    [void]$Ui.Nom.Focus()
    return $false
}

function Show-FenetreNom([string]$Texte, [string]$Prefixe, [string]$Suffixe) {
    $Ui.Modele = $Prefixe + $Suffixe
    $Ui.Curseur = $Prefixe.Length
    Show-FenetreEtape 'Nom du PC' $Texte 0xE977 @(
        @{ Texte = 'Renommer'; Icone = 0xE8AC; Action = {
            $nom = $Ui.Nom.Text.Trim()
            if (Confirm-Nom $nom) { $Choix.Nom = $nom; $Choix.Action = 'renommer'; $FenetreEtape.Close() }
        } }
        @{ Texte = 'Garder le nom actuel'; Action = { $Choix.Action = 'garder'; $FenetreEtape.Close() } }
    ) -Contenu {
        param($fenetre, $px, $y)
        $Ui.Nom = New-Object System.Windows.Forms.TextBox
        $Ui.Nom.Text = $Ui.Modele
        $Ui.Nom.Font = New-Object System.Drawing.Font('Segoe UI', 16)
        $Ui.Nom.BorderStyle = 'FixedSingle'
        $Ui.Nom.BackColor = Get-Couleur 'Panneau'
        $Ui.Nom.ForeColor = Get-Couleur 'Texte'
        $Ui.Nom.SetBounds((& $px 12), $y, (& $px 372), 0)   # hauteur donnee par la police
        $Ui.Nom.Add_TextChanged({ Update-Etat })
        $Ui.Etat = New-Object System.Windows.Forms.Label
        $Ui.Etat.SetBounds((& $px 12), ($Ui.Nom.Bottom + (& $px 6)), (& $px 372), (& $px 20))
        $fenetre.Controls.AddRange(@($Ui.Nom, $Ui.Etat))
        $fenetre.Add_Shown({
            $this.AcceptButton = $this.Controls['Renommer']   # touche Entree
            Update-Etat
            $this.Activate()
            [void]$Ui.Nom.Focus()
            $Ui.Nom.Select($Ui.Curseur, 0)
        })
        return $Ui.Etat.Bottom + (& $px 8)
    }
}

function Test-EnDomaine { return (Get-CimInstance -ClassName Win32_ComputerSystem).PartOfDomain }

Invoke-Etape -Questions {
    if (Test-EnDomaine) { Save-Reponse @{ Action = 'aucune'; Nom = '' }; return }   # le travail le signalera
    $actuel = $env:COMPUTERNAME
    $programme = Get-NomProgramme
    $texte = "Nom actuel : $actuel`r`nNumero de serie : $(Get-NumeroSerie)"
    if ($programme -and $programme -ne $actuel) { $texte += "`r`nDeja programme au prochain redemarrage : $programme" }

    $reglage = Get-Reglage 'NomPC'
    Write-Info "Nom actuel : $actuel. En attente du choix dans la fenetre."
    Show-FenetreNom $texte ([string]$reglage.Prefixe) ([string]$reglage.Suffixe)
    if (-not $Choix.Action) { return }
    Write-Info $(if ($Choix.Action -eq 'renommer') { "Nom choisi : $($Choix.Nom)" } else { 'Nom actuel garde.' })
    Save-Reponse @{ Action = $Choix.Action; Nom = $Choix.Nom }
} -Valide {
    param($Reponse)
    return $Reponse.Action -ne 'aucune' -or (Test-EnDomaine)
} -Action {
    param($Reponse)
    $actuel = $env:COMPUTERNAME
    if (Test-EnDomaine) { Exit-Avertissement "Le PC $actuel est deja dans le domaine $((Get-CimInstance -ClassName Win32_ComputerSystem).Domain) : il n'est pas renomme." }
    $programme = Get-NomProgramme
    $enAttente = $programme -and $programme -ne $actuel
    $nom = [string]$Reponse.Nom
    if ($Reponse.Action -eq 'garder' -or $nom -eq $actuel) {
        if ($enAttente) {
            Set-NomPC $actuel
            Exit-Ignoree "Changement de nom vers $programme annule : le PC garde le nom $actuel."
        }
        Exit-Ignoree "Le PC garde le nom $actuel."
    }
    try { Set-NomPC $nom } catch { Clear-Reponse; throw }   # nom refuse : le redemander a la relance
    Write-Succes "Nom du PC : $actuel devient $nom au prochain redemarrage."
    Exit-Redemarrage 'Redemarrage necessaire pour appliquer le nom.'
}

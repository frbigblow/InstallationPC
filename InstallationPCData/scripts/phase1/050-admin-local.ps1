# Titre       : Compte administrateur local
# Si erreur   : arreter
# Delai       : 0
# Questions   : oui
#
# Active le compte Administrateur integre de Windows et lui met le mot de passe saisi au lancement.
# Ce compte est trouve par son SID (fin -500) : son nom depend de la langue de Windows.
# Au debut de la phase, une fenetre montre une fois le mot de passe. Il n'est JAMAIS ecrit dans la sortie, le journal ou la reponse gardee.
#   Valider  : a son tour dans la phase, l'etape l'applique sans expiration, active le compte, controle, puis redemarre
#   Corriger : rien n'est change, InstallationPC redemande le mot de passe, puis la validation
# S'il est change apres la validation, il est montre une nouvelle fois.
# Le redemarrage ouvre la session de ce compte tout seul, une fois. L'etape 010 de la phase 2 efface ensuite ce reglage.
# Pas d'ouverture automatique si cette session est deja ouverte ou si le PC est deja dans un domaine : la phase 2 est commencee.
# Cette etape doit rester la derniere de la phase 1.
# Mot de passe refuse : erreur bloquante, car la phase 2 se fait dans la session de ce compte.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$Choix = @{ Action = '' }   # rempli par la fenetre
$ConseilMotDePasse = 'Pour en changer : Parametres, Options de preparation, Identifiants. Relancer ensuite l''etape.'

function Get-CompteIntegre { return Get-LocalUser | Where-Object { $_.SID.Value -like 'S-1-5-21-*-500' } }

# Essaie d'ouvrir une session avec le mot de passe. Retourne le code d'erreur de Windows, 0 si tout va bien.
function Test-Connexion([System.Management.Automation.PSCredential]$Identifiant) {
    $api = Add-Type -Name Connexion -Namespace Ipc -PassThru -MemberDefinition @'
[DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool LogonUserW(string compte, string domaine, string motDePasse, int type, int fournisseur, out IntPtr jeton);
[DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr jeton);
public static int Essayer(string compte, string motDePasse) {
    IntPtr jeton;
    if (!LogonUserW(compte, ".", motDePasse, 3, 0, out jeton)) return Marshal.GetLastWin32Error();   // 3 : connexion reseau
    CloseHandle(jeton);
    return 0;
}
'@
    $code = $api::Essayer($Identifiant.UserName, $Identifiant.GetNetworkCredential().Password)
    if ($code -eq 1385) { return 0 }   # mot de passe bon, mais connexion reseau interdite a ce compte par une strategie
    return $code
}

# Un message affiche avant la connexion bloque l'ouverture automatique
function Test-MessageConnexion {
    foreach ($cle in @($CleWinlogon, 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System')) {
        $valeurs = Get-ItemProperty -LiteralPath $cle
        if ("$($valeurs.LegalNoticeCaption)$($valeurs.LegalNoticeText)" -replace '[\s\0]') { return $true }   # un Windows neuf peut contenir un caractere nul
    }
    return $false
}

function Show-FenetreMotDePasse([string]$Texte, [System.Management.Automation.PSCredential]$Identifiant) {
    Show-FenetreEtape 'Administrateur local' $Texte 0xE7EF @(
        @{ Texte = 'Valider'; Icone = 0xE8FB; Action = { $Choix.Action = 'valider'; $FenetreEtape.Close() } }
        @{ Texte = 'Corriger'; Icone = 0xE70F; Action = { $Choix.Action = 'corriger'; $FenetreEtape.Close() } }
    ) -Contenu {
        param($fenetre, $px, $y)
        $motDePasse = $Identifiant.GetNetworkCredential().Password
        $champ = New-Object System.Windows.Forms.TextBox
        $champ.Text = $motDePasse
        $champ.ReadOnly = $true
        $champ.TabStop = $false
        $champ.Font = New-Object System.Drawing.Font('Consolas', 16)   # distingue 0 et O, 1 et l
        $champ.BorderStyle = 'FixedSingle'
        $champ.BackColor = Get-Couleur 'Panneau'
        $champ.ForeColor = Get-Couleur 'Texte'
        $champ.SetBounds((& $px 12), $y, (& $px 372), 0)   # hauteur donnee par la police
        $detail = New-Object System.Windows.Forms.Label
        $detail.Text = "$($motDePasse.Length) caracteres"
        $detail.ForeColor = Get-Couleur 'ignoree'
        if ($motDePasse -ne $motDePasse.Trim()) {
            $detail.Text += ', avec un espace au debut ou a la fin'
            $detail.ForeColor = Get-Couleur 'attention'
        }
        $detail.SetBounds((& $px 12), ($champ.Bottom + (& $px 6)), (& $px 372), (& $px 20))
        $fenetre.Controls.AddRange(@($champ, $detail))
        $fenetre.Add_Shown({ $this.Activate() })
        return $detail.Bottom + (& $px 8)
    }
}

Invoke-Etape -Questions {
    $compte = Get-CompteIntegre
    if (-not $compte) { Exit-Erreur 'Compte Administrateur integre introuvable sur ce PC.' }
    $nom = $compte.Name
    $identifiant = Get-Identifiant 'AdminLocal'

    $texte = "Compte : $nom`r`n"
    if ($compte.Enabled) { $texte += 'Deja actif : son mot de passe actuel sera remplace.' }
    else { $texte += 'Desactive : il sera active.' }
    $texte += "`r`n`r`nMot de passe a appliquer :"
    Write-Info "Compte $nom, $(if ($compte.Enabled) { 'deja actif' } else { 'desactive' }). En attente de la validation dans la fenetre."
    Show-FenetreMotDePasse $texte $identifiant

    if ($Choix.Action -eq 'corriger') {
        Write-Attention "Mot de passe a corriger : le compte $nom n'a pas ete change."
        Exit-Refus 'AdminLocal'
    }
    if ($Choix.Action -ne 'valider') { return }
    Write-Info "Mot de passe du compte $nom valide."
    Save-Reponse @{ Marque = Get-MarqueIdentifiant 'AdminLocal' }
} -Valide {
    param($Reponse)
    return $Reponse.Marque -eq (Get-MarqueIdentifiant 'AdminLocal')
} -Action {
    $compte = Get-CompteIntegre
    if (-not $compte) { Exit-Erreur 'Compte Administrateur integre introuvable sur ce PC.' }
    $nom = $compte.Name
    $identifiant = Get-Identifiant 'AdminLocal'

    # Mot de passe d'abord : s'il est refuse, le compte n'est pas active
    try { Set-LocalUser -SID $compte.SID -Password $identifiant.Password -PasswordNeverExpires $true }
    catch {
        $raison = $_.Exception.Message
        if ($_.Exception.GetType().Name -eq 'InvalidPasswordException') { $raison = 'trop court, trop simple ou deja utilise, selon les strategies du PC.' }   # sans message utile
        Exit-Erreur "Windows a refuse le mot de passe du compte $nom : $raison $ConseilMotDePasse"
    }
    Enable-LocalUser -SID $compte.SID

    if (-not (Get-CompteIntegre).Enabled) { Exit-Erreur "Le compte $nom est toujours desactive." }
    $code = Test-Connexion $identifiant
    if ($code) { Exit-Erreur "Connexion impossible avec le compte $nom : $((New-Object System.ComponentModel.Win32Exception($code)).Message) (code $code)" }
    Write-Succes "Compte $nom active, mot de passe applique et verifie, sans expiration."

    $sessionOuverte = [System.Security.Principal.WindowsIdentity]::GetCurrent().User -eq $compte.SID
    if ($sessionOuverte -or (Get-CimInstance Win32_ComputerSystem).PartOfDomain) {
        Write-Info 'Phase 2 deja commencee ou PC deja dans un domaine : pas d''ouverture automatique de la session.'
        exit 0
    }
    try {
        Enable-ConnexionAuto $identifiant
        Write-Succes "Au prochain demarrage, la session $nom s'ouvrira toute seule, une fois."
        if (Test-MessageConnexion) { Write-Attention "Ce PC affiche un message avant la connexion : l'ouverture automatique risque de ne pas marcher. Taper alors le mot de passe du compte $nom." }
    }
    catch { Write-Attention "Ouverture automatique impossible : $($_.Exception.Message) Apres le redemarrage, ouvrir la session $nom avec son mot de passe." }
    Exit-Redemarrage "Redemarrage necessaire pour ouvrir la session $nom."
}

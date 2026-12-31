# Titre       : Lecteurs reseau
# Questions   : oui
# Si erreur   : continuer
# Delai       : 5
# Nom         : Dossiers partagés
# Groupe      : Mes fichiers
# Image       : lecteurs
# Bouton      : Ajouter mes dossiers
# Aide        : Retrouvez les dossiers de votre service dans l'Explorateur, à chaque ouverture de session.
#
# Partages de reglages.json, rubrique Lecteurs : une liste deroulante, une autre pour la lettre, un bouton Ajouter et le
# tableau des lecteurs reseau de la session. La lettre des reglages n'est qu'une proposition.
# Le bouton "Autre partage..." ajoute un partage absent des reglages, avec son chemin.
# Compte : "session" (compte Windows), "utilisateur" (compte a lui sur le NAS), "commun" (nom de compte dans reglages.json)
# ou "ouvert" (aucun compte).
# L'ajout connecte tout de suite. Le mot de passe est garde par le Gestionnaire d'identification de Windows et n'est ecrit
# nulle part ailleurs : ni dans la reponse, ni dans le journal, ni dans une ligne de commande.
# Windows n'accepte qu'un compte par nom de serveur.
# Peut etre relancee sans risque, pour ajouter ou retirer un lecteur.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$Choix = @{ Fini = $false; Serveurs = @() }
$Lettres = 'DEFGHIJKLMNOPQRSTUVWXYZ'.ToCharArray() | ForEach-Object { [string]$_ }

# Lecteurs regroupes par serveur : @{ Nom; Compte; Utilisateur; Lecteurs = @(@{ Lettre; Nom; Chemin; Serveur }) }
function Get-Serveurs {
    $serveurs = [ordered]@{}
    foreach ($entree in @(Get-Reglage 'Lecteurs' | Where-Object { $_.Chemin })) {
        $chemin = [Environment]::ExpandEnvironmentVariables([string]$entree.Chemin).TrimEnd('\')
        $lettre = ([string]$entree.Lettre).TrimEnd(':').ToUpper()
        $compte = ([string]$entree.Compte).ToLower()
        if (-not $compte) { $compte = 'session' }
        $nom = "Lecteur $($entree.Nom) ($chemin)"
        if ($lettre -and $lettre -notmatch '^[D-Z]$') { throw "$nom : la lettre doit aller de D a Z." }
        if ($chemin -notmatch '^\\\\([^\\]+)\\[^\\]+') { throw "$nom : le chemin doit avoir la forme \\serveur\partage." }
        $serveur = $Matches[1].ToLower()
        if (@('session', 'utilisateur', 'commun', 'ouvert') -notcontains $compte) { throw "$nom : Compte doit etre session, utilisateur, commun ou ouvert." }
        if ($compte -eq 'commun' -and -not $entree.Utilisateur) { throw "$nom : un compte commun demande le champ Utilisateur." }
        $connu = $serveurs[$serveur]
        if (-not $connu) {
            $connu = @{ Nom = $serveur; Compte = $compte; Utilisateur = [string]$entree.Utilisateur; Lecteurs = @() }
            $serveurs[$serveur] = $connu
        } elseif ($connu.Compte -ne $compte -or $connu.Utilisateur -ne [string]$entree.Utilisateur) {
            throw "$nom : Windows n'accepte qu'un compte par serveur, et $serveur en a deja un autre. Ecrivez ce serveur autrement pour ce lecteur, par exemple par son adresse IP."
        }
        if (@($connu.Lecteurs | Where-Object { $_.Chemin -eq $chemin })) { throw "$nom : ce partage est donne deux fois." }
        $connu.Lecteurs += @{ Lettre = $lettre; Proposition = $lettre; Nom = [string]$entree.Nom; Chemin = $chemin; Serveur = $connu }
    }
    return @($serveurs.Values)
}

# Lecteur de ce chemin : celui des reglages, sinon un lecteur "libre", avec le compte deja prevu pour son serveur s'il y en a un
function Get-Lecteur([string]$Chemin, [string]$Lettre) {
    $lecteur = @($Choix.Serveurs | ForEach-Object { $_.Lecteurs } | Where-Object { $_.Chemin -eq $Chemin })[0]
    if ($lecteur) { $lecteur.Lettre = $Lettre; return $lecteur }
    $nom = $Chemin.TrimStart('\').Split('\')[0].ToLower()
    $serveur = @($Choix.Serveurs | Where-Object { $_.Nom -eq $nom })[0]
    if (-not $serveur) { $serveur = @{ Nom = $nom; Compte = 'libre'; Utilisateur = ''; Lecteurs = @() } }
    return @{ Lettre = $Lettre; Nom = $Chemin.Split('\')[-1]; Chemin = $Chemin; Serveur = $serveur; Libre = $true }
}

function Import-ApiReseau {
    if ('Ipc.Reseau' -as [type]) { return }
    Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Security;
namespace Ipc {
    public static class Reseau {
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        struct NETRESOURCE { public int Scope, Type, DisplayType, Usage; public string Local, Remote, Comment, Provider; }
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        struct CREDENTIAL {
            public int Flags, Type; public string TargetName, Comment; public long LastWritten; public int BlobSize; public IntPtr Blob;
            public int Persist, AttributeCount; public IntPtr Attributes; public string TargetAlias, UserName;
        }
        [DllImport("mpr.dll", CharSet = CharSet.Unicode)] static extern int WNetAddConnection2W(ref NETRESOURCE r, IntPtr motDePasse, string compte, int options);
        [DllImport("mpr.dll", CharSet = CharSet.Unicode)] static extern int WNetCancelConnection2W(string nom, int options, bool forcer);
        [DllImport("mpr.dll", CharSet = CharSet.Unicode)] static extern int WNetGetConnectionW(string local, System.Text.StringBuilder distant, ref int taille);
        [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool CredWriteW(ref CREDENTIAL c, int options);
        [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool CredReadW(string cible, int type, int options, out IntPtr c);
        [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool CredDeleteW(string cible, int type, int options);
        [DllImport("advapi32.dll")] static extern void CredFree(IntPtr c);

        // lettre vide : simple connexion au partage. compte vide : compte de la session, ou celui garde par Windows.
        public static int Connecter(string lettre, string chemin, string compte, SecureString motDePasse, bool garder) {
            NETRESOURCE r = new NETRESOURCE();
            r.Type = 1; r.Local = string.IsNullOrEmpty(lettre) ? null : lettre; r.Remote = chemin;
            IntPtr secret = motDePasse == null ? IntPtr.Zero : Marshal.SecureStringToGlobalAllocUnicode(motDePasse);
            try { return WNetAddConnection2W(ref r, secret, string.IsNullOrEmpty(compte) ? null : compte, garder ? 1 : 4); }
            finally { if (secret != IntPtr.Zero) Marshal.ZeroFreeGlobalAllocUnicode(secret); }
        }
        public static int Deconnecter(string lettre) { return WNetCancelConnection2W(lettre, 1, false); }   // 1 : ne plus la reconnecter
        public static string Distant(string lettre) {
            int taille = 1024; System.Text.StringBuilder texte = new System.Text.StringBuilder(taille);
            int code = WNetGetConnectionW(lettre, texte, ref taille);
            return (code == 0 || code == 1201) ? texte.ToString() : "";   // 1201 : connu, pas connecte en ce moment
        }
        public static bool Garde(string serveur) {
            IntPtr c;
            if (!CredReadW(serveur, 2, 0, out c)) return false;
            CredFree(c); return true;
        }
        public static void Oublier(string serveur) { CredDeleteW(serveur, 2, 0); }
        // Mot de passe Windows, garde sur ce PC pour ce serveur
        public static int Garder(string serveur, string compte, SecureString motDePasse) {
            IntPtr secret = Marshal.SecureStringToGlobalAllocUnicode(motDePasse);
            try {
                CREDENTIAL c = new CREDENTIAL();
                c.Type = 2; c.TargetName = serveur; c.UserName = compte; c.Persist = 2; c.Blob = secret; c.BlobSize = motDePasse.Length * 2;
                return CredWriteW(ref c, 0) ? 0 : Marshal.GetLastWin32Error();
            } finally { Marshal.ZeroFreeGlobalAllocUnicode(secret); }
        }
        public static string Message(int code) { return new Win32Exception(code).Message; }
    }
}
'@
}

# Texte pour l'utilisateur
function Get-MessageReseau([int]$Code) {
    switch ($Code) {
        { @(86, 1326) -contains $_ } { return 'nom de compte ou mot de passe refuse.' }
        5    { return 'ce compte n''a pas acces a ce dossier.' }
        { @(53, 67, 1203, 1231) -contains $_ } { return 'serveur ou dossier introuvable.' }
        { @(1330, 1907) -contains $_ } { return 'le mot de passe de ce compte a expire.' }
        { @(1331, 1909) -contains $_ } { return 'ce compte est desactive ou verrouille.' }
        { @(1272, -2146893818) -contains $_ } { return 'Windows bloque les partages ouverts sans compte. Prevenez l''informatique.' }
        2401 { return 'des fichiers de ce lecteur sont ouverts. Fermez-les, puis recommencez.' }
        1219 { return 'ce PC est deja connecte a ce serveur avec un autre compte. Fermez votre session Windows, rouvrez-la, puis recommencez.' }
    }
    return "$([Ipc.Reseau]::Message($Code)) (code $Code)"
}

# Reponse rapide si le serveur est absent : Windows attendrait bien plus longtemps
function Test-Serveur([string]$Nom) {
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $essai = $client.BeginConnect($Nom, 445, $null, $null)
        if (-not $essai.AsyncWaitHandle.WaitOne(4000)) { return $false }
        $client.EndConnect($essai)
        return $true
    } catch { return $false }
    finally { $client.Close() }
}

# Compte complet : sans domaine, un nom seul est un compte du serveur lui-meme
function Get-CompteComplet($Serveur, [string]$Compte, [string]$Domaine) {
    if ($Compte -match '[\\@]') { return $Compte }
    if ($Domaine) { return "$Domaine\$Compte" }
    if ($Serveur.Compte -eq 'session') { return $Compte }
    $nom = $Serveur.Nom
    if ($nom -notmatch '^[\d.]+$') { $nom = $nom.Split('.')[0] }
    return "$nom\$Compte"
}

# Lettre deja connectee a ce partage, meme par une GPO, sinon texte vide
function Find-LettrePartage([string]$Chemin) {
    foreach ($lettre in $Lettres) { if ([Ipc.Reseau]::Distant("${lettre}:") -eq $Chemin) { return $lettre } }
    return ''
}

function Get-LettresLibres {
    $disques = @([System.IO.DriveInfo]::GetDrives() | ForEach-Object { $_.Name.Substring(0, 1) })
    return @($Lettres | Where-Object { $disques -notcontains $_ -and -not [Ipc.Reseau]::Distant("${_}:") })
}

# Raison qui empeche d'utiliser la lettre, sinon texte vide
function Get-RefusLettre($Lecteur) {
    $lettre = "$($Lecteur.Lettre):"
    $actuel = [Ipc.Reseau]::Distant($lettre)
    if ($actuel -and $actuel -ne $Lecteur.Chemin) { return "$lettre est deja un autre lecteur reseau ($actuel)." }
    if (-not $actuel -and (Test-Path -LiteralPath "$lettre\")) { return "$lettre est deja un disque de ce PC." }
    return ''
}

# Connecte la lettre, et la garde pour les prochaines sessions. Sans compte : celui de la session, ou celui garde par Windows.
# Retourne un code de Windows, 0 si tout va bien.
function Connect-Lecteur($Lecteur, [string]$Compte = '', $Secret = $null) {
    $code = [Ipc.Reseau]::Connecter("$($Lecteur.Lettre):", $Lecteur.Chemin, $Compte, $Secret, $true)
    if ($code -eq 0 -and $Lecteur.Nom -and -not $Lecteur.Libre) {   # nom affiche dans l'Explorateur
        Set-Registre "HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\MountPoints2\$($Lecteur.Chemin -replace '\\', '#')" '_LabelFromReg' $Lecteur.Nom
    }
    return $code
}

# Petite fenetre de saisie, devant celle des lecteurs : une ligne d'erreur et deux boutons en bas. $Action : clic sur $Valider
function New-FenetreSaisie([string]$Titre, [int]$Hauteur, [string]$Valider, [scriptblock]$Action) {
    $px = $Choix.Px
    $fenetre = New-Object System.Windows.Forms.Form
    $fenetre.Text = $Titre
    $fenetre.AutoScaleMode = 'None'
    $fenetre.Font = $FenetreEtape.Font
    $fenetre.FormBorderStyle = 'FixedDialog'
    $fenetre.MaximizeBox = $false
    $fenetre.MinimizeBox = $false
    $fenetre.ShowInTaskbar = $false
    $fenetre.StartPosition = 'CenterParent'
    $fenetre.BackColor = Get-Couleur 'Fond'
    $fenetre.ForeColor = Get-Couleur 'Texte'
    $fenetre.Icon = $FenetreEtape.Icon
    $fenetre.ClientSize = New-Object System.Drawing.Size((& $px 400), (& $px $Hauteur))
    $erreur = New-Object System.Windows.Forms.Label
    $erreur.ForeColor = Get-Couleur 'erreur'
    $erreur.SetBounds((& $px 12), (& $px ($Hauteur - 92)), (& $px 376), (& $px 40))
    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = $Valider
    $ok.Add_Click($Action)
    $annuler = New-Object System.Windows.Forms.Button
    $annuler.Text = 'Annuler'
    $annuler.DialogResult = 'Cancel'
    $x = 12
    foreach ($bouton in $ok, $annuler) {
        $bouton.FlatStyle = 'Flat'
        $bouton.BackColor = Get-Couleur 'Bouton'
        $bouton.FlatAppearance.MouseOverBackColor = Get-Couleur 'Survol'
        $bouton.SetBounds((& $px $x), (& $px ($Hauteur - 46)), (& $px 120), (& $px 34))
        $x += 132
    }
    $fenetre.Controls.AddRange(@($erreur, $ok, $annuler))
    $fenetre.AcceptButton = $ok
    $fenetre.CancelButton = $annuler
    return @{ Fenetre = $fenetre; Erreur = $erreur }
}

function Add-Champ($Fenetre, [string]$Texte, $Controle, [int]$Haut, [int]$Largeur = 242) {
    $px = $Choix.Px
    $label = New-Object System.Windows.Forms.Label
    $label.Text = $Texte
    $label.SetBounds((& $px 12), (& $px ($Haut + 3)), (& $px 130), (& $px 20))
    $Controle.BackColor = Get-Couleur 'Bouton'
    $Controle.ForeColor = Get-Couleur 'Texte'
    if ($Controle -is [System.Windows.Forms.TextBox]) { $Controle.BorderStyle = 'FixedSingle' }
    $Controle.SetBounds((& $px 146), (& $px $Haut), (& $px $Largeur), (& $px 23))
    $Fenetre.Controls.AddRange(@($label, $Controle))
}

# Fenetre du compte. Reste ouverte tant que la connexion est refusee. Retourne $true si le lecteur est connecte.
# La case "Utiliser mon utilisateur Microsoft" prend le compte de la session, du domaine ou du PC. $Session : cochee au depart.
function Show-FenetreCompte($Lecteur, [bool]$Session) {
    $px = $Choix.Px
    $serveur = $Lecteur.Serveur
    $saisie = New-FenetreSaisie "Compte pour $($Lecteur.Nom)" 270 'Connecter' {
        $saisie = $Choix.Compte
        $serveur = $saisie.Lecteur.Serveur
        $champ = $saisie.Boites['Mot de passe']
        if ($saisie.Case.Checked) {
            $saisie.Erreur.Text = 'Connexion...'
            $saisie.Fenetre.Refresh()
            try {
                Clear-CompteInutile $serveur   # sinon Windows prendrait le compte garde
                $code = Connect-Lecteur $saisie.Lecteur
                if ($code) { $saisie.Erreur.Text = "Connexion refusee : $(Get-MessageReseau $code)" } else { $saisie.Fenetre.DialogResult = 'OK' }
            } catch { $saisie.Erreur.Text = $_.Exception.Message }
            return
        }
        $login = $saisie.Boites['Login'].Text.Trim()
        if (-not $login -or -not $champ.TextLength) { $saisie.Erreur.Text = 'Tapez le login et le mot de passe.'; return }
        $saisie.Erreur.Text = 'Connexion...'
        $saisie.Fenetre.Refresh()
        $secret = New-Object System.Security.SecureString
        foreach ($caractere in $champ.Text.ToCharArray()) { $secret.AppendChar($caractere) }
        try {
            $compte = Get-CompteComplet $serveur $login $saisie.Boites['Domaine'].Text.Trim()
            $code = Connect-Lecteur $saisie.Lecteur $compte $secret
            if ($code) { $champ.Clear(); [void]$champ.Focus(); $saisie.Erreur.Text = "Connexion refusee : $(Get-MessageReseau $code)"; return }
            $code = [Ipc.Reseau]::Garder($serveur.Nom, $compte, $secret)
            if ($code) { Write-Attention "$($serveur.Nom) : Windows n'a pas garde le mot de passe et le redemandera. $([Ipc.Reseau]::Message($code)) (code $code)" }
            $saisie.Fenetre.DialogResult = 'OK'
        } catch { $saisie.Erreur.Text = $_.Exception.Message }
        finally { $secret.Dispose() }
    }
    $fenetre = $saisie.Fenetre
    $texte = New-Object System.Windows.Forms.Label
    $genre = switch ($serveur.Compte) { 'session' { 'Tapez votre compte Windows' } 'utilisateur' { 'Tapez votre compte sur ce serveur' } 'commun' { 'Tapez le mot de passe du compte commun' } default { 'Cochez la case, ou tapez un compte de ce serveur' } }
    $texte.Text = "$genre.`r`n$($Lecteur.Chemin)"
    $texte.AutoEllipsis = $true
    $texte.SetBounds((& $px 12), (& $px 12), (& $px 376), (& $px 36))
    $fenetre.Controls.Add($texte)
    $case = New-Object System.Windows.Forms.CheckBox
    $case.Text = "Utiliser mon utilisateur Microsoft ($env:USERDOMAIN\$env:USERNAME)"
    $case.AutoEllipsis = $true
    $case.SetBounds((& $px 12), (& $px 52), (& $px 376), (& $px 24))
    $fenetre.Controls.Add($case)
    $boites = @{}
    $haut = 86
    foreach ($nom in 'Login', 'Mot de passe', 'Domaine') {
        $boite = New-Object System.Windows.Forms.TextBox
        Add-Champ $fenetre $(if ($nom -eq 'Domaine') { 'Domaine (facultatif)' } else { $nom }) $boite $haut
        $boites[$nom] = $boite
        $haut += 30
    }
    $boites['Mot de passe'].UseSystemPasswordChar = $true
    if ($serveur.Compte -eq 'commun') {
        $boites['Login'].Text = $serveur.Utilisateur
        $boites['Login'].ReadOnly = $true
        $fenetre.ActiveControl = $boites['Mot de passe']
    }
    $Choix.Compte = @{ Fenetre = $fenetre; Boites = $boites; Erreur = $saisie.Erreur; Lecteur = $Lecteur; Case = $case }
    $case.Add_CheckedChanged({ foreach ($boite in $Choix.Compte.Boites.Values) { $boite.Enabled = -not $this.Checked } })
    $case.Checked = $Session
    try { return $fenetre.ShowDialog($Choix.Parent) -eq 'OK' }
    finally { $boites['Mot de passe'].Clear(); $fenetre.Dispose() }
}

# Aucun lecteur de ce serveur n'est connecte : faire oublier son compte a Windows, pour pouvoir en donner un autre
function Clear-CompteInutile($Serveur) {
    $reste = @($Lettres | Where-Object { [Ipc.Reseau]::Distant("${_}:") -like "\\$($Serveur.Nom)\*" })
    if (-not $reste) { [Ipc.Reseau]::Oublier($Serveur.Nom) }
}

# Ajoute le lecteur choisi. Le compte n'est demande que s'il le faut.
function Add-Lecteur($Lecteur) {
    $serveur = $Lecteur.Serveur
    $refus = Get-RefusLettre $Lecteur
    if ($refus) { throw $refus }
    if (-not (Test-Serveur $serveur.Nom)) { throw "$($serveur.Nom) ne repond pas. Verifiez le reseau, puis recommencez." }
    $domaine = $env:USERDOMAIN -ne $env:COMPUTERNAME   # session d'un compte du domaine : Windows se connecte seul
    $session = $serveur.Compte -ne 'commun'   # case cochee au depart, sauf si un autre compte est prevu
    if ($serveur.Compte -eq 'ouvert' -or [Ipc.Reseau]::Garde($serveur.Nom) -or (@('session', 'libre') -contains $serveur.Compte -and $domaine)) {
        $code = Connect-Lecteur $Lecteur
        if ($code -eq 0) { return }
        if ($serveur.Compte -eq 'ouvert' -or @(5, 86, 1326) -notcontains $code) { throw "$($Lecteur.Nom) : $(Get-MessageReseau $code)" }
        $session = $false   # deja refuse
    }
    [void](Show-FenetreCompte $Lecteur $session)
}

function Remove-Lecteur($Lecteur) {
    $code = [Ipc.Reseau]::Deconnecter("$($Lecteur.Lettre):")
    if ($code -and $code -ne 2250) { throw "$($Lecteur.Nom) : $(Get-MessageReseau $code)" }   # 2250 : deja retire
    Clear-CompteInutile $Lecteur.Serveur
}

# Choisit dans la liste la lettre proposee si elle est libre, sinon la premiere libre a partir de J
function Select-Lettre($Liste, [string]$Proposition) {
    if (-not $Liste.Items.Count) { return }
    $rang = $Liste.Items.IndexOf("${Proposition}:")
    for ($i = 0; $rang -lt 0 -and $i -lt $Liste.Items.Count; $i++) { if ($Liste.Items[$i] -ge 'J:') { $rang = $i } }
    $Liste.SelectedIndex = [math]::Max(0, $rang)   # rien a partir de J : la premiere libre
}

# Ajoute un partage absent des reglages. Reste ouverte tant qu'il n'est pas connecte.
function Show-FenetrePartage {
    $px = $Choix.Px
    $saisie = New-FenetreSaisie 'Autre partage' 210 'Ajouter' {
        $saisie = $Choix.Partage
        $chemin = [Environment]::ExpandEnvironmentVariables($saisie.Chemin.Text.Trim().Trim('"')).Replace('/', '\').TrimEnd('\')
        if ($chemin -notmatch '^\\\\[^\\]+(\\[^\\]+)+$') { $saisie.Erreur.Text = 'Tapez un chemin de la forme \\serveur\partage.'; return }
        $deja = Find-LettrePartage $chemin
        if ($deja) { $saisie.Erreur.Text = "Ce partage est deja connecte, lettre ${deja}:"; return }
        if ($saisie.Lettre.SelectedIndex -lt 0) { $saisie.Erreur.Text = 'Aucune lettre libre sur ce PC.'; return }
        $saisie.Erreur.Text = 'Connexion...'
        $saisie.Fenetre.Refresh()
        try {
            Add-Lecteur (Get-Lecteur $chemin ([string]$saisie.Lettre.SelectedItem).TrimEnd(':'))
            $saisie.Erreur.Text = ''
            if (Find-LettrePartage $chemin) { $saisie.Fenetre.DialogResult = 'OK' }   # sinon : fenetre du compte annulee
        } catch { $saisie.Erreur.Text = $_.Exception.Message }
    }
    $fenetre = $saisie.Fenetre
    $texte = New-Object System.Windows.Forms.Label
    $texte.Text = 'Tapez le chemin du partage. Le compte vient ensuite.'
    $texte.SetBounds((& $px 12), (& $px 12), (& $px 376), (& $px 20))
    $fenetre.Controls.Add($texte)
    $saisie.Chemin = New-Object System.Windows.Forms.TextBox
    Add-Champ $fenetre 'Chemin reseau' $saisie.Chemin 44
    $saisie.Lettre = New-Object System.Windows.Forms.ComboBox
    $saisie.Lettre.DropDownStyle = 'DropDownList'
    $saisie.Lettre.FlatStyle = 'Flat'
    Add-Champ $fenetre 'Lettre' $saisie.Lettre 76 72
    foreach ($lettre in @(Get-LettresLibres)) { [void]$saisie.Lettre.Items.Add("${lettre}:") }
    Select-Lettre $saisie.Lettre
    $fenetre.ActiveControl = $saisie.Chemin
    $Choix.Partage = $saisie
    $Choix.Parent = $fenetre   # la fenetre du compte s'ouvre devant celle-ci
    try { [void]$fenetre.ShowDialog($FenetreEtape) }
    finally { $Choix.Parent = $FenetreEtape; $fenetre.Dispose() }
}

# Listes deroulantes : ce qui reste a ajouter, et les lettres libres. Tableau : tous les lecteurs reseau de la session.
function Update-Lecteurs {
    $Choix.Liste.Items.Clear()
    $Choix.Tableau.Items.Clear()
    $Choix.ListeLettres.Items.Clear()
    foreach ($lettre in @(Get-LettresLibres)) { [void]$Choix.ListeLettres.Items.Add("${lettre}:") }
    $Choix.Restants = @()
    $connectes = @()
    foreach ($lecteur in @($Choix.Serveurs | ForEach-Object { $_.Lecteurs } | Sort-Object { $_.Nom })) {
        $lettre = Find-LettrePartage $lecteur.Chemin
        if ($lettre) { $lecteur.Lettre = $lettre; $connectes += $lecteur; continue }
        $Choix.Restants += $lecteur
        [void]$Choix.Liste.Items.Add("$($lecteur.Nom)  ($($lecteur.Chemin))")
    }
    foreach ($lettre in $Lettres) {   # partages absents des reglages
        $chemin = [Ipc.Reseau]::Distant("${lettre}:")
        if ($chemin -and @($connectes | ForEach-Object { $_.Chemin }) -notcontains $chemin) { $connectes += Get-Lecteur $chemin $lettre }
    }
    foreach ($lecteur in $connectes) {
        $ligne = New-Object System.Windows.Forms.ListViewItem("$($lecteur.Lettre):")
        [void]$ligne.SubItems.Add($lecteur.Nom)
        [void]$ligne.SubItems.Add($lecteur.Chemin)
        $ligne.Tag = $lecteur
        [void]$Choix.Tableau.Items.Add($ligne)
    }
    if ($Choix.Liste.Items.Count) { $Choix.Liste.SelectedIndex = 0 }   # propose aussi la lettre
    $Choix.Ajouter.Enabled = $Choix.Liste.Items.Count -gt 0 -and $Choix.ListeLettres.Items.Count -gt 0
    $Choix.Liste.Enabled = $Choix.ListeLettres.Enabled = $Choix.Ajouter.Enabled
    $Choix.Retirer.Enabled = $false
}

function New-BoutonLecteur([string]$Texte, [scriptblock]$Action) {
    $bouton = New-Object System.Windows.Forms.Button
    $bouton.Text = $Texte
    $bouton.FlatStyle = 'Flat'
    $bouton.BackColor = Get-Couleur 'Bouton'
    $bouton.FlatAppearance.MouseOverBackColor = Get-Couleur 'Survol'
    $bouton.Tag = $Action
    $bouton.Add_Click({
        $FenetreEtape.UseWaitCursor = $true
        [System.Windows.Forms.Application]::DoEvents()
        try { & $this.Tag }
        catch { [void][System.Windows.Forms.MessageBox]::Show($FenetreEtape, $_.Exception.Message, $FenetreEtape.Text, 'OK', 'Warning') }
        finally { $FenetreEtape.UseWaitCursor = $false }
        Update-Lecteurs
    })
    return $bouton
}

Invoke-Etape -Questions {
    $Choix.Serveurs = @(Get-Serveurs)
    $texte = 'Choisissez un partage et sa lettre, puis cliquez sur Ajouter. Windows retiendra vos comptes.'
    if ($Choix.Serveurs.Count -eq 0) { $texte = 'Aucun partage n''est propose sur ce poste. Pour en ajouter un, cliquez sur "Autre partage...".' }
    Import-ApiReseau
    Show-FenetreEtape 'Mes lecteurs reseau' $texte 0xE8CE @(
        @{ Texte = 'Terminer'; Icone = 0xE73E; Action = {
            $Choix.Ajoutes = @($Choix.Tableau.Items | ForEach-Object { @{ Lettre = $_.Tag.Lettre; Chemin = $_.Tag.Chemin } })
            $Choix.Fini = $true
            $FenetreEtape.Close()
        } }
    ) -Contenu {
        param($fenetre, $px, $y)
        $Choix.Px = $px
        $Choix.Parent = $fenetre
        $x = 12
        foreach ($champ in @(@('Liste', 360, 'Partage'), @('ListeLettres', 72, 'Lettre'))) {
            $liste = New-Object System.Windows.Forms.ComboBox
            $Choix[$champ[0]] = $liste
            $liste.AccessibleName = $champ[2]
            $liste.DropDownStyle = 'DropDownList'
            $liste.FlatStyle = 'Flat'
            $liste.BackColor = Get-Couleur 'Bouton'
            $liste.ForeColor = Get-Couleur 'Texte'
            $liste.SetBounds((& $px $x), ($y + (& $px 3)), (& $px $champ[1]), (& $px 24))
            $fenetre.Controls.Add($liste)
            $x += $champ[1] + 8
        }
        $Choix.Liste.DropDownWidth = & $px 560
        $Choix.Liste.Add_SelectedIndexChanged({ if ($this.SelectedIndex -ge 0) { Select-Lettre $Choix.ListeLettres $Choix.Restants[$this.SelectedIndex].Proposition } })
        $ajouter = New-BoutonLecteur 'Ajouter' {
            if ($Choix.Liste.SelectedIndex -lt 0 -or $Choix.ListeLettres.SelectedIndex -lt 0) { return }
            $lecteur = $Choix.Restants[$Choix.Liste.SelectedIndex]
            $lecteur.Lettre = ([string]$Choix.ListeLettres.SelectedItem).TrimEnd(':')
            Add-Lecteur $lecteur
        }
        $Choix.Ajouter = $ajouter
        $ajouter.SetBounds((& $px 464), $y, (& $px 120), (& $px 30))

        $tableau = New-Object System.Windows.Forms.ListView
        $Choix.Tableau = $tableau
        $tableau.View = 'Details'
        $tableau.FullRowSelect = $true
        $tableau.HideSelection = $false
        $tableau.MultiSelect = $false
        $tableau.HeaderStyle = 'Nonclickable'
        $tableau.BorderStyle = 'FixedSingle'
        $tableau.BackColor = Get-Couleur 'Panneau'
        $tableau.ForeColor = Get-Couleur 'Texte'
        $tableau.SetBounds((& $px 12), ($y + (& $px 42)), (& $px 572), (& $px 200))
        foreach ($colonne in @(@('Lettre', 60), @('Nom', 200), @('Partage', 286))) { [void]$tableau.Columns.Add($colonne[0], (& $px $colonne[1])) }
        $tableau.Add_SelectedIndexChanged({ $Choix.Retirer.Enabled = $this.SelectedItems.Count -gt 0 })
        $retirer = New-BoutonLecteur 'Retirer' { if ($Choix.Tableau.SelectedItems.Count) { Remove-Lecteur $Choix.Tableau.SelectedItems[0].Tag } }
        $Choix.Retirer = $retirer
        $retirer.SetBounds((& $px 464), ($tableau.Bottom + (& $px 12)), (& $px 120), (& $px 36))
        $autre = New-BoutonLecteur 'Autre partage...' { Show-FenetrePartage }
        $autre.SetBounds((& $px 332), $retirer.Top, (& $px 120), (& $px 36))
        $fenetre.Controls.AddRange(@($ajouter, $tableau, $autre, $retirer))
        $fenetre.Add_Load({   # plus large que le bouton
            $droite = $this.Right
            $this.ClientSize = New-Object System.Drawing.Size(($Choix.Tableau.Right + $Choix.Tableau.Left), $this.ClientSize.Height)
            $this.Left = $droite - $this.Width
        })
        Update-Lecteurs
        return $tableau.Bottom + (& $px 12)
    } | Out-Null
    if ($Choix.Fini) { Save-Reponse @{ Lecteurs = @($Choix.Ajoutes) } }
} -Valide {
    param($Reponse)
    return [bool]$Reponse.PSObject.Properties['Lecteurs']
} -Action {
    param($Reponse)
    $Choix.Serveurs = @(Get-Serveurs)
    Import-ApiReseau
    # Deja connectes par la fenetre. Reconnecte ceux qui auraient ete perdus depuis.
    $lecteurs = @($Reponse.Lecteurs | Where-Object { $_.Chemin } | ForEach-Object { Get-Lecteur $_.Chemin $_.Lettre })
    if (-not $lecteurs) {
        if ($Choix.Serveurs.Count -eq 0) { Exit-Ignoree 'Aucun lecteur reseau, et aucun dans reglages.json, rubrique Lecteurs.' }
        Write-Info 'Aucun lecteur reseau.'
        return
    }
    foreach ($lecteur in $lecteurs) {
        $texte = "$($lecteur.Lettre): $($lecteur.Nom) ($($lecteur.Chemin))"
        $refus = Get-RefusLettre $lecteur
        if ($refus) { Write-Attention "$texte : $refus"; continue }
        if (-not [Ipc.Reseau]::Distant("$($lecteur.Lettre):")) {
            $code = if (Test-Serveur $lecteur.Serveur.Nom) { Connect-Lecteur $lecteur } else { 53 }
            if ($code) { Write-Attention "$texte : $(Get-MessageReseau $code)"; continue }
        }
        Write-Succes "$texte : connecte"
    }
}

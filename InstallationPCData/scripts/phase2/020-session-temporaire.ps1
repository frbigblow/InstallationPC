# Titre       : Suppression des utilisateurs
# Si erreur   : arreter
# Delai       : 0
# Questions   : oui
#
# Au debut de la phase, une fenetre liste les utilisateurs du PC. Ceux qui restent coches sont supprimes a son tour
# dans la phase : compte, puis profil (dossier de C:\Users et registre). SANS CORBEILLE : leurs fichiers sont perdus.
#   Coches au depart     : session temporaire de la phase 1, autres comptes locaux, profils et dossiers sans compte
#   Vides au depart      : comptes d'un domaine qui ont un profil sur ce PC, dossiers TEMP de Windows
#   Impossibles a cocher : l'administrateur local et le compte de la session en cours
#   Pas dans la liste    : Default, Public, les comptes internes de Windows (Invite, DefaultAccount...) et ses comptes
#                          virtuels (UMFD-0, DWM-1, services, IIS...)
# Ce qui apparait apres la question n'est jamais supprime : seul ce qui a ete montre et coche peut l'etre.
# Peut etre relancee sans risque : la liste montre seulement ce qui reste.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$Ui = @{}
$Choix = @{ Action = ''; Utilisateurs = @() }

# Dossiers crees par Windows pour ses comptes virtuels (polices, affichage, services, IIS), pas pour une personne.
# Exemples : UMFD-0, UMFD-0.Font Driver Host.000, TEMP.Font Driver Host, DWM-1.Window Manager
$DossiersVirtuels = '^(UMFD|DWM)-\d+(\.|$)|\.(Font Driver Host|Window Manager|NT SERVICE|NT AUTHORITY|AUTORITE NT|IIS APPPOOL|NT VIRTUAL MACHINE)(\.\d+)?$'

# --- Liste des utilisateurs : @{ Nom; Genre; Sid; Dossier; Compte; Refus; Coche }
function Get-Utilisateurs {
    $actuel = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $profils = @(Get-CimInstance Win32_UserProfile | Where-Object { -not $_.Special -and $_.SID -match '^S-1-(5-21|12-1)-' })   # personnes : compte local ou du domaine, compte Entra ID
    $comptes = @(Get-LocalUser)
    foreach ($compte in $comptes) {
        $sid = $compte.SID.Value
        $numero = [long]($sid -split '-')[-1]
        if ($numero -lt 1000 -and $numero -ne 500) { continue }   # comptes internes de Windows ; les comptes crees commencent a 1000
        $utilisateur = @{
            Nom = $compte.Name; Genre = 'Compte local'; Sid = $sid; Compte = $true; Refus = ''; Coche = $true
            Dossier = [string]($profils | Where-Object { $_.SID -eq $sid }).LocalPath
        }
        if ($sid -eq $Contexte.SidTemp) { $utilisateur.Genre = 'Session temporaire (phase 1)' }
        if ($numero -eq 500) { $utilisateur.Genre = 'Administrateur local'; $utilisateur.Refus = 'C''est le compte administrateur local du PC.' }
        elseif ($sid -eq $actuel) { $utilisateur.Genre = 'Session en cours'; $utilisateur.Refus = 'C''est le compte de la session en cours.' }
        $utilisateur
    }
    # Profils sans compte local : comptes d'un domaine (pas coches), ou comptes locaux deja supprimes
    $pc = ($comptes | Where-Object { $_.SID.Value -like '*-500' }).SID.AccountDomainSid.Value
    foreach ($profil in ($profils | Where-Object { $comptes.SID.Value -notcontains $_.SID })) {
        $nom = ''
        try { $nom = (New-Object System.Security.Principal.SecurityIdentifier($profil.SID)).Translate([System.Security.Principal.NTAccount]).Value } catch { }   # compte introuvable
        $utilisateur = @{
            Nom = $nom; Genre = 'Compte du domaine'; Sid = $profil.SID; Compte = $false; Refus = ''; Coche = $false
            Dossier = [string]$profil.LocalPath
        }
        if (-not $nom) { $utilisateur.Nom = Split-Path -Leaf $profil.LocalPath }   # domaine injoignable, ou compte supprime
        if ($profil.SID -like "$pc-*") { $utilisateur.Genre = 'Profil sans compte'; $utilisateur.Coche = $true }
        if ($profil.SID -eq $actuel) { $utilisateur.Genre = 'Session en cours'; $utilisateur.Refus = 'C''est le compte de la session en cours.' }
        $utilisateur
    }
    # Dossiers de C:\Users qui ne sont plus a personne
    foreach ($dossier in (Get-ChildItem -LiteralPath (Get-DossierProfils) -Directory -Force)) {
        if ($profils.LocalPath -contains $dossier.FullName -or -not (Test-DossierProfil $dossier.FullName)) { continue }
        if ($dossier.Name -match $DossiersVirtuels) { Write-Detail "Dossier de Windows, pas dans la liste : $($dossier.FullName)"; continue }
        $utilisateur = @{ Nom = $dossier.Name; Genre = 'Dossier sans compte'; Sid = ''; Compte = $false; Refus = ''; Coche = $true; Dossier = $dossier.FullName }
        if ($dossier.Name -match '^TEMP(\.|$)') { $utilisateur.Genre = 'Profil provisoire de Windows'; $utilisateur.Coche = $false }   # ouvert quand un vrai profil ne se charge pas
        $utilisateur
    }
}

# --- Suppression
function Get-DossierProfils {
    return [Environment]::ExpandEnvironmentVariables((Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList').ProfilesDirectory)
}

# Dossier effacable ? Directement dans C:\Users, ni un lien, ni un dossier de Windows, ni celui d'un profil encore enregistre.
function Test-DossierProfil([string]$Dossier) {
    if (-not $Dossier -or -not (Test-Path -LiteralPath $Dossier)) { return $false }
    if ((Split-Path -Parent $Dossier) -ne (Get-DossierProfils)) { return $false }
    if (@('Public', 'Default', 'Default User', 'All Users') -contains (Split-Path -Leaf $Dossier)) { return $false }
    if ((Get-Item -LiteralPath $Dossier -Force).Attributes -band [System.IO.FileAttributes]::ReparsePoint) { return $false }
    return -not (Get-CimInstance Win32_UserProfile | Where-Object { $_.LocalPath -eq $Dossier })
}

function Get-ProcessusCompte([string]$Sid) {
    foreach ($processus in (Get-CimInstance Win32_Process)) {
        $proprietaire = Invoke-CimMethod -InputObject $processus -MethodName GetOwnerSid -ErrorAction SilentlyContinue
        if ($proprietaire -and $proprietaire.Sid -eq $Sid) { $processus }
    }
}

# Ferme les sessions Windows du compte, puis ce qui tourne encore a son nom
function Close-SessionCompte([string]$Sid) {
    $processus = @(Get-ProcessusCompte $Sid)
    if (-not $processus) { return }
    $api = Add-Type -Name Sessions -Namespace Ipc -PassThru -MemberDefinition '[DllImport("wtsapi32.dll", SetLastError = true)] public static extern bool WTSLogoffSession(IntPtr serveur, int session, bool attendre);'
    $actuelle = (Get-Process -Id $PID).SessionId
    foreach ($session in @($processus.SessionId | Where-Object { $_ -ne 0 -and $_ -ne $actuelle } | Sort-Object -Unique)) {   # 0 : services de Windows
        Write-Info "Fermeture de sa session encore ouverte (session $session)."
        if (-not $api::WTSLogoffSession([IntPtr]::Zero, $session, $true)) {
            Write-Detail "Fermeture refusee : code $([System.Runtime.InteropServices.Marshal]::GetLastWin32Error())"
        }
    }
    foreach ($reste in @(Get-ProcessusCompte $Sid)) {
        Write-Detail "Arret de $($reste.Name) ($($reste.ProcessId))"
        Stop-Process -Id $reste.ProcessId -Force -ErrorAction SilentlyContinue
    }
}

# Supprime le profil. Retourne ce qui reste, ou un texte vide.
function Remove-Profil([string]$Sid, [string]$Dossier) {
    if ($Sid) {
        for ($essai = 1; $essai -le 6; $essai++) {   # Windows peut garder le profil ouvert un moment apres la fermeture de la session
            $profil = Get-CimInstance Win32_UserProfile -Filter "SID = '$Sid'"
            if (-not $profil) { break }
            if ($essai -gt 1) { Start-Sleep -Seconds 5 }
            try { $profil | Remove-CimInstance }
            catch { Write-Detail "Essai $essai : $($_.Exception.Message)" }
            if ($essai -ge 2 -and -not $profil.Loaded) { break }
        }
        $profil = Get-CimInstance Win32_UserProfile -Filter "SID = '$Sid'"
        if ($profil.Loaded) { return "profil $Dossier encore utilise par Windows" }
        if ($profil) {   # profil abime, par exemple dossier deja efface a la main : Windows refuse de le supprimer
            Write-Detail 'Profil incomplet : retrait direct du registre'
            Remove-Item -LiteralPath "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$Sid" -Recurse -Force
        }
    }
    if (Test-DossierProfil $Dossier) {
        Write-Detail "Effacement de ce qui reste dans $Dossier"
        & $env:ComSpec /d /c "rd /s /q `"\\?\$Dossier`" >nul 2>&1"   # rd ne suit pas les liens vers d'autres dossiers
        if (Test-Path -LiteralPath $Dossier) { return "dossier $Dossier" }
    }
    return ''
}

# --- Taille des dossiers, calculee en arriere-plan pour ne pas bloquer la fenetre
function Start-Mesure([string[]]$Dossiers) {
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.IO;
using System.Threading;
namespace Ipc {
    public static class Mesure {
        public static readonly ConcurrentDictionary<string, long> Tailles = new ConcurrentDictionary<string, long>();   // completees au fur et a mesure
        public static readonly ConcurrentDictionary<string, bool> Finies = new ConcurrentDictionary<string, bool>();
        static volatile bool arret;
        static Thread travail;

        public static void Demarrer(string[] dossiers) {
            travail = new Thread(delegate() {
                foreach (string dossier in dossiers) {
                    Mesurer(dossier);
                    if (arret) return;
                    Finies[dossier] = true;
                }
            });
            travail.IsBackground = true;
            travail.Start();
        }
        public static void Arreter() { arret = true; if (travail != null) travail.Join(5000); }

        static void Mesurer(string racine) {
            long total = 0;
            Stack<DirectoryInfo> pile = new Stack<DirectoryInfo>();
            pile.Push(new DirectoryInfo(racine));
            while (pile.Count > 0 && !arret) {
                try {
                    foreach (FileSystemInfo element in pile.Pop().EnumerateFileSystemInfos()) {
                        if (arret) break;
                        try {
                            DirectoryInfo dossier = element as DirectoryInfo;
                            if (dossier != null) {
                                if ((dossier.Attributes & FileAttributes.ReparsePoint) == 0) pile.Push(dossier);   // un lien mene ailleurs
                            }
                            else if ((element.Attributes & FileAttributes.Offline) == 0) total += ((FileInfo)element).Length;   // Offline : fichier OneDrive reste en ligne
                        } catch { }
                    }
                } catch { }   // dossier illisible : pas compte
                Tailles[racine] = total;
            }
        }
    }
}
'@
    [Ipc.Mesure]::Demarrer($Dossiers)
}

function Format-Taille([long]$Octets) {
    if ($Octets -ge 1GB) { return '{0:N1} Go' -f ($Octets / 1GB) }
    if ($Octets -ge 1MB) { return '{0:N0} Mo' -f ($Octets / 1MB) }
    return '< 1 Mo'
}

# Affiche les tailles. "..." a la fin : calcul en cours.
function Update-Tailles {
    foreach ($item in $Ui.Liste.Items) {
        $taille = [long]0
        $dossier = $item.Tag.Dossier
        if (-not $item.SubItems[3].Text.EndsWith('...')) { continue }
        $finie = [Ipc.Mesure]::Finies.ContainsKey($dossier)   # lu avant la taille
        if (-not [Ipc.Mesure]::Tailles.TryGetValue($dossier, [ref]$taille)) { continue }
        $texte = (Format-Taille $taille) + $(if (-not $finie) { ' ...' })
        if ($item.SubItems[3].Text -ne $texte) { $item.SubItems[3].Text = $texte }
    }
}

# --- Fenetre
function Show-FenetreUtilisateurs([object[]]$Utilisateurs) {
    $Ui.Utilisateurs = $Utilisateurs
    Show-FenetreEtape 'Utilisateurs' "Utilisateurs a supprimer de ce PC.`r`nLeurs fichiers seront perdus, sans corbeille." 0xE716 @(
        @{ Texte = 'Supprimer'; Icone = 0xE74D; Action = {
            $coches = @($Ui.Liste.CheckedItems | ForEach-Object { $_.Tag })
            if (-not $coches) { throw 'Aucun utilisateur n''est coche.' }
            $Choix.Utilisateurs = $coches
            $Choix.Action = 'supprimer'
            $FenetreEtape.Close()
        } }
        @{ Texte = 'Ne rien supprimer'; Action = { $Choix.Action = 'garder'; $FenetreEtape.Close() } }
    ) -Contenu {
        param($fenetre, $px, $y)
        $liste = New-Object System.Windows.Forms.ListView
        $Ui.Liste = $liste
        $liste.View = 'Details'
        $liste.CheckBoxes = $true
        $liste.FullRowSelect = $true
        $liste.HeaderStyle = 'Nonclickable'
        $liste.BorderStyle = 'FixedSingle'
        $liste.BackColor = Get-Couleur 'Panneau'
        $liste.ForeColor = Get-Couleur 'Texte'
        $liste.SetBounds((& $px 12), $y, (& $px 696), (& $px 230))
        [void]$liste.Columns.Add('Utilisateur', (& $px 200))
        [void]$liste.Columns.Add('Type', (& $px 190))
        [void]$liste.Columns.Add('Dossier', (& $px 200))
        [void]$liste.Columns.Add('Taille', (& $px 80), 'Right')
        foreach ($utilisateur in $Ui.Utilisateurs) {
            $item = New-Object System.Windows.Forms.ListViewItem([string]$utilisateur.Nom)
            [void]$item.SubItems.Add($utilisateur.Genre)
            [void]$item.SubItems.Add($(if ($utilisateur.Dossier) { $utilisateur.Dossier } else { '-' }))
            [void]$item.SubItems.Add($(if ($utilisateur.Dossier -and (Test-Path -LiteralPath $utilisateur.Dossier)) { '...' } else { '-' }))
            $item.Tag = $utilisateur
            $item.Checked = $utilisateur.Coche -and -not $utilisateur.Refus
            if ($utilisateur.Refus) { $item.ForeColor = Get-Couleur 'ignoree' }
            [void]$liste.Items.Add($item)
        }
        $fenetre.Controls.Add($liste)
        # Les comptes proteges en dernier : la session en cours est souvent le plus gros dossier et ferait attendre les autres
        Start-Mesure @($Ui.Utilisateurs | Sort-Object { [bool]$_.Refus } | ForEach-Object { $_.Dossier } | Where-Object { $_ })
        $minuteur = New-Object System.Windows.Forms.Timer
        $minuteur.Interval = 300
        $minuteur.Add_Tick({ Update-Tailles })
        $minuteur.Start()
        $fenetre.Tag = $minuteur
        $fenetre.Add_FormClosed({ $this.Tag.Dispose(); [Ipc.Mesure]::Arreter() })
        $fenetre.Add_Load({   # plus large que les boutons, pour la liste
            $droite = $this.Right
            $this.ClientSize = New-Object System.Drawing.Size(($Ui.Liste.Right + $Ui.Liste.Left), $this.ClientSize.Height)
            $this.Left = $droite - $this.Width
        })
        $fenetre.Add_Shown({
            # Un compte protege ne peut pas etre coche : la case reste vide et un avertissement s'affiche.
            # Controle branche une fois la fenetre affichee : avant, Windows coche et decoche lui-meme les cases.
            $Ui.Liste.Add_ItemCheck({
                $refus = $this.Items[$_.Index].Tag.Refus
                if (-not $refus -or $_.NewValue -ne 'Checked') { return }
                $_.NewValue = 'Unchecked'
                $Ui.Refus = "$($this.Items[$_.Index].Text) ne peut pas etre supprime.`r`n$refus"
                [void]$this.BeginInvoke([System.Windows.Forms.MethodInvoker]{   # apres la fin du clic
                    [void][System.Windows.Forms.MessageBox]::Show($FenetreEtape, $Ui.Refus, $FenetreEtape.Text, 'OK', 'Warning')
                })
            })
            $this.Activate()
            [void]$Ui.Liste.Focus()
        })
        return $liste.Bottom + (& $px 12)
    }
}

# Un utilisateur present est-il celui qui a ete coche ? Meme compte et meme dossier que dans la fenetre.
# Le compte peut manquer si une relance l'a deja supprime ; un dossier ou un compte apparu depuis ne correspond pas.
function Test-MemeUtilisateur($Actuel, $Coche) {
    if ($Actuel.Dossier -and $Actuel.Dossier -ne $Coche.Dossier) { return $false }
    if ($Actuel.Sid) { return $Actuel.Sid -eq $Coche.Sid }
    return [bool]$Actuel.Dossier
}

Invoke-Etape -Questions {
    $utilisateurs = @(Get-Utilisateurs)
    foreach ($utilisateur in $utilisateurs) { Write-Detail "$($utilisateur.Nom) - $($utilisateur.Genre) - $($utilisateur.Dossier)" }
    if (-not ($utilisateurs | Where-Object { -not $_.Refus })) {
        Write-Info 'Aucun utilisateur a supprimer.'
        Save-Reponse @{ Action = 'garder'; Utilisateurs = @() }
        return
    }
    Write-Info 'En attente du choix dans la fenetre.'
    Show-FenetreUtilisateurs $utilisateurs
    if (-not $Choix.Action) { return }
    $coches = @($Choix.Utilisateurs | ForEach-Object { @{ Nom = $_.Nom; Sid = $_.Sid; Dossier = $_.Dossier } })
    if ($coches) { Write-Info "A supprimer plus tard dans la phase : $($coches.Nom -join ', ')" } else { Write-Info 'Aucun utilisateur a supprimer, a la demande de l''operateur.' }
    Save-Reponse @{ Action = $Choix.Action; Utilisateurs = $coches }
} -Action {
    param($Reponse)
    if ($Reponse.Action -ne 'supprimer') { Exit-Ignoree 'Aucun utilisateur a supprimer.' }
    # Relu maintenant : comptes proteges et dossiers ont pu changer depuis la question
    $presents = @(Get-Utilisateurs)
    $aSupprimer = @()
    foreach ($coche in @($Reponse.Utilisateurs)) {
        $trouves = @($presents | Where-Object { Test-MemeUtilisateur $_ $coche })
        if (-not $trouves) { Write-Info "$($coche.Nom) : deja absent, ou change depuis la question. Rien n'est supprime." }
        $aSupprimer += $trouves
    }

    $echecs = @()
    $restes = @()
    $fait = 0
    foreach ($utilisateur in $aSupprimer) {
        $nom = $utilisateur.Nom
        if ($utilisateur.Refus) { Write-Attention "$nom n'est pas supprime. $($utilisateur.Refus)"; continue }
        Write-Avancement ([int](100 * $fait++ / $aSupprimer.Count)) "Suppression de $nom"
        try {
            if ($utilisateur.Sid) { Close-SessionCompte $utilisateur.Sid }
            if ($utilisateur.Compte) {
                Remove-LocalUser -SID $utilisateur.Sid
                if (Get-LocalUser | Where-Object { $_.SID.Value -eq $utilisateur.Sid }) { throw 'le compte existe toujours.' }
            }
            $reste = Remove-Profil $utilisateur.Sid $utilisateur.Dossier
            if ($reste) { $restes += $reste; Write-Attention "$nom : il reste $reste." }
            else { Write-Succes "$nom supprime ($($utilisateur.Genre))." }
        }
        catch { $echecs += $nom; Write-Erreur "$nom : $($_.Exception.Message)" }
    }
    if ($echecs) { Exit-Erreur "Pas supprimes : $($echecs -join ', ')." }
    if ($restes) { Exit-Avertissement 'Redemarrer le PC, puis relancer cette etape pour effacer ce qui reste.' }
}

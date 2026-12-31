# Titre       : Imprimantes
# Questions   : oui
# Si erreur   : continuer
# Delai       : 15
# Nom         : Imprimantes
# Groupe      : Mes fichiers
# Image       : imprimantes
# Bouton      : Choisir mes imprimantes
# Aide        : Choisissez les imprimantes proches de votre bureau. Vous pourrez en ajouter d'autres plus tard.
#
# Serveurs d'impression de reglages.json, rubrique Imprimantes. La liste des imprimantes est lue sur le serveur choisi :
# rien a changer ici quand une imprimante y est ajoutee. Le site est le debut du nom, avant le separateur des reglages.
# La fenetre ne fait que demander. L'installation se fait ensuite, avec le compte de la session.
# Une imprimante deja connectee, par une GPO par exemple, est montree cochee et n'est jamais retiree.
# Le pilote vient du serveur : Windows doit autoriser l'utilisateur a l'installer (GPO Pointer et imprimer), ou l'avoir deja.
# Sans serveur dans les reglages, la fenetre s'ouvre quand meme : imprimante par defaut et acces a l'ancienne fenetre de Windows.
# Peut etre relancee sans risque, pour ajouter une imprimante.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$TousSites = 'Tous les sites'
$SansSite = 'Autres'
$Choix = @{ Fini = $false; Serveurs = @(); Connectees = @(); Remplit = $false; Defaut = '' }

# Serveurs des reglages : @{ Nom; Adresse; Imprimantes } ; Imprimantes vaut $null tant que le serveur n'a pas ete lu
function Get-Serveurs {
    $reglage = Get-Reglage 'Imprimantes'
    if (-not $reglage) { return }
    foreach ($entree in @($reglage.Serveurs | Where-Object { $_.Adresse })) {
        $adresse = ([string]$entree.Adresse).Trim().Trim('\')
        if ($adresse -match '[\\/\s]') { throw "Serveur d'impression $($entree.Nom) : l'adresse doit etre un nom de serveur seul, sans partage." }
        $nom = if ($entree.Nom) { [string]$entree.Nom } else { $adresse }
        @{ Nom = $nom; Adresse = $adresse; Imprimantes = $null }
    }
}

function Get-Separateur {
    $texte = [string](Get-Reglage 'Imprimantes').Separateur
    if ($texte) { return $texte }
    return '-'
}

function Import-ApiImpression {
    if ('Ipc.Impression' -as [type]) { return }
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;
namespace Ipc {
    public class Imprimante { public string Nom, Lieu, Pilote; public bool Partagee; }
    public static class Impression {
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        struct INFO_2 {
            public string Serveur, Nom, Partage, Port, Pilote, Commentaire, Lieu; public IntPtr DevMode; public string Separateur, Processeur, Donnees, Parametres;
            public IntPtr Securite; public int Attributs, Priorite, PrioriteDefaut, Debut, Fin, Etat, Travaux, Vitesse;
        }
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        struct INFO_4 { public string Nom, Serveur; public int Attributs; }
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        struct CONNEXION_1 { public int Options; public string Pilote; }
        [DllImport("winspool.drv", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern bool EnumPrintersW(int genre, string nom, int niveau, IntPtr tampon, int taille, out int besoin, out int nombre);
        [DllImport("winspool.drv", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern bool AddPrinterConnection2W(IntPtr fenetre, string nom, int niveau, ref CONNEXION_1 info);
        [DllImport("winspool.drv", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool SetDefaultPrinterW(string nom);
        [DllImport("winspool.drv", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool GetDefaultPrinterW(StringBuilder nom, ref int taille);

        static List<T> Lire<T>(int genre, string nom, int niveau) {
            IntPtr tampon = IntPtr.Zero; int taille = 0, besoin, nombre;
            try {
                while (!EnumPrintersW(genre, nom, niveau, tampon, taille, out besoin, out nombre)) {
                    int code = Marshal.GetLastWin32Error();
                    if (code != 122 && code != 234) throw new Win32Exception(code);   // tampon trop petit : recommencer avec la bonne taille
                    Marshal.FreeHGlobal(tampon);
                    taille = besoin + 4096; tampon = Marshal.AllocHGlobal(taille);
                }
                List<T> liste = new List<T>();
                for (int i = 0; i < nombre; i++) liste.Add((T)Marshal.PtrToStructure(new IntPtr(tampon.ToInt64() + i * Marshal.SizeOf(typeof(T))), typeof(T)));
                return liste;
            } finally { Marshal.FreeHGlobal(tampon); }
        }
        public static Imprimante[] DuServeur(string serveur) {
            List<Imprimante> liste = new List<Imprimante>();
            foreach (INFO_2 i in Lire<INFO_2>(8, serveur, 2)) {   // 8 : imprimantes de ce serveur
                Imprimante p = new Imprimante();
                p.Nom = i.Nom; p.Lieu = i.Lieu; p.Pilote = i.Pilote; p.Partagee = (i.Attributs & 8) != 0;
                liste.Add(p);
            }
            return liste.ToArray();
        }
        // Imprimantes reseau deja connectees, de la forme \\serveur\nom
        public static string[] Connectees() {
            List<string> noms = new List<string>();
            foreach (INFO_4 i in Lire<INFO_4>(4, null, 4)) noms.Add(i.Nom);   // 4 : connexions
            return noms.ToArray();
        }
        // Retourne un code de Windows, 0 si tout va bien. Windows peut montrer sa propre fenetre pour le pilote.
        public static int Connecter(string chemin) {
            CONNEXION_1 info = new CONNEXION_1();
            return AddPrinterConnection2W(IntPtr.Zero, chemin, 1, ref info) ? 0 : Marshal.GetLastWin32Error();
        }
        public static int ParDefaut(string nom) { return SetDefaultPrinterW(nom) ? 0 : Marshal.GetLastWin32Error(); }
        public static string Defaut() {
            int taille = 1024; StringBuilder nom = new StringBuilder(taille);
            return GetDefaultPrinterW(nom, ref taille) ? nom.ToString() : "";
        }
        public static string Message(int code) { return new Win32Exception(code).Message; }
    }
}
'@
}

# Texte pour l'utilisateur
function Get-MessageImpression([int]$Code) {
    switch ($Code) {
        { @(5, 1223, 1797, 3019) -contains $_ } { return "Windows n'a pas pu installer le pilote de cette imprimante, ou votre compte n'y a pas acces. Prevenez l'informatique." }
        { @(53, 1722, 1726) -contains $_ } { return 'le serveur d''impression ne repond pas.' }
        1326 { return 'le serveur d''impression refuse votre compte Windows.' }
        { @(1801, 3012) -contains $_ } { return 'cette imprimante n''existe plus sur le serveur.' }
    }
    return "$([Ipc.Impression]::Message($Code)) (code $Code)"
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

# Meme texte pour \\serveur\nom et \\serveur.domaine\nom : une GPO n'ecrit pas toujours le serveur comme les reglages
function Get-Cle([string]$Chemin) {
    $morceaux = $Chemin.TrimStart('\').Split([char[]]'\', 2)
    $serveur = $morceaux[0]
    if ($serveur -notmatch '^[\d.]+$') { $serveur = $serveur.Split('.')[0] }
    return "$serveur\$($morceaux[1])".ToLower()
}

# Chemin deja connecte pour cette imprimante, sinon texte vide
function Find-Connexion([string]$Chemin) {
    $cle = Get-Cle $Chemin
    return [string](@($Choix.Connectees | Where-Object { (Get-Cle $_) -eq $cle })[0])
}

# Lit une seule fois les imprimantes partagees du serveur : @{ Nom; Site; Lieu; Chemin; Presente; Coche }
function Read-Serveur($Serveur) {
    if ($null -ne $Serveur.Imprimantes) { return }
    if (-not (Test-Serveur $Serveur.Adresse)) { throw "$($Serveur.Nom) ne repond pas. Verifiez le reseau, puis cliquez sur Actualiser." }
    try { $lues = [Ipc.Impression]::DuServeur("\\$($Serveur.Adresse)") }
    catch {
        $erreur = $_.Exception.GetBaseException()
        $texte = if ($erreur -is [System.ComponentModel.Win32Exception]) {
            if (@(5, 1326) -contains $erreur.NativeErrorCode) { 'le serveur d''impression refuse votre compte Windows.' } else { Get-MessageImpression $erreur.NativeErrorCode }
        } else { $erreur.Message }
        throw "$($Serveur.Nom) : $texte"
    }
    $separateur = Get-Separateur
    $Serveur.Imprimantes = @(foreach ($lue in @($lues | Where-Object { $_.Partagee })) {
        $nom = $lue.Nom -replace '^\\\\[^\\]+\\', ''
        $position = $nom.IndexOf($separateur)
        $site = if ($position -gt 0) { $nom.Substring(0, $position).Trim() } else { '' }
        $chemin = "\\$($Serveur.Adresse)\$nom"
        $presente = Find-Connexion $chemin
        @{ Nom = $nom; Site = $(if ($site) { $site } else { $SansSite }); Lieu = [string]$lue.Lieu; Chemin = $(if ($presente) { $presente } else { $chemin }); Presente = [bool]$presente; Coche = [bool]$presente }
    })
}

function Get-ServeurChoisi {
    if ($Choix.ListeServeurs.SelectedIndex -lt 0) { return $null }
    return $Choix.Serveurs[$Choix.ListeServeurs.SelectedIndex]
}

# Tableau : imprimantes du serveur et du site choisis
function Update-Tableau {
    $serveur = Get-ServeurChoisi
    $site = [string]$Choix.ListeSites.SelectedItem
    $Choix.Remplit = $true
    $Choix.Tableau.BeginUpdate()
    $Choix.Tableau.Items.Clear()
    if ($serveur) {
        foreach ($imprimante in @($serveur.Imprimantes | Where-Object { $_ -and ($site -eq $TousSites -or $_.Site -eq $site) } | Sort-Object { $_.Nom })) {
            $ligne = New-Object System.Windows.Forms.ListViewItem([string]$imprimante.Nom)
            [void]$ligne.SubItems.Add($imprimante.Lieu)
            [void]$ligne.SubItems.Add($(if ($imprimante.Presente) { 'Deja installee' } else { '' }))
            if ($imprimante.Presente) { $ligne.ForeColor = Get-Couleur 'ignoree' }
            $ligne.Tag = $imprimante
            $ligne.Checked = $imprimante.Coche
            [void]$Choix.Tableau.Items.Add($ligne)
        }
    }
    $Choix.Tableau.EndUpdate()
    $Choix.Remplit = $false
}

# Liste de l'imprimante par defaut : l'actuelle, celles deja connectees et celles cochees, tous serveurs confondus
function Update-Defaut {
    $Choix.Remplit = $true
    $Choix.Candidates = @('')
    $Choix.ListeDefaut.Items.Clear()
    $actuelle = [Ipc.Impression]::Defaut() -replace '^\\\\[^\\]+\\', ''
    [void]$Choix.ListeDefaut.Items.Add($(if ($actuelle) { "Ne pas changer ($actuelle)" } else { 'Ne pas changer' }))
    $chemins = @($Choix.Connectees) + @($Choix.Serveurs | ForEach-Object { $_.Imprimantes } | Where-Object { $_ -and $_.Coche -and -not $_.Presente } | ForEach-Object { $_.Chemin })
    foreach ($chemin in @($chemins | Where-Object { $_ } | Sort-Object { $_ -replace '^\\\\[^\\]+\\', '' })) {
        $Choix.Candidates += $chemin
        [void]$Choix.ListeDefaut.Items.Add(($chemin -replace '^\\\\[^\\]+\\', ''))
    }
    $rang = [math]::Max(0, [array]::IndexOf($Choix.Candidates, $Choix.Defaut))   # decochee depuis : ne pas changer
    $Choix.Defaut = $Choix.Candidates[$rang]
    $Choix.ListeDefaut.SelectedIndex = $rang
    $Choix.Remplit = $false
}

# Lit le serveur choisi, puis remplit les sites et le tableau. Une erreur est affichee sous le tableau.
function Update-Serveur {
    $serveur = Get-ServeurChoisi
    if (-not $serveur) { return }
    $Choix.Etat.ForeColor = Get-Couleur 'Texte'
    $Choix.Etat.Text = 'Lecture de la liste...'
    $FenetreEtape.UseWaitCursor = $true
    $FenetreEtape.Refresh()
    $Choix.Remplit = $true
    $Choix.ListeSites.Items.Clear()
    try {
        Read-Serveur $serveur
        [void]$Choix.ListeSites.Items.Add($TousSites)
        $sites = @($serveur.Imprimantes | ForEach-Object { $_.Site } | Sort-Object -Unique)
        foreach ($site in @($sites | Where-Object { $_ -ne $SansSite }) + @($sites | Where-Object { $_ -eq $SansSite })) { [void]$Choix.ListeSites.Items.Add($site) }
        $Choix.ListeSites.SelectedIndex = 0
        $Choix.Etat.Text = if ($serveur.Imprimantes.Count) { 'Choisissez votre site, puis cochez vos imprimantes.' } else { 'Aucune imprimante partagee sur ce serveur.' }
    } catch {
        $Choix.Etat.ForeColor = Get-Couleur 'erreur'
        $Choix.Etat.Text = $_.Exception.Message
    } finally { $FenetreEtape.UseWaitCursor = $false; $Choix.Remplit = $false }
    Update-Tableau
}

# Ancienne fenetre "Peripheriques et imprimantes", presente dans Windows 10 et 11. L'identifiant evite les Parametres de Windows 11.
function Open-Peripheriques {
    $FenetreEtape.TopMost = $false   # sinon elle s'ouvrirait derriere
    Start-Process -FilePath (Join-Path $env:windir 'explorer.exe') -ArgumentList 'shell:::{A8A91A66-3A7D-4424-8D24-04E180695C7A}'
}

function New-Bouton([string]$Texte) {
    $bouton = New-Object System.Windows.Forms.Button
    $bouton.Text = $Texte
    $bouton.FlatStyle = 'Flat'
    $bouton.BackColor = Get-Couleur 'Bouton'
    $bouton.FlatAppearance.MouseOverBackColor = Get-Couleur 'Survol'
    return $bouton
}

function New-ListeDeroulante([string]$Nom) {
    $liste = New-Object System.Windows.Forms.ComboBox
    $liste.AccessibleName = $Nom
    $liste.DropDownStyle = 'DropDownList'
    $liste.FlatStyle = 'Flat'
    $liste.BackColor = Get-Couleur 'Bouton'
    $liste.ForeColor = Get-Couleur 'Texte'
    return $liste
}

function New-Texte([string]$Texte) {
    $label = New-Object System.Windows.Forms.Label
    $label.Text = $Texte
    $label.AutoEllipsis = $true
    return $label
}

Invoke-Etape -Questions {
    $Choix.Serveurs = @(Get-Serveurs)
    Import-ApiImpression
    $Choix.Connectees = @([Ipc.Impression]::Connectees())
    Show-FenetreEtape 'Mes imprimantes' 'Cochez les imprimantes a installer. Celles deja installees restent en place.' 0xE749 @(
        @{ Texte = 'Terminer'; Icone = 0xE73E; Action = { $Choix.Fini = $true; $FenetreEtape.Close() } }
    ) -Contenu {
        param($fenetre, $px, $y)
        $x = 12
        foreach ($champ in @(@('ListeServeurs', 'Serveur', 270), @('ListeSites', 'Site', 170))) {
            $titre = New-Texte $champ[1]
            $titre.SetBounds((& $px $x), $y, (& $px $champ[2]), (& $px 18))
            $liste = New-ListeDeroulante $champ[1]
            $Choix[$champ[0]] = $liste
            $liste.SetBounds((& $px $x), ($y + (& $px 20)), (& $px $champ[2]), (& $px 24))
            $fenetre.Controls.AddRange(@($titre, $liste))
            $x += $champ[2] + 12
        }
        foreach ($serveur in $Choix.Serveurs) { [void]$Choix.ListeServeurs.Items.Add($serveur.Nom) }
        $actualiser = New-Bouton 'Actualiser'
        $actualiser.SetBounds((& $px 476), ($y + (& $px 17)), (& $px 120), (& $px 30))

        $tableau = New-Object System.Windows.Forms.ListView
        $Choix.Tableau = $tableau
        $tableau.View = 'Details'
        $tableau.CheckBoxes = $true
        $tableau.FullRowSelect = $true
        $tableau.HeaderStyle = 'Nonclickable'
        $tableau.BorderStyle = 'FixedSingle'
        $tableau.BackColor = Get-Couleur 'Panneau'
        $tableau.ForeColor = Get-Couleur 'Texte'
        $tableau.SetBounds((& $px 12), ($y + (& $px 56)), (& $px 584), (& $px 260))
        foreach ($colonne in @(@('Nom', 300), @('Emplacement', 150), @('Etat', 106))) { [void]$tableau.Columns.Add($colonne[0], (& $px $colonne[1])) }
        $etat = New-Texte 'Choisissez un serveur.'
        if (-not $Choix.Serveurs) {
            $Choix.ListeServeurs.Enabled = $false
            $Choix.ListeSites.Enabled = $false
            $etat.Text = "Aucun serveur d'impression n'est propose sur ce poste. S'il vous manque une imprimante, prevenez votre service informatique."
        }
        $Choix.Etat = $etat
        $etat.SetBounds((& $px 12), ($tableau.Bottom + (& $px 6)), (& $px 584), (& $px 36))
        $titre = New-Texte 'Imprimante par defaut'
        $titre.SetBounds((& $px 12), ($etat.Bottom + (& $px 5)), (& $px 140), (& $px 20))
        $Choix.ListeDefaut = New-ListeDeroulante 'Imprimante par defaut'
        $Choix.ListeDefaut.SetBounds((& $px 156), ($etat.Bottom + (& $px 2)), (& $px 440), (& $px 24))
        $bas = $Choix.ListeDefaut.Bottom + (& $px 14)
        $peripheriques = New-Bouton 'Peripheriques et imprimantes'
        $peripheriques.Image = New-ImageIcone 0xE772 (& $px 20)
        $peripheriques.TextImageRelation = 'ImageBeforeText'
        $peripheriques.SetBounds((& $px 366), $bas, (& $px 230), (& $px 36))   # a droite de Terminer
        $peripheriques.Add_Click({
            try { Open-Peripheriques }
            catch { [void][System.Windows.Forms.MessageBox]::Show($FenetreEtape, $_.Exception.Message, $FenetreEtape.Text, 'OK', 'Warning') }
        })
        $fenetre.Controls.AddRange(@($actualiser, $tableau, $etat, $titre, $Choix.ListeDefaut, $peripheriques))

        $Choix.ListeServeurs.Add_SelectedIndexChanged({ Update-Serveur })
        $Choix.ListeSites.Add_SelectedIndexChanged({ if (-not $Choix.Remplit) { Update-Tableau } })
        $Choix.ListeDefaut.Add_SelectedIndexChanged({ if (-not $Choix.Remplit) { $Choix.Defaut = $Choix.Candidates[$this.SelectedIndex] } })
        $actualiser.Add_Click({   # relit ce PC et le serveur, en gardant les cases cochees
            $Choix.Connectees = @([Ipc.Impression]::Connectees())
            $serveur = Get-ServeurChoisi
            if (-not $serveur) { Update-Defaut; return }
            $cochees = @($serveur.Imprimantes | Where-Object { $_ -and $_.Coche } | ForEach-Object { $_.Chemin })
            $serveur.Imprimantes = $null
            Update-Serveur
            foreach ($imprimante in @($serveur.Imprimantes | Where-Object { $_ -and $cochees -contains $_.Chemin })) { $imprimante.Coche = $true }
            Update-Tableau
            Update-Defaut
        })
        $fenetre.Add_Load({   # plus large que le bouton
            $droite = $this.Right
            $this.ClientSize = New-Object System.Drawing.Size(($Choix.Tableau.Right + $Choix.Tableau.Left), $this.ClientSize.Height)
            $this.Left = $droite - $this.Width
        })
        $fenetre.Add_Shown({
            # Branche une fois la fenetre affichee : avant, Windows coche et decoche lui-meme les cases
            $Choix.Tableau.Add_ItemCheck({ if (-not $Choix.Remplit -and $this.Items[$_.Index].Tag.Presente) { $_.NewValue = 'Checked' } })
            $Choix.Tableau.Add_ItemChecked({ if (-not $Choix.Remplit) { $_.Item.Tag.Coche = $_.Item.Checked; Update-Defaut } })
            $this.Activate()
            Update-Defaut
            if ($Choix.Serveurs.Count -eq 1) { $Choix.ListeServeurs.SelectedIndex = 0 }   # rien a choisir
        })
        return $bas
    } | Out-Null
    if ($Choix.Fini) {
        $nouvelles = @($Choix.Serveurs | ForEach-Object { $_.Imprimantes } | Where-Object { $_ -and $_.Coche -and -not $_.Presente } | ForEach-Object { $_.Chemin })
        Save-Reponse @{ Imprimantes = $nouvelles; Defaut = [string]$Choix.Defaut }
    }
} -Valide {
    param($Reponse)
    return [bool]$Reponse.PSObject.Properties['Imprimantes']
} -Action {
    param($Reponse)
    if (-not $Reponse.Defaut -and @(Get-Serveurs).Count -eq 0) { Exit-Ignoree 'Aucun serveur dans reglages.json, rubrique Imprimantes.' }
    Import-ApiImpression
    $Choix.Connectees = @([Ipc.Impression]::Connectees())
    $chemins = @($Reponse.Imprimantes | Where-Object { $_ })
    if (-not $chemins) { Write-Info 'Aucune imprimante a installer.' }
    $repond = @{}
    for ($i = 0; $i -lt $chemins.Count; $i++) {
        $chemin = $chemins[$i]
        Write-Avancement ([int](100 * $i / $chemins.Count)) "Installation de $chemin"
        if (Find-Connexion $chemin) { Write-Succes "$chemin : deja installee"; continue }
        $serveur = $chemin.TrimStart('\').Split('\')[0]
        if (-not $repond.ContainsKey($serveur)) { $repond[$serveur] = Test-Serveur $serveur }
        $code = if ($repond[$serveur]) { [Ipc.Impression]::Connecter($chemin) } else { 53 }
        if ($code) { Write-Detail "$chemin : code $code"; Write-Attention "$chemin : $(Get-MessageImpression $code)"; continue }
        Write-Succes "$chemin : installee"
    }
    if (-not $Reponse.Defaut) { return }
    $Choix.Connectees = @([Ipc.Impression]::Connectees())
    $defaut = Find-Connexion $Reponse.Defaut
    if (-not $defaut) { Write-Attention "$($Reponse.Defaut) n'est pas installee : l'imprimante par defaut ne change pas."; return }
    # Sinon Windows prend pour defaut la derniere imprimante utilisee
    Set-Registre 'HKEY_CURRENT_USER\Software\Microsoft\Windows NT\CurrentVersion\Windows' 'LegacyDefaultPrinterMode' 1
    $code = [Ipc.Impression]::ParDefaut($defaut)
    if ($code) { Write-Attention "Imprimante par defaut : $(Get-MessageImpression $code)" } else { Write-Succes "Imprimante par defaut : $defaut" }
}

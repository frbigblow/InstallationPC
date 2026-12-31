# Titre       : Applications par defaut
# Questions   : oui
# Si erreur   : continuer
# Delai       : 5
# Nom         : Applis par défaut
# Groupe      : Mon écran
# Image       : applis
# Bouton      : Voir mes applications
# Aide        : Choisissez ce qui ouvre vos PDF, vos liens, vos photos et vos vidéos.
#
# Une liste deroulante par categorie, avec les applications installees qui savent ouvrir ce type, celles de Windows comprises.
# Choisir une application ouvre sa page dans les Parametres de Windows, ou l'utilisateur confirme. La fenetre relit ensuite le resultat.
# Windows interdit aux scripts de changer ces choix a la place de l'utilisateur : l'etape ne modifie donc rien elle-meme.
# Conseillees : celles choisies en phase 4 (030-applis-par-defaut), sinon la premiere installee de la liste ci-dessous.
# https://learn.microsoft.com/windows/apps/develop/launch/launch-default-apps-settings

. (Join-Path $PSScriptRoot '..\_commun.ps1')

# Type : celui qui represente la categorie. Applis : dans l'ordre de preference, nom dans RegisteredApplications ou dossier du paquet (Store).
$Categories = @(
    @{ Nom = 'Navigateur'; Type = 'https'; Aide = 'le navigateur'; Applis = '^Google Chrome$', '^Microsoft Edge$', '^Firefox-' }
    @{ Nom = 'PDF'; Type = '.pdf'; Aide = ''; Applis = '^Foxit (PDF )?Reader$', '^(Adobe )?Acrobat', '^Microsoft Edge$', '^Google Chrome$', '^Firefox-' }
    @{ Nom = 'Mail'; Type = 'mailto'; Aide = 'le mail'; Applis = , '^Outlook\.Application\.\d+$' }
    @{ Nom = 'Video'; Type = '.mp4'; Aide = 'la video'; Applis = , '^VLC$' }
    @{ Nom = 'Musique'; Type = '.mp3'; Aide = 'la musique'; Applis = , '^VLC$' }
    @{ Nom = 'Images'; Type = '.jpg'; Aide = 'les photos'; Applis = , '\\Packages\\Microsoft\.Windows\.Photos_' }
)

$Ui = @{ Fini = $false; Lignes = @() }
$Windows = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
$Build = [int]$Windows.CurrentBuild
$Windows11 = $Build -ge 22000
# Lien direct vers la page d'une application : Windows 11 a partir des mises a jour d'avril 2023
$LienDirect = $Build -ge 22631 -or ($Build -eq 22621 -and $Windows.UBR -ge 1555) -or ($Build -eq 22000 -and $Windows.UBR -ge 1817)
$Strategie = [string][Microsoft.Win32.Registry]::GetValue('HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\System', 'DefaultAssociationsConfiguration', '')

function Import-ApiAssociations {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
namespace Ipc {
    public static class Associations {
        [DllImport("shlwapi.dll", CharSet = CharSet.Unicode)]
        static extern int AssocQueryStringW(uint options, uint info, string type, string extra, StringBuilder texte, ref uint taille);
        static string Lire(uint info, string type) {
            uint taille = 1024;
            StringBuilder texte = new StringBuilder((int)taille);
            uint options = type.IndexOf('.') < 0 ? 0x1000u : 0u;   // 0x1000 : lien (https), et non fichier
            return AssocQueryStringW(options, info, type, null, texte, ref taille) == 0 ? texte.ToString() : "";
        }
        public static string ProgId(string type) { return Lire(20, type); }
        // Type de fichier, lien ou ProgId. Vide si Windows n'a rien de mieux que sa fenetre "Choisir une application".
        public static string Appli(string type) {
            return Lire(2, type).EndsWith("\\OpenWith.exe", StringComparison.OrdinalIgnoreCase) ? "" : Lire(4, type);
        }
    }
}
'@
}

# Ce que les applications installees declarent savoir ouvrir, pour les types ci-dessus
# Registre lu directement, et non par Get-Item : cent fois plus rapide, et Windows garde souvent ici des dizaines d'anciennes versions.
function Get-Declarations {
    foreach ($ruche in 'HKLM:', 'HKCU:') {   # HKCU : applications du Store, ou installees pour cet utilisateur
        $racine = if ($ruche -eq 'HKLM:') { [Microsoft.Win32.Registry]::LocalMachine } else { [Microsoft.Win32.Registry]::CurrentUser }
        $liste = $racine.OpenSubKey('SOFTWARE\RegisteredApplications')
        if (-not $liste) { continue }
        foreach ($nom in $liste.GetValueNames()) {
            $chemin = ([string]$liste.GetValue($nom)).Trim('\')
            if (-not $chemin) { continue }
            foreach ($genre in 'FileAssociations', 'URLAssociations') {
                foreach ($dossier in $chemin, ($chemin -replace '^SOFTWARE\\', 'SOFTWARE\WOW6432Node\')) {   # le second : application 32 bits
                    try { $cle = $racine.OpenSubKey("$dossier\$genre") } catch { $cle = $null }   # acces refuse
                    if (-not $cle) { continue }
                    foreach ($categorie in $Categories) {
                        if (($categorie.Type[0] -eq '.') -ne ($genre -eq 'FileAssociations')) { continue }
                        $progId = [string]$cle.GetValue($categorie.Type)
                        if ($progId) { @{ Ruche = $ruche; Nom = $nom; Chemin = $chemin; Type = $categorie.Type; ProgId = $progId } }
                    }
                    $cle.Dispose()
                    break
                }
            }
        }
        $liste.Dispose()
    }
}

# Liste importee en phase 4, ou $null si cette etape n'a pas ete faite sur ce PC
function Get-ListePhase4 {
    $liste = Join-Path $env:SystemRoot 'System32\OEMDefaultAssociations.xml'
    $empreinte = Get-DossierRessource 'applis-importe.sha256'
    if (-not (Test-Path -LiteralPath $liste) -or -not (Test-Path -LiteralPath $empreinte)) { return $null }
    if ((Get-FileHash -LiteralPath $liste).Hash -ne [System.IO.File]::ReadAllText($empreinte).Trim()) { return $null }
    $xml = New-Object System.Xml.XmlDocument
    $xml.Load($liste)
    return $xml
}

# Outlook demande dans 050-outlook, qui passe apres : connu seulement si l'utilisateur refait cette etape, sinon texte vide
function Get-ChoixOutlook {
    if (-not $Contexte.Donnees) { return '' }
    $chemin = Join-Path $Contexte.Donnees "reponses\phase$($Contexte.Phase)_050-outlook.json"
    try { return [string]([System.IO.File]::ReadAllText($chemin) | ConvertFrom-Json).Outlook } catch { return '' }
}

# Adresse de la page des Parametres : celle de l'application si Windows le permet, sinon la page generale
function Get-Lien([string]$ProgId, [string]$Type) {
    $page = 'ms-settings:defaultapps'
    if (-not $LienDirect -or -not $ProgId) { return $page }
    $store = [string][Microsoft.Win32.Registry]::GetValue("HKEY_CLASSES_ROOT\$ProgId\Application", 'AppUserModelID', '')   # avec un "!" : application du Store. Chrome et Edge ont aussi cette valeur, sans "!".
    if ($store -like '*!*') { return "$page`?registeredAUMID=$([Uri]::EscapeDataString($store))" }
    $declare = $Ui.Declarations | Where-Object { $_.ProgId -eq $ProgId -and $_.Type -eq $Type } | Select-Object -First 1
    if (-not $declare) { return $page }
    $genre = if ($declare.Ruche -eq 'HKLM:') { 'registeredAppMachine' } else { 'registeredAppUser' }
    return "$page`?$genre=$([Uri]::EscapeDataString($declare.Nom))"
}

# Une ligne par categorie : applications possibles et application conseillee
function Get-Lignes {
    $Ui.Declarations = @(Get-Declarations)
    $phase4 = Get-ListePhase4
    Write-Detail $(if ($phase4) { 'Applications conseillees : choix de la phase 4.' } else { 'Applications conseillees : liste de l''etape, pas de choix fait en phase 4.' })
    $outlook = Get-ChoixOutlook
    foreach ($categorie in $Categories) {
        $declarees = @($Ui.Declarations | Where-Object { $_.Type -eq $categorie.Type })
        $progIds = @()
        if ($phase4) { $progIds += $phase4.DocumentElement.ChildNodes | Where-Object { $_.Name -eq 'Association' -and $_.GetAttribute('Identifier') -eq $categorie.Type } | ForEach-Object { $_.GetAttribute('ProgId') } }
        foreach ($motif in $categorie.Applis) { $progIds += $declarees | Where-Object { $_.Nom -match $motif -or $_.Chemin -match $motif } | ForEach-Object { $_.ProgId } }
        if ($categorie.Type -eq 'mailto' -and $outlook -and $outlook -ne 'classique') { $progIds = @() }   # il a choisi un autre Outlook : ne pas conseiller le classique
        $progId = $progIds | Where-Object { $_ -and (Test-ProgId $_) } | Select-Object -First 1
        # Une application par nom : Windows garde les declarations d'anciennes versions
        $options = @{}
        foreach ($id in @($progId) + @($declarees | ForEach-Object { $_.ProgId })) {
            if (-not $id -or -not (Test-ProgId $id)) { continue }
            $nom = [Ipc.Associations]::Appli($id)
            if ($options[$nom] -notlike '*[?]*') { $options[$nom] = Get-Lien $id $categorie.Type }   # garder un lien direct s'il y en a un
        }
        Write-Detail "$($categorie.Nom) : $progId, $(if ($progId) { $options[[Ipc.Associations]::Appli($progId)] }), choix : $(($options.Keys | Sort-Object) -join ', ')"
        @{
            Nom     = $categorie.Nom
            Type    = $categorie.Type
            Aide    = $categorie.Aide
            ProgId  = [string]$progId
            Conseil = $(if ($progId) { [Ipc.Associations]::Appli($progId) } else { '' })
            Options = $options   # nom = page des Parametres
            Actuelle = $null
            Choix   = ''         # choisie dans la liste, pas encore confirmee dans Windows
        }
    }
}

function Test-ProgId([string]$ProgId) {
    $cle = [Microsoft.Win32.Registry]::ClassesRoot.OpenSubKey($ProgId)
    if (-not $cle) { return $false }
    $cle.Dispose()
    return [bool][Ipc.Associations]::Appli($ProgId)
}

# Application actuelle : @{ Nom; Bon }. Deux ProgId differents peuvent designer la meme application, d'ou la comparaison des noms.
function Get-Actuelle($Ligne) {
    $progId = [Ipc.Associations]::ProgId($Ligne.Type)
    $nom = [Ipc.Associations]::Appli($Ligne.Type)
    return @{ Nom = $nom; Bon = [bool]($nom -and $Ligne.ProgId -and ($progId -eq $Ligne.ProgId -or $nom -eq $Ligne.Conseil)) }
}

# --- Fenetre
$Aucune = '(aucune)'

# Relit les choix de Windows. Une application choisie dans la liste y reste, a confirmer, jusqu'a ce que Windows l'ait prise.
function Update-Tableau {
    foreach ($ligne in $Ui.Lignes) {
        if ($ligne.Liste.DroppedDown) { continue }
        $actuelle = Get-Actuelle $ligne
        $nom = if ($actuelle.Nom) { $actuelle.Nom } else { $Aucune }
        $change = $nom -cne $ligne.Actuelle
        if ($change) {
            # Une application que rien ne declare, ou aucune : ajoutee en haut, tant que c'est le choix de Windows
            if ($ligne.Ajoutee) { $ligne.Liste.Items.Remove($ligne.Ajoutee); $ligne.Ajoutee = '' }
            if ($ligne.Liste.Items.IndexOf($nom) -lt 0) { $ligne.Liste.Items.Insert(0, $nom); $ligne.Ajoutee = $nom }
            $ligne.Actuelle = $nom
            if ($ligne.Choix) { $Ui.Consigne.Text = "$($ligne.Nom) : $nom ouvre maintenant ces fichiers ou ces liens."; $Ui.Consigne.ForeColor = Get-Couleur 'ok' }
            $ligne.Choix = ''
        }
        $voulue = if ($ligne.Choix) { $ligne.Choix } else { $nom }
        if ($ligne.Liste.SelectedItem -cne $voulue) { $ligne.Liste.SelectedItem = $voulue }
        $ligne.Bouton.Visible = [bool]$ligne.Choix
        $ligne.Liste.ForeColor = Get-Couleur $(if ($ligne.Choix) { 'encours' } elseif ($actuelle.Bon) { 'ok' } elseif ($ligne.Conseil) { 'attention' } else { 'Texte' })
    }
}

# Application prise dans la liste. $Ouvrir : montrer aussi sa page dans les Parametres.
function Set-Choix($Ligne, [bool]$Ouvrir) {
    $nom = [string]$Ligne.Liste.SelectedItem
    $Ligne.Choix = if ($nom -ceq $Ligne.Actuelle -or -not $Ligne.Options.ContainsKey($nom)) { '' } else { $nom }
    Update-Tableau
    if ($Ouvrir -and $Ligne.Choix) { Open-Parametres $Ligne }
}

function Open-Parametres($Ligne) {
    $Ui.Consigne.Text = Get-Consigne $Ligne
    $Ui.Consigne.ForeColor = Get-Couleur 'Icone'
    # En bas a gauche, devant : la consigne reste lisible, et la partie utile des Parametres est a droite. Petit ecran : derriere.
    $zone = [System.Windows.Forms.Screen]::FromControl($FenetreEtape).WorkingArea
    $FenetreEtape.TopMost = $zone.Width -ge 2.4 * $FenetreEtape.Width
    if ($FenetreEtape.TopMost) { $FenetreEtape.Location = New-Object System.Drawing.Point(($zone.Left + 12), ($zone.Bottom - $FenetreEtape.Height - 12)) }
    try { Start-Process -FilePath $Ligne.Options[$Ligne.Choix] }
    catch { $Ui.Consigne.Text = "Les Parametres de Windows ne s'ouvrent pas : $($_.Exception.Message)" }
}

function Get-Consigne($Ligne) {
    $appli = $Ligne.Choix
    if ($Ligne.Options[$appli] -like '*[?]*') {
        if ($Ligne.Type -eq 'https') { return "Confirmez dans Windows : cliquez sur Definir par defaut, en haut de la page. S'il n'y est pas : ligne https, $appli, puis Definir par defaut." }
        return "Confirmez dans Windows : descendez a la ligne $($Ligne.Type), cliquez dessus, choisissez $appli, puis Definir par defaut."
    }
    if ($Windows11) { return "Confirmez dans Windows : tapez $($Ligne.Type) dans la zone de recherche des types de fichiers et de liens, puis choisissez $appli." }
    if ($Ligne.Aide) { return "Confirmez dans Windows : cliquez sur l'application affichee pour $($Ligne.Aide), puis choisissez $appli." }
    return "Confirmez dans Windows : tout en bas, cliquez sur le choix des applications par type de fichier. Cherchez $($Ligne.Type), cliquez a cote, puis choisissez $appli."
}

function New-Texte([string]$Texte, [int]$X, [int]$Y, [int]$Largeur, [int]$Hauteur, [string]$Couleur) {
    $label = New-Object System.Windows.Forms.Label
    $label.Text = $Texte
    $label.UseMnemonic = $false
    $label.AutoEllipsis = $true
    $label.ForeColor = Get-Couleur $Couleur
    $label.SetBounds($X, $Y, $Largeur, $Hauteur)
    return $label
}

Invoke-Etape -Questions {
    Import-ApiAssociations
    $Ui.Lignes = @(Get-Lignes)
    Show-FenetreEtape 'Mes applications par defaut' 'Choisissez vos applications dans les listes. Windows vous demande ensuite de confirmer.' 0xE7AC @(
        @{ Texte = 'Terminer'; Icone = 0xE73E; Action = {
            $reste = @($Ui.Lignes | Where-Object { $_.Choix } | ForEach-Object { $_.Nom })
            if ($reste -and -not $Ui.Prevenu) {
                $Ui.Prevenu = $true
                $Ui.Consigne.Text = "Pas encore confirme dans Windows : $($reste -join ', '). Cliquez sur Confirmer, ou encore sur Terminer pour ne rien changer."
                $Ui.Consigne.ForeColor = Get-Couleur 'attention'
                return
            }
            $Ui.Fini = $true
            $FenetreEtape.Close()
        } }
    ) -Contenu {
        param($fenetre, $px, $y)
        $colonnes = @(@('', 12, 92), @('Votre choix', 108, 220), @('Conseillee', 340, 172))
        foreach ($colonne in $colonnes) { $fenetre.Controls.Add((New-Texte $colonne[0] (& $px $colonne[1]) $y (& $px $colonne[2]) (& $px 20) 'ignoree')) }
        $y += & $px 24
        foreach ($ligne in $Ui.Lignes) {
            $haut = $y + (& $px 6)
            $liste = New-Object System.Windows.Forms.ComboBox
            $ligne.Liste = $liste
            $liste.AccessibleName = $ligne.Nom
            $liste.DropDownStyle = 'DropDownList'
            $liste.FlatStyle = 'Flat'
            $liste.BackColor = Get-Couleur 'Bouton'
            $liste.SetBounds((& $px 108), ($y + (& $px 3)), (& $px 220), (& $px 24))
            foreach ($nom in ($ligne.Options.Keys | Sort-Object)) { [void]$liste.Items.Add($nom) }
            $liste.Tag = $ligne
            $liste.Add_MouseWheel({ if (-not $this.DroppedDown) { $_.Handled = $true } })   # la molette changerait le choix sans le vouloir
            $liste.Add_SelectionChangeCommitted({ if (-not $this.DroppedDown) { Set-Choix $this.Tag $false } })   # au clavier : le bouton Confirmer suffit
            $liste.Add_DropDownClosed({ [void]$FenetreEtape.BeginInvoke([Action[object]]{ param($ligne) Set-Choix $ligne $true }, $this.Tag) })   # une fois la liste refermee
            $bouton = New-Object System.Windows.Forms.Button
            $ligne.Bouton = $bouton
            $bouton.Text = 'Confirmer'
            $bouton.FlatStyle = 'Flat'
            $bouton.BackColor = Get-Couleur 'Bouton'
            $bouton.FlatAppearance.MouseOverBackColor = Get-Couleur 'Survol'
            $bouton.Tag = $ligne
            $bouton.Visible = $false
            $bouton.SetBounds((& $px 524), $y, (& $px 100), (& $px 30))
            $bouton.Add_Click({ Open-Parametres $this.Tag })
            $conseil = if ($ligne.Conseil) { $ligne.Conseil } else { 'Au choix' }
            $fenetre.Controls.AddRange(@((New-Texte $ligne.Nom (& $px 12) $haut (& $px 92) (& $px 20) 'Texte'), $liste, (New-Texte $conseil (& $px 340) $haut (& $px 172) (& $px 20) 'Texte'), $bouton))
            $y += & $px 36
        }
        $y += & $px 6
        if ($Strategie) {
            $fenetre.Controls.Add((New-Texte 'Votre entreprise impose des applications par defaut : Windows peut remettre ses choix a la prochaine ouverture de session.' (& $px 12) $y (& $px 612) (& $px 38) 'attention'))
            $y += & $px 42
        }
        $Ui.Consigne = New-Texte 'Rien n''est obligatoire : vous pouvez garder vos choix, et les changer plus tard dans les Parametres de Windows.' (& $px 12) $y (& $px 612) (& $px 54) 'ignoree'
        $fenetre.Controls.Add($Ui.Consigne)
        Update-Tableau
        $Ui.Largeur = & $px 636
        $fenetre.Add_Load({   # plus large que le bouton, pour le tableau
            $droite = $this.Right
            $this.ClientSize = New-Object System.Drawing.Size($Ui.Largeur, $this.ClientSize.Height)
            $this.Left = $droite - $this.Width
        })
        $fenetre.Add_Shown({ $this.Activate() })   # sinon le premier clic dans une liste ne fait qu'activer la fenetre
        $Ui.Minuteur = New-Object System.Windows.Forms.Timer   # relit les choix faits dans les Parametres
        $Ui.Minuteur.Interval = 1500
        $Ui.Minuteur.Add_Tick({ Update-Tableau })
        $Ui.Minuteur.Start()
        $fenetre.Add_FormClosed({ $Ui.Minuteur.Dispose() })
        return $y + (& $px 58)
    } | Out-Null
    if ($Ui.Fini) { Save-Reponse @{ Vu = $true } }
} -Valide {
    param($Reponse)
    return $Contexte.Mode -ne 'questions' -and [bool]$Reponse.PSObject.Properties['Vu']   # Tout lancer : toujours montrer la fenetre
} -Action {
    if (-not ('Ipc.Associations' -as [type])) { Import-ApiAssociations }
    $lignes = @(Get-Lignes)
    $conseillees = 0
    foreach ($ligne in $lignes) {
        $actuelle = Get-Actuelle $ligne
        if ($actuelle.Bon) { $conseillees++ }
        $conseil = if ($actuelle.Bon -or -not $ligne.Conseil) { '' } else { ", conseillee : $($ligne.Conseil)" }
        Write-Info "$($ligne.Nom) : $(if ($actuelle.Nom) { $actuelle.Nom } else { 'aucune' })$conseil"
    }
    if ($Strategie) { Write-Info "Une strategie (GPO) impose des applications par defaut : $Strategie" }
    Write-Succes "Applications par defaut vues par l'utilisateur, $conseillees sur $($lignes.Count) comme conseille."
}

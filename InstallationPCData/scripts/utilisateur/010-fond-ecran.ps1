# Titre       : Fond d'ecran
# Questions   : oui
# Si erreur   : continuer
# Delai       : 5
# Nom         : Fond d'écran
# Groupe      : Mon écran
# Image       : fond-ecran
# Bouton      : Choisir mon fond d'écran
# Aide        : L'image de votre société, ou une photo de Windows qui change toute seule.
#
# Demande a l'utilisateur son fond d'ecran : celui de sa societe, choisie au premier ecran, ou "Windows a la une",
# une photo de Microsoft qui change toute seule.
# Deux diaporamas aussi : tous les fonds de la societe montree, ou ceux de toutes les societes. Windows change l'image tout seul, a la duree choisie.
# Il lit les images dans InstallationPCData\fonds-ecran : rien n'est copie.
# Un bouton ouvre aussi les parametres de fond d'ecran de Windows.
# Rien n'est bloque : l'utilisateur peut changer son fond d'ecran ensuite, et le programme n'y revient pas tout seul.
# Un menu deroulant, ouvert sur sa societe, montre aussi les fonds communs (rubrique Societes, FondsCommuns) et ceux des autres societes.
# Images des societes : reglages.json, rubrique Societes (FondEcran, et AutresFonds s'il y en a plusieurs), dossier InstallationPCData\fonds-ecran.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$Durees = @(   # celles des parametres de Windows, en minutes
    @{ Texte = '1 minute'; Minutes = 1 }, @{ Texte = '10 minutes'; Minutes = 10 }, @{ Texte = '30 minutes'; Minutes = 30 }
    @{ Texte = '1 heure'; Minutes = 60 }, @{ Texte = '6 heures'; Minutes = 360 }, @{ Texte = '1 jour'; Minutes = 1440 }
)
$Choix = @{ Fond = ''; Image = ''; Apercus = @{} }
$AvecUne = Test-Path -LiteralPath (Join-Path $env:SystemRoot 'Resources\Themes\spotlight.theme')   # absent : ce Windows n'a pas cette fonction
$Societes = Get-Reglage 'Societes'
$NomSociete = [string](Get-Valeur 'Societe')

# Chemins des images qui existent, sans doublon
function Get-Images([object[]]$Noms) {
    $dossier = Get-DossierRessource 'fonds-ecran'
    return @($Noms | Where-Object { $_ } | Select-Object -Unique | ForEach-Object { Join-Path $dossier $_ } | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf })
}

# Societes qui ont des images : Nom, Images. La societe de l'utilisateur vient en premier, avec l'image par defaut si elle n'en a pas.
# Viennent ensuite les fonds communs, qui ne sont pas des societes a choisir ailleurs, puis les autres societes.
function Get-FondsSocietes {
    $sienne = @{ Nom = $(if ($NomSociete) { $NomSociete } else { 'Mon entreprise' }); Images = @() }
    $autres = @()
    foreach ($societe in @(@($Societes.FondsCommuns) + @($Societes.Liste) | Where-Object { $_.Nom })) {
        $images = @(Get-Images (@($societe.FondEcran) + @($societe.AutresFonds)))
        if ($societe.Nom -eq $NomSociete) { $sienne.Images = $images }
        elseif ($images.Count) { $autres += @{ Nom = [string]$societe.Nom; Images = $images } }
    }
    if (-not $sienne.Images.Count) { $sienne.Images = @(Get-Images @($Societes.FondEcran)) }
    return @(@($sienne) + $autres | Where-Object { $_.Images.Count })
}

# Image montree pour Windows a la une : une de celles livrees avec Windows, sinon texte vide
function Get-ImageUne {
    $modeles = @('SystemApps\MicrosoftWindows.Client.CBS_*\DesktopSpotlight\Assets\Images\*.jpg', 'Web\Wallpaper\Spotlight\*.jpg') | ForEach-Object { Join-Path $env:SystemRoot $_ }
    return [string](Get-Item -Path $modeles -ErrorAction SilentlyContinue | Select-Object -First 1).FullName
}

# Vrai si une strategie de Windows ou du domaine interdit Windows a la une sur le Bureau.
# Windows met alors son image par defaut : le choix n'est donc pas propose.
function Test-UneBloquee {
    foreach ($strategie in @(
        @('HKLM:', 'DisableCloudOptimizedContent'), @('HKCU:', 'DisableWindowsSpotlightFeatures'), @('HKCU:', 'DisableSpotlightCollectionOnDesktop')
    )) {
        $valeurs = Get-ItemProperty -LiteralPath "$($strategie[0])\Software\Policies\Microsoft\Windows\CloudContent" -ErrorAction SilentlyContinue
        if ($valeurs.($strategie[1]) -eq 1) { Write-Detail "Windows a la une bloque par la strategie $($strategie[1])"; return $true }
    }
    return $false
}

# 020-debloat coupe ces deux contenus avec les pubs ; sans eux, la photo de Windows a la une ne changerait pas
function Enable-ContenuUne {
    $contenu = 'HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
    Set-Registre $contenu 'ContentDeliveryAllowed' 1
    Set-Registre $contenu 'SubscribedContent-88000326Enabled' 1
}

function Get-EtatUne { return Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\DesktopSpotlight\Settings' -ErrorAction SilentlyContinue }
function Get-FondActuel { return [string](Get-ItemProperty -LiteralPath 'HKCU:\Control Panel\Desktop').Wallpaper }

function Set-Fond([string]$Image) {
    Set-Registre 'HKEY_CURRENT_USER\Control Panel\Desktop' 'WallpaperStyle' '10'   # remplir l'ecran
    Set-Registre 'HKEY_CURRENT_USER\Control Panel\Desktop' 'TileWallpaper' '0'
    $api = Add-Type -Name Fond -Namespace Ipc -PassThru -MemberDefinition @'
[DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)] public static extern bool SystemParametersInfo(uint action, uint taille, string valeur, uint option);
'@
    if (-not $api::SystemParametersInfo(0x14, 0, $Image, 3)) { throw "Windows a refuse le fond d'ecran $Image" }   # 3 : garder le reglage et prevenir le Bureau
}

# Diaporama de Windows, dans le desordre : le meme que celui des Parametres, sans programme qui tourne.
# Retourne faux si Windows ne l'a pas active.
function Set-Diaporama([string[]]$Images, [int]$Minutes) {
    Set-Registre 'HKEY_CURRENT_USER\Control Panel\Desktop' 'TileWallpaper' '0'
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace Ipc {
    [ComImport, Guid("B92B56A9-8B55-4E14-9A89-0199BBB6F93B"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IDesktopWallpaper {   // ordre des fonctions impose par Windows
        void SetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string ecran, [MarshalAs(UnmanagedType.LPWStr)] string image);
        void GetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string ecran, out IntPtr image);
        void GetMonitorDevicePathAt(uint numero, out IntPtr ecran);
        void GetMonitorDevicePathCount(out uint nombre);
        void GetMonitorRECT([MarshalAs(UnmanagedType.LPWStr)] string ecran, IntPtr zone);
        void SetBackgroundColor(uint couleur);
        void GetBackgroundColor(out uint couleur);
        void SetPosition(int position);
        void GetPosition(out int position);
        void SetSlideshow(IntPtr images);
        void GetSlideshow(out IntPtr images);
        void SetSlideshowOptions(int options, uint duree);
        void GetSlideshowOptions(out int options, out uint duree);
        void AdvanceSlideshow([MarshalAs(UnmanagedType.LPWStr)] string ecran, int sens);
        void GetStatus(out int etat);
        void Enable([MarshalAs(UnmanagedType.Bool)] bool actif);
    }
    [ComImport, Guid("C2CF3110-460E-4FC1-B9D0-8A1C0C9CC4BD")] class DesktopWallpaper { }
    public static class Diaporama {
        [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern IntPtr ILCreateFromPathW(string chemin);
        [DllImport("shell32.dll")] static extern void ILFree(IntPtr id);
        [DllImport("shell32.dll", PreserveSig = false)] static extern void SHCreateShellItemArrayFromIDLists(uint nombre, IntPtr[] ids, out IntPtr liste);
        public static void Mettre(string[] images, uint millisecondes) {
            IntPtr[] ids = Array.ConvertAll(images, ILCreateFromPathW);
            IntPtr liste = IntPtr.Zero;
            try {
                SHCreateShellItemArrayFromIDLists((uint)ids.Length, ids, out liste);
                IDesktopWallpaper bureau = (IDesktopWallpaper)new DesktopWallpaper();
                bureau.SetPosition(4);                          // remplir l'ecran
                bureau.SetSlideshowOptions(1, millisecondes);   // 1 : dans le desordre
                bureau.SetSlideshow(liste);
            } finally {
                if (liste != IntPtr.Zero) Marshal.Release(liste);
                foreach (IntPtr id in ids) ILFree(id);
            }
        }
        public static int Etat() { int etat; ((IDesktopWallpaper)new DesktopWallpaper()).GetStatus(out etat); return etat; }   // 1 : possible, 2 : en cours, 4 : coupe par une session a distance
    }
}
'@
    [Ipc.Diaporama]::Mettre($Images, [uint32]($Minutes * 60000))
    for ($i = 0; $i -lt 10; $i++) {
        $etat = [Ipc.Diaporama]::Etat()
        if ($etat -band 2) { return $true }
        Start-Sleep -Milliseconds 500
    }
    Write-Detail "Diaporama pas confirme par Windows. Etat : $etat"
    return $false
}

# Image reduite a la taille de l'apercu : les originales, en 4K, prendraient 30 Mo de memoire chacune
function Get-Apercu([string]$Chemin, [int]$Largeur, [int]$Hauteur) {
    if (-not $Chemin) { return $null }
    $cle = "$Chemin|$Largeur"
    if ($Choix.Apercus.ContainsKey($cle)) { return $Choix.Apercus[$cle] }
    $petite = $null
    try {
        $grande = [System.Drawing.Image]::FromFile($Chemin)
        try {
            $rapport = [math]::Min($Largeur / $grande.Width, $Hauteur / $grande.Height)
            $petite = New-Object System.Drawing.Bitmap(([math]::Max(1, [int]($grande.Width * $rapport))), ([math]::Max(1, [int]($grande.Height * $rapport))))
            $dessin = [System.Drawing.Graphics]::FromImage($petite)
            $dessin.InterpolationMode = 'HighQualityBicubic'
            $dessin.DrawImage($grande, 0, 0, $petite.Width, $petite.Height)
            $dessin.Dispose()
        } finally { $grande.Dispose() }
    } catch { Write-Detail "Apercu impossible : $Chemin. $($_.Exception.Message)" }
    $Choix.Apercus[$cle] = $petite
    return $petite
}

# Apercu d'un diaporama : quatre images au plus, en mosaique
function Get-Mosaique([string[]]$Images, [int]$Largeur, [int]$Hauteur) {
    $mosaique = New-Object System.Drawing.Bitmap($Largeur, $Hauteur)
    $dessin = [System.Drawing.Graphics]::FromImage($mosaique)
    $l = [int](($Largeur - 2) / 2)
    $h = [int](($Hauteur - 2) / 2)
    for ($i = 0; $i -lt 4; $i++) {
        $image = Get-Apercu $Images[$i % $Images.Count] $l $h
        if ($image) { $dessin.DrawImage($image, (($l + 2) * ($i % 2)), (($h + 2) * [int][math]::Floor($i / 2)), $l, $h) }
    }
    $dessin.Dispose()
    return $mosaique
}

# Les boutons sont dans deux panneaux : Windows ne decoche pas lui-meme ceux de l'autre
function Add-Bouton($Bouton) {
    $Bouton.Add_CheckedChanged({
        if ($this.Checked) { foreach ($autre in @($Choix.Boutons) + @($Choix.Autres)) { if ($autre -ne $this) { $autre.Checked = $false } }; Update-Duree }
    })
}

# La duree n'est montree que pour un diaporama
function Update-Duree {
    if (-not $Choix.Duree) { return }   # fenetre en cours de creation
    $diaporama = @($Choix.Autres | Where-Object { $_.Checked -and $_.Tag.Fond -eq 'diaporama' }).Count -gt 0
    $Choix.Duree.Visible = $diaporama
    $Choix.TitreDuree.Visible = $diaporama
    $Choix.Label.Width = & $Choix.Px $(if ($diaporama) { 400 } else { 716 })
}

# Rangee du bas, toujours visible : les deux diaporamas et Windows a la une. Un petit apercu a gauche, le choix a droite.
function Add-Autres {
    $px = $Choix.Px
    $options = @()
    if ($Choix.Groupes.Count) { $options += @{ Fond = 'diaporama'; Texte = 'Diaporama de la societe' } }
    $toutes = @($Choix.Groupes | ForEach-Object { $_.Images } | Select-Object -Unique)
    if ($Choix.Groupes.Count -gt 1) { $options += @{ Fond = 'diaporama'; Texte = 'Diaporama de toutes les societes'; Images = $toutes; Apercu = Get-Mosaique @($Choix.Groupes | ForEach-Object { $_.Images[0] }) (& $px 116) (& $px 66) } }
    if ($Choix.Une) { $options += @{ Fond = 'une'; Texte = 'Windows a la une : photo qui change'; Apercu = Get-Apercu (Get-ImageUne) (& $px 116) (& $px 66) } }
    for ($i = 0; $i -lt $options.Count; $i++) {
        $x = & $px (242 * $i)
        $apercu = New-Object System.Windows.Forms.PictureBox
        $apercu.SizeMode = 'CenterImage'
        $apercu.BackColor = Get-Couleur 'Panneau'
        $apercu.Image = $options[$i].Apercu
        $apercu.SetBounds($x, 0, (& $px 116), (& $px 66))
        $bouton = New-Object System.Windows.Forms.RadioButton
        $bouton.Text = $options[$i].Texte
        $options[$i].Boite = $apercu
        $bouton.Tag = $options[$i]
        $bouton.SetBounds(($x + (& $px 122)), 0, (& $px 112), (& $px 66))
        $apercu.Tag = $bouton
        $apercu.Add_Click({ $this.Tag.Checked = $true })
        Add-Bouton $bouton
        $Choix.PanneauAutres.Controls.AddRange(@($apercu, $bouton))
        $Choix.Autres += $bouton
    }
}

# Montre les fonds de la societe choisie dans le menu, trois par ligne
function Show-Fonds {
    $px = $Choix.Px
    $panneau = $Choix.Panneau
    $images = @()
    if ($Choix.Groupes.Count) { $images = @($Choix.Groupes[$Choix.Groupe].Images) }
    $options = @()
    for ($i = 0; $i -lt $images.Count; $i++) {
        $options += @{ Fond = 'societe'; Image = $images[$i]; Texte = $(if ($images.Count -gt 1) { "Fond $($i + 1)" } else { 'Fond de la societe' }) }
    }
    $diaporama = $Choix.Autres | Where-Object { $_.Text -eq 'Diaporama de la societe' } | Select-Object -First 1
    if ($diaporama) {   # un seul fond : pas de diaporama
        $possible = $images.Count -gt 1
        $diaporama.Visible = $possible
        $diaporama.Tag.Boite.Visible = $possible
        $diaporama.Tag.Images = $images
        if ($possible) { $diaporama.Tag.Boite.Image = Get-Mosaique $images (& $px 116) (& $px 66) } else { $diaporama.Checked = $false }
    }
    $panneau.SuspendLayout()
    $panneau.AutoScrollPosition = New-Object System.Drawing.Point(0, 0)
    foreach ($ancien in @($panneau.Controls)) { $ancien.Dispose() }   # les apercus restent en memoire pour la suite
    $Choix.Boutons = @()
    for ($i = 0; $i -lt $options.Count; $i++) {
        $x = & $px (242 * ($i % 3))
        $y = & $px (170 * [math]::Floor($i / 3))
        $bouton = New-Object System.Windows.Forms.RadioButton
        $bouton.Text = $options[$i].Texte
        $bouton.Tag = $options[$i]
        $bouton.SetBounds($x, $y, (& $px 232), (& $px 24))
        $apercu = New-Object System.Windows.Forms.PictureBox
        $apercu.SizeMode = 'CenterImage'
        $apercu.BackColor = Get-Couleur 'Panneau'
        $apercu.Image = Get-Apercu $options[$i].Image (& $px 232) (& $px 131)
        $apercu.Tag = $bouton
        Add-Bouton $bouton
        $apercu.Add_Click({ $this.Tag.Checked = $true })
        $apercu.SetBounds($x, ($y + (& $px 28)), (& $px 232), (& $px 131))
        $panneau.Controls.AddRange(@($bouton, $apercu))
        $Choix.Boutons += $bouton
    }
    # Un diaporama ou Windows a la une deja coche le reste
    if (-not @($Choix.Autres | Where-Object { $_.Checked }).Count) { (@($Choix.Boutons) + @($Choix.Autres))[0].Checked = $true }
    $panneau.ResumeLayout()
}

# Applique un theme qui ne change que le fond d'ecran, comme le font les Parametres, et garde le mode clair ou sombre
function Set-Theme([string]$Nom, [string]$Titre, [string[]]$Bureau) {
    $couleurs = Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -ErrorAction SilentlyContinue
    $modes = foreach ($valeur in 'SystemUsesLightTheme', 'AppsUseLightTheme') { if ($couleurs.$valeur -eq 0) { 'Dark' } else { 'Light' } }
    $dossier = if ($Contexte.Donnees) { $Contexte.Donnees } else { $env:TEMP }
    $theme = Join-Path $dossier "$Nom.theme"
    $lignes = @('[Theme]', "DisplayName=$Titre", '', '[Control Panel\Desktop]') + $Bureau + @(
        'TileWallpaper=0', 'WallpaperStyle=10', ''
        '[VisualStyles]', 'Path=%SystemRoot%\resources\themes\Aero\Aero.msstyles', 'ColorStyle=NormalColor', 'Size=NormalSize', 'AutoColorization=0', "SystemMode=$($modes[0])", "AppMode=$($modes[1])", ''
        '[MasterThemeSelector]', 'MTSM=RJSPBS'
    )
    [System.IO.File]::WriteAllLines($theme, $lignes, [System.Text.Encoding]::Unicode)
    try {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace Ipc {
    [ComImport, Guid("0646EBBE-C1B7-4045-8FD0-FFD65D3FC792"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IThemeManager {
        [return: MarshalAs(UnmanagedType.IUnknown)] object GetCurrentTheme();
        void ApplyTheme([MarshalAs(UnmanagedType.BStr)] string chemin);
    }
    [ComImport, Guid("C04B329E-5823-4415-9C93-BA44688947B0")] class ThemeManager { }
    public static class Theme { public static void Appliquer(string chemin) { ((IThemeManager)new ThemeManager()).ApplyTheme(chemin); } }
}
'@
        [Ipc.Theme]::Appliquer($theme)
    } catch {
        Write-Detail "Theme applique en l'ouvrant, a cause de : $($_.Exception.Message)"
        Start-Process -FilePath $theme   # ouvre aussi les Parametres
    }
}

# Quitte Windows a la une. Sans cela, "a la une" revient quand l'Explorateur redemarre : a cause de l'abonnement mis par Enable-ContenuUne, et du theme.
function Exit-WindowsUne([string]$Image) {
    Remove-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager' -Name 'SubscribedContent-88000326Enabled' -ErrorAction SilentlyContinue
    $theme = [string](Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes' -ErrorAction SilentlyContinue).CurrentTheme
    if ((Get-EtatUne).EnabledState -ne 1 -and $theme -notlike '*\windows-a-la-une.theme') { return }
    Set-Theme 'fond-societe' 'Fond de la societe' @("Wallpaper=$Image")
    for ($i = 0; $i -lt 10 -and (Get-FondActuel) -ne $Image; $i++) { Start-Sleep -Milliseconds 500 }   # le theme s'applique en arriere-plan
}

# Active Windows a la une par un theme : le registre seul ne suffit pas
function Enable-WindowsUne {
    $avant = Get-FondActuel
    Enable-ContenuUne
    Set-Theme 'windows-a-la-une' 'Windows a la une' @('Wallpaper=%SystemRoot%\web\wallpaper\spotlight\img50.jpg', 'WindowsSpotlight=1')
    # Le theme est applique. Windows le confirme en general en une seconde ; ne pas faire attendre l'utilisateur au-dela de 5 s.
    # Le chemin de l'image ne prouve rien : apres un premier telechargement, elle n'est plus dans un dossier "spotlight".
    for ($i = 0; $i -lt 10; $i++) {
        $reglage = Get-EtatUne
        if ($reglage.EnabledState -eq 1) { return $true }
        Start-Sleep -Milliseconds 500
    }
    $fond = Get-FondActuel
    Write-Detail "Pas confirme par Windows. Etat : $($reglage.EnabledState), raison : $($reglage.SpotlightDisabledReason), image : $fond"
    if ($fond -notlike '*\Web\Wallpaper\Windows\*') { return $true }
    if ($avant -and (Test-Path -LiteralPath $avant)) { Set-Fond $avant }   # refuse : Windows a mis son image par defaut, remettre celle d'avant
    return $false
}

Invoke-Etape -Questions {
    $Choix.Groupes = @(Get-FondsSocietes)
    $Choix.Groupe = 0
    $bloquee = $AvecUne -and (Test-UneBloquee)
    $Choix.Une = $AvecUne -and -not $bloquee
    if (-not $Choix.Groupes.Count -and -not $Choix.Une) { Save-Reponse @{ Fond = '' }; return }
    $Choix.Note = 'Vous pourrez changer votre fond d''ecran a tout moment, dans les parametres de Windows.'
    if ($bloquee) { $Choix.Note = 'Windows a la une n''est pas propose : une strategie le bloque sur ce PC. ' + $Choix.Note }
    Show-FenetreEtape 'Mon fond d''ecran' 'Quel fond d''ecran voulez-vous ?' 0xE771 @(
        @{ Texte = 'Choisir'; Icone = 0xE73E; Action = {
            $option = (@($Choix.Boutons) + @($Choix.Autres) | Where-Object { $_.Checked } | Select-Object -First 1).Tag
            $Choix.Fond = $option.Fond
            if ($option.Fond -eq 'societe') { $Choix.Image = Split-Path -Leaf $option.Image }
            if ($option.Fond -eq 'diaporama') { $Choix.Image = @($option.Images | ForEach-Object { Split-Path -Leaf $_ }) -join '|'; $Choix.Minutes = $Durees[$Choix.Duree.SelectedIndex].Minutes }   # | : interdit dans un nom de fichier
            $FenetreEtape.Close()
        } }
        @{ Texte = 'Terminer'; Icone = 0xE8FB; Action = { $Choix.Fond = 'parametres'; $FenetreEtape.Close() } }   # visible apres l'ouverture des Parametres
    ) -Contenu {
        param($fenetre, $px, $y)
        $Choix.Px = $px
        $Choix.Boutons = @()
        $Choix.Autres = @()
        if ($Choix.Groupes.Count -gt 1) {
            $titre = New-Object System.Windows.Forms.Label
            $titre.Text = 'Fonds d''ecran de :'
            $titre.SetBounds((& $px 12), ($y + (& $px 4)), (& $px 110), (& $px 20))
            $menu = New-Object System.Windows.Forms.ComboBox
            $menu.AccessibleName = 'Societe'
            $menu.DropDownStyle = 'DropDownList'
            $menu.FlatStyle = 'Flat'
            $menu.BackColor = Get-Couleur 'Bouton'
            $menu.ForeColor = Get-Couleur 'Texte'
            $menu.MaxDropDownItems = 20
            $menu.SetBounds((& $px 126), $y, (& $px 358), (& $px 24))
            foreach ($groupe in $Choix.Groupes) { [void]$menu.Items.Add($groupe.Nom) }
            $menu.SelectedIndex = 0
            $menu.Add_SelectedIndexChanged({ $Choix.Groupe = $this.SelectedIndex; Show-Fonds })
            $fenetre.Controls.AddRange(@($titre, $menu))
            $y += & $px 38
        }
        # Hauteur de la societe qui a le plus d'images, pour que la fenetre ne bouge pas. Au-dela de deux lignes, la liste defile.
        $nombre = [int]($Choix.Groupes | ForEach-Object { $_.Images.Count } | Measure-Object -Maximum).Maximum
        $lignes = [math]::Min(2, [math]::Ceiling($nombre / 3))
        $Choix.Panneau = New-Object System.Windows.Forms.Panel
        $Choix.Panneau.AutoScroll = $true
        $Choix.Panneau.SetBounds((& $px 12), $y, (& $px 736), (& $px (170 * $lignes)))
        $Choix.PanneauAutres = New-Object System.Windows.Forms.Panel
        $Choix.PanneauAutres.SetBounds((& $px 12), ($Choix.Panneau.Bottom + (& $px 4)), (& $px 736), (& $px 76))
        $fenetre.Controls.AddRange(@($Choix.Panneau, $Choix.PanneauAutres))
        Add-Autres
        Show-Fonds
        $note = New-Object System.Windows.Forms.Label
        $note.Text = $Choix.Note
        $Choix.Label = $note
        $note.ForeColor = Get-Couleur 'ignoree'
        $note.SetBounds((& $px 12), $Choix.PanneauAutres.Bottom, (& $px 716), (& $px 48))
        $Choix.TitreDuree = New-Object System.Windows.Forms.Label
        $Choix.TitreDuree.Text = 'Rotation des images :'
        $Choix.TitreDuree.SetBounds((& $px 444), ($note.Top + (& $px 4)), (& $px 124), (& $px 20))
        $Choix.Duree = New-Object System.Windows.Forms.ComboBox
        $Choix.Duree.AccessibleName = 'Duree'
        $Choix.Duree.DropDownStyle = 'DropDownList'
        $Choix.Duree.FlatStyle = 'Flat'
        $Choix.Duree.BackColor = Get-Couleur 'Bouton'
        $Choix.Duree.ForeColor = Get-Couleur 'Texte'
        $Choix.Duree.SetBounds((& $px 572), $note.Top, (& $px 164), (& $px 24))
        foreach ($duree in $Durees) { [void]$Choix.Duree.Items.Add($duree.Texte) }
        $Choix.Duree.SelectedIndex = 2   # 30 minutes, comme Windows
        $fenetre.Controls.AddRange(@($Choix.TitreDuree, $Choix.Duree))
        Update-Duree
        $parametres = New-Object System.Windows.Forms.Button
        $parametres.Text = 'Ouvrir les parametres de fond d''ecran'
        $parametres.FlatStyle = 'Flat'
        $parametres.BackColor = Get-Couleur 'Bouton'
        $parametres.FlatAppearance.MouseOverBackColor = Get-Couleur 'Survol'
        $parametres.Image = New-ImageIcone 0xE713 (& $px 20)
        $parametres.TextImageRelation = 'ImageBeforeText'
        $parametres.Add_Click({
            Start-Process 'ms-settings:personalization-background'
            $FenetreEtape.TopMost = $false   # laisser voir les Parametres
            $FenetreEtape.Controls['Terminer'].Visible = $true
            $Choix.Label.Text = 'Fond d''ecran choisi dans les parametres : cliquez sur Terminer. Sinon, cliquez sur Choisir pour prendre l''image cochee ici.'
        })
        $fenetre.Controls.AddRange(@($note, $parametres))
        $Choix.Largeur = & $px 748
        $suite = $note.Bottom + (& $px 4)
        $parametres.SetBounds((& $px 444), $suite, (& $px 292), (& $px 36))   # a droite de Choisir et Terminer
        $fenetre.Add_Load({   # plus large que le bouton, pour les apercus
            $droite = $this.Right
            $this.ClientSize = New-Object System.Drawing.Size($Choix.Largeur, $this.ClientSize.Height)
            $this.Left = $droite - $this.Width
            $this.Controls['Terminer'].Visible = $false
        })
        return $suite
    } | Out-Null
    if ($Choix.Fond) { Save-Reponse @{ Fond = $Choix.Fond; Image = $Choix.Image; Minutes = [int]$Choix.Minutes } }
} -Valide {
    param($Reponse)
    return [bool]$Reponse.PSObject.Properties['Fond']
} -Action {
    param($Reponse)
    if (-not $Reponse.Fond) { Exit-Ignoree 'Aucune image dans InstallationPCData\fonds-ecran pour reglages.json, rubrique Societes.' }
    if ($Reponse.Fond -eq 'parametres') {
        if ((Get-EtatUne).EnabledState -eq 1) { Enable-ContenuUne }
        Write-Succes 'Fond d''ecran choisi dans les parametres de Windows'
        return
    }
    if ($Reponse.Fond -eq 'une') {
        if (Test-UneBloquee) { Exit-Avertissement 'Une strategie de Windows ou du domaine bloque Windows a la une : le fond d''ecran n''a pas change.' }
        if (-not (Enable-WindowsUne)) { Exit-Avertissement 'Windows a refuse Windows a la une et a mis son image par defaut : le fond d''ecran d''avant a ete remis. Details dans le journal.' }
        Write-Succes 'Fond d''ecran : Windows a la une'
        return
    }
    # Sans nom d'image (reponse d'une version precedente) : la premiere de la societe
    if ($Reponse.Image) { $images = @(Get-Images ([string]$Reponse.Image).Split('|')) }
    else { $images = @(@(Get-FondsSocietes)[0].Images | Select-Object -First 1) }
    if (-not $images.Count) { Exit-Avertissement 'Image introuvable dans InstallationPCData\fonds-ecran : le fond d''ecran n''a pas change.' }
    $strategie = Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\System' -ErrorAction SilentlyContinue
    if ($strategie.Wallpaper) { Exit-Avertissement 'Le fond d''ecran est impose par une strategie du domaine : il n''a pas change.' }

    Exit-WindowsUne $images[0]
    if ($Reponse.Fond -eq 'diaporama' -and $images.Count -gt 1) {
        $minutes = if ($Reponse.Minutes -gt 0) { [int]$Reponse.Minutes } else { 30 }
        if (-not (Set-Diaporama $images $minutes)) { Exit-Avertissement 'Windows n''a pas active le diaporama. Details dans le journal.' }
        Write-Succes "Fond d'ecran : diaporama de $($images.Count) images, duree : $(($Durees | Where-Object { $_.Minutes -eq $minutes }).Texte)"
        return
    }
    Set-Fond $images[0]
    Write-Succes "Fond d'ecran : $(Split-Path -Leaf $images[0])"
}

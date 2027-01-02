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
# Un bouton ouvre aussi les parametres de fond d'ecran de Windows.
# Rien n'est bloque : l'utilisateur peut changer son fond d'ecran ensuite, et le programme n'y revient pas tout seul.
# Un menu deroulant, ouvert sur sa societe, montre aussi les fonds communs (rubrique Societes, FondsCommuns) et ceux des autres societes.
# Images des societes : reglages.json, rubrique Societes (FondEcran, et AutresFonds s'il y en a plusieurs), dossier InstallationPCData\fonds-ecran.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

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

# Image reduite a la taille de l'apercu : les originales, en 4K, prendraient 30 Mo de memoire chacune
function Get-Apercu([string]$Chemin, [int]$Largeur, [int]$Hauteur) {
    if (-not $Chemin) { return $null }
    if ($Choix.Apercus.ContainsKey($Chemin)) { return $Choix.Apercus[$Chemin] }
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
    $Choix.Apercus[$Chemin] = $petite
    return $petite
}

# Montre les fonds de la societe choisie dans le menu, puis Windows a la une. Trois par ligne.
function Show-Fonds {
    $px = $Choix.Px
    $panneau = $Choix.Panneau
    $garderUne = @($Choix.Boutons | Where-Object { $_.Checked -and $_.Tag.Fond -eq 'une' }).Count -gt 0
    $options = @()
    if ($Choix.Groupes.Count) {
        $images = $Choix.Groupes[$Choix.Groupe].Images
        for ($i = 0; $i -lt $images.Count; $i++) {
            $options += @{ Fond = 'societe'; Image = $images[$i]; Texte = $(if ($images.Count -gt 1) { "Fond $($i + 1)" } else { 'Fond de la societe' }) }
        }
    }
    if ($Choix.Une) { $options += @{ Fond = 'une'; Image = Get-ImageUne; Texte = 'Windows a la une : photo qui change' } }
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
        $apercu.Add_Click({ $this.Tag.Checked = $true })
        $apercu.SetBounds($x, ($y + (& $px 28)), (& $px 232), (& $px 131))
        $panneau.Controls.AddRange(@($bouton, $apercu))
        $Choix.Boutons += $bouton
    }
    $coche = $Choix.Boutons | Where-Object { $garderUne -and $_.Tag.Fond -eq 'une' } | Select-Object -First 1
    if (-not $coche) { $coche = $Choix.Boutons[0] }
    $coche.Checked = $true
    $panneau.ResumeLayout()
}

# Active Windows a la une par un theme, comme le font les Parametres : le registre seul ne suffit pas.
function Enable-WindowsUne {
    $avant = Get-FondActuel
    Enable-ContenuUne

    # Meme mode clair ou sombre qu'avant
    $couleurs = Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -ErrorAction SilentlyContinue
    $modes = foreach ($nom in 'SystemUsesLightTheme', 'AppsUseLightTheme') { if ($couleurs.$nom -eq 0) { 'Dark' } else { 'Light' } }
    $dossier = if ($Contexte.Donnees) { $Contexte.Donnees } else { $env:TEMP }
    $theme = Join-Path $dossier 'windows-a-la-une.theme'
    $lignes = @(
        '[Theme]', 'DisplayName=Windows a la une', ''
        '[Control Panel\Desktop]', 'Wallpaper=%SystemRoot%\web\wallpaper\spotlight\img50.jpg', 'TileWallpaper=0', 'WallpaperStyle=10', 'WindowsSpotlight=1', ''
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
            $option = ($Choix.Boutons | Where-Object { $_.Checked } | Select-Object -First 1).Tag
            $Choix.Fond = $option.Fond
            if ($option.Fond -eq 'societe') { $Choix.Image = Split-Path -Leaf $option.Image }
            $FenetreEtape.Close()
        } }
        @{ Texte = 'Terminer'; Icone = 0xE8FB; Action = { $Choix.Fond = 'parametres'; $FenetreEtape.Close() } }   # visible apres l'ouverture des Parametres
    ) -Contenu {
        param($fenetre, $px, $y)
        $Choix.Px = $px
        $Choix.Boutons = @()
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
        $nombre = [int]($Choix.Groupes | ForEach-Object { $_.Images.Count } | Measure-Object -Maximum).Maximum + [int]$Choix.Une
        $lignes = [math]::Min(2, [math]::Ceiling($nombre / 3))
        $Choix.Panneau = New-Object System.Windows.Forms.Panel
        $Choix.Panneau.AutoScroll = $true
        $Choix.Panneau.SetBounds((& $px 12), $y, (& $px 736), (& $px (170 * $lignes)))
        $fenetre.Controls.Add($Choix.Panneau)
        Show-Fonds
        $note = New-Object System.Windows.Forms.Label
        $note.Text = $Choix.Note
        $Choix.Label = $note
        $note.ForeColor = Get-Couleur 'ignoree'
        $note.SetBounds((& $px 12), $Choix.Panneau.Bottom, (& $px 716), (& $px 40))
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
    if ($Choix.Fond) { Save-Reponse @{ Fond = $Choix.Fond; Image = $Choix.Image } }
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
    if ($Reponse.Image) { $image = Get-Images @($Reponse.Image) | Select-Object -First 1 }
    else { $image = @(Get-FondsSocietes)[0].Images | Select-Object -First 1 }
    if (-not $image) { Exit-Avertissement 'Image introuvable dans InstallationPCData\fonds-ecran : le fond d''ecran n''a pas change.' }
    $strategie = Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\System' -ErrorAction SilentlyContinue
    if ($strategie.Wallpaper) { Exit-Avertissement 'Le fond d''ecran est impose par une strategie du domaine : il n''a pas change.' }

    Set-Fond $image
    Write-Succes "Fond d'ecran : $(Split-Path -Leaf $image)"
}

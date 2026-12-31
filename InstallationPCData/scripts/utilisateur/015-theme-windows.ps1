# Titre       : Theme Windows
# Questions   : oui
# Si erreur   : continuer
# Delai       : 5
# Nom         : Clair ou sombre
# Groupe      : Mon écran
# Image       : theme
# Bouton      : Choisir les couleurs
# Aide        : Windows en clair ou en sombre, comme vous préférez. Vous pourrez changer plus tard.
#
# Demande a l'utilisateur s'il veut Windows en sombre ou en clair, avec une capture d'exemple de chaque.
# Le sombre est deja mis par 010-profil-default en phase 4 : la premiere fois, il est coche. Ensuite, c'est le theme en place.
# Rien n'est bloque : l'utilisateur peut changer ensuite dans les parametres de Windows.
# Captures : dossier InstallationPCData\exemples.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$Choix = @{ Theme = '' }
$Cle = 'HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
$Valeurs = @('SystemUsesLightTheme', 'AppsUseLightTheme')   # barre des taches et menu Demarrer, puis applications

# sombre, clair, ou texte vide si Windows et les applications n'ont pas le meme
function Get-Theme {
    $clairs = @($Valeurs | Where-Object { [Microsoft.Win32.Registry]::GetValue($Cle, $_, 1) -ne 0 }).Count   # valeur absente : clair
    if ($clairs -eq 0) { return 'sombre' }
    if ($clairs -eq $Valeurs.Count) { return 'clair' }
    return ''
}

# Previent Windows et les applications ouvertes, qui changent alors sans redemarrage
function Send-ChangementTheme {
    $api = Add-Type -Name Theme -Namespace Ipc -PassThru -MemberDefinition @'
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr SendMessageTimeout(IntPtr fenetre, uint message, IntPtr w, string l, uint option, uint delai, out IntPtr resultat);
'@
    $resultat = [IntPtr]::Zero
    [void]$api::SendMessageTimeout([IntPtr]0xFFFF, 0x1A, [IntPtr]::Zero, 'ImmersiveColorSet', 2, 1000, [ref]$resultat)   # WM_SETTINGCHANGE, sans attendre une application bloquee
}

Invoke-Etape -Questions {
    $actuel = Get-Theme
    $Choix.Coche = if ($actuel -and (Get-Valeur 'Theme')) { $actuel } else { 'sombre' }   # Theme : garde quand l'etape a deja ete faite
    $Choix.Options = foreach ($option in @(@{ Theme = 'sombre'; Texte = 'Sombre' }, @{ Theme = 'clair'; Texte = 'Clair' })) {
        if ($option.Theme -eq $actuel) { $option.Texte += ' (deja en place)' }
        $option
    }
    Show-FenetreEtape 'Mon theme Windows' 'Voulez-vous Windows en sombre ou en clair ?' 0xE793 @(
        @{ Texte = 'Choisir'; Icone = 0xE73E; Action = {
            $Choix.Theme = ($Choix.Boutons | Where-Object { $_.Checked } | Select-Object -First 1).Tag
            $FenetreEtape.Close()
        } }
    ) -Contenu {
        param($fenetre, $px, $y)
        $Choix.Boutons = @()
        $x = 12
        foreach ($option in $Choix.Options) {
            $bouton = New-Object System.Windows.Forms.RadioButton
            $bouton.Text = $option.Texte
            $bouton.Tag = $option.Theme
            $bouton.Checked = $option.Theme -eq $Choix.Coche
            $bouton.SetBounds((& $px $x), $y, (& $px 352), (& $px 24))
            $apercu = New-Object System.Windows.Forms.PictureBox
            $apercu.SizeMode = 'Zoom'
            $apercu.BackColor = Get-Couleur 'Panneau'
            $image = Join-Path (Get-DossierRessource 'exemples') "theme-$($option.Theme).jpg"
            if (Test-Path -LiteralPath $image) { $apercu.ImageLocation = $image }   # absente : la question marche sans apercu
            $apercu.Tag = $bouton
            $apercu.Add_Click({ $this.Tag.Checked = $true })
            $apercu.SetBounds((& $px $x), ($bouton.Bottom + (& $px 6)), (& $px 352), (& $px 198))
            $fenetre.Controls.AddRange(@($bouton, $apercu))
            $Choix.Boutons += $bouton
            $x += 364
        }
        $note = New-Object System.Windows.Forms.Label
        $note.Text = 'Vous pourrez changer a tout moment, dans les parametres de Windows.'
        $note.ForeColor = Get-Couleur 'ignoree'
        $note.SetBounds((& $px 12), ($apercu.Bottom + (& $px 12)), (& $px ($x - 24)), (& $px 36))
        $fenetre.Controls.Add($note)
        $Choix.Largeur = & $px $x
        $fenetre.Add_Load({   # plus large que le bouton, pour les apercus
            $droite = $this.Right
            $this.ClientSize = New-Object System.Drawing.Size($Choix.Largeur, $this.ClientSize.Height)
            $this.Left = $droite - $this.Width
        })
        return $note.Bottom + (& $px 4)
    } | Out-Null
    if ($Choix.Theme) { Save-Reponse @{ Theme = $Choix.Theme } }
} -Valide {
    param($Reponse)
    return $Reponse.Theme -in 'sombre', 'clair'
} -Action {
    param($Reponse)
    $change = (Get-Theme) -ne $Reponse.Theme
    if ($change) {
        foreach ($nom in $Valeurs) { Set-Registre $Cle $nom ([int]($Reponse.Theme -eq 'clair')) }
        Send-ChangementTheme
    }
    if ($Contexte.Donnees) { Set-Valeur 'Theme' $Reponse.Theme }
    Write-Succes "Theme Windows : $($Reponse.Theme)$(if (-not $change) { ', deja en place' })"
}

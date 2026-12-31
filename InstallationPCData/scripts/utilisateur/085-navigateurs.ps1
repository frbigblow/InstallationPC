# Titre       : Mots de passe et favoris
# Questions   : oui
# Si erreur   : continuer
# Delai       : 5
# Nom         : Mots de passe et favoris
# Groupe      : Mon travail
# Image       : navigateurs
# Bouton      : Importer mes données
# Aide        : Retrouvez vos mots de passe et vos favoris dans Chrome, Edge ou Firefox.
#
# Un bouton par import, qui ouvre le navigateur sur la bonne page. L'utilisateur y choisit lui-meme son fichier (.csv ou .html) :
# aucun navigateur ne laisse un script importer des mots de passe a sa place.
# Chrome et Edge refusent qu'un programme ouvre leurs pages internes : l'adresse est alors copiee, a coller dans le navigateur.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$Ui = @{ Choix = ''; Ouverts = @(); Rappel = $false }

# Coller : adresse a coller par l'utilisateur, sinon le navigateur l'ouvre tout seul. Consigne : ou cliquer une fois sur la page.
$Navigateurs = @(
    @{ Nom = 'Chrome'; Exe = 'chrome.exe'; Coller = $true
       Mdp = @{ Page = 'chrome://password-manager/settings'; Consigne = 'A la ligne Importer des mots de passe, cliquez sur Selectionner un fichier, puis choisissez votre .csv.' }
       Fav = @{ Page = 'chrome://settings/importData'; Consigne = 'Dans la liste, choisissez Fichier HTML contenant les favoris, puis votre .html.' } }
    @{ Nom = 'Edge'; Exe = 'msedge.exe'; Coller = $true
       Mdp = @{ Page = 'edge://settings/profiles/importBrowsingData'; Consigne = 'A la ligne Importer les mots de passe maintenant, cliquez sur le bouton, puis choisissez votre .csv.' }
       Fav = @{ Page = 'edge://settings/profiles/importBrowsingData'; Consigne = 'A la ligne Importer les donnees du navigateur maintenant, cliquez sur le bouton, choisissez les favoris d''un fichier HTML, puis votre .html.' } }
    @{ Nom = 'Firefox'; Exe = 'firefox.exe'; Coller = $false
       Mdp = @{ Page = 'about:preferences#general-migrate'; Consigne = 'Dans la petite fenetre Importer, choisissez les mots de passe d''un fichier CSV, puis votre .csv.' }
       Fav = @{ Page = 'about:preferences#general-migrate'; Consigne = 'Dans la petite fenetre Importer, choisissez les marque-pages d''un fichier HTML, puis votre .html.' } }
)

# Installe pour tout le PC, sinon pour cet utilisateur seulement
function Find-Navigateur([string]$Exe) {
    $chemin = Find-Programme $Exe
    if ($chemin) { return $chemin }
    $chemin = ([string][Microsoft.Win32.Registry]::GetValue("HKEY_CURRENT_USER\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$Exe", '', '')).Trim('"')
    if ($chemin -and (Test-Path -LiteralPath $chemin -PathType Leaf)) { return $chemin }
    return ''
}

function New-Texte([string]$Texte, [int]$X, [int]$Y, [int]$Largeur, [int]$Hauteur, [string]$Couleur) {
    $label = New-Object System.Windows.Forms.Label
    $label.Text = $Texte
    $label.UseMnemonic = $false
    $label.ForeColor = Get-Couleur $Couleur
    $label.SetBounds($X, $Y, $Largeur, $Hauteur)
    return $label
}

function Open-Import($Import) {
    $navigateur = $Import.Navigateur
    $page = $Import.Import.Page
    $consigne = $Import.Import.Consigne
    if ($navigateur.Coller) {
        [System.Windows.Forms.Clipboard]::SetDataObject($page, $true, 10, 100)   # reste apres la fermeture ; 10 essais si le presse-papiers est occupe
        $Ui.Copie.Text = "Copie dans votre presse-papiers : $page"
        $Ui.Consigne.Text = "1. Dans $($navigateur.Nom), cliquez dans la barre d'adresse, tout en haut.`n2. Appuyez sur Ctrl + V, puis sur Entree.`n3. $consigne"
        Start-Process -FilePath $navigateur.Chemin -ArgumentList '--no-first-run', '--new-window', 'about:blank'
    } else {
        $Ui.Copie.Text = ''
        $Ui.Consigne.Text = "La page s'ouvre dans $($navigateur.Nom), rien a coller. S'il vous souhaite la bienvenue, cliquez d'abord sur Continuer.`n$consigne"
        Start-Process -FilePath $navigateur.Chemin -ArgumentList $page
    }
    $Ui.Consigne.ForeColor = Get-Couleur 'Texte'
    $Ui.Ouverts = @($Ui.Ouverts + $Import.Nom | Select-Object -Unique)
    if ($Import.Mdp) { $Ui.Rappel = $true }
    # En bas a droite, devant : la consigne reste lisible a cote du navigateur
    $zone = [System.Windows.Forms.Screen]::FromControl($FenetreEtape).WorkingArea
    $FenetreEtape.TopMost = $true
    $FenetreEtape.Location = New-Object System.Drawing.Point(($zone.Right - $FenetreEtape.Width - 12), ($zone.Bottom - $FenetreEtape.Height - 12))
}

Invoke-Etape -Questions {
    foreach ($navigateur in $Navigateurs) { $navigateur.Chemin = Find-Navigateur $navigateur.Exe }
    Show-FenetreEtape 'Mes mots de passe et favoris' 'Vous avez un fichier de mots de passe (.csv) ou de favoris (.html) ? Cliquez sur le bouton de votre navigateur pour l''importer.' 0xE8D7 @(
        @{ Texte = 'Terminer'; Icone = 0xE73E; Action = {
            if ($Ui.Rappel) {   # une seule fois, puis le bouton ferme la fenetre
                $Ui.Rappel = $false
                $Ui.Copie.Text = ''
                $Ui.Consigne.Text = "Pensez a supprimer votre fichier .csv une fois l'import fait, et a vider la corbeille : vos mots de passe y sont lisibles par tous.`nCliquez encore sur Terminer pour fermer."
                $Ui.Consigne.ForeColor = Get-Couleur 'attention'
                return
            }
            $Ui.Choix = 'vu'
            $FenetreEtape.Close()
        } }
        @{ Texte = 'Rien a importer'; Icone = 0xE711; Action = { $Ui.Choix = 'rien'; $FenetreEtape.Close() } }
    ) -Contenu {
        param($fenetre, $px, $y)
        foreach ($navigateur in $Navigateurs) {
            $fenetre.Controls.Add((New-Texte $navigateur.Nom (& $px 12) ($y + (& $px 8)) (& $px 70) (& $px 20) $(if ($navigateur.Chemin) { 'Texte' } else { 'ignoree' })))
            $x = 84
            foreach ($genre in 'Mdp', 'Fav') {
                $bouton = New-Object System.Windows.Forms.Button
                $bouton.Text = if ($genre -eq 'Mdp') { 'Mots de passe (.csv)' } else { 'Favoris (.html)' }
                $bouton.AccessibleName = "$($navigateur.Nom) : $($bouton.Text)"
                $bouton.FlatStyle = 'Flat'
                $bouton.BackColor = Get-Couleur 'Bouton'
                $bouton.FlatAppearance.MouseOverBackColor = Get-Couleur 'Survol'
                $bouton.Enabled = [bool]$navigateur.Chemin
                $bouton.Tag = @{ Navigateur = $navigateur; Import = $navigateur[$genre]; Mdp = $genre -eq 'Mdp'; Nom = $bouton.AccessibleName }
                $bouton.SetBounds((& $px $x), $y, (& $px 150), (& $px 34))
                $bouton.Add_Click({
                    try { Open-Import $this.Tag }
                    catch { $Ui.Consigne.Text = "Impossible d'ouvrir $($this.Tag.Navigateur.Nom) : $($_.Exception.Message)"; $Ui.Consigne.ForeColor = Get-Couleur 'attention' }
                })
                $fenetre.Controls.Add($bouton)
                $x += 158
            }
            if (-not $navigateur.Chemin) { $fenetre.Controls.Add((New-Texte 'Pas installe' (& $px 400) ($y + (& $px 8)) (& $px 90) (& $px 20) 'ignoree')) }
            $y += & $px 42
        }
        $y += & $px 6
        $Ui.Copie = New-Texte '' (& $px 12) $y (& $px 476) (& $px 20) 'ok'
        $Ui.Copie.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9)
        $Ui.Consigne = New-Texte 'Un bouton ouvre le navigateur, et la marche a suivre s''affiche ici.' (& $px 12) ($y + (& $px 24)) (& $px 476) (& $px 88) 'ignoree'
        $fenetre.Controls.AddRange(@($Ui.Copie, $Ui.Consigne))
        $Ui.Largeur = & $px 500
        $fenetre.Add_Load({ $this.ClientSize = New-Object System.Drawing.Size($Ui.Largeur, $this.ClientSize.Height) })   # plus large que les deux boutons du bas
        return $y + (& $px 120)
    } | Out-Null
    if ($Ui.Choix) { Save-Reponse @{ Navigateurs = $Ui.Choix; Ouverts = $Ui.Ouverts } }
} -Valide {
    param($Reponse)
    return $Contexte.Mode -ne 'questions' -and [bool]$Reponse.PSObject.Properties['Navigateurs']   # Tout lancer : toujours montrer la fenetre
} -Action {
    param($Reponse)
    $ouverts = @($Reponse.Ouverts | Where-Object { $_ })
    if ($Reponse.Navigateurs -eq 'rien' -or -not $ouverts) { Exit-Ignoree 'Rien a importer dans les navigateurs, dit par l''utilisateur.' }
    Write-Succes "Pages d'import ouvertes : $($ouverts -join ', '). L'import lui-meme n'est pas verifie."
}

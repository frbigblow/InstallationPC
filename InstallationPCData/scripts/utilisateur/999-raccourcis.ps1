# Titre       : Raccourcis du Bureau
# Questions   : oui
# Si erreur   : continuer
# Delai       : 5
# Nom         : Raccourcis
# Groupe      : Mon écran
# Image       : raccourcis
# Bouton      : Choisir mes raccourcis
# Aide        : Choisissez les raccourcis que vous voulez sur votre Bureau.
#
# Toujours la derniere etape : elle propose ce que les autres ont installe.
# Demande a l'utilisateur les raccourcis qu'il veut sur son Bureau, ajoute ceux qui manquent et met a la corbeille ceux qu'il decoche.
#   Outlook  : une case et le choix de la version.
#   Le reste : rubrique Raccourcis de reglages.json, une ligne par logiciel. Un logiciel absent du PC n'est pas propose.
# Un raccourci est reconnu par ce qu'il ouvre, pas par son nom. Les autres icones et les fichiers ne sont jamais touches.
# Un raccourci pose pour tout le PC (Bureau public) ne peut pas etre retire sans droits administrateur : voir phase 4, 050-nettoyage-bureau.
# Peut etre relancee sans risque : la fenetre montre alors ce qui est sur le Bureau.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$NomsOutlook = [ordered]@{ pwa = 'Outlook web'; store = 'Outlook (nouveau)'; classique = 'Outlook classique' }   # aussi le nom du raccourci
$Choix       = @{ Reponse = $null }

# --- Lecture du Bureau
# Lu dans le registre : OneDrive peut deplacer le Bureau, et [Environment]::GetFolderPath garde l'ancien chemin tant que le programme est ouvert.
function Get-Bureau {
    $chemin = [string](Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders').Desktop
    if ($chemin -and (Test-Path -LiteralPath $chemin -PathType Container)) { return $chemin }
    return [Environment]::GetFolderPath('Desktop')
}

# Raccourcis du Bureau de l'utilisateur, puis de celui de tout le PC (Commun)
function Get-RaccourcisBureau {
    $shell = New-Object -ComObject WScript.Shell
    $explorateur = New-Object -ComObject Shell.Application
    $commun = [Environment]::GetFolderPath('CommonDesktopDirectory')
    foreach ($dossier in (Get-Bureau), $commun) {
        foreach ($fichier in @(Get-ChildItem -LiteralPath $dossier -Filter '*.lnk' -ErrorAction SilentlyContinue)) {
            $lien = $shell.CreateShortcut($fichier.FullName)
            $paquet = ''
            if (-not $lien.TargetPath) {   # application du Store
                try { $paquet = [string]$explorateur.NameSpace($dossier).ParseName($fichier.Name).GetLink.Target.Path } catch { }
            }
            [pscustomobject]@{ Fichier = $fichier.FullName; Commun = $dossier -eq $commun; Cible = [string]$lien.TargetPath; Arguments = ([string]$lien.Arguments).Trim(); Paquet = $paquet }
        }
    }
}

# $Cle : pwa, store, classique, ou le champ Programme des reglages.
# Un raccourci avec des options est celui de l'utilisateur, par exemple un site ouvert par Chrome : il n'est pas reconnu.
# Exceptions : le profil des navigateurs, ce que Chrome et Edge notent dans leurs propres raccourcis, et /recycle pour Outlook.
function Test-Raccourci($Raccourci, [string]$Cle) {
    switch ($Cle) {
        'pwa'   { return (Test-AppliOutlookWeb $Raccourci.Arguments) -or $Raccourci.Arguments -match '^(--app=)?https://outlook\.(cloud\.microsoft|office\.com|office365\.com)/\S*$' }
        'store' { return $Raccourci.Paquet -like 'Microsoft.OutlookForWindows_*' }
        'classique' { $Cle = 'OUTLOOK.EXE' }
    }
    if ($Raccourci.Arguments -notmatch '^((--profile-directory=("[^"]*"|\S+)|--source-shortcut-location=\S+|/recycle)\s*)*$') { return $false }
    $Cle = [Environment]::ExpandEnvironmentVariables($Cle)
    if ($Cle -like '*\*') { return $Raccourci.Cible -eq $Cle }
    return $Raccourci.Cible -like "*\$Cle"
}

# --- Logiciels proposes
# Champ Programme : nom d'un .exe connu de Windows (App Paths), ou chemin complet, avec des variables comme %ProgramFiles%
function Get-CheminProgramme([string]$Programme) {
    $Programme = [Environment]::ExpandEnvironmentVariables($Programme)
    if ($Programme -notlike '*\*') { return Find-Programme $Programme }
    if (Test-Path -LiteralPath $Programme -PathType Leaf) { return $Programme }
    return ''
}

function Get-Logiciels {
    foreach ($logiciel in @(Get-Reglage 'Raccourcis')) {
        if (-not $logiciel.Nom -or -not $logiciel.Programme) { continue }
        $chemin = Get-CheminProgramme $logiciel.Programme
        if ($chemin) { @{ Nom = [string]$logiciel.Nom; Cle = [string]$logiciel.Programme; Chemin = $chemin } }
        else { Write-Detail "Absent de ce PC, pas propose : $($logiciel.Nom)" }
    }
}

# Outlook choisi a l'etape Mail. "Tout lancer" pose toutes les questions avant de travailler : la reponse compte donc avant la valeur gardee.
function Get-ChoixMail {
    if (-not $Contexte.Donnees) { return '' }
    $reponse = Join-Path $Contexte.Donnees "reponses\phase$($Contexte.Phase)_050-outlook.json"
    if (Test-Path -LiteralPath $reponse) {
        try { return [string]([System.IO.File]::ReadAllText($reponse) | ConvertFrom-Json).Outlook } catch { }
    }
    return [string](Get-Valeur 'Outlook')
}

# --- Changements sur le Bureau
function New-Raccourci([string]$Nom, [string]$Cible, [string]$Arguments = '', [string]$Copie = '') {
    $base = Join-Path (Get-Bureau) ($Nom -replace '[\\/:*?"<>|]', ' ')
    $chemin = "$base.lnk"
    for ($i = 2; Test-Path -LiteralPath $chemin; $i++) { $chemin = "$base ($i).lnk" }   # meme nom, mais ouvre autre chose : garde
    if ($Copie) { Copy-Item -LiteralPath $Copie -Destination $chemin }
    else {
        $lien = (New-Object -ComObject WScript.Shell).CreateShortcut($chemin)
        $lien.TargetPath = $Cible
        $lien.Arguments = $Arguments
        if ($Cible -like '?:\*') { $lien.WorkingDirectory = Split-Path -Parent $Cible }
        $lien.Save()
    }
    Write-Succes "Ajoute : $(Split-Path -Leaf $chemin)"
}

function Remove-Raccourci($Raccourci) {
    $nom = Split-Path -Leaf $Raccourci.Fichier
    if ($Raccourci.Commun) { Write-Info "Pose pour tout le PC, laisse : $nom"; return }
    Add-Type -AssemblyName Microsoft.VisualBasic
    [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($Raccourci.Fichier, 'OnlyErrorDialogs', 'SendToRecycleBin')
    Write-Succes "Mis a la corbeille : $nom"
}

function Add-RaccourciOutlook([string]$Outlook) {
    $nom = $NomsOutlook[$Outlook]
    switch ($Outlook) {
        'pwa' {
            $pwa = Find-Pwa
            $navigateur = Get-NavigateurParDefaut
            if ($pwa) { New-Raccourci $nom -Copie $pwa }   # celui du navigateur, avec l'icone d'Outlook
            elseif (-not $navigateur) { throw 'pas de navigateur par defaut.' }
            elseif (@('msedge.exe', 'chrome.exe') -contains (Split-Path -Leaf $navigateur)) { New-Raccourci $nom $navigateur "--app=$AdresseOutlook" }   # fenetre sans barre d'adresse
            else { New-Raccourci $nom $navigateur $AdresseOutlook }
        }
        'store' {
            $paquet = Get-PaquetOutlook
            if (-not $paquet) { throw 'cet Outlook n''est pas installe.' }
            $appli = @((Get-AppxPackageManifest -Package $paquet).Package.Applications.Application)[0].Id
            New-Raccourci $nom "shell:AppsFolder\$($paquet.PackageFamilyName)!$appli"
        }
        'classique' {
            $programme = Find-Programme 'OUTLOOK.EXE'
            if (-not $programme) { throw 'cet Outlook n''est pas installe.' }
            New-Raccourci $nom $programme
        }
    }
}

# Met un element dans l'etat voulu. Un echec donne un avertissement, les autres continuent.
function Set-Element([string]$Nom, [bool]$Voulu, [object[]]$Presents, [scriptblock]$Ajout) {
    try {
        if (-not $Voulu) { foreach ($raccourci in $Presents) { Remove-Raccourci $raccourci } }
        elseif ($Presents.Count) { Write-Info "Deja sur le Bureau : $Nom" }
        else { & $Ajout }
    }
    catch { Write-Attention "$Nom : $($_.Exception.Message)" }
}

Invoke-Etape -Questions {
    $presents = @(Get-RaccourcisBureau)
    $premiere = -not ($Contexte.Donnees -and (Get-Valeur 'Raccourcis'))
    $mail = Get-ChoixMail
    $navigateur = if ($premiere) { Get-NavigateurParDefaut } else { '' }

    # Lignes de la fenetre : Outlook, puis les logiciels
    $versions = @('pwa')
    if ($mail -eq 'store' -or (Get-PaquetOutlook)) { $versions += 'store' }
    if (Find-Programme 'OUTLOOK.EXE') { $versions += 'classique' }
    $surBureau = $versions | Where-Object { $cle = $_; @($presents | Where-Object { Test-Raccourci $_ $cle }).Count } | Select-Object -First 1
    $version = @(@($surBureau, $mail, 'pwa') | Where-Object { $versions -contains $_ })[0]
    $lignes = @(@{ Nom = 'Outlook'; Versions = $versions; Version = $version; Coche = [bool]$surBureau -or ($premiere -and $versions -contains $mail) })
    foreach ($logiciel in @(Get-Logiciels)) {
        $trouves = @($presents | Where-Object { Test-Raccourci $_ $logiciel.Cle })
        $lignes += @{
            Nom   = $logiciel.Nom
            Coche = $trouves.Count -gt 0 -or ($navigateur -and $navigateur -eq $logiciel.Chemin)
            Fixe  = @($trouves | Where-Object { $_.Commun }).Count -gt 0
        }
    }
    $Choix.Lignes = $lignes

    Show-FenetreEtape 'Mes raccourcis' 'Quels raccourcis voulez-vous sur votre Bureau ?' 0xE71B @(
        @{ Texte = 'Valider'; Icone = 0xE73E; Action = {
            $outlook = $Choix.Lignes[0]
            $Choix.Reponse = @{
                Outlook   = $(if ($outlook.Case.Checked) { $outlook.Versions[$outlook.Liste.SelectedIndex] } else { '' })
                Logiciels = @($Choix.Lignes | Select-Object -Skip 1 | Where-Object { $_.Case.Checked } | ForEach-Object { $_.Nom })
            }
            $FenetreEtape.Close()
        } }
        @{ Texte = 'Ne rien changer'; Action = { $Choix.Reponse = @{ Garder = $true }; $FenetreEtape.Close() } }
    ) -Contenu {
        param($fenetre, $px, $y)
        $cadre = New-Object System.Windows.Forms.Panel
        $cadre.AutoScroll = $true   # au-dela de 11 lignes, la liste defile
        $cadre.SetBounds((& $px 12), $y, (& $px 372), (& $px (34 * [math]::Min(11, $Choix.Lignes.Count))))
        $fenetre.Controls.Add($cadre)
        $haut = 0
        foreach ($ligne in $Choix.Lignes) {
            $case = New-Object System.Windows.Forms.CheckBox
            $case.Text = $ligne.Nom
            $case.Checked = [bool]$ligne.Coche
            $case.SetBounds((& $px 4), $haut, (& $px $(if ($ligne.Versions) { 120 } else { 340 })), (& $px 30))
            if ($ligne.Fixe) {   # AutoCheck et non Enabled : un texte desactive est illisible en sombre
                $case.Text += ' (pour tout le PC)'
                $case.AutoCheck = $false
                $case.ForeColor = Get-Couleur 'ignoree'
            }
            $cadre.Controls.Add($case)
            $ligne.Case = $case
            if ($ligne.Versions) {
                $liste = New-Object System.Windows.Forms.ComboBox
                $liste.AccessibleName = 'Version d''Outlook'
                $liste.DropDownStyle = 'DropDownList'
                $liste.FlatStyle = 'Flat'
                $liste.BackColor = Get-Couleur 'Bouton'
                $liste.ForeColor = Get-Couleur 'Texte'
                $liste.SetBounds((& $px 128), ($haut + (& $px 3)), (& $px 220), (& $px 24))
                foreach ($version in $ligne.Versions) { [void]$liste.Items.Add($NomsOutlook[$version]) }
                $liste.SelectedIndex = [array]::IndexOf($ligne.Versions, $ligne.Version)
                $liste.Tag = $case
                $liste.Add_SelectionChangeCommitted({ $this.Tag.Checked = $true })
                $cadre.Controls.Add($liste)
                $ligne.Liste = $liste
            }
            $haut += & $px 34
        }
        return $cadre.Bottom + (& $px 10)
    } | Out-Null
    if ($Choix.Reponse) { Save-Reponse $Choix.Reponse }
} -Action {
    param($Reponse)
    if ($Reponse.Garder) { Exit-Ignoree 'L''utilisateur garde son Bureau comme il est.' }
    $presents = @(Get-RaccourcisBureau)

    # Une seule version d'Outlook sur le Bureau : celle choisie
    $pwa = Find-Pwa
    $navigateur = Get-NavigateurParDefaut
    foreach ($version in $NomsOutlook.Keys) {
        $trouves = @($presents | Where-Object { Test-Raccourci $_ $version })
        if ($version -eq 'pwa' -and $Reponse.Outlook -eq 'pwa' -and $navigateur) {
            # Remplace s'il ouvre un autre navigateur que celui par defaut, ou encore la page alors que l'application est installee
            $anciens = @($trouves | Where-Object { -not $_.Commun -and ((Split-Path -Parent $_.Cible) -ne (Split-Path -Parent $navigateur) -or ($pwa -and -not (Test-AppliOutlookWeb $_.Arguments))) })
            if ($anciens.Count) {
                Set-Element $NomsOutlook[$version] $false $anciens
                $trouves = @($trouves | Where-Object { $anciens -notcontains $_ })
            }
        }
        Set-Element $NomsOutlook[$version] ($version -eq $Reponse.Outlook) $trouves { Add-RaccourciOutlook $version }
    }
    foreach ($logiciel in @(Get-Logiciels)) {
        $trouves = @($presents | Where-Object { Test-Raccourci $_ $logiciel.Cle })
        Set-Element $logiciel.Nom ($Reponse.Logiciels -contains $logiciel.Nom) $trouves { New-Raccourci $logiciel.Nom $logiciel.Chemin }
    }
    if ($Contexte.Donnees) { Set-Valeur 'Raccourcis' 'choisis' }   # la prochaine fois, la fenetre montre le Bureau tel qu'il est
    Write-Succes 'Raccourcis du Bureau a jour.'
}

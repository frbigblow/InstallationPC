# _commun.ps1 - Outils partages par toutes les etapes. Sans accents, volontairement.
#
# Utilisation dans une etape :
#   . (Join-Path $PSScriptRoot '..\_commun.ps1')
#   Invoke-Etape {
#       Write-Info 'Je travaille'
#       Exit-Redemarrage 'Nom du PC change'
#   }
#
# Une etape qui a une question ajoute "# Questions : oui" a son en-tete et un bloc -Questions, voir Invoke-Etape.

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }

# Contexte fourni par InstallationPC (vide si l'etape est lancee seule)
$Contexte = @{
    Racine  = $env:IPC_RACINE      # dossier du programme
    Donnees = $env:IPC_DONNEES     # dossier de donnees
    Ressources = $env:IPC_RESSOURCES   # InstallationPCData du programme : images, logiciels... (en mode utilisateur, Donnees est dans le profil)
    Phase   = $env:IPC_PHASE
    Etape   = $env:IPC_ETAPE
    Essai   = $env:IPC_ESSAI       # 2 ou plus : l'etape a deja ete lancee
    SidTemp = $env:IPC_SID_TEMP    # compte qui a fait la phase 1
    Mode    = $env:IPC_MODE        # 'questions' au debut de la phase, 'travail' ensuite
    Auto    = [int]"0$($env:IPC_AUTO)"   # mode automatique : secondes avant de fermer une fenetre terminee, 0 = attendre
}

# --- Messages (une ligne = un niveau, lu par InstallationPC)
function Write-Ligne([string]$Niveau, [string]$Texte) {
    foreach ($ligne in ($Texte -split "\r?\n")) {
        if ($ligne.Trim()) { [Console]::Out.WriteLine("[$Niveau] $ligne") }
    }
    [Console]::Out.Flush()
}
function Write-Detail([string]$Texte)    { Write-Ligne 'DEBUG' $Texte }
function Write-Info([string]$Texte)      { Write-Ligne 'INFO' $Texte }
function Write-Succes([string]$Texte)    { Write-Ligne 'OK' $Texte }
function Write-Attention([string]$Texte) { Write-Ligne 'ATTENTION' $Texte }   # l'etape finira en avertissement
function Write-Erreur([string]$Texte)    { Write-Ligne 'ERREUR' $Texte }
function Write-Avancement([int]$Pourcent, [string]$Texte) { Write-Ligne 'PROGRES' "$Pourcent $Texte" }

# --- Fins possibles d'une etape
function Exit-Avertissement([string]$Texte) { Write-Attention $Texte; exit 101 }   # non bloquant
function Exit-Ignoree([string]$Texte)       { Write-Info $Texte; exit 102 }        # rien a faire ici
function Exit-Erreur([string]$Texte)        { Write-Erreur $Texte; exit 1 }        # bloquant, sauf "Si erreur : continuer"
function Exit-Redemarrage([string]$Texte)   { Write-Info $Texte; exit 3010 }       # reussi, redemarrer puis passer a la suite
function Exit-Reprise([string]$Texte)       { Write-Info $Texte; exit 103 }        # redemarrer puis relancer cette etape

# Mot de passe refuse : InstallationPC le redemande une fois, puis relance l'etape
function Exit-Refus([string]$Nom) { Write-Ligne 'REFUS' $Nom; exit 104 }

# Prevenir qu'une fenetre attend quelqu'un : le programme sonne en boucle jusqu'a Stop-Sonnerie ou la fin de l'etape.
# Deja fait par Show-FenetreEtape et Show-FenetreCases. A appeler seulement pour une fenetre ouverte autrement.
function Start-Sonnerie { if ($env:IPC_SONNERIE) { Write-Ligne 'SONNERIE' 'debut' } }
function Stop-Sonnerie  { if ($env:IPC_SONNERIE) { Write-Ligne 'SONNERIE' 'fin' } }

# Popup pour les etapes de test. $Boutons : 'OK' ou 'YesNoCancel'. Retourne 'OK', 'Yes', 'No' ou 'Cancel'.
function Show-PopupTest([string]$Texte, [string]$Boutons = 'OK') {
    Add-Type -AssemblyName System.Windows.Forms
    $devant = New-Object System.Windows.Forms.Form   # invisible, garde le popup au premier plan
    $devant.TopMost = $true
    $titre = "TEST - phase $($Contexte.Phase) - $($Contexte.Etape)"
    $reponse = [System.Windows.Forms.MessageBox]::Show($devant, $Texte, $titre, $Boutons, 'Information')
    $devant.Dispose()
    return [string]$reponse
}

# --- Fenetre d'une etape, seulement si elle a des boutons ou une question. Meme style pour toutes.
# Icones : police "Segoe MDL2 Assets", presente dans Windows 10 et 11. Codes : https://learn.microsoft.com/windows/apps/design/style/segoe-ui-symbol-font
$CouleursFenetre = @{
    Fond = '#1E1E1E'; Panneau = '#252526'; Bouton = '#333337'; Survol = '#3E3E44'; Texte = '#F1F1F1'; Icone = '#4CA6FF'
    ok = '#6CCB5F'; attention = '#FFC83D'; erreur = '#FF7B72'; encours = '#4CA6FF'; attente = '#F1F1F1'; ignoree = '#A0A0A0'   # niveaux des lignes
}
if ($env:IPC_COULEURS -eq 'clair') {   # "Configurer mon poste" en clair
    $CouleursFenetre = @{
        Fond = '#EAF0F4'; Panneau = '#FFFFFF'; Bouton = '#FFFFFF'; Survol = '#DCE7ED'; Texte = '#22313A'; Icone = '#1B6CB8'
        ok = '#0F6B45'; attention = '#9A4B00'; erreur = '#B3261E'; encours = '#1B6CB8'; attente = '#22313A'; ignoree = '#465A66'
    }
}
$FenetreEtape = $null   # fenetre ouverte, pour servir de parent a une autre

function Get-Couleur([string]$Nom) { return [System.Drawing.ColorTranslator]::FromHtml($CouleursFenetre[$Nom]) }

function New-ImageIcone([int]$Code, [int]$Taille) {
    $image = New-Object System.Drawing.Bitmap($Taille, $Taille)
    $dessin = [System.Drawing.Graphics]::FromImage($image)
    $dessin.TextRenderingHint = 'AntiAliasGridFit'
    $police = New-Object System.Drawing.Font('Segoe MDL2 Assets', [single]($Taille * 0.8), [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
    $pinceau = New-Object System.Drawing.SolidBrush((Get-Couleur 'Icone'))
    $format = New-Object System.Drawing.StringFormat
    $format.Alignment = 'Center'
    $format.LineAlignment = 'Center'
    $dessin.DrawString([string][char]$Code, $police, $pinceau, (New-Object System.Drawing.RectangleF(0, 0, $Taille, $Taille)), $format)
    foreach ($objet in @($format, $pinceau, $police, $dessin)) { $objet.Dispose() }
    return $image
}

# Avancement affiche par une fenetre ouverte avec -Suivi. L'etape l'ecrit, la fenetre le relit.
#   $Lignes : @{ Nom; Genre; Etat; Niveau } ; niveaux : attente, encours, ok, attention, erreur, ignoree
#   $Fini      : le travail est termine, la fenetre passe devant et invite a la fermer
#   $Fermeture : secondes avant qu'elle se ferme seule, 0 = attendre un clic. Un clic dans la liste arrete ce compte a rebours.
#   $Alerte    : termine avec un avertissement
function Write-SuiviFenetre([string]$Fichier, [string]$Texte, [int]$Pourcent, [object[]]$Lignes, [bool]$Fini = $false, [int]$Fermeture = 0, [bool]$Alerte = $true) {
    $json = @{ Texte = $Texte; Pourcent = $Pourcent; Lignes = @($Lignes); Fini = $Fini; Fermeture = $Fermeture; Alerte = $Alerte } | ConvertTo-Json -Depth 4
    for ($i = 0; $i -lt 20; $i++) {
        try { [System.IO.File]::WriteAllText($Fichier, $json); return } catch { Start-Sleep -Milliseconds 50 }   # en cours de lecture
    }
}

# Relit le suivi s'il a change, et ferme la fenetre a la fin du compte a rebours
function Update-FenetreEtape($Ui) {
    if ($Ui.Limite) {
        $reste = [math]::Ceiling(($Ui.Limite - [DateTime]::UtcNow).TotalSeconds)
        if ($reste -le 0) { $FenetreEtape.Close(); return }
        $Ui.Fermer.Text = "Fermer ($reste s)"
    }
    try {
        $date = [System.IO.File]::GetLastWriteTimeUtc($Ui.Fichier)
        if ($date -eq $Ui.Date) { return }
        $suivi = [System.IO.File]::ReadAllText($Ui.Fichier) | ConvertFrom-Json
    } catch { return }   # en cours d'ecriture : relu au prochain passage
    if (-not $suivi) { return }
    $Ui.Date = $date
    $Ui.Texte.Text = $suivi.Texte
    $Ui.Barre.Width = [int]($Ui.Barre.Parent.Width * [math]::Min(100, $suivi.Pourcent) / 100)
    $Ui.Liste.BeginUpdate()
    $Ui.Liste.Items.Clear()
    foreach ($ligne in @($suivi.Lignes)) {
        $item = $Ui.Liste.Items.Add([string]$ligne.Nom)
        [void]$item.SubItems.Add([string]$ligne.Genre)
        [void]$item.SubItems.Add([string]$ligne.Etat)
        $item.ToolTipText = [string]$ligne.Nom
        $item.ForeColor = Get-Couleur $ligne.Niveau
        if ($ligne.Niveau -eq 'encours') { $item.EnsureVisible() }
    }
    $Ui.Liste.EndUpdate()
    if ($suivi.Fini -and -not $Ui.Fini) {
        $Ui.Fini = $true
        $Ui.Fermer.Text = 'Fermer et continuer'
        if ($suivi.Fermeture -gt 0) { $Ui.Limite = [DateTime]::UtcNow.AddSeconds($suivi.Fermeture) }
        $Ui.Texte.ForeColor = Get-Couleur $(if ($suivi.Alerte) { 'attention' } else { 'ok' })
        $FenetreEtape.WindowState = 'Normal'
        $FenetreEtape.TopMost = $true    # passe devant, sans y rester
        $FenetreEtape.TopMost = $false
    }
}

# Ouvre une fenetre en bas a droite et attend sa fermeture. Une erreur dans une action est affichee.
# $Suivi : fichier ecrit par Write-SuiviFenetre. La fenetre montre alors un avancement, une liste et un bouton Fermer.
# $Icone : icone de la fenetre dans la barre des taches, separee de celle du programme.
# $Contenu : ajoute des champs entre le texte et les boutons. Recoit la fenetre, $px et la hauteur deja prise, retourne la nouvelle.
#            Un bouton se retrouve ensuite par son texte : $FenetreEtape.Controls['Ouvrir'] (voir 040-hostname.ps1).
#   Show-FenetreEtape 'Titre' 'Texte' 0xE895 @( @{ Texte = 'Ouvrir'; Icone = 0xE895; Action = { ... } } )
# Le programme sonne tant que la fenetre est ouverte, sauf avec -Suivi.
# Une etape qui continue de travailler pendant ce temps la lance dans un processus a part (voir 030-windows-update.ps1).
function Show-FenetreEtape([string]$Titre, [string]$Texte, [int]$Icone, [object[]]$Boutons, [string]$Suivi = '', [scriptblock]$Contenu = $null) {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    try {
        $api = Add-Type -Name Fenetre -Namespace Ipc -PassThru -MemberDefinition @'
[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
[DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SetCurrentProcessExplicitAppUserModelID(string id);
[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr h, int attribut, ref int valeur, int taille);
'@
        [void]$api::SetProcessDPIAware()
        [void]$api::SetCurrentProcessExplicitAppUserModelID("InstallationPC.Etape.$($Titre -replace '\W')")   # pas groupee avec le programme
    } catch { }   # sans cela, la fenetre marche quand meme
    [System.Windows.Forms.Application]::EnableVisualStyles()
    $ecran = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
    $echelle = $ecran.DpiX / 96
    $ecran.Dispose()
    $px = { param($n) [int][math]::Round($n * $echelle) }

    $fenetre = New-Object System.Windows.Forms.Form
    $script:FenetreEtape = $fenetre
    $fenetre.Text = "InstallationPC - $Titre"
    $fenetre.AutoScaleMode = 'None'
    $fenetre.Font = New-Object System.Drawing.Font('Segoe UI', 9)
    $fenetre.FormBorderStyle = 'FixedDialog'
    $fenetre.MaximizeBox = $false
    $fenetre.TopMost = $true
    $fenetre.StartPosition = 'Manual'
    if ($env:IPC_COULEURS) {   # barre de titre comme "Configurer mon poste"
        $fenetre.Add_HandleCreated({
            try {
                $sombre = [int]($env:IPC_COULEURS -eq 'sombre')
                foreach ($attribut in 20, 19) { if ([Ipc.Fenetre]::DwmSetWindowAttribute($this.Handle, $attribut, [ref]$sombre, 4) -eq 0) { break } }   # 19 : anciens Windows 10
            } catch { }
        })
    }
    $fenetre.BackColor = Get-Couleur 'Fond'
    $fenetre.ForeColor = Get-Couleur 'Texte'
    $fenetre.Icon = [System.Drawing.Icon]::FromHandle((New-ImageIcone $Icone 48).GetHicon())

    if ($Suivi) { $Boutons += @{ Texte = 'Fermer'; Icone = 0xE8BB; Action = { $FenetreEtape.Close() } } }
    $largeur = [math]::Max($(if ($Suivi) { 720 } else { 360 }), 12 + 192 * $Boutons.Count)
    $label = New-Object System.Windows.Forms.Label
    $label.Text = $Texte
    $label.MaximumSize = New-Object System.Drawing.Size((& $px ($largeur - 24)), 0)
    $label.AutoSize = $true
    $label.Location = New-Object System.Drawing.Point((& $px 12), (& $px 12))
    $fenetre.Controls.Add($label)
    $y = $label.Top + $label.PreferredHeight + (& $px 12)
    if ($Suivi) {
        $label.AutoSize = $false
        $label.AutoEllipsis = $true   # texte complet en infobulle
        $label.Size = New-Object System.Drawing.Size((& $px ($largeur - 24)), (& $px 50))
        $fond = New-Object System.Windows.Forms.Panel
        $fond.BackColor = Get-Couleur 'Bouton'
        $fond.SetBounds((& $px 12), (& $px 68), (& $px ($largeur - 24)), (& $px 8))
        $barre = New-Object System.Windows.Forms.Panel
        $barre.BackColor = Get-Couleur 'Icone'
        $barre.SetBounds(0, 0, 0, $fond.Height)
        $fond.Controls.Add($barre)
        $liste = New-Object System.Windows.Forms.ListView
        $liste.View = 'Details'
        $liste.HeaderStyle = 'None'
        $liste.FullRowSelect = $true
        $liste.ShowItemToolTips = $true
        $liste.BorderStyle = 'FixedSingle'
        $liste.BackColor = Get-Couleur 'Panneau'
        $liste.ForeColor = Get-Couleur 'Texte'
        $liste.SetBounds((& $px 12), (& $px 86), (& $px ($largeur - 24)), (& $px 230))
        foreach ($colonne in @(360, 90, 220)) { [void]$liste.Columns.Add('', (& $px $colonne)) }
        $fenetre.Controls.AddRange(@($fond, $liste))
        $y = & $px 328
    }
    if ($Contenu) { $y = [int](& $Contenu $fenetre $px $y) }
    for ($i = 0; $i -lt $Boutons.Count; $i++) {
        $bouton = New-Object System.Windows.Forms.Button
        $bouton.Text = $Boutons[$i].Texte
        $bouton.Name = $Boutons[$i].Texte
        $bouton.FlatStyle = 'Flat'
        $bouton.BackColor = Get-Couleur 'Bouton'
        $bouton.FlatAppearance.MouseOverBackColor = Get-Couleur 'Survol'
        if ($Boutons[$i].Icone) {
            $bouton.Image = New-ImageIcone $Boutons[$i].Icone (& $px 20)
            $bouton.TextImageRelation = 'ImageBeforeText'
        }
        $bouton.SetBounds((& $px (12 + 192 * $i)), $y, (& $px 180), (& $px 36))
        $bouton.Tag = $Boutons[$i].Action
        $bouton.Add_Click({
            try { & $this.Tag }
            catch { [void][System.Windows.Forms.MessageBox]::Show($script:FenetreEtape, $_.Exception.Message, $script:FenetreEtape.Text, 'OK', 'Warning') }
        })
        $fenetre.Controls.Add($bouton)
    }
    if ($Suivi) {
        $minuteur = New-Object System.Windows.Forms.Timer
        $minuteur.Interval = 300
        $minuteur.Tag = @{ Fichier = $Suivi; Date = $null; Fini = $false; Limite = $null; Texte = $label; Barre = $barre; Liste = $liste; Fermer = $bouton }
        $liste.Tag = $minuteur.Tag
        $liste.Add_MouseDown({ if ($this.Tag.Limite) { $this.Tag.Limite = $null; $this.Tag.Fermer.Text = 'Fermer et continuer' } })   # quelqu'un lit
        $minuteur.Add_Tick({ Update-FenetreEtape $this.Tag })
        $minuteur.Start()
        $fenetre.Add_Shown({ $this.TopMost = $false })   # ouverte devant, sans y rester
    }
    $fenetre.ClientSize = New-Object System.Drawing.Size((& $px $largeur), ($y + (& $px 48)))
    $zone = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $fenetre.Location = New-Object System.Drawing.Point(($zone.Right - $fenetre.Width - 12), ($zone.Bottom - $fenetre.Height - 12))
    if ($Contexte.Phase -eq '5') {   # "Configurer mon poste" : au milieu, devant sa fenetre
        $fenetre.Add_Shown({
            $zone = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
            $this.Location = New-Object System.Drawing.Point(($zone.Left + [int](($zone.Width - $this.Width) / 2)), ($zone.Top + [int](($zone.Height - $this.Height) / 2)))
        })
    }
    # Une fenetre de suivi n'attend personne pendant le travail : l'etape sonne elle-meme a la fin
    if (-not $Suivi) { Start-Sonnerie }
    try { [System.Windows.Forms.Application]::Run($fenetre) }
    finally { if (-not $Suivi) { Stop-Sonnerie } }
    $fenetre.Dispose()
}

# --- Fenetre avec une liste de cases a cocher (voir 010-logiciels-installateurs.ps1)
#   $Elements : @{ Nom; Genre; Etat; Coche; Refus } ; Refus rempli : ligne grise, impossible a cocher
#   $Boutons  : @{ Texte; Icone }
#   $Suite    : facultatif, ajoute des champs sous la liste, comme -Contenu de Show-FenetreEtape
# Retourne @{ Bouton; Noms } : le texte du bouton choisi et les noms coches. Fenetre fermee : Bouton est vide.
$FenetreCases = @{}
function Show-FenetreCases([string]$Titre, [string]$Texte, [int]$Icone, [object[]]$Elements, [object[]]$Boutons, [scriptblock]$Suite = $null) {
    $FenetreCases.Elements = @($Elements)
    $FenetreCases.Suite = $Suite
    $FenetreCases.Bouton = ''
    $FenetreCases.Noms = @()
    foreach ($bouton in $Boutons) {
        $bouton.Action = {
            $FenetreCases.Bouton = $this.Name
            $FenetreCases.Noms = @($FenetreCases.Liste.CheckedItems | ForEach-Object { $_.Text })
            $FenetreEtape.Close()
        }
    }
    Show-FenetreEtape $Titre $Texte $Icone $Boutons -Contenu {
        param($fenetre, $px, $y)
        $liste = New-Object System.Windows.Forms.ListView
        $FenetreCases.Liste = $liste
        $liste.View = 'Details'
        $liste.CheckBoxes = $true
        $liste.FullRowSelect = $true
        $liste.ShowItemToolTips = $true
        $liste.HeaderStyle = 'Nonclickable'
        $liste.BorderStyle = 'FixedSingle'
        $liste.BackColor = Get-Couleur 'Panneau'
        $liste.ForeColor = Get-Couleur 'Texte'
        $hauteur = [math]::Max(150, [math]::Min(420, 34 + 20 * $FenetreCases.Elements.Count))   # au-dela, la liste defile
        $liste.SetBounds((& $px 12), $y, (& $px 696), (& $px $hauteur))
        [void]$liste.Columns.Add('Nom', (& $px 270))
        [void]$liste.Columns.Add('Type', (& $px 130))
        [void]$liste.Columns.Add('Etat', (& $px 270))
        foreach ($element in $FenetreCases.Elements) {
            $item = New-Object System.Windows.Forms.ListViewItem([string]$element.Nom)
            [void]$item.SubItems.Add([string]$element.Genre)
            [void]$item.SubItems.Add($(if ($element.Refus) { [string]$element.Refus } else { [string]$element.Etat }))
            $item.ToolTipText = $item.SubItems[2].Text
            $item.Tag = [bool]$element.Refus
            $item.Checked = $element.Coche -and -not $element.Refus
            if ($element.Refus) { $item.ForeColor = Get-Couleur 'ignoree' }
            [void]$liste.Items.Add($item)
        }
        $fenetre.Controls.Add($liste)
        $fenetre.Add_Load({   # plus large que les boutons, pour la liste
            $droite = $this.Right
            $this.ClientSize = New-Object System.Drawing.Size(($FenetreCases.Liste.Right + $FenetreCases.Liste.Left), $this.ClientSize.Height)
            $this.Left = $droite - $this.Width
        })
        $fenetre.Add_Shown({
            # Branche une fois la fenetre affichee : avant, Windows coche et decoche lui-meme les cases
            $FenetreCases.Liste.Add_ItemCheck({ if ($this.Items[$_.Index].Tag) { $_.NewValue = 'Unchecked' } })
            $this.Activate()
        })
        $y = $liste.Bottom + (& $px 12)
        if ($FenetreCases.Suite) { $y = [int](& $FenetreCases.Suite $fenetre $px $y) }
        return $y
    } | Out-Null
    return @{ Bouton = $FenetreCases.Bouton; Noms = @($FenetreCases.Noms) }
}

# --- Logiciels
# Nom et version d'un logiciel installe pour tout le PC, ou texte vide. $Modele : nom de "Applications installees", avec des *.
function Find-LogicielInstalle([string]$Modele) {
    if (-not $Modele) { return '' }
    $cles = @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*')
    $trouve = Get-ItemProperty -Path $cles -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -like $Modele } | Select-Object -First 1
    if (-not $trouve) { return '' }
    return "$($trouve.DisplayName) $($trouve.DisplayVersion)".Trim()
}

# Ajoute a $Suivis les processus lances par ceux qu'il contient deja
function Update-Suivis([hashtable]$Suivis) {
    $tous = @(Get-CimInstance Win32_Process -Property ProcessId, ParentProcessId, CreationDate)
    do {
        $nouveaux = @($tous | Where-Object { $Suivis.ContainsKey([int]$_.ParentProcessId) -and -not $Suivis.ContainsKey([int]$_.ProcessId) -and $_.CreationDate -ge $Suivis[[int]$_.ParentProcessId] })
        foreach ($processus in $nouveaux) { $Suivis[[int]$processus.ProcessId] = $processus.CreationDate }
    } while ($nouveaux)
    return @($tous | Where-Object { $Suivis.ContainsKey([int]$_.ProcessId) } | ForEach-Object { [int]$_.ProcessId })   # encore ouverts
}

# --- Outlook choisi par l'utilisateur (utilisateur\050-outlook.ps1). Le choix est garde : Get-Valeur 'Outlook' = pwa, store, classique, aucun, ou $null.
$AdresseOutlook = 'https://outlook.cloud.microsoft/mail/'   # Outlook professionnel ; outlook.com et outlook.live.com sont pour les comptes personnels

# Chemin d'un programme installe pour tout le PC, par exemple 'OUTLOOK.EXE', ou texte vide
function Find-Programme([string]$Nom) {
    $chemin = ([string][Microsoft.Win32.Registry]::GetValue("HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$Nom", '', '')).Trim('"')
    if ($chemin -and (Test-Path -LiteralPath $chemin -PathType Leaf)) { return $chemin }
    return ''
}

# Chemin du navigateur par defaut de l'utilisateur, ou texte vide. Pour un nouvel utilisateur, c'est celui choisi en phase 4 (030-applis-par-defaut).
function Get-NavigateurParDefaut {
    try {
        $api = Add-Type -Name Liens -Namespace Ipc -PassThru -MemberDefinition @'
[DllImport("shlwapi.dll", CharSet = CharSet.Unicode)]
public static extern int AssocQueryStringW(uint options, uint info, string type, string extra, System.Text.StringBuilder texte, ref uint taille);
'@
        $taille = [uint32]1024
        $texte = New-Object System.Text.StringBuilder 1024
        if ($api::AssocQueryStringW(0x1000, 2, 'https', [NullString]::Value, $texte, [ref]$taille) -eq 0 -and (Test-Path -LiteralPath "$texte" -PathType Leaf)) { return "$texte" }   # 0x1000 : lien ; 2 : programme
    } catch { Write-Detail "Navigateur par defaut illisible : $($_.Exception.Message)" }
    return ''
}

# Vrai si ces options d'un raccourci ouvrent l'application Outlook professionnelle. L'Outlook personnel a le meme nom : reconnu par l'adresse
# (Edge) ou par le numero (Chrome n'ecrit pas l'adresse), calcule comme Chrome a partir de https://<site>/mail/.
function Test-AppliOutlookWeb([string]$Arguments) {
    return $Arguments -match '--app-url=https://outlook\.(cloud\.microsoft|office\.com|office365\.com)/' -or
        $Arguments -match '--app-id=(eoficlgicibekocmfdomjbfnjmehnhcd|faolnafnngnfdaknnbpnkhgohbobgegn|pkooggnaalmfkidjmlhoelhdllpphaga)\b'   # meme ordre de sites
}

# Raccourci d'Outlook professionnel installe comme application par le navigateur par defaut (Edge ou Chrome), ou texte vide
function Find-Pwa {
    $navigateur = Get-NavigateurParDefaut
    if (-not $navigateur) { return '' }
    $shell = New-Object -ComObject WScript.Shell
    foreach ($fichier in @(Get-ChildItem -LiteralPath ([Environment]::GetFolderPath('Programs')) -Filter '*.lnk' -Recurse -ErrorAction SilentlyContinue)) {
        $lien = $shell.CreateShortcut($fichier.FullName)
        if ((Test-AppliOutlookWeb $lien.Arguments) -and (Split-Path -Parent $lien.TargetPath) -eq (Split-Path -Parent $navigateur)) { return $fichier.FullName }
    }
    return ''
}

# Nouvel Outlook installe pour cet utilisateur, ou $null. Windows 11 livre une version 1.0.0.0 vide, qui ne sait que telecharger la vraie.
function Get-PaquetOutlook { return Get-AppxPackage -Name 'Microsoft.OutlookForWindows' | Where-Object { [version]$_.Version -gt [version]'1.0.0.0' } | Select-Object -First 1 }

# Ouvre l'Outlook choisi, sans rien installer. Retourne $false s'il n'est pas sur ce PC ou si le choix est vide.
function Open-Outlook([string]$Choix) {
    switch ($Choix) {
        'pwa'       { $cible = Find-Pwa }
        'classique' { $cible = Find-Programme 'OUTLOOK.EXE' }
        'store' {
            $paquet = Get-PaquetOutlook
            if (-not $paquet) { return $false }
            $appli = @((Get-AppxPackageManifest -Package $paquet).Package.Applications.Application)[0].Id
            Start-Process -FilePath "$env:SystemRoot\explorer.exe" -ArgumentList "shell:AppsFolder\$($paquet.PackageFamilyName)!$appli"
            return $true
        }
        default { return $false }
    }
    if (-not $cible) { return $false }
    Start-Process -FilePath $cible
    return $true
}

# Teams installe pour tous les utilisateurs, presents et futurs ? Windows 11 livre une version 1.0.0.x vide, qui ne compte pas.
function Test-TeamsInstalle {
    return [bool](Get-AppxProvisionedPackage -Online | Where-Object { $_.DisplayName -eq 'MSTeams' -and [version]$_.Version -ge [version]'1.0.1' })
}

# Un seul redemarrage pour les deux etapes Logiciels : la premiere le note, la seconde le demande.
# La cle est volatile : un vrai redemarrage l'efface.
$CleRedemarrage = 'SOFTWARE\InstallationPC\LogicielsRedemarrage'
function Set-RedemarrageLogiciels {
    [Microsoft.Win32.Registry]::LocalMachine.CreateSubKey($CleRedemarrage, [Microsoft.Win32.RegistryKeyPermissionCheck]::Default, [Microsoft.Win32.RegistryOptions]::Volatile).Dispose()
}
function Test-RedemarrageLogiciels { return Test-Path -LiteralPath "HKLM:\$CleRedemarrage" }

# --- Reponses aux questions d'une etape. Elles restent apres un redemarrage ou une relance. Jamais de mot de passe ici.
$ReponseLocale = $null   # etape lancee seule, sans dossier de donnees

function Get-CheminReponse {
    if (-not $Contexte.Donnees) { return '' }
    return Join-Path (Join-Path $Contexte.Donnees 'reponses') "phase$($Contexte.Phase)_$($Contexte.Etape).json"
}

# Enregistre la reponse, une table : Save-Reponse @{ Action = 'renommer'; Nom = 'PC-001' }
function Save-Reponse([hashtable]$Reponse) {
    $json = $Reponse | ConvertTo-Json -Depth 5
    $script:ReponseLocale = $json
    $chemin = Get-CheminReponse
    if (-not $chemin) { return }
    [void][System.IO.Directory]::CreateDirectory((Split-Path -Parent $chemin))
    [System.IO.File]::WriteAllText($chemin, $json)
}

# Reponse enregistree, ou $null
function Get-Reponse {
    $chemin = Get-CheminReponse
    $json = $script:ReponseLocale
    try {
        if ($chemin) {
            if (-not (Test-Path -LiteralPath $chemin)) { return $null }
            $json = [System.IO.File]::ReadAllText($chemin)
        }
        if ($json) { return ($json | ConvertFrom-Json) }
    } catch { Write-Detail "Reponse illisible, question reposee : $($_.Exception.Message)" }
    return $null
}

# Oublie la reponse, par exemple si Windows la refuse : la question sera reposee a la relance
function Clear-Reponse {
    $script:ReponseLocale = $null
    $chemin = Get-CheminReponse
    if ($chemin -and (Test-Path -LiteralPath $chemin)) { Remove-Item -LiteralPath $chemin -Force }
}

# Execute l'etape ; toute erreur non geree devient une erreur bloquante detaillee.
#   $Questions : ouvre la fenetre, puis appelle Save-Reponse. S'il n'y a rien a demander, enregistrer aussi une reponse.
#                Ne change rien sur le PC. InstallationPC l'execute au debut de la phase si l'en-tete dit "Questions : oui".
#   $Valide    : facultatif, recoit la reponse gardee. Faux si elle ne vaut plus : la question est reposee.
#   $Action    : le travail, recoit la reponse. Relancee seule et sans reponse gardee, l'etape pose sa question avant.
#   Invoke-Etape -Questions { ...; Save-Reponse @{ Nom = $nom } } { param($Reponse) Write-Info $Reponse.Nom }
function Invoke-Etape([scriptblock]$Action, [scriptblock]$Questions = $null, [scriptblock]$Valide = $null) {
    try {
        $reponse = $null
        if ($Questions) {
            $reponse = Get-Reponse
            if ($reponse -and $Valide -and -not (& $Valide $reponse)) { Clear-Reponse; $reponse = $null }
            if (-not $reponse) {
                & $Questions | Out-Host
                $reponse = Get-Reponse
                if (-not $reponse) {
                    if ($Contexte.Mode -eq 'questions') { exit 105 }   # rien ne demarre
                    Exit-Erreur 'Fenetre fermee sans reponse : rien n''a ete change.'
                }
            }
        }
        if ($Contexte.Mode -eq 'questions') { exit 0 }
        & $Action $reponse | Out-Host
    }
    catch {
        Write-Detail $_.InvocationInfo.PositionMessage
        Exit-Erreur $_.Exception.Message
    }
    exit 0
}

# Lance un installeur et retourne son code. Leve une erreur si le code n'est pas attendu.
function Invoke-Programme([string]$Fichier, [string]$Arguments = '', [int[]]$CodesOk = @(0, 3010, 1641)) {
    Write-Detail "$Fichier $Arguments"
    $params = @{ FilePath = $Fichier; Wait = $true; PassThru = $true }
    if ($Arguments) { $params.ArgumentList = $Arguments }
    $code = (Start-Process @params).ExitCode
    Write-Detail "Code retour : $code"
    if ($CodesOk -notcontains $code) { throw "$Fichier a retourne le code $code" }
    return $code
}

# --- Identifiants saisis au lancement (phases 1 a 3)
function Unprotect-Secret([string]$Texte) {
    Add-Type -AssemblyName System.Security
    $entropie = [System.Text.Encoding]::UTF8.GetBytes('InstallationPC')
    $octets = [System.Security.Cryptography.ProtectedData]::Unprotect([Convert]::FromBase64String($Texte), $entropie, [System.Security.Cryptography.DataProtectionScope]::LocalMachine)
    return [System.Text.Encoding]::UTF8.GetString($octets)
}

function Get-EntreeIdentifiant([string]$Nom) {
    $chemin = Join-Path (Join-Path $Contexte.Donnees 'secrets') 'identifiants.json'
    if (-not (Test-Path -LiteralPath $chemin)) { throw 'Identifiants absents.' }
    $entree = ([System.IO.File]::ReadAllText($chemin) | ConvertFrom-Json).PSObject.Properties[$Nom]
    if (-not $entree) { throw "Identifiant inconnu : $Nom" }
    return $entree.Value
}

# Nom du domaine saisi au lancement
# Faux si le programme n'a pas demande cet identifiant, par exemple 'Domaine' quand la phase 2 est sautee
function Test-Identifiant([string]$Nom) {
    try { return [bool](Get-EntreeIdentifiant $Nom) } catch { return $false }
}

function Get-NomDomaine { return [string](Get-EntreeIdentifiant 'Domaine').Domaine }

# Retourne un PSCredential. Nom : 'AdminLocal' ou 'Domaine'.
#   Add-Computer -DomainName (Get-NomDomaine) -Credential (Get-Identifiant 'Domaine')
function Get-Identifiant([string]$Nom) {
    $entree = Get-EntreeIdentifiant $Nom
    $compte = [string]$entree.Compte
    if ($Nom -eq 'AdminLocal') {
        # Le nom du compte integre depend de la langue de Windows : on le retrouve par son SID
        $compte = (Get-LocalUser | Where-Object { $_.SID.Value -like 'S-1-5-21-*-500' }).Name
    }
    else { $compte = '{0}\{1}' -f $entree.Domaine, $compte }
    $secret = ConvertTo-SecureString (Unprotect-Secret $entree.Secret) -AsPlainText -Force
    return New-Object System.Management.Automation.PSCredential($compte, $secret)
}

# Marque du mot de passe enregistre, pour savoir s'il a change depuis une validation. Calculee sur le texte chiffre, pas sur le mot de passe.
function Get-MarqueIdentifiant([string]$Nom) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { return [Convert]::ToBase64String($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes([string](Get-EntreeIdentifiant $Nom).Secret))) }
    finally { $sha.Dispose() }
}

# --- Ouverture automatique de session, pour un seul demarrage
# Le mot de passe va dans un secret chiffre de Windows (LSA), jamais en clair dans le registre.
# https://learn.microsoft.com/windows/win32/secauthn/protecting-the-automatic-logon-password
$CleWinlogon = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'

# Enregistre le mot de passe, ou l'efface si le texte est vide
function Set-SecretConnexion([string]$MotDePasse) {
    if (-not ('Ipc.SecretConnexion' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
namespace Ipc {
    public static class SecretConnexion {
        [StructLayout(LayoutKind.Sequential)]
        struct Texte { public ushort Longueur; public ushort Taille; public IntPtr Adresse; }
        [StructLayout(LayoutKind.Sequential)]
        struct Attributs { public int Longueur; public IntPtr Racine; public IntPtr Nom; public uint Options; public IntPtr Securite; public IntPtr Qualite; }
        [DllImport("advapi32.dll")] static extern uint LsaOpenPolicy(IntPtr serveur, ref Attributs attributs, uint acces, out IntPtr strategie);
        [DllImport("advapi32.dll")] static extern uint LsaStorePrivateData(IntPtr strategie, ref Texte nom, IntPtr valeur);
        [DllImport("advapi32.dll")] static extern int LsaNtStatusToWinError(uint code);
        [DllImport("advapi32.dll")] static extern uint LsaClose(IntPtr strategie);

        static Texte Creer(string valeur) {
            return new Texte { Longueur = (ushort)(valeur.Length * 2), Taille = (ushort)(valeur.Length * 2 + 2), Adresse = Marshal.StringToHGlobalUni(valeur) };
        }
        static void Verifier(uint code) { if (code != 0) throw new Win32Exception(LsaNtStatusToWinError(code)); }

        public static void Ecrire(string motDePasse) {
            Attributs attributs = new Attributs();
            attributs.Longueur = Marshal.SizeOf(typeof(Attributs));
            IntPtr strategie;
            Verifier(LsaOpenPolicy(IntPtr.Zero, ref attributs, 0x20, out strategie));   // 0x20 : POLICY_CREATE_SECRET
            Texte nom = Creer("DefaultPassword");
            Texte valeur = new Texte();
            IntPtr zone = IntPtr.Zero;   // zone vide : Windows efface le secret
            try {
                if (!string.IsNullOrEmpty(motDePasse)) {
                    valeur = Creer(motDePasse);
                    zone = Marshal.AllocHGlobal(Marshal.SizeOf(typeof(Texte)));
                    Marshal.StructureToPtr(valeur, zone, false);
                }
                uint code = LsaStorePrivateData(strategie, ref nom, zone);
                if (zone == IntPtr.Zero && code == 0xC0000034) return;   // deja absent
                Verifier(code);
            }
            finally {
                Marshal.FreeHGlobal(nom.Adresse);
                if (valeur.Adresse != IntPtr.Zero) Marshal.ZeroFreeGlobalAllocUnicode(valeur.Adresse);
                if (zone != IntPtr.Zero) Marshal.FreeHGlobal(zone);
                LsaClose(strategie);
            }
        }
    }
}
'@
    }
    [Ipc.SecretConnexion]::Ecrire($MotDePasse)
}

# Remet les valeurs d'un Windows neuf et efface le mot de passe
function Disable-ConnexionAuto {
    Set-ItemProperty -LiteralPath $CleWinlogon -Name AutoAdminLogon -Value '0' -Type String
    foreach ($nom in @('AutoLogonCount', 'AutoLogonSID', 'ForceAutoLogon', 'DefaultPassword')) {
        Remove-ItemProperty -LiteralPath $CleWinlogon -Name $nom -ErrorAction SilentlyContinue
    }
    foreach ($nom in @('DefaultUserName', 'DefaultDomainName')) { Set-ItemProperty -LiteralPath $CleWinlogon -Name $nom -Value '' -Type String }
    Set-SecretConnexion ''
}

# Le prochain demarrage ouvrira la session de ce compte local, une fois. A annuler ensuite avec Disable-ConnexionAuto.
function Enable-ConnexionAuto([System.Management.Automation.PSCredential]$Identifiant) {
    Disable-ConnexionAuto   # rien ne doit rester d'un ancien reglage
    # Nom que le PC aura au prochain demarrage, s'il vient d'etre renomme
    $pc = [string](Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters').'NV Hostname'
    if (-not $pc) { $pc = $env:COMPUTERNAME }
    if ($pc.Length -gt 15) { $pc = $pc.Substring(0, 15) }
    Set-SecretConnexion $Identifiant.GetNetworkCredential().Password
    Set-ItemProperty -LiteralPath $CleWinlogon -Name DefaultUserName -Value $Identifiant.UserName -Type String
    Set-ItemProperty -LiteralPath $CleWinlogon -Name DefaultDomainName -Value $pc -Type String
    Set-ItemProperty -LiteralPath $CleWinlogon -Name AutoLogonCount -Value 1 -Type DWord
    Set-ItemProperty -LiteralPath $CleWinlogon -Name AutoAdminLogon -Value '1' -Type String
}

# --- Materiel
# Numero de serie du PC, ou texte vide si le fabricant n'a laisse qu'un numero bidon
function Get-NumeroSerie {
    $serie = "$((Get-CimInstance Win32_BIOS).SerialNumber)".Trim()
    if ($serie -match '^(0+|none|n/?a|default string|system serial number|to be filled.*|not (specified|applicable))$') { return '' }
    return $serie
}

# Peripheriques presents sans pilote ou en erreur. Un peripherique desactive (22) est un choix : ignore.
# 14 : attend seulement un redemarrage. 45 : debranche.
# 24 sur un port clavier ou souris PS/2 (i8042prt) : rien n'est branche dessus.
# BasicDisplay : carte graphique qui marche avec l'affichage de secours de Windows, donc sans son vrai pilote.
function Get-PeripheriqueEnDefaut {
    foreach ($p in Get-CimInstance Win32_PnPEntity) {
        $secours = $p.Service -eq 'BasicDisplay' -and $p.PNPDeviceID -notlike 'ROOT\*'
        if (-not $secours -and @(0, 14, 22, 45) -contains [int]$p.ConfigManagerErrorCode) { continue }
        if ($p.ConfigManagerErrorCode -eq 24 -and $p.Service -eq 'i8042prt') { continue }
        $ids = @($p.HardwareID) + @($p.CompatibleID) | Where-Object { $_ }
        $nom = "$($p.Name)".Trim()
        if (-not $nom) { $nom = 'Peripherique inconnu' }
        $etat = if ($secours) { 'affichage de secours' } elseif ($p.ConfigManagerErrorCode -eq 28) { 'sans pilote' } else { "erreur $($p.ConfigManagerErrorCode)" }
        $id = @($ids) + "$($p.PNPDeviceID)" | Select-Object -First 1
        [pscustomobject]@{ Texte = "$nom, $etat, $id"; Ids = @($ids) }
    }
}

# --- Etat de Windows
function Test-WindowsActive {
    $licences = @(Get-CimInstance SoftwareLicensingProduct -Property LicenseStatus -Filter "ApplicationID='55c92734-d682-4d71-983e-d6ec3f16059f' AND PartialProductKey IS NOT NULL")
    return @($licences | Where-Object { $_.LicenseStatus -eq 1 }).Count -gt 0
}

# Pourquoi Windows attend un redemarrage. Rien s'il n'en attend pas.
function Get-RaisonsRedemarrage {
    $noms = 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName'
    $actuel = (Get-ItemProperty "$noms\ActiveComputerName").ComputerName
    $futur = (Get-ItemProperty "$noms\ComputerName").ComputerName
    if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') { 'composants Windows' }
    if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') { 'mises a jour' }
    if ($actuel -ne $futur) { "nouveau nom $futur" }
}

# --- Domaine
# Cherche un controleur de domaine comme le fait Windows : accepte le nom court (SOCIETE) ou complet (societe.local).
# Retourne son nom, ou $null si le domaine est introuvable.
function Find-ControleurDomaine([string]$Domaine) {
    if (-not ('Ipc.Domaine' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace Ipc {
    public static class Domaine {
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        struct Infos {
            public string Controleur; public string Adresse; public uint TypeAdresse; public Guid Guid;
            public string Domaine; public string Foret; public uint Options; public string SiteControleur; public string SiteClient;
        }
        [DllImport("netapi32.dll", CharSet = CharSet.Unicode)]
        static extern int DsGetDcName(string ordinateur, string domaine, IntPtr guid, string site, uint options, out IntPtr infos);
        [DllImport("netapi32.dll")]
        static extern int NetApiBufferFree(IntPtr zone);

        public static int Chercher(string domaine, out string controleur) {
            controleur = null;
            IntPtr zone;
            int code = DsGetDcName(null, domaine, IntPtr.Zero, null, 1, out zone);   // 1 : ignorer le cache
            if (code != 0) return code;
            try { controleur = ((Infos)Marshal.PtrToStructure(zone, typeof(Infos))).Controleur.TrimStart('\\'); }
            finally { NetApiBufferFree(zone); }
            return 0;
        }
    }
}
'@
    }
    $controleur = $null
    $code = [Ipc.Domaine]::Chercher($Domaine, [ref]$controleur)
    if ($code -eq 0) { return $controleur }
    if ($code -eq 1355) { return $null }   # ERROR_NO_SUCH_DOMAIN
    throw (New-Object System.ComponentModel.Win32Exception($code)).Message
}

# Ouvre une connexion a l'annuaire du domaine, avec le compte administrateur du domaine. Le PC n'a pas besoin d'en faire partie.
# Retourne @{ Connexion; Racine; Domaine; Controleur }. Appeler Connexion.Dispose() a la fin.
# Compte refuse : leve une UnauthorizedAccessException. Autre probleme : une erreur simple.
function Open-Annuaire {
    $domaine = Get-NomDomaine
    $controleur = Find-ControleurDomaine $domaine
    if (-not $controleur) { throw "Domaine $domaine introuvable depuis ce reseau." }
    Add-Type -AssemblyName System.DirectoryServices.Protocols
    $serveur = New-Object System.DirectoryServices.Protocols.LdapDirectoryIdentifier($controleur, 389)
    $compte = (Get-Identifiant 'Domaine').GetNetworkCredential()
    $connexion = New-Object System.DirectoryServices.Protocols.LdapConnection($serveur, $compte, [System.DirectoryServices.Protocols.AuthType]::Negotiate)
    try {
        $connexion.Timeout = [TimeSpan]::FromSeconds(15)
        $connexion.SessionOptions.ProtocolVersion = 3
        $connexion.SessionOptions.ReferralChasing = 'None'
        $connexion.SessionOptions.Signing = $true   # echanges signes et chiffres, exiges par certains domaines
        $connexion.SessionOptions.Sealing = $true
        try { $connexion.Bind() }
        catch {
            $erreur = $_.Exception.GetBaseException()
            if ($erreur.ErrorCode -eq 49) { throw (New-Object System.UnauthorizedAccessException("Compte $($compte.UserName) refuse par le domaine $domaine.")) }
            throw "Controleur $controleur : $($erreur.Message)"
        }
        $demande = New-Object System.DirectoryServices.Protocols.SearchRequest('', '(objectClass=*)', 'Base', [string[]]@('defaultNamingContext', 'dnsHostName'))
        $infos = $connexion.SendRequest($demande).Entries[0].Attributes
        $racine = [string]$infos['defaultNamingContext'][0]
        return @{
            Connexion  = $connexion
            Racine     = $racine                                             # DC=societe,DC=local
            Domaine    = ($racine -replace '^DC=' -replace ',DC=', '.')      # societe.local
            Controleur = $(if ($infos.Contains('dnsHostName')) { [string]$infos['dnsHostName'][0] } else { $controleur })
        }
    }
    catch { $connexion.Dispose(); throw }
}

# Cherche un ordinateur dans le domaine. $Annuaire : connexion deja ouverte par Open-Annuaire, facultatif.
# Retourne @{ Emplacement; Description; Connexion; Series; Uuid }, ou $null s'il n'existe pas. Leve une erreur si la recherche est impossible.
function Find-OrdinateurDomaine([string]$Nom, $Annuaire = $null) {
    $ouvert = $Annuaire
    if (-not $ouvert) { $ouvert = Open-Annuaire }
    try {
        $demande = New-Object System.DirectoryServices.Protocols.SearchRequest($ouvert.Racine, "(&(objectCategory=computer)(|(sAMAccountName=$Nom`$)(cn=$Nom)))", 'Subtree', [string[]]@('description', 'lastLogonTimestamp', 'serialNumber', 'netbootGUID'))
        $trouve = $ouvert.Connexion.SendRequest($demande).Entries
        if ($trouve.Count -eq 0) { return $null }
        $attributs = $trouve[0].Attributes
        $series = @()
        if ($attributs.Contains('serialNumber')) { $series = @($attributs['serialNumber'].GetValues([string]) | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
        $uuid = ''   # identifiant de la carte mere, rempli seulement par certains outils de deploiement (WDS)
        if ($attributs.Contains('netbootGUID')) {
            $octets = [byte[]]$attributs['netbootGUID'].GetValues([byte[]])[0]
            if ($octets.Length -eq 16) { $uuid = (New-Object Guid(, $octets)).ToString() }
        }
        return @{
            Emplacement = $trouve[0].DistinguishedName
            Description = $(if ($attributs.Contains('description')) { [string]$attributs['description'][0] })
            Connexion   = $(if ($attributs.Contains('lastLogonTimestamp')) { [DateTime]::FromFileTime([long]$attributs['lastLogonTimestamp'][0]) })
            Series      = $series
            Uuid        = $uuid
        }
    }
    finally { if (-not $Annuaire) { $ouvert.Connexion.Dispose() } }
}

# Dit si l'ordinateur trouve dans le domaine est ce PC : 'meme', 'autre' ou 'inconnu'.
# Windows n'enregistre pas lui-meme ces informations : elles peuvent manquer.
function Get-Identite($Existant) {
    $serie = Get-NumeroSerie
    $uuid = "$((Get-CimInstance Win32_ComputerSystemProduct).UUID)"
    $uuidFiable = $Existant.Uuid -and $Existant.Uuid -notlike '00000000-*' -and $uuid -notmatch '^(0{8}|F{8})-'   # 00000000 : adresse MAC, pas un identifiant
    if ($serie -and $Existant.Series -contains $serie) { return 'meme' }
    if ($uuidFiable -and $Existant.Uuid -eq $uuid) { return 'meme' }
    if ($serie.Length -ge 5 -and "$($Existant.Description)" -match "(?<![A-Za-z0-9])$([regex]::Escape($serie))(?![A-Za-z0-9])") { return 'meme' }
    if (($serie -and $Existant.Series) -or $uuidFiable) { return 'autre' }
    return 'inconnu'
}

# --- Reglages communs a toutes les etapes. Retourne une rubrique, ou $null.
#   (Get-Reglage 'NomPC').Prefixe
# reglages.json, a cote d'InstallationPC.ps1, passe avant InstallationPCData\scripts\reglages.json, qui vient du depot.
function Get-Reglage([string]$Rubrique) {
    $scripts = $PSScriptRoot
    foreach ($dossier in @($(if ($Contexte.Racine) { $Contexte.Racine } else { Split-Path -Parent (Split-Path -Parent $scripts) }), $scripts)) {
        $chemin = Join-Path $dossier 'reglages.json'
        if (-not (Test-Path -LiteralPath $chemin)) { continue }
        try { $json = [System.IO.File]::ReadAllText($chemin) | ConvertFrom-Json }
        catch { throw "Fichier de reglages illisible : $chemin. $($_.Exception.Message)" }
        if ($json -and $json.PSObject.Properties[$Rubrique]) {
            Write-Detail "Reglages $Rubrique : $chemin"
            return $json.$Rubrique
        }
    }
    return $null
}

# --- Ressources du depot, copiees sur le PC par le programme (InstallationPCData\software, registre, startmenu...)
# Chemin d'une ressource : Get-DossierRessource 'software\WUMT'. Le dossier peut ne pas exister.
function Get-DossierRessource([string]$Nom) {
    $programme = if ($Contexte.Racine) { $Contexte.Racine } else { Split-Path -Parent (Split-Path -Parent $PSScriptRoot) }   # hors du programme : dossier du depot
    $donnees = if ($Contexte.Ressources) { $Contexte.Ressources } elseif ($Contexte.Donnees) { $Contexte.Donnees } else { Join-Path $programme 'InstallationPCData' }
    $chemin = Join-Path $donnees $Nom
    if ($Nom -match '^software(\\|$)' -and -not (Test-Path -LiteralPath $chemin)) {   # programme d'avant la 1.9.0 : dossier softwares
        $ancien = Join-Path $programme ($Nom -replace '^software', 'softwares')
        if (Test-Path -LiteralPath $ancien) { return $ancien }
    }
    return $chemin
}

# --- Registre
# Ecrit une valeur et la relit. $Cle : chemin complet, HKEY_LOCAL_MACHINE\... ou celui donne par Invoke-Profils.
# $Valeur : un nombre donne un DWORD, un texte donne une chaine. $Nom vide : valeur par defaut de la cle.
function Set-Registre([string]$Cle, [string]$Nom, $Valeur) {
    $type = if ($Valeur -is [int]) { 'DWord' } else { 'String' }
    if ([Microsoft.Win32.Registry]::GetValue($Cle, $Nom, $null) -ceq $Valeur) { Write-Detail "Deja fait : $Cle\$Nom = $Valeur"; return }
    [Microsoft.Win32.Registry]::SetValue($Cle, $Nom, $Valeur, $type)
    if ([Microsoft.Win32.Registry]::GetValue($Cle, $Nom, $null) -cne $Valeur) { throw "$Cle\$Nom n'a pas garde la valeur $Valeur" }
    Write-Detail "$Cle\$Nom = $Valeur"
}

# Retire deux strategies que 020-debloat posait avant le 2026-12-28. La premiere empeche Windows a la une sur le Bureau : Windows
# remet alors son image par defaut. Les pubs restent coupees par les reglages de chaque profil. Une GPO remettrait les siennes.
function Remove-BlocageUne {
    $cle = 'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\CloudContent'
    foreach ($nom in 'DisableCloudOptimizedContent', 'DisableWindowsSpotlightFeatures') {
        if ($null -eq (Get-ItemProperty -LiteralPath $cle -ErrorAction SilentlyContinue).$nom) { continue }
        Remove-ItemProperty -LiteralPath $cle -Name $nom
        Write-Info "Strategie retiree, elle bloquait Windows a la une : $nom"
    }
}

# Ecrit une liste de reglages, chacun etant : groupe, cle, nom, valeur. Un echec donne un avertissement, les autres continuent.
#   Set-Reglages @( , @('Groupe', 'HKEY_LOCAL_MACHINE\SOFTWARE\Essai', 'Valeur', 1) )
function Set-Reglages([object[]]$Reglages) {
    foreach ($groupe in $Reglages | Group-Object { $_[0] }) {
        $echecs = 0
        foreach ($reglage in $groupe.Group) {
            try { Set-Registre $reglage[1] $reglage[2] $reglage[3] }
            catch { $echecs++; Write-Attention "$($groupe.Name), $($reglage[2]) : $($_.Exception.Message)" }
        }
        if (-not $echecs) { Write-Succes "$($groupe.Name) : $($groupe.Count) reglages." }
    }
}

# Lance $Action pour le profil Default, modele des futurs utilisateurs, et avec -Tous pour les utilisateurs deja presents.
# $Action recoit la cle de l'utilisateur (HKEY_USERS\...) et son nom. Une erreur sur un profil n'arrete pas les autres.
#   Invoke-Profils { param($Cle, $Nom) Set-Registre "$Cle\Software\Essai" 'Valeur' 1 } -Tous
# Retourne le nombre de profils en echec.
function Invoke-Profils([scriptblock]$Action, [switch]$Tous) {
    $liste = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList'
    $profils = @(@{ Nom = 'Default'; Sid = ''; Dossier = [string](Get-ItemProperty -LiteralPath $liste).Default })
    if ($Tous) {
        foreach ($cle in Get-ChildItem -LiteralPath $liste | Where-Object { $_.PSChildName -match '^S-1-(5-21|12-1)-[\d-]+$' }) {
            $dossier = [string]$cle.GetValue('ProfileImagePath')
            if (Test-Path -LiteralPath (Join-Path $dossier 'NTUSER.DAT')) { $profils += @{ Nom = (Split-Path -Leaf $dossier); Sid = $cle.PSChildName; Dossier = $dossier } }
        }
    }
    $echecs = 0
    foreach ($profil in $profils) {
        $ruche = $null
        try {
            if ($profil.Sid -and (Test-Path -LiteralPath "Registry::HKEY_USERS\$($profil.Sid)")) { $cle = "HKEY_USERS\$($profil.Sid)" }   # session ouverte
            else {
                $ruche = Open-Ruche (Join-Path $profil.Dossier 'NTUSER.DAT')
                $cle = $ruche.Cle
            }
            & $Action $cle $profil.Nom
        }
        catch { $echecs++; Write-Attention "Profil $($profil.Nom) : $($_.Exception.Message)" }
        finally {
            if ($ruche -and $ruche.Fermer) {
                try { Invoke-Reg "unload `"$cle`"" }
                catch { Write-Attention "Profil $($profil.Nom) pas referme : $($_.Exception.Message) Redemarrer le PC avant de creer un utilisateur." }
            }
        }
    }
    return $echecs
}

# Cle de HKEY_USERS ou ce fichier NTUSER.DAT est deja charge, par ce programme ou par un autre. Rien s'il ne l'est pas.
function Get-CleRuche([string]$Fichier) {
    $liste = Get-Item -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\hivelist'
    $fin = $Fichier -replace '^[A-Za-z]:', ''   # Windows note \Device\HarddiskVolume3\Users\... a la place de C:\Users\...
    foreach ($nom in $liste.GetValueNames()) {
        if ($nom -match '^\\REGISTRY\\USER\\([^\\]+)$' -and ([string]$liste.GetValue($nom) -replace '^\\Device\\[^\\]+', '') -eq $fin) { return "HKEY_USERS\$($Matches[1])" }
    }
}

# Charge un fichier NTUSER.DAT. Retourne sa cle, et Fermer : a decharger ensuite.
# Un profil reste charge refuserait un second chargement : sa cle est alors reprise telle quelle.
function Open-Ruche([string]$Fichier) {
    if (-not (Test-Path -LiteralPath $Fichier)) { throw "fichier introuvable : $Fichier" }
    $cle = Get-CleRuche $Fichier
    if ($cle) {
        Write-Info "Profil deja charge dans $cle, repris."
        return @{ Cle = $cle; Fermer = $cle -like 'HKEY_USERS\IPC_Profil*' }   # celui d'un autre programme reste charge
    }
    $cle = 'HKEY_USERS\IPC_Profil'
    for ($i = 2; Test-Path -LiteralPath "Registry::$cle"; $i++) { $cle = "HKEY_USERS\IPC_Profil$i" }   # nom garde par un autre profil mal referme
    Invoke-Reg "load `"$cle`" `"$Fichier`""
    return @{ Cle = $cle; Fermer = $true }
}

# Droits "Sauvegarder" et "Restaurer des fichiers et des repertoires" : Windows les exige pour charger un profil, et une GPO peut les retirer aux administrateurs.
function Test-DroitsRuche {
    if ($null -eq $script:DroitsRuche) {
        $droits = (& "$env:SystemRoot\System32\whoami.exe" /priv /fo csv /nh) -join "`n"
        $script:DroitsRuche = $droits -match 'SeBackupPrivilege' -and $droits -match 'SeRestorePrivilege'
        if (-not $script:DroitsRuche) { Write-Info 'Droit "Restaurer des fichiers et des repertoires" retire aux administrateurs (GPO probable) : profils ouverts avec le compte systeme.' }
    }
    return $script:DroitsRuche
}

# reg.exe, avec plusieurs essais : la ruche peut etre gardee un instant par l'antivirus. L'erreur reprend le message de Windows.
# Sans les droits necessaires, seuls le chargement et le dechargement passent par le compte systeme.
function Invoke-Reg([string]$Arguments) {
    $systeme = $Arguments -match '^(un)?load ' -and -not (Test-DroitsRuche)
    for ($i = 0; $i -lt 5; $i++) {
        [GC]::Collect()
        [GC]::WaitForPendingFinalizers()
        $resultat = if ($systeme) { Start-RegSysteme $Arguments } else { Start-Reg $Arguments }
        if ($resultat.Code -eq 0) { return }
        Start-Sleep -Seconds 1
    }
    throw "reg.exe $Arguments a retourne le code $($resultat.Code). $($resultat.Message)"
}

# Page de codes des messages de reg.exe
function Get-CodageReg { [System.Text.Encoding]::GetEncoding([System.Globalization.CultureInfo]::CurrentCulture.TextInfo.OEMCodePage) }

function Start-Reg([string]$Arguments) {
    $infos = New-Object System.Diagnostics.ProcessStartInfo("$env:SystemRoot\System32\reg.exe", $Arguments)
    $infos.UseShellExecute = $false
    $infos.CreateNoWindow = $true
    $infos.RedirectStandardOutput = $true   # sinon le message de reussite irait dans le journal
    $infos.RedirectStandardError = $true
    $infos.StandardErrorEncoding = Get-CodageReg
    $processus = [System.Diagnostics.Process]::Start($infos)
    [void]$processus.StandardOutput.ReadToEnd()
    $message = $processus.StandardError.ReadToEnd()
    $processus.WaitForExit()
    return @{ Code = $processus.ExitCode; Message = ($message -replace '\s+', ' ').Trim() }
}

# La meme commande, par une tache planifiee en compte systeme, supprimee aussitot
function Start-RegSysteme([string]$Arguments) {
    $nom = "InstallationPC-$([guid]::NewGuid())"
    $sortie = Join-Path $env:SystemRoot "Temp\$nom.txt"
    $service = New-Object -ComObject Schedule.Service
    $service.Connect()
    $dossier = $service.GetFolder('\')
    $tache = $service.NewTask(0)
    $tache.Settings.DisallowStartIfOnBatteries = $false
    $tache.Settings.StopIfGoingOnBatteries = $false
    $tache.Settings.ExecutionTimeLimit = 'PT1M'
    $action = $tache.Actions.Create(0)
    $action.Path = "$env:SystemRoot\System32\cmd.exe"
    $action.Arguments = "/d /c `"`"$env:SystemRoot\System32\reg.exe`" $Arguments > `"$sortie`" 2>&1`""
    try {
        $inscrite = $dossier.RegisterTaskDefinition($nom, $tache, 6, 'S-1-5-18', $null, 5)   # 6 : creer ou remplacer, 5 : compte de service
        [void]$inscrite.Run($null)
        $limite = (Get-Date).AddSeconds(60)
        do {
            Start-Sleep -Milliseconds 200
            $code = $dossier.GetTask($nom).LastTaskResult
        } while ($code -in 267009, 267011 -and (Get-Date) -lt $limite)   # en cours, pas encore lancee
        $message = if (Test-Path -LiteralPath $sortie) { [System.IO.File]::ReadAllText($sortie, (Get-CodageReg)) }
        return @{ Code = $code; Message = "Compte systeme : $(($message -replace '\s+', ' ').Trim())" }
    }
    finally {
        try { $dossier.DeleteTask($nom, 0) } catch { Write-Detail "Tache $nom : $($_.Exception.Message)" }
        Remove-Item -LiteralPath $sortie -Force -ErrorAction SilentlyContinue
    }
}

# --- Valeurs gardees d'une etape a l'autre (jamais de mot de passe ici)
function Get-CheminValeurs {
    if (-not $Contexte.Donnees) { throw 'Etape lancee hors InstallationPC : pas de valeurs partagees.' }
    Join-Path $Contexte.Donnees 'valeurs.json'
}
function Get-Valeur([string]$Nom) {
    $chemin = Get-CheminValeurs
    if (-not (Test-Path -LiteralPath $chemin)) { return $null }
    $prop = ([System.IO.File]::ReadAllText($chemin) | ConvertFrom-Json).PSObject.Properties[$Nom]
    if ($prop) { return $prop.Value }
    return $null
}
function Set-Valeur([string]$Nom, $Valeur) {
    $chemin = Get-CheminValeurs
    $table = [ordered]@{}
    if (Test-Path -LiteralPath $chemin) {
        foreach ($prop in ([System.IO.File]::ReadAllText($chemin) | ConvertFrom-Json).PSObject.Properties) { $table[$prop.Name] = $prop.Value }
    }
    $table[$Nom] = $Valeur
    [System.IO.File]::WriteAllText($chemin, ($table | ConvertTo-Json -Depth 4))
}

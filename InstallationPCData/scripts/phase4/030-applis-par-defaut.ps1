# Titre       : Applications par defaut
# Si erreur   : continuer
# Delai       : 10
# Questions   : oui
#
# Regle les applications par defaut des futurs utilisateurs de ce PC : navigateur, PDF, video, etc.
# Au debut de la phase, une fenetre propose une application par categorie, parmi celles installees.
# Windows applique ces choix a la premiere ouverture de session. Les utilisateurs qui ont deja un profil ne changent pas.
# Chacun peut ensuite modifier ses choix. Peut etre relancee sans risque.
# https://learn.microsoft.com/windows-hardware/manufacture/desktop/export-or-import-default-application-associations

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$ListeWindows = Join-Path $env:SystemRoot 'System32\OEMDefaultAssociations.xml'   # remplacee par l'import de DISM
$ListeOrigine = Get-DossierRessource 'applis-windows.xml'                         # sauvegarde de cette liste avant l'import
$Empreinte    = Get-DossierRessource 'applis-importe.sha256'                      # reconnait la liste importee par l'etape
$Photos       = 'Photos de Windows'                                               # deja dans la liste de Windows
$SansChoix    = @('Application de Windows', 'Ne pas changer')                     # garde la liste de Windows pour la categorie

# Nom affiche = nom dans RegisteredApplications, la ou chaque application declare ce qu'elle sait ouvrir.
# "paquet:" : application du Microsoft Store, reconnue par son dossier.
$Applis = @{
    'Google Chrome'        = '^Google Chrome$'
    'Microsoft Edge'       = '^Microsoft Edge$'
    'Mozilla Firefox'      = '^Firefox-'
    'Foxit PDF Reader'     = '^Foxit (PDF )?Reader$'
    'Adobe Acrobat Reader' = '^(Adobe )?Acrobat'
    'VLC'                  = '^VLC$'
    'Outlook classique'    = '^Outlook\.Application\.\d+$'
    'Microsoft 365'        = '^(Word|Excel|PowerPoint)\.Application\.\d+$'
    'LibreOffice'          = '^LibreOffice'
    'Paint'                = '^Paint$', 'paquet:Microsoft.Paint_'
    'Bloc-notes'           = '^Notepad$', 'paquet:Microsoft.WindowsNotepad_'
}

# Choix : le premier est propose au depart, les suivants dans l'ordre s'il est absent
$Categories = @(
    @{ Nom = 'Navigateur'; Types = 'http https .htm .html .shtml .xht .xhtml .svg'; Choix = 'Google Chrome', 'Microsoft Edge', 'Mozilla Firefox' }
    @{ Nom = 'PDF'; Types = '.pdf'; Choix = 'Foxit PDF Reader', 'Adobe Acrobat Reader', 'Microsoft Edge', 'Google Chrome', 'Mozilla Firefox' }
    @{ Nom = 'Video'; Types = '.mp4 .m4v .mp4v .mkv .avi .mov .wmv .asf .mpg .mpeg .mpe .m1v .m2v .m2t .m2ts .mts .ts .vob .webm .flv .3gp .3gpp .3g2 .3gp2 .ogv .divx'; Choix = 'VLC', 'Application de Windows' }
    @{ Nom = 'Musique'; Types = '.mp3 .wav .flac .aac .m4a .wma .ogg .oga .opus .aif .aiff .ape .mka .ac3 .m3u'; Choix = 'VLC', 'Application de Windows' }
    @{ Nom = 'Images'; Types = '.jpg .jpeg .jpe .jfif .png .bmp .dib .gif .tif .tiff .webp .heic .heif .avif'; Choix = $Photos, 'Ne pas changer', 'Paint' }
    @{ Nom = 'Mail et agenda'; Types = 'mailto .eml .msg .ics .vcf webcal'; Choix = 'Outlook classique', 'Ne pas changer' }
    @{ Nom = 'Archives'; Types = '.zip .7z .rar .tar .gz .tgz .bz2 .tbz2 .xz .txz'; Choix = '7-Zip', 'Application de Windows' }
    @{ Nom = 'Texte'; Types = '.txt .log'; Choix = 'Bloc-notes', 'Ne pas changer' }
    @{ Nom = 'Word, Excel, PowerPoint'; Types = '.doc .docx .docm .dot .dotx .dotm .rtf .xls .xlsx .xlsm .xlsb .xlt .xltx .xltm .csv .ppt .pptx .pptm .pps .ppsx .ppsm .pot .potx .potm'; Choix = 'Microsoft 365', 'LibreOffice', 'Ne pas changer'; Libre = $true }   # l'une ou l'autre suite, sans remarque
)
$TypesOpenDocument = '.odt .ods .odp'   # sans question : LibreOffice s'il est la, sinon Microsoft 365

# 7-Zip ne declare rien a l'installation : l'etape cree ses types. Nombre : icone dans 7z.dll.
$Icones7Zip = @{ '.7z' = 0; '.zip' = 1; '.bz2' = 2; '.tbz2' = 2; '.rar' = 3; '.tar' = 13; '.gz' = 14; '.tgz' = 14; '.xz' = 23; '.txz' = 23 }

$Ui = @{}

# --- Applications installees
function Get-Dossier7Zip {
    foreach ($nom in 'Path64', 'Path') {
        $dossier = [string][Microsoft.Win32.Registry]::GetValue('HKEY_LOCAL_MACHINE\SOFTWARE\7-Zip', $nom, '')
        if ($dossier -and (Test-Path -LiteralPath (Join-Path $dossier '7zFM.exe'))) { return $dossier.TrimEnd('\') }
    }
    return ''
}

# Types qu'une application sait ouvrir : @{ '.pdf' = 'FoxitReader.Document' }. Vide si elle n'est pas installee.
function Get-TypesAppli([string]$Nom) {
    $types = @{}
    if ($Nom -eq '7-Zip') {
        if (Get-Dossier7Zip) { foreach ($type in $Icones7Zip.Keys) { $types[$type] = "7-Zip$type" } }
        return $types
    }
    foreach ($ruche in 'HKLM:', 'HKCU:') {   # HKCU : applications du Store
        $liste = Get-Item -LiteralPath "$ruche\SOFTWARE\RegisteredApplications" -ErrorAction SilentlyContinue
        if (-not $liste) { continue }
        foreach ($entree in $liste.GetValueNames()) {
            $chemin = [string]$liste.GetValue($entree)
            $trouve = foreach ($motif in $Applis[$Nom]) {
                if ($motif -like 'paquet:*') { $chemin.Contains('\Packages\' + $motif.Substring(7)) } else { $entree -match $motif }
            }
            if ($trouve -notcontains $true) { continue }
            foreach ($genre in 'FileAssociations', 'URLAssociations') {
                foreach ($dossier in $chemin, ($chemin -replace '^SOFTWARE\\', 'SOFTWARE\WOW6432Node\')) {   # le second : application 32 bits
                    $cle = Get-Item -LiteralPath "$ruche\$dossier\$genre" -ErrorAction SilentlyContinue
                    if (-not $cle) { continue }
                    foreach ($type in $cle.GetValueNames()) {
                        $progId = [string]$cle.GetValue($type)
                        if ($type -and $progId -and (Test-Path -LiteralPath "Registry::HKEY_CLASSES_ROOT\$progId")) { $types[$type] = $progId }
                    }
                    break
                }
            }
        }
    }
    return $types
}

# Applications de la categorie presentes sur ce PC, dans l'ordre
function Get-ChoixPossibles($Categorie) {
    $demandes = $Categorie.Types -split ' '
    return @($Categorie.Choix | Where-Object {
        if ($_ -eq $Photos) { [bool](Get-AppxPackage -Name Microsoft.Windows.Photos) }
        else { $SansChoix -contains $_ -or @((Get-TypesAppli $_).Keys | Where-Object { $demandes -contains $_ }) }
    })
}

# --- Question
function Show-FenetreApplis {
    $Ui.Listes = @{}
    $Ui.Bouton = ''
    $Ui.Lignes = @(foreach ($categorie in $Categories) {
        $possibles = @(Get-ChoixPossibles $categorie)
        @{ Nom = $categorie.Nom; Possibles = $possibles; Note = $(if (-not $categorie.Libre -and $possibles -notcontains $categorie.Choix[0]) { "$($categorie.Choix[0]) n'est pas installe" }) }
    })
    $boutons = @(
        @{ Texte = 'Valider'; Icone = 0xE73E; Action = { $Ui.Bouton = 'Valider'; $FenetreEtape.Close() } }
        @{ Texte = 'Ne rien changer'; Icone = 0xE711; Action = { $Ui.Bouton = 'Rien'; $FenetreEtape.Close() } }
    )
    Show-FenetreEtape 'Applications par defaut' "Applications par defaut des futurs utilisateurs.`r`nSeules celles installees sur ce PC sont proposees." 0xE7AC $boutons -Contenu {
        param($fenetre, $px, $y)
        foreach ($ligne in $Ui.Lignes) {
            $label = New-Object System.Windows.Forms.Label
            $label.Text = $ligne.Nom
            $label.SetBounds((& $px 12), ($y + (& $px 4)), (& $px 156), (& $px 20))
            $menu = New-Object System.Windows.Forms.ComboBox
            $menu.DropDownStyle = 'DropDownList'
            $menu.FlatStyle = 'Flat'
            $menu.BackColor = Get-Couleur 'Bouton'
            $menu.ForeColor = Get-Couleur 'Texte'
            $menu.SetBounds((& $px 172), $y, (& $px 212), (& $px 24))
            foreach ($nom in $ligne.Possibles) { [void]$menu.Items.Add($nom) }
            if ($menu.Items.Count) { $menu.SelectedIndex = 0 }
            $note = New-Object System.Windows.Forms.Label
            $note.Text = $ligne.Note
            $note.ForeColor = Get-Couleur 'attention'
            $note.SetBounds((& $px 396), ($y + (& $px 4)), (& $px 250), (& $px 20))
            $fenetre.Controls.AddRange(@($label, $menu, $note))
            $Ui.Listes[$ligne.Nom] = $menu
            $y += & $px 32
        }
        $Ui.Largeur = & $px $(if (@($Ui.Lignes | Where-Object { $_.Note })) { 658 } else { 396 })
        $fenetre.Add_Load({   # plus large que les boutons, pour les remarques
            $droite = $this.Right
            $this.ClientSize = New-Object System.Drawing.Size($Ui.Largeur, $this.ClientSize.Height)
            $this.Left = $droite - $this.Width
        })
        return $y + (& $px 8)
    } | Out-Null
}

# --- Liste de Windows
# DISM remplace la liste de Windows : l'original est garde pour repartir de lui a chaque lancement.
# Il est repris si Windows a change sa liste depuis, par exemple avec une mise a jour.
function Get-ListeOrigine {
    if (Test-Path -LiteralPath $ListeWindows) {
        $importe = if (Test-Path -LiteralPath $Empreinte) { [System.IO.File]::ReadAllText($Empreinte).Trim() } else { '' }
        if (-not (Test-Path -LiteralPath $ListeOrigine) -or (Get-FileHash -LiteralPath $ListeWindows).Hash -ne $importe) {
            [void][System.IO.Directory]::CreateDirectory((Split-Path -Parent $ListeOrigine))
            Copy-Item -LiteralPath $ListeWindows -Destination $ListeOrigine -Force
            Write-Detail "Liste de Windows gardee : $ListeOrigine"
        }
    }
    $xml = New-Object System.Xml.XmlDocument
    if (Test-Path -LiteralPath $ListeOrigine) { $xml.Load($ListeOrigine) } else { $xml.LoadXml('<?xml version="1.0" encoding="UTF-8"?><DefaultAssociations />') }
    if (-not $xml.DocumentElement -or $xml.DocumentElement.Name -ne 'DefaultAssociations') { throw "Liste de Windows illisible : $ListeOrigine" }
    return $xml
}

function Get-Association($Xml, [string]$Type) {
    return $Xml.DocumentElement.ChildNodes | Where-Object { $_.Name -eq 'Association' -and $_.GetAttribute('Identifier') -eq $Type } | Select-Object -First 1
}

function Set-Association($Xml, [string]$Type, [string]$ProgId, [string]$Appli) {
    $noeud = Get-Association $Xml $Type
    if (-not $noeud) { $noeud = $Xml.DocumentElement.AppendChild($Xml.CreateElement('Association')) }
    $noeud.RemoveAllAttributes()   # et ses consignes de remplacement, prevues pour l'application de Windows
    $noeud.SetAttribute('Identifier', $Type)
    $noeud.SetAttribute('ProgId', $ProgId)
    $noeud.SetAttribute('ApplicationName', $Appli)
}

function Import-Liste($Xml) {
    $fichier = Join-Path $env:TEMP 'InstallationPC-applis.xml'
    try {
        $Xml.Save($fichier)
        $sortie = & "$env:SystemRoot\System32\dism.exe" /Online "/Import-DefaultAppAssociations:$fichier"
        $code = $LASTEXITCODE
        foreach ($ligne in $sortie | Where-Object { $_.Trim() }) { Write-Detail "  $ligne" }
        if ($code -ne 0) { throw "DISM a refuse la liste, code $code." }
    }
    finally { Remove-Item -LiteralPath $fichier -Force -ErrorAction SilentlyContinue }
    [System.IO.File]::WriteAllText($Empreinte, (Get-FileHash -LiteralPath $ListeWindows).Hash)
}

function Register-7Zip {
    $dossier = Get-Dossier7Zip
    foreach ($type in $Icones7Zip.Keys) {
        $cle = "HKEY_LOCAL_MACHINE\SOFTWARE\Classes\7-Zip$type"
        Set-Registre $cle '' "Archive $($type.Substring(1))"
        Set-Registre "$cle\DefaultIcon" '' "$dossier\7z.dll,$($Icones7Zip[$type])"
        Set-Registre "$cle\shell\open\command" '' "`"$dossier\7zFM.exe`" `"%1`""
    }
}

Invoke-Etape -Questions {
    Write-Info 'En attente du choix dans la fenetre.'
    Show-FenetreApplis
    if (-not $Ui.Bouton) { return }
    $choix = @{}
    if ($Ui.Bouton -eq 'Valider') { foreach ($categorie in $Categories) { $choix[$categorie.Nom] = [string]$Ui.Listes[$categorie.Nom].SelectedItem } }
    Save-Reponse @{ Choix = $choix }
} -Valide {
    param($Reponse)
    foreach ($categorie in $Categories) {   # application desinstallee depuis : reposer la question
        $nom = [string]$Reponse.Choix.($categorie.Nom)
        if ($nom -and @(Get-ChoixPossibles $categorie) -notcontains $nom) { return $false }
    }
    return $true
} -Action {
    param($Reponse)
    if (-not @($Reponse.Choix.PSObject.Properties)) { Exit-Ignoree 'Applications par defaut laissees comme elles sont.' }
    $xml = Get-ListeOrigine
    $attendus = @{}
    foreach ($categorie in $Categories) {
        $nom = [string]$Reponse.Choix.($categorie.Nom)
        if ($nom -eq $Photos) { Write-Info "$($categorie.Nom) : $nom, comme dans la liste de Windows."; continue }
        if (-not $nom -or $SansChoix -contains $nom) { Write-Info "$($categorie.Nom) : pas de changement."; continue }
        if ($nom -eq '7-Zip') { Register-7Zip }
        $types = Get-TypesAppli $nom
        $faits = @(foreach ($type in $categorie.Types -split ' ') {
            if ($types[$type]) { Set-Association $xml $type $types[$type] $nom; $attendus[$type] = $types[$type]; $type }
        })
        Write-Info "$($categorie.Nom) : $nom ($($faits -join ' '))"
    }
    $nom = @('LibreOffice', 'Microsoft 365') | Where-Object { (Get-TypesAppli $_).Count } | Select-Object -First 1
    if ($nom) {
        $types = Get-TypesAppli $nom
        foreach ($type in $TypesOpenDocument -split ' ') { if ($types[$type]) { Set-Association $xml $type $types[$type] $nom; $attendus[$type] = $types[$type] } }
        Write-Info "Documents OpenDocument : $nom ($TypesOpenDocument)"
    }

    Import-Liste $xml
    $relu = New-Object System.Xml.XmlDocument
    $relu.Load($ListeWindows)
    $manquants = @($attendus.Keys | Where-Object { $noeud = Get-Association $relu $_; -not $noeud -or $noeud.GetAttribute('ProgId') -ne $attendus[$_] })
    if ($manquants) { Exit-Erreur "Windows n'a pas garde : $($manquants -join ' ')" }
    Write-Succes "$($attendus.Count) types de fichiers et de liens regles pour les futurs utilisateurs."

    # Une strategie passe a chaque ouverture de session, par-dessus ces choix
    $strategie = [string][Microsoft.Win32.Registry]::GetValue('HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\System', 'DefaultAssociationsConfiguration', '')
    if ($strategie) { Exit-Avertissement "Une strategie (GPO) impose deja des applications par defaut et passera avant ces choix : $strategie" }
}

# Titre       : Pilotes
# Si erreur   : arreter
# Delai       : 120
#
# Installe les pilotes proposes par Windows Update. Aucun logiciel de fabricant.
#   Marques de $MarquesCompletes : tous les pilotes proposes
#   Autres marques               : seulement pour les peripheriques sans pilote ou en erreur
# BIOS et firmwares : jamais installes ici.
# Avec $Installer = $false, le script cherche et liste, sans rien telecharger ni installer.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

# --- Reglages
$Installer        = $true    # $false : lister seulement
$MarquesCompletes = '^(Dell|HP\b|Hewlett-Packard|ASUS)'
$PassesMax        = 3        # un pilote installe peut faire apparaitre d'autres peripheriques
$AttenteMaxMin    = 15       # si Windows installe deja des mises a jour

# --- Suivi
$Alertes = New-Object 'System.Collections.Generic.List[string]'
$Vus     = @{}               # pilotes deja traites pendant ce lancement
$Suivi   = @{ Installes = 0; Trouves = 0; Redemarrer = $false }
function Add-Alerte([string]$Texte) { $Alertes.Add($Texte); Write-Attention $Texte }

# Texte d'une erreur, avec le code de Windows Update (0x8024....)
function Get-TexteErreur($Erreur) {
    $origine = $Erreur.Exception.GetBaseException()
    return ('{0} (0x{1:X8})' -f $origine.Message.Trim(), $origine.HResult)
}

# --- Windows Update
function Search-Pilote($Session) {
    $recherche = $Session.CreateUpdateSearcher()
    $recherche.ServerSelection = 2   # Windows Update, meme si un serveur interne est configure
    $resultat = $recherche.Search("IsInstalled=0 and IsHidden=0 and Type='Driver'")
    if (@(2, 3) -notcontains [int]$resultat.ResultCode) { throw "recherche refusee, resultat $($resultat.ResultCode)" }
    foreach ($maj in $resultat.Updates) { $maj }
}

function Test-Firmware($Maj) {
    return "$($Maj.DriverClass)" -eq 'Firmware' -or "$($Maj.DriverHardwareID)" -like 'UEFI\*' -or "$($Maj.Title)" -match '\b(BIOS|UEFI|Firmware)\b'
}

# Vrai si le pilote correspond a un peripherique en defaut
function Test-Utile($Maj, $Defauts) {
    $id = "$($Maj.DriverHardwareID)"
    if (-not $id) { return $false }
    foreach ($p in $Defauts) { if ($p.Ids -contains $id) { return $true } }
    return $false
}

# Liste les pilotes trouves et retourne ceux a installer
function Select-Pilote($Majs, [bool]$Complet, $Defauts) {
    foreach ($maj in $Majs) {
        $id = "$($maj.Identity.UpdateID)"
        if ($Vus.ContainsKey($id)) { continue }
        # Un pilote non retenu pourra le devenir a la passe suivante : il n'est note qu'une fois
        $motif = ''
        if (Test-Firmware $maj) { $motif = 'BIOS ou firmware' }
        elseif ("$($maj.DriverClass)" -eq 'SoftwareComponent' -and "$($maj.DriverProvider)" -match $MarquesCompletes) { $motif = 'logiciel du fabricant' }
        elseif (-not $Complet -and -not (Test-Utile $maj $Defauts)) { $motif = 'le peripherique marche deja' }
        if ($motif) {
            if (-not $Vus.ContainsKey("note $id")) { $Vus["note $id"] = $true; Write-Info "Laisse de cote ($motif) : $($maj.Title)" }
            continue
        }
        $Vus[$id] = $true
        $Suivi.Trouves++
        Write-Info "A installer : $($maj.Title)"
        $maj
    }
}

function New-Lot($Maj) {
    $lot = New-Object -ComObject Microsoft.Update.UpdateColl
    [void]$lot.Add($Maj)
    return , $lot
}

# Telecharge un pilote. Retourne $true si c'est fait.
function Save-Pilote($Session, $Maj) {
    try {
        if (-not $Maj.EulaAccepted) { $Maj.AcceptEula() }
        if ($Maj.IsDownloaded) { return $true }
        $outil = $Session.CreateUpdateDownloader()
        $outil.Updates = New-Lot $Maj
        $resultat = $outil.Download()
        if ([int]$resultat.ResultCode -eq 2) { return $true }
        Add-Alerte ('Telechargement rate : {0} (0x{1:X8})' -f $Maj.Title, [int]$resultat.GetUpdateResult(0).HResult)
    }
    catch { Add-Alerte "Telechargement rate : $($Maj.Title), $(Get-TexteErreur $_)" }
    return $false
}

function Install-Pilote($Outil, $Maj) {
    try {
        $Outil.Updates = New-Lot $Maj
        $resultat = $Outil.Install()
        if ($resultat.RebootRequired) { $Suivi.Redemarrer = $true }
        if ([int]$resultat.ResultCode -eq 2) { $Suivi.Installes++; Write-Info "Installe : $($Maj.Title)"; return }
        Add-Alerte ('Installation ratee : {0} (0x{1:X8})' -f $Maj.Title, [int]$resultat.GetUpdateResult(0).HResult)
    }
    catch { Add-Alerte "Installation ratee : $($Maj.Title), $(Get-TexteErreur $_)" }
}

# Attend la fin d'une installation deja lancee par Windows
function Wait-Installeur($Outil) {
    $chrono = [System.Diagnostics.Stopwatch]::StartNew()
    while ($Outil.IsBusy) {
        if ($chrono.Elapsed.TotalMinutes -ge $AttenteMaxMin) { throw "Windows installe deja des mises a jour depuis plus de $AttenteMaxMin min" }
        Write-Detail 'Windows installe deja des mises a jour, attente'
        Start-Sleep -Seconds 15
    }
}

Invoke-Etape {
    # --- Marque : gardee par les verifications, sinon relue
    Write-Avancement 2 'Marque du PC'
    $pc = Get-CimInstance Win32_ComputerSystem
    $marque = ''
    if ($Contexte.Donnees) { $marque = "$(Get-Valeur 'Marque')".Trim() }
    if (-not $marque) { $marque = "$($pc.Manufacturer)".Trim() }
    # PC assemble : la marque est celle de la carte mere, pas du PC
    $assemble = "$($pc.Model)".Trim() -match '^(System Product Name|All Series|To be filled.*|Default string)$'
    $complet = $marque -match $MarquesCompletes -and -not $assemble
    Write-Info "Marque : $marque$(if ($assemble) { ' (PC assemble)' })"
    if ($complet) { Write-Info 'Choix : tous les pilotes proposes par Windows Update' }
    else { Write-Info 'Choix : seulement les peripheriques sans pilote ou en erreur' }
    if (-not $Installer) { Write-Info 'MODE LISTE : rien ne sera telecharge ni installe' }

    # --- Avant
    Write-Avancement 5 'Peripheriques'
    $defauts = @(Get-PeripheriqueEnDefaut)
    foreach ($p in $defauts) { Write-Info "A regler : $($p.Texte)" }
    if (-not $defauts) { Write-Info 'Tous les peripheriques ont un pilote et fonctionnent' }

    # --- Recherche et installation
    $session = New-Object -ComObject Microsoft.Update.Session
    for ($passe = 1; $passe -le $PassesMax; $passe++) {
        # Chaque passe occupe sa part de la barre, de 10 a 90
        $part = 80 / $PassesMax
        $debut = 10 + ($passe - 1) * $part
        Write-Avancement $debut "Recherche des pilotes, passe $passe (plusieurs minutes possibles)"
        try { $majs = @(Search-Pilote $session) }
        catch { Add-Alerte "Windows Update ne repond pas : $(Get-TexteErreur $_)"; break }
        $choix = @(Select-Pilote $majs $complet $defauts)
        if (-not $choix) { Write-Info "Passe $passe : aucun pilote a installer"; break }
        if (-not $Installer) { break }

        # Tout telecharger d'abord : un pilote reseau installe peut couper la connexion
        $prets = @()
        for ($i = 0; $i -lt $choix.Count; $i++) {
            Write-Avancement ($debut + $part * (0.1 + 0.4 * $i / $choix.Count)) "Telechargement $($i + 1)/$($choix.Count) : $($choix[$i].Title)"
            if (Save-Pilote $session $choix[$i]) { $prets += $choix[$i] }
        }
        if (-not $prets) { break }

        $outil = $session.CreateUpdateInstaller()
        $outil.AllowSourcePrompts = $false
        try { $outil.ForceQuiet = $true } catch { Write-Detail "Mode silencieux refuse : $($_.Exception.Message)" }
        try { Wait-Installeur $outil } catch { Add-Alerte $_.Exception.Message; break }
        for ($i = 0; $i -lt $prets.Count; $i++) {
            Write-Avancement ($debut + $part * (0.5 + 0.5 * $i / $prets.Count)) "Installation $($i + 1)/$($prets.Count) : $($prets[$i].Title)"
            Install-Pilote $outil $prets[$i]
        }
        Start-Sleep -Seconds 10   # Windows detecte les peripheriques en arriere-plan
        $defauts = @(Get-PeripheriqueEnDefaut)
        if ($Suivi.Redemarrer) { break }
    }

    # --- Bilan : la derniere alerte est celle que la fenetre affiche
    Write-Avancement 95 'Bilan'
    $reste = @($defauts | ForEach-Object { $_.Texte })
    if (-not $Installer) {
        $texte = "MODE LISTE, rien n'est installe. $($Suivi.Trouves) pilote(s) a installer (voir le journal)"
        if ($reste) { $texte += ". $($reste.Count) peripherique(s) a regler : $($reste -join ' ; ')" }
        if ($Alertes.Count) { $texte += ". $($Alertes -join ' ; ')" }
        Exit-Avertissement $texte
    }
    $texte = "$($Suivi.Installes) pilote(s) installe(s) sur $($Suivi.Trouves)"
    # Avant le redemarrage demande, un peripherique peut encore paraitre en defaut
    if ($reste) { $Alertes.Add("$($reste.Count) peripherique(s) a regler$(if ($Suivi.Redemarrer) { ', a revoir apres le redemarrage' }) : $($reste -join ' ; ')") }
    if ($Alertes.Count) { Write-Attention "$texte. $($Alertes -join ' ; ')" } else { Write-Succes $texte }
    if ($Suivi.Redemarrer) { Exit-Redemarrage 'Redemarrage necessaire pour finir les pilotes' }
    if ($Alertes.Count) { exit 101 }
}

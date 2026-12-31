# Titre       : Windows Update
# Si erreur   : arreter
# Delai       : 270
# Essais      : 7
#
# Installe les mises a jour proposees par Windows Update, y compris les facultatives, et redemarre si besoin.
#   Nouvelle version du meme Windows (22H2, 25H2...) : installee, apres toutes les autres
#   Pilotes : memes regles que 020-pilotes.ps1
#   Jamais : preversions, passage de Windows 10 a 11, BIOS et firmwares
# Ne change aucune strategie : si les mises a jour sont bloquees, l'etape finit en avertissement.
# Avec $Installer = $false, le script cherche et liste, sans rien telecharger, installer ni redemarrer.
# Une fenetre montre les mises a jour et propose d'ouvrir WUMT ou Windows Update.
# Une fois tout termine, elle se ferme seule apres un compte a rebours. Apres un avertissement aussi en mode automatique,
# sinon l'etape attend que l'informaticien la ferme.
param([string]$FenetreSuivi)   # donne seulement quand le script se relance pour afficher la fenetre, voir Open-Fenetre

. (Join-Path $PSScriptRoot '..\_commun.ps1')

# --- Fenetre : le script relance avec -FenetreSuivi n'execute que ce bloc
# WUMT vient de InstallationPCData\software\WUMT, telecharge du depot par le programme au demarrage.
if ($FenetreSuivi) {
    $DossierWumt = Get-DossierRessource 'software\WUMT'

    # Ouvre le premier programme du dossier, quel que soit son nom
    function Open-Wumt {
        $wumt = Get-ChildItem -LiteralPath $DossierWumt -Filter '*.exe' -File -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -First 1
        if (-not $wumt) { throw "WUMT est absent : aucun programme dans $DossierWumt" }
        Start-Process -FilePath $wumt.FullName -WorkingDirectory $DossierWumt
    }

    Show-FenetreEtape 'Windows Update' 'Preparation...' 0xE895 @(
        @{ Texte = 'Ouvrir WUMT'; Icone = 0xE90F; Action = { Open-Wumt } }
        @{ Texte = 'Ouvrir Windows Update'; Icone = 0xE895; Action = { Start-Process 'ms-settings:windowsupdate' } }
    ) $FenetreSuivi
    exit 0
}

# --- Reglages
$Installer        = $true    # $false : lister seulement
$MarquesCompletes = '^(Dell|HP\b|Hewlett-Packard|ASUS)'   # comme dans 020-pilotes.ps1
$RedemarragesMax  = 5        # garder "Essais", en haut, au-dessus de cette valeur + 1
$PassesMax        = 4        # recherches par lancement : une mise a jour peut en debloquer d'autres
$EspaceMinGo      = 10
$AttenteMaxMin    = 15       # si Windows installe deja des mises a jour
$FenetreMaxMin    = 30       # si personne ne la ferme, fermee au bout de ce temps
$FermetureSec     = 30       # compte a rebours quand tout va bien

$CleDemande       = 'SOFTWARE\InstallationPC\WindowsUpdateRedemarrage'   # cle volatile : seul un vrai redemarrage l'efface
$CategorieVersion = '3689bdc8-b205-4af4-8d4a-a63924c5e9d5'            # "Upgrades" : nouvelles versions de Windows

# --- Suivi
$Essai   = [math]::Max(1, [int]"0$($Contexte.Essai)")   # 2 ou plus : l'etape reprend apres un redemarrage
$Alertes = New-Object 'System.Collections.Generic.List[string]'
$Vus     = @{}               # mises a jour deja traitees pendant ce lancement
$Suivi   = @{ Installees = 0; Trouvees = 0; Redemarrer = $false; Pourcent = 0; Texte = ''; Processus = $null }
$Lignes  = [ordered]@{}      # lignes de la fenetre, par identifiant
function Add-Alerte([string]$Texte) { $Alertes.Add($Texte); Write-Attention $Texte }

# Texte d'une erreur, avec le code de Windows Update (0x8024....)
function Get-TexteErreur($Erreur) {
    $origine = $Erreur.Exception.GetBaseException()
    return ('{0} (0x{1:X8})' -f $origine.Message.Trim(), $origine.HResult)
}

# --- Suivi affiche dans la fenetre. Processus a part : elle reste utilisable pendant une installation.
$FichierSuivi = Join-Path $(if ($Contexte.Donnees) { $Contexte.Donnees } else { $env:TEMP }) 'windows-update.json'

function Update-Fenetre([bool]$Fini = $false, [int]$Fermeture = 0, [bool]$Alerte = $true) {
    $texte = $Suivi.Texte
    if ($Suivi.Redemarrer -and -not $Fini) { $texte += "`r`nLe PC devra redemarrer a la fin de ces installations." }
    Write-SuiviFenetre $FichierSuivi $texte $Suivi.Pourcent @($Lignes.Values) $Fini $Fermeture $Alerte
}

# Avancement, dans le programme et dans la fenetre
function Set-Avancement([int]$Pourcent, [string]$Texte) {
    Write-Avancement $Pourcent $Texte
    $Suivi.Pourcent = $Pourcent
    $Suivi.Texte = $Texte
    Update-Fenetre
}

function Set-Ligne($Maj, [string]$Etat, [string]$Niveau) {
    $genre = if ([int]$Maj.Type -eq 2) { 'Pilote' } elseif (Test-Version $Maj) { 'Version' } elseif ($Maj.BrowseOnly) { 'Facultative' } else { 'Mise a jour' }
    $Lignes["$($Maj.Identity.UpdateID)"] = @{ Nom = "$($Maj.Title)"; Genre = $genre; Etat = $Etat; Niveau = $Niveau }
    Update-Fenetre
}

# Apres un redemarrage, garde a l'ecran ce qui est deja installe
function Import-Lignes {
    if ($Essai -le 1 -or -not (Test-Path -LiteralPath $FichierSuivi)) { return }
    try {
        $i = 0
        foreach ($ligne in @(([System.IO.File]::ReadAllText($FichierSuivi) | ConvertFrom-Json).Lignes)) {
            if ($ligne.Niveau -eq 'ok') { $i++; $Lignes["avant $i"] = @{ Nom = $ligne.Nom; Genre = $ligne.Genre; Etat = 'Installee'; Niveau = 'ok' } }
        }
    } catch { Write-Detail "Suivi precedent illisible : $($_.Exception.Message)" }
}

# Affiche le bilan et attend la fermeture de la fenetre. Si elle est deja fermee, n'attend pas.
# Elle se ferme seule si tout va bien ou en mode automatique.
function Wait-Fenetre([string]$Texte, [bool]$Alerte = $true) {
    if (-not $Suivi.Processus -or $Suivi.Processus.HasExited) { return }
    $delai = $Contexte.Auto
    if (-not $Alerte -and -not $delai) { $delai = $FermetureSec }
    $Suivi.Texte = "$Texte. "
    if ($delai) { $Suivi.Texte += 'Fermeture automatique, un clic dans la liste l''arrete.' }
    else { $Suivi.Texte += 'Fermer cette fenetre pour continuer.' }
    $Suivi.Pourcent = 100
    Update-Fenetre $true $delai $Alerte
    Write-Info 'La suite attend la fermeture de la fenetre Windows Update'
    Start-Sonnerie
    if (-not $Suivi.Processus.WaitForExit([int]($FenetreMaxMin * 60000))) { Close-Fenetre }
    Stop-Sonnerie
}

function Exit-Bilan([string]$Texte) {
    Write-Attention $Texte
    Wait-Fenetre $Texte
    exit 101
}

# Le filtre ne vise que la fenetre : l'etape elle-meme est lancee sans -FenetreSuivi
function Close-Fenetre {
    Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe' AND CommandLine LIKE '%030-windows-update.ps1%-FenetreSuivi%'" |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
}

function Open-Fenetre {
    try {
        Close-Fenetre   # reste d'un lancement coupe
        $info = New-Object System.Diagnostics.ProcessStartInfo
        $info.FileName = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
        $info.Arguments = '-NoProfile -STA -ExecutionPolicy Bypass -File "{0}" -FenetreSuivi "{1}"' -f $PSCommandPath, $FichierSuivi
        $info.WorkingDirectory = $env:SystemRoot   # pas dans scripts : le dossier doit pouvoir etre remplace
        $info.UseShellExecute = $false
        $info.CreateNoWindow = $true
        $Suivi.Processus = [System.Diagnostics.Process]::Start($info)
    } catch { Write-Info "Fenetre indisponible : $($_.Exception.Message)" }
}

# --- Blocages voulus : lus et respectes, jamais modifies
function Get-ValeurRegistre([string]$Chemin, [string]$Nom) {
    $cle = Get-ItemProperty -LiteralPath $Chemin -ErrorAction SilentlyContinue
    if ($cle -and $cle.PSObject.Properties[$Nom]) { return $cle.$Nom }
    return $null
}

function Get-Blocage {
    $service = Get-CimInstance Win32_Service -Filter "Name = 'wuauserv'"
    if (-not $service) { 'service Windows Update absent' }
    elseif ($service.StartMode -eq 'Disabled') { 'service Windows Update desactive' }
    $base = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
    foreach ($nom in @('DisableWindowsUpdateAccess', 'SetDisableUXWUAccess', 'DoNotConnectToWindowsUpdateInternetLocations')) {
        if ((Get-ValeurRegistre $base $nom) -eq 1) { "strategie $nom" }
    }
    if ((Get-ValeurRegistre "$base\AU" 'NoAutoUpdate') -eq 1) { 'strategie NoAutoUpdate' }
    $fin = "$(Get-ValeurRegistre 'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings' 'PauseUpdatesExpiryTime')"
    $date = [DateTimeOffset]::MinValue
    if ([DateTimeOffset]::TryParse($fin, [ref]$date) -and $date -gt [DateTimeOffset]::Now) { "mises a jour en pause jusqu'au $($date.ToString('dd/MM/yyyy'))" }
}

# --- Redemarrage
function Test-DemandeEnCours {
    $cle = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($CleDemande)
    if ($cle) { $cle.Dispose(); return $true }
    return $false
}

# Redemarre et relance l'etape, ou passe a la suite apres $RedemarragesMax redemarrages
function Exit-PourRedemarrer {
    if ($Essai -gt $RedemarragesMax) {
        $texte = "Windows demande encore un redemarrage apres $RedemarragesMax redemarrages. Mises a jour a verifier a la main"
        Write-Attention $texte
        Wait-Fenetre $texte
        Exit-Redemarrage 'Dernier redemarrage, puis etape suivante'
    }
    $cle = [Microsoft.Win32.Registry]::LocalMachine.CreateSubKey($CleDemande, [Microsoft.Win32.RegistryKeyPermissionCheck]::Default, [Microsoft.Win32.RegistryOptions]::Volatile)
    if ($cle) { $cle.Dispose() }
    Close-Fenetre
    Exit-Reprise "Redemarrage $Essai sur $RedemarragesMax au maximum, puis suite des mises a jour"
}

# --- Pilotes : memes regles que 020-pilotes.ps1
# Identifiants des peripheriques sans pilote ou en erreur
function Get-IdEnDefaut {
    foreach ($p in Get-CimInstance Win32_PnPEntity) {
        $secours = $p.Service -eq 'BasicDisplay' -and $p.PNPDeviceID -notlike 'ROOT\*'
        if (-not $secours -and @(0, 14, 22, 45) -contains [int]$p.ConfigManagerErrorCode) { continue }
        if ($p.ConfigManagerErrorCode -eq 24 -and $p.Service -eq 'i8042prt') { continue }
        @($p.HardwareID) + @($p.CompatibleID) | Where-Object { $_ }
    }
}

# Vrai si le PC est d'une marque dont on prend tous les pilotes. PC assemble : la marque est celle de la carte mere.
function Test-MarqueComplete {
    $pc = Get-CimInstance Win32_ComputerSystem
    $assemble = "$($pc.Model)".Trim() -match '^(System Product Name|All Series|To be filled.*|Default string)$'
    return "$($pc.Manufacturer)".Trim() -match $MarquesCompletes -and -not $assemble
}

# --- Tri
function Test-Version($Maj) {
    foreach ($categorie in $Maj.Categories) { if ("$($categorie.CategoryID)" -eq $CategorieVersion) { return $true } }
    return $false
}

# Raison de laisser une mise a jour de cote, ou rien
function Get-Motif($Maj, $Pc) {
    $titre = "$($Maj.Title)"
    if ([int]$Maj.Type -eq 2) {
        if ("$($Maj.DriverClass)" -eq 'Firmware' -or "$($Maj.DriverHardwareID)" -like 'UEFI\*' -or $titre -match '\b(BIOS|UEFI|Firmware)\b') { return 'BIOS ou firmware' }
        if ("$($Maj.DriverClass)" -eq 'SoftwareComponent' -and "$($Maj.DriverProvider)" -match $MarquesCompletes) { return 'logiciel du fabricant' }
        if (-not $Pc.Complet -and $Pc.Defauts -notcontains "$($Maj.DriverHardwareID)") { return 'le peripherique marche deja' }
        return
    }
    # Les titres citent le Windows vise : "Windows 11, version 25H2"
    $cites = @([regex]::Matches($titre, 'Windows\s+(\d{2})\b') | ForEach-Object { [int]$_.Groups[1].Value })
    $version = Test-Version $Maj
    if ($cites -and $cites -notcontains $Pc.Windows) { return 'autre Windows' }
    if ($version -and (-not $cites -or @($cites | Where-Object { $_ -gt $Pc.Windows }))) { return 'changement de Windows' }
    # Le titre depend de la langue. Une cumulative facultative, ou un numero de build facultatif, est aussi une preversion.
    # Les points remplacent les lettres accentuees.
    if ($Maj.IsBeta -or $titre -match 'Preview|Pr.version|Pr.liminaire|Aper.u' -or
        (-not $version -and $Maj.BrowseOnly -and $titre -match 'Cumulati|\(\d{5}\.\d+\)')) { return 'preversion' }
}

# --- Windows Update
function Search-MiseAJour($Session) {
    $recherche = $Session.CreateUpdateSearcher()   # serveur choisi par Windows et ses strategies
    $resultat = $recherche.Search('IsInstalled=0 and IsHidden=0')
    if (@(2, 3) -notcontains [int]$resultat.ResultCode) { throw "recherche refusee, resultat $($resultat.ResultCode)" }
    $ids = @{}
    foreach ($maj in $resultat.Updates) { $ids["$($maj.Identity.UpdateID)"] = $true; $maj }
    # Certaines facultatives ne sortent qu'avec ce critere
    try {
        $resultat = $recherche.Search("IsInstalled=0 and IsHidden=0 and DeploymentAction='OptionalInstallation'")
        foreach ($maj in $resultat.Updates) { if (-not $ids.ContainsKey("$($maj.Identity.UpdateID)")) { $maj } }
    } catch { Write-Info "Recherche complementaire des facultatives impossible : $(Get-TexteErreur $_)" }
}

# Liste ce qui est trouve et retourne ce qui est a installer
function Select-MiseAJour($Majs, $Pc) {
    $choix = @()
    $versions = @()
    foreach ($maj in $Majs) {
        $id = "$($maj.Identity.UpdateID)"
        if ($Vus.ContainsKey($id)) { continue }
        $motif = Get-Motif $maj $Pc
        if ($motif) {
            if (-not $Vus.ContainsKey("note $id")) { $Vus["note $id"] = $true; Write-Info "Laissee de cote ($motif) : $($maj.Title)"; Set-Ligne $maj "Non : $motif" 'ignoree' }
            continue
        }
        if ($maj.RebootRequired) { $Vus[$id] = $true; $Suivi.Redemarrer = $true; Write-Info "Attend un redemarrage : $($maj.Title)"; Set-Ligne $maj 'Attend un redemarrage' 'attention'; continue }
        if (Test-Version $maj) { $versions += $maj } else { $choix += $maj }
    }
    # Nouvelle version de Windows : seulement quand il ne reste rien d'autre
    if (-not $Installer) { $choix += $versions }
    elseif (-not $choix -and -not $Suivi.Redemarrer) { $choix = $versions }
    foreach ($maj in $choix) {
        $Vus["$($maj.Identity.UpdateID)"] = $true
        $Suivi.Trouvees++
        Set-Ligne $maj 'A installer' 'attente'
        Write-Info "A installer ($($Lignes["$($maj.Identity.UpdateID)"].Genre)) : $($maj.Title)"
        $maj
    }
}

function New-Lot($Maj) {
    $lot = New-Object -ComObject Microsoft.Update.UpdateColl
    [void]$lot.Add($Maj)
    return , $lot
}

# Lance Download ou Install et affiche le pourcentage. Retourne le resultat.
# Windows exige des objets de rappel : ils ne servent pas, l'avancement est relu chaque seconde.
function Invoke-Outil($Outil, [string]$Action, $Maj, [string]$Etat) {
    Set-Ligne $Maj "$Etat..." 'encours'
    try { $travail = $Outil."Begin$Action"([object]::new(), [object]::new(), $null) }
    catch {
        Write-Detail "Pourcentage indisponible : $($_.Exception.Message)"
        return $Outil.$Action()
    }
    $vu = -1
    while (-not $travail.IsCompleted) {
        $pourcent = [int]$travail.GetProgress().PercentComplete
        if ($pourcent -ne $vu) { $vu = $pourcent; Set-Ligne $Maj "$Etat $pourcent %" 'encours' }
        Start-Sleep -Seconds 1
    }
    $resultat = $Outil."End$Action"($travail)
    $travail.CleanUp()
    return $resultat
}

# Retourne $true si la mise a jour est telechargee
function Save-MiseAJour($Session, $Maj) {
    try {
        if (-not $Maj.EulaAccepted) { $Maj.AcceptEula() }
        if ($Maj.IsDownloaded) { Set-Ligne $Maj 'Telechargee' 'attente'; return $true }
        $outil = $Session.CreateUpdateDownloader()
        $outil.Updates = New-Lot $Maj
        $resultat = Invoke-Outil $outil 'Download' $Maj 'Telechargement'
        if ([int]$resultat.ResultCode -eq 2) { Set-Ligne $Maj 'Telechargee' 'attente'; return $true }
        Add-Alerte ('Telechargement rate : {0} (0x{1:X8})' -f $Maj.Title, [int]$resultat.GetUpdateResult(0).HResult)
    }
    catch { Add-Alerte "Telechargement rate : $($Maj.Title), $(Get-TexteErreur $_)" }
    Set-Ligne $Maj 'Telechargement rate' 'erreur'
    return $false
}

function Install-MiseAJour($Outil, $Maj) {
    try {
        $Outil.Updates = New-Lot $Maj
        $resultat = Invoke-Outil $Outil 'Install' $Maj 'Installation'
        if ($resultat.RebootRequired) { $Suivi.Redemarrer = $true }
        if ([int]$resultat.ResultCode -eq 2) {
            $Suivi.Installees++
            Write-Info "Installee : $($Maj.Title)"
            Set-Ligne $Maj $(if ($resultat.RebootRequired) { 'Installee, a redemarrer' } else { 'Installee' }) 'ok'
            return
        }
        Add-Alerte ('Installation ratee : {0} (0x{1:X8})' -f $Maj.Title, [int]$resultat.GetUpdateResult(0).HResult)
    }
    catch { Add-Alerte "Installation ratee : $($Maj.Title), $(Get-TexteErreur $_)" }
    Set-Ligne $Maj 'Installation ratee' 'erreur'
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
    try {
        # --- Avant
        Import-Lignes
        Set-Avancement 1 'Etat de Windows Update'
        Open-Fenetre
        if (-not $Installer) { Write-Info 'MODE LISTE : rien ne sera telecharge ni installe' }
        $blocages = @(Get-Blocage)
        if ($blocages) { Exit-Bilan "Mises a jour bloquees sur ce PC : $($blocages -join ', '). Rien n'est installe, aucun reglage n'est change" }
        if ($Installer) {
            if (Test-DemandeEnCours) {
                Exit-Bilan "Le PC n'a pas encore redemarre. Le redemarrer, puis relancer l'etape"
            }
            if ((New-Object -ComObject Microsoft.Update.SystemInfo).RebootRequired) {
                Write-Info 'Windows attend un redemarrage pour finir des mises a jour'
                Exit-PourRedemarrer
            }
            $libre = [math]::Floor((Get-CimInstance Win32_LogicalDisk -Filter "DeviceID = '$env:SystemDrive'").FreeSpace / 1GB)
            if ($libre -lt $EspaceMinGo) { Exit-Bilan "$libre Go libres sur $env:SystemDrive, il en faut $EspaceMinGo. Rien n'est installe" }
        }
        $build = [int](Get-CimInstance Win32_OperatingSystem).BuildNumber
        $pc = @{
            Windows = if ($build -ge 22000) { 11 } else { 10 }
            Complet = Test-MarqueComplete
            Defauts = @(Get-IdEnDefaut)
        }
        Write-Info "Windows $($pc.Windows), build $build"

        # --- Recherche et installation
        $session = New-Object -ComObject Microsoft.Update.Session
        for ($passe = 1; $passe -le $PassesMax; $passe++) {
            # Chaque passe occupe sa part de la barre, de 5 a 95
            $part = 90 / $PassesMax
            $debut = 5 + ($passe - 1) * $part
            Set-Avancement $debut "Recherche des mises a jour, passe $passe (plusieurs minutes possibles)"
            try { $majs = @(Search-MiseAJour $session) }
            catch { Add-Alerte "Windows Update ne repond pas : $(Get-TexteErreur $_)"; break }
            $choix = @(Select-MiseAJour $majs $pc)
            if (-not $choix) { Write-Info "Passe $passe : rien a installer"; break }
            if (-not $Installer) { break }

            # Tout telecharger d'abord : un pilote reseau installe peut couper la connexion
            $prets = @()
            for ($i = 0; $i -lt $choix.Count; $i++) {
                Set-Avancement ($debut + $part * (0.1 + 0.4 * $i / $choix.Count)) "Telechargement $($i + 1)/$($choix.Count) : $($choix[$i].Title)"
                if (Save-MiseAJour $session $choix[$i]) { $prets += $choix[$i] }
            }

            $outil = $session.CreateUpdateInstaller()
            $outil.AllowSourcePrompts = $false
            try { $outil.ForceQuiet = $true } catch { Write-Detail "Mode silencieux refuse : $($_.Exception.Message)" }
            try { Wait-Installeur $outil } catch { Add-Alerte $_.Exception.Message; break }
            for ($i = 0; $i -lt $prets.Count; $i++) {
                if ($outil.RebootRequiredBeforeInstallation) { $Suivi.Redemarrer = $true; Write-Info 'Le reste attend un redemarrage'; break }
                Set-Avancement ($debut + $part * (0.5 + 0.5 * $i / $prets.Count)) "Installation $($i + 1)/$($prets.Count) : $($prets[$i].Title)"
                Install-MiseAJour $outil $prets[$i]
            }
            if ($Suivi.Redemarrer) { break }
            $pc.Defauts = @(Get-IdEnDefaut)
        }

        # --- Bilan : la derniere alerte est celle que la fenetre principale affiche
        if (-not $Installer) {
            $texte = "MODE LISTE, rien n'est installe. $($Suivi.Trouvees) mise(s) a jour a installer (voir le journal)"
            if ($Alertes.Count) { $texte += ". $($Alertes -join ' ; ')" }
            Exit-Bilan $texte
        }
        # Total garde d'un redemarrage a l'autre
        $total = $Suivi.Installees
        if ($Contexte.Donnees) {
            if ($Essai -gt 1) { $total += [int](Get-Valeur 'MisesAJourInstallees') }
            Set-Valeur 'MisesAJourInstallees' $total
        }
        $texte = "$total mise(s) a jour installee(s)"
        if ($Suivi.Redemarrer) { Write-Info $texte; Exit-PourRedemarrer }
        if ($Alertes.Count) { Exit-Bilan "$texte. $($Alertes -join ' ; ')" }
        Write-Succes "$texte, Windows est a jour"
        Wait-Fenetre "$texte, Windows est a jour" $false
    } catch { Close-Fenetre; throw }
}

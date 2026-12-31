# Titre       : Verifications du poste
# Si erreur   : arreter
# Delai       : 15
#
# Lecture seule : cette etape ne change rien sur le PC.
# Tous les controles sont faits, puis un seul bilan est affiche.
#   Add-Bloquant  : on ne continue pas
#   Add-Alerte    : l'informaticien choisit de continuer ou non
#   Write-Info    : note dans le journal
# Garde Marque, Modele et NumeroSerie pour les etapes suivantes (Get-Valeur 'Modele').

. (Join-Path $PSScriptRoot '..\_commun.ps1')

# --- Reglages
$EspaceMinGo    = 20
$DecalageMaxMin = 5
$UrlTest        = 'http://www.msftconnecttest.com/connecttest.txt'   # http : un PC a la mauvaise heure refuse le https
$TexteTest      = 'Microsoft Connect Test'

# --- Bilan
$Bloquants = New-Object 'System.Collections.Generic.List[string]'
$Alertes   = New-Object 'System.Collections.Generic.List[string]'
function Add-Bloquant([string]$Texte) { $Bloquants.Add($Texte); Write-Erreur $Texte }
function Add-Alerte([string]$Texte)   { $Alertes.Add($Texte); Write-Attention $Texte }

# Un controle illisible ne coupe pas les autres. -Info : simple note, sinon avertissement.
function Invoke-Controle([string]$Nom, [scriptblock]$Action, [switch]$Info) {
    try { & $Action }
    catch {
        $texte = "$Nom : lecture impossible ($($_.Exception.Message.Trim()))"
        if ($Info) { Write-Info $texte } else { Add-Alerte $texte }
    }
}

# --- Outils reseau
# Heure UTC donnee par un serveur de temps (SNTP). Leve une erreur s'il ne repond pas.
function Get-HeureServeur([string]$Serveur) {
    $client = New-Object System.Net.Sockets.UdpClient
    try {
        $client.Client.ReceiveTimeout = 3000
        $client.Connect($Serveur, 123)
        $trame = New-Object byte[] 48
        $trame[0] = 0x1B   # version 3, mode client
        [void]$client.Send($trame, 48)
        $source = New-Object System.Net.IPEndPoint([System.Net.IPAddress]::Any, 0)
        $reponse = $client.Receive([ref]$source)
    }
    finally { $client.Close() }
    if ($reponse.Length -lt 48) { throw 'reponse incomplete' }
    $secondes = [uint32]0
    foreach ($octet in $reponse[40..43]) { $secondes = [uint32]([uint64]$secondes * 256 + $octet) }
    if ($secondes -eq 0) { throw 'heure absente de la reponse' }
    return (New-Object DateTime(1900, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)).AddSeconds($secondes)
}

# Vrai si Internet repond. Garde l'heure du serveur dans $Reseau.
function Test-Internet {
    $requete = [System.Net.WebRequest]::Create($UrlTest)
    $requete.Timeout = 10000
    $requete.CachePolicy = New-Object System.Net.Cache.RequestCachePolicy([System.Net.Cache.RequestCacheLevel]::NoCacheNoStore)
    $reponse = $null
    try {
        $reponse = $requete.GetResponse()
        $lecteur = New-Object System.IO.StreamReader($reponse.GetResponseStream())
        $contenu = $lecteur.ReadToEnd()
        # Une page de connexion (hotel, invite) repond aussi : seul le texte attendu compte
        if ($contenu.Trim() -ne $TexteTest) { Write-Detail 'Internet : reponse inattendue, page de connexion ou proxy ?'; return $false }
        $heure = [DateTimeOffset]::MinValue
        if ([DateTimeOffset]::TryParse($reponse.Headers['Date'], [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AssumeUniversal, [ref]$heure)) {
            $Reseau.Ecart = ([DateTime]::UtcNow - $heure.UtcDateTime).TotalMinutes
        }
        return $true
    }
    catch { Write-Detail "Internet : $($_.Exception.Message)"; return $false }
    finally { if ($reponse) { $reponse.Close() } }
}

$Reseau = @{ Connecte = $false; Controleur = $null; Ecart = $null }

Invoke-Etape {
    # --- Inventaire (journal)
    Write-Avancement 5 'Inventaire du poste'
    Invoke-Controle 'Modele du PC' -Info {
        $pc = Get-CimInstance Win32_ComputerSystem
        $marque = "$($pc.Manufacturer)".Trim()
        $modele = "$($pc.Model)".Trim()
        $serie = Get-NumeroSerie
        $nom = $modele
        if ($marque -match 'lenovo') {   # chez Lenovo, Model est un code ; le nom commercial est ailleurs
            $commercial = "$((Get-CimInstance Win32_ComputerSystemProduct).Version)".Trim()
            if ($commercial) { $nom = "$modele ($commercial)" }
        }
        Write-Info "Marque : $marque"
        Write-Info "Modele : $nom"
        Write-Info "Numero de serie : $(if ($serie) { $serie } else { 'non renseigne par le fabricant' })"
        if ($Contexte.Donnees) {
            Set-Valeur 'Marque' $marque
            Set-Valeur 'Modele' $modele
            Set-Valeur 'NumeroSerie' $serie
        }
    }
    Invoke-Controle 'Processeur' -Info { foreach ($cpu in Get-CimInstance Win32_Processor) { Write-Info "Processeur : $("$($cpu.Name)".Trim())" } }
    Invoke-Controle 'Memoire' -Info {
        $octets = (Get-CimInstance Win32_PhysicalMemory | Measure-Object Capacity -Sum).Sum
        if (-not $octets) { $octets = (Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory }
        Write-Info "Memoire : $([math]::Round($octets / 1GB)) Go"
    }
    Invoke-Controle 'Disque' -Info {
        foreach ($disque in Get-CimInstance Win32_DiskDrive | Where-Object { $_.InterfaceType -ne 'USB' -and $_.Size }) {
            Write-Info "Disque : $("$($disque.Model)".Trim()), $([math]::Round($disque.Size / 1e9)) Go"
        }
    }

    # --- Windows
    Write-Avancement 25 'Windows'
    Invoke-Controle 'Version de Windows' {
        $os = Get-CimInstance Win32_OperatingSystem
        $cle = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
        Write-Info "Windows : $("$($os.Caption)".Trim()) $($cle.DisplayVersion), version $($os.Version).$($cle.UBR), edition $($cle.EditionID)"
        if ($os.ProductType -ne 1 -or [int]$os.BuildNumber -lt 10240) { Add-Bloquant "Windows 10 ou 11 requis, trouve : $("$($os.Caption)".Trim())" }
        elseif ($cle.EditionID -like 'Core*') { Add-Bloquant 'Windows Famille ne peut pas rejoindre un domaine : passer en edition Pro' }
        elseif ($cle.EditionID -notmatch '^(Professional|Enterprise|Education|IoTEnterprise)') { Add-Bloquant "Edition de Windows non prevue : $($cle.EditionID) (Pro, Entreprise ou Education requis)" }
    }
    Invoke-Controle 'Activation de Windows' {
        if (Test-WindowsActive) { Write-Info 'Activation de Windows : oui' } else { Add-Alerte 'Windows n''est pas active' }
    }
    Invoke-Controle 'Droits administrateur' {
        $compte = New-Object System.Security.Principal.WindowsPrincipal([System.Security.Principal.WindowsIdentity]::GetCurrent())
        if ($compte.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Info 'Droits administrateur : oui' }
        else { Add-Bloquant 'Droits administrateur absents : relancer le programme en administrateur' }
    }
    Invoke-Controle 'Espace libre' {
        $libre = (Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'").FreeSpace / 1GB
        $texte = "Espace libre sur $env:SystemDrive $([math]::Floor($libre)) Go"
        if ($libre -lt $EspaceMinGo) { Add-Bloquant "$texte, $EspaceMinGo Go requis" } else { Write-Info $texte }
    }
    Invoke-Controle 'Redemarrage en attente' {
        $raisons = @(Get-RaisonsRedemarrage)
        if ($raisons) { Add-Alerte "Redemarrage de Windows en attente ($($raisons -join ', '))" } else { Write-Info 'Redemarrage en attente : non' }
    }
    Invoke-Controle 'Domaine actuel' {
        $pc = Get-CimInstance Win32_ComputerSystem
        if ($pc.PartOfDomain) { Add-Alerte "PC deja membre du domaine $($pc.Domain)" } else { Write-Info 'Domaine actuel : aucun' }
    }

    # --- Materiel et securite
    Write-Avancement 50 'Alimentation et securite'
    Invoke-Controle 'Alimentation' {
        Add-Type -AssemblyName System.Windows.Forms
        $courant = [System.Windows.Forms.SystemInformation]::PowerStatus
        if ("$($courant.PowerLineStatus)" -eq 'Offline') { Add-Alerte "PC sur batterie ($([math]::Round($courant.BatteryLifePercent * 100)) %) : brancher le chargeur" }
        else { Write-Info 'Alimentation : secteur' }
    }
    Invoke-Controle 'TPM' -Info {
        $tpm = Get-CimInstance -Namespace 'root\cimv2\Security\MicrosoftTpm' -ClassName Win32_Tpm
        if ($tpm) { Write-Info "TPM : version $("$($tpm.SpecVersion)".Split(',')[0]), $(if ($tpm.IsEnabled_InitialValue) { 'active' } else { 'desactive' })" }
        else { Write-Info 'TPM : absent' }
    }
    Invoke-Controle 'Secure Boot' -Info {
        $cle = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State' -ErrorAction SilentlyContinue
        $etat = if (-not $cle) { 'non pris en charge' } elseif ($cle.UEFISecureBootEnabled -eq 1) { 'active' } else { 'desactive' }
        Write-Info "Secure Boot : $etat"
    }
    Invoke-Controle 'BitLocker' -Info {
        $volume = Get-BitLockerVolume -MountPoint $env:SystemDrive
        Write-Info "BitLocker sur $env:SystemDrive $($volume.VolumeStatus), protection $($volume.ProtectionStatus)"
    }

    # --- Reseau
    Write-Avancement 65 'Reseau'
    Invoke-Controle 'Carte reseau' {
        $cartes = @(Get-NetAdapter -Physical | Where-Object { $_.Status -eq 'Up' })
        foreach ($carte in $cartes) {
            $ip = @(Get-NetIPAddress -InterfaceIndex $carte.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | ForEach-Object { $_.IPAddress })
            Write-Info "Reseau : $($carte.Name), IP $(if ($ip) { $ip -join ', ' } else { 'aucune' }), MAC $($carte.MacAddress)"
        }
        $Reseau.Connecte = $cartes.Count -gt 0
        if (-not $cartes) { Add-Bloquant 'Aucune carte reseau connectee : brancher un cable ou se connecter au Wi-Fi' }
    }
    if (-not $Reseau.Connecte) { Write-Info 'Internet, domaine et heure : non testes, pas de reseau.' }
    else {
        Invoke-Controle 'Internet' {
            if (Test-Internet) { Write-Info 'Internet : oui' }
            else { Add-Alerte 'Pas d''acces Internet : pilotes et mises a jour impossibles' }
        }
        Write-Avancement 75 'Recherche du domaine'
        Invoke-Controle 'Domaine' {
            if (-not (Test-Identifiant 'Domaine')) { Write-Info 'Domaine : non teste, aucun compte du domaine saisi (phase 2 sautee)'; return }
            $domaine = Get-NomDomaine
            $Reseau.Controleur = Find-ControleurDomaine $domaine
            if ($Reseau.Controleur) { Write-Info "Domaine $domaine : trouve, controleur $($Reseau.Controleur)" }
            else { Add-Alerte "Domaine $domaine introuvable depuis ce reseau" }
        }
        Write-Avancement 90 'Heure'
        Invoke-Controle 'Heure' {
            # Reference : le controleur de domaine, sinon l'heure donnee par Internet
            $origine = 'Internet'
            if ($Reseau.Controleur) {
                try {
                    $Reseau.Ecart = ([DateTime]::UtcNow - (Get-HeureServeur $Reseau.Controleur)).TotalMinutes
                    $origine = 'le controleur de domaine'
                }
                catch { Write-Detail "Heure du controleur : $($_.Exception.Message)" }
            }
            if ($null -eq $Reseau.Ecart) { Write-Info 'Heure : non verifiee, aucun serveur joignable'; return }
            $minutes = [math]::Round([math]::Abs($Reseau.Ecart), 1)
            if ([math]::Abs($Reseau.Ecart) -gt $DecalageMaxMin) {
                Add-Alerte "Heure du PC en $(if ($Reseau.Ecart -gt 0) { 'avance' } else { 'retard' }) de $minutes min sur $origine : la connexion au domaine peut echouer"
            }
            else { Write-Info "Heure : correcte, ecart de $minutes min avec $origine" }
        }
    }

    # --- Bilan : une seule ligne, c'est elle que la fenetre affiche
    Write-Avancement 100 'Bilan'
    $suite = ''
    if ($Alertes.Count) { $suite = "$($Alertes.Count) avertissement(s) : $($Alertes -join ' ; ')" }
    if ($Bloquants.Count) {
        if ($suite) { $suite = ". Aussi $suite" }
        Exit-Erreur "$($Bloquants.Count) point(s) bloquant(s) : $($Bloquants -join ' ; ')$suite"
    }
    if ($suite) { Exit-Avertissement $suite }
    Write-Succes 'Poste pret : tous les controles sont bons.'
}

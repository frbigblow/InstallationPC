# Titre       : Logiciels avec installateur
# Si erreur   : arreter
# Delai       : 0
# Questions   : oui
#
# Installe les logiciels fournis en .exe ou .msi. Au debut de la phase, une fenetre demande lesquels.
#   Ou les mettre : dossier InstallationPCData\software, a cote d'InstallationPC.ps1 ou sur une cle USB,
#                   ou le dossier indique dans reglages.json (partage reseau possible)
#   .msi                        : installe sans fenetre
#   .exe avec "Arguments"       : installe sans fenetre (reglages.json, rubrique Installateurs)
#   .exe sans "Arguments"       : son installation s'ouvre, il faut cliquer dedans
# Ceux qui demandent des clics passent en premier, les autres suivent sans personne.
# Un echec est un avertissement : les autres logiciels sont quand meme installes.
# Les noms de fichiers ne sont jamais affiches entiers : ils peuvent contenir une cle d'abonnement (antivirus).
# Peut etre relancee sans risque : un logiciel deja installe est passe, si "Detection" est rempli.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$AttenteMaxMin   = 45                  # installation sans fenetre : au-dela, l'etape passe a la suite
$CodesRedemarrer = @(3010, 1641)       # reussi, mais Windows doit redemarrer
$CodeOccupe      = 1618                # une autre installation MSI est en cours
$Outils          = '^(wumt|winupdateminitool)'   # programmes du dossier software qui ne sont pas des installateurs
$Travail         = Join-Path $env:TEMP "InstallationPC-$([guid]::NewGuid().ToString('N'))"   # copie locale, effacee a la fin

# --- Recherche des installateurs. Dans un sous-dossier, seuls ceux nommes dans reglages.json comptent.
# Dossiers ou chercher, dans l'ordre. Le meme fichier trouve deux fois : le premier compte.
function Get-Dossiers($Reglages) {
    $racine = $Contexte.Racine
    if (-not $racine) { $racine = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) }
    $dossiers = @((Get-DossierRessource 'software'), (Join-Path $racine 'softwares'))   # softwares : ancien nom
    if ($Reglages.Dossier) { $dossiers += [System.IO.Path]::Combine($racine, [string]$Reglages.Dossier) }
    foreach ($lecteur in [System.IO.DriveInfo]::GetDrives()) {   # cles et disques USB
        if (@('Removable', 'Fixed') -notcontains [string]$lecteur.DriveType -or -not $lecteur.IsReady -or $lecteur.Name -eq "$env:SystemDrive\") { continue }
        foreach ($nom in 'InstallationPCData\software', 'InstallationPC\InstallationPCData\software', 'softwares', 'InstallationPC\softwares') { $dossiers += Join-Path $lecteur.Name $nom }
    }
    return @($dossiers | Select-Object -Unique)
}

# Nom affichable d'un fichier, sans la cle qu'il peut contenir (AB12-CD34-EF56-GH78)
function Hide-Cle([string]$Nom) { return ($Nom -replace '[A-Za-z0-9]{4,}([-_][A-Za-z0-9]{4,}){2,}', '(...)') }

# Liste : @{ Nom; Genre; Etat; Coche; Refus; Chemin; Adresse; Arguments; Detection; CodesOk; CodesRedemarrage; Clics }
function Get-Installateurs {
    $reglages = Get-Reglage 'Installateurs'
    $fichiers = @()
    foreach ($dossier in (Get-Dossiers $reglages)) {
        if (-not (Test-Path -LiteralPath $dossier)) { Write-Detail "Pas de dossier $dossier"; continue }
        $sousDossiers = @(Get-ChildItem -LiteralPath $dossier -Directory)
        $trouves = @(foreach ($fichier in @(Get-ChildItem -LiteralPath (@($dossier) + @($sousDossiers.FullName | Where-Object { $_ })) -File)) {
            $relatif = $fichier.FullName.Substring($dossier.TrimEnd('\').Length + 1)   # Antivirus\Agent.exe
            if (@('.exe', '.msi') -notcontains $fichier.Extension -or $relatif -match $Outils -or $fichiers.Relatif -contains $relatif) { continue }
            @{ Relatif = $relatif; Chemin = $fichier.FullName; Date = $fichier.LastWriteTime }
        })
        Write-Detail "$($trouves.Count) installateur(s) dans $dossier"
        $fichiers += $trouves
    }

    $liste = @()
    $connus = @()
    foreach ($logiciel in @($reglages.Logiciels | Where-Object { $_.Nom })) {
        $fichier = $null
        if ($logiciel.Fichier) {
            $possibles = @($fichiers | Where-Object { $relatif = $_.Relatif; @($logiciel.Fichier | Where-Object { $relatif -like $_ -and ($_ -like '*\*' -or $relatif -notlike '*\*') }) } | Sort-Object { $_.Date } -Descending)
            $connus += @($possibles | ForEach-Object { $_.Chemin })
            $fichier = $possibles | Select-Object -First 1   # plusieurs versions : la plus recente
        }
        $element = @{
            Nom = [string]$logiciel.Nom; Chemin = [string]$fichier.Chemin; Adresse = [string]$logiciel.Adresse; Arguments = [string]$logiciel.Arguments
            Detection = [string]$logiciel.Detection; CodesOk = @($logiciel.CodesOk | Where-Object { $null -ne $_ }); CodesRedemarrage = @($logiciel.CodesRedemarrage | Where-Object { $null -ne $_ })
            Coche = $logiciel.Coche -ne $false; Refus = ''
        }
        if (-not $element.Chemin -and -not $element.Adresse) { $element.Refus = 'Fichier absent du dossier software' }
        $liste += $element
    }
    foreach ($fichier in @($fichiers | Where-Object { $connus -notcontains $_.Chemin -and $_.Relatif -notlike '*\*' })) {   # depose sans reglage
        $liste += @{ Nom = Hide-Cle $fichier.Relatif; Chemin = $fichier.Chemin; Adresse = ''; Arguments = ''; Detection = ''; CodesOk = @(); CodesRedemarrage = @(); Coche = $true; Refus = '' }
    }
    foreach ($element in $liste) {
        $element.Clics = -not $element.Arguments -and $element.Chemin -notlike '*.msi'
        $element.Genre = if ($element.Clics) { 'Avec des clics' } else { 'Automatique' }
        $element.Etat = if ($element.Chemin) { 'Fichier pret' } else { 'Sera telecharge' }
        $installe = Find-LogicielInstalle $element.Detection
        if ($installe) { $element.Refus = "Deja installe : $installe" }
    }
    return @(@($liste | Where-Object { $_.Clics }) + @($liste | Where-Object { -not $_.Clics }))
}

# --- Fichier a lancer, toujours en copie locale
function Get-CopieLocale($Element) {
    if ($Element.Chemin) {
        $copie = Join-Path $Travail (Split-Path -Leaf $Element.Chemin)   # meme nom : il peut contenir la cle
        Copy-Item -LiteralPath $Element.Chemin -Destination $copie -Force
    }
    else { $copie = Save-Adresse $Element.Adresse }
    Unblock-File -LiteralPath $copie   # sinon Windows demande une confirmation
    $signature = Get-AuthenticodeSignature -LiteralPath $copie
    if ($signature.Status -eq 'HashMismatch') { throw 'fichier abime ou modifie : sa signature ne correspond plus.' }
    if ($signature.Status -eq 'Valid') { Write-Detail "Signe par $($signature.SignerCertificate.GetNameInfo('SimpleName', $false))" }
    else { Write-Detail "Signature : $($signature.Status)" }
    return $copie
}

# Telecharge un installateur et verifie que c'en est bien un
function Save-Adresse([string]$Adresse) {
    if ($Adresse -notlike 'https://*') { throw 'l''adresse doit commencer par https://' }
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $demande = [Net.WebRequest]::Create($Adresse)
    $demande.UserAgent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)'   # certains sites choisissent le fichier selon le systeme
    $reponse = $demande.GetResponse()
    try {
        $nom = ''
        if ("$($reponse.Headers['Content-Disposition'])" -match 'filename="?([^";]+)') { $nom = $Matches[1].Trim() }
        if (-not $nom) { $nom = [Uri]::UnescapeDataString($reponse.ResponseUri.Segments[-1]) }
        $nom = [System.IO.Path]::GetFileName(($nom -replace '[<>:"/|?*]', '_'))
        $copie = Join-Path $Travail $(if ($nom) { $nom } else { 'installateur' })
        $fichier = [System.IO.File]::Create($copie)
        try { $reponse.GetResponseStream().CopyTo($fichier) } finally { $fichier.Dispose() }
    }
    finally { $reponse.Dispose() }
    $lecture = [System.IO.File]::OpenRead($copie)
    try { $debut = '{0:X2}{1:X2}' -f $lecture.ReadByte(), $lecture.ReadByte() } finally { $lecture.Dispose() }
    $extension = @{ '4D5A' = '.exe'; 'D0CF' = '.msi' }[$debut]   # premiers octets d'un .exe et d'un .msi
    if (-not $extension) { throw 'l''adresse ne donne ni un .exe ni un .msi, sans doute une page web. Mettre le fichier dans le dossier software.' }
    if ([System.IO.Path]::GetExtension($copie) -ne $extension) { Rename-Item -LiteralPath $copie -NewName ((Split-Path -Leaf $copie) + $extension); $copie += $extension }
    return $copie
}

# --- Installation
# Met la fenetre de l'installation devant les autres, sans qu'elle y reste. Retourne vrai si elle existe.
function Show-Devant([int[]]$Processus) {
    if (-not ('Ipc.Devant' -as [type])) {
        Add-Type -Name Devant -Namespace Ipc -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr apres, int x, int y, int l, int t, uint options); [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);'
    }
    foreach ($id in $Processus) {
        $fenetre = (Get-Process -Id $id -ErrorAction SilentlyContinue).MainWindowHandle
        if (-not $fenetre -or $fenetre -eq [IntPtr]::Zero) { continue }
        foreach ($rang in @(-1, -2)) { [void][Ipc.Devant]::SetWindowPos($fenetre, [IntPtr]$rang, 0, 0, 0, 0, 0x43) }   # devant, puis normal
        [void][Ipc.Devant]::SetForegroundWindow($fenetre)
        return $true
    }
    return $false
}

# Lance l'installateur et attend la fin, y compris des programmes qu'il lance. Retourne son code.
# Le processus est ouvert par Windows (UseShellExecute) : il ne garde pas la sortie de l'etape ouverte apres sa fin.
function Start-Installateur([string]$Fichier, $Element) {
    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.UseShellExecute = $true
    $info.WorkingDirectory = $Travail
    if ($Fichier -like '*.msi') {
        $info.FileName = "$env:SystemRoot\System32\msiexec.exe"
        $info.Arguments = "/i `"$Fichier`" /qn /norestart $($Element.Arguments)".Trim()
    }
    else { $info.FileName = $Fichier; $info.Arguments = $Element.Arguments }

    $limite = if ($Element.Clics) { [DateTime]::MaxValue } else { [DateTime]::UtcNow.AddMinutes($AttenteMaxMin) }
    $debut = Get-Date
    $processus = [System.Diagnostics.Process]::Start($info)
    $suivis = @{ $processus.Id = $debut.AddSeconds(-5) }
    $devant = -not $Element.Clics
    # Sonne jusqu'a la fin de l'installateur : ses clics ne se voient pas d'ici
    if ($Element.Clics) { Start-Sonnerie }
    try {
        while ($true) {
            $ouverts = @(Update-Suivis $suivis)
            if (-not $devant) { $devant = Show-Devant $ouverts }
            if ($processus.HasExited) {
                # Certains .exe rendent la main avant la fin : attendre ce qu'ils ont lance, sauf si le logiciel est deja la
                if (-not $ouverts -or (Find-LogicielInstalle $Element.Detection)) { break }
                if (-not $Element.Detection -and ((Get-Date) - $processus.ExitTime).TotalMinutes -ge 2) { break }   # sans doute le logiciel lui-meme, ouvert a la fin
            }
            if ([DateTime]::UtcNow -gt $limite) { throw "pas termine apres $AttenteMaxMin minutes. Son installation continue peut-etre : a verifier." }
            Start-Sleep -Seconds 1
        }
    } finally { if ($Element.Clics) { Stop-Sonnerie } }
    return $processus.ExitCode
}

function Install-Logiciel($Element) {
    $fichier = Get-CopieLocale $Element
    if ($Element.Clics) { Write-Info "$($Element.Nom) attend vos clics dans sa fenetre." }
    $code = Start-Installateur $fichier $Element
    for ($essai = 1; $code -eq $CodeOccupe -and $essai -le 10; $essai++) {
        Write-Info 'Une autre installation est en cours : nouvel essai dans 30 secondes.'
        Start-Sleep -Seconds 30
        $code = Start-Installateur $fichier $Element
    }
    Write-Detail "Code retour : $code"
    $redemarrer = @($CodesRedemarrer + $Element.CodesRedemarrage) -contains $code
    if (-not $redemarrer -and @(@(0) + $Element.CodesOk) -notcontains $code) { throw "l'installation a retourne le code $code." }
    if ($redemarrer) { Set-RedemarrageLogiciels }
    if (-not $Element.Detection) { Write-Succes "$($Element.Nom) : installation terminee."; return }
    $installe = Find-LogicielInstalle $Element.Detection
    if ($installe) { Write-Succes "$installe est installe." }
    elseif ($redemarrer) { Write-Succes "$($Element.Nom) : l'installation se terminera apres le redemarrage." }
    else { throw 'installation terminee, mais le logiciel est introuvable dans Windows.' }
}

Invoke-Etape -Questions {
    while ($true) {
        $liste = @(Get-Installateurs)
        if (-not $liste) {
            Write-Info 'Aucun installateur dans le dossier software ni dans reglages.json.'
            Save-Reponse @{ Action = 'rien'; Logiciels = @() }
            return
        }
        foreach ($element in $liste) { Write-Detail "$($element.Nom) - $($element.Genre) - $($element.Etat) - $($element.Refus)" }
        if (-not ($liste | Where-Object { $_.Refus -notlike 'Deja installe*' })) {
            Write-Info 'Tous ces logiciels sont deja installes.'
            Save-Reponse @{ Action = 'rien'; Logiciels = @() }
            return
        }
        Write-Info 'En attente du choix dans la fenetre.'
        $choix = Show-FenetreCases 'Installateurs' "Logiciels a installer depuis le dossier software.`r`nCeux avec des clics passent en premier." 0xE896 $liste @(
            @{ Texte = 'Installer'; Icone = 0xE896 }
            @{ Texte = 'Relire le dossier'; Icone = 0xE72C }
            @{ Texte = 'Ne rien installer' }
        )
        if ($choix.Bouton -ne 'Relire le dossier') { break }
    }
    if (-not $choix.Bouton) { return }
    $noms = @(if ($choix.Bouton -eq 'Installer') { $choix.Noms })
    if ($noms) { Write-Info "A installer : $($noms -join ', ')" } else { Write-Info 'Rien a installer, a la demande de l''operateur.' }
    Save-Reponse @{ Action = $(if ($noms) { 'installer' } else { 'rien' }); Logiciels = $noms }
} -Action {
    param($Reponse)
    if ($Reponse.Action -ne 'installer') { Exit-Ignoree 'Aucun installateur a lancer.' }
    $liste = @(Get-Installateurs)   # relu maintenant : la cle USB a pu etre retiree
    $echecs = @()
    $fait = 0
    [void][System.IO.Directory]::CreateDirectory($Travail)
    try {
        foreach ($nom in @($Reponse.Logiciels)) {
            Write-Avancement ([int](100 * $fait++ / @($Reponse.Logiciels).Count)) $nom
            try {
                $element = $liste | Where-Object { $_.Nom -eq $nom } | Select-Object -First 1
                if (-not $element) { throw 'installateur introuvable. Cle USB retiree ?' }
                if ($element.Refus -like 'Deja installe*') { Write-Info "$nom : $($element.Refus)"; continue }
                if ($element.Refus) { throw $element.Refus }
                Install-Logiciel $element
            }
            catch { $echecs += $nom; Write-Erreur "$nom : $($_.Exception.GetBaseException().Message)" }
        }
    }
    finally {
        for ($essai = 1; $essai -le 5 -and (Test-Path -LiteralPath $Travail); $essai++) {   # un antivirus peut garder un fichier ouvert un instant
            if ($essai -gt 1) { Start-Sleep -Seconds 2 }
            Remove-Item -LiteralPath $Travail -Recurse -Force -ErrorAction SilentlyContinue
        }
        if (Test-Path -LiteralPath $Travail) { Write-Attention "Copies des installateurs a effacer : $Travail" }
    }
    if (Test-RedemarrageLogiciels) { Write-Info 'Un redemarrage est necessaire : il sera demande a la fin de l''etape Logiciels winget (015).' }
    if ($echecs) { Exit-Avertissement "Pas installes : $($echecs -join ', '). Relancer cette etape pour reessayer." }
}

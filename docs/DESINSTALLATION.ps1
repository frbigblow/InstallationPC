# Desinstallation complete d'InstallationPC et de "Configurer mon poste"
#
# Efface tout ce que le programme a mis sur le PC pour lui-meme : taches planifiees, dossiers, cles de registre, raccourcis,
# et l'avancement de chaque utilisateur. Il ne reste que InstallationPC.ps1, dans son dossier.
# Ce que les etapes ont fait a Windows n'est pas annule : nom du PC, domaine, comptes, logiciels, reglages.
# Liste complete et commandes a la main : DESINSTALLATION.md
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\DESINSTALLATION.ps1        demande une confirmation
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\DESINSTALLATION.ps1 -Oui   sans aucune question
#
# Codes de sortie : 0 = tout est efface, 1 = refuse, annule, ou des elements restent (liste affichee).
# Peut etre relance sans risque.
param([switch]$Oui)

$ErrorActionPreference = 'Stop'
$Sys32 = "$env:SystemRoot\System32"
$PowerShellExe = "$Sys32\WindowsPowerShell\v1.0\powershell.exe"
$LienPoste = 'Configurer mon poste.lnk'
$Menu = 'AppData\Roaming\Microsoft\Windows\Start Menu\Programs'
$script:Restes = @()

function Write-Fait([string]$Texte) { Write-Host "  efface  $Texte" -ForegroundColor Green }
function Add-Reste([string]$Texte) { $script:Restes += $Texte; Write-Host "  RESTE   $Texte" -ForegroundColor Yellow }

# Une erreur n'arrete pas la suite
function Invoke-Partie([string]$Titre, [scriptblock]$Action) {
    Write-Host "`n$Titre" -ForegroundColor Cyan
    try { & $Action } catch { Add-Reste "$Titre : $($_.Exception.GetBaseException().Message)" }
}

# rd ne suit pas les liens : il enleve le lien, jamais le contenu du dossier vise. Remove-Item -Recurse n'est pas aussi sur.
function Remove-Chemin([string]$Chemin) {
    if (-not (Test-Path -LiteralPath $Chemin)) { return }
    try {
        if (Test-Path -LiteralPath $Chemin -PathType Container) {
            $env:IPC_CHEMIN = $Chemin   # par une variable : aucun caractere du chemin n'est lu comme une commande
            & "$Sys32\cmd.exe" /d /v:on /c 'rd /s /q "!IPC_CHEMIN!"' 2>&1 | Out-Null
        } else { Remove-Item -LiteralPath $Chemin -Force }
    } catch { }
    if (Test-Path -LiteralPath $Chemin) { Add-Reste $Chemin } else { Write-Fait $Chemin }
}

# Vrai si un dossier entre $Racine et $Chemin, ce dernier compris, est un lien vers un autre endroit
function Test-Lien([string]$Racine, [string]$Chemin) {
    for ($c = $Chemin; $c.Length -gt $Racine.Length; $c = Split-Path -Parent $c) {
        if (-not (Test-Path -LiteralPath $c)) { continue }
        if ((Get-Item -LiteralPath $c -Force).LinkType -in 'Junction', 'SymbolicLink') { return $true }
    }
    return $false
}

# Lance cmd.exe avec un autre compte, par une tache planifiee supprimee aussitot. $Type : 5 = compte systeme, 3 = utilisateur connecte
function Invoke-Tache([string]$Commande, [string]$Sid, [int]$Type) {
    $service = New-Object -ComObject Schedule.Service
    $service.Connect()
    $dossier = $service.GetFolder('\')
    $nom = "InstallationPC-$([guid]::NewGuid())"
    $tache = $service.NewTask(0)
    $tache.Settings.DisallowStartIfOnBatteries = $false
    $tache.Settings.StopIfGoingOnBatteries = $false
    $tache.Settings.ExecutionTimeLimit = 'PT1M'
    $action = $tache.Actions.Create(0)
    $action.Path = "$Sys32\cmd.exe"
    $action.Arguments = "/d /c `"$Commande`""
    try {
        $inscrite = $dossier.RegisterTaskDefinition($nom, $tache, 6, $Sid, $null, $Type)
        [void]$inscrite.Run($null)
        $limite = (Get-Date).AddSeconds(30)
        do {
            Start-Sleep -Milliseconds 300
            $code = $dossier.GetTask($nom).LastTaskResult
        } while ($code -in 267009, 267011 -and (Get-Date) -lt $limite)   # en cours, pas encore lancee
        return $code
    } finally { try { $dossier.DeleteTask($nom, 0) } catch { } }
}

# ---------------------------------------------------------------- Avant de commencer
$moi = [Security.Principal.WindowsIdentity]::GetCurrent()
if (-not (New-Object Security.Principal.WindowsPrincipal($moi)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    if ($Oui) { Write-Host 'Droits administrateur requis.' -ForegroundColor Red; exit 1 }
    try { Start-Process $PowerShellExe -Verb RunAs -ArgumentList "-NoProfile -NoExit -ExecutionPolicy Bypass -File `"$PSCommandPath`"" }
    catch { Write-Host 'Droits administrateur refuses : rien n''est efface.' -ForegroundColor Red; exit 1 }
    exit 0
}
if (-not [Environment]::Is64BitProcess -and [Environment]::Is64BitOperatingSystem) { Write-Host 'A lancer avec PowerShell 64 bits.' -ForegroundColor Red; exit 1 }

# Dossier choisi a l'installation, note dans HKLM que seul un administrateur peut ecrire
$note = ([string](Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\InstallationPC' -ErrorAction SilentlyContinue).Dossier).TrimEnd('\')
$Programme = if ($note) { $note } else { 'C:\sources\InstallationPC' }
$Donnees = "$Programme\InstallationPCData"
if (-not $note -and (Test-Lien ([IO.Path]::GetPathRoot($Programme)) $Programme)) { Write-Host "$Programme est un lien vers un autre dossier : a verifier a la main. Rien n'est efface." -ForegroundColor Red; exit 1 }

# Programme ouvert, dans cette session ou une autre
$ouverts = @(Get-CimInstance Win32_Process | Where-Object {
    $_.ProcessId -ne $PID -and $_.Name -in 'powershell.exe', 'pwsh.exe', 'InstallationPC.exe' -and $_.CommandLine -match '\\InstallationPC\.(ps1|exe)|\\InstallationPCData\\' })
if ($ouverts) {
    Write-Host 'InstallationPC ou "Configurer mon poste" est ouvert : le fermer, dans toutes les sessions du PC, puis recommencer. Rien n''est efface.' -ForegroundColor Red
    $ouverts | ForEach-Object { Write-Host "  processus $($_.ProcessId), session $($_.SessionId)" }
    exit 1
}

Write-Host 'Desinstallation complete d''InstallationPC' -ForegroundColor Cyan
Write-Host "Dossier : $Programme (seul InstallationPC.ps1 y reste)"
Write-Host 'Seront perdus : installateurs et fichiers .reg ajoutes a la main, reglages.json, journaux, comptes rendus, avancement de tous les utilisateurs.'
Write-Host 'Windows ne change pas : nom, domaine, comptes, logiciels et reglages restent.'
if (-not $Oui -and (Read-Host 'Taper OUI pour tout effacer') -ne 'OUI') { Write-Host 'Annule : rien n''est efface.'; exit 1 }

# Renommer d'abord : echoue si un fichier est ouvert, avant d'avoir change quoi que ce soit
$Efface = $Donnees
if (Test-Path -LiteralPath $Donnees) {
    $Efface = "$Donnees.efface-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    try { [IO.Directory]::Move($Donnees, $Efface) }
    catch { Write-Host "Un fichier de $Donnees est ouvert, ou un Explorateur est dans ce dossier. Rien n'est efface. $($_.Exception.GetBaseException().Message)" -ForegroundColor Red; exit 1 }
}

# ---------------------------------------------------------------- Taches planifiees
Invoke-Partie 'Taches planifiees' {
    $service = New-Object -ComObject Schedule.Service
    $service.Connect()
    $racine = $service.GetFolder('\')
    $dossier = try { $service.GetFolder('\InstallationPC') } catch { $null }
    if ($dossier) {
        foreach ($tache in @($dossier.GetTasks(1))) { $nom = $tache.Name; $dossier.DeleteTask($nom, 0); Write-Fait "\InstallationPC\$nom" }
        $racine.DeleteFolder('InstallationPC', 0)
        Write-Fait '\InstallationPC (dossier du Planificateur)'
    }
    # Tache de la GPO, et taches temporaires d'une etape interrompue
    foreach ($nom in @($racine.GetTasks(1) | ForEach-Object { $_.Name } | Where-Object { $_ -eq 'Deploiement InstallationPC' -or $_ -match '^InstallationPC-[0-9a-f-]{36}$' })) {
        $racine.DeleteTask($nom, 0)
        Write-Fait "\$nom"
    }
}

# ---------------------------------------------------------------- Ouverture automatique de session
# Preparee par la phase 1 et pas encore utilisee : le mot de passe est dans Windows. L'etape du programme sait l'effacer.
Invoke-Partie 'Ouverture automatique de session' {
    $phase = try { [int]([IO.File]::ReadAllText("$Efface\etat.json") | ConvertFrom-Json).Phase } catch { 0 }
    $actif = (Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon').AutoAdminLogon -eq '1'
    if (-not $note -or -not $actif -or $phase -lt 1 -or $phase -gt 2) { Write-Host '  rien a retirer'; return }
    $etape = "$Efface\scripts\phase2\010-fin-connexion-auto.ps1"
    if (-not (Test-Path -LiteralPath $etape)) { throw 'active, et l''etape 010-fin-connexion-auto est absente' }
    $sortie = @(& $PowerShellExe -NoProfile -ExecutionPolicy Bypass -File $etape 2>&1)
    if ($LASTEXITCODE -ne 0) { throw ($sortie -join ' ') }
    Write-Fait 'ouverture automatique et son mot de passe'
}

# ---------------------------------------------------------------- Registre du PC
Invoke-Partie 'Registre' {
    $setup = 'HKLM:\SOFTWARE\Microsoft\Active Setup\Installed Components'
    foreach ($cle in 'HKLM:\SOFTWARE\InstallationPC', "$setup\InstallationPC-MenuClassique", "$setup\InstallationPC-EclairageNocturne") {
        if (Test-Path -LiteralPath $cle) { Remove-Item -LiteralPath $cle -Recurse -Force; Write-Fait $cle }
    }
    # Ecran de verrouillage : seulement si l'image vient du programme, elle n'existera plus
    foreach ($cible in @(
        @{ Cle = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Personalization'; Image = 'LockScreenImage'; Noms = 'LockScreenImage', 'NoChangingLockScreen' }
        @{ Cle = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP'; Image = 'LockScreenImagePath'; Noms = 'LockScreenImagePath', 'LockScreenImageUrl', 'LockScreenImageStatus' }
    )) {
        $image = [string](Get-ItemProperty -LiteralPath $cible.Cle -ErrorAction SilentlyContinue).($cible.Image)
        if (-not $image.StartsWith("$Donnees\", [StringComparison]::OrdinalIgnoreCase)) { continue }
        foreach ($nom in $cible.Noms) { Remove-ItemProperty -LiteralPath $cible.Cle -Name $nom -ErrorAction SilentlyContinue; Write-Fait "$($cible.Cle), $nom" }
    }
}

# ---------------------------------------------------------------- Profil Default, modele des futurs utilisateurs
$Profils = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList'
$Default = [string](Get-ItemProperty -LiteralPath $Profils).Default
Invoke-Partie 'Profil Default' {
    Remove-Chemin "$Default\$Menu\Startup\$LienPoste"
    # Fond d'ecran des futurs utilisateurs. Le compte systeme ouvre le profil : une GPO peut en retirer le droit aux administrateurs.
    $ruche = 'HKU\InstallationPC_Default'
    $code = Invoke-Tache "reg load $ruche `"$Default\NTUSER.DAT`"" 'S-1-5-18' 5
    if ($code -ne 0) { throw "profil pas ouvert (code $code), fond d'ecran des futurs utilisateurs pas verifie" }
    try {
        $cle = 'Registry::HKEY_USERS\InstallationPC_Default'
        $theme = "$cle\Software\Policies\Microsoft\Windows\Personalization"
        $bureau = "$cle\Control Panel\Desktop"
        if (([string](Get-ItemProperty -LiteralPath $theme -ErrorAction SilentlyContinue).ThemeFile).StartsWith("$Donnees\", [StringComparison]::OrdinalIgnoreCase)) {
            Remove-ItemProperty -LiteralPath $theme -Name ThemeFile
            Write-Fait 'ThemeFile (fond d''ecran des futurs utilisateurs)'
        }
        if (([string](Get-ItemProperty -LiteralPath $bureau -ErrorAction SilentlyContinue).Wallpaper).StartsWith("$Donnees\", [StringComparison]::OrdinalIgnoreCase)) {
            Set-ItemProperty -LiteralPath $bureau -Name Wallpaper -Value "$env:SystemRoot\web\wallpaper\Windows\img0.jpg"   # celui de Windows
            Write-Fait 'Wallpaper (remis a celui de Windows)'
        }
    } finally {
        for ($i = 0; $i -lt 5; $i++) {
            [GC]::Collect(); [GC]::WaitForPendingFinalizers()
            $code = Invoke-Tache "reg unload $ruche" 'S-1-5-18' 5
            if ($code -eq 0) { break }
            Start-Sleep 1
        }
        if ($code -ne 0) { Add-Reste "$ruche pas referme : redemarrer le PC avant de creer un utilisateur" }
    }
}

# ---------------------------------------------------------------- Utilisateurs
# Un administrateur ne suit jamais un lien pose par un utilisateur : il pourrait viser un autre dossier.
#   Session fermee : personne ne peut changer un dossier pendant l'effacement. Les liens sont verifies, puis l'administrateur efface.
#   Session ouverte : la commande tourne avec le compte et les droits de cet utilisateur.
foreach ($profil in Get-ChildItem -LiteralPath $Profils | Where-Object { $_.PSChildName -match '^S-1-(5-21|12-1)-[\d-]+$' }) {
    $sid = $profil.PSChildName
    $racine = [string]$profil.GetValue('ProfileImagePath')
    if (-not (Test-Path -LiteralPath $racine)) { continue }
    Invoke-Partie "Utilisateur $(Split-Path -Leaf $racine)" {
        $ouvert = Test-Path -LiteralPath "Registry::HKEY_USERS\$sid"
        $bureaux = @("$racine\Desktop")
        if ($ouvert) { $bureaux += [string](Get-ItemProperty -LiteralPath "Registry::HKEY_USERS\$sid\Software\Microsoft\Windows\CurrentVersion\Explorer\Shell Folders" -ErrorAction SilentlyContinue).Desktop }
        # Bureau synchronise par OneDrive
        foreach ($onedrive in @(Get-ChildItem -LiteralPath $racine -Directory -Filter 'OneDrive*' -ErrorAction SilentlyContinue)) { $bureaux += "$($onedrive.FullName)\Desktop", "$($onedrive.FullName)\Bureau" }

        $cibles = @("$racine\AppData\Local\InstallationPC", "$racine\$Menu\Startup\$LienPoste")
        foreach ($bureau in @($bureaux | Where-Object { $_ } | Select-Object -Unique)) { $cibles += "$bureau\$LienPoste", "$bureau\InstallationPC.lnk" }
        $cibles = @($cibles | Where-Object { Test-Path -LiteralPath $_ })
        if (-not $cibles) { Write-Host '  rien a effacer'; return }

        foreach ($cible in $cibles) {
            if ($sid -eq $moi.User.Value) { Remove-Chemin $cible; continue }
            if (-not $ouvert) {
                if (Test-Lien $racine $cible) { Add-Reste "$cible : c'est un lien, a verifier a la main" } else { Remove-Chemin $cible }
                continue
            }
            $commande = if (Test-Path -LiteralPath $cible -PathType Container) { "rd /s /q `"$cible`"" } else { "del /f /q `"$cible`"" }
            try { [void](Invoke-Tache $commande $sid 3) } catch { }
            if (Test-Path -LiteralPath $cible) { Add-Reste "$cible : fermer la session de cet utilisateur, puis relancer ce script" } else { Write-Fait $cible }
        }
    }
}

# ---------------------------------------------------------------- Raccourcis et dossiers
Invoke-Partie 'Raccourcis de toutes les sessions' {
    $commun = [Environment]::GetFolderPath('CommonPrograms')
    foreach ($nom in 'InstallationPC.lnk', $LienPoste) {
        Remove-Chemin "$commun\$nom"
        Remove-Chemin "$([Environment]::GetFolderPath('CommonDesktopDirectory'))\$nom"
    }
}

Invoke-Partie 'Dossiers et fichiers' {
    foreach ($nom in 'InstallationPC.lnk', $LienPoste, 'reglages.json', 'softwares', 'InstallationPC.ps1.bak', 'InstallationPC.ps1.new') { Remove-Chemin "$Programme\$nom" }
    # InstallationPCData, et ce qu'un reset complet interrompu a pu laisser
    if (Test-Path -LiteralPath $Programme) {
        foreach ($d in @(Get-ChildItem -LiteralPath $Programme -Directory -Force | Where-Object { $_.Name -match '^InstallationPCData(\.efface-\d{8}-\d{6})?$' })) { Remove-Chemin $d.FullName }
    }
    Remove-Chemin "$env:SystemRoot\InstallationPC-temp"
    Remove-Chemin "$env:SystemRoot\InstallationPC.ps1"   # telecharge par la GPO
    Remove-Chemin "$env:SystemRoot\Setup\Scripts\PremiereSession.cmd"   # cle USB d'installation de Windows
    Remove-Chemin "$env:SystemRoot\Setup\Scripts\Lancer.cmd"
    foreach ($f in @(Get-ChildItem -Path "$env:SystemRoot\Temp\InstallationPC-*" -File -Force -ErrorAction SilentlyContinue)) { Remove-Chemin $f.FullName }
    foreach ($f in @(Get-ChildItem -Path "$([IO.Path]::GetTempPath())InstallationPC-*" -Force -ErrorAction SilentlyContinue)) { Remove-Chemin $f.FullName }
}

# ---------------------------------------------------------------- Bilan
Write-Host ''
if (Test-Path -LiteralPath $Programme) {
    $autres = @(Get-ChildItem -LiteralPath $Programme -Force | Where-Object { $_.Name -ne 'InstallationPC.ps1' -and $_.FullName -ne $PSCommandPath })
    if ($autres) { Write-Host "Dans $Programme, pas au programme, donc garde : $($autres.Name -join ', ')" }
}
if ($Restes) {
    Write-Host "Termine, mais $($Restes.Count) element(s) restent :" -ForegroundColor Yellow
    $Restes | ForEach-Object { Write-Host "  $_" -ForegroundColor Yellow }
    exit 1
}
Write-Host 'Termine : InstallationPC est desinstalle.' -ForegroundColor Green
Write-Host 'Si une GPO deploie le programme, elle le remettra : retirer d''abord ce PC de la GPO.'
exit 0

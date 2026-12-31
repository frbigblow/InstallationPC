# Titre       : Nettoyage du disque
# Si erreur   : continuer
# Delai       : 120
#
# Derniere etape de la phase 4. Efface ce que Windows et les installations ont laisse sur le PC :
#   - dossier temporaire de Windows et de chaque utilisateur
#   - telechargements de Windows Update deja installes
#   - cache de l'optimisation de livraison (mises a jour partagees entre PC)
#   - tout ce que coche $Cases dans l'outil Nettoyage de disque de Windows, anciennes mises a jour et Windows.old compris
# Jamais touches : dossiers personnels, Telechargements, corbeille, InstallationPCData.
# Un fichier utilise est garde, sans avertissement. Peut etre relancee sans risque.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

# --- Reglages
$AttenteMaxMin = 90      # l'outil de Windows peut etre long apres de grosses mises a jour
$Numero        = '0999'  # numero du jeu de cases enregistre dans Windows, voir cleanmgr /sagerun

# Cases de l'outil Nettoyage de disque, sous leur nom interne. Une case absente de ce Windows est ignoree.
# Volontairement absentes :
#   DownloadsFolder (Telechargements), Recycle Bin (corbeille), User file versions (historique des fichiers) : fichiers personnels
#   Windows ESD installation files : sert a reinitialiser le PC
#   Temporary Files et Delivery Optimization Files : deja faits par cette etape
$Cases = @(
    'Update Cleanup'                        # anciennes versions des mises a jour (WinSxS)
    'Previous Installations'                # Windows.old
    'Upgrade Discarded Files', 'Temporary Setup Files', 'Setup Log Files', 'Windows Upgrade Log Files', 'Windows Reset Log Files'
    'Device Driver Packages'                # anciennes versions des pilotes
    'Windows Defender'
    'Windows Error Reporting Files', 'System error memory dump files', 'System error minidump files'
    'Active Setup Temp Folders', 'Downloaded Program Files', 'Internet Cache Files', 'Offline Pages Files', 'Temporary Sync Files'
    'D3D Shader Cache', 'Thumbnail Cache', 'BranchCache', 'Content Indexer Cleaner', 'Old ChkDsk Files', 'Language Pack'
    'RetailDemo Offline Content', 'Diagnostic Data Viewer database files', 'Feedback Hub Archive log files'
)

$Bilan = @{ Octets = [long]0; Gardes = 0 }

# Fichiers et dossiers a ne pas ouvrir : le programme, s'il a ete lance depuis un dossier temporaire,
# et les fichiers que Windows doit deplacer au prochain demarrage pour finir une installation
function Get-Proteges {
    @($Contexte.Racine, $Contexte.Donnees, (Split-Path -Parent $PSScriptRoot)) | Where-Object { $_ } | ForEach-Object { $_.TrimEnd('\') }
    # Liste par paires : fichier, destination. Destination vide : fichier a supprimer, donc rien a proteger.
    $paires = @([Microsoft.Win32.Registry]::GetValue('HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Session Manager', 'PendingFileRenameOperations', $null))
    for ($i = 0; $i + 1 -lt $paires.Count; $i += 2) { if ($paires[$i + 1]) { $paires[$i] -replace '^\\\?\?\\' } }
}

# Vide un dossier sans le supprimer. Un lien est supprime sans toucher a ce qu'il vise.
function Clear-Contenu([string]$Dossier) {
    try { $elements = (New-Object System.IO.DirectoryInfo($Dossier)).GetFileSystemInfos() }
    catch { $Bilan.Gardes++; Write-Detail "Garde : $Dossier, $($_.Exception.GetBaseException().Message)"; return }
    foreach ($element in $elements) {
        if ($Proteges -contains $element.FullName) { Write-Detail "Protege : $($element.FullName)"; continue }
        $estDossier = $element -is [System.IO.DirectoryInfo]
        $estLien = [bool]($element.Attributes -band [System.IO.FileAttributes]::ReparsePoint)
        if ($estDossier -and -not $estLien) {
            Clear-Contenu $element.FullName
            if ($element.Name -match '^\d+$') { continue }   # Temp\1, Temp\2 : dossier temporaire d'une session ouverte
            try { if ($element.GetFileSystemInfos().Count) { continue } } catch { continue }   # il reste un fichier garde, deja compte
        }
        try {
            $taille = if ($estDossier -or $estLien) { 0 } else { $element.Length }
            if (-not $estLien -and ($element.Attributes -band [System.IO.FileAttributes]::ReadOnly)) { $element.Attributes = 'Normal' }
            $element.Delete()
            $Bilan.Octets += $taille
        }
        catch { $Bilan.Gardes++; Write-Detail "Garde : $($element.FullName), $($_.Exception.GetBaseException().Message)" }
    }
}

function Clear-Dossier([string]$Nom, [string]$Dossier) {
    if (-not (Test-Path -LiteralPath $Dossier)) { return }
    if ((Get-Item -LiteralPath $Dossier -Force).Attributes -band [System.IO.FileAttributes]::ReparsePoint) { Write-Info "$Nom : dossier deplace par un lien, laisse tel quel."; return }
    $Bilan.Octets = [long]0
    $Bilan.Gardes = 0
    Clear-Contenu $Dossier
    $suite = if ($Bilan.Gardes) { ", $($Bilan.Gardes) element(s) garde(s) car utilise(s)" }
    Write-Succes "$Nom : $([math]::Round($Bilan.Octets / 1MB)) Mo effaces$suite."
}

# Raison de ne pas toucher aux telechargements de Windows Update, ou texte vide
function Get-MajEnCours {
    $cles = @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending')
    if ($cles | Where-Object { Test-Path -LiteralPath $_ }) { return 'une mise a jour attend un redemarrage' }
    if ((New-Object -ComObject Microsoft.Update.Installer).IsBusy) { return 'Windows installe une mise a jour' }
    return ''
}

function Clear-WindowsUpdate {
    $actifs = @(Get-Service -Name 'wuauserv', 'bits' | Where-Object { $_.Status -ne 'Stopped' })
    try {
        foreach ($service in $actifs) { Stop-Service -Name $service.Name -Force }
        Clear-Dossier 'Telechargements de Windows Update' "$env:SystemRoot\SoftwareDistribution\Download"
    }
    finally {
        foreach ($service in $actifs) {
            try { Start-Service -Name $service.Name; Write-Detail "Service $($service.Name) relance." }
            catch { Write-Attention "Service $($service.Name) pas relance : $($_.Exception.Message)" }
        }
    }
}

function Clear-Livraison {
    if (-not (Get-Command Delete-DeliveryOptimizationCache -ErrorAction SilentlyContinue)) { Write-Detail 'Optimisation de livraison : commande absente de ce Windows.'; return }
    Delete-DeliveryOptimizationCache -Force *> $null   # sans son texte en anglais ; une erreur reste une erreur
    Write-Succes 'Cache de l''optimisation de livraison vide.'
}

# Outil Nettoyage de disque de Windows, avec les cases de $Cases. Il montre son avancement mais ne demande aucun clic.
# https://learn.microsoft.com/windows-server/administration/windows-commands/cleanmgr
function Invoke-NettoyageWindows {
    $outil = "$env:SystemRoot\System32\cleanmgr.exe"
    if (-not (Test-Path -LiteralPath $outil)) { Write-Attention 'Outil Nettoyage de disque absent de ce Windows.'; return }
    $cochees = @()
    foreach ($cle in Get-ChildItem -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\VolumeCaches') {
        $coche = $Cases -contains $cle.PSChildName
        if ($coche) { $cochees += $cle.PSChildName } else { Write-Detail "Case non cochee : $($cle.PSChildName)" }
        Set-Registre $cle.Name "StateFlags$Numero" $(if ($coche) { 2 } else { 0 })
    }
    Write-Detail "Cases cochees : $($cochees -join ', ')"
    $avant = Get-EspaceLibre
    # Pas de -Wait : il attendrait aussi les programmes que l'outil laisse derriere lui
    $processus = Start-Process -FilePath $outil -ArgumentList "/sagerun:$([int]$Numero)" -PassThru
    # L'outil reste parfois bloque a la fin tant que la souris ne bouge pas. Un message vide a chaque seconde le reveille.
    $api = Add-Type -Name Reveil -Namespace Ipc -PassThru -MemberDefinition '[DllImport("user32.dll")] public static extern bool PostThreadMessageW(uint fil, uint message, IntPtr a, IntPtr b);'
    $limite = (Get-Date).AddMinutes($AttenteMaxMin)
    while (-not $processus.WaitForExit(1000) -and (Get-Date) -lt $limite) {
        try {
            $processus.Refresh()
            foreach ($fil in $processus.Threads) { [void]$api::PostThreadMessageW($fil.Id, 0, [IntPtr]::Zero, [IntPtr]::Zero) }
        } catch { }   # l'outil vient de se fermer
    }
    if (-not $processus.HasExited) {
        $processus.Kill()
        Write-Attention "Nettoyage de disque de Windows arrete : pas termine apres $AttenteMaxMin minutes."
        return
    }
    Write-Detail "Code retour : $($processus.ExitCode)"
    Write-Succes "Nettoyage de disque de Windows : $($cochees.Count) categories, $([math]::Max(0, [math]::Round(((Get-EspaceLibre) - $avant) / 1MB))) Mo liberes."
}

function Get-EspaceLibre { return (New-Object System.IO.DriveInfo($env:SystemDrive)).AvailableFreeSpace }

Invoke-Etape {
    $avant = Get-EspaceLibre
    $script:Proteges = @(Get-Proteges)

    Write-Avancement 0 'Fichiers temporaires'
    Clear-Dossier 'Fichiers temporaires de Windows' "$env:SystemRoot\Temp"
    foreach ($cle in Get-ChildItem -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList' | Where-Object { $_.PSChildName -match '^S-1-(5-21|12-1)-[\d-]+$' }) {
        $profil = [string]$cle.GetValue('ProfileImagePath')
        if ($profil) { Clear-Dossier "Fichiers temporaires de $(Split-Path -Leaf $profil)" (Join-Path $profil 'AppData\Local\Temp') }
    }

    Write-Avancement 20 'Optimisation de livraison'
    try { Clear-Livraison } catch { Write-Attention "Optimisation de livraison : $($_.Exception.Message)" }

    $raison = Get-MajEnCours
    if ($raison) { Write-Attention "Mises a jour et Nettoyage de disque de Windows non faits : $raison. Redemarrer le PC puis relancer l'etape." }
    else {
        Write-Avancement 25 'Windows Update'
        try { Clear-WindowsUpdate } catch { Write-Attention "Telechargements de Windows Update : $($_.Exception.Message)" }
        Write-Avancement 30 'Nettoyage de disque de Windows, parfois long'
        try { Invoke-NettoyageWindows } catch { Write-Attention "Nettoyage de disque de Windows : $($_.Exception.Message)" }
    }

    $apres = Get-EspaceLibre
    Write-Succes "Espace libre : $([math]::Round($apres / 1GB, 1)) Go, contre $([math]::Round($avant / 1GB, 1)) Go avant le nettoyage."
}

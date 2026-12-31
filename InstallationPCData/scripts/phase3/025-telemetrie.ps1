# Titre       : Telemetrie
# Si erreur   : continuer
# Delai       : 15
#
# Coupe la telemetrie de Windows et de NVIDIA, la localisation et l'acces des applis aux appels et aux SMS, pour tous les utilisateurs.
# La telemetrie Office est reglee en phase 4, dans le profil Default.
# Un reglage qui echoue donne un avertissement, les autres continuent. Peut etre relancee sans risque.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$PC = 'HKEY_LOCAL_MACHINE'
$Strategies = "$PC\SOFTWARE\Policies\Microsoft"
$Acces = "$PC\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore"

# Reglages du PC : groupe, cle, nom, valeur
$Reglages = @(
    , @('Telemetrie', "$Strategies\Windows\DataCollection", 'AllowTelemetry', 0)                   # minimum possible ; en Pro, vaut 1
    , @('Telemetrie', "$Strategies\Windows\DataCollection", 'DisableOneSettingsDownloads', 1)
    , @('Telemetrie', "$Strategies\Windows\DataCollection", 'DoNotShowFeedbackNotifications', 1)
    , @('Telemetrie', "$PC\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection", 'DoNotShowFeedbackNotifications', 1)
    , @('Telemetrie', "$Strategies\Windows\System", 'PublishUserActivities', 0)
    , @('Telemetrie', "$Strategies\Windows\System", 'UploadUserActivities', 0)
    , @('Telemetrie', "$Strategies\Windows\AppCompat", 'AITEnable', 0)
    , @('Telemetrie', "$Strategies\Windows\HandwritingErrorReports", 'PreventHandwritingErrorReports', 1)
    , @('Telemetrie', "$Strategies\Windows\TabletPC", 'PreventHandwritingDataSharing', 1)
    , @('Telemetrie', "$Strategies\InputPersonalization", 'RestrictImplicitInkCollection', 1)
    , @('Telemetrie', "$Strategies\InputPersonalization", 'RestrictImplicitTextCollection', 1)
    , @('Telemetrie', "$PC\SOFTWARE\Microsoft\Input\TIPC", 'Enabled', 0)
    , @('Telemetrie', "$Strategies\WMDRM", 'DisableOnline', 1)

    , @('Acces des applis', "$Acces\location", 'Value', 'Deny')
    , @('Acces des applis', "$Acces\phoneCallHistory", 'Value', 'Deny')
    , @('Acces des applis', "$Acces\chat", 'Value', 'Deny')
    , @('Acces des applis', "$Strategies\Windows\Windows Search", 'AllowSearchToUseLocation', 0)
)

# NVIDIA, seulement si son pilote est installe
if (Test-Path -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\nvlddmkm') {
    $Reglages += @(
        , @('NVIDIA', "$PC\SOFTWARE\NVIDIA Corporation\NvControlPanel2\Client", 'OptInOrOutPreference', 0)
        foreach ($nom in 'EnableRID44231', 'EnableRID64640', 'EnableRID66610') { , @('NVIDIA', "$PC\SOFTWARE\NVIDIA Corporation\Global\FTS", $nom, 0) }
        , @('NVIDIA', "$PC\SYSTEM\CurrentControlSet\Services\nvlddmkm\Global\Startup", 'SendTelemetryData', 0)
    )
}

# Taches planifiees et services de telemetrie. Gardes : rapports d'erreurs (WerSvc), depannage (diagsvc), Intune (dmwappushservice), abonnement Office.
$Taches = @(
    '\Microsoft\Windows\Customer Experience Improvement Program\Consolidator'
    '\Microsoft\Windows\Customer Experience Improvement Program\KernelCeipTask'
    '\Microsoft\Windows\Customer Experience Improvement Program\UsbCeip'
    '\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser'
    '\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser Exp'
    '\Microsoft\Windows\Application Experience\ProgramDataUpdater'
    '\Microsoft\Windows\Application Experience\StartupAppTask'
    '\Microsoft\Windows\Application Experience\PcaPatchDbTask'
    '\Microsoft\Windows\Application Experience\MareBackup'
    '\Microsoft\Windows\Autochk\Proxy'
    '\Microsoft\Windows\DiskDiagnostic\Microsoft-Windows-DiskDiagnosticDataCollector'
    '\Microsoft\Windows\Feedback\Siuf\DmClient'
    '\Microsoft\Windows\Feedback\Siuf\DmClientOnScenarioDownload'
    '\Microsoft\Windows\Maps\MapsUpdateTask'
    '\Microsoft\Office\OfficeTelemetryAgentFallBack'
    '\Microsoft\Office\OfficeTelemetryAgentLogOn'
    '\Microsoft\Office\OfficeTelemetryAgentFallBack2016'
    '\Microsoft\Office\OfficeTelemetryAgentLogOn2016'
    '\NvTmMon_{B2FE1952-0186-46C3-BAEC-A80AA35AC5B8}'
    '\NvTmRep_{B2FE1952-0186-46C3-BAEC-A80AA35AC5B8}'
    '\NvTmRepOnLogon_{B2FE1952-0186-46C3-BAEC-A80AA35AC5B8}'
)
$Services = @('DiagTrack', 'NvTelemetryContainer')

# Reglages de chaque profil : cle, nom, valeur
$ReglagesProfil = @(
    , @('Software\Microsoft\Windows\CurrentVersion\Privacy', 'TailoredExperiencesWithDiagnosticDataEnabled', 0)
    , @('Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo', 'Enabled', 0)
    , @('Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy', 'HasAccepted', 0)
    , @('Software\Microsoft\Personalization\Settings', 'AcceptedPrivacyPolicy', 0)
    , @('Software\Microsoft\InputPersonalization\TrainedDataStore', 'HarvestContacts', 0)
    , @('Software\Microsoft\Siuf\Rules', 'NumberOfSIUFInPeriod', 0)
    , @('Software\Microsoft\MediaPlayer\Preferences', 'UsageTracking', 0)
    , @('Control Panel\International\User Profile', 'HttpAcceptLanguageOptOut', 1)
)

Invoke-Etape {
    Write-Avancement 0 'Reglages du PC'
    Set-Reglages $Reglages
    [Environment]::SetEnvironmentVariable('POWERSHELL_TELEMETRY_OPTOUT', '1', 'Machine')

    Write-Avancement 30 'Taches et services de telemetrie'
    foreach ($chemin in $Taches) {
        $i = $chemin.LastIndexOf('\') + 1
        $tache = Get-ScheduledTask -TaskPath $chemin.Substring(0, $i) -TaskName $chemin.Substring($i) -ErrorAction SilentlyContinue
        if (-not $tache -or $tache.State -eq 'Disabled') { continue }
        try { [void]($tache | Disable-ScheduledTask); Write-Detail "Tache desactivee : $chemin" }
        catch { Write-Attention "Tache $chemin : $($_.Exception.Message)" }
    }
    foreach ($service in @(Get-Service -Name $Services -ErrorAction SilentlyContinue)) {
        try {
            Set-Service -Name $service.Name -StartupType Disabled
            if ($service.Status -ne 'Stopped') { Stop-Service -Name $service.Name -Force }
            Write-Detail "Service desactive : $($service.Name)"
        }
        catch { Write-Attention "Service $($service.Name) : $($_.Exception.Message)" }
    }
    Write-Succes 'Taches et services de telemetrie traites.'

    Write-Avancement 80 'Reglages de chaque utilisateur'
    $echecs = Invoke-Profils -Tous {
        param($Cle, $Nom)
        foreach ($reglage in $ReglagesProfil) { Set-Registre "$Cle\$($reglage[0])" $reglage[1] $reglage[2] }
        Write-Info "Telemetrie coupee : $Nom"
    }
    if (-not $echecs) { Write-Succes 'Telemetrie coupee pour les utilisateurs presents et futurs.' }
}

# Titre       : Debloat
# Si erreur   : continuer
# Delai       : 30
#
# Supprime les applis preinstallees et coupe widgets, pubs, suggestions et Recall, pour tous les utilisateurs, presents et futurs.
# Edge et OneDrive restent installes.
# Un reglage qui echoue donne un avertissement, les autres continuent. Peut etre relancee sans risque.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$Strategies = 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft'
$Windows11 = [Environment]::OSVersion.Version.Build -ge 22000

# Applis du Store a supprimer, * accepte
$Applis = @(
    '*Microsoft.BingFoodAndDrink*', '*Microsoft.BingHealthAndFitness*', '*Microsoft.BingTravel*', '*Microsoft.BingFinance*', '*Microsoft.BingNews*'
    '*Microsoft.BingSports*', '*Microsoft.BingWeather*', '*Microsoft.News*', '*Microsoft.WindowsFeedbackHub*', '*MicrosoftOfficeHub*'
    '*MicrosoftCorporationII.MicrosoftFamily*', '*Microsoft.Office.Lens*', '*Microsoft.MicrosoftSolitaireCollection*', '*Microsoft.Wallet*'
    '*Microsoft.MinecraftUWP*', '*Microsoft.MixedReality.Portal*'
    '*ACGMediaPlayer*', '*ActiproSoftwareLLC*', '*AdobePhotoshopExpress*', '*BubbleWitch3Saga*', '*CandyCrush*', '*DropboxOEM*'
    '*Duolingo-LearnLanguagesforFree*', '*EclipseManager*', '*Facebook*', '*Flipboard*', '*HiddenCity*', '*Hulu*', '*ClearChannelRadioDigital.iHeartRadio*'
    '*LinkedInForWindows*', '*McAfee*', '*Netflix*', '*OneCalendar*', '*PandoraMediaInc*', '*RandomSaladGamesLLC*', '*Royal Revolt*'
    '*ShazamEntertainmentLtd.Shazam*', '*Speed Test*', '*SpotifyAB.SpotifyMusic*', '*Sway*', '*Twitter*', '*Viber*', '*Wunderlist*'
    # Widgets de Windows 11
    'MicrosoftWindows.Client.WebExperience', 'Microsoft.WidgetsPlatformRuntime'
    # Xbox
    'Microsoft.XboxApp', 'Microsoft.Xbox.TCUI', 'Microsoft.XboxGamingOverlay', 'Microsoft.XboxGameOverlay', 'Microsoft.XboxIdentityProvider'
    'Microsoft.XboxSpeechToTextOverlay', 'Microsoft.GamingApp'
)

# Edge : strategies mises a 0
$Edge = @(
    'PersonalizationReportingEnabled', 'ShowRecommendationsEnabled', 'UserFeedbackAllowed', 'AlternateErrorPagesEnabled', 'EdgeShoppingAssistantEnabled'
    'MicrosoftEdgeInsiderPromotionEnabled', 'RelatedMatchesCloudServiceEnabled', 'ShowMicrosoftRewards', 'MetricsReportingEnabled', 'StartupBoostEnabled'
    'SpotlightExperiencesAndRecommendationsEnabled', 'DiagnosticData', 'EdgeAssetDeliveryServiceEnabled', 'CryptoWalletEnabled', 'EdgeHistoryAISearchEnabled'
    'NewTabPageContentEnabled', 'DefaultBrowserSettingEnabled', 'ShowAcrobatSubscriptionButton', 'DefaultBrowserSettingsCampaignEnabled', 'BuiltInAIAPIsEnabled'
    'AIGenThemesEnabled', 'RemixAvailability', 'BlueprintGWAAvailability', 'HubsSidebarEnabled', 'CopilotPageAction', 'CopilotPageContext'
    'Microsoft365CopilotChatIconEnabled', 'EdgeEntraCopilotPageContext', 'ComposeInlineEnabled', 'NewTabPageBingChatEnabled', 'TabServicesEnabled'
    'M365LinksAutoOpenCopilotEnabled', 'CopilotNewTabPageEnabled', 'CopilotAddressBarSuggestionsEnabled', 'ShareBrowsingHistoryWithCopilotSearchAllowed'
    'CopilotCoworkToolActionsEnabled'
)

# Reglages du PC : groupe, cle, nom, valeur
$Reglages = @(
    foreach ($nom in $Edge) { , @('Edge allege', "$Strategies\Edge", $nom, 0) }
    , @('Edge allege', "$Strategies\Edge", 'HideFirstRunExperience', 1)
    , @('Edge allege', "$Strategies\Edge", 'ConfigureDoNotTrack', 1)
    , @('Edge allege', "$Strategies\Edge", 'NewTabPageHideDefaultTopSites', 1)

    # Strategies en partie ignorees en edition Pro : les memes pubs sont coupees plus bas dans chaque profil.
    # Ne pas ajouter DisableCloudOptimizedContent ni DisableWindowsSpotlightFeatures : Windows a la une ne marcherait plus (utilisateur\010-fond-ecran.ps1)
    , @('Pubs et suggestions', "$Strategies\Windows\CloudContent", 'DisableSoftLanding', 1)
    , @('Pubs et suggestions', "$Strategies\Windows\CloudContent", 'DisableWindowsConsumerFeatures', 1)
    , @('Pubs et suggestions', "$Strategies\Windows\CloudContent", 'DisableTailoredExperiencesWithDiagnosticData', 1)
    , @('Pubs et suggestions', "$Strategies\Windows\AdvertisingInfo", 'DisabledByGroupPolicy', 1)
    , @('Pubs et suggestions', "$Strategies\Windows\Explorer", 'DisableSearchBoxSuggestions', 1)
    , @('Pubs et suggestions', "$Strategies\Windows\GameDVR", 'AllowGameDVR', 0)                       # sinon Windows reclame la Game Bar supprimee

    if ($Windows11) {
        , @('Recall', "$Strategies\Windows\WindowsAI", 'AllowRecallEnablement', 0)
        , @('Recall', "$Strategies\Windows\WindowsAI", 'DisableAIDataAnalysis', 1)
    }
)

# Pubs et suggestions, reglees dans chaque profil : cle, nom, valeur
$Contenu = 'Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
$Recherche = 'Software\Microsoft\Windows\CurrentVersion\SearchSettings'
$ReglagesProfil = @(
    foreach ($nom in @('ContentDeliveryAllowed', 'SubscribedContentEnabled', 'OemPreInstalledAppsEnabled', 'PreInstalledAppsEnabled', 'PreInstalledAppsEverEnabled'
            'SilentInstalledAppsEnabled', 'SystemPaneSuggestionsEnabled', 'FeatureManagementEnabled', 'RotatingLockScreenEnabled', 'RotatingLockScreenOverlayEnabled'
            'SoftLandingEnabled')) { , @($Contenu, $nom, 0) }
    foreach ($numero in 338393, 353694, 353696, 338387, 338388, 338389, 353698, 310093, 314563, 338381, 88000326) { , @($Contenu, "SubscribedContent-${numero}Enabled", 0) }
    foreach ($nom in 'IsStoreSuggestionsEnabled', 'IsDynamicSearchBoxEnabled', 'IsMSACloudSearchEnabled', 'IsAADCloudSearchEnabled', 'IsDeviceSearchHistoryEnabled') { , @($Recherche, $nom, 0) }
    , @('Software\Policies\Microsoft\Windows\Explorer', 'DisableSearchBoxSuggestions', 1)
    , @('Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced', 'Start_IrisRecommendations', 0)
    , @('Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced', 'ShowSyncProviderNotifications', 0)
    , @('Software\Microsoft\Windows\CurrentVersion\SystemSettings\AccountNotifications', 'EnableAccountNotifications', 0)
    , @('Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement', 'ScoobeSystemSettingEnabled', 0)   # ecran bleu "Finalisons la configuration de votre PC"
)

# Supprime les applis pour tous : utilisateurs presents (AllUsers) et futurs (Provisioned)
function Remove-Applis {
    $retirees = @()
    $prevues = @(Get-AppxProvisionedPackage -Online)
    $installees = @(Get-AppxPackage -AllUsers)
    foreach ($modele in $Applis) {
        foreach ($appli in @($prevues | Where-Object { $_.DisplayName -like $modele })) {
            try { [void](Remove-AppxProvisionedPackage -Online -PackageName $appli.PackageName -AllUsers); $retirees += $appli.DisplayName }
            catch { Write-Attention "$($appli.DisplayName), futurs utilisateurs : $($_.Exception.Message)" }
        }
        foreach ($appli in @($installees | Where-Object { $_.Name -like $modele })) {
            if ($appli.NonRemovable) { Write-Detail "$($appli.Name) : Windows ne permet pas de la supprimer."; continue }
            try { Remove-AppxPackage -Package $appli.PackageFullName -AllUsers; $retirees += $appli.Name }
            catch {
                # Deja partie avec la suppression pour les futurs utilisateurs
                if (Get-AppxPackage -AllUsers -Name $appli.Name) { Write-Attention "$($appli.Name) : $($_.Exception.Message)" } else { $retirees += $appli.Name }
            }
        }
    }
    $retirees = @($retirees | Sort-Object -Unique)
    if ($retirees) { Write-Succes "Applis supprimees : $($retirees -join ', ')." } else { Write-Succes 'Applis preinstallees : aucune a supprimer.' }
}

# Strategie des widgets. Des versions recentes de Windows la protegent : seule une GPO peut l'ecrire, un script est refuse.
# Sans consequence sous Windows 11 si l'appli Widgets est supprimee.
function Disable-Widgets {
    try {
        if ($Windows11) { Set-Registre "$Strategies\Dsh" 'AllowNewsAndInterests' 0 }
        else { Set-Registre "$Strategies\Windows\Windows Feeds" 'EnableFeeds' 0 }
    }
    catch {
        Write-Detail "Strategie des widgets : $($_.Exception.Message)"
        if (-not $Windows11) { Write-Attention 'Windows refuse qu''un script coupe Actualites et champs d''interet. Le faire par GPO : Composants Windows, Actualites et champs d''interet.'; return }
        if (Get-AppxPackage -AllUsers -Name 'MicrosoftWindows.Client.WebExperience') { Write-Attention 'Widgets toujours presents : l''appli n''a pas pu etre supprimee et Windows protege la strategie. Les couper par GPO.'; return }
    }
    Write-Succes 'Widgets coupes.'
}

Invoke-Etape {
    Write-Avancement 0 'Suppression des applis preinstallees'
    try { Remove-Applis } catch { Write-Attention "Applis preinstallees : $($_.Exception.Message)" }

    Write-Avancement 70 'Edge, widgets, pubs et suggestions'
    Set-Reglages $Reglages
    Remove-BlocageUne
    Disable-Widgets
    $echecs = Invoke-Profils -Tous {
        param($Cle, $Nom)
        foreach ($reglage in $ReglagesProfil) { Set-Registre "$Cle\$($reglage[0])" $reglage[1] $reglage[2] }
        Write-Info "Pubs et suggestions coupees : $Nom"
    }
    if (-not $echecs) { Write-Succes 'Pubs et suggestions coupees pour les utilisateurs presents et futurs.' }
}

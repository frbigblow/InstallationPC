# Titre       : Profil Default
# Si erreur   : arreter
# Delai       : 10
#
# Preferences donnees a chaque nouvel utilisateur du PC, ecrites dans le profil Default, que Windows copie a la premiere ouverture de session.
# Les utilisateurs qui ont deja un profil sur ce PC ne changent pas. Chacun peut ensuite modifier ses preferences.
# Les pubs et suggestions sont deja coupees par l'etape 020-debloat de la phase 3. Peut etre relancee sans risque.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$Explorateur = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
$Theme = 'Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
$Office = 'Software\Microsoft\Office'

# Groupe, cle, nom, valeur
$Reglages = @(
    , @('Mode sombre', $Theme, 'AppsUseLightTheme', 0)
    , @('Mode sombre', $Theme, 'SystemUsesLightTheme', 0)
    , @('Barre des taches', $Explorateur, 'TaskbarAl', 0)             # icones a gauche, sans effet sous Windows 10
    , @('Barre des taches', $Explorateur, 'ShowTaskViewButton', 0)    # bouton Vue des taches
    , @('Touches remanentes', 'Control Panel\Accessibility\StickyKeys', 'Flags', '506')
    , @('Mode jeu', 'Software\Microsoft\GameBar', 'AutoGameModeEnabled', 0)
    , @('Historique du presse-papiers', 'Software\Microsoft\Clipboard', 'EnableClipboardHistory', 1)   # Windows + V, sur ce PC seulement : pas de synchronisation

    # 16.0 : Office 2016 et suivants, Microsoft 365 compris
    , @('Telemetrie Office', "$Office\Common\ClientTelemetry", 'DisableTelemetry', 1)
    , @('Telemetrie Office', "$Office\Common\ClientTelemetry", 'VerboseLogging', 0)
    , @('Telemetrie Office', "$Office\16.0\Common\ClientTelemetry", 'DisableTelemetry', 1)
    , @('Telemetrie Office', "$Office\16.0\Common\ClientTelemetry", 'VerboseLogging', 0)
    , @('Telemetrie Office', "$Office\16.0\Outlook\Options\Mail", 'EnableLogging', 0)
    , @('Telemetrie Office', "$Office\16.0\Outlook\Options\Calendar", 'EnableCalendarLogging', 0)
    , @('Telemetrie Office', "$Office\16.0\Word\Options", 'EnableLogging', 0)
    , @('Telemetrie Office', "Software\Policies\Microsoft\Office\16.0\OSM", 'EnableLogging', 0)
    , @('Telemetrie Office', "Software\Policies\Microsoft\Office\16.0\OSM", 'EnableUpload', 0)
    , @('Telemetrie Office', "$Office\16.0\Common", 'QMEnable', 0)
    , @('Telemetrie Office', "$Office\16.0\Common\Feedback", 'Enabled', 0)
)

Invoke-Etape {
    $echecs = Invoke-Profils {
        param($Cle)
        foreach ($groupe in $Reglages | Group-Object { $_[0] }) {
            foreach ($reglage in $groupe.Group) { Set-Registre "$Cle\$($reglage[1])" $reglage[2] $reglage[3] }
            Write-Succes "$($groupe.Name) : fait."
        }
    }
    if ($echecs) { Exit-Erreur 'Le profil Default n''est pas complet.' }
    Write-Info 'Ces preferences s''appliquent aux utilisateurs qui ouvriront leur premiere session sur ce PC.'
}

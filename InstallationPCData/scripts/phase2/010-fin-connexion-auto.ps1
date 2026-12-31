# Titre       : Fin de l'ouverture automatique
# Si erreur   : arreter
# Delai       : 5
# Phase sautee : executer
#
# L'etape 050 de la phase 1 a prepare l'ouverture automatique de la session Administrateur, pour un seul demarrage.
# Cette etape efface le mot de passe garde pour cela et remet les reglages de connexion d'un Windows neuf.
# Peut etre relancee sans risque. Passe aussi quand la phase 2 est sautee, sinon le mot de passe resterait dans Windows.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

Invoke-Etape {
    Disable-ConnexionAuto
    if ((Get-ItemProperty -LiteralPath $CleWinlogon).AutoAdminLogon -ne '0') { Exit-Erreur 'L''ouverture automatique est toujours active.' }
    Write-Succes 'Ouverture automatique retiree et mot de passe efface : Windows demandera le mot de passe aux prochains demarrages.'
}

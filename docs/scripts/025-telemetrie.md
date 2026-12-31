# 025-telemetrie : Télémétrie

Phase 3, script [`InstallationPCData/scripts/phase3/025-telemetrie.ps1`](../../InstallationPCData/scripts/phase3/025-telemetrie.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Coupe l'envoi de données pour **tous les utilisateurs**, présents et futurs.

| Sujet | Effet |
|---|---|
| Windows | Télémétrie au minimum possible, tâches planifiées et service DiagTrack désactivés |
| NVIDIA | Télémétrie coupée, si son pilote est installé |
| PowerShell | Télémétrie coupée |
| Accès des applis | Localisation, historique d'appels et SMS refusés |

La télémétrie Office est réglée par l'étape [`010-profil-default`](010-profil-default.md) de la phase 4. Ses tâches planifiées sont désactivées ici.

## Ce qui est laissé, volontairement
- Windows Update, Defender, la biométrie et les mises à jour de Chrome et d'Adobe.
- Caméra, micro, capture d'écran, fichiers, contacts, agenda, mail et autres accès utiles à Teams et à Outlook.
- La dictée vocale.
- Rapports d'erreurs et dépannage de Windows, abonnement Office.
- `dmwappushservice` : le couper bloque la synchronisation avec Intune.

L'étape ne pose pas de question et ne redémarre pas le PC. Un réglage qui échoue donne un avertissement avec son nom, et les autres continuent. Chaque valeur écrite est dans le journal, en lignes DEBUG. L'étape peut être relancée sans risque.
